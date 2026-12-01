/// 车辆双台账 Excel 导出（列头与小程序导出表一致）
/// 导入解析在 vehicle_parse.dart（纯 Dart，可独立测试）
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models.dart';

export 'vehicle_parse.dart';

Future<void> _writeAndShare(Excel excel, String baseName) async {
  final bytes = excel.encode();
  if (bytes == null) return;
  final dir = await getTemporaryDirectory();
  final now = DateTime.now();
  final name = '${baseName}_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes);
  await Share.shareXFiles([XFile(file.path)], subject: name);
}

Future<void> exportMotorLedger(List<Vehicle> list) async {
  final excel = Excel.createExcel();
  final sheet = excel['车辆台账'];
  excel.delete('Sheet1');
  sheet.appendRow(['车牌号', '车辆分类', '车主姓名', '联系电话', '地址/房号']
      .map((h) => TextCellValue(h)).toList());
  final sorted = [...list]..sort((a, b) => a.plateNumber.compareTo(b.plateNumber));
  for (final v in sorted) {
    sheet.appendRow([v.plateNumber, v.vehicleType, v.ownerName, v.phone, v.room]
        .map((c) => TextCellValue(c)).toList());
  }
  await _writeAndShare(excel, '悦和园机动车台账');
}

Future<void> exportNonmotorLedger(List<NonmotorVehicle> list) async {
  final excel = Excel.createExcel();
  final sheet = excel['非机动车台账'];
  excel.delete('Sheet1');
  sheet.appendRow(['车辆类型', '车牌号码', '自编编号', '车主姓名', '联系电话', '地址/房号', '照片']
      .map((h) => TextCellValue(h)).toList());
  final sorted = [...list]..sort((a, b) => a.plateNumber.compareTo(b.plateNumber));
  for (final v in sorted) {
    sheet.appendRow([v.vehicleType, v.plateNumber, v.selfCode, v.ownerName, v.phone, v.room, v.photo]
        .map((c) => TextCellValue(c)).toList());
  }
  await _writeAndShare(excel, '悦和园非机动车台账');
}
