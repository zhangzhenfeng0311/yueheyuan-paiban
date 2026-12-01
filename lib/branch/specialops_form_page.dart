/// 特种作业审批 · 申报页
/// 照搬画布 specialops-api 口径：选项目 / 作业类型 / 承包商 / 期限 / 现场照 + 资料清单清单提示
/// 提交即进入「待审批」，只有管理员批准后才能施工。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import '../datepickers.dart';
import 'branch_constants.dart';
import 'specialops_constants.dart';

class SpecialOpFormPage extends StatefulWidget {
  const SpecialOpFormPage({super.key});

  @override
  State<SpecialOpFormPage> createState() => _SpecialOpFormPageState();
}

class _SpecialOpFormPageState extends State<SpecialOpFormPage> {
  late String _project = kBranchProjects.first.key;
  late String _opType = kOpTypes.first.key;
  final _location = TextEditingController();
  final _desc = TextEditingController();
  final _contractor = TextEditingController();
  final _contactPerson = TextEditingController();
  final _contactPhone = TextEditingController();
  final _safetyOfficer = TextEditingController();
  String _startDate = '';
  String _endDate = '';
  List<String> _photos = [];
  /// 逐项必备资料照片：资料 key → 照片引用
  Map<String, List<String>> _docPhotos = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // 校正默认项目为第一个授权项目，防止无授权用户默认落在悦和园
    final allowed = context.read<AppStore>().me.visibleBranchProjectKeys();
    if (allowed.isNotEmpty && !allowed.contains(_project)) _project = allowed.first;
  }

  @override
  void dispose() {
    _location.dispose(); _desc.dispose(); _contractor.dispose();
    _contactPerson.dispose(); _contactPhone.dispose(); _safetyOfficer.dispose();
    super.dispose();
  }

  Widget _box(String label, Widget child, {String? note}) => Padding(padding: const EdgeInsets.only(bottom: 13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          if (note != null) ...[
            const SizedBox(width: 6),
            Text(note, style: const TextStyle(fontSize: 10, color: Color(0xFFFFB3AE))),
          ],
        ]),
        const SizedBox(height: 5),
        child,
      ]));

  Widget _textField(TextEditingController c, String hint, {int maxLines = 1}) => TextField(
        controller: c, maxLines: maxLines,
        style: const TextStyle(fontSize: 12.5, color: Colors.white),
        decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12))),
      );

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

  /// 作业类型卡片（含资料清单预览）
  Widget _opTypeCard(OpType t) {
    final sel = _opType == t.key;
    final docs = opDocsOf(t.key);
    final requiredN = docs.where((d) => d.required).length;
    return GestureDetector(
      onTap: () => setState(() {
        _opType = t.key;
        // 切换作业类型后只保留新类型清单里的资料照片
        final keys = opDocsOf(t.key).map((d) => d.key).toSet();
        _docPhotos.removeWhere((k, _) => !keys.contains(k));
      }),
      child: Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: sel ? const Color(0xFFD4302B).withOpacity(0.14) : const Color(0xFF101218), borderRadius: BorderRadius.circular(11), border: Border.all(color: sel ? const Color(0xFFD4302B) : Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(t.icon, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 9),
            Expanded(child: Text(t.label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : Colors.white70))),
            Icon(sel ? Icons.check_circle : Icons.circle_outlined, size: 16, color: sel ? const Color(0xFFE85C5C) : Colors.white24),
          ]),
          const SizedBox(height: 5),
          Text('必备资料 ${requiredN} 项：${docs.where((d) => d.required).map((d) => d.label).join('、')}', style: const TextStyle(fontSize: 10.5, color: Color(0x99FFFFFF), height: 1.4)),
        ])),
    );
  }

  /// 每一项必备资料下面直接挂拍照位置；水印带资料名，审批时可逐项查看
  Widget _docPhotoCard(OpDoc d) {
    final paths = _docPhotos[d.key] ?? const <String>[];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFF14161B),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: d.required && paths.isEmpty
              ? const Color(0xFFE8912C).withOpacity(0.5)
              : Colors.white10,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(d.icon, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 7),
          Expanded(child: Text(
            '${d.label}${d.required ? '' : '（选填）'}',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white, height: 1.35),
          )),
          if (d.required && paths.isEmpty)
            const Text('待拍照', style: TextStyle(fontSize: 10, color: Color(0xFFF0AA2C)))
          else if (paths.isNotEmpty)
            Text('${paths.length} 张', style: const TextStyle(fontSize: 10, color: Color(0xFF6EE0AC))),
        ]),
        const SizedBox(height: 5),
        Padding(padding: const EdgeInsets.only(left: 21), child: Text(
          '依据：${d.basis}',
          style: const TextStyle(fontSize: 9.5, color: Color(0xFF9CCBFA), height: 1.3),
        )),
        const SizedBox(height: 8),
        PhotoPickerWidget(
          paths: paths,
          label: '资料照',
          kind: 'specialop_doc',
          metaBuilder: () => PhotoMeta(
            project: '悦和园 · 特种作业资料',
            location: '${branchProjectName(_project)} · ${d.label}',
            shooter: context.read<AppStore>().me.name,
            note: '${opTypeLabel(_opType)}｜${_location.text.trim()}',
          ),
          onChanged: (v) => setState(() => _docPhotos = {..._docPhotos, d.key: v}),
        ),
      ]),
    );
  }

  Future<void> _submit() async {
    if (_contractor.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写施工单位/承包商名称')));
      return;
    }
    if (_location.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写作业地点')));
      return;
    }
    final me = context.read<AppStore>().me;
    // 硬校验：无权项目不能提特种作业
    if (!me.canSeeBranchProject(_project)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('你没有「${branchProjectName(_project)}」的项目权限，无法在此申报'),
        backgroundColor: const Color(0xFFD4302B),
      ));
      return;
    }
    setState(() => _saving = true);
    final t = SpecialOpTicket(
      project: _project, opType: _opType, opLabel: opTypeLabel(_opType),
      location: _location.text.trim(), desc: _desc.text.trim(),
      contractor: _contractor.text.trim(),
      contactPerson: _contactPerson.text.trim(),
      contactPhone: _contactPhone.text.trim(),
      safetyOfficer: _safetyOfficer.text.trim(),
      startDate: _startDate, endDate: _endDate,
      submittedBy: me.name,
      photos: _photos,
      docPhotos: _docPhotos,
    );
    final missing = opDocsOf(_opType)
        .where((d) => d.required && (_docPhotos[d.key] ?? []).isEmpty)
        .map((d) => d.label)
        .toList();
    await context.read<AppStore>().addSpecialOp(t);
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(missing.isEmpty
          ? '已申报（资料照片齐全），等待管理员批复后才能施工'
          : '已申报，但有 ${missing.length} 项必填资料未拍照：${missing.take(2).join('、')}${missing.length > 2 ? '…' : ''}；审批时会显示缺失')));
    }
  }

  /// 执行依据说明卡（可展开）：列出适用国家/行业标准 + 当前作业类型现场合规要点
  Widget _standardCard() {
    final points = kOpCompliance[_opType] ?? const <String>[];
    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1D24),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFF3D8BF2).withOpacity(0.35)),
      ),
      child: ExpansionTile(
        title: const Row(children: [
          Icon(Icons.gavel, size: 17, color: Color(0xFF9CCBFA)),
          SizedBox(width: 8),
          Text('执行依据（国家/行业标准）', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF9CCBFA))),
        ]),
        initiallyExpanded: false,
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        children: [
          const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('适用标准（直接适用 / 参照执行）：', style: TextStyle(fontSize: 10.5, color: Colors.white54))),
          ...kExecStandards.map((s) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${s.name}（${s.code}）', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white, height: 1.3)),
            const SizedBox(height: 2),
            Text(s.scope, style: const TextStyle(fontSize: 10, color: Color(0x99FFFFFF), height: 1.35)),
          ]))),
          if (points.isNotEmpty) ...[
            const Divider(color: Colors.white12, height: 14),
            const Padding(padding: EdgeInsets.only(bottom: 5), child: Text('本类作业现场合规要点：', style: TextStyle(fontSize: 10.5, color: Color(0xFFF0AA2C)))),
            ...points.map((p) => Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('• ', style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C))),
              Expanded(child: Text(p, style: const TextStyle(fontSize: 10.5, color: Color(0xCCFFFFFF), height: 1.35))),
            ]))),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    return Scaffold(
      appBar: AppBar(title: const Text('申报特种作业'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _standardCard(),
        _box('所属项目', _pickerBox(branchProjectName(_project), () async {
          // 只列授权项目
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
        _box('作业类型（决定必备资料清单）', Column(children: kOpTypes.map(_opTypeCard).toList())),
        _box('必备资料逐项拍照（${opDocsOf(_opType).where((d) => d.required).length} 项必填，每项都要拍照留痕）',
          Column(children: opDocsOf(_opType).map(_docPhotoCard).toList())),
        _box('施工单位 / 承包商', _textField(_contractor, '必填，如 XX 建筑工程有限公司')),
        _box('联系人', _textField(_contactPerson, '选填'), note: '乙方人员'),
        _box('联系电话', _textField(_contactPhone, '选填')),
        _box('现场安全员', _textField(_safetyOfficer, '选填'), note: '乙方人员'),
        _box('作业地点', _textField(_location, '必填，如 5号楼外墙 / 3号楼消防通道')),
        _box('作业内容说明', _textField(_desc, '选填，说明作业目的、范围、时长', maxLines: 3)),
        _box('计划期限', Row(children: [
          Expanded(child: _pickerBox(_startDate.isEmpty ? '开始' : _startDate, () async {
            final now = DateTime.now();
            final d = await cnPickDate(context, initialDate: DateTime.tryParse(_startDate) ?? now, firstDate: now.subtract(const Duration(days: 30)), lastDate: now.add(const Duration(days: 365)));
            if (d != null) setState(() => _startDate = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
          })),
          const SizedBox(width: 8),
          Expanded(child: _pickerBox(_endDate.isEmpty ? '结束' : _endDate, () async {
            final now = DateTime.now();
            final d = await cnPickDate(context, initialDate: DateTime.tryParse(_endDate) ?? now, firstDate: DateTime.tryParse(_startDate) ?? now, lastDate: now.add(const Duration(days: 365)));
            if (d != null) setState(() => _endDate = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
          })),
        ])),
        const SizedBox(height: 2),
        PhotoPickerWidget(
          paths: _photos, label: '现场照片', kind: 'specialop',
          metaBuilder: () => PhotoMeta(project: '悦和园 · 特种作业审批', location: '${branchProjectName(_project)} ${_location.text.trim()}', shooter: me.name, note: opTypeLabel(_opType)),
          onChanged: (v) => setState(() => _photos = v),
        ),
        const SizedBox(height: 18),
        SizedBox(height: 46, child: FilledButton(onPressed: _saving ? null : _submit, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)), child: Text(_saving ? '提交中…' : '提交申报（待批复）', style: const TextStyle(fontSize: 14, color: Colors.white)))),
      ]),
    );
  }
}
