/// 机动车查询 / 非机动车查询 —— 两个独立台账页，各自搜索、导入、导出、编辑
/// 入口见 vehicle_home_page.dart；数据各自独立（vehicles / nonmotorVehicles）
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../models.dart';
import '../store.dart';
import 'vehicle_excel.dart';

const _blue = Color(0xFF3D8BF2);
const _green = Color(0xFF1FB573);
const _orange = Color(0xFFE8912C);
const _card = Color(0xFF1A1D24);
const List<String> kVehicleCategories = ['月租车', '免费车', '临时车', '业主车', '访客车', '其他'];
const List<String> kNonmotorCategories = ['电动自行车', '三轮车', '自行车', '其他'];

// ============================================================
// 机动车查询页
// ============================================================
class VehicleQueryPage extends StatefulWidget {
  const VehicleQueryPage({super.key});
  @override
  State<VehicleQueryPage> createState() => _VehicleQueryPageState();
}

class _VehicleQueryPageState extends State<VehicleQueryPage> {
  final _ctrl = TextEditingController();
  bool _searched = false;
  String _lastKw = '';
  List<Vehicle> _hits = [];

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  void _doSearch() {
    final kw = _ctrl.text.trim();
    if (kw.isEmpty) {
      setState(() { _searched = false; _hits = []; _lastKw = ''; });
      return;
    }
    final k = kw.toLowerCase();
    final hits = context.read<AppStore>().vehicles.where((v) =>
        v.plateNumber.toLowerCase().contains(k) ||
        v.ownerName.toLowerCase().contains(k) ||
        v.phone.contains(kw) ||
        v.room.toLowerCase().contains(k)).take(200).toList();
    setState(() { _searched = true; _lastKw = kw; _hits = hits; });
  }

  Future<void> _import() async {
    final file = await pickLedgerFile(context);
    if (file == null) return;
    try {
      final rows = parseMotorLedger(await file.readAsBytes());
      if (rows.isEmpty) {
        _msg('未读取到有效车辆记录，请确认是机动车台账（含「车牌号」列）');
        return;
      }
      final r = context.read<AppStore>().importVehicles(rows);
      _msg('✅ 导入 ${rows.length} 条（新增 ${r['added']} / 补全 ${r['updated']}）');
      _doSearch();
    } catch (e) { _msg('导入失败：$e'); }
  }

  void _msg(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final isAdmin = store.me.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('机动车查询'), actions: [
        IconButton(tooltip: '台账列表', icon: const Icon(Icons.table_rows_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MotorListPage()))),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
        _searchPanel(
          ctrl: _ctrl, onSearch: _doSearch, onRegister: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const MotorEditPage())),
          onList: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MotorListPage())),
          onImport: _import, onExport: () async {
            if (store.vehicles.isEmpty) return _msg('台账为空，暂无可导出数据');
            await exportMotorLedger(store.vehicles);
          }, isAdmin: isAdmin,
        ),
        const SizedBox(height: 10),
        _notice(isAdmin, '你拥有车辆管理权限：可直接补录/修改车主姓名、电话、房号，保存即生效。',
            '车辆台账编辑仅限系统管理员，非管理员请联系管理员修改。'),
        const SizedBox(height: 14),
        if (!_searched) _empty('🚗', '输入车牌 / 车主 / 电话 / 房号后查询', '支持只输片段（如「京A518」「5-1」）\n查看全部车辆台账请点上方「台账列表」'),
        if (_searched && _hits.isEmpty) _empty('🔍', '未查询到「$_lastKw」', '机动车台账共 ${store.vehicles.length} 条 · 数据在，是关键字没匹配上'),
        if (_searched && _hits.isNotEmpty) ...[
          _section('机动车台账', '共 ${_hits.length} 条'),
          ..._hits.map((v) => _motorCard(context, v, isAdmin, _doSearch)),
        ],
        const SizedBox(height: 16),
        const Center(child: Text('机动车查询 · 悦和园物业', style: TextStyle(fontSize: 10, color: Colors.white30))),
      ]),
    );
  }
}

// ============================================================
// 非机动车查询页
// ============================================================
class NonmotorQueryPage extends StatefulWidget {
  const NonmotorQueryPage({super.key});
  @override
  State<NonmotorQueryPage> createState() => _NonmotorQueryPageState();
}

class _NonmotorQueryPageState extends State<NonmotorQueryPage> {
  final _ctrl = TextEditingController();
  bool _searched = false;
  String _lastKw = '';
  List<NonmotorVehicle> _hits = [];

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  void _doSearch() {
    final kw = _ctrl.text.trim();
    if (kw.isEmpty) {
      setState(() { _searched = false; _hits = []; _lastKw = ''; });
      return;
    }
    final k = kw.toLowerCase();
    final hits = context.read<AppStore>().nonmotorVehicles.where((v) =>
        v.plateNumber.toLowerCase().contains(k) ||
        v.selfCode.toLowerCase().contains(k) ||
        v.vehicleType.toLowerCase().contains(k) ||
        v.ownerName.toLowerCase().contains(k) ||
        v.phone.contains(kw) ||
        v.room.toLowerCase().contains(k)).take(200).toList();
    setState(() { _searched = true; _lastKw = kw; _hits = hits; });
  }

