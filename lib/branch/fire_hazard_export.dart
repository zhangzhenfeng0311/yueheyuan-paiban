/// 消防隐患台账 Excel 导出（单选 / 多选）
/// 每条隐患一行；「发现现场照」「整改照片」两个照片列直接嵌缩略图，点缩略图跳大图页。
/// 复用专项台账同一套 LedgerPhotoCollector + XlsxEmbedder（PNG→JPEG 压缩、等比缩略图）。

import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../special/special_export.dart';
import '../xlsx_inline_images.dart';
import 'branch_constants.dart';

class FireHazardExportResult {
  final String fileName;
  final int recordCount;
  final int photoCount;
  final int failedCount;
  FireHazardExportResult({
    this.fileName = '', this.recordCount = 0, this.photoCount = 0, this.failedCount = 0,
  });
  bool get ok => fileName.isNotEmpty;
}

const List<String> _kHeads = [
  '序号', '隐患编号', '项目', '部位', '检查部位 / 位置', '隐患描述', '风险等级', '当前状态',
  '来源', '来源检查项', '发现人', '发现时间', '整改责任人', '整改期限', '是否逾期',
  '整改说明', '整改人', '整改时间', '复核人', '复核时间', '复核意见',
  '发现现场照', '整改照片', '流转留痕',
];

/// 只导出传入的隐患工单（多选时用），照片直接嵌在对应照片列。
Future<FireHazardExportResult> exportFireHazardsExcel(
  List<FireHazard> hazards, {
  required String Function(String) userName,
}) async {
  final excel = Excel.createExcel();
  final sheet = excel['消防隐患台账'];
  excel.delete('Sheet1');

  sheet.appendRow([TextCellValue('悦和园物业 · 消防隐患台账（共 ${hazards.length} 条·含照片）')]);
  sheet.appendRow(_kHeads.map((h) => TextCellValue(h)).toList());

  final sorted = [...hazards]..sort((a, b) => b.foundAt.compareTo(a.foundAt));
  final foundPhotoCol = _kHeads.indexOf('发现现场照');
  final rectifyPhotoCol = _kHeads.indexOf('整改照片');

  // 预取所有照片（云端未命中缓存会自动补拉）
  final photoRefs = <String>{};
  for (final h in sorted) {
    photoRefs.addAll(h.photos.where((x) => x.isNotEmpty));
    photoRefs.addAll(h.rectifyPhotos.where((x) => x.isNotEmpty));
  }
  final photos = LedgerPhotoCollector();
  await photos.prefetch(photoRefs);

  int idx = 1;
  int row = 2; // 0-based：第1行标题、第2行表头，数据从第3行开始
  for (final h in sorted) {
    final foundText = photos.cell(
      row: row, col: foundPhotoCol,
      refs: h.photos.where((x) => x.isNotEmpty).toList(),
    );
    final rectifyText = photos.cell(
      row: row, col: rectifyPhotoCol,
      refs: h.rectifyPhotos.where((x) => x.isNotEmpty).toList(),
    );
    final history = h.history
        .map((e) => '${e['at'] ?? ''} ${e['by'] ?? ''} ${e['action'] ?? ''} ${e['note'] ?? ''}'.trim())
        .where((s) => s.isNotEmpty)
        .join(' / ');
    final rowData = <String>[
      '${idx++}', h.no, branchProjectName(h.project), h.part, h.location, h.desc,
      hazardRiskLabel(h.risk), kHazardStatusLabel[h.status] ?? h.status,
      h.sourceType == 'checklist' ? '检查项派单' : '手动派单', h.sourceLabel,
      h.foundByName.isNotEmpty ? h.foundByName : userName(h.foundById),
      h.foundAt, h.assigneeName, h.deadline, h.isOverdue ? '是' : '否',
      h.rectifyNote, h.rectifyById.isNotEmpty ? userName(h.rectifyById) : h.rectifyByName,
      h.rectifyAt, h.reviewById.isNotEmpty ? userName(h.reviewById) : h.reviewByName,
      h.reviewAt, h.reviewNote,
      foundText, rectifyText, history,
    ];
    sheet.appendRow(rowData.map((c) => TextCellValue(c)).toList());
    row++;
  }

  // 行高按每行最多照片数撑开（与专项台账同一口径）
  for (final e in photos.rowCounts.entries) {
    sheet.setRowHeight(e.key, e.value * 42.0 + 24);
  }

  final raw = excel.encode();
  if (raw == null) return FireHazardExportResult();
  final xlsx = XlsxEmbedder.embed(raw, photos.images);

  final dir = await getTemporaryDirectory();
  final now = DateTime.now();
  final date = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  final name = '悦和园消防隐患台账_${date}_共${hazards.length}条_含照片.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(xlsx);
  await Share.shareXFiles([XFile(file.path)], subject: name);
  return FireHazardExportResult(
    fileName: name, recordCount: hazards.length,
    photoCount: photos.images.length, failedCount: photos.failed.length,
  );
}
