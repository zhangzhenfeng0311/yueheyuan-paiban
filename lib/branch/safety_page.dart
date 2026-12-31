/// 分公司管理 · 安全管理详情页
/// 消防履职打卡 + 隐患台账派单闭环（8.5 完整内容）
/// 由 BranchHomePage 的「安全管理」卡片进入，携带当前项目与月份。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../photo_image.dart';
import 'branch_constants.dart';
import 'fire_hazard_form_page.dart';
import 'fire_hazard_detail_page.dart';
import 'fire_hazard_export.dart';
import 'fire_check_export.dart';
import 'pdf_preview_page.dart';
import 'branch_home_page.dart' show FireCheckFormPage;
import 'commercial_merchant_list_page.dart' show CommercialMerchantListPage;
import 'commercial_merchants.dart' show merchantTotal;
import 'compliance_scan_page.dart' show ComplianceScanTab;
class SafetyPage extends StatefulWidget {
  final String project;
  final String viewMonth;
  const SafetyPage({super.key, required this.project, required this.viewMonth});

  @override
  State<SafetyPage> createState() => _SafetyPageState();
}

class _SafetyPageState extends State<SafetyPage> with SingleTickerProviderStateMixin {
  final Set<String> _expanded = {};
  String _status = 'open'; // open / pending / rectified / closed / all
  int _innerTab = 0;   // 0=消防履职 1=隐患台账 2=标准拍照扫描
  /// 隐患台账多选导出：false=普通浏览，true=勾选工单批量导出
  bool _hazardSelMode = false;
  final Set<String> _hazardSelected = <String>{};
  bool _exporting = false;
  late TabController _innerTabController;
  late String _viewMonth;
  String get _project => widget.project;
  String _monthOf(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _viewMonth = widget.viewMonth;
    _innerTabController = TabController(length: 3, vsync: this)
      ..addListener(() {
        if (_innerTab != _innerTabController.index) setState(() => _innerTab = _innerTabController.index);
      });
  }