  Future<void> _import() async {
    final file = await pickLedgerFile(context);
    if (file == null) return;
    try {
      final rows = parseNonmotorLedger(await file.readAsBytes());
      if (rows.isEmpty) {
        _msg('未读取到有效记录，请确认是非机动车台账（含「车牌号码」列）');
        return;
      }
      final r = context.read<AppStore>().importNonmotorVehicles(rows);
      _msg('✅ 导入 ${rows.length} 条（新增 ${r['added']} / 补全 ${r['updated']}）');
      _doSearch();
    } catch (e) { _msg('导入失败：$e'); }
  }

  void _msg(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final isAdmin = store.me.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('非机动车查询'), actions: [
        IconButton(tooltip: '台账列表', icon: const Icon(Icons.table_rows_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NonmotorListPage()))),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
        _searchPanel(
          ctrl: _ctrl, onSearch: _doSearch, onRegister: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const NonmotorEditPage())),
          onList: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NonmotorListPage())),
          onImport: _import, onExport: () async {
            if (store.nonmotorVehicles.isEmpty) return _msg('台账为空，暂无可导出数据');
            await exportNonmotorLedger(store.nonmotorVehicles);
          }, isAdmin: isAdmin, hint: '输入车牌号码 / 自编编号 / 车主 / 电话 / 房号',
        ),
        const SizedBox(height: 10),
        _notice(isAdmin, '你拥有台账管理权限：可直接补录/修改信息，保存即生效。',
            '非机动车台账编辑仅限系统管理员，非管理员请联系管理员修改。'),
        const SizedBox(height: 14),
        if (!_searched) _empty('🛵', '输入车牌号码 / 车主 / 房号后查询', '支持只输片段（如「AY7323」「9-2」）\n查看全部台账请点上方「台账列表」'),
        if (_searched && _hits.isEmpty) _empty('🔍', '未查询到「$_lastKw」', '非机动车台账共 ${store.nonmotorVehicles.length} 条 · 试试只输车牌片段或房号片段'),
        if (_searched && _hits.isNotEmpty) ...[
          _section('非机动车台账', '共 ${_hits.length} 条'),
          ..._hits.map((v) => _nonmotorCard(context, v, isAdmin, _doSearch)),
        ],
        const SizedBox(height: 16),
        const Center(child: Text('非机动车查询 · 悦和园物业', style: TextStyle(fontSize: 10, color: Colors.white30))),
      ]),
    );
  }
}

// ============================================================
// 公共组件
// ============================================================
Future<File?> pickLedgerFile(BuildContext context) async {
  final way = await showModalBottomSheet<String>(
    context: context, backgroundColor: _card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Padding(padding: EdgeInsets.all(16), child: Text('选择台账 Excel 文件', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
      ListTile(leading: const Icon(Icons.wechat, color: _green), title: const Text('📱 从微信导入', style: TextStyle(color: Colors.white)),
        subtitle: const Text('微信收到台账后，在系统文件选择器里选「微信 / 来自微信」', style: TextStyle(fontSize: 11, color: Colors.white38)),
        onTap: () => Navigator.pop(ctx, 'pick')),
      ListTile(leading: const Icon(Icons.folder_open, color: _blue), title: const Text('📁 从手机文件导入', style: TextStyle(color: Colors.white)),
        onTap: () => Navigator.pop(ctx, 'pick')),
    ])));
  if (way == null) return null;
  File? file;
  try {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'xls'], withData: false);
    if (res != null && res.files.isNotEmpty && res.files.first.path != null) file = File(res.files.first.path!);
  } catch (_) {}
  if (file == null || !await file.exists()) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('未选择文件，导入取消')));
    return null;
  }
  return file;
}

Widget _searchPanel({
  required TextEditingController ctrl, required VoidCallback onSearch,
  required VoidCallback onRegister, required VoidCallback onList,
  required VoidCallback onImport, required VoidCallback onExport,
  required bool isAdmin, String hint = '输入车牌 / 车主 / 电话 / 房号',
}) => Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _blue.withOpacity(0.35))),
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    TextField(controller: ctrl, onSubmitted: (_) => onSearch(),
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 18),
        hintText: hint, hintStyle: const TextStyle(color: Colors.white30),
        filled: true, fillColor: Colors.white.withOpacity(0.05),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))),
    const SizedBox(height: 10),
    Wrap(spacing: 8, runSpacing: 8, children: [
      _mini('查询', onSearch, filled: true),
      _mini('+ 登记', onRegister),
      _mini('台账列表', onList),
      _mini('📥 导入', onImport, color: _green),
      _mini('📤 导出', onExport, color: _orange),
    ]),
  ]),
);

Widget _notice(bool isAdmin, String admin, String normal) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
  decoration: BoxDecoration(color: (isAdmin ? _green : _orange).withOpacity(0.1), borderRadius: BorderRadius.circular(10), border: Border.all(color: (isAdmin ? _green : _orange).withOpacity(0.3))),
  child: Text(isAdmin ? admin : normal, style: TextStyle(fontSize: 11, color: isAdmin ? const Color(0xFF6EE0AC) : const Color(0xFFF0AA2C))),
);

