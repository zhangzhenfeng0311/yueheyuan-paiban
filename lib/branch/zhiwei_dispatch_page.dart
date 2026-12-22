/// 分公司管理 · 秩维标准作业派单（物业二级服务标准 · 公共秩序维护）
/// 超管：按项目派单（单项/岗位整包）→ 完成率看板 → 逐条/批量验收
/// 负责人(秩维部)：只看自己项目+自己的任务 → 看标准卡 → 水印拍照提交 → 异常转隐患
/// 数据走 store.zhiweiDispatches（zhiwei_dispatches 表），权限 store + 云端双校验。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';
import '../photo_image.dart';
import 'branch_constants.dart';
import 'zhiwei_standards.dart';

class ZhiweiDispatchPage extends StatefulWidget {
  final String project;
  const ZhiweiDispatchPage({super.key, required this.project});

  @override
  State<ZhiweiDispatchPage> createState() => _ZhiweiDispatchPageState();
}

class _ZhiweiDispatchPageState extends State<ZhiweiDispatchPage> with SingleTickerProviderStateMixin {
  late TabController _tab;
  late String _project;
  bool _batchMode = false;
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _project = widget.project;
    _tab = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final superAdmin = store.me.isSuperAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('秩维标准作业派单'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          IconButton(tooltip: '立即同步', icon: const Icon(Icons.sync), onPressed: () async {
            await store.syncNow();
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已同步')));
          }),
        ],
        bottom: TabBar(
          controller: _tab,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: [
            Tab(text: superAdmin ? '派单与看板' : '我的任务', icon: Icon(superAdmin ? Icons.dashboard_outlined : Icons.assignment_outlined, size: 16)),
            Tab(text: superAdmin ? '验收' : '标准作业库', icon: Icon(superAdmin ? Icons.fact_check_outlined : Icons.menu_book_outlined, size: 16)),
          ],
        ),
      ),
      floatingActionButton: superAdmin && _tab.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openDispatchDialog(store),
              backgroundColor: const Color(0xFFD4302B),
              icon: const Icon(Icons.add_task),
              label: const Text('派单'),
            )
          : null,
      body: TabBarView(controller: _tab, children: [
        superAdmin ? _boardTab(store) : _myTasksTab(store),
        superAdmin ? _reviewTab(store) : _standardsTab(),
      ]),
    );
  }

  // ================= 项目选择器（超管派单/看板用） =================
  Widget _projectPicker(AppStore store) {
    final projects = kBranchProjects.where((p) => store.me.canSeeBranchProject(p.key)).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('当前项目', style: TextStyle(fontSize: 12, color: Colors.white60)),
        const SizedBox(height: 8),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: projects.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final p = projects[i];
              final sel = p.key == _project;
              return GestureDetector(
                onTap: () => setState(() => _project = p.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: sel ? const Color(0xFFD4302B).withOpacity(0.22) : const Color(0xFF1A1D24),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: sel ? const Color(0xFFD4302B) : Colors.white12),
                  ),
                  child: Center(child: Text(p.name, style: TextStyle(fontSize: 12.5, color: sel ? const Color(0xFFFFB3AE) : Colors.white70, fontWeight: sel ? FontWeight.w700 : FontWeight.normal))),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  // ================= 超管：派单与完成率看板 =================
  Widget _boardTab(AppStore store) {
    final all = store.zhiweiDispatches.where((d) => d.project == _project).toList();
    all.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final pending = all.where((d) => d.isPending).length;
    final submitted = all.where((d) => d.isSubmitted).length;
    final passed = all.where((d) => d.isPassed).length;
    final returned = all.where((d) => d.isReturned).length;
    final done = passed + submitted;
    final rate = all.isEmpty ? 0 : (done * 100 / all.length).round();

    // 按作业项统计完成率
    final byItem = <String, Map<String, int>>{};
    for (final s in kZdStandards) byItem[s.code] = {'total': 0, 'done': 0};
    for (final d in all) {
      final m = byItem.putIfAbsent(d.itemKey, () => {'total': 0, 'done': 0});
      m['total'] = (m['total'] ?? 0) + 1;
      if (d.isPassed || d.isSubmitted) m['done'] = (m['done'] ?? 0) + 1;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
      children: [
        _projectPicker(store),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.insights, size: 18, color: Color(0xFFF0AA2C)),
              const SizedBox(width: 8),
              const Text('完成率看板', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
              const Spacer(),
              Text('$rate%', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF6EE0AC))),
            ]),
            const SizedBox(height: 6),
            Text('${branchProjectName(_project)} · 共派 ${all.length} 单', style: const TextStyle(fontSize: 11, color: Colors.white54)),
            const SizedBox(height: 14),
            Row(children: [
              _stat('待执行', pending, const Color(0xFFE8912C)),
              const SizedBox(width: 7),
              _stat('待验收', submitted, const Color(0xFF5AA9F0)),
              const SizedBox(width: 7),
              _stat('已通过', passed, const Color(0xFF1FB573)),
              const SizedBox(width: 7),
              _stat('已打回', returned, const Color(0xFFD4302B)),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        const Text('各作业项完成情况', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 8),
        ...kZdStandards.map((s) {
          final m = byItem[s.code]!;
          final t = m['total'] ?? 0, dn = m['done'] ?? 0;
          final pct = t == 0 ? 0.0 : dn / t;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(11)),
              child: Row(children: [
                Text(s.icon, style: const TextStyle(fontSize: 17)),
                const SizedBox(width: 9),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(s.name, style: const TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text('$dn/$t', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
                  ]),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: pct, backgroundColor: Colors.white12, color: const Color(0xFF1FB573), minHeight: 5),
                ])),
              ]),
            ),
          );
        }),
        const SizedBox(height: 12),
        Row(children: [
          const Text('派单明细', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          const Spacer(),
          if (all.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() { _batchMode = !_batchMode; _selected.clear(); }),
              icon: Icon(_batchMode ? Icons.close : Icons.select_all, size: 15),
              label: Text(_batchMode ? '取消' : '批量验收'),
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFF0AA2C)),
            ),
        ]),
        if (_batchMode && _selected.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: () async {
                final n = await store.batchPassZhiweiDispatch(_selected.toList());
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已通过 $n 单')));
                  setState(() { _batchMode = false; _selected.clear(); });
                }
              },
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)),
              icon: const Icon(Icons.check_circle, size: 16),
              label: Text('批量通过 ${_selected.length} 单'),
            )),
          ),
        if (all.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('该项目暂无派单，点右下角「派单」开始', style: TextStyle(fontSize: 12, color: Colors.white38))))
        else
          ...all.map((d) => _dispatchCard(store, d, superAdmin: true)),
      ],
    );
  }

  Widget _stat(String label, int value, Color color) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withOpacity(0.3))),
      child: Column(children: [
        Text('$value', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 10.5, color: color.withOpacity(0.85))),
      ]),
    ));
  }

  // ================= 派单卡片 =================
  Widget _dispatchCard(AppStore store, ZhiweiDispatch d, {required bool superAdmin}) {
    final st = kZdStatus[d.status] ?? kZdStatus[zdPending]!;
    final std = zdStandardByCode(d.itemKey);
    final canSelect = _batchMode && d.isSubmitted;
    return GestureDetector(
      onTap: canSelect ? () => setState(() {
        if (_selected.contains(d.id)) _selected.remove(d.id); else _selected.add(d.id);
      }) : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: canSelect && _selected.contains(d.id) ? const Color(0xFFF0AA2C) : Colors.white10, width: canSelect && _selected.contains(d.id) ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (canSelect)
              Padding(padding: const EdgeInsets.only(right: 8), child: Icon(_selected.contains(d.id) ? Icons.check_box : Icons.check_box_outline_blank, size: 18, color: const Color(0xFFF0AA2C))),
            Text(std?.icon ?? '📋', style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 7),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.itemName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 2),
              Text('${branchProjectName(d.project)} · ${d.assigneeName} · ${zdCycleLabel(d.cycle)}', style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Color(st.color).withOpacity(0.16), borderRadius: BorderRadius.circular(6)), child: Text(st.label, style: TextStyle(fontSize: 10.5, color: Color(st.color), fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.schedule, size: 12, color: Colors.white38),
            const SizedBox(width: 4),
            Text('截止 ${d.deadline.isEmpty ? "不限" : d.deadline}', style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
            const SizedBox(width: 12),
            if (d.round > 1) Text('第 ${d.round} 轮', style: const TextStyle(fontSize: 10.5, color: Color(0xFFD4302B))),
            if (d.hasIssue) const Text('⚠️ 有异常', style: const TextStyle(fontSize: 10.5, color: Color(0xFFF0AA2C))),
          ]),
          if (d.submittedAt.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('提交 ${_shortTime(d.submittedAt)} · ${d.note.isEmpty ? "无说明" : d.note}', style: const TextStyle(fontSize: 10.5, color: Colors.white60))),
          if (d.reviewNote.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('验收意见：${d.reviewNote}', style: TextStyle(fontSize: 10.5, color: d.isReturned ? const Color(0xFFFFB3AE) : const Color(0xFF6EE0AC)))),
          if (d.photos.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 8), child: SizedBox(height: 54, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: d.photos.length, separatorBuilder: (_, __) => const SizedBox(width: 6), itemBuilder: (_, i) => GestureDetector(onTap: () => previewPhoto(context, d.photos[i]), child: ClipRRect(borderRadius: BorderRadius.circular(7), child: PhotoImage(d.photos[i], width: 54, height: 54)))))),
          if (superAdmin && !_batchMode && (d.isSubmitted || d.isPending))
            Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
              if (d.isSubmitted) Expanded(child: FilledButton.icon(onPressed: () => _review(store, d, pass: true), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), minimumSize: const Size(0, 34)), icon: const Icon(Icons.check, size: 15), label: const Text('通过'))),
              if (d.isSubmitted) const SizedBox(width: 8),
              if (d.isSubmitted) Expanded(child: OutlinedButton.icon(onPressed: () => _review(store, d, pass: false), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD4302B), side: const BorderSide(color: Color(0xFFD4302B)), minimumSize: const Size(0, 34)), icon: const Icon(Icons.undo, size: 15), label: const Text('打回'))),
              if (d.isPending) Expanded(child: OutlinedButton.icon(onPressed: () => _confirmDelete(store, d), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80)), minimumSize: const Size(0, 34)), icon: const Icon(Icons.delete_outline, size: 15), label: const Text('撤销派单'))),
            ])),
          if (!superAdmin && d.needsAction)
            Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ZhiweiExecutePage(dispatchId: d.id))),
              style: FilledButton.styleFrom(backgroundColor: d.isReturned ? const Color(0xFFD4302B) : const Color(0xFF1FB573), minimumSize: const Size(double.infinity, 36)),
              icon: const Icon(Icons.photo_camera, size: 15),
              label: Text(d.isReturned ? '打回重做（第 ${d.round} 轮）' : '开始执行并拍照'),
            ))),
        ]),
      ),
    );
  }

  String _shortTime(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso;
    return '${t.month}/${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  // ================= 负责人：我的任务 =================
  Widget _myTasksTab(AppStore store) {
    final me = store.me;
    final mine = store.zhiweiDispatches.where((d) => d.assigneeId == me.id && me.canSeeBranchProject(d.project)).toList();
    mine.sort((a, b) {
      // 待处理的排前面
      if (a.needsAction != b.needsAction) return a.needsAction ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    final myProjects = kBranchProjects.where((p) => me.canSeeBranchProject(p.key)).map((p) => p.name).join('、');
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(13), border: Border.all(color: const Color(0xFF1FB573).withOpacity(0.35))),
          child: Row(children: [
            const CircleAvatar(backgroundColor: Color(0xFF1FB573), radius: 20, child: Icon(Icons.person, color: Colors.white, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${me.name} · 秩维部', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 3),
              Text('负责项目：$myProjects', style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: const Color(0xFFE8912C).withOpacity(0.18), borderRadius: BorderRadius.circular(8)), child: Text('待办 ${mine.where((d) => d.needsAction).length}', style: const TextStyle(fontSize: 11, color: Color(0xFFE8912C), fontWeight: FontWeight.w700))),
          ]),
        ),
        const SizedBox(height: 12),
        const Text('我的作业任务', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 8),
        if (mine.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('暂无派发给你的任务', style: TextStyle(fontSize: 12, color: Colors.white38))))
        else
          ...mine.map((d) => _dispatchCard(store, d, superAdmin: false)),
      ],
    );
  }

  // ================= 标准作业库展示 =================
  Widget _standardsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.4))),
          child: const Text('以下为物业二级服务标准中秩维部的 6 类标准作业。收到派单后按标准卡逐项执行，现场照片自动带水印（项目/部位/执行人/时间），发现异常一键转隐患工单。', style: TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.5)),
        ),
        const SizedBox(height: 12),
        ...kZdStandards.map((s) => _standardCard(s)),
      ],
    );
  }

  Widget _standardCard(ZdStandardItem s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(13)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(s.icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 9),
          Expanded(child: Text(s.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.15), borderRadius: BorderRadius.circular(6)), child: Text(s.freqLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF6EE0AC)))),
        ]),
        const SizedBox(height: 10),
        const Text('作业标准', style: TextStyle(fontSize: 11.5, color: Color(0xFFF0AA2C), fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(s.pointsText, style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.6)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.photo_camera_outlined, size: 14, color: Color(0xFF5AA9F0)),
          const SizedBox(width: 6),
          Expanded(child: Text('必拍水印照：${s.photosText}', style: const TextStyle(fontSize: 10.5, color: Color(0xFFA9CCFF), height: 1.4))),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.warning_amber_outlined, size: 14, color: Color(0xFFF0AA2C)),
          const SizedBox(width: 6),
          Expanded(child: Text(s.exception, style: const TextStyle(fontSize: 10.5, color: Colors.white54, height: 1.4))),
        ]),
      ]),
    );
  }

  // ================= 超管：验收 Tab =================
  Widget _reviewTab(AppStore store) {
    final waiting = store.zhiweiDispatches.where((d) => d.project == _project && d.needsReview).toList();
    waiting.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
    final reviewed = store.zhiweiDispatches.where((d) => d.project == _project && (d.isPassed || d.isReturned)).toList();
    reviewed.sort((a, b) => (b.reviewAt).compareTo(a.reviewAt));
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        _projectPicker(store),
        const SizedBox(height: 8),
        Row(children: [
          Text('待验收（${waiting.length}）', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF5AA9F0))),
          const Spacer(),
          if (waiting.isNotEmpty)
            TextButton.icon(onPressed: () async {
              final n = await store.batchPassZhiweiDispatch(waiting.map((d) => d.id).toList());
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已批量通过 $n 单')));
            }, icon: const Icon(Icons.done_all, size: 15), label: const Text('全部通过'), style: TextButton.styleFrom(foregroundColor: const Color(0xFF1FB573))),
        ]),
        const SizedBox(height: 8),
        if (waiting.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: Text('暂无待验收任务', style: TextStyle(fontSize: 12, color: Colors.white38))))
        else
          ...waiting.map((d) => _dispatchCard(store, d, superAdmin: true)),
        const SizedBox(height: 14),
        Text('已验收（${reviewed.length}）', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white54)),
        const SizedBox(height: 8),
        if (reviewed.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Center(child: Text('暂无已验收记录', style: TextStyle(fontSize: 12, color: Colors.white38))))
        else
          ...reviewed.take(30).map((d) => _dispatchCard(store, d, superAdmin: true)),
      ],
    );
  }

  // ================= 派单对话框 =================
  void _openDispatchDialog(AppStore store) {
    final zhiwei = store.usersOfDept('zhiwei').where((u) => u.canSeeBranchProject(_project)).toList();
    String mode = 'package'; // package / single
    ZdStandardItem? singleStd;
    final selectedAssignees = <String>{};
    String cycle = 'daily';
    final deadlineCtrl = TextEditingController(text: DateTime.now().add(const Duration(days: 1)).toIso8601String().substring(0, 10));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A1D24),
          title: const Text('派发秩维标准作业', style: TextStyle(fontSize: 15, color: Colors.white)),
          content: SingleChildScrollView(child: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('项目：${branchProjectName(_project)}', style: const TextStyle(fontSize: 12.5, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            const Text('派单粒度', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 6),
            Row(children: [
              _chip('岗位整包（6 项全派）', mode == 'package', () => setS(() => mode = 'package')),
              const SizedBox(width: 8),
              _chip('单项作业', mode == 'single', () => setS(() => mode = 'single')),
            ]),
            if (mode == 'single') ...[
              const SizedBox(height: 12),
              const Text('选择作业项', style: TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 6),
              Wrap(spacing: 7, runSpacing: 7, children: kZdStandards.map((s) => _chip('${s.icon} ${s.name}', singleStd?.code == s.code, () => setS(() => singleStd = s))).toList()),
            ],
            const SizedBox(height: 14),
            const Text('负责人（该项目秩维部）', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 6),
            if (zhiwei.isEmpty)
              const Text('该项目暂无秩维部人员，请先在人员管理中为成员设置项目与秩维部', style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C), height: 1.4))
            else
              Wrap(spacing: 7, runSpacing: 7, children: zhiwei.map((u) => _chip(
                u.name,
                selectedAssignees.contains(u.id),
                () => setS(() {
                  if (selectedAssignees.contains(u.id)) selectedAssignees.remove(u.id);
                  else selectedAssignees.add(u.id);
                }),
              )).toList()),
            const SizedBox(height: 14),
            const Text('周期', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 6),
            Row(children: [
              _chip('每日', cycle == 'daily', () => setS(() => cycle = 'daily')),
              const SizedBox(width: 8),
              _chip('每周', cycle == 'weekly', () => setS(() => cycle = 'weekly')),
              const SizedBox(width: 8),
              _chip('一次性', cycle == 'once', () => setS(() => cycle = 'once')),
            ]),
            const SizedBox(height: 14),
            const Text('截止日期', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 6),
            TextField(controller: deadlineCtrl, style: const TextStyle(fontSize: 13, color: Colors.white), decoration: const InputDecoration(hintText: 'YYYY-MM-DD', hintStyle: TextStyle(color: Colors.white30), border: OutlineInputBorder(), isDense: true)),
          ]))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消', style: TextStyle(color: Colors.white60))),
            FilledButton(
              onPressed: () async {
                if (selectedAssignees.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请至少选择一位负责人')));
                  return;
                }
                if (mode == 'single' && singleStd == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请选择作业项')));
                  return;
                }
                final items = mode == 'package' ? kZdStandards : [singleStd!];
                final rows = <ZhiweiDispatch>[];
                for (final uid in selectedAssignees) {
                  final u = zhiwei.firstWhere((x) => x.id == uid);
                  for (final it in items) {
                    rows.add(ZhiweiDispatch(
                      id: '', project: _project, itemKey: it.code, itemName: it.name,
                      assigneeId: u.id, assigneeName: u.name, creatorId: '', creatorName: '',
                      cycle: cycle, deadline: deadlineCtrl.text.trim(), createdAt: '', status: zdPending,
                    ));
                  }
                }
                final created = await store.createZhiweiDispatch(rows);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已派发 ${created.length} 单')));
              },
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
              child: const Text('下发派单'),
            ),
          ],
        );
      }),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(color: selected ? const Color(0xFFD4302B).withOpacity(0.25) : Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: selected ? const Color(0xFFD4302B) : Colors.white24)),
        child: Text(label, style: TextStyle(fontSize: 11.5, color: selected ? const Color(0xFFFFB3AE) : Colors.white70, fontWeight: selected ? FontWeight.w700 : FontWeight.normal)),
      ),
    );
  }

  // ================= 验收动作 =================
  Future<void> _review(AppStore store, ZhiweiDispatch d, {required bool pass}) async {
    String reason = '';
    if (!pass) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1D24),
        title: const Text('打回重做', style: TextStyle(fontSize: 15, color: Colors.white)),
        content: TextField(controller: ctrl, maxLines: 3, style: const TextStyle(fontSize: 13, color: Colors.white), decoration: const InputDecoration(hintText: '填写打回原因，负责人需重新执行', hintStyle: TextStyle(color: Colors.white30), border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消', style: TextStyle(color: Colors.white60))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)), child: const Text('确认打回')),
        ],
      ));
      if (ok != true) return;
      reason = ctrl.text.trim();
      if (reason.isEmpty) reason = '验收未通过，请重新执行并补齐留痕';
    }
    final done = await store.reviewZhiweiDispatch(d.id, pass: pass, note: reason);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done ? (pass ? '已通过验收' : '已打回，返回负责人') : '操作失败')));
  }

  Future<void> _confirmDelete(AppStore store, ZhiweiDispatch d) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1A1D24),
      title: const Text('撤销派单', style: TextStyle(fontSize: 15, color: Colors.white)),
      content: Text('确定撤销「${d.itemName} → ${d.assigneeName}」这条派单吗？', style: const TextStyle(fontSize: 13, color: Colors.white70)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消', style: TextStyle(color: Colors.white60))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)), child: const Text('确认撤销')),
      ],
    ));
    if (ok != true) return;
    final done = await store.removeZhiweiDispatch(d.id);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done ? '已撤销' : '撤销失败')));
  }
}

