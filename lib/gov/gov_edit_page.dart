/// 综合治理台账 · 录入/编辑页（超管专属，v15.2 App 作为数据源）
/// 7 类业务定制字段由 gov_field_defs.dart 数据驱动，按 biz 动态渲染；
/// 照片走现有 PhotoPickerWidget（拍/upload → cimg://），现场/整改两组分开存。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';
import '../datepickers.dart';
import 'gov_constants.dart';
import 'gov_field_defs.dart';

class GovEditPage extends StatefulWidget {
  /// null = 新增（必须指定 biz）；否则编辑
  final GovTicket? ticket;
  final String biz;
  const GovEditPage({super.key, this.ticket, this.biz = 'weiting'});

  @override
  State<GovEditPage> createState() => _GovEditPageState();
}

class _GovEditPageState extends State<GovEditPage> {
  late String _biz;
  final _title = TextEditingController();
  final _building = TextEditingController();
  final _unit = TextEditingController();
  final _owner = TextEditingController();
  final _detail = TextEditingController();
  final _deadline = TextEditingController();
  final _ticketNo = TextEditingController();
  final Map<String, TextEditingController> _fieldCtrls = {};
  Map<String, List<String>> _photoUrls = {};
  late String _status;
  late String _id;
  late String _createdAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.ticket;
    _biz = t?.biz ?? widget.biz;
    _id = t?.id ?? '';
    _createdAt = t?.createdAt ?? '';
    _title.text = t?.title ?? '';
    _building.text = t?.building ?? '';
    _unit.text = t?.unit ?? '';
    _owner.text = t?.owner ?? '';
    _detail.text = t?.detail ?? '';
    _deadline.text = t?.deadline ?? '';
    _ticketNo.text = t?.ticketNo ?? '';
    _photoUrls = <String, List<String>>{};
    if (t != null) t.photoUrls.forEach((k, v) => _photoUrls[k] = List<String>.from(v));
    final opts = govStatusOptionsOf(_biz);
    _status = (t != null && opts.contains(t.status)) ? t.status : (opts.isNotEmpty ? opts.first : '待处理');
    for (final f in govFieldDefsOf(_biz)) {
      _fieldCtrls[f.key] = TextEditingController(text: (t != null ? (t.bizFields[f.key] ?? '') : ''));
    }
  }

  @override
  void dispose() {
    _title.dispose(); _building.dispose(); _unit.dispose(); _owner.dispose();
    _detail.dispose(); _deadline.dispose(); _ticketNo.dispose();
    for (final c in _fieldCtrls.values) { c.dispose(); }
    super.dispose();
  }

  void _switchBiz(String newBiz) {
    if (newBiz == _biz) return;
    setState(() {
      _biz = newBiz;
      _fieldCtrls.clear();
      for (final f in govFieldDefsOf(_biz)) {
        _fieldCtrls[f.key] = TextEditingController();
      }
      final opts = govStatusOptionsOf(_biz);
      _status = opts.isNotEmpty ? opts.first : '待处理';
    });
  }

  Future<void> _submit() async {
    final store = context.read<AppStore>();
    final me = store.me;
    if (!me.isSuperAdmin) {
      _toast('仅超级管理员可录入');
      return;
    }
    if (_title.text.trim().isEmpty && _building.text.trim().isEmpty) {
      _toast('请至少填写标题或位置');
      return;
    }
    // 必填字段校验
    for (final f in govFieldDefsOf(_biz)) {
      if (f.required && (_fieldCtrls[f.key]?.text.trim().isEmpty ?? true)) {
        _toast('请填写「${f.label}」');
        return;
      }
    }
    setState(() => _saving = true);
    final now = DateTime.now().toString();
    final bizFields = <String, String>{};
    for (final f in govFieldDefsOf(_biz)) {
      final v = _fieldCtrls[f.key]?.text.trim() ?? '';
      if (v.isNotEmpty) bizFields[f.key] = v;
    }
    // 分类定制值回填到通用字段，保证列表/详情/推送都有数据
    final derivedTitle = _title.text.trim().isNotEmpty
        ? _title.text.trim()
        : (bizFields['plateNo'] ?? bizFields['animalType'] ?? bizFields['buildType'] ?? bizFields['pileType'] ?? '${govBizLabel(_biz)}工单');
    final derivedBuilding = _building.text.trim().isNotEmpty
        ? _building.text.trim()
        : (bizFields['parkLocation'] ?? bizFields['storeLocation'] ?? bizFields['involvedHousehold'] ?? '');
    final derivedOwner = _owner.text.trim().isNotEmpty
        ? _owner.text.trim()
        : (bizFields['owner'] ?? bizFields['landlord'] ?? '');

    final t = GovTicket(
      id: _id.isNotEmpty ? _id : store.newGovId(),
      source: 'app', origin: 'app', biz: _biz, status: _status,
      ticketNo: _ticketNo.text.trim(), title: derivedTitle,
      building: derivedBuilding, unit: _unit.text.trim(),
      owner: derivedOwner, detail: _detail.text.trim(),
      deadline: _deadline.text.trim(), assigneeName: _owner.text.trim(),
      importedAt: now, createdBy: me.id,
      createdAt: _createdAt.isNotEmpty ? _createdAt : now, updatedAt: now,
      photoUrls: _photoUrls, bizFields: bizFields,
      raw: {
        'origin': 'app', 'biz': _biz,
        ...bizFields,
        'title': derivedTitle, 'building': derivedBuilding, 'owner': derivedOwner,
        'status': _status, 'detail': _detail.text.trim(),
      },
    );
    final ok = await store.saveGovTicket(t);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      _toast('已保存并同步云端');
      Navigator.pop(context);
    } else {
      // v15.3：明确告知未同步，用户可在列表点"补推"重试
      _toast('⚠️ 未同步云端！已存本地，请在列表点云上传按钮补推');
    }
  }

  Future<void> _delete() async {
    if (_id.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1D24),
        title: const Text('确认删除', style: TextStyle(color: Colors.white, fontSize: 15)),
        content: const Text('删除后该工单不再显示，确定吗？', style: TextStyle(color: Color(0xFFB5BCC9), fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _saving = true);
    final ok = await context.read<AppStore>().deleteGovTicket(_id);
    if (!mounted) return;
    Navigator.pop(context);
    _toast(ok ? '已删除' : '已删本地（云端暂不可达）');
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.ticket != null;
    final fields = govFieldDefsOf(_biz);
    return Scaffold(
      backgroundColor: const Color(0xFF101218),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1D24),
        elevation: 0,
        title: Text(isEdit ? '编辑治理工单' : '新增治理工单', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          if (isEdit)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              tooltip: '删除',
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // 业务分类选择（新增时可改，编辑时锁定）
          _sectionTitle('业务分类'),
          _chipWrap(
            kGovBizList.map((b) => b.code).toList(),
            _biz,
            (code) => isEdit ? null : _switchBiz(code),
            labelOf: (code) => govBizLabel(code),
          ),
          const SizedBox(height: 16),

          // 通用字段
          _sectionTitle('基本信息'),
          _field(_title, '标题', hint: '如 10号楼门口违停 / 5-2-1101 群租'),
          _field(_building, '位置/楼栋', hint: '如 10号楼 / 5-2-1101'),
          _field(_unit, '单元/房号', hint: '选填'),
          _field(_owner, '责任人/业主', hint: '选填'),
          const SizedBox(height: 2),
          _statusPicker(),
          const SizedBox(height: 10),
          _dateField(),
          _field(_ticketNo, '工单编号', hint: '选填，系统可自动生成'),
          const SizedBox(height: 16),

          // 分类定制字段
          _sectionTitle('${govBizLabel(_biz)} · 专属字段'),
          ...fields.map((f) => _customField(f)).toList(),
          const SizedBox(height: 16),

          // 现场照片
          PhotoPickerWidget(
            paths: _photoUrls['beforePhotos'] ?? const [],
            label: '现场照片',
            kind: 'gov',
            metaBuilder: () => PhotoMeta(project: '悦和园 · 综合治理 · ${govBizLabel(_biz)}', location: _building.text.trim(), shooter: context.read<AppStore>().me.name, note: _title.text.trim()),
            onChanged: (v) => setState(() => _photoUrls['beforePhotos'] = v),
          ),
          const SizedBox(height: 12),
          // 整改照片
          PhotoPickerWidget(
            paths: _photoUrls['afterPhotos'] ?? const [],
            label: '整改/复查照片',
            kind: 'gov',
            metaBuilder: () => PhotoMeta(project: '悦和园 · 综合治理整改 · ${govBizLabel(_biz)}', location: _building.text.trim(), shooter: context.read<AppStore>().me.name, note: _title.text.trim()),
            onChanged: (v) => setState(() => _photoUrls['afterPhotos'] = v),
          ),
          const SizedBox(height: 12),
          _field(_detail, '补充说明（多行）', hint: '选填', maxLines: 3),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity, height: 46,
            child: FilledButton(
              onPressed: _saving ? null : _submit,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
              child: Text(_saving ? '保存中…' : (isEdit ? '保存修改' : '创建工单'), style: const TextStyle(fontSize: 14, color: Colors.white)),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _sectionTitle(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(s, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFF0AA2C))),
  );

  Widget _field(TextEditingController c, String label, {String hint = '', int maxLines = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: c, maxLines: maxLines,
      style: const TextStyle(fontSize: 13, color: Colors.white),
      decoration: InputDecoration(
        labelText: label, hintText: hint,
        labelStyle: const TextStyle(color: Color(0xFFB5BCC9), fontSize: 12),
        hintStyle: const TextStyle(color: Color(0xFF707B8E), fontSize: 12),
        filled: true, fillColor: const Color(0xFF1A1D24),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2A2E38))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2A2E38))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFF0AA2C))),
      ),
    ),
  );

  Widget _customField(GovFieldDef f) {
    final ctrl = _fieldCtrls[f.key]!;
    if (f.type == GovFieldType.select) {
      final opts = f.options;
      final current = ctrl.text;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${f.label}${f.required ? ' *' : ''}', style: const TextStyle(fontSize: 12, color: Color(0xFFB5BCC9))),
          const SizedBox(height: 5),
          _chipWrap(opts, current.isEmpty ? null : current, (v) => setState(() => ctrl.text = v)),
        ]),
      );
    }
    if (f.type == GovFieldType.textarea) {
      return _field(ctrl, '${f.label}${f.required ? ' *' : ''}', hint: f.hint, maxLines: 3);
    }
    return _field(ctrl, '${f.label}${f.required ? ' *' : ''}', hint: f.hint);
  }

  Widget _chipWrap(List<String> items, String? selected, void Function(String)? onTap, {String Function(String)? labelOf}) {
    return Wrap(spacing: 8, runSpacing: 6, children: items.map((code) {
      final sel = code == selected;
      return GestureDetector(
        onTap: onTap == null ? null : () => onTap(code),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFD4302B) : const Color(0xFF1A1D24),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: sel ? const Color(0xFFD4302B) : const Color(0xFF2A2E38)),
          ),
          child: Text(labelOf?.call(code) ?? code, style: TextStyle(fontSize: 11.5, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: sel ? Colors.white : const Color(0xFFB5BCC9))),
        ),
      );
    }).toList());
  }

  Widget _statusPicker() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('处理状态', style: TextStyle(fontSize: 12, color: Color(0xFFB5BCC9))),
    const SizedBox(height: 5),
    _chipWrap(govStatusOptionsOf(_biz), _status, (v) => setState(() => _status = v), labelOf: (s) => govStatusLabelFrom(_biz, s)),
  ]);

  Widget _dateField() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: GestureDetector(
      onTap: () async {
        final now = DateTime.now();
        final d = await cnPickDate(context,
          initialDate: DateTime.tryParse(_deadline.text) ?? now,
          firstDate: now.subtract(const Duration(days: 365)),
          lastDate: now.add(const Duration(days: 730)),
        );
        if (d != null) setState(() => _deadline.text = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF2A2E38))),
        child: Row(children: [
          const Icon(Icons.event_outlined, size: 15, color: Color(0xFF707B8E)),
          const SizedBox(width: 8),
          Text(_deadline.text.isEmpty ? '截止日期（点选）' : '截止：${_deadline.text}', style: TextStyle(fontSize: 12.5, color: _deadline.text.isEmpty ? const Color(0xFF707B8E) : Colors.white)),
        ]),
      ),
    ),
  );
}

/// 从 statusMap 取显示文字（避免构造 GovTicket）
String govStatusLabelFrom(String biz, String status) {
  final meta = biz == 'legacy' ? kGovLegacy : govBizOf(biz);
  return meta.statusMap[status]?[0] ?? status;
}
