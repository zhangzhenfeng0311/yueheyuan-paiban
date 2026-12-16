/// 分公司管理 · 安全管理 · 巡查留痕
/// C4 商业消防安全检查：按【商户】逐户检查，每户独立一条 fire_checklist 记录。
/// 4 个子项逐项拍照 + 逐项标正常/异常；烟道清洗项按 3 个月周期，
/// 录入清洗记录日期后自动顺延 3 个月，期间免检；可标记"不涉及烟道清洗"。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';
import 'commercial_merchants.dart';
import 'pdf_preview_page.dart';

/// 4 个检查子项（顺序固定，与 note 汇总、照片水印一一对应）
const List<String> kCommercialFireItems = [
  '消防设备设施是否完好',
  '安全指示灯是否完好',
  '消火栓有无遮挡',
  '烟道清洗记录',
];
const int kFlueItemIndex = 3;

class CommercialFireCheckPage extends StatefulWidget {
  final String project;
  final String month;
  final String room;      // 房间号，如 9-101；手动商户可为店名
  final String shopName;  // 店名
  const CommercialFireCheckPage({
    super.key,
    required this.project,
    required this.month,
    required this.room,
    required this.shopName,
  });

  @override
  State<CommercialFireCheckPage> createState() => _CommercialFireCheckPageState();
}

class _CommercialFireCheckPageState extends State<CommercialFireCheckPage> {
  final _area = TextEditingController();
  // 每项：true=正常 / false=异常（默认正常，异常需填说明）
  final List<bool> _ok = List.filled(kCommercialFireItems.length, true);
  // 每项照片
  final List<List<String>> _photos = List.generate(kCommercialFireItems.length, (_) => <String>[]);
  // 每项异常说明
  final List<TextEditingController> _issueCtrls =
      List.generate(kCommercialFireItems.length, (_) => TextEditingController());
  // PDF 附件（烟道清洗记录等资料）
  final List<String> _pdfRefs = [];
  final List<String> _pdfNames = [];
  // 「发现消防隐患」开关
  bool _hasIssue = false;
  final _extraIssue = TextEditingController();
  String _risk = 'mid';
  AppUser? _assignee;
  bool _saving = false;

