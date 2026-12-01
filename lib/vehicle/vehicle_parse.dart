/// 纯解析逻辑（不依赖 Flutter，便于独立测试）
/// 机动车 5 列 / 非机动车 7 列，列头与小程序导出表一致
import 'package:excel/excel.dart';

import '../models.dart';
import '../xlsx_compat.dart';

const _plateKeys = ['车牌号', '车牌号码', '车牌', '牌照号', '牌照'];
const _motorTypeKeys = ['车辆分类', '车辆类型', '类型', '分类'];
const _nmTypeKeys = ['车辆类型', '类型', '分类'];
const _selfCodeKeys = ['自编编号', '自编号', '编号'];
const _ownerKeys = ['车主姓名', '业主姓名', '用户名称', '车主', '业主', '姓名'];
const _phoneKeys = ['联系电话', '电话', '手机号', '手机'];
const _roomKeys = ['地址/房号', '地址房号', '房号', '房间号', '房间编号', '地址'];
const _photoKeys = ['照片', '图片'];

List<int> _findCols(List<String> heads, List<String> aliases) {
  final out = <int>[];
  for (final a in aliases) {
    for (var i = 0; i < heads.length; i++) {
      if (heads[i] == a && !out.contains(i)) out.add(i);
    }
  }
  if (out.isEmpty) {
    for (final a in aliases) {
      for (var i = 0; i < heads.length; i++) {
        if (heads[i].contains(a) && !out.contains(i)) out.add(i);
      }
    }
  }
  return out;
}

int _findCol(List<String> heads, List<String> aliases) {
  final all = _findCols(heads, aliases);
  return all.isEmpty ? -1 : all.first;
}

String _cell(List<Data?> row, int col) {
  if (col < 0 || col >= row.length) return '';
  return (row[col]?.value?.toString() ?? '').replaceAll(RegExp(r'\.0$'), '').trim();
}

int? _findHeader(Sheet sheet, List<String> primaryKeys) {
  final max = sheet.maxRows < 10 ? sheet.maxRows : 10;
  for (var i = 0; i < max; i++) {
    final heads = sheet.row(i).map((d) => (d?.value?.toString() ?? '').trim()).toList();
    if (_findCol(heads, primaryKeys) >= 0) return i;
  }
  return null;
}

Sheet? _openSheet(List<int> bytes, {required bool nonmotor}) {
  final excel = Excel.decodeBytes(normalizeXlsxForExcel(bytes));
  final keys = nonmotor ? ['车牌号码', '车牌号'] : _plateKeys;
  for (final s in excel.sheets.values) {
    if (_findHeader(s, keys) != null) return s;
  }
  return null;
}

List<Vehicle> parseMotorLedger(List<int> bytes) {
  final sheet = _openSheet(bytes, nonmotor: false);
  if (sheet == null) return [];
  final hi = _findHeader(sheet, _plateKeys)!;
  final heads = sheet.row(hi).map((d) => (d?.value?.toString() ?? '').trim()).toList();
  final plateCols = _findCols(heads, _plateKeys);
  final cType = _findCol(heads, _motorTypeKeys);
  final cOwner = _findCol(heads, _ownerKeys);
  final cPhone = _findCol(heads, _phoneKeys);
  final cRoom = _findCol(heads, _roomKeys);
  final seen = <String>{};
  final out = <Vehicle>[];
  final stamp = DateTime.now().toIso8601String();
  for (var i = hi + 1; i < sheet.maxRows; i++) {
    final row = sheet.row(i);
    final type = cType >= 0 ? _cell(row, cType) : '';
    final owner = cOwner >= 0 ? _cell(row, cOwner) : '';
    final phone = cPhone >= 0 ? _cell(row, cPhone) : '';
    final room = cRoom >= 0 ? _cell(row, cRoom) : '';
    for (final pc in plateCols) {
      final plate = _cell(row, pc);
      if (plate.length < 5) continue;
      final key = vehiclePlateKey(plate);
      if (key.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      out.add(Vehicle(
        id: key, plateNumber: plate, vehicleType: type,
        ownerName: owner, phone: phone, room: room,
        registerDate: stamp.substring(0, 10), importedAt: stamp,
      ));
    }
  }
  return out;
}

List<NonmotorVehicle> parseNonmotorLedger(List<int> bytes) {
  final sheet = _openSheet(bytes, nonmotor: true);
  if (sheet == null) return [];
  final hi = _findHeader(sheet, ['车牌号码', '车牌号'])!;
  final heads = sheet.row(hi).map((d) => (d?.value?.toString() ?? '').trim()).toList();
  final plateCols = _findCols(heads, _plateKeys);
  final cType = _findCol(heads, _nmTypeKeys);
  final cSelf = _findCol(heads, _selfCodeKeys);
  final cOwner = _findCol(heads, _ownerKeys);
  final cPhone = _findCol(heads, _phoneKeys);
  final cRoom = _findCol(heads, _roomKeys);
  final cPhoto = _findCol(heads, _photoKeys);
  final seen = <String>{};
  final out = <NonmotorVehicle>[];
  final stamp = DateTime.now().toIso8601String();
  for (var i = hi + 1; i < sheet.maxRows; i++) {
    final row = sheet.row(i);
    final type = cType >= 0 ? _cell(row, cType) : '';
    final self = cSelf >= 0 ? _cell(row, cSelf) : '';
    final owner = cOwner >= 0 ? _cell(row, cOwner) : '';
    final phone = cPhone >= 0 ? _cell(row, cPhone) : '';
    final room = cRoom >= 0 ? _cell(row, cRoom) : '';
    final photo = cPhoto >= 0 ? _cell(row, cPhoto) : '';
    for (final pc in plateCols) {
      final plate = _cell(row, pc);
      if (plate.length < 4 && self.isEmpty) continue;
      final key = plate.isNotEmpty
          ? vehiclePlateKey(plate)
          : (self.isNotEmpty ? 'SELF-' + vehiclePlateKey(self) : '');
      if (key.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      out.add(NonmotorVehicle(
        id: key, vehicleType: type, plateNumber: plate, selfCode: self,
        ownerName: owner, phone: phone, room: room, photo: photo, importedAt: stamp,
      ));
    }
  }
  return out;
}
