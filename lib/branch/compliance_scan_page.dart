/// 安全管理 · 标准拍照扫描
///
/// 任意拍照 → 自动/手动识别物业场景 → 对照行业标准指出不合规项与整改建议 → 一键转隐患单闭环。
/// 双引擎：
///  1. AI 视觉识别（云端 paibanApi.complianceScan，环境开通 AI+ 后自动启用）
///  2. 标准清单核查（AI 未开通/断网时自动降级，按 12 大场景逐项对照，照样能判定与留痕）
/// 所有结果均标注「AI 辅助识别，须人工复核」，不作为合规证明或免责依据。

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../cloud_api.dart';
import '../photo_service.dart';
import '../photo_image.dart';
import 'branch_constants.dart';
import 'compliance_constants.dart';

const String _kHistoryKey = 'yhy_compliance_scans_v1';

class ComplianceScanTab extends StatefulWidget {
  final String project;
  const ComplianceScanTab({super.key, required this.project});

  @override
  State<ComplianceScanTab> createState() => _ComplianceScanTabState();
}

class _ComplianceScanTabState extends State<ComplianceScanTab> {
  int _subTab = 0; // 0=拍照扫描 1=历史记录
  String _fileID = '';
  String _localPath = '';
  String _sceneCode = ''; // 空 = 自动识别
  final _note = TextEditingController();

  bool _aiReady = false;
  String _aiNotice = '';
  bool _scanning = false;
  bool _savingHazard = false;
  String _mode = 'ai'; // ai | checklist

  String _sceneName = '';
  String _summary = '';
  List<ComplianceIssue> _issues = [];
  List<String> _okItems = [];
  List<String> _uncertain = [];
  final Set<int> _selected = {};

  // 清单模式：每项状态 ok / bad / unsure，以及不合规现场备注
  final Map<int, String> _checkStates = {};
  final Map<int, TextEditingController> _checkNotes = {};
  bool _includeCommon = true;

  List<Map<String, dynamic>> _history = [];

  ComplianceScene? get _scene {
    for (final s in kComplianceScenes) {
      if (s.code == _sceneCode) return s;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _probeAi();
  }

  @override
  void dispose() {
    _note.dispose();
    for (final c in _checkNotes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_kHistoryKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List;
        if (mounted) {
          setState(() => _history = list.map((e) => Map<String, dynamic>.from(e as Map)).toList());
        }
      }
    } catch (_) {}
  }

  Future<void> _saveHistory(Map<String, dynamic> row) async {
    try {
      final sp = await SharedPreferences.getInstance();
      _history.insert(0, row);
      if (_history.length > 50) _history = _history.sublist(0, 50);
      await sp.setString(_kHistoryKey, jsonEncode(_history));
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _probeAi() async {
    final res = await CloudApi.complianceProbe();
    if (!mounted) return;
    final ready = res['success'] == true;
    setState(() {
      _aiReady = ready;
      _aiNotice = ready
          ? ''
          : '云端视觉识别未开通，已启用「标准清单核查」；对照行业标准逐项确认，照样可定位不合规并派单整改。';
      if (!ready) _mode = 'checklist';
    });
  }

  void _resetResult() {
    setState(() {
      _sceneName = '';
      _summary = '';
      _issues = [];
      _okItems = [];
      _uncertain = [];
      _selected.clear();
      _checkStates.clear();
      _checkNotes.forEach((_, c) => c.dispose());
      _checkNotes.clear();
    });
  }

  Future<void> _takePhoto(bool fromGallery) async {
    final store = context.read<AppStore>();
    final meta = PhotoMeta(
      project: '悦和园 · 拍照合规扫描 · ${branchProjectName(widget.project)}',
      location: branchProjectName(widget.project),
      shooter: store.me.name,
      note: _scene?.name ?? '通用物业安全检查',
    );
    final path = fromGallery
        ? await PhotoService.pickFromGallery(meta)
        : await PhotoService.takePhoto(meta);
    if (path == null || path.isEmpty || !mounted) return;
    _resetResult();
    setState(() {
      _fileID = PhotoService.isCloud(path) ? path : '';
      _localPath = path;
      _subTab = 0;
    });
    if (_fileID.isNotEmpty && _aiReady) {
      await _runAiScan();
    } else if (_fileID.isEmpty) {
      setState(() => _mode = 'checklist');
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('照片已本地保存，暂未上传云端；可先用标准清单逐项核查'),
      ));
    }
  }