/// 负责人执行页：标准卡 + 水印拍照 + 异常转隐患
class ZhiweiExecutePage extends StatefulWidget {
  final String dispatchId;
  const ZhiweiExecutePage({super.key, required this.dispatchId});

  @override
  State<ZhiweiExecutePage> createState() => _ZhiweiExecutePageState();
}

class _ZhiweiExecutePageState extends State<ZhiweiExecutePage> {
  List<String> _photos = [];
  final _noteCtrl = TextEditingController();
  bool _hasIssue = false;
  final _issueCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    _issueCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(AppStore store, ZhiweiDispatch d) async {
    if (_photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请至少拍摄 1 张水印现场照')));
      return;
    }
    if (_hasIssue && _issueCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('填写了异常，请描述异常内容')));
      return;
    }
    setState(() => _submitting = true);
    final ok = await store.submitZhiweiDispatch(d.id,
      photos: _photos, note: _noteCtrl.text.trim(),
      hasIssue: _hasIssue, issueDesc: _issueCtrl.text.trim());
    if (mounted) {
      setState(() => _submitting = false);
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已提交，等待超管验收')));
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('提交失败')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final d = store.zhiweiDispatches.firstWhere((x) => x.id == widget.dispatchId, orElse: () => store.zhiweiDispatches.first);
    final std = zdStandardByCode(d.itemKey);
    final me = store.me;
    return Scaffold(
      appBar: AppBar(title: const Text('执行标准作业'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(13), border: Border.all(color: const Color(0xFF1FB573).withOpacity(0.4))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(std?.icon ?? '📋', style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 9),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.itemName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 3),
                  Text('${branchProjectName(d.project)} · ${zdCycleLabel(d.cycle)} · 截止 ${d.deadline}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
                ])),
              ]),
              if (d.round > 1) Padding(padding: const EdgeInsets.only(top: 8), child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(8)), child: Text('第 ${d.round} 轮 · 打回原因：${d.reviewNote}', style: const TextStyle(fontSize: 11, color: Color(0xFFFFB3AE), height: 1.4)))),
            ]),
          ),
          const SizedBox(height: 12),
          const Text('作业标准要点', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFF0AA2C))),
          const SizedBox(height: 6),
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(12)), child: Text(std?.pointsText ?? '', style: const TextStyle(fontSize: 11.5, color: Colors.white70, height: 1.7))),
          const SizedBox(height: 12),
          const Text('现场水印照片（必拍）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF5AA9F0))),
          const SizedBox(height: 4),
          Text('必拍：${std?.photosText ?? ""}', style: const TextStyle(fontSize: 10.5, color: Color(0xFFA9CCFF))),
          const SizedBox(height: 8),
          PhotoPickerWidget(
            paths: _photos,
            onChanged: (v) => setState(() => _photos = v),
            label: '执行留痕',
            kind: 'zhiwei',
            metaBuilder: () => PhotoMeta(
              project: branchProjectName(d.project),
              location: d.itemName,
              shooter: me.name,
              note: '秩维标准作业·${d.itemKey}',
            ),
          ),
          const SizedBox(height: 14),
          const Text('执行说明', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white70)),
          const SizedBox(height: 6),
          TextField(controller: _noteCtrl, maxLines: 3, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: const InputDecoration(hintText: '简述本次作业完成情况', hintStyle: TextStyle(color: Colors.white30), border: OutlineInputBorder())),
          const SizedBox(height: 14),
          Row(children: [
            const Icon(Icons.warning_amber_outlined, size: 18, color: Color(0xFFF0AA2C)),
            const SizedBox(width: 8),
            const Expanded(child: Text('发现异常需立隐患工单', style: TextStyle(fontSize: 12.5, color: Colors.white70))),
            Switch(value: _hasIssue, activeColor: const Color(0xFFD4302B), onChanged: (v) => setState(() => _hasIssue = v)),
          ]),
          if (_hasIssue) ...[
            const SizedBox(height: 8),
            TextField(controller: _issueCtrl, maxLines: 3, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: const InputDecoration(hintText: '描述异常内容，提交后自动转隐患工单跟踪整改', hintStyle: TextStyle(color: Colors.white30), border: OutlineInputBorder())),
          ],
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _submitting ? null : () => _submit(store, d),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), minimumSize: const Size(double.infinity, 46)),
            icon: _submitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send),
            label: const Text('提交验收'),
          )),
        ],
      ),
    );
  }
}