  // 烟道清洗档案（跨月留存）：上次清洗日期 + 是否不涉及
  bool _flueNA = false;         // 档案标记：不涉及烟道清洗（跨月）
  String _flueClean = '';       // 上次清洗日期
  bool _flueForceCheck = false; // 本地：本期撤销免检、照常检查（不改历史档案）
  final _flueDateCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _area.text = '${widget.room} ${widget.shopName}'.trim();
    final store = context.read<AppStore>();
    final code = c4FlueCode(widget.room);
    final arch = store.fireChecklist.where((r) => r.code == code).toList();
    // 取最新一条档案
    Map<String, dynamic> a = {'cleanDate': '', 'notApplicable': false};
    if (arch.isNotEmpty) {
      arch.sort((a, b) => b.doneAt.compareTo(a.doneAt));
      a = decodeFlueArchive(arch.first.note);
    }
    _flueNA = (a['notApplicable'] as bool?) ?? false;
    _flueClean = (a['cleanDate'] as String?) ?? '';
    _flueDateCtrl.text = _flueClean;
  }

  /// 本期烟道是否免检：本期撤销免检时不跳过；标记不涉及或未满 3 个月则跳过
  bool get _flueSkip {
    if (_flueForceCheck) return false;
    if (_flueNA) return true;
    return _flueClean.isNotEmpty && !flueDueNow(_flueClean);
  }

  /// 点「不涉及 / 撤销不涉及」：即时生效并落档案，后续月份自动免检
  Future<void> _setFlueNotApplicable(bool na) async {
    final store = context.read<AppStore>();
    setState(() {
      _flueNA = na;
      _flueForceCheck = false;
    });
    await store.saveFireCheck(
      widget.project, 'archive', c4FlueCode(widget.room),
      done: false,
      note: encodeFlueArchive(cleanDate: _flueClean, notApplicable: na),
      area: '${widget.room} ${widget.shopName}'.trim(),
    );
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      na ? '${widget.room} 已标记「不涉及烟道清洗」，该户烟道项永久免检'
         : '${widget.room} 已撤销「不涉及」，烟道清洗按 3 个月周期检查',
    )));
  }

  @override
  void dispose() {
    _area.dispose();
    _extraIssue.dispose();
    _flueDateCtrl.dispose();
    for (final c in _issueCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  /// 选 PDF 附件
  Future<void> _pickPdf() async {
    final r = await PhotoService.pickPdf(kind: 'firecheck');
    if (r == null) return;
    if (r['error'] != null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r['error']!), backgroundColor: const Color(0xFFD4302B)));
      return;
    }
    setState(() {
      _pdfRefs.add(r['ref'] ?? '');
      _pdfNames.add(r['name'] ?? '附件.pdf');
    });
  }

  /// 选烟道清洗记录日期
  Future<void> _pickFlueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_flueDateCtrl.text) ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      helpText: '选择烟道清洗记录日期',
    );
    if (picked != null && mounted) {
      setState(() => _flueDateCtrl.text =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
    }
  }

  /// 选整改责任人
  Future<void> _pickAssignee(BuildContext context, AppStore store) async {
    final users = store.users.where((u) => u.approved).toList();
    if (users.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('没有可选责任人，将默认派给你自己')));
      return;
    }
    final picked = await showModalBottomSheet<AppUser>(
      context: context,
      backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(15), child: Text('选择整改责任人', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
        ...users.map((u) => ListTile(
          leading: Icon(_assignee?.id == u.id ? Icons.person : Icons.person_outline, color: _assignee?.id == u.id ? const Color(0xFFF0AA2C) : Colors.white54, size: 20),
          title: Text(u.name, style: const TextStyle(fontSize: 13, color: Colors.white)),
          subtitle: u.isSuperAdmin ? const Text('超级管理员', style: TextStyle(fontSize: 10.5, color: Color(0xFFFF8A80))) : (u.isAdmin ? const Text('管理员', style: TextStyle(fontSize: 10.5, color: Color(0xFFF0AA2C))) : const Text('员工', style: TextStyle(fontSize: 10.5, color: Colors.white38))),
          onTap: () => Navigator.pop(context, u),
        )),
        const SizedBox(height: 10),
      ])),
    );
    if (picked != null) setState(() => _assignee = picked);
  }

  Future<void> _submit() async {
    // 1. 每项必须拍照（烟道本期免检除外）
    for (var i = 0; i < kCommercialFireItems.length; i++) {
      if (i == kFlueItemIndex && _flueSkip) continue;
      if (_photos[i].isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('「${kCommercialFireItems[i]}」尚未拍照，请逐项拍照留痕')));
        return;
      }
    }
    // 2. 烟道本期需查：必须填清洗记录日期
    if (iNeedsFlue() && _flueDateCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请填写/选择烟道清洗记录日期')));
      return;
    }
    // 3. 异常项必须填说明
    for (var i = 0; i < kCommercialFireItems.length; i++) {
      if (i == kFlueItemIndex && _flueSkip) continue;
      if (!_ok[i] && _issueCtrls[i].text.trim().length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('「${kCommercialFireItems[i]}」标记为异常，请填写问题描述')));
        return;
      }
    }

    setState(() => _saving = true);
    final store = context.read<AppStore>();
    final code = c4CheckCode(widget.room); // 每户独立：patrol_C4_<房间号>

    // 4. 合并 4 项照片
    final allPhotos = <String>[];
    for (final p in _photos) {
      allPhotos.addAll(p);
    }
    // 5. note 汇总每项结论
    final noteBuf = StringBuffer('【商业消防安全检查·4项】${widget.room} ${widget.shopName}｜');
    final issues = <String>[];
    for (var i = 0; i < kCommercialFireItems.length; i++) {
      if (i == kFlueItemIndex && _flueNA) {
        noteBuf.write('4.烟道清洗：不涉及；');
        continue;
      }
      if (i == kFlueItemIndex && !_flueForceCheck && _flueClean.isNotEmpty && !flueDueNow(_flueClean)) {
        noteBuf.write('4.烟道清洗：本期免检（上次 $_flueClean，下次 ${flueNextDueText(_flueClean)}）；');
        continue;
      }
      if (_ok[i]) {
        noteBuf.write('${i + 1}.${kCommercialFireItems[i]}：正常；');
      } else {
        final d = _issueCtrls[i].text.trim();
        noteBuf.write('${i + 1}.${kCommercialFireItems[i]}：异常—$d；');
        issues.add('【${widget.room} ${widget.shopName}·${kCommercialFireItems[i]}】$d');
      }
    }

    // 6. 隐患描述合并为一条
    final extra = _extraIssue.text.trim();
    if (_hasIssue && issues.isEmpty && extra.length < 2) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已开启「发现消防隐患」，请描述问题或在上方标记异常项')));
      return;
    }
    final allIssues = <String>[...issues];
    if (extra.isNotEmpty) allIssues.add(extra);
    final hasIssue = allIssues.isNotEmpty;

    // 7. 保存本户本月检查记录
    await store.saveFireCheck(
      widget.project, widget.month, code,
      done: true,
      photos: allPhotos,
      pdfs: _pdfRefs,
      pdfNames: _pdfNames,
      area: '${widget.room} ${widget.shopName}'.trim(),
      note: noteBuf.toString(),
      hasIssue: hasIssue,
      issueDesc: allIssues.join(' / '),
    );

    // 8. 保存烟道档案（清洗日期顺延 3 个月 / 不涉及），跨月留存
    final newClean = iNeedsFlue() ? _flueDateCtrl.text.trim() : _flueClean;
    final newNA = _flueNA;
    await store.saveFireCheck(
      widget.project, 'archive', c4FlueCode(widget.room),
      done: false,
      note: encodeFlueArchive(cleanDate: newClean, notApplicable: newNA),
      area: '${widget.room} ${widget.shopName}'.trim(),
    );

    // 9. 异常 → 自动立一条隐患工单
    String no = '';
    if (hasIssue) {
      no = await store.createHazardFromFireCheck(
        project: widget.project,
        checkCode: code,
        desc: '【商业消防安全检查·${widget.room} ${widget.shopName}】${allIssues.join('；')}',
        area: '${widget.room} ${widget.shopName}'.trim(),
        photos: allPhotos,
        sourceLabel: 'C · 巡查留痕 · 商业消防安全检查',
        risk: _risk,
        deadlineDays: hazardDeadlineDays(_risk),
        assigneeId: _assignee?.id ?? store.currentUserId,
        assigneeName: _assignee?.name ?? store.me.name,
      );
    }

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        no.isNotEmpty ? '${widget.room} 已留痕，异常已入隐患台账（$no）' : '${widget.room} 检查已留痕，证据已上传',
      )));
    }
  }

  /// 本期烟道是否需要检查（要拍照 + 填日期）
  bool iNeedsFlue() => !_flueSkip;

  Widget _itemCard(BuildContext context, int i, AppStore store) {
    final label = kCommercialFireItems[i];
    final isFlue = i == kFlueItemIndex;
    final flueSkip = isFlue && _flueSkip;
    final ok = _ok[i];
    final me = store.me;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1D24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: flueSkip ? Colors.white10 : (ok ? Colors.white10 : const Color(0xFFD4302B).withOpacity(0.6))),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 24, height: 24,
            decoration: BoxDecoration(color: flueSkip ? Colors.white24 : (ok ? const Color(0xFF1FB573) : const Color(0xFFD4302B)), borderRadius: BorderRadius.circular(7)),
            child: Center(child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700))),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: flueSkip ? Colors.white54 : Colors.white))),
        ]),
        const SizedBox(height: 10),
        if (flueSkip) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9)),
            child: Row(children: [
              const Icon(Icons.verified_outlined, size: 16, color: Color(0xFF6EE0AC)),
              const SizedBox(width: 8),
              Expanded(child: Text(
                _flueNA ? '该商户已标记「不涉及烟道清洗」，本期免检' : '本期免检（已满 3 个月周期未到），下次应查 ${flueNextDueText(_flueClean)}',
                style: const TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.4),
              )),
            ]),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 16, runSpacing: 6, children: [
            if (!_flueNA)
              GestureDetector(
                onTap: () => setState(() => _flueForceCheck = true),
                child: const Text('本期照常检查（撤销免检）', style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C), decoration: TextDecoration.underline)),
              ),
            GestureDetector(
              onTap: () => _setFlueNotApplicable(!_flueNA),
              child: Text(_flueNA ? '撤销「不涉及」，恢复烟道检查' : '标记「不涉及」，永久免检',
                style: const TextStyle(fontSize: 11, color: Color(0xFFF0AA2C), decoration: TextDecoration.underline)),
            ),
          ]),
        ] else ...[
          Row(children: [
            _stateChip(ok: true, selected: ok, onTap: () => setState(() => _ok[i] = true)),
            const SizedBox(width: 8),
            _stateChip(ok: false, selected: !ok, onTap: () => setState(() { _ok[i] = false; _hasIssue = true; })),
          ]),
          if (isFlue) ...[
            const SizedBox(height: 11),
            Row(children: [
              const Icon(Icons.calendar_today_outlined, size: 15, color: Color(0xFFF0AA2C)),
              const SizedBox(width: 6),
              const Text('烟道清洗记录日期', style: TextStyle(fontSize: 11.5, color: Colors.white70)),
              const Spacer(),
              GestureDetector(
                onTap: () => _setFlueNotApplicable(true),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.14), borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.7))),
                  child: const Text('不涉及', style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C))),
                ),
              ),
            ]),
            const SizedBox(height: 6),
            GestureDetector(
              onTap: _pickFlueDate,
              child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white12)),
                child: Row(children: [
                  Icon(Icons.event, size: 15, color: _flueDateCtrl.text.isEmpty ? Colors.white38 : const Color(0xFFF0AA2C)),
                  const SizedBox(width: 8),
                  Text(_flueDateCtrl.text.isEmpty ? '点击选择清洗记录日期（必填）' : _flueDateCtrl.text,
                    style: TextStyle(fontSize: 12.5, color: _flueDateCtrl.text.isEmpty ? Colors.white38 : Colors.white)),
                ])),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 5),
              child: Text('录入后自动顺延 3 个月，期间该户烟道项免检', style: TextStyle(fontSize: 10, color: Colors.white30)),
            ),
          ],
          if (!ok) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _issueCtrls[i],
              maxLines: 2,
              style: const TextStyle(fontSize: 12, color: Colors.white),
              decoration: InputDecoration(
                hintText: '请描述异常情况，如：3层安全指示灯不亮 / 消火栓被杂物遮挡',
                hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
                filled: true, fillColor: const Color(0xFF101218),
                contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: const Color(0xFFD4302B).withOpacity(0.5))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: const Color(0xFFD4302B).withOpacity(0.5))),
              ),
            ),
          ],
          const SizedBox(height: 10),
          PhotoPickerWidget(
            paths: _photos[i],
            label: '现场照片（必拍）',
            kind: 'firecheck',
            metaBuilder: () => PhotoMeta(
              project: '悦和园 · 分公司商业消防检查 · ${branchProjectName(widget.project)}',
              location: '${widget.room} ${widget.shopName}',
              shooter: me.name,
              note: 'C4 商业消防安全检查 · ${widget.room} ${widget.shopName} · $label',
            ),
            onChanged: (v) => setState(() => _photos[i] = v),
          ),
        ],
      ]),
    );
  }

  Widget _c4Field(String label, TextEditingController c, String hint, {int max = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 5),
          TextField(controller: c, maxLines: max, style: const TextStyle(fontSize: 12.5, color: Colors.white),
            decoration: InputDecoration(
              hintText: hint, hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
              filled: true, fillColor: const Color(0xFF101218),
              contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
            )),
        ]),
      );

  Widget _stateChip({required bool ok, required bool selected, required VoidCallback onTap}) {
    final color = ok ? const Color(0xFF1FB573) : const Color(0xFFD4302B);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.18) : const Color(0xFF101218),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? color : Colors.white12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ok ? Icons.check_circle_outline : Icons.error_outline, size: 15, color: selected ? color : Colors.white38),
          const SizedBox(width: 5),
          Text(ok ? '正常' : '异常', style: TextStyle(fontSize: 12, color: selected ? color : Colors.white54, fontWeight: selected ? FontWeight.w700 : FontWeight.normal)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('C4 · 商业消防安全检查'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.local_fire_department, size: 17, color: Color(0xFFF0AA2C)),
              const SizedBox(width: 7),
              Expanded(child: Text('${widget.room} · ${widget.shopName}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
            ]),
            const SizedBox(height: 8),
            const Text('4 项须逐项拍照留痕，水印自动带检查项、商户、部位、检查人与时间；标「异常」自动立隐患工单。烟道清洗每 3 个月查一次，录入日期后自动顺延。',
                style: TextStyle(fontSize: 11.5, color: Colors.white60, height: 1.5)),
          ]),
        ),
        const SizedBox(height: 14),
        ...List.generate(kCommercialFireItems.length, (i) => _itemCard(context, i, store)),
        const SizedBox(height: 12),
        // PDF 附件资料
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.picture_as_pdf_outlined, size: 16, color: Color(0xFFE85C5C)),
            const SizedBox(width: 5),
            const Text('PDF 附件资料（选填，≤30MB）', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const Spacer(),
            GestureDetector(
              onTap: _pickPdf,
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFE85C5C).withOpacity(0.14), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE85C5C))),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.upload_file, size: 14, color: Color(0xFFE85C5C)),
                  SizedBox(width: 4),
                  Text('选择 PDF', style: TextStyle(fontSize: 11.5, color: Color(0xFFE85C5C))),
                ])),
            ),
          ]),
          if (_pdfRefs.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...List.generate(_pdfRefs.length, (i) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => PdfPreviewPage(ref: _pdfRefs[i], name: _pdfNames[i]),
                )),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
                  child: Row(children: [
                    const Icon(Icons.picture_as_pdf, size: 15, color: Color(0xFFE85C5C)),
                    const SizedBox(width: 7),
                    Expanded(child: Text(_pdfNames[i], style: const TextStyle(fontSize: 11.5, color: Colors.white), overflow: TextOverflow.ellipsis)),
                    GestureDetector(
                      onTap: () => setState(() { _pdfRefs.removeAt(i); _pdfNames.removeAt(i); }),
                      child: const Icon(Icons.close, size: 15, color: Colors.white38),
                    ),
                  ])),
              ),
            )),
            const Text('点击文件名在线预览（右上角可下载）', style: TextStyle(fontSize: 10, color: Colors.white30)),
          ],
        ])),
        // 发现消防隐患开关
        SwitchListTile(
          value: _hasIssue,
          onChanged: (v) => setState(() => _hasIssue = v),
          activeColor: const Color(0xFFD4302B),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('发现消防隐患？（开启并提交后自动同步到隐患台账派单）', style: TextStyle(fontSize: 11.5, color: Colors.white)),
        ),
        if (_hasIssue) ...[
          _c4Field('隐患补充说明', _extraIssue, '如 4 项以外另发现的隐患（选填，上方异常项会自动带入）', max: 3),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('整改责任人', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 5),
            GestureDetector(
              onTap: () => _pickAssignee(context, store),
              child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white12)),
                child: Row(children: [
                  Icon(Icons.person_outline, size: 16, color: _assignee == null ? Colors.white38 : const Color(0xFFF0AA2C)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_assignee?.name ?? '默认派给你自己（点击选择）', style: TextStyle(fontSize: 12.5, color: _assignee == null ? Colors.white38 : Colors.white))),
                  const Icon(Icons.expand_more, size: 16, color: Colors.white54),
                ])),
            ),
          ])),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('风险等级 / 整改期限', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: kHazardRisks.map((r) => GestureDetector(
              onTap: () => setState(() => _risk = r.key),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(color: _risk == r.key ? const Color(0xFFD4302B).withOpacity(0.18) : const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: _risk == r.key ? const Color(0xFFD4302B) : Colors.white12)),
                child: Text('${r.label} · 限期 ${r.deadline} 天', style: TextStyle(fontSize: 12, color: _risk == r.key ? Colors.white : Colors.white60))),
            )).toList()),
          ])),
        ],
        const SizedBox(height: 6),
        SizedBox(height: 46, child: FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
          child: Text(_saving ? '提交中…' : '提交 ${widget.room} 检查（4 项）', style: const TextStyle(fontSize: 14, color: Colors.white)),
        )),
      ]),
    );
  }
}