  Future<void> _runAiScan() async {
    if (_fileID.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先拍照并等待照片上传完成')));
      return;
    }
    setState(() {
      _scanning = true;
      _mode = 'ai';
    });
    final res = await CloudApi.complianceScan(
      _fileID,
      scene: _scene?.name ?? '',
      note: _note.text.trim(),
    );
    if (!mounted) return;
    setState(() => _scanning = false);
    if (res['success'] != true) {
      final msg = (res['message'] ?? '识别失败').toString();
      setState(() {
        _aiReady = false;
        _mode = 'checklist';
        _aiNotice = '视觉识别暂不可用（$msg），已切换标准清单核查。';
      });
      return;
    }
    final d = Map<String, dynamic>.from(res['data'] as Map);
    final list = (d['issues'] as List? ?? [])
        .map((e) => ComplianceIssue.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    setState(() {
      _sceneName = (d['sceneName'] ?? '通用物业安全检查').toString();
      _summary = (d['summary'] ?? '').toString();
      _issues = list;
      _okItems = (d['okItems'] as List? ?? []).map((e) => e.toString()).toList();
      _uncertain = (d['uncertain'] as List? ?? []).map((e) => e.toString()).toList();
      _selected.clear();
      _selected.addAll(List.generate(list.length, (i) => i));
      _aiNotice = '';
    });
    await _saveHistory({
      'at': DateTime.now().toIso8601String(),
      'sceneName': _sceneName,
      'fileID': _fileID,
      'summary': _summary,
      'mode': 'ai',
      'issues': list.map((e) => e.toJson()).toList(),
    });
  }

  /// 清单模式：把勾选为「不合规」的项转为结构化不合规项
  List<ComplianceIssue> _checklistIssues() {
    final sc = _scene;
    if (sc == null) return const [];
    final items = <String>[...sc.items];
    if (_includeCommon) items.addAll(kComplianceCommonItems);
    final out = <ComplianceIssue>[];
    _checkStates.forEach((idx, state) {
      if (state != 'bad' || idx >= items.length) return;
      final note = _checkNotes[idx]?.text.trim() ?? '';
      out.add(ComplianceIssue(
        item: items[idx],
        observed: note.isEmpty ? '现场核查判定为不合规' : note,
        violation: '不符合 ${sc.name} 的日常安全管理要求',
        basis: sc.basis.join('；'),
        fix: '按上述标准立即整改，整改后拍照复查并留痕',
        dept: sc.dept,
        severity: 'mid',
      ));
    });
    return out;
  }

  void _setCheckState(int idx, String state) {
    setState(() => _checkStates[idx] = state);
  }

  Future<void> _createHazard() async {
    final store = context.read<AppStore>();
    final targetIssues = _mode == 'ai'
        ? _issues.asMap().entries.where((e) => _selected.contains(e.key)).map((e) => e.value).toList()
        : _checklistIssues();
    if (targetIssues.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先勾选至少一项不合规')));
      return;
    }
    // 按出现次数最多的部门派发
    final deptCount = <String, int>{};
    for (final it in targetIssues) {
      deptCount[it.dept] = (deptCount[it.dept] ?? 0) + 1;
    }
    String dept = '工程部';
    var max = -1;
    deptCount.forEach((k, v) {
      if (v > max) { max = v; dept = k; }
    });
    final users = store.users.where((u) => u.approved).toList();
    AppUser? assignee;
    for (final u in users) {
      if (u.dept == dept || deptLabel(u.dept) == dept) { assignee = u; break; }
    }
    assignee ??= users.isNotEmpty ? users.first : null;
    if (assignee == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前没有可用的整改责任人，请先同步人员')));
      return;
    }
    final hasHigh = targetIssues.any((e) => e.severity == 'high');
    final risk = hasHigh ? 'high' : 'mid';
    final sceneTitle = _sceneName.isNotEmpty ? _sceneName : (_scene?.name ?? '通用物业安全检查');
    final sb = StringBuffer('【拍照合规扫描 · $sceneTitle】发现 ${targetIssues.length} 项不合规：\n');
    for (var i = 0; i < targetIssues.length; i++) {
      final it = targetIssues[i];
      sb.write('${i + 1}. ${it.item}');
      if (it.observed.isNotEmpty) sb.write('（现场：${it.observed}）');
      sb.write('\n');
      if (it.basis.isNotEmpty) sb.write('   依据：${it.basis}\n');
      if (it.fix.isNotEmpty) sb.write('   建议：${it.fix}\n');
    }
    sb.write('注：AI/清单辅助识别，须现场人工复核确认。');

    setState(() => _savingHazard = true);
    await store.addFireHazard(FireHazard(
      project: widget.project,
      part: '其他',
      location: _note.text.trim().isEmpty ? branchProjectName(widget.project) : _note.text.trim(),
      desc: sb.toString(),
      risk: risk,
      deadlineDays: hazardDeadlineDays(risk),
      deadline: _dateAfter(hazardDeadlineDays(risk)),
      assigneeId: assignee.id,
      assigneeName: assignee.name,
      photos: _fileID.isNotEmpty ? [_fileID] : (_localPath.isNotEmpty ? [_localPath] : []),
      sourceType: 'compliance_scan',
      sourceLabel: '拍照合规扫描',
    ));
    if (!mounted) return;
    setState(() => _savingHazard = false);
    if (_mode == 'checklist') {
      await _saveHistory({
        'at': DateTime.now().toIso8601String(),
        'sceneName': sceneTitle,
        'fileID': _fileID,
        'summary': '清单核查发现 ${targetIssues.length} 项不合规',
        'mode': 'checklist',
        'issues': targetIssues.map((e) => e.toJson()).toList(),
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('已派发至 ${assignee.name}（$dept），可在隐患台账跟踪整改闭环'),
    ));
  }

  String _dateAfter(int days) {
    final d = DateTime.now().add(Duration(days: days));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  void _pickScene() async {
    final opts = <String>['自动识别（由照片判断）', ...kComplianceScenes.map((s) => '${s.icon} ${s.name}')];
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(15), child: Text('选择检查场景', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
        Flexible(child: ListView.builder(shrinkWrap: true, itemCount: opts.length, itemBuilder: (_, i) => InkWell(
          onTap: () => Navigator.pop(context, opts[i]),
          child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF14161B)))),
            child: Text(opts[i], style: TextStyle(fontSize: 13, color: Colors.white))),
        ))),
        const SizedBox(height: 8),
      ])),
    );
    if (picked == null) return;
    _resetResult();
    setState(() {
      _sceneCode = picked.startsWith('自动') ? '' : kComplianceScenes.firstWhere((s) => picked.contains(s.name)).code;
    });
  }

  Widget _card({required Widget child, Color? color}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color ?? const Color(0xFF151820),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Colors.white10),
        ),
        child: child,
      );

  Widget _issueCard(ComplianceIssue it, int idx, bool selectable) {
    final col = Color(severityColor(it.severity));
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1416),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: col.withOpacity(0.45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: col.withOpacity(0.2), borderRadius: BorderRadius.circular(4)),
            child: Text(severityLabel(it.severity), style: TextStyle(fontSize: 10, color: col, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 7),
          Expanded(child: Text(it.item, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white))),
          if (selectable) Checkbox(
            value: _selected.contains(idx),
            activeColor: const Color(0xFFD4302B),
            onChanged: (v) => setState(() {
              if (v == true) _selected.add(idx); else _selected.remove(idx);
            }),
          ),
        ]),
        if (it.observed.isNotEmpty) _kv('现场现象', it.observed, Colors.white70),
        if (it.violation.isNotEmpty) _kv('不合规原因', it.violation, const Color(0xFFFF9C95)),
        if (it.basis.isNotEmpty) _kv('标准依据', it.basis, const Color(0xFFFFD08A)),
        if (it.fix.isNotEmpty) _kv('整改建议', it.fix, const Color(0xFF8FE3B5)),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerRight, child: Text('建议责任部门：${it.dept}',
            style: TextStyle(fontSize: 11, color: Colors.white54))),
      ]),
    );
  }

  Widget _kv(String label, String value, Color valueColor) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 62, child: Text('$label：', style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.45)))),
          Expanded(child: Text(value, style: TextStyle(fontSize: 11.5, color: valueColor, height: 1.45))),
        ]),
      );

  Widget _scanBody() {
    final sc = _scene;
    final checklistItems = <String>[
      if (sc != null) ...sc.items,
      if (sc != null && _includeCommon) ...kComplianceCommonItems,
    ];
    final selectedCount = _mode == 'ai'
        ? _selected.length
        : _checklistIssues().length;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 24), children: [
      // 拍照入口卡
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.document_scanner_outlined, color: Color(0xFFFFB3AE), size: 20),
          const SizedBox(width: 8),
          const Expanded(child: Text('拍一张，对照标准找问题', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
          if (_aiReady) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.18), borderRadius: BorderRadius.circular(5)),
            child: const Text('AI 已就绪', style: TextStyle(fontSize: 10, color: Color(0xFF6FE0AC)))),
        ]),
        const SizedBox(height: 11),
        Row(children: [
          Expanded(child: ElevatedButton.icon(
            onPressed: _scanning ? null : () => _takePhoto(false),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4302B), padding: const EdgeInsets.symmetric(vertical: 11)),
            icon: const Icon(Icons.camera_alt, size: 17),
            label: const Text('拍照扫描', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          )),
          const SizedBox(width: 9),
          Expanded(child: OutlinedButton.icon(
            onPressed: _scanning ? null : () => _takePhoto(true),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white24), padding: const EdgeInsets.symmetric(vertical: 11)),
            icon: const Icon(Icons.photo_library_outlined, size: 17),
            label: const Text('相册选图', style: TextStyle(fontSize: 13)),
          )),
        ]),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: _pickScene,
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
            child: Row(children: [
              Expanded(child: Text(_scene == null ? '🔎 自动识别（由照片判断场景）' : '${_scene!.icon} ${_scene!.name}',
                  style: TextStyle(fontSize: 12.5, color: Colors.white))),
              const Icon(Icons.expand_more, size: 16, color: Colors.white54),
            ])),
        ),
        const SizedBox(height: 9),
        TextField(
          controller: _note,
          style: TextStyle(fontSize: 12.5, color: Colors.white),
          decoration: InputDecoration(
            hintText: '补充位置/说明（选填，如：3号楼2单元配电箱）',
            hintStyle: TextStyle(fontSize: 12, color: Colors.white38),
            contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            filled: true, fillColor: const Color(0xFF101218),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          ),
        ),
      ])),

      // 非模态内联提示（AI 未开通时）
      if (_aiNotice.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          width: double.infinity, padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(9), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.45))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.info_outline, size: 16, color: Color(0xFFFF9C95)),
            const SizedBox(width: 7),
            Expanded(child: Text(_aiNotice, style: TextStyle(fontSize: 11.5, color: Color(0xFFFFC4BD), height: 1.45))),
            if (_fileID.isNotEmpty) InkWell(onTap: _probeAi, child: const Padding(padding: EdgeInsets.only(left: 6), child: Text('重试 AI', style: TextStyle(fontSize: 11.5, color: Color(0xFFFFD08A), fontWeight: FontWeight.w700)))),
          ]),
        ),
      ],

      // 照片预览
      if (_localPath.isNotEmpty) ...[
        const SizedBox(height: 10),
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(borderRadius: BorderRadius.circular(8),
            child: SizedBox(height: 190, width: double.infinity,
              child: PhotoImage(_localPath, fit: BoxFit.cover))),
          const SizedBox(height: 7),
          Text(_fileID.isNotEmpty ? '✓ 已上传云端，可存档追溯' : '⚠ 仅存本地，联网后可重新拍照上传',
              style: TextStyle(fontSize: 11, color: _fileID.isNotEmpty ? const Color(0xFF6FE0AC) : const Color(0xFFFFD08A))),
        ])),
      ],

      // 扫描中
      if (_scanning) ...[
        const SizedBox(height: 16),
        const Center(child: Column(children: [
          CircularProgressIndicator(color: Color(0xFFD4302B)),
          SizedBox(height: 10),
          Text('正在对照行业标准逐项核查…', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
        ])),
      ],

      // 免责标注
      if (_issues.isNotEmpty || _checkStates.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('⚠ AI/清单辅助识别，须现场人工复核确认；不作为合规证明或免责依据',
            style: TextStyle(fontSize: 10.5, color: Colors.white.withOpacity(0.45))),
      ],

      // AI 结果
      if (_mode == 'ai' && _issues.isNotEmpty) ...[
        const SizedBox(height: 10),
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('识别场景：$_sceneName', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFFFB3AE))),
          if (_summary.isNotEmpty) ...[const SizedBox(height: 5), Text(_summary, style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.45))],
        ])),
        const SizedBox(height: 10),
        Row(children: [
          const Text('不合规项（勾选转隐患单）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          const Spacer(),
          TextButton(onPressed: () => setState(() {
            if (_selected.length == _issues.length) _selected.clear();
            else {
              _selected.clear();
              _selected.addAll(List.generate(_issues.length, (i) => i));
            }
          }), child: Text(_selected.length == _issues.length ? '取消全选' : '全选', style: TextStyle(fontSize: 12))),
        ]),
        ..._issues.asMap().entries.map((e) => _issueCard(e.value, e.key, true)),
        if (_okItems.isNotEmpty) ...[
          const SizedBox(height: 4),
          _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('照片中基本符合项', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF6FE0AC))),
            ..._okItems.map((s) => Padding(padding: const EdgeInsets.only(top: 5), child: Text('✓ $s', style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.65))))),
          ])),
        ],
        if (_uncertain.isNotEmpty) ...[
          const SizedBox(height: 10),
          _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('照片看不清、需现场核实', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFFFD08A))),
            ..._uncertain.map((s) => Padding(padding: const EdgeInsets.only(top: 5), child: Text('? $s', style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.65))))),
          ])),
        ],
      ],

      // 清单核查模式
      if (_mode == 'checklist') ...[
        const SizedBox(height: 12),
        if (sc == null) ...[
          _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('选择要核查的场景', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text('按物业日常 12 类标准清单逐项对照；标「不合规」即可生成整改单',
                style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.55))),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: kComplianceScenes.map((s) => InkWell(
              onTap: () { _resetResult(); setState(() => _sceneCode = s.code); },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
                child: Text('${s.icon} ${s.name}', style: TextStyle(fontSize: 11.5, color: Colors.white)),
              ),
            )).toList()),
          ])),
        ] else ...[
          _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${sc.icon} ${sc.name}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFFFFB3AE))),
              const Spacer(),
              InkWell(onTap: _pickScene, child: const Text('切换', style: TextStyle(fontSize: 11.5, color: Color(0xFFFFD08A)))),
            ]),
            const SizedBox(height: 6),
            Text('依据：${sc.basis.join("；")}', style: TextStyle(fontSize: 10.5, color: Colors.white.withOpacity(0.45), height: 1.4)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('同时核查通用安全维度', style: TextStyle(fontSize: 11.5, color: Colors.white.withOpacity(0.65)))),
              Switch(value: _includeCommon, activeColor: const Color(0xFFD4302B), onChanged: (v) => setState(() {
                _includeCommon = v;
                _checkStates.clear();
              })),
            ]),
          ])),
          const SizedBox(height: 10),
          ...checklistItems.asMap().entries.map((e) {
            final idx = e.key;
            final text = e.value;
            final state = _checkStates[idx] ?? '';
            return Container(
              width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: state == 'bad' ? const Color(0xFF2A1618) : const Color(0xFF151820),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: state == 'bad' ? const Color(0xFFD4302B).withOpacity(0.5) : Colors.white10),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text('${idx + 1}. $text', style: TextStyle(fontSize: 12, color: Colors.white, height: 1.45))),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  _stateBtn(idx, 'ok', '合规', const Color(0xFF1FB573), state),
                  const SizedBox(width: 6),
                  _stateBtn(idx, 'bad', '不合规', const Color(0xFFD4302B), state),
                  const SizedBox(width: 6),
                  _stateBtn(idx, 'unsure', '需核实', const Color(0xFFE8912C), state),
                ]),
                if (state == 'bad') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _checkNotes.putIfAbsent(idx, () => TextEditingController()),
                    style: TextStyle(fontSize: 11.5, color: Colors.white),
                    decoration: InputDecoration(
                      hintText: '补充现场问题（选填）',
                      hintStyle: TextStyle(fontSize: 11, color: Colors.white38),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                      filled: true, fillColor: const Color(0xFF101218),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(7), borderSide: BorderSide.none),
                    ),
                  ),
                ],
              ]),
            );
          }),
        ],
      ],

      // 一键转隐患单
      if (selectedCount > 0) ...[
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: ElevatedButton.icon(
          onPressed: _savingHazard ? null : _createHazard,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4302B), padding: const EdgeInsets.symmetric(vertical: 12)),
          icon: _savingHazard ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.assignment_turned_in_outlined, size: 17),
          label: Text('将 $selectedCount 项不合规转为隐患单派发', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        )),
      ],
    ]);
  }

  Widget _stateBtn(int idx, String state, String label, Color color, String current) {
    final active = current == state;
    return Expanded(child: InkWell(
      onTap: () => _setCheckState(idx, state),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: active ? color.withOpacity(0.22) : const Color(0xFF101218),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? color : Colors.white12),
        ),
        child: Center(child: Text(label, style: TextStyle(fontSize: 11.5,
            color: active ? color : Colors.white.withOpacity(0.55), fontWeight: active ? FontWeight.w700 : FontWeight.normal))),
      ),
    ));
  }

  Widget _historyBody() {
    if (_history.isEmpty) {
      return Center(child: Text('暂无扫描记录，拍一张开始核查', style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.45))));
    }
    return ListView.builder(padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      itemCount: _history.length,
      itemBuilder: (_, i) {
        final row = _history[i];
        final issues = (row['issues'] as List? ?? []).map((e) => ComplianceIssue.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        final at = (row['at'] ?? '').toString();
        return Container(
          margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(color: const Color(0xFF151820), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text((row['sceneName'] ?? '通用检查').toString(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: row['mode'] == 'ai' ? const Color(0xFF1FB573).withOpacity(0.18) : const Color(0xFFE8912C).withOpacity(0.18), borderRadius: BorderRadius.circular(5)),
                child: Text(row['mode'] == 'ai' ? 'AI 识别' : '清单核查', style: TextStyle(fontSize: 10, color: row['mode'] == 'ai' ? const Color(0xFF6FE0AC) : const Color(0xFFFFD08A)))),
            ]),
            const SizedBox(height: 5),
            Text('${at.length >= 16 ? at.substring(0, 16).replaceFirst('T', ' ') : at}  ·  发现 ${issues.length} 项不合规',
                style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.5))),
            if ((row['fileID'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => showDialog(context: context, builder: (_) => Dialog(
                  backgroundColor: Colors.transparent,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ClipRRect(borderRadius: BorderRadius.circular(10), child: PhotoImage(row['fileID'].toString())),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭', style: TextStyle(color: Colors.white))),
                  ]),
                )),
                child: ClipRRect(borderRadius: BorderRadius.circular(7),
                  child: SizedBox(height: 110, width: double.infinity, child: PhotoImage(row['fileID'].toString(), fit: BoxFit.cover))),
              ),
            ],
            if (issues.isNotEmpty) ...[
              const SizedBox(height: 7),
              ...issues.take(3).map((it) => Padding(padding: const EdgeInsets.only(top: 3),
                  child: Text('• ${it.item}', style: TextStyle(fontSize: 11, color: Color(0xFFFF9C95))))),
              if (issues.length > 3) Padding(padding: const EdgeInsets.only(top: 3),
                  child: Text('…另 ${issues.length - 3} 项', style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.45)))),
            ],
          ]),
        );
      });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(color: const Color(0xFF101218), child: Row(children: [
        Expanded(child: InkWell(onTap: () => setState(() => _subTab = 0), child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _subTab == 0 ? const Color(0xFFD4302B) : Colors.transparent, width: 2))),
          child: const Center(child: Text('拍照扫描', style: TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w700))),
        ))),
        Expanded(child: InkWell(onTap: () => setState(() => _subTab = 1), child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _subTab == 1 ? const Color(0xFFD4302B) : Colors.transparent, width: 2))),
          child: Center(child: Text('扫描记录 (${_history.length})', style: TextStyle(fontSize: 12.5, color: _subTab == 1 ? Colors.white : Colors.white.withOpacity(0.55)))),
        ))),
      ])),
      Expanded(child: _subTab == 0 ? _scanBody() : _historyBody()),
    ]);
  }
}
