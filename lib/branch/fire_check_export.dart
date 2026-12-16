/// 消防履职台账 Excel 导出（A-G 全部分类）
/// 每条打卡记录一行；现场照片直接嵌在照片列，PDF 附件名列一并导出。
/// 复用专项台账/隐患台账同一套 LedgerPhotoCollector + XlsxEmbedder。

import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../special/special_export.dart';
import '../xlsx_inline_images.dart';
import 'branch_constants.dart';

class FireCheckExportResult {
  final String fileName;
  final int recordCount;
  final int photoCount;
  final int failedCount;
  FireCheckExportResult({
    this.fileName = '', this.recordCount = 0, this.photoCount = 0, this.failedCount = 0,
  });
  bool get ok => fileName.isNotEmpty;
}

const List<String> _kHeads = [
  '序号', '项目', '月份', '分类', '编码', '检查事项', '频次', '检查部位',
  '完成时间', '检查人', '检查结论', '发现问题', '照片张数', '现场照片', 'PDF附件',
];

/// code 形如 facility_A1 / patrol_C4_9-101；兼容历史裸编码 A1
String _catKeyOf(String code) {
  final parts = code.split('_');
  if (parts.length >= 2) {
    for (final c in kFireCheckCategories) if (c.key == parts[0]) return c.key;
  }
  for (final c in kFireCheckCategories) {
    if (c.items.any((i) => i.code == code)) return c.key;
  }
  return '';
}

FireCheckItem? _itemOf(String code) {
  final parts = code.split('_');
  final itemCode = parts.length >= 2 ? parts[1] : code;
  for (final c in kFireCheckCategories) {
    for (final i in c.items) if (i.code == itemCode) return i;
  }
  return null;
}

String _catName(String catKey) {
  for (final c in kFireCheckCategories) if (c.key == catKey) return c.name;
  return catKey;
}

String _freqText(String freq) {
  switch (freq) {
    case 'monthly': return '月';
    case 'weekly': return '周';
    case 'yearly': return '年';
    case 'holiday': return '节';
    default: return '即';
  }
}

/// 导出传入的当月检查记录（A-G 全部）
Future<FireCheckExportResult> exportFireChecksExcel(
  List<FireCheckRecord> records, {
  required String project,
  required String month,
  required String Function(String) userName,
}) async {
  final excel = Excel.createExcel();
  final sheet = excel['消防履职台账'];
  excel.delete('Sheet1');

  final sorted = [...records]..sort((a, b) {
    final c = a.code.compareTo(b.code);
    return c != 0 ? c : a.doneAt.compareTo(b.doneAt);
  });

  sheet.appendRow([TextCellValue('${branchProjectName(project)} · 消防履职台账 $month（A-G 全类 · 共 ${sorted.length} 条 · 含照片）')]);
  sheet.appendRow(_kHeads.map((h) => TextCellValue(h)).toList());

  final photoRefs = <String>{};
  for (final r in sorted) photoRefs.addAll(r.photos.where((x) => x.isNotEmpty));
  final photos = LedgerPhotoCollector();
  await photos.prefetch(photoRefs);

  final photoCol = _kHeads.indexOf('现场照片');
  int row = 2; // 0-based：第 1 行标题、第 2 行表头，数据从第 3 行开始
  int idx = 1;
  for (final r in sorted) {
    final catKey = _catKeyOf(r.code);
    final item = _itemOf(r.code);
    final room = r.code.startsWith('patrol_C4_') ? r.code.substring('patrol_C4_'.length) : '';
    final label = item == null
        ? (room.isNotEmpty ? 'C4 · 商业消防安全检查（$room）' : r.code)
        : (item.code == 'C4'
            ? 'C4 · 商业消防安全检查（${room.isNotEmpty ? room : '逐户'}）'
            : '${item.code} · ${item.label}');
    final cellText = photos.cell(
      row: row, col: photoCol,
      refs: r.photos.where((x) => x.isNotEmpty).toList(),
    );
    final rowData = <String>[
      '${idx++}', branchProjectName(r.project), r.month,
      _catName(catKey), r.code, label,
      item == null ? '' : _freqText(item.freq),
      r.area, r.doneAt,
      r.byName.isNotEmpty ? r.byName : userName(r.byId),
      r.note, r.issueDesc, '${r.photos.length}',
      cellText, r.pdfNames.join(' / '),
    ];
    sheet.appendRow(rowData.map((c) => TextCellValue(c)).toList());
    row++;
  }

  for (final e in photos.rowCounts.entries) {
    sheet.setRowHeight(e.key, e.value * 42.0 + 24);
  }

  final raw = excel.encode();
  if (raw == null) return FireCheckExportResult();
  final xlsx = XlsxEmbedder.embed(raw, photos.images);

  final dir = await getTemporaryDirectory();
  final now = DateTime.now();
  final date = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  final name = '消防履职台账_${branchProjectName(project)}_${month}_共${sorted.length}条_含照片_${date}.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(xlsx);
  await Share.shareXFiles([XFile(file.path)], subject: name);
  return FireCheckExportResult(
    fileName: name, recordCount: sorted.length,
    photoCount: photos.images.length, failedCount: photos.failed.length,
  );
}
