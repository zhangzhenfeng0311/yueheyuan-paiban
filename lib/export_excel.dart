/// 台账导出：生成 xlsx 并通过系统分享
/// 列按工单实际流转动态生成（与网页原型一致）

import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'constants.dart';
import 'models.dart';

Future<void> exportTasksExcel(List<Task> tasks, {required String Function(String) userName}) async {
  final excel = Excel.createExcel();
  final sheet = excel['任务台账'];
  excel.delete('Sheet1');

  bool hasFb = tasks.any((t) => t.feedback != null);
  bool hasRv = tasks.any((t) => t.review != null);
  bool hasPhoto = tasks.any((t) => t.photoCount > 0 || (t.feedback?.photoCount ?? 0) > 0);

  final heads = <String>[
    '序号', '工单编号', '发现日期', '发现时间', '楼栋', '单元', '详细位置',
    '问题描述', '接单部门', '执行人', '整改期限', '复查日期', '整改要求',
    '当前状态', '派单人', '派单时间',
  ];
  if (hasFb) heads.addAll(['执行状态', '执行时间', '执行备注']);
  if (hasRv) heads.addAll(['复查结果', '复查时间', '复查意见']);
  if (hasPhoto) heads.addAll(['现场照片数', '执行照片数']);

  // 标题行
  sheet.appendRow([TextCellValue('悦和园社区物业日常巡查派单系统 · 任务台账（共 ${tasks.length} 单）')]);
  // 表头
  sheet.appendRow(heads.map((h) => TextCellValue(h)).toList());

  final sorted = [...tasks]..sort((a, b) => b.created.compareTo(a.created));
  int idx = 1;
  for (final t in sorted) {
    final row = <String>[
      '${idx++}', t.id, t.foundDate, t.foundTime, t.building, t.unit, t.detail,
      t.title, deptLabel(t.dept), userName(t.assigneeId), t.deadline, t.reviewDate,
      t.remark, kStatus[t.status]?.label ?? t.status, userName(t.creatorId), t.created,
    ];
    if (hasFb) row.addAll([t.feedback?.status ?? '', t.feedback?.time ?? '', t.feedback?.note ?? '']);
    if (hasRv) row.addAll([t.review?.result ?? '', t.review?.time ?? '', t.review?.note ?? '']);
    if (hasPhoto) row.addAll(['${t.photoCount}', '${t.feedback?.photoCount ?? 0}']);
    sheet.appendRow(row.map((c) => TextCellValue(c)).toList());
  }

  final bytes = excel.encode();
  if (bytes == null) return;
  final dir = await getTemporaryDirectory();
  final now = DateTime.now();
  final name = '悦和园巡查派单台账_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes);
  await Share.shareXFiles([XFile(file.path)], subject: name);
}

/// 物业内部派工单台账导出：字段照纸质派工单
Future<void> exportWorkOrdersExcel(List<WorkOrder> orders, {required String Function(String) userName}) async {
  final excel = Excel.createExcel();
  final sheet = excel['内部派工单台账'];
  excel.delete('Sheet1');

  final heads = <String>[
    '序号', '派工单号', 'No.', '房间号', '报修内容', '开单人', '接单人',
    '报修时间', '接单时间', '到现场时间', '完成情况', '完成时间',
    '产生费用(元)', '费用大写', '满意度', '业主签字', '现场照片数',
    '当前状态', '验收时间', '验收意见',
  ];
  sheet.appendRow([TextCellValue('物业内部派单系统 · 派工单台账（共 ${orders.length} 单）')]);
  sheet.appendRow(heads.map((h) => TextCellValue(h)).toList());

  final sorted = [...orders]..sort((a, b) => b.reportTime.compareTo(a.reportTime));
  int idx = 1;
  for (final o in sorted) {
    final row = <String>[
      '${idx++}', o.id, o.serial, o.room, o.content,
      userName(o.creatorId), userName(o.assigneeId),
      o.reportTime, o.acceptTime, o.arriveTime, o.result, o.finishTime,
      o.fee, o.feeUpper, o.satisfaction, o.ownerSign, '${o.photoCount}',
      kWoStatus[o.status]?.label ?? o.status, o.verifyTime, o.verifyNote,
    ];
    sheet.appendRow(row.map((c) => TextCellValue(c)).toList());
  }

  final bytes = excel.encode();
  if (bytes == null) return;
  final dir = await getTemporaryDirectory();
  final now = DateTime.now();
  final name = '悦和园内部派工单台账_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes);
  await Share.shareXFiles([XFile(file.path)], subject: name);
}
