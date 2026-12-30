/// 危险作业审批记录 Excel 导出（周期筛选 + 逐项资料照片嵌格）
/// 每一次审批动作（批准 / 驳回）单独一行；尚待审批的申报也保留一行。
/// 每项必备资料单独一列，照片直接嵌在该列单元格里，一眼对应 9 项资料。

import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../xlsx_inline_images.dart';
import '../special/special_export.dart';
import 'branch_constants.dart';
import 'specialops_constants.dart';

class SpecialOpsExportResult {
  final String fileName;
  final int recordCount;
  final int approvalCount;
  final int photoCount;
  final int failedCount;
  SpecialOpsExportResult({
    this.fileName = '', this.recordCount = 0, this.approvalCount = 0,
    this.photoCount = 0, this.failedCount = 0,
  });
  bool get ok => fileName.isNotEmpty;
}

class _Row {
  final SpecialOpTicket so;
  final Map<String, String>? approval;
  _Row(this.so, this.approval);
}

DateTime? _dateOf(String at) {
  if (at.length < 10) return null;
  return DateTime.tryParse(at.substring(0, 10));
}

bool soInPeriod(String at, DateTime? start, DateTime? end) {
  if (start == null && end == null) return true;
  final d = _dateOf(at);
  if (d == null) return false;
  final day = DateTime(d.year, d.month, d.day);
  if (start != null && day.isBefore(DateTime(start.year, start.month, start.day))) return false;
  if (end != null && day.isAfter(DateTime(end.year, end.month, end.day))) return false;
  return true;
}