Widget _mini(String text, VoidCallback onTap, {Color color = _blue, bool filled = false}) => GestureDetector(
  onTap: onTap,
  child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(color: filled ? color : color.withOpacity(0.12), borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.5))),
    child: Text(text, style: TextStyle(fontSize: 11.5, color: filled ? Colors.white : color))),
);

Widget _empty(String icon, String title, String hint) => Container(
  padding: const EdgeInsets.symmetric(vertical: 54),
  child: Column(children: [
    Text(icon, style: const TextStyle(fontSize: 38)),
    const SizedBox(height: 10),
    Text(title, style: const TextStyle(fontSize: 14, color: Colors.white70)),
    const SizedBox(height: 8),
    Text(hint, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: Colors.white38, height: 1.5)),
  ]));

Widget _section(String title, String count) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Row(children: [
    Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
    const SizedBox(width: 8),
    Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)),
      child: Text(count, style: const TextStyle(fontSize: 10, color: Colors.white54))),
  ]));

Widget _row(String k, String v, {Color? valueColor}) => Padding(
  padding: const EdgeInsets.only(bottom: 5),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    SizedBox(width: 72, child: Text(k, style: const TextStyle(fontSize: 11.5, color: Colors.white38))),
    Expanded(child: Text(v.isEmpty ? '—' : v, style: TextStyle(fontSize: 12, color: valueColor ?? Colors.white70))),
  ]));

// ============================================================
// 机动车卡片 / 编辑
// ============================================================
Widget _motorCard(BuildContext context, Vehicle v, bool isAdmin, VoidCallback afterChange) => Container(
  margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _blue.withOpacity(0.3))),
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      Expanded(child: Text(v.plateNumber, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _blue, letterSpacing: 0.6))),
      if (isAdmin) GestureDetector(onTap: () => _confirmDelete(context, '将删除车辆 ${v.plateNumber} 及云端记录', () => context.read<AppStore>().deleteVehicle(v.pk), afterChange),
        child: Icon(Icons.delete_outline, size: 18, color: Colors.red.withOpacity(0.5))),
    ]),
    const SizedBox(height: 10),
    _row('车辆分类', v.vehicleType), _row('车主姓名', v.ownerName),
    _row('联系电话', v.phone), _row('地址/房号', v.room),
    const SizedBox(height: 10),
    Row(children: [
      if (v.ownerName.isEmpty || v.phone.isEmpty) const Text('信息待补全', style: TextStyle(fontSize: 11, color: _orange)),
      const Spacer(),
      GestureDetector(onTap: () => _editMotor(context, v, isAdmin, afterChange),
        child: Text(isAdmin ? '✎ 编辑' : '✎ 申请改', style: const TextStyle(fontSize: 12, color: _blue))),
    ]),
  ]));

void _editMotor(BuildContext context, Vehicle v, bool isAdmin, VoidCallback afterChange) {
  if (!isAdmin) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('车辆台账编辑仅限系统管理员，请联系管理员')));
    return;
  }
  // 车牌号可编辑（11-27 用户要求：车牌号码不能编辑 → 改为输入框）
  final plateC = TextEditingController(text: v.plateNumber);
  final ownerC = TextEditingController(text: v.ownerName);
  final phoneC = TextEditingController(text: v.phone);
  final roomC = TextEditingController(text: v.room);
  String type = v.vehicleType.isEmpty ? '月租车' : v.vehicleType;
  if (!kVehicleCategories.contains(type)) type = '其他';
  showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: _card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => Padding(padding: EdgeInsets.only(left: 18, right: 18, top: 18, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('编辑车辆信息', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
          const Spacer(),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        ]),
        const SizedBox(height: 8),
        const Text('车牌号', style: TextStyle(fontSize: 12, color: Colors.white54)),
        const SizedBox(height: 6),
        TextField(controller: plateC,
          style: const TextStyle(color: _blue, fontSize: 16, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            filled: true, fillColor: Colors.white,
            labelStyle: const TextStyle(color: Colors.white54),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          )),
        const SizedBox(height: 12),
        const Text('车辆分类', style: TextStyle(fontSize: 12, color: Colors.white54)),
        DropdownButtonFormField<String>(value: type, dropdownColor: _card,
          items: kVehicleCategories.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 13)))).toList(),
          onChanged: (x) => type = x ?? type,
          decoration: InputDecoration(filled: true, fillColor: Colors.white.withOpacity(0.05), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))),
        const SizedBox(height: 12),
        _input(ownerC, '车主姓名', '如 张三'), const SizedBox(height: 12),
        _input(phoneC, '联系电话', '如 13800000000', keyboard: TextInputType.phone), const SizedBox(height: 12),
        _input(roomC, '地址/房号', '如 7-2-1804'), const SizedBox(height: 16),
        SizedBox(width: double.infinity, height: 44, child: FilledButton(
          onPressed: () {
            final newPlate = plateC.text.trim();
            if (newPlate.isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('车牌号不能为空')));
              return;
            }
            if (_motorPlateExists(context.read<AppStore>(), newPlate, ignoreSelfPk: v.pk)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('车牌已存在，请检查')));
              return;
            }
            // pk = 规范化车牌号（vehiclePlateKey）；改车牌号 = 改 pk = 删旧 + 存新
            // 云端用 deleteVehicle(oldPk) + upsertVehicle(new)；本地同
            context.read<AppStore>().deleteVehicle(v.pk);
            context.read<AppStore>().upsertVehicle(v.copyWith(plateNumber: newPlate, vehicleType: type, ownerName: ownerC.text.trim(), phone: phoneC.text.trim(), room: roomC.text.trim()));
            Navigator.pop(ctx); afterChange();
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已更新：车牌号改为 $newPlate')));
          }, style: FilledButton.styleFrom(backgroundColor: _blue),
          child: const Text('保存修改'))),
      ])));
}

