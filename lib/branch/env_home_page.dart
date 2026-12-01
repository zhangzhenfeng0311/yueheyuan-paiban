/// 分公司管理 · 环保：工程项目 + 工程合同（按项目分开，架构对齐安全管理）
/// 含 新增/编辑 表单页与 详情/处理页，复用 6 项目切换（kBranchProjects）

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../store.dart';
import '../photo_image.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';
import 'pdf_preview_page.dart';

const List<String> kEnvCategories = ['垃圾分类', '绿化养护', '噪声管理', '水管理', '大气管理', '其他'];
const List<String> kEnvContractStatus = ['履行中', '待续签', '已到期', '已终止'];
const Color kEnvMain = Color(0xFF1FB573);
const Color kEnvDark = Color(0xFF0F3D2E);

String envStatusLabel(String s) => s == 'done' ? '已完成' : (s == 'in_progress' ? '进行中' : '未开始');

/// 工程项目：新增 / 编辑
class EnvItemFormPage extends StatefulWidget {
  final String? id;            // 传入则编辑，否则新增
  final String defaultProject;
  const EnvItemFormPage({super.key, this.id, this.defaultProject = 'yueheyuan'});
  @override
  State<EnvItemFormPage> createState() => _EnvItemFormPageState();
}

class _EnvItemFormPageState extends State<EnvItemFormPage> {
  late String _project;
  final _name = TextEditingController();
  final _owner = TextEditingController();
  final _budget = TextEditingController();
  final _start = TextEditingController();
  final _deadline = TextEditingController();
  final _note = TextEditingController();
  String _category = kEnvCategories.first;
  String _status = 'not_started';
  List<String> _photos = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _project = widget.defaultProject;
    if (widget.id != null) {
      final store = context.read<AppStore>();
      final s = store.envItems.cast<EnvItem>().where((e) => e.id == widget.id).firstOrNull;
      if (s != null) {
        _project = s.project;
        _name.text = s.name; _owner.text = s.owner; _budget.text = s.budget;
        _start.text = s.startDate; _deadline.text = s.deadline; _note.text = s.progressNote;
        _category = s.category; _status = s.status; _photos = List.from(s.photos);
      }
    }
  }

  @override
  void dispose() {
    _name.dispose(); _owner.dispose(); _budget.dispose();
    _start.dispose(); _deadline.dispose(); _note.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, String hint, {int max = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 5),
          TextField(controller: c, maxLines: max, style: const TextStyle(fontSize: 12.5, color: Colors.white),
            decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
              filled: true, fillColor: const Color(0xFF101218),
              contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
        ]),
      );

  Widget _chipRow({required String label, required String selected, required List<String> options, required String Function(String) labelOf, required ValueChanged<String> onPick}) {
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ...options.map((s) => GestureDetector(
              onTap: () => onPick(s),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(color: selected == s ? kEnvMain.withOpacity(0.16) : const Color(0xFF101218),
                  borderRadius: BorderRadius.circular(9), border: Border.all(color: selected == s ? kEnvMain : Colors.white12)),
                child: Text(labelOf(s), style: TextStyle(fontSize: 11.5, color: selected == s ? const Color(0xFF6EE0AC) : Colors.white60))),
            )),
      ]),
    ]));
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写项目名称')));
      return;
    }
    final store = context.read<AppStore>();
    if (!store.me.canSeeBranchProject(_project)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('你没有「${branchProjectName(_project)}」的项目权限，无法在此新增/修改'),
        backgroundColor: const Color(0xFFD4302B)));
      return;
    }
    setState(() => _saving = true);
    final editing = widget.id != null;
    if (editing) {
      await store.updateEnvItem(EnvItem(
        id: widget.id!, project: _project, name: _name.text.trim(), category: _category,
        owner: _owner.text.trim(), budget: _budget.text.trim(),
        startDate: _start.text.trim(), deadline: _deadline.text.trim(),
        status: _status, progressNote: _note.text.trim(), photos: _photos));
    } else {
      await store.addEnvItem(EnvItem(
        project: _project, name: _name.text.trim(), category: _category,
        owner: _owner.text.trim(), budget: _budget.text.trim(),
        startDate: _start.text.trim(), deadline: _deadline.text.trim(),
        status: _status, progressNote: _note.text.trim(), photos: _photos));
    }
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(editing ? '已更新' : '已新增')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.id == null ? '新增工程项目' : '编辑工程项目'), backgroundColor: kEnvDark),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('所属项目', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ...kBranchProjects.where((p) => context.read<AppStore>().me.canSeeBranchProject(p.key)).map((p) => GestureDetector(
                  onTap: () => setState(() => _project = p.key),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: _project == p.key ? kEnvMain.withOpacity(0.16) : const Color(0xFF1A1D24),
                      borderRadius: BorderRadius.circular(10), border: Border.all(color: _project == p.key ? kEnvMain : Colors.white12)),
                    child: Text(p.name, style: TextStyle(fontSize: 12, color: _project == p.key ? const Color(0xFF6EE0AC) : Colors.white70))),
                )),
          ]),
        ])),
        _field('项目名称', _name, '如 垃圾分类桶更换 / 屋顶绿化养护'),
        _field('负责人', _owner, '如 张三（工程部）'),
        _field('预算 / 费用', _budget, '如 8 万元'),
        Row(children: [
          Expanded(child: _field('开始日期', _start, '如 2026-11-01')),
          const SizedBox(width: 10),
          Expanded(child: _field('截止日期', _deadline, '如 2026-12-31')),
        ]),
        _chipRow(label: '类别', selected: _category, options: kEnvCategories,
            labelOf: (s) => s, onPick: (s) => setState(() => _category = s)),
        _chipRow(label: '状态', selected: _status, options: const ['not_started', 'in_progress', 'done'],
            labelOf: (s) => envStatusLabel(s), onPick: (s) => setState(() => _status = s)),
        _field('进度备注', _note, '当前进展、问题、下一步（选填）', max: 3),
        PhotoPickerWidget(
          paths: _photos,
          label: '现场照片（选填）',
          kind: 'env',
          metaBuilder: () => PhotoMeta(project: '悦和园 · 分公司环保 · ${branchProjectName(_project)}',
            location: _name.text.trim(), shooter: context.read<AppStore>().me.name, note: '环保工程项目'),
          onChanged: (v) => setState(() => _photos = v),
        ),
        const SizedBox(height: 16),
        SizedBox(height: 46, child: FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), foregroundColor: Colors.white),
          child: Text(_saving ? '提交中…' : (widget.id == null ? '提交新增' : '保存修改'), style: const TextStyle(fontSize: 14)),
        )),
      ]),
    );
  }
}
/// 工程项目详情：查看 + 状态流转 + 进度补充 + 照片
class EnvItemDetailPage extends StatefulWidget {
  final String id;
  const EnvItemDetailPage({super.key, required this.id});
  @override
  State<EnvItemDetailPage> createState() => _EnvItemDetailPageState();
}

