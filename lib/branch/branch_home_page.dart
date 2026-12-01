/// 分公司管理（东坝分公司 · 消防履职台账）
/// 对齐小程序 pages/company：消防履职打卡 + 隐患台账派单闭环
/// 打卡 7 类动作（17 项）、6 项目切换、四项统计、今日消防重点、履职报告一键复制。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../photo_image.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';
import 'safety_page.dart';
import 'env_branch_page.dart';
import 'pdf_preview_page.dart';

/// 历史打卡里标记过隐患但没生成工单的，仅首次进入页面补建一次
bool _hazardBackfilled = false;

class BranchHomePage extends StatefulWidget {
  const BranchHomePage({super.key});

  @override
  State<BranchHomePage> createState() => _BranchHomePageState();
}

class _BranchHomePageState extends State<BranchHomePage> {
  String _project = kBranchProjects.first.key;
  late String _viewMonth;
  String _monthOf(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _viewMonth = _monthOf(DateTime.now());
    if (!_hazardBackfilled) {
      _hazardBackfilled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final n = await context.read<AppStore>().backfillHazardsFromChecks();
        if (n > 0 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已从历史打卡补建 $n 条隐患工单')));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final now = DateTime.now();
    // 当前账号可见的项目（按 branchProjects 授权过滤；管理员 / 未配置=全部 6 项目）
    final me = store.me;
    final visibleProjects = kBranchProjects.where((p) => me.canSeeBranchProject(p.key)).toList();
    // 默认项目修正：当前 _project 不在可见列表里（如登录的是无授权用户）时，落到第一个可见项目
    if (visibleProjects.isNotEmpty && !visibleProjects.any((p) => p.key == _project)) {
      _project = visibleProjects.first.key;
    }
    final hazardOpen = store.fireHazards.where((h) => h.project == _project && h.isOpen).length;
    final itemCount = store.envItems.where((i) => i.project == _project).length;
    final contractCount = store.envContracts.where((c) => c.project == _project).length;

    // 无任何可见项目：直接提示，不渲染卡片
    if (visibleProjects.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('分公司管理'), backgroundColor: const Color(0xFF7D1A17)),
        body: const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('当前账号未开通任何分公司项目权限，请联系系统管理员在「系统管理 → 人员管理」分配项目', style: TextStyle(fontSize: 13, color: Colors.white54, height: 1.6)),
        )),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('分公司管理'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          // 复制履职报告已移到安全管理详情页顶部，本页入口不再显示
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, top: 12, bottom: 8),
            child: _projectPicker(visibleProjects),
          ),
          const Divider(height: 1, color: Colors.white12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _moduleCard(
                  store,
                  icon: Icons.local_fire_department_outlined,
                  title: '安全管理',
                  desc: '消防履职打卡 · 隐患派单 → 整改 → 复核签字闭环',
                  count: hazardOpen, countLabel: '未闭环隐患',
                  color: const Color(0xFFE85C5C),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SafetyPage(project: _project, viewMonth: _viewMonth))),
                ),
                const SizedBox(height: 14),
                _moduleCard(
                  store,
                  icon: Icons.eco_outlined,
                  title: '环保管理',
                  desc: '工程项目 + 工程合同 · 按项目分开 · 进度与合同台账',
                  count: itemCount + contractCount, countLabel: '项目+合同',
                  color: const Color(0xFF1FB573),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvBranchPage(project: _project))),
                ),
              ],
            ),
          ),
        ]),
      ),
      // 内层隐患派单入口：在安全管理内层隐患台账 tab 时才显示（本页只是入口，不显示）
      floatingActionButton: null,
    );
  }

  Widget _moduleCard(AppStore store, {
    required IconData icon, required String title, required String desc,
    required int count, required String countLabel, required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.55)),
        ),
        child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: color.withOpacity(0.18), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: color, size: 25)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 6),
            Text(desc, style: const TextStyle(fontSize: 11, color: Colors.white54, height: 1.4)),
            const SizedBox(height: 8),
            Row(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)), child: Text('$countLabel $count', style: TextStyle(fontSize: 10.5, color: color))),
              const Spacer(),
              Text('进入 →', style: TextStyle(fontSize: 11, color: color)),
            ]),
          ])),
        ]),
      ),
    );
  }

  /// 项目切换器（安全管理与环保管理共用，保持同一份 _project 状态）
  /// 只显示当前账号被授权的项目（visibleProjects）；标题按可见数量动态显示。
  Widget _projectPicker(List<BranchProject> visibleProjects) {
    final single = visibleProjects.length == 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(single
            ? '我的项目（已开通 1 个）'
            : '当前项目（已开通 ${visibleProjects.length} 个 · 两个版块共用）',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 9),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ...visibleProjects.map((p) => GestureDetector(
                onTap: single ? null : () => setState(() => _project = p.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _project == p.key ? const Color(0xFF1FB573).withOpacity(0.16) : const Color(0xFF1A1D24),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _project == p.key ? const Color(0xFF1FB573) : Colors.white12),
                  ),
                  child: Column(children: [
                    Text(p.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _project == p.key ? const Color(0xFF6EE0AC) : Colors.white70)),
                    Text(single ? '${p.type} · 已开通' : p.type, style: const TextStyle(fontSize: 10, color: Colors.white38)),
                  ]),
                ),
              )),
        ]),
      ]),
    );
  }
}