// ============================================================
// 非机动车卡片 / 编辑
// ============================================================
Widget _nonmotorCard(BuildContext context, NonmotorVehicle v, bool isAdmin, VoidCallback afterChange) => Container(
  margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _green.withOpacity(0.3))),
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      Expanded(child: Text(v.plateNumber.isEmpty ? (v.selfCode.isEmpty ? '未登记车牌' : v.selfCode) : v.plateNumber,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _green, letterSpacing: 0.6))),
      if (isAdmin) GestureDetector(onTap: () => _confirmDelete(context, '将删除台账记录 ${v.plateNumber}', () => context.read<AppStore>().deleteNonmotor(v.pk), afterChange),
        child: Icon(Icons.delete_outline, size: 18, color: Colors.red.withOpacity(0.5))),
    ]),
    const SizedBox(height: 10),
    _row('车辆类型', v.vehicleType), _row('自编编号', v.selfCode),
    _row('车主姓名', v.ownerName), _row('联系电话', v.phone), _row('地址/房号', v.room),
    const SizedBox(height: 10),
    Row(children: [
      if (v.ownerName.isEmpty || v.phone.isEmpty) const Text('信息待补全', style: TextStyle(fontSize: 11, color: _orange)),
      const Spacer(),
      GestureDetector(onTap: () => _editNonmotor(context, v, isAdmin, afterChange),
        child: Text(isAdmin ? '✎ 编辑' : '✎ 申请改', style: const TextStyle(fontSize: 12, color: _green))),
    ]),
  ]));

void _editNonmotor(BuildContext context, NonmotorVehicle v, bool isAdmin, VoidCallback afterChange) {
  if (!isAdmin) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('非机动车台账编辑仅限系统管理员，请联系管理员')));
    return;
  }
  // 车牌号/自编编号可编辑（11-27 用户要求）；pk 改 = 删旧 + 存新
  final plateC = TextEditingController(text: v.plateNumber);
  final selfC = TextEditingController(text: v.selfCode);
  final ownerC = TextEditingController(text: v.ownerName);
  final phoneC = TextEditingController(text: v.phone);
  final roomC = TextEditingController(text: v.room);
  String type = v.vehicleType.isEmpty ? '电动自行车' : v.vehicleType;
  if (!kNonmotorCategories.contains(type)) type = '其他';
  showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: _card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => Padding(padding: EdgeInsets.only(left: 18, right: 18, top: 18, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('编辑非机动车信息', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
          const Spacer(),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        ]),
        const SizedBox(height: 12),
        const Text('车辆类型', style: TextStyle(fontSize: 12, color: Colors.white54)),
        DropdownButtonFormField<String>(value: type, dropdownColor: _card,
          items: kNonmotorCategories.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 13)))).toList(),
          onChanged: (x) => type = x ?? type,
          decoration: InputDecoration(filled: true, fillColor: Colors.white.withOpacity(0.05), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))),
        const SizedBox(height: 12),
        _input(plateC, '车牌号码', '如 AY7323'), const SizedBox(height: 12),
        _input(selfC, '自编编号', '选填'), const SizedBox(height: 12),
        _input(ownerC, '车主姓名', '如 张三'), const SizedBox(height: 12),
        _input(phoneC, '联系电话', '如 13800000000', keyboard: TextInputType.phone), const SizedBox(height: 12),
        _input(roomC, '地址/房号', '如 7-2-1804'), const SizedBox(height: 16),
        SizedBox(width: double.infinity, height: 44, child: FilledButton(
          onPressed: () {
            final newPlate = plateC.text.trim();
            final newSelf = selfC.text.trim();
            if (newPlate.isEmpty && newSelf.isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('车牌号码与自编编号至少填一项')));
              return;
            }
            if (_nonmotorExists(context.read<AppStore>(), newPlate, newSelf, ignoreSelfPk: v.pk)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('车牌已存在，请检查')));
              return;
            }
            final newV = v.copyWith(vehicleType: type, plateNumber: newPlate, selfCode: newSelf, ownerName: ownerC.text.trim(), phone: phoneC.text.trim(), room: roomC.text.trim());
            // 改车牌号/自编编号 = pk 变 → 删旧 + 存新
            if (newV.pk != v.pk) {
              context.read<AppStore>().deleteNonmotor(v.pk);
            }
            context.read<AppStore>().upsertNonmotor(newV);
            Navigator.pop(ctx); afterChange();
            final label = newPlate.isNotEmpty ? '车牌号改为 $newPlate' : '自编编号改为 $newSelf';
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已更新：$label')));
          }, style: FilledButton.styleFrom(backgroundColor: _green),
          child: const Text('保存修改'))),
      ])));
}

