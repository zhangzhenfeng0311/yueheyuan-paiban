/// 消防隐患派单：发现隐患 → 选项目/部位/责任人/风险/期限 → 带现场照派单
/// 对齐小程序 pages/firehazard 的 EMPTY_FORM + submitCreate

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../datepickers.dart';

import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';

class FireHazardFormPage extends StatefulWidget {
  final String project;
  const FireHazardFormPage({super.key, required this.project});

  @override
  State<FireHazardFormPage> createState() => _FireHazardFormPageState();
}

class _FireHazardFormPageState extends State<FireHazardFormPage> {
  late String _project = widget.project;
  String _part = kHazardParts.first;
  String _risk = 'mid';
  final _location = TextEditingController();
  final _desc = TextEditingController();
  String _deadline = '';
  AppUser? _assignee;
  List<String> _photos = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // 校正默认项目：传入项目若不在授权范围，落到第一个授权项目
    final allowed = context.read<AppStore>().me.visibleBranchProjectKeys();
    if (allowed.isNotEmpty && !allowed.contains(_project)) _project = allowed.first;
    _deadline = _dateAfter(hazardDeadlineDays(_risk));
  }

  @override
  void dispose() {
    _location.dispose(); _desc.dispose();
    super.dispose();
  }

  String _dateAfter(int days) {
    final d = DateTime.now().add(Duration(days: days));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Widget _box(String label, Widget child) => Padding(padding: const EdgeInsets.only(bottom: 13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(height: 5),
        child,
      ]));

  Widget _pickerBox(String value, VoidCallback onTap, {String hint = '请选择'}) => GestureDetector(
        onTap: onTap,
        child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white12)),
          child: Row(children: [
            Expanded(child: Text(value.isEmpty ? hint : value, style: TextStyle(fontSize: 12.5, color: value.isEmpty ? Colors.white30 : Colors.white))),
            const Icon(Icons.expand_more, size: 16, color: Colors.white54),
          ])),
      );

  Future<String?> _pickOption(BuildContext context, String title, List<String> opts) async {
    return showModalBottomSheet<String>(context: context, backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(15), child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
        ...opts.map((o) => InkWell(onTap: () => Navigator.pop(context, o), child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 13), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF14161B)))), child: Center(child: Text(o, style: const TextStyle(fontSize: 13, color: Colors.white)))))),
        const SizedBox(height: 10),
      ])));
  }

  Future<void> _submit() async {
    if (_desc.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写隐患描述（至少 4 字）')));
      return;
    }
    if (_assignee == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请选择整改责任人')));
      return;
    }
    if (_photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请上传现场照片')));
      return;
    }
    // 硬校验：无权在该项目派单直接拦下（防止改包/深链/旧界面越权建单）
    final me = context.read<AppStore>().me;
    if (!me.canSeeBranchProject(_project)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('你没有「${branchProjectName(_project)}」的项目权限，无法在此派单'),
        backgroundColor: const Color(0xFFD4302B),
      ));
      return;
    }
    setState(() => _saving = true);
    await context.read<AppStore>().addFireHazard(FireHazard(
      project: _project, part: _part, location: _location.text.trim(), desc: _desc.text.trim(),
      risk: _risk, deadlineDays: hazardDeadlineDays(_risk), deadline: _deadline,
      assigneeId: _assignee!.id, assigneeName: _assignee!.name, photos: _photos,
      sourceType: 'manual',
    ));
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('隐患已派单，等待整改回传')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final assignees = store.users.where((u) => u.approved).toList();
    final me = store.me;
    return Scaffold(
      appBar: AppBar(title: const Text('消防隐患派单'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _box('所属项目', _pickerBox(branchProjectName(_project), () async {
          // 只列当前账号被授权的项目，普通用户无法选到未授权项目
          final allowed = me.visibleBranchProjectKeys();
          final options = kBranchProjects.where((p) => allowed.contains(p.key)).map((p) => p.name).toList();
          if (options.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('你没有可用的项目权限，请联系管理员')));
            return;
          }
          final v = await _pickOption(context, '选择项目', options);
          if (v != null) {
            final p = kBranchProjects.firstWhere((x) => x.name == v);
            setState(() => _project = p.key);
          }
        })),
        _box('隐患部位', _pickerBox(_part, () async {
          final v = await _pickOption(context, '隐患部位', kHazardParts);
          if (v != null) setState(() => _part = v);
        })),
        _box('具体位置（选填）', TextField(controller: _location, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: InputDecoration(hintText: '如 5号楼2单元12层楼道', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12))))),
        _box('隐患描述', TextField(controller: _desc, maxLines: 3, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: InputDecoration(hintText: '描述发现的问题，至少 4 字', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12))))),
        _box('风险等级', Column(children: kHazardRisks.map((r) => GestureDetector(
              onTap: () => setState(() { _risk = r.key; _deadline = _dateAfter(r.deadline); }),
              child: Container(margin: const EdgeInsets.only(bottom: 7), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: _risk == r.key ? const Color(0xFFD4302B).withOpacity(0.16) : const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: _risk == r.key ? const Color(0xFFD4302B) : Colors.white12)),
                child: Row(children: [
                  Icon(_risk == r.key ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 15, color: _risk == r.key ? const Color(0xFFE85C5C) : Colors.white38),
                  const SizedBox(width: 8),
                  Text('${r.label} · 限期 ${r.deadline} 天', style: TextStyle(fontSize: 12, color: _risk == r.key ? Colors.white : Colors.white60)),
                ])),
            )).toList())),
        _box('整改期限', _pickerBox(_deadline, () async {
          final now = DateTime.now();
          final d = await cnPickDate(context, initialDate: DateTime.tryParse(_deadline) ?? now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
          if (d != null) setState(() => _deadline = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
        })),
        _box('整改责任人', _pickerBox(_assignee?.name ?? '', () async {
          final v = await showModalBottomSheet<AppUser>(context: context, backgroundColor: const Color(0xFF1A1D24), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))), builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(padding: EdgeInsets.all(15), child: Text('选择整改责任人', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
            ...assignees.map((u) => InkWell(onTap: () => Navigator.pop(context, u), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
              Expanded(child: Text('${u.name} · ${deptLabel(u.dept)}', style: const TextStyle(fontSize: 12.5, color: Colors.white))),
            ])))),
            const SizedBox(height: 10),
          ])));
          if (v != null) setState(() => _assignee = v);
        })),
        const SizedBox(height: 2),
        PhotoPickerWidget(
          paths: _photos, label: '现场照片', kind: 'firehazard',
          metaBuilder: () => PhotoMeta(project: '悦和园 · 分公司消防隐患', location: '${branchProjectName(_project)} ${_part} ${_location.text.trim()}', shooter: me.name, note: _desc.text.trim()),
          onChanged: (v) => setState(() => _photos = v),
        ),
        const SizedBox(height: 18),
        SizedBox(height: 46, child: FilledButton(onPressed: _saving ? null : _submit, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)), child: Text(_saving ? '提交中…' : '派发隐患工单', style: const TextStyle(fontSize: 14, color: Colors.white)))),
      ]),
    );
  }
}