class _EnvItemDetailPageState extends State<EnvItemDetailPage> {
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _setStatus(String status) {
    final i = context.read<AppStore>().envItems.where((e) => e.id == widget.id).firstOrNull;
    if (i == null) return;
    context.read<AppStore>().updateEnvItem(i.copyWith(status: status));
  }

  Future<void> _saveProgress() async {
    final i = context.read<AppStore>().envItems.where((e) => e.id == widget.id).firstOrNull;
    if (i == null) return;
    setState(() => _saving = true);
    final note = _note.text.trim();
    if (note.isNotEmpty) {
      await context.read<AppStore>().updateEnvItem(i.copyWith(progressNote: i.progressNote.isEmpty ? note : i.progressNote + '\n' + note));
      _note.clear();
    }
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final i = store.envItems.where((e) => e.id == widget.id).firstOrNull;
    if (i == null) {
      return Scaffold(appBar: AppBar(title: const Text('工程项目'), backgroundColor: kEnvDark),
        body: const Center(child: Text('记录不存在', style: TextStyle(color: Colors.white38))));
    }
    final stColor = i.status == 'done' ? const Color(0xFF6EE0AC) : (i.status == 'in_progress' ? const Color(0xFF3D8BF2) : const Color(0xFFE8912C));
    return Scaffold(
      appBar: AppBar(title: const Text('工程项目详情'), backgroundColor: kEnvDark, actions: [
        IconButton(icon: const Icon(Icons.edit_outlined), tooltip: '编辑',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvItemFormPage(id: i.id)))),
        IconButton(icon: const Icon(Icons.delete_outline), tooltip: '删除',
          onPressed: () async {
            final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
              backgroundColor: const Color(0xFF1A1D24),
              title: const Text('删除该项目？'), content: const Text('删除后不可恢复'),
              actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除', style: TextStyle(color: Color(0xFFE85C5C))))]));
            if (ok == true) {
              await store.deleteEnvItem(i.id);
              if (mounted) { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已删除'))); }
            }
          }),
      ]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: kEnvMain.withOpacity(0.3))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(branchProjectName(i.project), style: const TextStyle(fontSize: 12, color: Color(0xFF6EE0AC), fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: stColor.withOpacity(0.16), borderRadius: BorderRadius.circular(6)),
              child: Text(i.statusLabel, style: TextStyle(fontSize: 10, color: stColor))),
            if (i.isOverdue) ...[const SizedBox(width: 8), const Text('已逾期', style: TextStyle(fontSize: 10.5, color: Color(0xFFE85C5C), fontWeight: FontWeight.w700))],
          ]),
          const SizedBox(height: 8),
          Text(i.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.category_outlined, size: 13, color: Colors.white38), const SizedBox(width: 4),
            Text(i.category, style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
            const SizedBox(width: 14),
            if (i.owner.isNotEmpty) ...[const Icon(Icons.person_outline, size: 13, color: Colors.white38), const SizedBox(width: 4), Text('负责 ${i.owner}', style: const TextStyle(fontSize: 11.5, color: Colors.white60))],
          ]),
        ])),
        const SizedBox(height: 10),
        if (i.budget.isNotEmpty) _row('预算 / 费用', i.budget),
        if (i.startDate.isNotEmpty) _row('开始日期', i.startDate),
        if (i.deadline.isNotEmpty) _row('截止日期', i.deadline),
        _row('最近更新', i.updatedAt.isNotEmpty ? i.updatedAt : '—'),
        _row('更新人', i.updatedBy.isEmpty ? '—' : i.updatedBy),
        if (i.status != 'done') ...[
          const SizedBox(height: 14),
          const Text('状态流转', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 8),
          Row(children: [
            ...[('not_started', '未开始'), ('in_progress', '进行中'), ('done', '已完成')].map((e) => Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: OutlinedButton(
              onPressed: i.status == e.$1 ? null : () => _setStatus(e.$1),
              style: OutlinedButton.styleFrom(foregroundColor: i.status == e.$1 ? const Color(0xFF6EE0AC) : Colors.white70,
                side: BorderSide(color: i.status == e.$1 ? const Color(0xFF6EE0AC) : Colors.white24), minimumSize: const Size(0, 40)),
              child: Text(i.status == e.$1 ? '✓ 已选择' : e.$2, style: const TextStyle(fontSize: 12)),
            )))),
          ]),
        ],
        const SizedBox(height: 14),
        const Text('进度备注', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 8),
        if (i.progressNote.isNotEmpty)
          Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9)),
            child: Text(i.progressNote, style: const TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.5))),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _note,
                maxLines: 2,
                style: const TextStyle(fontSize: 12, color: Colors.white),
                decoration: InputDecoration(
                  hintText: '补充进度（选填）',
                  filled: true,
                  fillColor: const Color(0xFF101218),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.white12)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () { _saveProgress(); },
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), foregroundColor: Colors.white, minimumSize: const Size(0, 40)),
              child: const Text('追加', style: TextStyle(fontSize: 12)),
            ),
          ]),
        ),
        if (i.photos.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('现场照片', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: i.photos.map((p) => ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoImage(p, width: 84, height: 84))).toList()),
        ],
        const SizedBox(height: 16),
        if (store.me.isAdmin)
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvItemFormPage(id: i.id))),
            icon: const Icon(Icons.edit, size: 16), label: const Text('管理员编辑'),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF6EE0AC), side: BorderSide(color: Color(0xFF6EE0AC)), minimumSize: const Size(double.infinity, 44))),
      ]),
    );
  }

  Widget _row(String k, String v) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    SizedBox(width: 70, child: Text(k, style: const TextStyle(fontSize: 11, color: Colors.white54))),
    Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 11.5, color: Colors.white, height: 1.4))),
  ]));
}
/// 工程合同：新增 / 编辑
class EnvContractFormPage extends StatefulWidget {
  final String? id;
  final String defaultProject;
  const EnvContractFormPage({super.key, this.id, this.defaultProject = 'yueheyuan'});
  @override
  State<EnvContractFormPage> createState() => _EnvContractFormPageState();
}