void _confirmDelete(BuildContext context, String content, VoidCallback onConfirm, VoidCallback afterChange) {
  showDialog(context: context, builder: (d) => AlertDialog(
    title: const Text('确认删除'), content: Text(content),
    actions: [
      TextButton(onPressed: () => Navigator.pop(d), child: const Text('取消')),
      TextButton(onPressed: () { onConfirm(); Navigator.pop(d); afterChange(); }, child: const Text('删除', style: TextStyle(color: Colors.red))),
    ]));
}

Widget _input(TextEditingController c, String label, String hint, {TextInputType keyboard = TextInputType.text}) => TextField(
  controller: c, keyboardType: keyboard,
  style: const TextStyle(color: Colors.white, fontSize: 13),
  decoration: InputDecoration(labelText: label, hintText: hint, filled: true,
    fillColor: Colors.white.withOpacity(0.05),
    labelStyle: const TextStyle(color: Colors.white54), hintStyle: const TextStyle(color: Colors.white30),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none)),
);

// ============================================================
// 台账列表（全量 + 筛选 + 各自导出）
// ============================================================
class MotorListPage extends StatefulWidget {
  const MotorListPage({super.key});
  @override
  State<MotorListPage> createState() => _MotorListPageState();
}
class _MotorListPageState extends State<MotorListPage> {
  final _ctrl = TextEditingController();
  String _kw = '';
  bool _selMode = false;
  final Set<String> _selected = <String>{};
  bool _batchConfirm = false;
  @override void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final k = _kw.toLowerCase();
    final list = store.vehicles.where((v) => k.isEmpty || v.plateNumber.toLowerCase().contains(k) ||
      v.ownerName.toLowerCase().contains(k) || v.phone.contains(_kw) || v.room.toLowerCase().contains(k)).toList();
    final isAdmin = store.me.isAdmin;

    void _toggleSel(String pk) {
      setState(() {
        if (_selected.contains(pk)) _selected.remove(pk); else _selected.add(pk);
      });
    }

    return Scaffold(appBar: AppBar(title: Text(_selMode ? '已选 ${_selected.length} 条' : '机动车台账列表'), actions: [
      if (_selMode) ...[
        IconButton(tooltip: '全选/取消', icon: Icon(_selected.length == list.length ? Icons.deselect : Icons.select_all), onPressed: () => setState(() {
          if (_selected.length == list.length) _selected.clear();
          else _selected.addAll(list.map((v) => v.pk));
        })),
        IconButton(tooltip: '退出多选', icon: const Icon(Icons.close), onPressed: () => setState(() {
          _selMode = false; _selected.clear(); _batchConfirm = false;
        })),
      ] else ...[
        IconButton(tooltip: '导出Excel', icon: const Icon(Icons.file_download_outlined), onPressed: () async {
          if (store.vehicles.isEmpty) return;
          await exportMotorLedger(store.vehicles);
        }),
        IconButton(tooltip: '多选删除/导出', icon: const Icon(Icons.checklist_outlined), onPressed: () => setState(() {
          _selMode = true; _selected.clear(); _batchConfirm = false;
        })),
        IconButton(tooltip: '登记车辆', icon: const Icon(Icons.add), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MotorEditPage()))),
      ],
    ]), body: Column(children: [
      _listFilter(_ctrl, (v) => setState(() => _kw = v.trim()), '筛选车牌 / 车主 / 电话 / 房号'),
      if (_selMode)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _selected.isEmpty ? null : () async {
                final picked = store.vehicles.where((v) => _selected.contains(v.pk)).toList();
                await exportMotorLedger(picked);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出 ${picked.length} 条')));
              },
              icon: const Icon(Icons.file_download_outlined, size: 17),
              label: Text('导出选中 ${_selected.length} 条'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 42), foregroundColor: const Color(0xFF6EE0AC), side: const BorderSide(color: Color(0xFF1FB573))),
            )),
            const SizedBox(height: 8),
            if (!isAdmin)
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('删除车辆仅系统管理员可用', style: TextStyle(fontSize: 11, color: Colors.white38)))
            else if (!_batchConfirm)
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: _selected.isEmpty ? null : () => setState(() => _batchConfirm = true),
                icon: const Icon(Icons.delete_outline, size: 17),
                label: Text('删除选中 ${_selected.length} 条'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80))),
              ))
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFF8A80).withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFF8A80))),
                child: Column(children: [
                  const Text('删除后车辆及云端记录将永久消失，确定吗？', style: TextStyle(fontSize: 12, color: Color(0xFFFFCDD2))),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: OutlinedButton(onPressed: () => setState(() => _batchConfirm = false), child: const Text('取消'))),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
                      onPressed: () {
                        final ids = List<String>.from(_selected);
                        setState(() { _selected.clear(); _batchConfirm = false; });
                        for (final id in ids) { store.deleteVehicle(id); }
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已删除 ${ids.length} 条')));
                      },
                      child: const Text('确认删除'),
                    )),
                  ]),
                ]),
              ),
          ]),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: store.vehicles.isEmpty ? null : () async {
              await exportMotorLedger(store.vehicles);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('全量台账已导出')));
            },
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('导出全量台账 Excel'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white),
          )),
        ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('共 ${list.length} 条', style: const TextStyle(fontSize: 11.5, color: Colors.white54))),
      Expanded(child: list.isEmpty ? const Center(child: Text('暂无机动车台账，点右上角 ＋ 登记或「导入」', style: TextStyle(fontSize: 12, color: Colors.white38)))
        : ListView.builder(itemCount: list.length, itemBuilder: (ctx, i) {
            final v = list[i];
            final card = Container(margin: const EdgeInsets.fromLTRB(14, 8, 14, 0), padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(13), border: Border.all(color: _blue.withOpacity(0.25))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(v.plateNumber, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _blue)),
                  const Spacer(),
                  if (!isAdmin)
                    const SizedBox.shrink()
                  else
                    GestureDetector(onTap: () => _confirmDelete(context, '将删除车辆 ${v.plateNumber}', () => context.read<AppStore>().deleteVehicle(v.pk), () {}),
                      child: Icon(Icons.delete_outline, size: 18, color: Colors.red.withOpacity(0.5))),
                ]),
                const SizedBox(height: 7),
                Text('${v.vehicleType.isEmpty ? '—' : v.vehicleType} · ${v.ownerName.isEmpty ? '车主未登记' : v.ownerName} · ${v.phone.isEmpty ? '电话未登记' : v.phone}',
                    style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
                const SizedBox(height: 3),
                Text('房号 ${v.room.isEmpty ? '—' : v.room}', style: const TextStyle(fontSize: 11.5, color: Colors.white38)),
              ]));
            if (!_selMode) return card;
            return Stack(children: [
              card,
              Positioned(right: 16, top: 14, child: Checkbox(
                value: _selected.contains(v.pk),
                onChanged: (_) => _toggleSel(v.pk),
                activeColor: _blue,
              )),
            ]);
          })),
    ]));
  }
}