  @override
  void dispose() {
    _innerTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        title: const Text('安全管理'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          IconButton(tooltip: '复制履职报告', icon: const Icon(Icons.description_outlined), onPressed: () => _copyReport(store, now)),
        ],
        bottom: TabBar(
          controller: _innerTabController,
          indicatorColor: Colors.white,
          labelColor: const Color(0xFFFFB3AE),
          unselectedLabelColor: Colors.white38,
          isScrollable: true,
          tabs: const [
            Tab(text: '消防履职', icon: Icon(Icons.checklist, size: 16)),
            Tab(text: '隐患台账', icon: Icon(Icons.warning_amber, size: 16)),
            Tab(text: '标准拍照扫描', icon: Icon(Icons.document_scanner, size: 16)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _innerTabController,
        children: [
          _dutyTab(store, now),
          _hazardTab(store),
          ComplianceScanTab(project: _project),
        ],
      ),
      floatingActionButton: _innerTab == 1
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => FireHazardFormPage(project: _project),
              )),
              backgroundColor: const Color(0xFFD4302B),
              icon: const Icon(Icons.add),
              label: const Text('隐患派单'),
            )
          : null,
    );
  }

  Future<void> _copyReport(AppStore store, DateTime now) async {
    final month = _monthOf(now);
    final freq = fireActiveFreqs(now);
    final records = store.fireChecklist.where((r) => r.project == _project && r.month == month && r.done).toList();
    int total = 0;
    for (final cat in kFireCheckCategories) {
      for (final it in cat.items) {
        if (freq[it.freq] == true) total++;
      }
    }
    final done = records.length;
    final today = records.where((r) {
      final t = DateTime.tryParse(r.doneAt);
      return t != null && t.year == now.year && t.month == now.month && t.day == now.day;
    }).length;
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final sunday = monday.add(const Duration(days: 7));
    final week = records.where((r) {
      final t = DateTime.tryParse(r.doneAt);
      return t != null && !t.isBefore(monday) && t.isBefore(sunday);
    }).length;
    final score = total == 0 ? 0 : (done * 100 / total).round();
    final pending = total - done < 0 ? 0 : total - done;
    final open = store.fireHazards.where((h) => h.project == _project && h.isOpen).length;
    final text = [
      '消防履职报告',
      '单位：北京金海燕物业管理有限公司东坝分公司',
      '项目：${branchProjectName(_project)}',
      '周期：本月（$month）',
      '今日已办：$today 项',
      '本周累计：$week 项',
      '本月累计：$done 项',
      '待完成：$pending 项',
      '免责健康度：$score%',
      '未闭环隐患：$open 条',
      '以上事项均附现场照片与执行人、时间记录，隐患按「派单→整改→复核签字」闭环归档。',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('履职报告已复制，可粘贴上报')));
  }

  // ============ 消防履职 ============
  /// 月份选择器（纯按月：底部弹框 1-12 月列表 + 顶部年份可前后切换，支持历史年复盘）

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final cur = DateTime.tryParse(_viewMonth) ?? now;
    final picked = await showModalBottomSheet<List<dynamic>>(
      context: context,
      backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetCtx) {
        int selYear = cur.year;
        int selMonth = cur.month;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final isThisYear = selYear == now.year;
            final monthEnabled = (m) => !isThisYear || m <= now.month;
            return SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: Row(children: [
                    Expanded(child: const Text('选择月份', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
                    // 年份切换：◀ 2026 ▶（可翻到历史年）
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      GestureDetector(
                        onTap: selYear > 2000 ? () => setSheetState(() => selYear--) : null,
                        child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.chevron_left, size: 20, color: selYear > 2000 ? Colors.white : Colors.white12)),
                      ),
                      Text('$selYear 年', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: isThisYear ? const Color(0xFFF0AA2C) : Colors.white)),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: selYear < now.year ? () => setSheetState(() => selYear++) : null,
                        child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.chevron_right, size: 20, color: selYear < now.year ? Colors.white : Colors.white12)),
                      ),
                    ]),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => Navigator.pop(sheetCtx),
                      child: const Icon(Icons.close, size: 20, color: Colors.white38),
                    ),
                  ]),
                ),
                const Divider(height: 1, color: Colors.white12),
                SizedBox(
                  height: 220,
                  child: ListView(
                    padding: const EdgeInsets.all(10),
                    children: List.generate(12, (i) {
                      final m = i + 1;
                      final isSel = m == selMonth;
                      final enabled = monthEnabled(m);
                      final isNowMonth = isThisYear && m == now.month;
                      final label = isNowMonth ? '$m 月（本月）' : '$m 月';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: GestureDetector(
                          onTap: enabled ? () => setSheetState(() => selMonth = m) : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFFD4302B).withOpacity(0.22) : Colors.white.withOpacity(enabled ? 0.05 : 0.02),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: isSel ? const Color(0xFFD4302B) : Colors.white10),
                            ),
                            child: Row(children: [
                              Text(label, style: TextStyle(fontSize: 13, color: isSel ? const Color(0xFFFFB3AE) : (enabled ? Colors.white : Colors.white24), fontWeight: isSel ? FontWeight.w700 : FontWeight.w500)),
                              const Spacer(),
                              if (isNowMonth) const Text('本月', style: TextStyle(fontSize: 10.5, color: Color(0xFFF0AA2C)))
                              else if (!enabled) const Text('未开始', style: TextStyle(fontSize: 10.5, color: Colors.white24)),
                            ]),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(15, 6, 15, 14),
                  child: SizedBox(width: double.infinity, child: FilledButton(
                    onPressed: () => Navigator.pop(sheetCtx, [selYear, selMonth]),
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), minimumSize: const Size(double.infinity, 46)),
                    child: const Text('确定', style: TextStyle(fontSize: 14, color: Colors.white)),
                  )),
                ),
              ]),
            );
          },
        );
      },
    );
    if (picked == null) return;
    final y = picked[0] as int;
    final mo = picked[1] as int;
    setState(() => _viewMonth = '$y-${mo.toString().padLeft(2, '0')}');
  }

  /// 导出当前查看月份的消防履职台账（A-G 全部检查项，含现场照片）
  Future<void> _exportDutyMonth(AppStore store) async {
    final month = _viewMonth;
    if (_exporting) return;
    final recs = store.fireChecklist.where((r) =>
        r.project == _project && r.month == month && r.done).toList();
    if (recs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('该月暂无检查记录可导出')));
      return;
    }
    setState(() => _exporting = true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1D24),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(color: Color(0xFFD4302B)),
          const SizedBox(height: 14),
          Text('正在整理 $month 消防履职台账与照片…', style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
        ]),
      ),
    );
    try {
      final result = await exportFireChecksExcel(
        recs, project: _project, month: month, userName: store.userName,
      );
      if (context.mounted) Navigator.pop(context);
      if (!context.mounted) return;
      if (result.ok) {
        final tail = result.failedCount > 0 ? '，${result.failedCount} 张照片取回失败' : '';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          '已导出 $month · ${result.recordCount} 条（A-G 全类），嵌入 ${result.photoCount} 张照片$tail',
        )));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('导出失败')));
      }
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _dutyTab(AppStore store, DateTime now) {
    final month = _viewMonth;
    final viewDate = DateTime.tryParse(month) ?? now;
    final isHistory = month != _monthOf(now);
    // 历史月份：全部频次都显示（与小程序 rebuildViews 一致，方便按月复盘）
    final freq = isHistory
        ? {'monthly': true, 'yearly': true, 'onDetect': true, 'onEvent': true, 'onContract': true, 'weekly': true, 'holiday': true}
        : fireActiveFreqs(now);
    final records = store.fireChecklist.where((r) => r.project == _project && r.month == month).toList();
    final byCode = <String, FireCheckRecord>{};
    for (final r in records) if (r.done) byCode[r.code] = r;

    int total = 0, done = 0;
    for (final cat in kFireCheckCategories) {
      for (final it in cat.items) {
        if (freq[it.freq] != true) continue;
        total++;
        if (it.code == 'C4') {
          final d = store.fireChecklist.where((r) => r.project == _project && r.month == month && r.done && r.code.startsWith('patrol_C4_') && !r.code.contains('_flue_')).map((r) => r.code).toSet().length;
          if (merchantTotal > 0 && d >= merchantTotal) done++;
        } else if (byCode.containsKey('${cat.key}_${it.code}')) done++;
      }
    }

    /// 年度演练项本年度免填（与小程序 v2.9.91 同口径）：
    /// yearly 项同项目同年度任一月已完成 → 本年度其他月置灰免填；已完成当月不锁。
    bool yearlyLocked(FireCheckItem it, bool isDone) {
      if (it.freq != 'yearly' || isDone) return false;
      final thisYear = '${viewDate.year}-';
      return store.fireChecklist.any((r) =>
          r.project == _project &&
          r.done &&
          r.code.endsWith(it.code) &&
          _monthOf(DateTime.tryParse(r.doneAt) ?? now).startsWith(thisYear));
    }

    bool sameDay(String iso) {
      final t = DateTime.tryParse(iso);
      return t != null && t.year == viewDate.year && t.month == viewDate.month && t.day == viewDate.day;
    }
    bool sameWeek(String iso) {
      final t = DateTime.tryParse(iso);
      if (t == null) return false;
      final monday = DateTime(viewDate.year, viewDate.month, viewDate.day - (viewDate.weekday - 1));
      final sunday = monday.add(const Duration(days: 7));
      return !t.isBefore(monday) && t.isBefore(sunday);
    }
    bool sameMonth(String iso) {
      final t = DateTime.tryParse(iso);
      return t != null && t.year == viewDate.year && t.month == viewDate.month;
    }

    final today = records.where((r) => r.done && sameDay(r.doneAt)).length;
    final week = records.where((r) => r.done && sameWeek(r.doneAt)).length;
    final mon = records.where((r) => r.done && sameMonth(r.doneAt)).length;
    final pending = total - done < 0 ? 0 : total - done;
    final score = total == 0 ? 0 : (done * 100 / total).round();
    final openHazards = store.fireHazards.where((h) => h.project == _project && h.isOpen).length;

    final duty = <String>[];
    if (isHistory) {
      duty.add('复盘月份（$month）：全部频次项均展示，年度演练项按「本年度已完成」自动免填。');
    } else {
      if (freq['monthly'] == true) duty.add('月度消防设施设备普查（A 类逐点打勾）+ 合同/作业指导书台账核对（B 类）');
      if (freq['weekly'] == true) duty.add('周检：消防车通道 / 充电棚 / 电动车巡查（C、E 类）');
      if (freq['holiday'] == true) duty.add('节假日专项隐患大排查（A3）· 7 天内必做');
      duty.add('发现隐患 100% 立工单 → 限期整改 → 复核签字（见隐患台账）');
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        _brandCard(score, openHazards),
        const SizedBox(height: 10),
        Row(children: [
          _stat('今日已办', today, const Color(0xFFE85C5C)),
          const SizedBox(width: 7),
          _stat('本周累计', week, const Color(0xFFE8912C)),
          const SizedBox(width: 7),
          _stat('本月累计', mon, const Color(0xFFD9C13B)),
          const SizedBox(width: 7),
          _stat('待完成', pending, const Color(0xFF6FCF97)),
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.35))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.local_fire_department, size: 16, color: Color(0xFFF0AA2C)),
              SizedBox(width: 6),
              Text('今日消防重点', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFF0AA2C))),
            ]),
            const SizedBox(height: 9),
            ...duty.map((x) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('· ', style: TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)),
              Expanded(child: Text(x, style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFD9A0), height: 1.4))),
            ]))),
          ]),
        ),
        const SizedBox(height: 14),
        // 月份选择器（与小程序右上角 picker 同位置同交互）
        Row(children: [
          Expanded(child: Text(
            isHistory ? '消防打卡 · 历史动作' : '消防打卡 · 本月动作',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
          )),
          GestureDetector(
            onTap: () => _exportDutyMonth(store),
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.14), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF1FB573))),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.file_download_outlined, size: 14, color: Color(0xFF6EE0AC)),
                SizedBox(width: 4),
                Text('导出台账', style: TextStyle(fontSize: 11.5, color: Color(0xFF6EE0AC), fontWeight: FontWeight.w600)),
              ])),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _pickMonth,
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFD4302B))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.event_outlined, size: 14, color: Color(0xFFFFB3AE)),
                const SizedBox(width: 6),
                Text(month, style: const TextStyle(fontSize: 12, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w600)),
                const Icon(Icons.expand_more, size: 15, color: Color(0xFFFFB3AE)),
              ])),
          ),
        ]),
        if (isHistory) ...[
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: GestureDetector(
            onTap: () => setState(() => _viewMonth = _monthOf(now)),
            child: const Text('↩ 回到本月', style: TextStyle(fontSize: 11.5, color: Color(0xFFF0AA2C))),
          )),
        ],
        const SizedBox(height: 10),
        Text(isHistory ? '历史月（$month）复盘 · 应做 $total 项 · 已打卡 $done 项' : '本月（$month）应做 $total 项 · 已打卡 $done 项', style: const TextStyle(fontSize: 11, color: Colors.white54)),
        const SizedBox(height: 14),
        const Text('消防履职清单（点击打卡，须拍现场照）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 8),
        ...kFireCheckCategories.map((cat) => _categoryCard(cat, freq, byCode, store, yearlyLocked)),
      ],
    );
  }

  Widget _brandCard(int score, int openHazards) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFB32620), Color(0xFF7D1A17)]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(11)), child: const Center(child: Text('消防', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w700)))),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('消防履职台账', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 3),
              const Text('北京金海燕物业管理有限公司东坝分公司 · 6 项目', style: TextStyle(fontSize: 10.5, color: Color(0xFFFFD9D7))),
            ])),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('免责健康度 $score%', style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600))),
            Text('未闭环隐患 $openHazards 条', style: const TextStyle(fontSize: 11, color: Color(0xFFFFB3AE))),
          ]),
          const SizedBox(height: 7),
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: score / 100, backgroundColor: Colors.white24, color: const Color(0xFFF0AA2C), minHeight: 6)),
        ]),
      );

  Widget _stat(String label, int value, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withOpacity(0.3))),
          child: Column(children: [
            Text('$value', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c)),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(fontSize: 10, color: Colors.white54)),
          ]),
        ),
      );

  Widget _categoryCard(FireCheckCategory cat, Map<String, bool> freq, Map<String, FireCheckRecord> byCode, AppStore store, bool Function(FireCheckItem, bool) yearlyLocked) {
    final items = cat.items.where((i) => freq[i.freq] == true).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final done = items.where((i) {
      if (i.code == 'C4') {
        final d = store.fireChecklist.where((r) => r.project == _project && r.month == _viewMonth && r.done && r.code.startsWith('patrol_C4_') && !r.code.contains('_flue_')).map((r) => r.code).toSet().length;
        return merchantTotal > 0 && d >= merchantTotal;
      }
      return byCode.containsKey('${cat.key}_${i.code}');
    }).length;
    final open = _expanded.contains(cat.key);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
      child: Column(children: [
        GestureDetector(
          onTap: () => setState(() => open ? _expanded.remove(cat.key) : _expanded.add(cat.key)),
          child: Padding(padding: const EdgeInsets.all(13), child: Row(children: [
            Text(cat.icon, style: const TextStyle(fontSize: 19)),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(cat.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 3),
              Text(cat.desc, style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.16), borderRadius: BorderRadius.circular(8)), child: Text('$done/${items.length}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF6EE0AC)))),
            if (items.any((i) => hasOpenHazardForCheck(store.fireHazards, _project, cat.key, i.code))) ...[
              const SizedBox(width: 5),
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), decoration: BoxDecoration(color: const Color(0xFFE85C5C).withOpacity(0.16), borderRadius: BorderRadius.circular(8)), child: const Text('隐患未闭环', style: TextStyle(fontSize: 9.5, color: Color(0xFFFF8A80)))),
            ],
            const SizedBox(width: 5),
            Icon(open ? Icons.expand_less : Icons.expand_more, size: 17, color: Colors.white38),
          ])),
        ),
        if (open) ...items.map((it) => _itemRow(cat, it, byCode['${cat.key}_${it.code}'], store, yearlyLocked)),
      ]),
    );
  }

  Widget _itemRow(FireCheckCategory cat, FireCheckItem it, FireCheckRecord? rec, AppStore store, bool Function(FireCheckItem, bool) yearlyLocked) {
    // C4 商业消防检查：改为逐户检查，按本月已查商户数显示进度，点进商户名录页
    final isC4 = it.code == 'C4';
    final c4Done = isC4 ? store.fireChecklist.where((r) => r.project == _project && r.month == _viewMonth && r.done && r.code.startsWith('patrol_C4_') && !r.code.contains('_flue_')).map((r) => r.code).toSet().length : 0;
    final c4Total = merchantTotal;
    final isDone = isC4 ? (c4Total > 0 && c4Done >= c4Total) : rec != null;
    final locked = isC4 ? false : yearlyLocked(it, isDone);
    // 有未闭环隐患工单 → 即便已打卡也不能显示绿色✓，工单闭环后才恢复完成态
    // C4 按户存 code=patrol_C4_<房间号>，隐患也按户派单，这里按前缀归集
    final openHazards = isC4
        ? store.fireHazards.where((h) => h.project == _project && h.isOpen && h.sourceCode.startsWith('patrol_C4_')).toList()
        : store.fireHazards.where((h) => hasOpenHazardForCheck([h], _project, cat.key, it.code)).toList();
    final hasOpen = openHazards.isNotEmpty;
    final warn = const Color(0xFFE85C5C);
    final warnText = const Color(0xFFFF8A80);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      decoration: BoxDecoration(
        color: Color(0xFF101218).withOpacity(locked ? 0.5 : 1.0),
        borderRadius: BorderRadius.circular(10),
        border: hasOpen ? Border.all(color: warn.withOpacity(0.55)) : null,
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        leading: Container(width: 26, height: 26, decoration: BoxDecoration(
          color: hasOpen ? warn.withOpacity(0.18) : (isDone ? const Color(0xFF1FB573).withOpacity(0.18) : Colors.white10),
          borderRadius: BorderRadius.circular(8)),
          child: Center(child: hasOpen
              ? Icon(Icons.report_problem_outlined, size: 15, color: warnText)
              : (isDone ? const Icon(Icons.check, size: 15, color: Color(0xFF6EE0AC))
                  : (locked ? const Icon(Icons.lock_outline, size: 13, color: Color(0xFFF0AA2C))
                      : Text(fireFreqText(it.freq), style: const TextStyle(fontSize: 10, color: Colors.white54)))))),
        title: Text(isC4 ? 'C4 · 商业消防安全检查（逐户）' : (it.code + ' · ' + it.label), style: TextStyle(
          fontSize: 11.5,
          color: hasOpen ? Colors.white : (isDone ? Colors.white70 : (locked ? Colors.white38 : Colors.white)),
          fontWeight: hasOpen ? FontWeight.w600 : (isDone ? FontWeight.w400 : FontWeight.w500),
        )),
        subtitle: Text(
          isC4
              ? (c4Total == 0 ? '本月暂无商户名录，点此添加商户检查' : '本月已查 $c4Done / $c4Total 家 · 点此逐户检查')
              : (hasOpen
                  ? '⚠ 隐患未闭环 ${openHazards.length} 条 · ${isDone && rec != null ? '完成于 ${_fmtIso(rec.doneAt)}' : '待处理'}'
                  : (isDone && rec != null ? '完成于 ${_fmtIso(rec.doneAt)} · ${rec.byName}${rec.area.isNotEmpty ? ' · ${rec.area}' : ''}'
                      : (locked ? '🔒 本年度已完成，本月无需再填' : it.work))),
          style: TextStyle(fontSize: 10, color: hasOpen ? warnText : (locked ? const Color(0xFFF0AA2C) : Colors.white38)),
          maxLines: 1, overflow: TextOverflow.ellipsis,
        ),
        trailing: hasOpen
            ? Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: warn.withOpacity(0.16), borderRadius: BorderRadius.circular(8)), child: Text('隐患${openHazards.length}', style: TextStyle(fontSize: 9.5, color: warnText)))
            : (locked
                ? const Icon(Icons.lock_outline, size: 15, color: Color(0xFFF0AA2C))
                : (isDone ? const Icon(Icons.chevron_right, size: 16, color: Colors.white30) : const Icon(Icons.add_circle_outline, size: 18, color: Color(0xFFF0AA2C)))),
        onTap: () {
          // C4 商业消防检查 → 商户名录页（逐户检查 + 烟道周期）
          if (isC4) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => CommercialMerchantListPage(project: _project, month: _viewMonth)));
            return;
          }
          if (hasOpen || isDone) {
            _showCheckDetail(rec, it, cat, openHazards: openHazards);
          } else if (locked) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('本年度已完成，本月无需再填')));
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => FireCheckFormPage(project: _project, month: _monthOf(DateTime.now()), cat: cat, item: it)));
          }
        },
        onLongPress: (!isC4 && (isDone || hasOpen)) ? () => _showCheckDetail(rec, it, cat, openHazards: openHazards) : null,
      ),
    );
  }

  String _fmtIso(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso;
    return '${t.month}月${t.day}日 ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  void _showCheckDetail(FireCheckRecord? rec, FireCheckItem it, FireCheckCategory cat, {List<FireHazard> openHazards = const []}) {
    final store = context.read<AppStore>();
    showModalBottomSheet(
      context: context, backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${cat.name} · ${it.code}', style: const TextStyle(fontSize: 12, color: Color(0xFFF0AA2C))),
        const SizedBox(height: 5),
        Text(it.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 12),
        if (openHazards.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: const Color(0xFFFF8A80).withOpacity(0.10), borderRadius: BorderRadius.circular(11), border: Border.all(color: const Color(0xFFFF8A80).withOpacity(0.55))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('⚠ 隐患未闭环，处理完结前本项不算完成', style: TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w600)),
              const SizedBox(height: 9),
              ...openHazards.map((h) => Padding(padding: const EdgeInsets.only(bottom: 7), child: GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => FireHazardDetailPage(id: h.id)));
                },
                child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.report_problem_outlined, size: 14, color: Color(0xFFFF8A80)),
                      const SizedBox(width: 6),
                      Expanded(child: Text('${h.no} · ${kHazardStatusLabel[h.status] ?? h.status}', style: const TextStyle(fontSize: 11, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w600))),
                      const Icon(Icons.chevron_right, size: 15, color: Colors.white38),
                    ]),
                    const SizedBox(height: 5),
                    Text(h.desc, style: const TextStyle(fontSize: 10.5, color: Colors.white70), maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text('责任人 ${h.assigneeName} · 期限 ${h.deadline}', style: const TextStyle(fontSize: 10, color: Colors.white38)),
                  ]),
                ),
              ))),
            ]),
          ),
          const SizedBox(height: 14),
        ],
        if (rec != null) ...[
          _info('工作内容', it.work),
          _info('完成时间', _fmtIso(rec.doneAt)),
          _info('执行人', rec.byName.isEmpty ? store.userName(rec.byId) : rec.byName),
          if (rec.area.isNotEmpty) _info('检查部位', rec.area),
          // C4 商业消防检查：把 4 项结论逐条列清楚（水印照片仍在下方现场照片区）
          if (it.code == 'C4' && rec.note.isNotEmpty) ...[
            const Text('4 项检查结论', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 7),
            ...rec.note.replaceFirst('【商业消防安全检查·4项】', '').split('；').where((s) => s.trim().isNotEmpty).map((line) => Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(line.contains('异常') ? Icons.error_outline : Icons.check_circle_outline,
                    size: 14, color: line.contains('异常') ? const Color(0xFFFF8A80) : const Color(0xFF6EE0AC)),
                const SizedBox(width: 6),
                Expanded(child: Text(line, style: TextStyle(fontSize: 11.5, color: line.contains('异常') ? const Color(0xFFFFB3AE) : Colors.white, height: 1.4))),
              ]),
            )),
            const SizedBox(height: 6),
          ] else if (rec.note.isNotEmpty)
            _info('备注', rec.note),
          if (rec.hasIssue) _info('发现问题', rec.issueDesc),
          const SizedBox(height: 10),
          if (rec.photos.isNotEmpty) ...[
            const Text('现场照片（留痕）', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: rec.photos.map((p) => GestureDetector(
              onTap: () => previewPhoto(context, p),
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoImage(p, width: 84, height: 84)),
            )).toList()),
          ] else if (!(it.code == 'D1' || it.code == 'D3'))
            const Text('⚠️ 历史打卡无照片，建议管理员撤销后补证据', style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C))),
          if (rec.pdfs.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('PDF 附件资料（点击在线预览 / 下载）', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 8),
            ...List.generate(rec.pdfs.length, (i) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => PdfPreviewPage(ref: rec.pdfs[i], name: i < rec.pdfNames.length ? rec.pdfNames[i] : '附件 ${i + 1}.pdf'),
                )),
                child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
                  child: Row(children: [
                    const Icon(Icons.picture_as_pdf, size: 15, color: Color(0xFFE85C5C)),
                    const SizedBox(width: 7),
                    Expanded(child: Text(i < rec.pdfNames.length ? rec.pdfNames[i] : '附件 ${i + 1}.pdf', style: const TextStyle(fontSize: 11.5, color: Colors.white), overflow: TextOverflow.ellipsis)),
                    const Icon(Icons.visibility, size: 14, color: Colors.white38),
                  ])),
              ),
            )),
          ],
          const SizedBox(height: 16),
          if (store.me.isSuperAdmin)
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: () async {
                final ok = await store.revokeFireCheck(rec.id);
                if (context.mounted) Navigator.pop(context);
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
                  ok ? '已撤销打卡，可重新提交证据' : '仅超级管理员可撤销检查记录',
                )));
              },
              icon: const Icon(Icons.undo, size: 16), label: const Text('撤销此次打卡（仅超管）'),
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE85C5C), side: const BorderSide(color: Color(0xFFE85C5C))),
            )),
        ] else
          const Text('本月尚未打卡（仅展示已派隐患工单）', style: TextStyle(fontSize: 11.5, color: Colors.white38)),
      ]))),
    );
  }

  Widget _info(String k, String v) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 70, child: Text(k, style: const TextStyle(fontSize: 11, color: Colors.white54))),
        Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 11.5, color: Colors.white, height: 1.4))),
      ]));

  // ============ 隐患台账 ============
  /// 当前筛选下的隐患行（全选范围 = 当前可见，不跨状态）
  List<FireHazard> _hazardRows(AppStore store) {
    var list = store.fireHazards.where((h) => _status == 'all' || (_status == 'open' ? h.isOpen : h.status == _status)).toList();
    list.sort((a, b) => b.foundAt.compareTo(a.foundAt));
    return list;
  }

  /// 导出选中隐患（含照片），带进度遮罩
  Future<void> _exportHazards(AppStore store, List<FireHazard> picked) async {
    if (picked.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        backgroundColor: Color(0xFF1A1D24),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: Color(0xFFD4302B)),
          SizedBox(height: 14),
          Text('正在整理隐患与照片…', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
        ]),
      ),
    );
    try {
      final result = await exportFireHazardsExcel(picked, userName: store.userName);
      if (context.mounted) Navigator.pop(context);
      if (!context.mounted) return;
      if (result.ok) {
        final tail = result.failedCount > 0 ? '，${result.failedCount} 张取回失败' : '';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          '已导出 ${result.recordCount} 条，嵌入 ${result.photoCount} 张照片$tail',
        )));
        setState(() { _hazardSelMode = false; _hazardSelected.clear(); });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('导出失败')));
      }
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// 批量删除选中隐患：仅管理员调用，二次确认，逐条墓碑同步
  Future<void> _confirmDeleteHazards(AppStore store) async {
    if (_hazardSelected.isEmpty) return;
    final n = _hazardSelected.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1D24),
        title: const Text('删除选中隐患', style: TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text('确定删除选中的 $n 条隐患吗？\n删除后不可恢复，仅系统管理员可操作。', style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消', style: TextStyle(color: Colors.white70))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ids = List<String>.from(_hazardSelected);
    setState(() { _hazardSelected.clear(); _hazardSelMode = false; });
    int okN = 0;
    for (final id in ids) {
      try { await store.deleteFireHazard(id); okN++; } catch (_) {}
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okN == n ? '已删除 $n 条隐患' : '已删除 $okN 条，${n - okN} 条云端同步失败请重试')));
  }

  /// 隐患台账多选操作条：退出 / 全选 / 已选 N / 导出选中 / 删除选中(管理员)
  Widget _hazardSelBar(List<FireHazard> rows) {
    final c = const Color(0xFFD4302B);
    final allSelected = rows.isNotEmpty && rows.every((h) => _hazardSelected.contains(h.id));
    return Container(
      color: const Color(0xFF14161B),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        GestureDetector(
          onTap: () => setState(() {
            _hazardSelMode = !_hazardSelMode;
            if (!_hazardSelMode) _hazardSelected.clear();
          }),
          child: Row(children: [
            Container(width: 16, height: 16, decoration: BoxDecoration(
              color: _hazardSelMode ? c : Colors.white10, borderRadius: BorderRadius.circular(4), border: Border.all(color: c)),
              child: _hazardSelMode ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
            const SizedBox(width: 6),
            Text(_hazardSelMode ? '退出多选' : '多选导出', style: TextStyle(fontSize: 11.5, color: _hazardSelMode ? c : Colors.white70)),
          ]),
        ),
        const Spacer(),
        if (_hazardSelMode) ...[
          GestureDetector(
            onTap: () => setState(() {
              if (allSelected) {
                _hazardSelected.removeWhere((id) => rows.any((h) => h.id == id));
              } else {
                for (final h in rows) { _hazardSelected.add(h.id); }
              }
            }),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 16, height: 16, decoration: BoxDecoration(
                color: allSelected ? c : Colors.white10, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.white30)),
                child: allSelected ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
              const SizedBox(width: 5),
              Text(allSelected ? '取消全选' : '全选', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
            ]),
          ),
          const SizedBox(width: 8),
          Text('已选 ${_hazardSelected.length}', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: _hazardSelected.isEmpty || _exporting ? null : () {
              final picked = context.read<AppStore>().fireHazards
                  .where((h) => _hazardSelected.contains(h.id)).toList();
              _exportHazards(context.read<AppStore>(), picked);
            },
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: _hazardSelected.isEmpty || _exporting ? Colors.white12 : c, borderRadius: BorderRadius.circular(14)),
              child: Text('导出 ${_hazardSelected.length} 条', style: TextStyle(fontSize: 11.5,
                color: _hazardSelected.isEmpty || _exporting ? Colors.white38 : Colors.white, fontWeight: FontWeight.w600))),
          ),
          // 删除选中：仅系统管理员可见，二次确认后墓碑同步删除
          if (context.read<AppStore>().me.isAdmin) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _hazardSelected.isEmpty ? null : () => _confirmDeleteHazards(context.read<AppStore>()),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(color: _hazardSelected.isEmpty ? Colors.white12 : const Color(0xFFFF8A80).withOpacity(0.16), borderRadius: BorderRadius.circular(14), border: Border.all(color: _hazardSelected.isEmpty ? Colors.white12 : const Color(0xFFFF8A80).withOpacity(0.7))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.delete_outline, size: 14, color: _hazardSelected.isEmpty ? Colors.white38 : const Color(0xFFFF8A80)),
                  const SizedBox(width: 4),
                  Text('删除 ${_hazardSelected.length}', style: TextStyle(fontSize: 11.5, color: _hazardSelected.isEmpty ? Colors.white38 : const Color(0xFFFF8A80), fontWeight: FontWeight.w600)),
                ])),
            ),
          ],
        ] else
          Text('点「多选导出」勾选隐患', style: TextStyle(fontSize: 10.5, color: Colors.white38)),
      ]),
    );
  }

  Widget _hazardTab(AppStore store) {
    final rows = _hazardRows(store);
    final openCount = store.fireHazards.where((h) => h.project == _project && h.isOpen).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
      children: [
        const SizedBox(height: 12),
        Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.3))), child: Row(children: [
          const Icon(Icons.report_problem_outlined, color: Color(0xFFE85C5C), size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('消防隐患台账 · 派单闭环', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white))),
          Text('$openCount 条未闭环', style: const TextStyle(fontSize: 11, color: Color(0xFFFFB3AE))),
        ])),
        const SizedBox(height: 10),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          _chip('未闭环', 'open'), _chip('待整改', hsPending), _chip('待复核', hsRectified), _chip('已闭环', hsClosed), _chip('全部', 'all'),
        ])),
        const SizedBox(height: 10),
        _hazardSelBar(rows),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 70), child: Center(child: Text('暂无隐患记录，点右下角「隐患派单」登记', style: TextStyle(fontSize: 12, color: Colors.white38))))
        else
          ...rows.map((h) => _hazardTile(h)),
      ],
    );
  }

  Widget _chip(String label, String val) => GestureDetector(
        onTap: () => setState(() {
          _status = val;
          if (_hazardSelMode) _hazardSelected.clear(); // 切状态清空勾选，防跨状态误导出
        }),
        child: Container(margin: const EdgeInsets.only(right: 7), padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(color: _status == val ? const Color(0xFFD4302B).withOpacity(0.2) : Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(16), border: Border.all(color: _status == val ? const Color(0xFFD4302B) : Colors.white12)),
          child: Text(label, style: TextStyle(fontSize: 11, color: _status == val ? const Color(0xFFFFB3AE) : Colors.white54))),
      );

  Widget _hazardTile(FireHazard h) {
    final stColor = h.status == hsClosed ? const Color(0xFF1FB573) : (h.status == hsRectified ? const Color(0xFFE8912C) : const Color(0xFFE85C5C));
    final riskColor = h.risk == 'high' ? const Color(0xFFE85C5C) : (h.risk == 'mid' ? const Color(0xFFE8912C) : const Color(0xFF6FCF97));
    final checked = _hazardSelected.contains(h.id);
    return GestureDetector(
      onTap: () {
        if (_hazardSelMode) {
          setState(() => checked ? _hazardSelected.remove(h.id) : _hazardSelected.add(h.id));
        } else {
          Navigator.push(context, MaterialPageRoute(builder: (_) => FireHazardDetailPage(id: h.id)));
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: checked ? const Color(0xFFD4302B).withOpacity(0.10) : const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: checked ? const Color(0xFFD4302B) : (h.isOverdue ? const Color(0xFFE85C5C).withOpacity(0.6) : Colors.white10)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (_hazardSelMode) ...[
              Container(width: 18, height: 18, decoration: BoxDecoration(
                color: checked ? const Color(0xFFD4302B) : Colors.white10, borderRadius: BorderRadius.circular(5),
                border: Border.all(color: checked ? const Color(0xFFD4302B) : Colors.white30)),
                child: checked ? const Center(child: Icon(Icons.check, size: 12, color: Colors.white)) : null),
              const SizedBox(width: 7),
            ],
            Text(h.no, style: const TextStyle(fontSize: 11, color: Colors.white38)),
            const SizedBox(width: 7),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: riskColor.withOpacity(0.16), borderRadius: BorderRadius.circular(6)), child: Text(hazardRiskLabel(h.risk), style: TextStyle(fontSize: 9.5, color: riskColor))),
            const Spacer(),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: stColor.withOpacity(0.16), borderRadius: BorderRadius.circular(6)), child: Text(kHazardStatusLabel[h.status] ?? h.status, style: TextStyle(fontSize: 10, color: stColor))),
          ]),
          const SizedBox(height: 8),
          Text(h.desc, style: const TextStyle(fontSize: 12.5, color: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 7),
          Row(children: [
            Icon(Icons.place_outlined, size: 12, color: Colors.white38),
            const SizedBox(width: 4),
            Expanded(child: Text('${branchProjectName(h.project)} · ${h.part}${h.location.isNotEmpty ? ' · ${h.location}' : ''}', style: const TextStyle(fontSize: 10.5, color: Colors.white54), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 5),
          Row(children: [
            Text('${_fmtIso(h.foundAt)} · ${h.foundByName}', style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
            const Spacer(),
            if (h.isOverdue) const Text('已逾期', style: TextStyle(fontSize: 10.5, color: Color(0xFFE85C5C), fontWeight: FontWeight.w700)) else Text('限期 ${h.deadline}', style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
          ]),
        ]),
      ),
    );
  }

}
