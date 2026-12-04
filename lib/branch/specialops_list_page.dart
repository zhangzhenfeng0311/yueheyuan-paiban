/// 特种作业审批 · 台账列表
/// 各项目申报入口 + 状态筛选（全部/待审批/已批准/施工中/已完工/已驳回）
/// 管理员默认落在「待审批」，方便逐单核验资料并批复。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../models.dart';
import 'branch_constants.dart';
import 'specialops_constants.dart';
import 'specialops_form_page.dart';
import 'specialops_detail_page.dart';
import 'specialops_export.dart';
import '../datepickers.dart';

class SpecialOpsListPage extends StatefulWidget {
  const SpecialOpsListPage({super.key});

  @override
  State<SpecialOpsListPage> createState() => _SpecialOpsListPageState();
}

class _SpecialOpsListPageState extends State<SpecialOpsListPage> with SingleTickerProviderStateMixin {
  late final TabController _tab;
  late final List<String> _filters;
  DateTime? _exportStart;
  DateTime? _exportEnd;
  /// 多选导出：false=普通浏览/周期导出，true=勾选工单批量导出
  bool _selMode = false;
  final Set<String> _selected = <String>{};
  bool _confirmDelete = false;   // 多选删除的内联二次确认条
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _filters = ['全部', '待审批', '已批准', '施工中', '已完工', '已驳回'];
    // 管理员默认落在「待审批」，各项目执行人默认「全部」
    _tab = TabController(length: _filters.length, vsync: this, initialIndex: context.read<AppStore>().me.isAdmin ? 1 : 0);
    _tab.addListener(() {
      if (!mounted || !_selMode) return;
      // 切换状态 tab 后清空勾选，防止「全选」跨 tab 选中别的工单再误删
      setState(() { _selected.clear(); _confirmDelete = false; });
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  String _filterStatus(int i) => switch (i) {
        1 => soPending,
        2 => soApproved,
        3 => soInProgress,
        4 => soCompleted,
        5 => soRejected,
        _ => '',
      };

  Widget _statusChip(String st) {
    final c = Color(soStatusColor(st));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withOpacity(0.16), borderRadius: BorderRadius.circular(6)),
      child: Text(kSoStatusLabel[st] ?? st, style: TextStyle(fontSize: 10.5, color: c, fontWeight: FontWeight.w700)),
    );
  }