class NonmotorListPage extends StatefulWidget {
  const NonmotorListPage({super.key});
  @override
  State<NonmotorListPage> createState() => _NonmotorListPageState();
}
class _NonmotorListPageState extends State<NonmotorListPage> {
  final _ctrl = TextEditingController();
  String _kw = '';
  bool _selMode = false;
  final Set<String> _selected = <String>{};
  bool _batchConfirm = false;
  @override void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final k = _kw.toLowerCase();
    final list = store.nonmotorVehicles.where((v) => k.isEmpty || v.plateNumber.toLowerCase().contains(k) ||
      v.selfCode.toLowerCase().contains(k) || v.ownerName.toLowerCase().contains(k) ||
      v.phone.contains(_kw) || v.room.toLowerCase().contains(k)).toList();
    final isAdmin = store.me.isAdmin;

    void _toggleSel(String pk) {
      setState(() {
        if (_selected.contains(pk)) _selected.remove(pk); else _selected.add(pk);
      });
    }

    return Scaffold(appBar: AppBar(title: Text(_selMode ? '已选 ${_selected.length} 条' : '非机动车台账列表'), actions: [
      if (_selMode) ...[
        IconButton(tooltip: '全选/取消', icon: Icon(_selected.length == list.length ? Icons.deselect : Icons.select_all), onPressed: () => setState(() {
          if (_selected.length == list.length) _selected.clear();
          else _selected.addAll(list.map((v) => v.pk));
        })),
        IconButton(tooltip: '退出多选', icon: const Icon(Icons.close), onPressed: () => setState(() {
          _selMode = false; _selected.clear(); _batchConfirm = false;
        })),
      ] else ...[
        IconButton(tooltip: '导出Excel', icon: const Icon(Icons.file_download_outlined), onPressed: () async {
          if (store.nonmotorVehicles.isEmpty) return;
          await exportNonmotorLedger(store.nonmotorVehicles);
        }),
        IconButton(tooltip: '多选删除/导出', icon: const Icon(Icons.checklist_outlined), onPressed: () => setState(() {
          _selMode = true; _selected.clear(); _batchConfirm = false;
        })),
        IconButton(tooltip: '登记', icon: const Icon(Icons.add), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NonmotorEditPage()))),
      ],
    ]), body: Column(children: [
      _listFilter(_ctrl, (v) => setState(() => _kw = v.trim()), '筛选车牌 / 自编编号 / 车主 / 房号'),
      if (_selMode)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _selected.isEmpty ? null : () async {
                final picked = store.nonmotorVehicles.where((v) => _selected.contains(v.pk)).toList();
                await exportNonmotorLedger(picked);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出 ${picked.length} 条')));
              },
              icon: const Icon(Icons.file_download_outlined, size: 17),
              label: Text('导出选中 ${_selected.length} 条'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 42), foregroundColor: const Color(0xFF6EE0AC), side: const BorderSide(color: Color(0xFF1FB573))),
            )),
            const SizedBox(height: 8),
            if (!isAdmin)
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('删除车辆仅系统管理员可用', style: TextStyle(fontSize: 11, color: Colors.white38)))
            else if (!_batchConfirm)
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: _selected.isEmpty ? null : () => setState(() => _batchConfirm = true),
                icon: const Icon(Icons.delete_outline, size: 17),
                label: Text('删除选中 ${_selected.length} 条'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80))),
              ))
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFF8A80).withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFF8A80))),
                child: Column(children: [
                  const Text('删除后车辆及云端记录将永久消失，确定吗？', style: TextStyle(fontSize: 12, color: Color(0xFFFFCDD2))),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: OutlinedButton(onPressed: () => setState(() => _batchConfirm = false), child: const Text('取消'))),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
                      onPressed: () {
                        final ids = List<String>.from(_selected);
                        setState(() { _selected.clear(); _batchConfirm = false; });
                        for (final id in ids) { store.deleteNonmotor(id); }
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已删除 ${ids.length} 条')));
                      },
                      child: const Text('确认删除'),
                    )),
                  ]),
                ]),
              ),
          ]),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: store.nonmotorVehicles.isEmpty ? null : () async {
              await exportNonmotorLedger(store.nonmotorVehicles);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('全量台账已导出')));
            },
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('导出全量台账 Excel'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white),
          )),
        ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('共 ${list.length} 条', style: const TextStyle(fontSize: 11.5, color: Colors.white54))),
      Expanded(child: list.isEmpty ? const Center(child: Text('暂无非机动车台账，点右上角 ＋ 登记或「导入」', style: TextStyle(fontSize: 12, color: Colors.white38)))
        : ListView.builder(itemCount: list.length, itemBuilder: (ctx, i) {
            final v = list[i];
            final card = Container(margin: const EdgeInsets.fromLTRB(14, 8, 14, 0), padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(13), border: Border.all(color: _green.withOpacity(0.25))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(v.plateNumber.isEmpty ? (v.selfCode.isEmpty ? '未登记' : v.selfCode) : v.plateNumber,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _green)),
                  const Spacer(),
                  if (!isAdmin)
                    const SizedBox.shrink()
                  else
                    GestureDetector(onTap: () => _confirmDelete(context, '将删除台账 ${v.plateNumber}', () => context.read<AppStore>().deleteNonmotor(v.pk), () {}),
                      child: Icon(Icons.delete_outline, size: 18, color: Colors.red.withOpacity(0.5))),
                ]),
                const SizedBox(height: 7),
                Text('${v.vehicleType.isEmpty ? '—' : v.vehicleType} · ${v.ownerName.isEmpty ? '车主未登记' : v.ownerName} · ${v.phone.isEmpty ? '电话未登记' : v.phone}',
                    style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
                const SizedBox(height: 3),
                Text('房号 ${v.room.isEmpty ? '—' : v.room}', style: const TextStyle(fontSize: 11.5, color: Colors.white38)),
              ]));
            if (!_selMode) return card;
            return Stack(children: [
              card,
              Positioned(right: 16, top: 14, child: Checkbox(
                value: _selected.contains(v.pk),
                onChanged: (_) => _toggleSel(v.pk),
                activeColor: _green,
              )),
            ]);
          })),
    ]));
  }
}