String _fmtDay(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _periodText(DateTime? start, DateTime? end) =>
    start == null ? '全部' : '${_fmtDay(start)}至${_fmtDay(end ?? start)}';

/// 施工中四级巡查照片列（与详情页 kInspections 的 key 一一对应）
const List<String> kInspHeads = ['工程部巡查照', '秩维部巡查照', '项目经理巡查照', '分公司副经理巡查照'];
const List<String> kInspKeys = ['insp_engineering', 'insp_zhiwei', 'insp_manager', 'insp_branch'];

const List<String> _baseHeads = [
  '序号', '许可证编号', '项目', '作业类型', '作业地点', '施工单位', '联系人', '联系电话',
  '现场安全员', '计划开始', '计划结束', '申报人', '申报时间',
  '审批动作', '审批人', '审批时间', '审批意见 / 驳回原因', '当前状态',
  '开工负责人', '开工时间', '验收人', '验收时间', '验收说明',
  '申报现场照', '完工现场照',
  ...kInspHeads,
  '流转留痕',
];

/// 导出审批记录；start/end 按「审批时间」筛选（无审批记录的按申报时间）
Future<SpecialOpsExportResult> exportSpecialOpsExcel(
  List<SpecialOpTicket> tickets, {
  required String Function(String) userName,
  DateTime? startDate,
  DateTime? endDate,
}) async {
  // 展开：每次审批动作一行；无审批记录的（待审批）保留一行
  final allRows = <_Row>[];
  for (final so in tickets) {
    final approvals = so.history.where((h) =>
        h['action'] == '批准' || h['action'] == '驳回').toList();
    if (approvals.isEmpty) {
      allRows.add(_Row(so, null));
    } else {
      for (final h in approvals) {
        allRows.add(_Row(so, h));
      }
    }
  }
  final scoped = allRows.where((r) => soInPeriod(
      r.approval?['at'] ?? r.so.submittedAt, startDate, endDate)).toList();
  if (scoped.isEmpty) return SpecialOpsExportResult();

  // 所有出现过的必备资料项，按公司清单顺序去重：每项一列
  final docKeys = <String>[];
  final docLabels = <String, String>{};
  for (final r in scoped) {
    for (final d in opDocsOf(r.so.opType)) {
      if (!docLabels.containsKey(d.key)) {
        docKeys.add(d.key);
        docLabels[d.key] = d.label;
      }
    }
  }
  final heads = [
    ..._baseHeads,
    ...docKeys.map((k) => '资料：${docLabels[k]}'),
  ];

  // 预取照片（云图缓存优先，未命中批量取回）
  final refs = <String>{};
  for (final r in scoped) {
    refs.addAll(r.so.photos.where((x) => x.isNotEmpty));
    refs.addAll(r.so.completionPhotos.where((x) => x.isNotEmpty));
    for (final v in r.so.docPhotos.values) {
      refs.addAll(v.where((x) => x.isNotEmpty));
    }
  }
  final photos = LedgerPhotoCollector();
  await photos.prefetch(refs);

  final excel = Excel.createExcel();
  final sheet = excel['审批记录'];
  excel.delete('Sheet1');
  final now = DateTime.now();
  final stamp = '${_fmtDay(now)} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  final period = _periodText(startDate, endDate);
  sheet.appendRow([TextCellValue(
      '金海燕物业 · 危险作业审批记录｜周期 $period｜导出时间 $stamp｜共 ${scoped.length} 条审批｜照片已嵌入对应单元格')]);
  sheet.appendRow(heads.map((h) => TextCellValue(h)).toList());

  // 照片列加宽
  for (int i = 0; i < heads.length; i++) {
    if (heads[i].startsWith('资料：') || heads[i].contains('照')) {
      sheet.setColumnWidth(i, 18);
    }
  }

  int approvalCount = 0;
  for (int i = 0; i < scoped.length; i++) {
    final r = scoped[i];
    final so = r.so;
    final a = r.approval;
    if (a != null) approvalCount++;
    final rowIdx = sheet.maxRows;
    final row = <String>[
      '${i + 1}', so.permitNo, branchProjectName(so.project),
      so.opLabel.isEmpty ? opTypeLabel(so.opType) : so.opLabel,
      so.location, so.contractor, so.contactPerson, so.contactPhone, so.safetyOfficer,
      so.startDate, so.endDate, so.submittedBy, so.submittedAt,
      a?['action'] ?? '待审批',
      a?['by'] ?? '', a?['at'] ?? '',
      (a?['note'] ?? '').isNotEmpty ? a!['note']! : so.rejectReason,
      kSoStatusLabel[so.status] ?? so.status,
      so.startedBy, so.startedAt,
      so.completedBy, so.completedAt, so.completionNote,
      photos.cell(row: rowIdx, col: _baseHeads.indexOf('申报现场照'), refs: so.photos),
      photos.cell(row: rowIdx, col: _baseHeads.indexOf('完工现场照'), refs: so.completionPhotos),
      ...kInspKeys.map((k) => photos.cell(
          row: rowIdx,
          col: _baseHeads.indexOf(kInspHeads[kInspKeys.indexOf(k)]),
          refs: so.docPhotos[k] ?? const <String>[])),
      ...docKeys.map((k) => photos.cell(
          row: rowIdx,
          col: _baseHeads.length + docKeys.indexOf(k),
          refs: so.docPhotos[k] ?? const <String>[])),
      so.history.map((h) => '${h['at'] ?? ''} ${h['action'] ?? ''} ${h['by'] ?? ''}').join('\n'),
    ];
    sheet.appendRow(row.map((c) => TextCellValue(c)).toList());
  }

  for (final e in photos.rowCounts.entries) {
    sheet.setRowHeight(e.key, e.value * 42.0);
  }

  final raw = excel.encode();
  if (raw == null) return SpecialOpsExportResult();
  final xlsx = XlsxEmbedder.embed(raw, photos.images);

  final dir = await getTemporaryDirectory();
  final name = '悦和园危险作业审批记录_${period}_含照片.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(xlsx);
  await Share.shareXFiles([XFile(file.path)], subject: name);

  return SpecialOpsExportResult(
    fileName: name,
    recordCount: scoped.length,
    approvalCount: approvalCount,
    photoCount: photos.images.length,
    failedCount: photos.failed.length,
  );
}

/// 按选中的工单导出台账（一单一行；申报现场照 / 完工现场照 / 逐项资料照全部嵌入对应单元格）
/// 与「按周期导出审批记录」并行，供台账页多选导出使用。
Future<SpecialOpsExportResult> exportSelectedSpecialOpsExcel(
  List<SpecialOpTicket> tickets, {
  required String Function(String) userName,
}) async {
  if (tickets.isEmpty) return SpecialOpsExportResult();

  // 所有出现过的必备资料项，按公司清单顺序去重：每项一列
  final docKeys = <String>[];
  final docLabels = <String, String>{};
  for (final so in tickets) {
    for (final d in opDocsOf(so.opType)) {
      if (!docLabels.containsKey(d.key)) {
        docKeys.add(d.key);
        docLabels[d.key] = d.label;
      }
    }
  }
  final baseHeads = [
    '序号', '许可证编号', '项目', '作业类型', '作业地点', '施工单位', '联系人', '联系电话',
    '现场安全员', '计划开始', '计划结束', '作业说明', '申报人', '申报时间',
    '当前状态', '审批人', '审批时间', '审批意见 / 驳回原因',
    '开工负责人', '开工时间', '验收人', '验收时间', '验收说明',
    '申报现场照', '完工现场照',
    ...kInspHeads,
    '流转留痕',
  ];
  final heads = [...baseHeads, ...docKeys.map((k) => '资料：${docLabels[k]}')];

  // 预取照片（云图缓存优先，未命中批量取回）
  final refs = <String>{};
  for (final so in tickets) {
    refs.addAll(so.photos.where((x) => x.isNotEmpty));
    refs.addAll(so.completionPhotos.where((x) => x.isNotEmpty));
    for (final v in so.docPhotos.values) {
      refs.addAll(v.where((x) => x.isNotEmpty));
    }
  }
  final photos = LedgerPhotoCollector();
  await photos.prefetch(refs);

  final excel = Excel.createExcel();
  final sheet = excel['工单台账'];
  excel.delete('Sheet1');
  final now = DateTime.now();
  final stamp = '${_fmtDay(now)} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  sheet.appendRow([TextCellValue(
      '金海燕物业 · 危险作业工单台账｜导出时间 $stamp｜共 ${tickets.length} 单｜六类照片（申报现场/完工现场/四级巡查/逐项资料）已嵌入对应单元格')]);
  sheet.appendRow(heads.map((h) => TextCellValue(h)).toList());

  // 照片列加宽
  for (int i = 0; i < heads.length; i++) {
    if (heads[i].startsWith('资料：') || heads[i].contains('照')) {
      sheet.setColumnWidth(i, 18);
    }
  }

  final sorted = [...tickets]..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
  int approvalCount = 0;
  for (int i = 0; i < sorted.length; i++) {
    final so = sorted[i];
    // 取最后一次审批动作（批准 / 驳回）作为结论
    final approvals = so.history.where((h) =>
        h['action'] == '批准' || h['action'] == '驳回').toList();
    final last = approvals.isEmpty ? null : approvals.last;
    if (last != null) approvalCount++;
    final rowIdx = sheet.maxRows;
    final row = <String>[
      '${i + 1}', so.permitNo, branchProjectName(so.project),
      so.opLabel.isEmpty ? opTypeLabel(so.opType) : so.opLabel,
      so.location, so.contractor, so.contactPerson, so.contactPhone, so.safetyOfficer,
      so.startDate, so.endDate, so.desc, so.submittedBy, so.submittedAt,
      kSoStatusLabel[so.status] ?? so.status,
      last?['by'] ?? '', last?['at'] ?? '',
      (last?['note'] ?? '').isNotEmpty ? last!['note']! : so.rejectReason,
      so.startedBy, so.startedAt,
      so.completedBy, so.completedAt, so.completionNote,
      photos.cell(row: rowIdx, col: baseHeads.indexOf('申报现场照'), refs: so.photos),
      photos.cell(row: rowIdx, col: baseHeads.indexOf('完工现场照'), refs: so.completionPhotos),
      ...kInspKeys.map((k) => photos.cell(
          row: rowIdx,
          col: baseHeads.indexOf(kInspHeads[kInspKeys.indexOf(k)]),
          refs: so.docPhotos[k] ?? const <String>[])),
      so.history.map((h) => '${h['at'] ?? ''} ${h['action'] ?? ''} ${h['by'] ?? ''}').join('\n'),
      ...docKeys.map((k) => photos.cell(
          row: rowIdx,
          col: baseHeads.length + docKeys.indexOf(k),
          refs: so.docPhotos[k] ?? const <String>[])),
    ];
    sheet.appendRow(row.map((c) => TextCellValue(c)).toList());
  }

  for (final e in photos.rowCounts.entries) {
    sheet.setRowHeight(e.key, e.value * 42.0);
  }

  final raw = excel.encode();
  if (raw == null) return SpecialOpsExportResult();
  final xlsx = XlsxEmbedder.embed(raw, photos.images);

  final dir = await getTemporaryDirectory();
  final name = '悦和园危险作业工单台账_${sorted.length}单_含照片.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(xlsx);
  await Share.shareXFiles([XFile(file.path)], subject: name);

  return SpecialOpsExportResult(
    fileName: name,
    recordCount: sorted.length,
    approvalCount: approvalCount,
    photoCount: photos.images.length,
    failedCount: photos.failed.length,
  );
}
