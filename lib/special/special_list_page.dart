/// 专项工单列表：按 bizType 过滤，状态区分，点进详情；右下角新建

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import 'special_create_page.dart';
import 'special_detail_page.dart';
import 'renovation_ledger_page.dart';
import 'special_export.dart';
import '../datepickers.dart';

/// 复查倒计时（对齐小程序 utils/review-due.js）
/// 按「自然日」整天计算：复查日已过→已超时 N 天；今天→今天复查；剩余 N 天。
/// 返回 [cdText, cdLevel]；cdLevel ∈ none/overdue/today/soon/normal/done
class _Cd {
  final String text;
  final String level;
  _Cd(this.text, this.level);
}

_Cd reviewCountdown(String reviewDate, DateTime now) {
  if (reviewDate.isEmpty) return _Cd('', 'none');
  final List<String> p = reviewDate.split('-');
  if (p.length < 3) return _Cd('', 'none');
  final DateTime rd;
  try {
    rd = DateTime(int.tryParse(p[0]) ?? 2000, int.tryParse(p[1]) ?? 1, int.tryParse(p[2]) ?? 1);
  } catch (_) {
    return _Cd('', 'none');
  }
  final DateTime t0 = DateTime(now.year, now.month, now.day);
  final DateTime r0 = DateTime(rd.year, rd.month, rd.day);
  final int diff = r0.difference(t0).inDays;
  if (diff < 0) return _Cd('已超时 ${-diff} 天', 'overdue');
  if (diff == 0) return _Cd('今天复查', 'today');
  return _Cd(diff <= 3 ? '剩余复查 $diff 天' : '剩余复查 $diff 天', diff <= 3 ? 'soon' : 'normal');
}

/// 闭环 / 已复查的单不再催：与小程序 isClosedTicket + isReviewDone 同源
bool _isClosed(SpecialTicket s, SpecType? type) {
  if (s.status == stClosed) return true;
  if (type != null && type.dispose.closedValue.isNotEmpty &&
      s.fields['rectifyStatus'] == type.dispose.closedValue) return true;
  return false;
}

bool _isReviewDone(SpecialTicket s) {
  final enforce = s.stagePhotos['enforce'] ?? const <String>[];
  if (enforce.isNotEmpty) return true;
  // 处置方式已含「联合执法」＝这一轮复查已执行，不再催（对齐小程序 enforced）
  return (s.fields['disposeAction'] ?? '').contains('联合执法');
}

_Cd cdOf(SpecialTicket s, SpecType? type, DateTime now) {
  if (_isClosed(s, type)) return _Cd('已闭环', 'done');
  final rd = s.fields['reviewDate'] ?? '';
  if (rd.isEmpty) return _Cd('', 'none');
  if (_isReviewDone(s)) return _Cd('已复查·未整改', 'done');
  return reviewCountdown(rd, now);
}

class SpecialListPage extends StatefulWidget {
  final String bizType;
  const SpecialListPage({super.key, required this.bizType});

  @override
  State<SpecialListPage> createState() => _SpecialListPageState();
}

class _SpecialListPageState extends State<SpecialListPage> {
  String _filter = 'all'; // all / acting / submitted / closed
  // 批量删除（对齐小程序：单条删除 + 批量删除）
  bool _selMode = false;
  final _selected = <String>{};
  // 导出周期（默认本月，可切「全部」或自选起止日期）
  DateTime? _exportStart;
  DateTime? _exportEnd;
  // 工单删除权限：仅超级管理员（张振锋）。普通管理员和执行人一律无权删除。
  bool get _canDel => context.read<AppStore>().me.isSuperAdmin;

  /// 非超管点击删除时给出明确提示（屏幕必须提示联系管理员张振锋）
  void _contactAdmin() {
    showDialog(context: context, builder: (_) => AlertDialog(
      backgroundColor: const Color(0xFF1A1D24),
      title: const Text('无权删除工单', style: TextStyle(color: Colors.white, fontSize: 16)),
      content: const Text('工单删除仅超级管理员可用。如需编辑或删除工单（含已闭环），请联系管理员张振锋。',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5)),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('知道了'))],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final type = specTypeOf(widget.bizType);
    final c = Color(type?.color ?? colorRed);
    var list = store.specialTickets.where((s) => s.bizType == widget.bizType).toList();
    if (_filter != 'all') list = list.where((s) => s.status == _filter).toList();