/// 消防检查项证据打卡页
class FireCheckFormPage extends StatefulWidget {
  final String project;
  final String month;
  final FireCheckCategory cat;
  final FireCheckItem item;
  const FireCheckFormPage({super.key, required this.project, required this.month, required this.cat, required this.item});

  @override
  State<FireCheckFormPage> createState() => _FireCheckFormPageState();
}

class _FireCheckFormPageState extends State<FireCheckFormPage> {
  final _area = TextEditingController();
  final _note = TextEditingController();
  final _issue = TextEditingController();
  List<String> _photos = [];
  List<String> _pdfRefs = [];
  List<String> _pdfNames = [];
  bool _hasIssue = false;
  bool _saving = false;
  String _risk = 'mid';
  AppUser? _assignee;
  // D1/D3 演练培训类不需现场照片（留痕靠 PDF 资料 + 备注），其余项照片必填
  bool get _photoOptional => widget.item.code == 'D1' || widget.item.code == 'D3';

  @override
  void dispose() {
    _area.dispose(); _note.dispose(); _issue.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, String hint, {int max = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 5),
          TextField(controller: c, maxLines: max, style: const TextStyle(fontSize: 12.5, color: Colors.white),
            decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218),
              contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
        ]),
      );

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
        Padding(padding: const EdgeInsets.all(15), child: const Text('选择整改责任人', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
        ...users.map((u) => ListTile(
          leading: Icon(_assignee?.id == u.id ? Icons.person : Icons.person_outline, color: _assignee?.id == u.id ? const Color(0xFFF0AA2C) : Colors.white54, size: 20),
          title: Text(u.name, style: const TextStyle(fontSize: 13, color: Colors.white)),
          subtitle: u.isSuperAdmin ? const Text('超级管理员', style: TextStyle(fontSize: 10.5, color: Color(0xFFFF8A80))) : (u.isAdmin ? const Text('系统管理员', style: TextStyle(fontSize: 10.5, color: Color(0xFFF0AA2C))) : const Text('执行人', style: TextStyle(fontSize: 10.5, color: Colors.white38))),
          onTap: () => Navigator.pop(context, u),
        )),
        const SizedBox(height: 10),
      ])),
    );
    if (picked != null) setState(() => _assignee = picked);
  }

  /// 选 PDF 附件（演练方案/培训签到/上报记录等资料），上传云端留痕
  Future<void> _pickPdf() async {
    final r = await PhotoService.pickPdf(kind: 'firecheck');
    if (r == null) return;
    if (r['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r['error']!), backgroundColor: const Color(0xFFD4302B)));
      return;
    }
    setState(() {
      _pdfRefs.add(r['ref'] ?? '');
      _pdfNames.add(r['name'] ?? '附件.pdf');
    });
  }

  Future<void> _submit() async {
    if (_photos.isEmpty && !_photoOptional) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先拍现场照片留痕')));
      return;
    }
    if (_hasIssue && _issue.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已标记有问题，请填写问题描述')));
      return;
    }
    setState(() => _saving = true);
    final code = '${widget.cat.key}_${widget.item.code}';
    final store = context.read<AppStore>();
    await store.saveFireCheck(
      widget.project, widget.month, code,
      done: true, photos: _photos,
      pdfs: _pdfRefs, pdfNames: _pdfNames,
      area: _area.text.trim(), note: _note.text.trim(),
      hasIssue: _hasIssue, issueDesc: _issue.text.trim(),
    );
    // 发现消防隐患 → 自动同步到隐患台账派单（描述自动带检查项前缀、照片/部位继承、责任人/期限按所选）
    String no = '';
    if (_hasIssue) {
      final label = '${widget.cat.name} · ${widget.item.label}';
      final days = hazardDeadlineDays(_risk);
      no = await store.createHazardFromFireCheck(
        project: widget.project,
        checkCode: code,
        desc: '【$label】${_issue.text.trim()}',
        area: _area.text.trim(),
        photos: _photos,
        sourceLabel: label,
        risk: _risk,
        deadlineDays: days,
        assigneeId: _assignee?.id ?? store.currentUserId,
        assigneeName: _assignee?.name ?? store.me.name,
      );
    }
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(no.isNotEmpty ? '已打卡，并同步到隐患台账（$no）' : (_hasIssue ? '已打卡，该隐患已在台账中' : '已打卡，证据已留存')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppStore>().me;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.item.code} · 提交证据'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.3))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${widget.cat.name} · ${widget.item.label}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 8),
          Text(widget.item.work, style: const TextStyle(fontSize: 11.5, color: Colors.white60, height: 1.5)),
        ])),
        const SizedBox(height: 14),
        _field(widget.item.code == 'G2' ? '详细地址' : '检查部位 / 区域', _area, widget.item.code == 'G2' ? '如 悦和园7号楼1单元802室（事件发生地）' : '如 3号楼1单元灭火器点位'),
        PhotoPickerWidget(
          paths: _photos,
          label: _photoOptional ? '现场照片（选填，演练培训类留痕以 PDF 资料为主）' : '现场照片',
          kind: 'firecheck',
          metaBuilder: () => PhotoMeta(project: '悦和园 · 分公司消防履职 · ${branchProjectName(widget.project)}', location: _area.text.trim(), shooter: me.name, note: '${widget.item.code} ${widget.item.label}'),
          onChanged: (v) => setState(() => _photos = v),
        ),
        const SizedBox(height: 12),
        // PDF 附件：演练方案 / 培训签到表 / 上报记录等资料（≤8MB，上云留痕）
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
                child: Row(mainAxisSize: MainAxisSize.min, children: const [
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
        const SizedBox(height: 12),
        // G2（应急与上报）本身已带「后续情况及跟进汇报」，不再叠加隐患台账派单开关；仅 G2 隐藏
        if (widget.item.code != 'G2')
          SwitchListTile(value: _hasIssue, onChanged: (v) => setState(() => _hasIssue = v), activeColor: const Color(0xFFD4302B), contentPadding: EdgeInsets.zero,
            title: const Text('发现消防隐患？（开启并提交后自动同步到隐患台账派单）', style: TextStyle(fontSize: 11.5, color: Colors.white))),
        if (widget.item.code != 'G2' && _hasIssue) ...[
          _field('问题描述', _issue, '如 2层消火栓箱门破损，水带缺失', max: 3),
          // 整改责任人（开隐患开关后必选，默认你自己）
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('整改责任人', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 5),
            GestureDetector(
              onTap: () => _pickAssignee(context, context.read<AppStore>()),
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
          // 风险等级 → 整改期限（联动 3/7/15 天）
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
        _field(widget.item.code == 'G2' ? '事件经过描述' : '备注', _note, widget.item.code == 'G2' ? '如 8月3日16时7号楼1单元802室厨房油锅起火，发现后立即断电扑救并于1小时内逐级上报' : '其他说明（选填）', max: 3),
        const SizedBox(height: 10),
        SizedBox(height: 46, child: FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
          child: Text(_saving ? '提交中…' : '提交打卡证据', style: const TextStyle(fontSize: 14, color: Colors.white)),
        )),
      ]),
    );
  }
}
