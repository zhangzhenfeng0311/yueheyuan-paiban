/// 危险作业审批 · 详情页
/// 申报信息 → 公司必备资料清单核对 → 管理员审批 → 施工 → 完工验收 → 流转留痕
/// 核心红线：状态为 pending / rejected 时一律不得施工，页面顶部常驻红条提示。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../photo_image.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';
import 'specialops_constants.dart';

class SpecialOpDetailPage extends StatefulWidget {
  final String id;
  const SpecialOpDetailPage({super.key, required this.id});

  @override
  State<SpecialOpDetailPage> createState() => _SpecialOpDetailPageState();
}

class _SpecialOpDetailPageState extends State<SpecialOpDetailPage> {
  final _approveNote = TextEditingController();
  final _rejectReason = TextEditingController();
  final _leader = TextEditingController();
  final _completionNote = TextEditingController();
  List<String> _completionPhotos = [];

  /// 施工中四级巡查定义（照片存 docPhotos[key]，人/说明/时间进 history）
  /// v17.8 起将「工程部 / 秩维部巡查」拆为「工程部巡查」「秩维部巡查」两张独立卡
  static const List<Map<String, String>> kInspections = [
    {'key': 'insp_engineering', 'label': '工程部巡查', 'icon': '🛠️', 'color': '5AA9F0',
     'hint': '巡查施工现场安全措施、人员持证、防护到位、作业票执行情况'},
    {'key': 'insp_zhiwei', 'label': '秩维部巡查', 'icon': '🛡️', 'color': '2EC4A6',
     'hint': '秩维部巡查现场秩序、隐患提示、整改要求及作业执行情况'},
    {'key': 'insp_manager', 'label': '项目经理巡查', 'icon': '👷', 'color': 'F0AA2C',
     'hint': '项目经理现场巡查意见、发现问题及整改要求'},
    {'key': 'insp_branch', 'label': '分公司副经理巡查', 'icon': '🏢', 'color': 'B388FF',
     'hint': '分公司副经理抽查意见、风险提示及整改要求'},
  ];
  final Map<String, List<String>> _inspPhotos = {};
  final Map<String, TextEditingController> _inspNotes = {};
  final Map<String, TextEditingController> _inspBy = {};