class _EnvContractFormPageState extends State<EnvContractFormPage> {
  late String _project;
  final _title = TextEditingController();
  final _partyB = TextEditingController();
  final _amount = TextEditingController();
  final _start = TextEditingController();
  final _expire = TextEditingController();
  final _note = TextEditingController();
  String _status = '履行中';
  List<String> _pdfs = [];
  List<String> _pdfNames = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _project = widget.defaultProject;
    if (widget.id != null) {
      final s = context.read<AppStore>().envContracts.cast<EnvContract>().where((e) => e.id == widget.id).firstOrNull;
      if (s != null) {
        _project = s.project; _title.text = s.title; _partyB.text = s.partyB; _amount.text = s.amount;
        _start.text = s.startDate; _expire.text = s.expireDate; _note.text = s.note;
        _status = s.status; _pdfs = List.from(s.pdfs); _pdfNames = List.from(s.pdfNames);
      }
    }
  }

  @override
  void dispose() {
    _title.dispose(); _partyB.dispose(); _amount.dispose();
    _start.dispose(); _expire.dispose(); _note.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, String hint, {int max = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 5),
          TextField(controller: c, maxLines: max, style: const TextStyle(fontSize: 12.5, color: Colors.white),
            decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
              filled: true, fillColor: const Color(0xFF101218),
              contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
        ]),
      );

  Future<void> _pickPdf() async {
    final r = await PhotoService.pickPdf(kind: 'envcontract');
    if (r == null) return;
    if (r['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r['error']!), backgroundColor: const Color(0xFFD4302B)));
      return;
    }
    setState(() {
      _pdfs.add(r['ref'] ?? '');
      _pdfNames.add(r['name'] ?? '合同.pdf');
    });
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写合同名称')));
      return;
    }
    final store = context.read<AppStore>();
    if (!store.me.canSeeBranchProject(_project)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('你没有「${branchProjectName(_project)}」的项目权限，无法在此新增/修改'),
        backgroundColor: const Color(0xFFD4302B)));
      return;
    }
    setState(() => _saving = true);
    final editing = widget.id != null;
    if (editing) {
      await store.updateEnvContract(EnvContract(
        id: widget.id!, project: _project, title: _title.text.trim(), partyB: _partyB.text.trim(),
        amount: _amount.text.trim(), startDate: _start.text.trim(), expireDate: _expire.text.trim(),
        status: _status, note: _note.text.trim(), pdfs: _pdfs, pdfNames: _pdfNames));
    } else {
      await store.addEnvContract(EnvContract(
        project: _project, title: _title.text.trim(), partyB: _partyB.text.trim(),
        amount: _amount.text.trim(), startDate: _start.text.trim(), expireDate: _expire.text.trim(),
        status: _status, note: _note.text.trim(), pdfs: _pdfs, pdfNames: _pdfNames));
    }
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(editing ? '已更新' : '已新增')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.id == null ? '新增工程合同' : '编辑工程合同'), backgroundColor: kEnvDark),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('所属项目', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ...kBranchProjects.where((p) => context.read<AppStore>().me.canSeeBranchProject(p.key)).map((p) => GestureDetector(
                  onTap: () => setState(() => _project = p.key),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: _project == p.key ? kEnvMain.withOpacity(0.16) : const Color(0xFF1A1D24),
                      borderRadius: BorderRadius.circular(10), border: Border.all(color: _project == p.key ? kEnvMain : Colors.white12)),
                    child: Text(p.name, style: TextStyle(fontSize: 12, color: _project == p.key ? const Color(0xFF6EE0AC) : Colors.white70))),
                )),
          ]),
        ])),
        _field('合同名称', _title, '如 垃圾分类清运服务合同 / 噪声监测合同'),
        _field('乙方单位', _partyB, '如 XX 环保科技有限公司'),
        _field('合同金额', _amount, '如 12 万元 / 年'),
        Row(children: [
          Expanded(child: _field('签订日期', _start, '如 2026-11-01')),
          const SizedBox(width: 10),
          Expanded(child: _field('到期日期', _expire, '如 2027-10-31')),
        ]),
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('合同状态', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ...kEnvContractStatus.map((s) => GestureDetector(
                  onTap: () => setState(() => _status = s),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(color: _status == s ? kEnvMain.withOpacity(0.16) : const Color(0xFF101218),
                      borderRadius: BorderRadius.circular(9), border: Border.all(color: _status == s ? kEnvMain : Colors.white12)),
                    child: Text(s, style: TextStyle(fontSize: 11.5, color: _status == s ? const Color(0xFF6EE0AC) : Colors.white60))),
                )),
          ]),
        ])),
        _field('备注', _note, '合同要点、续签提醒（选填）', max: 3),
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.picture_as_pdf_outlined, size: 16, color: Color(0xFFE8912C)),
            const SizedBox(width: 5),
            const Text('合同 PDF（选填，≤30MB）', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const Spacer(),
            GestureDetector(onTap: _pickPdf,
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFE8912C).withOpacity(0.14), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE8912C))),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.upload_file, size: 14, color: Color(0xFFE8912C)),
                  SizedBox(width: 4),
                  Text('选择 PDF', style: TextStyle(fontSize: 11.5, color: Color(0xFFE8912C))),
                ])),
            ),
          ]),
          if (_pdfs.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...List.generate(_pdfs.length, (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    const Icon(Icons.picture_as_pdf, size: 14, color: Color(0xFFE8912C)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(_pdfNames[i], style: const TextStyle(fontSize: 11.5, color: Colors.white), overflow: TextOverflow.ellipsis)),
                    GestureDetector(onTap: () => setState(() { _pdfs.removeAt(i); _pdfNames.removeAt(i); }),
                      child: const Icon(Icons.close, size: 14, color: Colors.white38)),
                  ])),
            ),
          ],
        ])),
        const SizedBox(height: 10),
        SizedBox(height: 46, child: FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), foregroundColor: Colors.white),
          child: Text(_saving ? '提交中…' : (widget.id == null ? '提交新增' : '保存修改'), style: const TextStyle(fontSize: 14)),
        )),
      ]),
    );
  }
}
/// 工程合同详情：查看 + 状态流转 + PDF 预览 + 删除
class EnvContractDetailPage extends StatefulWidget {
  final String id;
  const EnvContractDetailPage({super.key, required this.id});
  @override
  State<EnvContractDetailPage> createState() => _EnvContractDetailPageState();
}

