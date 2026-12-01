/// 新建派单页：日期/楼栋单元联动/问题/部门人员联动/期限要求

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';
import '../datepickers.dart';

class TaskCreatePage extends StatefulWidget {
  const TaskCreatePage({super.key});
  @override
  State<TaskCreatePage> createState() => _TaskCreatePageState();
}

class _TaskCreatePageState extends State<TaskCreatePage> {
  final _title = TextEditingController();
  final _detail = TextEditingController();
  final _remark = TextEditingController();
  String _foundDate = '';
  String _foundTime = '09:41';
  String? _building;
  String? _unit;
  String? _dept;
  String? _assignee;
  String? _deadline;
  String? _reviewDate;
  String _rectify = '进行中';
  List<String> _photos = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _foundDate = '${now.year}-${_p(now.month)}-${_p(now.day)}';
    _deadline = '${now.add(const Duration(days: 2)).year}-${_p(now.add(const Duration(days: 2)).month)}-${_p(now.add(const Duration(days: 2)).day)}';
  }
  String _p(int n) => n.toString().padLeft(2, '0');
  String _plus(int n) {
    final x = DateTime.now().add(Duration(days: n));
    return '${x.year}-${_p(x.month)}-${_p(x.day)}';
  }

  void _pickDate(bool found) async {
    final d = await cnPickDate(
      context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (d == null) return;
    final s = '${d.year}-${_p(d.month)}-${_p(d.day)}';
    setState(() => found ? _foundDate = s : (_deadline ??= s));
  }

  void _submit() {
    if (_title.text.trim().isEmpty) return _toast('请填写问题描述');
    if (_building == null || _unit == null) return _toast('请选择楼栋和单元');
    if (_dept == null) return _toast('请选择接单部门');
    if (_assignee == null) return _toast('请选择接单人');
    final store = context.read<AppStore>();
    final now = DateTime.now();
    store.addTask(Task(
      id: 't${now.millisecondsSinceEpoch}',
      title: _title.text.trim(),
      foundDate: _foundDate, foundTime: _foundTime,
      building: _building!, unit: _unit!, detail: _detail.text.trim(),
      dept: _dept!, assigneeId: _assignee!,
      deadline: _deadline ?? _plus(2), reviewDate: _reviewDate ?? '',
      remark: _remark.text.trim(), status: stActing,
      creatorId: store.currentUserId,
      created: '$_foundDate ${_p(now.hour)}:${_p(now.minute)}',
      photoCount: _photos.length,
      photoPaths: _photos,
    ));
    _toast('派单成功，执行人已收到');
    _title.clear(); _detail.clear(); _remark.clear();
    setState(() { _building = _unit = _dept = _assignee = null; _photos = []; });
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final assignees = _dept == null ? <AppUser>[] : store.usersOfDept(_dept!);
    return Scaffold(
      appBar: AppBar(title: const Text('新建派单')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _card([
          _field('发现日期', TextButton(onPressed: () => _pickDate(true), child: Text(_foundDate, style: const TextStyle(color: Colors.white)))),
          _row('发现时间', SizedBox(width: 100, child: Text(_foundTime, textAlign: TextAlign.right))),
        ]),
        _card([
          _dropdown('楼栋', _building, kBuildings.map((b) => (b, b)).toList(), (v) => setState(() { _building = v; _unit = null; })),
          _dropdown('单元', _unit, unitsOf(_building ?? '').map((u) => (u, u)).toList(), (v) => setState(() => _unit = v)),
          _input('详细位置', _detail, '如：2层楼梯平台'),
        ]),
        _card([
          _input('问题描述 *', _title, '发现了什么问题', maxLines: 2),
        ]),
        _card([
          PhotoPickerWidget(
            paths: _photos,
            label: '现场照片',
            kind: 'tasks',
            metaBuilder: () => PhotoMeta(
              project: '悦和园社区物业日常巡查派单系统',
              location: '${_building ?? ''}${_unit ?? ''}${_detail.text.isNotEmpty ? ' ${_detail.text}' : ''}',
              shooter: store.me.name,
              note: _title.text.trim(),
            ),
            onChanged: (v) => setState(() => _photos = v),
          ),
        ]),
        _card([
          _dropdown('接单部门 *', _dept, kDepts.map((d) => (d.code, d.label)).toList(), (v) => setState(() { _dept = v; _assignee = null; })),
          _dropdown('接单人 *', _assignee, assignees.map((u) => (u.id, u.name)).toList(), (v) => setState(() => _assignee = v)),
          _row('指派给我', TextButton(onPressed: () {
            final me = store.me;
            if (me.isAdmin) return _toast('经理无执行部门，请切换执行人身份');
            setState(() { _dept = me.dept; _assignee = me.id; });
          }, child: const Text('点此指派给自己'))),
        ]),
        _card([
          _dropdown('初始状态', _rectify, ['进行中', '未完成', '已完成'].map((s) => (s, s)).toList(), (v) => setState(() => _rectify = v ?? _rectify)),
          _row('整改期限', TextButton(onPressed: () => _pickDate(false), child: Text(_deadline ?? '选择日期'))),
          _row('复查日期', TextButton(onPressed: () async {
            final d = await cnPickDate(context, initialDate: DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime(2030));
            if (d != null) setState(() => _reviewDate = '${d.year}-${_p(d.month)}-${_p(d.day)}');
          }, child: Text(_reviewDate ?? '选择日期'))),
          _input('整改要求 / 备注', _remark, '制单人下发，接单人不可改', maxLines: 2),
        ]),
        const SizedBox(height: 8),
        FilledButton(onPressed: _submit, child: const Text('提交派单')),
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
  Widget _field(String label, Widget right) => _row(label, right);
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