    // 复查倒计时：仅对「有复查日期」的类型（如堆物）算；置顶紧急单（超时>今天>临期）
    final cdMap = <String, _Cd>{};
    int cdOverdue = 0, cdToday = 0, cdSoon = 0;
    final showCd = type != null && type.dispose.hasReviewDate;
    final now = DateTime.now();
    if (showCd) {
      final cds = <(SpecialTicket, _Cd)>[];
      for (final s in list) {
        final cd = cdOf(s, type, now);
        cdMap[s.id] = cd;
        if (cd.level == 'overdue') cdOverdue++;
        else if (cd.level == 'today') cdToday++;
        else if (cd.level == 'soon') cdSoon++;
        cds.add((s, cd));
      }
      cds.sort((a, b) {
        int rank(_Cd cd) =>
            cd.level == 'overdue' ? 0 : cd.level == 'today' ? 1 : cd.level == 'soon' ? 2 : 999;
        final ra = rank(a.$2), rb = rank(b.$2);
        if (ra != rb) return ra - rb;
        // 同级别内保持原有顺序（created 为 ISO 字符串，字典序≈时间序），倒序
        final ca = a.$1.created, cbStr = b.$1.created;
        if (ca == cbStr) return 0;
        return ca.compareTo(cbStr) < 0 ? 1 : -1;
      });
      list = cds.map((x) => x.$1).toList();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(type?.name ?? '专项台账'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          IconButton(
            tooltip: '导出 Excel 台账',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () => _pickPeriodAndExport(store, type?.name ?? '专项'),
          ),
        ],
      ),
      body: Column(children: [
        _filterBar(c),
        if (showCd && (cdOverdue > 0 || cdToday > 0 || cdSoon > 0))
          _cdSummary(cdOverdue, cdToday, cdSoon),
        if (_canDel)
          _delBar(list),
        // 装修模块专属：台账·在册房号入口卡（对齐小程序 renovation 台账入口）
        if (widget.bizType == specRenovation)
          _renoLedgerCard(store),
        Expanded(child: list.isEmpty ? _empty() : ListView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          itemCount: list.length,
          itemBuilder: (_, i) => _tile(context, store, list[i], c,
              showCd ? cdMap[list[i].id] : null,
              onTap: () {
                if (_selMode) {
                  setState(() {
                    if (_selected.contains(list[i].id)) {
                      _selected.remove(list[i].id);
                    } else {
                      _selected.add(list[i].id);
                    }
                  });
                } else {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => SpecialDetailPage(id: list[i].id),
                  ));
                }
              },
              onDelete: _selMode ? null : () {
                if (!_canDel) { _contactAdmin(); return; }
                _confirmDelete([list[i].id]);
              },
              checked: _selMode && _selected.contains(list[i].id)),
        )),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => SpecialCreatePage(bizType: widget.bizType),
        )),
        backgroundColor: c,
        icon: const Icon(Icons.add),
        label: const Text('登记问题'),
      ),
    );
  }

  /// 选周期 → 导出「Excel 台账 + 现场照片」ZIP；进入多选模式且已勾选时，仅导出选中子集
  Future<void> _pickPeriodAndExport(AppStore store, String name) async {
    final sel = (_selMode && _selected.isNotEmpty) ? _selected.toList() : null;
    final selTag = sel != null ? '（仅导出选中）' : '';
    await _doExport(store, name, selectedIds: sel, selTag: selTag);
    if (!mounted) return;
    setState(() {
      _selMode = false;
      _selected.clear();
    });
  }

  /// 真正的导出动作：周期 + 选中子集 → 调 exportSpecialLedger
  Future<void> _doExport(AppStore store, String name, {List<String>? selectedIds, required String selTag}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _exportStart ??= DateTime(now.year, now.month, 1);
    _exportEnd ??= today;
    final scopedBySel = (selectedIds == null)
        ? store.specialTickets.where((t) => t.bizType == widget.bizType)
        : store.specialTickets.where((t) => t.bizType == widget.bizType && selectedIds.contains(t.id));

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setDlg) {
        final hit = scopedBySel.where((t) => ticketInPeriod(t, _exportStart, _exportEnd)).length;

        Widget preset(String label, DateTime? s, DateTime? e) {
          final active = _exportStart == s && _exportEnd == e;
          return GestureDetector(
            onTap: () => setDlg(() {
              _exportStart = s;
              _exportEnd = e;
            }),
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

        Widget dayBtn(String label, DateTime? d, Future<void> Function() onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF101218),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(fontSize: 10, color: Colors.white38)),
                const SizedBox(height: 4),
                Text(d == null ? '不限' : fmtDate(d),
                    style: const TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );

        return AlertDialog(
          backgroundColor: const Color(0xFF1A1D24),
          title: Text('选择导出周期$selTag', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('按发现/登记日期筛选；现场照片会嵌进 Excel 对应单元格。',
                  style: TextStyle(fontSize: 11.5, color: Colors.white60, height: 1.4)),
              const SizedBox(height: 12),
              Wrap(spacing: 7, runSpacing: 7, children: [
                preset('全部', null, null),
                preset('本月', DateTime(now.year, now.month, 1), today),
                preset('上月', DateTime(now.year, now.month - 1, 1), DateTime(now.year, now.month, 0)),
                preset('近30天', today.subtract(const Duration(days: 29)), today),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                dayBtn('开始日期', _exportStart, () async {
                  final d = await cnPickDate(ctx,
                    initialDate: _exportStart ?? today,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(now.year + 1, 12, 31),
                    helpText: '选择开始日期');
                  if (d != null) setDlg(() => _exportStart = DateTime(d.year, d.month, d.day));
                }),
                const SizedBox(width: 10),
                dayBtn('结束日期', _exportEnd, () async {
                  final d = await cnPickDate(ctx,
                    initialDate: _exportEnd ?? today,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(now.year + 1, 12, 31),
                    helpText: '选择结束日期');
                  if (d != null) setDlg(() => _exportEnd = DateTime(d.year, d.month, d.day));
                }),
              ]),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFD4302B).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _exportStart == null
                      ? '全部台账 · $hit 单$selTag'
                      : '$hit 单 · ${fmtDate(_exportStart!)} 至 ${_exportEnd == null ? '不限' : fmtDate(_exportEnd!)}$selTag',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE)),
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消', style: TextStyle(color: Colors.white54))),
            FilledButton(
              onPressed: hit == 0 ? null : () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD4302B),
                foregroundColor: Colors.white),
              child: Text('确定导出 $hit 单'),
            ),
          ],
        );
      }),
    );
    if (confirmed != true || !context.mounted) return;

    // 进度提示：照片多时取回需要几秒
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        backgroundColor: Color(0xFF1A1D24),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: Color(0xFFD4302B)),
          SizedBox(height: 14),
          Text('正在打包台账和现场照片…', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
        ]),
      ),
    );
    try {
      final result = await exportSpecialLedger(
        store.specialTickets,
        bizType: widget.bizType,
        userName: store.userName,
        renoLedger: store.renoLedger,
        startDate: _exportStart,
        endDate: _exportEnd,
        selectedIds: selectedIds,
      );
      if (context.mounted) Navigator.pop(context);
      if (!context.mounted) return;
      if (result.ok) {
        final tail = result.failedCount > 0 ? '，${result.failedCount} 张取回失败见清单' : '';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('已导出 ${result.ticketCount} 单，嵌入 ${result.photoCount} 张照片$tail')));
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('该周期没有台账数据')));
      }
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
      }
    }
  }

  /// 装修台账·在册房号入口卡（点击进台账导入页；显示在册 N 户 / 已建单）
  Widget _renoLedgerCard(AppStore store) {
    final total = store.renoLedger.length;
    final withTicket = store.renoLedger.where((r) =>
        store.specialTickets.any((s) =>
            s.bizType == specRenovation && renoNormRoom(s.location) == r.roomNorm)).length;
    final c = const Color(0xFF9B6BE8);
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => const RenovationLedgerPage(),
      )),
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: c.withOpacity(0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withOpacity(0.4)),
        ),
        child: Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: c.withOpacity(0.18), borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('📋', style: TextStyle(fontSize: 21)))),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('装修台账 · 在册房号', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text(total == 0
                ? '尚未导入，点我导入《二次装修》Excel'
                : '在册 $total 户 · 已建单 $withTicket · 未巡查 ${total - withTicket}',
                style: const TextStyle(fontSize: 11, color: Colors.white60)),
          ])),
          Icon(Icons.chevron_right, color: c),
        ]),
      ),
    );
  }

  Widget _filterBar(Color c) => Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        color: const Color(0xFF14161B),
        child: Row(children: [
          _chip('全部', 'all', c),
          const SizedBox(width: 7),
          _chip('待处置', stActing, c),
          const SizedBox(width: 7),
          _chip('待复查', stSubmitted, c),
          const SizedBox(width: 7),
          _chip('已闭环', stClosed, c),
        ]),
      );

  Widget _chip(String label, String val, Color c) => GestureDetector(
        onTap: () => setState(() => _filter = val),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: _filter == val ? c.withOpacity(0.22) : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _filter == val ? c : Colors.white12),
          ),
          child: Text(label, style: TextStyle(fontSize: 11.5, color: _filter == val ? c : Colors.white54)),
        ),
      );

  /// 批量删除操作条（对齐小程序 del-bar：批量删除 / 全选 / 删除 N 条）
  Widget _delBar(List<SpecialTicket> list) {
    final c = const Color(0xFFD4302B);
    final allSelected = list.isNotEmpty && list.every((s) => _selected.contains(s.id));
    return Container(
      color: const Color(0xFF14161B),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        GestureDetector(
          onTap: () => setState(() {
            _selMode = !_selMode;
            if (!(_selMode)) _selected.clear();
          }),
          child: Row(children: [
            Container(width: 15, height: 15, decoration: BoxDecoration(
              color: _selMode ? c : Colors.white10,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: c),
            ), child: _selMode ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
            const SizedBox(width: 6),
            Text(_selMode ? '多选删除中' : '批量删除', style: TextStyle(fontSize: 11.5, color: _selMode ? c : Colors.white54)),
          ]),
        ),
        const Spacer(),
        if (_selMode) ...[
          // 全选 / 取消全选：一键勾选当前列表全部工单
          GestureDetector(
            onTap: () => setState(() {
              if (allSelected) {
                _selected.removeWhere((id) => list.any((s) => s.id == id));
              } else {
                for (final s in list) {
                  _selected.add(s.id);
                }
              }
            }),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 15, height: 15, decoration: BoxDecoration(
                color: allSelected ? c : Colors.white10,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.white30),
              ), child: allSelected ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
              const SizedBox(width: 5),
              Text(allSelected ? '取消全选' : '全选', style: TextStyle(fontSize: 11.5, color: allSelected ? c : Colors.white54)),
            ]),
          ),
          const SizedBox(width: 12),
          Text('已选 ${_selected.length}', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _selected.isEmpty ? null : () => _confirmDelete(_selected.toList()),
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(14)),
              child: Text('删除 ${_selected.length} 条', style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w600))),
          ),
        ],
      ]),
    );
  }

  /// 删除确认（单条 / 批量共用，对齐小程序 showDelSheet 二次确认）
  void _confirmDelete(List<String> ids) {
    if (ids.isEmpty) return;
    if (!_canDel) { _contactAdmin(); return; }
    final n = ids.length;
    showDialog(context: context, builder: (_) => AlertDialog(
      backgroundColor: const Color(0xFF1A1D24),
      title: const Text('⚠️ 确认删除', style: TextStyle(color: Colors.white, fontSize: 16)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(n == 1 ? '将永久删除 1 条工单及其全部现场照片，且不可恢复。' : '将永久删除 $n 条工单及其全部现场照片，且不可恢复。',
          style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.5)),
        const SizedBox(height: 8),
        Text('✅ 如需更正，请先记录所需信息，删除后重新登记。',
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF6EE0AC))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('我再想想', style: TextStyle(color: Colors.white54))),
        TextButton(onPressed: () async {
          // 先等云端墓碑写成功，store 才会删本地；失败时工单仍在，明确提示重试
          final okN = await context.read<AppStore>().deleteSpecialBatch(ids);
          if (!mounted) return;
          if (_selMode && okN > 0) setState(() => _selected.clear());
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
            okN == n ? '已删除 $okN 条工单（云端同步完成）'
                     : '成功删除 $okN 条，${n - okN} 条云端未响应、工单已保留，请重试')));
        }, child: const Text('确认删除', style: TextStyle(color: Color(0xFFE85C5C), fontWeight: FontWeight.w700))),
      ],
    ));
  }

  Widget _empty() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inbox_outlined, size: 52, color: Colors.white30),
          const SizedBox(height: 12),
          const Text('这里还没有记录', style: TextStyle(fontSize: 13, color: Colors.white54)),
          const SizedBox(height: 6),
          const Text('点右下角「登记问题」开始', style: TextStyle(fontSize: 11, color: Colors.white38)),
        ]),
      );

  /// 复查倒计时汇总条（对齐小程序 cd-sum：🔴 已超时 / 🟠 今天复查 / 🟡 3 天内到期）
  Widget _cdSummary(int overdue, int today, int soon) => Container(
        width: double.infinity,
        color: const Color(0xFF14161B),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          if (overdue > 0) _cdChip('🔴 $overdue 个已超时', const Color(0xFFE85C5C)),
          if (today > 0) _cdChip('🟠 $today 个今天复查', const Color(0xFFE8912C)),
          if (soon > 0) _cdChip('🟡 $soon 个 3 天内到期', const Color(0xFFD9C13B)),
        ]),
      );

  Widget _cdChip(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.55)),
        ),
        child: Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
      );

  /// 倒计时标签颜色
  Color _cdColor(String level) {
    switch (level) {
      case 'overdue':
        return const Color(0xFFE85C5C);
      case 'today':
        return const Color(0xFF4C8CE8);
      case 'soon':
      case 'normal':
        return const Color(0xFF6FCF97);
      case 'done':
        return const Color(0xFF8A93A6);
      default:
        return Colors.white38;
    }
  }

  Widget _tile(BuildContext context, AppStore store, SpecialTicket s, Color c, _Cd? cd,
      {required VoidCallback onTap, VoidCallback? onDelete, bool checked = false}) {
    final st = kStatus[s.status] ?? kStatus[stActing]!;
    final stColor = Color(st.color);
    // 处置方式含「联合执法」→ 显示红色「已联合执法」标签，替代待复查（对齐小程序 enforced）
    final enforced = (s.fields['disposeAction'] ?? '').contains('联合执法');
    final tagLabel = enforced ? '已联合执法' : st.label;
    final tagColor = enforced ? const Color(0xFFE85C5C) : stColor;
    final urgent = cd != null && (cd.level == 'overdue' || cd.level == 'today') && !enforced;
    final flagColor = _cdColor(cd?.level ?? '');
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: urgent ? flagColor.withOpacity(0.55) : Colors.white10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // 超时/今天：整卡顶部横条（对齐小程序 cd-flag），最醒目
          if (urgent)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                color: flagColor.withOpacity(0.16),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(children: [
                Icon(Icons.hourglass_bottom, size: 13, color: flagColor),
                const SizedBox(width: 6),
                Text(cd.text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: flagColor)),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.all(13),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (onDelete != null)
                  GestureDetector(onTap: onDelete, child: const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(Icons.remove_circle_outline, size: 18, color: Color(0xFFE85C5C)),
                  )),
                if (checked)
                  Padding(padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.check_circle, size: 20, color: const Color(0xFFD4302B))),
                Expanded(child: Text(s.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: tagColor.withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                  child: Text(tagLabel, style: TextStyle(fontSize: 10.5, color: tagColor))),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.place_outlined, size: 13, color: Colors.white38),
                const SizedBox(width: 4),
                Expanded(child: Text(s.location.isEmpty ? '未填位置' : s.location, style: const TextStyle(fontSize: 11.5, color: Colors.white60), maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (s.bizType == specRenovation && (s.fields['checkDept'] ?? '').isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF9B6BE8).withOpacity(0.18), borderRadius: BorderRadius.circular(5)),
                    child: Text(s.fields['checkDept']!, style: const TextStyle(fontSize: 10, color: Color(0xFFC7A5FF))),
                  ),
              ]),
              // 复查信息行：仅已设复查日期的工单显示（未设保持列表干净）
              if (cd != null && cd.level != 'none' && cd.level != 'done' &&
                  (s.fields['reviewDate'] ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    Icon(Icons.event, size: 12, color: _cdColor(cd.level)),
                    const SizedBox(width: 4),
                    Text('复查日期 ${s.fields['reviewDate']}',
                        style: const TextStyle(fontSize: 11, color: Colors.white54)),
                    const SizedBox(width: 10),
                    Text(cd.text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _cdColor(cd.level))),
                  ]),
                ),
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.access_time, size: 12, color: Colors.white30),
                const SizedBox(width: 4),
                Text('${s.foundDate} ${s.foundTime}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
                const Spacer(),
                if (s.photoPaths.isNotEmpty) Row(children: [
                  Icon(Icons.photo_camera_outlined, size: 12, color: Colors.white30),
                  const SizedBox(width: 3),
                  Text('${s.photoPaths.length}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
                ]),
                if (s.assigneeName.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Text('处置：${s.assigneeName}', style: TextStyle(fontSize: 11, color: c)),
                ],
                // 单条删除（对齐小程序 tk-del；批量模式不显示，改用勾选）
                if (onDelete != null)
                  Padding(padding: const EdgeInsets.only(left: 12), child: GestureDetector(
                    onTap: onDelete,
                    child: const Text('删除', style: TextStyle(fontSize: 11, color: Color(0xFFE85C5C), fontWeight: FontWeight.w600)),
                  )),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