  /// 管理员审批时逐项勾选公司必备资料（本次操作勾选，随 note 留痕）
  final Set<String> _checkedDocs = {};
  /// 管理员驳回时勾选的不合格/缺失资料项 key
  final Set<String> _rejectDocKeys = {};
  /// 驳回后申报人补充的资料照片（按资料 key），补照后随重提一起提交
  late Map<String, List<String>> _resubmitDocs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final so = context.read<AppStore>().specialOps.firstWhere(
      (x) => x.id == widget.id,
      orElse: () => SpecialOpTicket(),
    );
    _resubmitDocs = Map<String, List<String>>.from(so.docPhotos);
  }

  @override
  void dispose() {
    _approveNote.dispose();
    _rejectReason.dispose();
    _leader.dispose();
    _completionNote.dispose();
    for (final c in _inspNotes.values) { c.dispose(); }
    for (final c in _inspBy.values) { c.dispose(); }
    super.dispose();
  }

  String _fmt(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso.isEmpty ? '—' : iso;
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _info(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 78, child: Text(k, style: const TextStyle(fontSize: 11, color: Colors.white54))),
          Expanded(child: Text(v.isEmpty ? '—' : v, style: TextStyle(fontSize: 12, color: color ?? Colors.white, height: 1.45))),
        ]),
      );

  Widget _photosRow(List<String> paths, String label) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
        const SizedBox(height: 8),
        if (paths.isEmpty)
          const Text('暂无照片', style: TextStyle(fontSize: 11, color: Colors.white38))
        else
          Wrap(spacing: 8, runSpacing: 8, children: paths.map((p) => GestureDetector(
            onTap: () => previewPhoto(context, p),
            child: ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoImage(p, width: 86, height: 86)),
          )).toList()),
      ]);

  /// 补照重提的目标资料项：驳回指定了缺项就只补这些，否则补全部必填项
  List<OpDoc> resubmitTargets(SpecialOpTicket so, List<OpDoc> docs, List<OpDoc> requiredDocs) {
    if (so.rejectDocs.isEmpty) return requiredDocs;
    return so.rejectDocs.map((k) => docs.firstWhere((x) => x.key == k, orElse: () => OpDoc(k, k))).toList();
  }

  /// 补照卡片：每个驳回缺项下挂拍照位置，水印带资料名，补完写回 _resubmitDocs
  List<Widget> _resubmitDocCards(SpecialOpTicket so, List<OpDoc> targets) {
    return targets.map((d) {
      final paths = _resubmitDocs[d.key] ?? const <String>[];
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(d.icon, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 6),
            Expanded(child: Text(d.label, style: TextStyle(fontSize: 11.5, color: paths.isEmpty ? const Color(0xFFFFB3AE) : const Color(0xFF6EE0AC), fontWeight: FontWeight.w700))),
            Text(paths.isEmpty ? '待补照' : '已补 ${paths.length} 张', style: TextStyle(fontSize: 10, color: paths.isEmpty ? const Color(0xFFE85C5C) : const Color(0xFF6EE0AC))),
          ]),
          const SizedBox(height: 7),
          PhotoPickerWidget(
            paths: paths, label: '补充${d.label}', kind: 'specialop_doc',
            metaBuilder: () => PhotoMeta(
              project: '悦和园 · 特种作业补照',
              location: '${branchProjectName(so.project)} ${so.location}',
              shooter: so.submittedBy.isNotEmpty ? so.submittedBy : '申报人', note: '${so.permitNo} · ${d.label}',
            ),
            onChanged: (v) => setState(() => _resubmitDocs = {..._resubmitDocs, d.key: v}),
          ),
        ]),
      );
    }).toList();
  }

  Widget _card(List<Widget> children) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _sectionTitle(String t, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color ?? Colors.white)),
      );

  /// 待审批阶段补传资料卡：只列当前还没拍照的资料项（如企安安报备截图），补拍后原地保存、不重置审批
  Widget _supplementCard(BuildContext context, AppStore store, SpecialOpTicket so, List<OpDoc> docs) {
    final me = store.me;
    // 还没拍照的资料项（必填优先，再补选填缺失项）
    final missing = docs.where((d) => (so.docPhotos[d.key] ?? const <String>[]).isEmpty).toList();
    if (missing.isEmpty) return const SizedBox.shrink();
    final picked = missing.map((d) => _resubmitDocs[d.key] ?? const <String>[]).map((l) => l.length).reduce((a, b) => a + b);
    return _card([
      _sectionTitle('补充资料（${missing.length} 项未拍照 · 如企安安报备截图）', color: const Color(0xFF5AA9F0)),
      Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_isSubmitterView(so, me) ? '给下列未拍照的资料项补拍/上传，保存后原地生效、无需重新申报。' : '管理员代为补充下列未拍照资料，保存后原地生效。',
        style: const TextStyle(fontSize: 10.5, color: Color(0xFFFFD98A), height: 1.4))),
      ..._resubmitDocCards(so, missing),
      const SizedBox(height: 10),
      SizedBox(height: 42, width: double.infinity, child: FilledButton(
        onPressed: _busy ? null : () => _supplement(context, store, so, missing, picked),
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3D8BF2)),
        child: const Text('保存补充资料', style: TextStyle(fontSize: 13, color: Colors.white))
      )),
    ]);
  }

  Future<void> _supplement(BuildContext context, AppStore store, SpecialOpTicket so, List<OpDoc> targets, int picked) async {
    if (picked == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先为至少一项资料拍照/上传再保存')));
      return;
    }
    setState(() => _busy = true);
    // 待审批补传：走 resubmitSpecialOp（pending→pending，只写 docPhotos 与留痕，不动审批人/批复时间）
    final ok = await store.resubmitSpecialOp(so.id, docPhotos: _resubmitDocs, note: '补传资料 ${picked} 张（原地保存）');
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? '补充资料已保存，仍在待审批' : '保存失败，云端未写入，请重试')));
    }
  }

  /// 是否申报人视角（决定补传区文案；与 build 内 isSubmitter 口径一致）
  bool _isSubmitterView(SpecialOpTicket so, AppUser me) =>
      so.submittedBy.isNotEmpty && (so.submittedBy == me.name || so.submittedBy == me.id);

  Future<void> _approve(BuildContext context, AppStore store, SpecialOpTicket so) async {
    final docs = opDocsOf(so.opType);
    final required = docs.where((d) => d.required).toList();
    if (_checkedDocs.length < required.length) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('请先逐项勾选 ${required.length} 项必备资料，确认齐备后才能批准')));
      return;
    }
    final noPhoto = required
        .where((d) => (so.docPhotos[d.key] ?? []).isEmpty)
        .map((d) => d.label)
        .toList();
    if (noPhoto.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          '以下 ${noPhoto.length} 项必填资料未拍照，不能批准：${noPhoto.take(3).join('、')}${noPhoto.length > 3 ? '…' : ''}')));
      return;
    }
    setState(() => _busy = true);
    final missing = docs.where((d) => !d.required).where((d) => !_checkedDocs.contains(d.key)).map((d) => d.label).join('、');
    final note = _approveNote.text.trim().isEmpty
        ? '已核验必备资料 ${required.length} 项齐全${missing.isEmpty ? '' : '；选填资料未提供：$missing'}，同意施工'
        : '${_approveNote.text.trim()}（已核验必备资料 ${required.length} 项）';
    final success = await store.approveSpecialOp(so.id, note: note);
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success ? '已批准，申报人将收到通知，现在可以开工' : '批准失败，云端写入未成功，请重试')));
    }
  }

  Future<void> _reject(BuildContext context, AppStore store, SpecialOpTicket so) async {
    final docs = opDocsOf(so.opType);
    _rejectDocKeys.clear();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(builder: (dctx, setDlg) => AlertDialog(
        title: const Text('驳回特种作业申报'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('勾选不合格 / 缺失的资料照片项（申报人可据此补充后重提）：', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ...docs.map((doc) => CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: _rejectDocKeys.contains(doc.key),
            onChanged: (v) => setDlg(() {
              if (v == true) _rejectDocKeys.add(doc.key); else _rejectDocKeys.remove(doc.key);
            }),
            title: Text('${doc.icon} ${doc.label}${doc.required ? '' : '（选填）'}', style: const TextStyle(fontSize: 12)),
          )),
          const SizedBox(height: 8),
          TextField(controller: _rejectReason, maxLines: 3, decoration: const InputDecoration(hintText: '补充说明（必填，如：照片模糊/过期、缺现场监护照）')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('确认驳回')),
        ],
      )),
    );
    if (ok != true) return;
    final reason = _rejectReason.text.trim();
    if (reason.length < 2 && _rejectDocKeys.isEmpty) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写驳回原因或勾选不合格资料项')));
      return;
    }
    setState(() => _busy = true);
    final finalReason = reason.isEmpty ? '资料照片不合格' : reason;
    final success = await store.rejectSpecialOp(so.id, reason: finalReason, rejectDocs: _rejectDocKeys.toList());
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success ? '已驳回，申报人可补充资料后重新提交' : '驳回失败，云端写入未成功，请重试')));
    }
  }

  Future<void> _complete(BuildContext context, AppStore store, SpecialOpTicket so) async {
    // 完工前四级巡查必须全部留痕（每板块至少 1 张照片并已点保存）
    final unsaved = kInspections.where((d) {
      final k = d['key']!;
      return (_inspPhotos[k] ?? []).isNotEmpty && (so.docPhotos[k] ?? []).isEmpty;
    }).map((d) => d['label']!).toList();
    if (unsaved.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('以下巡查已选照片但未保存，请先点「保存巡查记录」：${unsaved.join('、')}')));
      return;
    }
    final missing = kInspections.where((d) => (so.docPhotos[d['key']!] ?? []).isEmpty).map((d) => d['label']!).toList();
    if (missing.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('完工前须完成四级巡查并各上传至少 1 张照片：${missing.join('、')}')));
      return;
    }
    if (_completionPhotos.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('公司要求完工现场照不少于 4 张（作业前/中/后/清场各角度）')));
      return;
    }
    if (_completionNote.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写验收人签字与验收说明')));
      return;
    }
    setState(() => _busy = true);
    final note = '验收人：${store.me.name}；${_completionNote.text.trim()}';
    await store.completeSpecialOp(so.id, completionPhotos: _completionPhotos, note: note);
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已完工验收，作业闭环')));
    }
  }

  Future<void> _saveInspection(BuildContext context, AppStore store, SpecialOpTicket so, Map<String, String> def) async {
    final k = def['key']!;
    final photos = _inspPhotos[k] ?? const <String>[];
    if (photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先上传至少 1 张巡查照片')));
      return;
    }
    final by = _inspBy[k]?.text.trim() ?? '';
    final note = _inspNotes[k]?.text.trim() ?? '';
    if (note.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写巡查说明（不少于 2 个字）')));
      return;
    }
    setState(() => _busy = true);
    await store.saveSpecialOpInspection(so.id, key: k, label: def['label']!, photos: photos, by: by, note: note);
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(def['label']! + ' 已保存留痕')));
    }
  }

  /// 历史兼容：v17.8 前统一叫「工程部 / 秩维部巡查」；拆开后新卡片要兼容旧 history 的展示
  List<Map<String, String>> _historyMatchesFor(String label, SpecialOpTicket so) {
    switch (label) {
      case '工程部巡查':
        return so.history.where((h) => h['action'] == '工程部巡查' || h['action'] == '工程部 / 秩维部巡查' || h['action'] == '工程部/秩维部巡查').toList();
      case '秩维部巡查':
        return so.history.where((h) => h['action'] == '秩维部巡查' || h['action'] == '工程部 / 秩维部巡查' || h['action'] == '工程部/秩维部巡查').toList();
      default:
        return so.history.where((h) => h['action'] == label).toList();
    }
  }

  /// 单个巡查板块卡片：editable=true 可传照片/填说明/保存；否则只读展示留痕
  Widget _inspCard(BuildContext context, AppStore store, SpecialOpTicket so, Map<String, String> def, bool editable) {
    final k = def['key']!;
    final label = def['label']!;
    final color = Color(int.parse('FF' + def['color']!, radix: 16));
    _inspPhotos.putIfAbsent(k, () => List<String>.from(so.docPhotos[k] ?? const <String>[]));
    _inspBy.putIfAbsent(k, () => TextEditingController(text: store.me.name));
    _inspNotes.putIfAbsent(k, () => TextEditingController());
    final photos = _inspPhotos[k]!;
    final saved = _historyMatchesFor(label, so);
    final last = saved.isEmpty ? null : saved.last;

    return _card([
      Row(children: [
        Text(def['icon']!, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 7),
        Expanded(child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(color: color.withOpacity(0.16), borderRadius: BorderRadius.circular(6)),
          child: Text(photos.isEmpty ? '待巡查' : '已巡查 ${photos.length} 张', style: TextStyle(fontSize: 10, color: color)),
        ),
      ]),
      const SizedBox(height: 7),
      Text(def['hint']!, style: const TextStyle(fontSize: 10.5, color: Colors.white54, height: 1.4)),
      const SizedBox(height: 10),
      if (editable) ...[
        PhotoPickerWidget(
          paths: photos, label: '巡查照片', kind: 'specialop',
          metaBuilder: () => PhotoMeta(
            project: '悦和园 · 特种作业$label',
            location: '${branchProjectName(so.project)} ${so.location}',
            shooter: store.me.name, note: so.permitNo,
          ),
          onChanged: (v) => setState(() => _inspPhotos[k] = v),
        ),
        const SizedBox(height: 10),
        TextField(controller: _inspBy[k], style: const TextStyle(fontSize: 12, color: Colors.white),
          decoration: InputDecoration(hintText: '巡查人（默认当前操作人）', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
            filled: true, fillColor: const Color(0xFF101218), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
        const SizedBox(height: 8),
        TextField(controller: _inspNotes[k], maxLines: 2, style: const TextStyle(fontSize: 12, color: Colors.white),
          decoration: InputDecoration(hintText: '巡查说明（必填，如：安全防护到位 / 发现XX问题已要求整改）', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
            filled: true, fillColor: const Color(0xFF101218), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, height: 40, child: FilledButton(
          onPressed: _busy ? null : () => _saveInspection(context, store, so, def),
          style: FilledButton.styleFrom(backgroundColor: color),
          child: Text('保存巡查记录', style: TextStyle(fontSize: 12.5, color: color.computeLuminance() > 0.5 ? const Color(0xFF1A1D24) : Colors.white)),
        )),
      ] else ...[
        _photosRow(photos, '巡查照片（${photos.length} 张）'),
        if (last != null) ...[
          const SizedBox(height: 8),
          _info('巡查人', last['by'] ?? ''),
          _info('巡查时间', _fmt(last['at'] ?? '')),
          _info('巡查说明', last['note'] ?? ''),
        ],
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final idx = store.specialOps.indexWhere((x) => x.id == widget.id);
    if (idx < 0) return Scaffold(appBar: AppBar(title: const Text('作业详情')), body: const Center(child: Text('记录不存在')));
    final so = store.specialOps[idx];
    final me = store.me;
    final isAdmin = me.isAdmin;
    final stColor = Color(soStatusColor(so.status));
    final docs = opDocsOf(so.opType);
    final requiredDocs = docs.where((d) => d.required).toList();
    // submittedBy 存的是名字（me.name），历史数据可能存 id，两种都兼容：
    // 否则申报人本人看不到「开始施工 / 补充重提」按钮，需求落空。
    final isSubmitter = so.submittedBy.isNotEmpty && (so.submittedBy == me.name || so.submittedBy == me.id);
    final canApprove = so.status == soPending && isAdmin;
    // 「确认开工」只给申报人本人，审批人（管理员）批准后就无需再操作，不显示开工按钮
    final canStart = so.status == soApproved && isSubmitter;
    final canComplete = so.status == soInProgress && (isAdmin || isSubmitter || so.startedBy == me.name);
    final canResubmit = so.status == soRejected && (isAdmin || isSubmitter);
    // 待审批阶段允许补传资料（如企安安报备截图）：申报人本人或管理员都可补，补完原地回到待审批、不重置审批
    final canSupplement = so.status == soPending && (isAdmin || isSubmitter);
    final showApproval = so.status == soApproved || so.status == soInProgress || so.status == soCompleted;
    final showStarted = so.status == soInProgress || so.status == soCompleted;

    return Scaffold(
      appBar: AppBar(title: const Text('危险作业审批详情'), backgroundColor: const Color(0xFF7D1A17), actions: [
        if (isAdmin)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('删除这条作业申报？'),
                content: const Text('删除后所有设备同步移除，不可恢复。'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
                  TextButton(onPressed: () async {
                    await store.deleteSpecialOp(so.id);
                    if (context.mounted) { Navigator.pop(context); Navigator.pop(context); }
                  }, child: const Text('删除', style: TextStyle(color: Colors.red))),
                ],
              ),
            ),
          ),
      ]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _card([
          Row(children: [
            Expanded(child: Text(so.permitNo, style: const TextStyle(fontSize: 11.5, color: Colors.white54))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: stColor.withOpacity(0.17), borderRadius: BorderRadius.circular(6)), child: Text(kSoStatusLabel[so.status] ?? so.status, style: TextStyle(fontSize: 10.5, color: stColor))),
          ]),
          const SizedBox(height: 9),
          Row(children: [
            Text(opTypeIcon(so.opType), style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(child: Text(so.opLabel.isEmpty ? opTypeLabel(so.opType) : so.opLabel, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white, height: 1.4))),
          ]),
          const SizedBox(height: 8),
          Text('${branchProjectName(so.project)} · ${so.location}', style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
        ]),

        // 未批复不得施工：常驻红条（可驳回状态也同样警示）
        if (so.status == soPending || so.status == soRejected)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(color: const Color(0xFFE85C5C).withOpacity(0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE85C5C).withOpacity(0.5))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.warning_amber_rounded, size: 17, color: Color(0xFFE85C5C)),
              const SizedBox(width: 8),
              Expanded(child: Text(so.status == soPending ? '🔴 尚未批复，严禁施工！须经系统管理员核验资料并批准后方可开工。' : '🔴 申报已驳回，严禁施工！请补充资料后重新申报。', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), height: 1.4, fontWeight: FontWeight.w700))),
            ]),
          ),

        _card([
          _sectionTitle('申报信息'),
          _info('所属项目', branchProjectName(so.project)),
          _info('作业类型', so.opLabel.isEmpty ? opTypeLabel(so.opType) : so.opLabel),
          _info('作业地点', so.location),
          _info('施工单位', so.contractor),
          _info('联系人', so.contactPerson.isEmpty ? '' : '${so.contactPerson}${so.contactPhone.isNotEmpty ? ' · ${so.contactPhone}' : ''}'),
          _info('现场安全员', so.safetyOfficer),
          _info('计划期限', (so.startDate.isEmpty && so.endDate.isEmpty) ? '' : '${so.startDate.isEmpty ? '—' : so.startDate} 至 ${so.endDate.isEmpty ? '—' : so.endDate}'),
          _info('作业说明', so.desc),
          _info('申报人', '${so.submittedBy} · ${_fmt(so.submittedAt)}'),
          const SizedBox(height: 6),
          _photosRow(so.photos, '申报现场照（${so.photos.length} 张）'),
        ]),

        _card([
          _sectionTitle('必备资料清单（${requiredDocs.length} 项必填 · 依据国家/行业标准）', color: const Color(0xFFF0AA2C)),
          const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('批准前须逐项核验下列证照/方案/协议，每项标注国标依据。', style: TextStyle(fontSize: 10.5, color: const Color(0x99FFFFFF), height: 1.4))),
          const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('依据：《安全生产法》第30/43/49条、消防法第21条、消防〔2025〕20号、GB 23525、应急13号令（有限空间参照）、GB 30871-2022（危化仅参照）', style: TextStyle(fontSize: 9.5, color: Color(0xFF9CCBFA), height: 1.35))),
          ...docs.map((d) {
            final dp = so.docPhotos[d.key] ?? const <String>[];
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.icon, style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 7),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${d.label}${d.required ? '' : '（选填）'}', style: TextStyle(fontSize: 11.5, color: d.required ? Colors.white : Colors.white54, height: 1.35)),
                    const SizedBox(height: 2),
                    Text('依据：${d.basis}', style: const TextStyle(fontSize: 9.5, color: Color(0xFF9CCBFA), height: 1.3)),
                  ])),
                  if (canApprove)
                    SizedBox(
                      width: 26, height: 26,
                      child: Checkbox(
                        value: _checkedDocs.contains(d.key),
                        onChanged: (v) => setState(() {
                          if (v == true) _checkedDocs.add(d.key); else _checkedDocs.remove(d.key);
                        }),
                        activeColor: const Color(0xFF1FB573),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ]),
                const SizedBox(height: 5),
                Padding(padding: const EdgeInsets.only(left: 20), child: dp.isEmpty
                    ? Text('未上传资料照片', style: TextStyle(fontSize: 10, color: d.required ? const Color(0xFFE85C5C) : Colors.white38))
                    : Wrap(spacing: 6, runSpacing: 6, children: dp.map((p) => GestureDetector(
                        onTap: () => previewPhoto(context, p),
                        child: ClipRRect(borderRadius: BorderRadius.circular(6), child: PhotoImage(p, width: 52, height: 52)),
                      )).toList())),
              ]),
            );
          }),
          if (canApprove)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('已勾选 ${_checkedDocs.where((k) => requiredDocs.any((d) => d.key == k)).length}/${requiredDocs.length} 项必备资料', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _checkedDocs.length >= requiredDocs.length ? const Color(0xFF6EE0AC) : const Color(0xFFF0AA2C)))),
        ]),
        if ((kOpCompliance[so.opType] ?? const <String>[]).isNotEmpty)
          _card([
            _sectionTitle('国标现场合规要点（审批须确认）', color: const Color(0xFF9CCBFA)),
            const Padding(padding: EdgeInsets.only(bottom: 7), child: Text('资料齐备之外，现场还须落实下列国标硬要求：', style: TextStyle(fontSize: 10, color: Color(0x99FFFFFF), height: 1.4))),
            ...(kOpCompliance[so.opType] ?? const <String>[]).map((p) => Padding(padding: const EdgeInsets.only(bottom: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('• ', style: TextStyle(fontSize: 11, color: Color(0xFF9CCBFA))),
              Expanded(child: Text(p, style: const TextStyle(fontSize: 10.5, color: Color(0xCCFFFFFF), height: 1.35))),
            ]))),
          ]),

        if (showApproval)
          _card([
            _sectionTitle('审批结论', color: const Color(0xFF6EE0AC)),
            _info('批复人', so.approvedBy),
            _info('批复时间', _fmt(so.approvedAt)),
            _info('审批意见', so.history.where((h) => h['action'] == '批准').map((h) => h['note'] ?? '').join()),
          ]),

        if (so.status == soRejected)
          _card([
            _sectionTitle('驳回原因', color: const Color(0xFFE85C5C)),
            _info('驳回人', '${so.approvedBy} · ${_fmt(so.approvedAt)}'),
            _info('原因', so.rejectReason, color: const Color(0xFFFFB3AE)),
            if (so.rejectDocs.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('需补充 / 整改的资料照片：', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              ...so.rejectDocs.map((k) {
                final d = docs.firstWhere((x) => x.key == k, orElse: () => OpDoc(k, k));
                final hasPhoto = (_resubmitDocs[k] ?? const <String>[]).isNotEmpty;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(hasPhoto ? Icons.check_circle : Icons.radio_button_unchecked, size: 15, color: hasPhoto ? const Color(0xFF6EE0AC) : const Color(0xFFE85C5C)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('${d.icon} ${d.label}${hasPhoto ? ' · 已补充' : ' · 待补充'}', style: TextStyle(fontSize: 11.5, color: hasPhoto ? const Color(0xFF6EE0AC) : Colors.white70))),
                  ]),
                );
              }),
            ],
          ]),

        if (showStarted)
          _card([
            _sectionTitle('施工信息', color: const Color(0xFF5AA9F0)),
            _info('开工负责人', so.startedBy),
            _info('开工时间', _fmt(so.startedAt)),
          ]),

        // 完工后四级巡查留痕为只读展示（施工中在操作区显示可编辑卡片）
        if (so.status == soCompleted)
          ...kInspections.map((d) => _inspCard(context, store, so, d, false)),

        if (so.status == soCompleted)
          _card([
            _sectionTitle('完工验收', color: const Color(0xFF6EE0AC)),
            _info('验收人 / 时间', '${so.completedBy} · ${_fmt(so.completedAt)}'),
            _info('验收说明', so.completionNote),
            const SizedBox(height: 6),
            _photosRow(so.completionPhotos, '完工现场照（${so.completionPhotos.length} 张）'),
          ]),

        _card([
          _sectionTitle('流转留痕（${so.history.length}）'),
          const SizedBox(height: 2),
          ...so.history.map((x) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 82, child: Text(_fmt(x['at'] ?? ''), style: const TextStyle(fontSize: 10, color: Colors.white38))),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${x['action'] ?? ''} · ${x['by'] ?? ''}', style: const TextStyle(fontSize: 11.5, color: Color(0xFFF0AA2C))),
                    if ((x['note'] ?? '').isEmpty == false) Text(x['note']!, style: const TextStyle(fontSize: 10.5, color: Colors.white60, height: 1.4)),
                  ])),
                ]),
              )),
        ]),

        // ============ 操作区（按状态 + 权限）============
        if (canSupplement)
          _supplementCard(context, store, so, docs),

        if (canApprove)
          _card([
            _sectionTitle('管理员批复', color: const Color(0xFFF0AA2C)),
            const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('🔒 核验资料齐备后批准；批准前施工方不得开工。', style: TextStyle(fontSize: 10.5, color: Color(0xFFFFD98A), height: 1.4))),
            TextField(controller: _approveNote, maxLines: 2, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: InputDecoration(hintText: '审批意见（选填，如同意按方案施工）', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: SizedBox(height: 42, child: OutlinedButton(onPressed: _busy ? null : () => _reject(context, store, so), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE85C5C), side: const BorderSide(color: Color(0xFFE85C5C))), child: const Text('驳回')))),
              const SizedBox(width: 10),
              Expanded(child: SizedBox(height: 42, child: FilledButton(onPressed: _busy ? null : () => _approve(context, store, so), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)), child: const Text('核验齐备并批准', style: TextStyle(fontSize: 12, color: Colors.white))))),
            ]),
          ]),

        if (canStart)
          _card([
            _sectionTitle('开始施工', color: const Color(0xFF5AA9F0)),
            const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('✅ 已获批准，可开工。请填写现场施工负责人后开工。', style: TextStyle(fontSize: 10.5, color: Color(0xFF9CCBFA), height: 1.4))),
            TextField(controller: _leader, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: InputDecoration(hintText: '施工负责人（选填，默认当前操作人）', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
            const SizedBox(height: 12),
            SizedBox(height: 42, width: double.infinity, child: FilledButton(onPressed: _busy ? null : () async {
              setState(() => _busy = true);
              await store.startSpecialOp(so.id, leader: _leader.text.trim());
              if (mounted) { setState(() => _busy = false); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已开工，完工后请上传现场照并验收'))); }
            }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3D8BF2)), child: const Text('确认开工', style: TextStyle(fontSize: 13, color: Colors.white)))),
          ]),

        if (canComplete) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Text('施工中巡查留痕（四级巡查均须上传照片，完工前完成）', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF9CCBFA))),
          ),
          ...kInspections.map((d) => _inspCard(context, store, so, d, true)),
        ],

        if (canComplete)
          _card([
            _sectionTitle('完工验收（需 4 张现场照 + 验收人签字）'),
            const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('🔒 公司要求：完工现场照不少于 4 张（作业前/中/后/清场各角度），并填写验收人签字与验收说明。', style: TextStyle(fontSize: 10.5, color: const Color(0x99FFFFFF), height: 1.4))),
            PhotoPickerWidget(
              paths: _completionPhotos, label: '完工现场照', kind: 'specialop',
              metaBuilder: () => PhotoMeta(project: '悦和园 · 特种作业完工验收', location: '${branchProjectName(so.project)} ${so.location}', shooter: me.name, note: so.permitNo),
              onChanged: (v) => setState(() => _completionPhotos = v),
            ),
            const SizedBox(height: 10),
            TextField(controller: _completionNote, maxLines: 3, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: InputDecoration(hintText: '验收人签字 + 验收说明（必填，如：现场已恢复、无遗留隐患）', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
            const SizedBox(height: 12),
            SizedBox(height: 42, width: double.infinity, child: FilledButton(onPressed: _busy ? null : () => _complete(context, store, so), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)), child: const Text('确认完工验收并闭环', style: TextStyle(fontSize: 13, color: Colors.white)))),
          ]),

        if (canResubmit)
          _card([
            _sectionTitle('补充资料并重新申报', color: const Color(0xFFF0AA2C)),
            const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('按驳回要求补充/重拍下列资料照片，补齐后重新提交，回到「待审批」。', style: TextStyle(fontSize: 10.5, color: Color(0xFFFFD98A), height: 1.4))),
            ..._resubmitDocCards(so, resubmitTargets(so, docs, requiredDocs)),
            const SizedBox(height: 10),
            SizedBox(height: 42, width: double.infinity, child: FilledButton(onPressed: _busy ? null : () async {
              final targets = resubmitTargets(so, docs, requiredDocs);
              final missing = targets.where((d) => (_resubmitDocs[d.key] ?? const <String>[]).isEmpty).map((d) => d.label).toList();
              if (missing.isNotEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('请先补充这些资料照片：${missing.take(3).join('、')}${missing.length > 3 ? '…' : ''}')));
                return;
              }
              setState(() => _busy = true);
              final success = await store.resubmitSpecialOp(
                so.id, docPhotos: _resubmitDocs,
                note: '已补充 ${targets.length} 项资料后重新申报',
              );
              if (mounted) {
                setState(() => _busy = false);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success ? '已重新提交，等待管理员批复' : '提交失败，云端写入未成功，请重试')));
              }
            }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF0AA2C)), child: const Text('补齐并提交审批', style: TextStyle(fontSize: 13, color: Color(0xFF1A1D24))))),
          ]),

        const SizedBox(height: 20),
      ]),
    );
  }
}