class _EnvContractDetailPageState extends State<EnvContractDetailPage> {
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final c = store.envContracts.where((e) => e.id == widget.id).firstOrNull;
    if (c == null) {
      return Scaffold(appBar: AppBar(title: const Text('工程合同'), backgroundColor: kEnvDark),
        body: const Center(child: Text('记录不存在', style: TextStyle(color: Colors.white38))));
    }
    final stColor = c.status == '履行中' ? const Color(0xFF6EE0AC) : (c.status == '已到期' ? const Color(0xFFE85C5C) : const Color(0xFFE8912C));
    return Scaffold(
      appBar: AppBar(title: const Text('工程合同详情'), backgroundColor: kEnvDark, actions: [
        IconButton(icon: const Icon(Icons.edit_outlined), tooltip: '编辑',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvContractFormPage(id: c.id)))),
        IconButton(icon: const Icon(Icons.delete_outline), tooltip: '删除',
          onPressed: () async {
            final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
              backgroundColor: const Color(0xFF1A1D24),
              title: const Text('删除该合同？'), content: const Text('删除后不可恢复'),
              actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除', style: TextStyle(color: Color(0xFFE85C5C))))]));
            if (ok == true) {
              await store.deleteEnvContract(c.id);
              if (mounted) { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已删除'))); }
            }
          }),
      ]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: stColor.withOpacity(0.35))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(branchProjectName(c.project), style: const TextStyle(fontSize: 12, color: Color(0xFF6EE0AC), fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: stColor.withOpacity(0.16), borderRadius: BorderRadius.circular(6)),
              child: Text(c.status, style: TextStyle(fontSize: 10, color: stColor))),
            if (c.expiringSoon) ...[const SizedBox(width: 8), const Text('60 天内到期', style: TextStyle(fontSize: 10, color: Color(0xFFE8912C), fontWeight: FontWeight.w600))],
          ]),
          const SizedBox(height: 8),
          Text(c.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          if (c.partyB.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('乙方 ${c.partyB}', style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
          ],
        ])),
        const SizedBox(height: 10),
        if (c.amount.isNotEmpty) _row('合同金额', c.amount),
        if (c.startDate.isNotEmpty || c.expireDate.isNotEmpty) _row('合同期限', '${c.startDate.isNotEmpty ? c.startDate : '?'} → ${c.expireDate.isNotEmpty ? c.expireDate : '?'}'),
        if (c.note.isNotEmpty) _row('备注', c.note),
        _row('最近更新', c.updatedAt.isNotEmpty ? c.updatedAt : '—'),
        const SizedBox(height: 14),
        const Text('状态流转', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ...kEnvContractStatus.map((s) => GestureDetector(
            onTap: c.status == s ? null : () {
              context.read<AppStore>().updateEnvContract(c.copyWith(status: s));
            },
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(color: c.status == s ? kEnvMain.withOpacity(0.16) : const Color(0xFF101218),
                borderRadius: BorderRadius.circular(9), border: Border.all(color: c.status == s ? kEnvMain : Colors.white12)),
              child: Text(s, style: TextStyle(fontSize: 12, color: c.status == s ? const Color(0xFF6EE0AC) : Colors.white60))),
          )),
        ]),
        if (c.pdfs.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('合同 PDF（点击在线预览 / 下载）', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 8),
          ...List.generate(c.pdfs.length, (i) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PdfPreviewPage(ref: c.pdfs[i], name: i < c.pdfNames.length ? c.pdfNames[i] : '附件 ${i + 1}.pdf'))),
              child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
                child: Row(children: [
                  const Icon(Icons.picture_as_pdf, size: 15, color: Color(0xFFE8912C)),
                  const SizedBox(width: 7),
                  Expanded(child: Text(i < c.pdfNames.length ? c.pdfNames[i] : '附件 ${i + 1}.pdf', style: const TextStyle(fontSize: 11.5, color: Colors.white), overflow: TextOverflow.ellipsis)),
                  const Icon(Icons.visibility, size: 14, color: Colors.white38),
                ])),
            )),
          ),
        ],
        const SizedBox(height: 16),
        if (store.me.isAdmin)
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvContractFormPage(id: c.id))),
            icon: const Icon(Icons.edit, size: 16), label: const Text('管理员编辑'),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF6EE0AC), side: BorderSide(color: Color(0xFF6EE0AC)), minimumSize: const Size(double.infinity, 44))),
      ]),
    );
  }

  Widget _row(String k, String v) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    SizedBox(width: 70, child: Text(k, style: const TextStyle(fontSize: 11, color: Colors.white54))),
    Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 11.5, color: Colors.white, height: 1.4))),
  ]));
}