Widget _listFilter(TextEditingController ctrl, ValueChanged<String> onChange, String hint) => Padding(
  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8), child: TextField(
    controller: ctrl, onChanged: onChange,
    style: const TextStyle(color: Colors.white, fontSize: 13),
    decoration: InputDecoration(prefixIcon: const Icon(Icons.search, size: 18, color: Colors.white54),
      hintText: hint, hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
      filled: true, fillColor: _card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))));

// ============================================================
// 登记车辆（管理员）
// ============================================================
class MotorEditPage extends StatefulWidget {
  const MotorEditPage({super.key});
  @override
  State<MotorEditPage> createState() => _MotorEditPageState();
}
class _MotorEditPageState extends State<MotorEditPage> {
  final _plate = TextEditingController(), _owner = TextEditingController(), _phone = TextEditingController(), _room = TextEditingController();
  String _type = '月租车';
  @override void dispose() { _plate.dispose(); _owner.dispose(); _phone.dispose(); _room.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppStore>().me;
    // 登记车辆不需要管理员，只要开通「车辆管理」版块即可（canUse modVehicle）
    final canRegister = me.canUse(modVehicle);
    return Scaffold(appBar: AppBar(title: const Text('登记机动车')), body: ListView(padding: const EdgeInsets.all(16), children: [
      if (!canRegister) Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: _orange.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
        child: const Text('当前账号未开通「车辆管理」权限，请联系管理员在「系统管理 → 人员管理」开通后再录入', style: TextStyle(fontSize: 12, color: Color(0xFFF0AA2C)))),
      const SizedBox(height: 10),
      _formField(_plate, '车牌号 *', '如 京A·12345'), const SizedBox(height: 14),
      const Text('车辆分类', style: TextStyle(fontSize: 12, color: Colors.white54)), const SizedBox(height: 6),
      DropdownButtonFormField<String>(value: _type, dropdownColor: _card,
        items: kVehicleCategories.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 13)))).toList(),
        onChanged: canRegister ? (v) => setState(() => _type = v ?? _type) : null,
        decoration: InputDecoration(filled: true, fillColor: Colors.white.withOpacity(0.05), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))),
      const SizedBox(height: 14),
      _formField(_owner, '车主姓名', '如 张三'), const SizedBox(height: 14),
      _formField(_phone, '联系电话', '如 13800000000', keyboard: TextInputType.phone), const SizedBox(height: 14),
      _formField(_room, '地址/房号', '如 7-2-1804'), const SizedBox(height: 24),
      SizedBox(width: double.infinity, height: 45, child: FilledButton(
        onPressed: canRegister ? () {
          if (_plate.text.trim().length < 5) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写有效车牌号')));
            return;
          }
          if (_motorPlateExists(context.read<AppStore>(), _plate.text.trim())) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('车牌已存在，请检查')));
            return;
          }
          context.read<AppStore>().upsertVehicle(Vehicle(
            plateNumber: _plate.text.trim(), vehicleType: _type,
            ownerName: _owner.text.trim(), phone: _phone.text.trim(), room: _room.text.trim(),
            registerDate: DateTime.now().toIso8601String().substring(0, 10)));
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已保存')));
        } : null, style: FilledButton.styleFrom(backgroundColor: _blue), child: const Text('保存'))),
    ]));
  }
}

