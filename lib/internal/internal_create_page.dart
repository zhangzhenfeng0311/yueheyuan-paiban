/// 客服开派工单：照纸质单字段（房间号 / 报修时间 / 报修内容 / 接单人）

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';
import '../datepickers.dart';

class InternalCreatePage extends StatefulWidget {
  const InternalCreatePage({super.key});
  @override
  State<InternalCreatePage> createState() => _InternalCreatePageState();
}

class _InternalCreatePageState extends State<InternalCreatePage> {
  final _room = TextEditingController();
  final _content = TextEditingController();
  String _reportDate = '';
  String _reportTime = '09:41';
  String? _dept;
  String? _assignee;
  List<String> _photos = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _reportDate = '${now.year}-${_p(now.month)}-${_p(now.day)}';
    _reportTime = '${_p(now.hour)}:${_p(now.minute)}';
  }

  String _p(int n) => n.toString().padLeft(2, '0');

  void _pickDate() async {
    final d = await cnPickDate(context, initialDate: DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime(2030));
    if (d != null) setState(() => _reportDate = '${d.year}-${_p(d.month)}-${_p(d.day)}');
  }

  void _pickTime() async {
    final t = await cnPickTime(context, initialTime: TimeOfDay.now());
    if (t != null) setState(() => _reportTime = '${_p(t.hour)}:${_p(t.minute)}');
  }

  void _submit() {
    if (_room.text.trim().isEmpty) return _toast('请填写房间号');
    if (_content.text.trim().isEmpty) return _toast('请填写报修内容');
    if (_dept == null) return _toast('请选择接单部门');
    if (_assignee == null) return _toast('请选择接单人');
    final store = context.read<AppStore>();
    final id = store.nextOrderId();
    final seq = int.tryParse(id.split('-').last) ?? 1;
    store.addWorkOrder(WorkOrder(
      id: id,
      serial: 'No.${(650 + seq).toString().padLeft(7, '0')}',
      room: _room.text.trim(),
      content: _content.text.trim(),
      creatorId: store.currentUserId,
      assigneeId: _assignee!,
      reportTime: '$_reportDate $_reportTime',
      status: woPending,
      photoCount: _photos.length,
      photoPaths: const [],          // 完工照由接单人提交时写入
      reportPhotoPaths: _photos,     // 下单时报修现场照（前后对比用）
    ));
    _toast('派工单已开出，等接单人接单');
    _room.clear();
    _content.clear();
    setState(() { _dept = null; _assignee = null; _photos = []; });
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final assignees = _dept == null ? <AppUser>[] : store.usersOfDept(_dept!);
    return Scaffold(
      appBar: AppBar(title: const Text('开派工单')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF3D8BF2).withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF3D8BF2).withOpacity(0.3))), child: const Text('派工单号由系统自动生成，开单人为当前登录人。接单人不用再跑前台领单。', style: TextStyle(fontSize: 12, color: Color(0xFFA9CCFF)))),
        const SizedBox(height: 14),
        _card([
          _input('房间号 *', _room, '如：5号楼2单元301'),
          _row('报修日期', TextButton(onPressed: _pickDate, child: Text(_reportDate, style: const TextStyle(color: Colors.white)))),
          _row('报修时间', TextButton(onPressed: _pickTime, child: Text(_reportTime, style: const TextStyle(color: Colors.white)))),
        ]),
        _card([
          _input('报修内容 *', _content, '业主报修 / 发现问题，写清楚', maxLines: 3),
          const SizedBox(height: 8),
          PhotoPickerWidget(
            paths: _photos,
            label: '现场照片',
            kind: 'orders',
            metaBuilder: () => PhotoMeta(
              project: '金海燕物业悦和园项目 · 派工单',
              location: _room.text.trim(),
              shooter: store.me.name,
              note: _content.text.trim(),
            ),
            onChanged: (v) => setState(() => _photos = v),
          ),
        ]),
        _card([
          _dropdown('接单部门 *', _dept, kDepts.map((d) => (d.code, d.label)).toList(), (v) => setState(() { _dept = v; _assignee = null; })),
          _dropdown('接单人 *', _assignee, assignees.map((u) => (u.id, u.name)).toList(), (v) => setState(() => _assignee = v)),
        ]),
        const SizedBox(height: 8),
        FilledButton(onPressed: _submit, child: const Text('提交派工单')),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _card(List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
        child: Column(children: children),
      );
  Widget _row(String label, Widget right) => Row(children: [SizedBox(width: 84, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70))), Expanded(child: Align(alignment: Alignment.centerRight, child: right))]);
  Widget _input(String label, TextEditingController c, String hint, {int maxLines = 1}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 84, child: Padding(padding: const EdgeInsets.only(top: 12), child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70)))),
          Expanded(child: TextField(controller: c, maxLines: maxLines, decoration: InputDecoration(hintText: hint))),
        ]),
      );
  Widget _dropdown(String label, String? value, List<(String, String)> items, Function(String?) onChanged) => Row(children: [
        SizedBox(width: 84, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70))),
        Expanded(child: DropdownButton<String>(
          value: value, hint: Text('请选择', style: TextStyle(color: Colors.white38, fontSize: 13)),
          isExpanded: true, dropdownColor: const Color(0xFF1A1D24),
          items: items.map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2, style: const TextStyle(fontSize: 13)))).toList(),
          onChanged: onChanged,
        )),
      ]);
}