  Widget _ticketCard(BuildContext context, SpecialOpTicket so, AppStore store) {
    final c = Color(opTypeColor(so.opType));
    final docs = opDocsOf(so.opType).where((d) => d.required).length;
    final idx = store.specialOps.indexWhere((x) => x.id == so.id);
    final checked = _selected.contains(so.id);
    return GestureDetector(
      onTap: () {
        if (_selMode) {
          setState(() { if (checked) _selected.remove(so.id); else _selected.add(so.id); });
        } else {
          Navigator.push(context, MaterialPageRoute(builder: (_) => SpecialOpDetailPage(id: so.id)));
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(13), border: Border.all(color: checked ? const Color(0xFFD4302B) : c.withOpacity(0.35), width: checked ? 1.6 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (_selMode) ...[
              Container(width: 20, height: 20, decoration: BoxDecoration(
                color: checked ? const Color(0xFFD4302B) : Colors.white10,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: checked ? const Color(0xFFD4302B) : Colors.white30),
              ), child: checked ? const Center(child: Icon(Icons.check, size: 14, color: Colors.white)) : null),
              const SizedBox(width: 8),
            ],
            Text(opTypeIcon(so.opType), style: const TextStyle(fontSize: 19)),
            const SizedBox(width: 7),
            Expanded(child: Text(so.opLabel.isEmpty ? opTypeLabel(so.opType) : so.opLabel, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 6),
            _statusChip(so.status),
          ]),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('${branchProjectName(so.project)} · ${so.location.isEmpty ? '未填地点' : so.location}', style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.white.withOpacity(0.07), borderRadius: BorderRadius.circular(5)), child: Text('必备资料 $docs 项', style: const TextStyle(fontSize: 10, color: Colors.white60))),
            if (so.photos.isNotEmpty) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.white.withOpacity(0.07), borderRadius: BorderRadius.circular(5)), child: Text('现场照 ${so.photos.length}', style: const TextStyle(fontSize: 10, color: Colors.white60))),
            if (so.status == soPending) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFE85C5C).withOpacity(0.18), borderRadius: BorderRadius.circular(5)), child: const Text('🔴 未批不得施工', style: const TextStyle(fontSize: 10, color: Color(0xFFFFB3AE)))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(so.permitNo, style: const TextStyle(fontSize: 9.5, color: Colors.white38), maxLines: 1, overflow: TextOverflow.ellipsis)),
            Text('${so.submittedBy} · ${so.submittedAt.length >= 10 ? so.submittedAt.substring(5, 10) : so.submittedAt}', style: const TextStyle(fontSize: 10, color: Colors.white38)),
          ]),
          const SizedBox(height: 4),
          Text('序号 ${idx + 1}', style: const TextStyle(fontSize: 9, color: Colors.white24)),
        ]),
      ),
    );
  }

  /// 导出选中的工单（一单一行，三类照片嵌格）
  Future<void> _exportSelected(AppStore store) async {
    final picked = store.specialOps.where((s) => _selected.contains(s.id)).toList();
    if (picked.isEmpty) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        backgroundColor: Color(0xFF1A1D24),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: Color(0xFFD4302B)),
          SizedBox(height: 14),
          Text('正在整理工单与照片…', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
        ]),
      ),
    );
    try {
      final result = await exportSelectedSpecialOpsExcel(
        picked,
        userName: store.userName,
      );
      if (context.mounted) Navigator.pop(context);
      if (!context.mounted) return;
      if (result.ok) {
        final tail = result.failedCount > 0 ? '，${result.failedCount} 张取回失败' : '';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
            '已导出 ${result.recordCount} 单，嵌入 ${result.photoCount} 张照片$tail')));
        setState(() { _selMode = false; _selected.clear(); _confirmDelete = false; });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('导出失败')));
      }
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  /// 当前状态 tab 下的工单（全选范围 = 当前可见，不跨 tab）
  List<SpecialOpTicket> _rowsOf(int i, AppStore store) {
    final st = _filterStatus(i);
    return store.specialOps.where((s) => st.isEmpty || s.status == st).toList()
      ..sort((a, b) {
        final order = (String x) => switch (x) { soPending => 0, soApproved => 1, soInProgress => 2, soCompleted => 3, soRejected => 4, _ => 5 };
        final o = order(a.status).compareTo(order(b.status));
        return o != 0 ? o : b.submittedAt.compareTo(a.submittedAt);
      });
  }

  /// 批量删除：本地移除 + 云端墓碑同步（沿用详情页同一方法）
  Future<void> _deleteSelected(AppStore store) async {
    final ids = _selected.toList();
    if (ids.isEmpty || _deleting) return;
    setState(() => _deleting = true);
    int ok = 0, fail = 0;
    for (final id in ids) {
      try {
        await store.deleteSpecialOp(id);
        ok++;
      } catch (_) {
        fail++;
      }
    }
    if (!mounted) return;
    setState(() {
      _deleting = false;
      _confirmDelete = false;
      _selMode = false;
      _selected.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      fail == 0
          ? '已删除 $ok 单（所有设备同步移除）'
          : '已删除 $ok 单，$fail 单云端同步失败，可能在下次同步重新出现')));
  }

  /// 删除确认条：不用弹窗，直接在多选条下方内联确认
  Widget _deleteBar(AppStore store) {
    if (!store.me.isAdmin) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text('删除工单仅系统管理员可用', style: TextStyle(fontSize: 10.5, color: Colors.white38)),
      );
    }
    if (!_confirmDelete) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 7),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: const Color(0xFFFF8A80).withOpacity(0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFFF8A80).withOpacity(0.7)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('删除后工单、照片和审批留痕将在所有设备同步移除，不可恢复。确定吗？',
            style: TextStyle(fontSize: 11.5, color: Color(0xFFFFCDD2), height: 1.35)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(
            onPressed: _deleting ? null : () => setState(() => _confirmDelete = false),
            child: const Text('取消', style: TextStyle(color: Colors.white70)))),
          const SizedBox(width: 9),
          Expanded(child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
            onPressed: _deleting ? null : () => _deleteSelected(store),
            child: Text(_deleting ? '删除中…' : '确认删除 ${_selected.length} 单',
                style: const TextStyle(fontSize: 11.5)))),
        ]),
      ]),
    );
  }

  /// 多选操作条：退出 / 全选 / 已选 N / 导出选中 / 删除选中（仅管理员）
  Widget _selBar(AppStore store, List<SpecialOpTicket> allRows) {
    final c = const Color(0xFFD4302B);
    final allSelected = allRows.isNotEmpty && allRows.every((s) => _selected.contains(s.id));
    final canDelete = store.me.isAdmin && _selected.isNotEmpty && !_deleting;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: const Color(0xFF14161B),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(children: [
          GestureDetector(
            onTap: () => setState(() {
              _selMode = !_selMode;
              if (!_selMode) { _selected.clear(); _confirmDelete = false; }
            }),
            child: Row(children: [
              Container(width: 16, height: 16, decoration: BoxDecoration(
                color: _selMode ? c : Colors.white10, borderRadius: BorderRadius.circular(4),
                border: Border.all(color: c)),
                child: _selMode ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
              const SizedBox(width: 6),
              Text(_selMode ? '退出多选' : '多选导出', style: TextStyle(fontSize: 11.5, color: _selMode ? c : Colors.white70)),
            ]),
          ),
          const Spacer(),
          if (_selMode) ...[
            GestureDetector(
              onTap: () => setState(() {
                if (allSelected) {
                  _selected.removeWhere((id) => allRows.any((s) => s.id == id));
                } else {
                  for (final s in allRows) { _selected.add(s.id); }
                }
                _confirmDelete = false;
              }),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 16, height: 16, decoration: BoxDecoration(
                  color: allSelected ? c : Colors.white10, borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white30)),
                  child: allSelected ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
                const SizedBox(width: 5),
                Text(allSelected ? '取消全选' : '全选', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
              ]),
            ),
            const SizedBox(width: 8),
            Text('已选 ${_selected.length}', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _selected.isEmpty ? null : () => _exportSelected(store),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(color: _selected.isEmpty ? Colors.white12 : c, borderRadius: BorderRadius.circular(14)),
                child: Text('导出 ${_selected.length} 单', style: TextStyle(fontSize: 11.5, color: _selected.isEmpty ? Colors.white38 : Colors.white, fontWeight: FontWeight.w600))),
            ),
            if (store.me.isAdmin) ...[
              const SizedBox(width: 5),
              GestureDetector(
                onTap: canDelete ? () => setState(() => _confirmDelete = !_confirmDelete) : null,
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                  decoration: BoxDecoration(
                    color: canDelete ? const Color(0xFFFF8A80).withOpacity(_confirmDelete ? 0.30 : 0.12) : Colors.white10,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: canDelete ? const Color(0xFFFF8A80) : Colors.white12)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.delete_outline, size: 13, color: Color(0xFFFFB3AE)),
                    SizedBox(width: 2),
                    Text('删除', style: TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w600)),
                  ])),
              ),
            ],
          ] else
            Text('点「多选导出」勾选工单', style: TextStyle(fontSize: 10.5, color: Colors.white38)),
        ]),
      ),
      if (_selMode) _deleteBar(store),
    ]);
  }

  /// 周期选择 → 导出审批记录 Excel（每次批准/驳回一行，逐项资料照片嵌在对应列）
  Future<void> _pickPeriodAndExport(AppStore store) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _exportStart ??= DateTime(now.year, now.month, 1);
    _exportEnd ??= today;

    int hitOf(DateTime? s, DateTime? e) {
      int n = 0;
      for (final so in store.specialOps) {
        final approvals = so.history.where((h) =>
            h['action'] == '批准' || h['action'] == '驳回').toList();
        if (approvals.isEmpty) {
          if (soInPeriod(so.submittedAt, s, e)) n++;
        } else {
          for (final h in approvals) {
            if (soInPeriod(h['at'] ?? '', s, e)) n++;
          }
        }
      }
      return n;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setDlg) {
        final hit = hitOf(_exportStart, _exportEnd);
        Widget preset(String label, DateTime? s, DateTime? e) {
          final active = _exportStart == s && _exportEnd == e;
          return GestureDetector(
            onTap: () => setDlg(() { _exportStart = s; _exportEnd = e; }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: active ? const Color(0xFFD4302B).withOpacity(0.22) : Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: active ? const Color(0xFFD4302B) : Colors.white12),
              ),
              child: Text(label, style: TextStyle(fontSize: 11.5, color: active ? const Color(0xFFFFB3AE) : Colors.white60)),
            ),
          );
        }
        Widget dayBtn(String label, DateTime? d, bool isStart) => Expanded(
          child: GestureDetector(
            onTap: () async {
              final picked = await cnPickDate(ctx,
                initialDate: d ?? today,
                firstDate: DateTime(2020),
                lastDate: DateTime(now.year + 1, 12, 31),
                helpText: isStart ? '选择开始日期' : '选择结束日期');
              if (picked != null) {
                setDlg(() {
                  final v = DateTime(picked.year, picked.month, picked.day);
                  if (isStart) _exportStart = v; else _exportEnd = v;
                });
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(fontSize: 10, color: Colors.white38)),
                const SizedBox(height: 4),
                Text(d == null ? '不限' : fmtDate(d), style: const TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
        return AlertDialog(
          backgroundColor: const Color(0xFF1A1D24),
          title: const Text('选择导出周期', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('每次批准/驳回各一行；逐项资料照片嵌进对应列。', style: TextStyle(fontSize: 11.5, color: Colors.white60, height: 1.4)),
            const SizedBox(height: 12),
            Wrap(spacing: 7, runSpacing: 7, children: [
              preset('全部', null, null),
              preset('本月', DateTime(now.year, now.month, 1), today),
              preset('上月', DateTime(now.year, now.month - 1, 1), DateTime(now.year, now.month, 0)),
              preset('近30天', today.subtract(const Duration(days: 29)), today),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              dayBtn('开始日期', _exportStart, true),
              const SizedBox(width: 10),
              dayBtn('结束日期', _exportEnd, false),
            ]),
            const SizedBox(height: 12),
            Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
              child: Text(
                _exportStart == null ? '全部审批记录 · $hit 条' : '$hit 条 · ${fmtDate(_exportStart!)} 至 ${_exportEnd == null ? '不限' : fmtDate(_exportEnd!)}',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE))),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消', style: TextStyle(color: Colors.white54))),
            FilledButton(onPressed: hit == 0 ? null : () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), foregroundColor: Colors.white),
              child: Text('确定导出 $hit 条')),
          ],
        );
      }),
    );
    if (confirmed != true || !context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        backgroundColor: Color(0xFF1A1D24),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: Color(0xFFD4302B)),
          SizedBox(height: 14),
          Text('正在整理审批记录和资料照片…', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
        ]),
      ),
    );
    try {
      final result = await exportSpecialOpsExcel(
        store.specialOps,
        userName: store.userName,
        startDate: _exportStart,
        endDate: _exportEnd,
      );
      if (context.mounted) Navigator.pop(context);
      if (!context.mounted) return;
      if (result.ok) {
        final tail = result.failedCount > 0 ? '，${result.failedCount} 张取回失败' : '';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
            '已导出 ${result.recordCount} 条（审批 ${result.approvalCount} 次），嵌入 ${result.photoCount} 张照片$tail')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('该周期没有审批记录')));
      }
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;

    return Scaffold(
      backgroundColor: const Color(0xFF101218),
      appBar: AppBar(
        title: const Text('特种作业审批台账'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          IconButton(
            tooltip: _selMode
                ? ( _selected.isEmpty ? '勾选要导出的工单' : '导出选中的 ${_selected.length} 单（含照片）')
                : '导出审批记录 Excel（含逐项资料照片）',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () {
              if (_selMode) {
                if (_selected.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先勾选要导出的工单')));
                  return;
                }
                _exportSelected(store);
              } else {
                _pickPeriodAndExport(store);
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          indicatorColor: const Color(0xFFF0AA2C),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          tabs: [
            for (var i = 0; i < _filters.length; i++)
              Tab(text: '${_filters[i]}${i == 0 ? '' : ' ${store.specialOps.where((s) => s.status == _filterStatus(i)).length}'}'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SpecialOpFormPage())),
        backgroundColor: const Color(0xFFD4302B),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('申报特种作业', style: TextStyle(color: Colors.white, fontSize: 12.5)),
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(color: const Color(0xFFE85C5C).withOpacity(0.12), borderRadius: BorderRadius.circular(9), border: Border.all(color: const Color(0xFFE85C5C).withOpacity(0.35))),
          child: Text(me.isAdmin
              ? '🔴 各项目特种作业必须经你批复后才能开工；逐单核验公司必备资料，未批不得施工。'
              : '🔴 特种作业须先在系统申报，经管理员批复后才能开工；未批不得施工。',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFFFFB3AE), height: 1.4)),
        ),
        _selBar(store, _rowsOf(_tab.index, store)),
        Expanded(
          child: TabBarView(
            controller: _tab,
            children: List.generate(_filters.length, (i) {
              final rows = _rowsOf(i, store);
              if (rows.isEmpty) {
                return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.inbox_outlined, size: 46, color: Colors.white24),
                  const SizedBox(height: 10),
                  Text('${_filters[i]}暂无记录', style: const TextStyle(fontSize: 12, color: Colors.white38)),
                  const SizedBox(height: 6),
                  const Text('点右下角「申报特种作业」新增', style: TextStyle(fontSize: 10.5, color: Colors.white24)),
                ]));
              }
              return ListView.builder(padding: const EdgeInsets.fromLTRB(12, 6, 12, 90), itemCount: rows.length, itemBuilder: (_, n) => _ticketCard(context, rows[n], store));
            }),
          ),
        ),
      ]),
    );
  }
}