class NonmotorEditPage extends StatefulWidget {
  const NonmotorEditPage({super.key});
  @override
  State<NonmotorEditPage> createState() => _NonmotorEditPageState();
}
class _NonmotorEditPageState extends State<NonmotorEditPage> {
  final _plate = TextEditingController(), _self = TextEditingController(), _owner = TextEditingController(), _phone = TextEditingController(), _room = TextEditingController();
  String _type = '电动自行车';
  @override void dispose() { _plate.dispose(); _self.dispose(); _owner.dispose(); _phone.dispose(); _room.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppStore>().me;
    // 登记非机动车不需要管理员，只要开通「车辆管理」版块即可
    final canRegister = me.canUse(modVehicle);
    return Scaffold(appBar: AppBar(title: const Text('登记非机动车')), body: ListView(padding: const EdgeInsets.all(16), children: [
      if (!canRegister) Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: _orange.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
        child: const Text('当前账号未开通「车辆管理」权限，请联系管理员在「系统管理 → 人员管理」开通后再录入', style: TextStyle(fontSize: 12, color: Color(0xFFF0AA2C)))),
      const SizedBox(height: 10),
      const Text('车辆类型', style: TextStyle(fontSize: 12, color: Colors.white54)), const SizedBox(height: 6),
      DropdownButtonFormField<String>(value: _type, dropdownColor: _card,
        items: kNonmotorCategories.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 13)))).toList(),
        onChanged: canRegister ? (v) => setState(() => _type = v ?? _type) : null,
        decoration: InputDecoration(filled: true, fillColor: Colors.white.withOpacity(0.05), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none))),
      const SizedBox(height: 14),
      _formField(_plate, '车牌号码', '如 AY7323'), const SizedBox(height: 14),
      _formField(_self, '自编编号', '选填'), const SizedBox(height: 14),
      _formField(_owner, '车主姓名', '如 张三'), const SizedBox(height: 14),
      _formField(_phone, '联系电话', '如 13800000000', keyboard: TextInputType.phone), const SizedBox(height: 14),
      _formField(_room, '地址/房号', '如 7-2-1804'), const SizedBox(height: 24),
      SizedBox(width: double.infinity, height: 45, child: FilledButton(
        onPressed: canRegister ? () {
          if (_plate.text.trim().isEmpty && _self.text.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写车牌号码或自编编号')));
            return;
          }
          if (_nonmotorExists(context.read<AppStore>(), _plate.text.trim(), _self.text.trim())) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('车牌已存在，请检查')));
            return;
          }
          context.read<AppStore>().upsertNonmotor(NonmotorVehicle(
            vehicleType: _type, plateNumber: _plate.text.trim(), selfCode: _self.text.trim(),
            ownerName: _owner.text.trim(), phone: _phone.text.trim(), room: _room.text.trim(),
            importedAt: DateTime.now().toIso8601String()));
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已保存')));
        } : null, style: FilledButton.styleFrom(backgroundColor: _green), child: const Text('保存'))),
    ]));
  }
}

Widget _formField(TextEditingController c, String label, String hint, {TextInputType keyboard = TextInputType.text}) => TextField(
  controller: c, keyboardType: keyboard, style: const TextStyle(color: Colors.white, fontSize: 13),
  decoration: InputDecoration(labelText: label, hintText: hint, filled: true, fillColor: Colors.white.withOpacity(0.05),
    labelStyle: const TextStyle(color: Colors.white54), hintStyle: const TextStyle(color: Colors.white30),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none)),
);

// 车牌去重校验：输入的车牌（或车牌+自编组合）是否已存在
// 用 vehiclePlateKey 规范化比较（容错大小写/间隔符/全角），ignoreSelfPk 为当前记录 pk（编辑时排除自己）
bool _motorPlateExists(AppStore store, String plate, {String? ignoreSelfPk}) {
  final pk = vehiclePlateKey(plate);
  if (pk.isEmpty) return false;
  return store.vehicles.any((v) => v.pk == pk && v.pk != ignoreSelfPk);
}

bool _nonmotorExists(AppStore store, String plate, String self, {String? ignoreSelfPk}) {
  final p = vehiclePlateKey(plate);
  final s = vehiclePlateKey(self);
  if (p.isNotEmpty) {
    if (store.nonmotorVehicles.any((v) => v.pk == p && v.pk != ignoreSelfPk)) return true;
  }
  if (s.isNotEmpty) {
    final spk = 'SELF-' + s;
    if (store.nonmotorVehicles.any((v) => v.pk == spk && v.pk != ignoreSelfPk)) return true;
  }
  return false;
}
