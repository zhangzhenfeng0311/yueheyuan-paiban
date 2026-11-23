/// 物业内部派单系统 · 模块壳 + 任务台
/// 照金海燕物业东坝分公司悦和园项目纸质派工单流程：
/// 客服开单 → 接单人接单 → 到现场 → 完工 → 开单人验收

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../pages/module_gate_page.dart';
import '../pages/admin_page.dart';
import 'internal_list_page.dart';
import 'internal_create_page.dart';
import 'internal_detail_page.dart';

class InternalHomePage extends StatefulWidget {
  const InternalHomePage({super.key});
  @override
  State<InternalHomePage> createState() => _InternalHomePageState();
}

class _InternalHomePageState extends State<InternalHomePage> {
  int _tab = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      const _InternalHomeBody(),
      const InternalListPage(),
      const InternalCreatePage(),
      const _InternalMine(),
    ];
    internalTabSwitcher.addListener(_onTab);
  }

  void _onTab() {
    if (mounted) setState(() => _tab = internalTabSwitcher.value);
  }

  @override
  void dispose() {
    internalTabSwitcher.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: const Color(0xFF0D0F15),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: '工作台'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: '派工单'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: '开单'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '我的'),
        ],
      ),
    );
  }
}

final ValueNotifier<int> internalTabSwitcher = ValueNotifier<int>(0);
final ValueNotifier<String> internalTabFilter = ValueNotifier<String>('all');

class _InternalHomeBody extends StatelessWidget {
  const _InternalHomeBody();
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final all = store.workOrders;
    final pending = all.where((o) => o.status == woPending).length;
    final processing = all.where((o) => o.status == woAccepted || o.status == woArrived).length;
    final done = all.where((o) => o.status == woDone).length;
    final closed = all.where((o) => o.status == woClosed).length;
    final recent = [...all]..sort((a, b) => b.reportTime.compareTo(a.reportTime));

    return SafeArea(
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFF1B4E86), Color(0xFF3D8BF2), Color(0xFF1B4E86)]),
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(24), bottomRight: Radius.circular(24)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('物业内部派单系统', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white))),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white30)), child: const Text('切换模块', style: TextStyle(fontSize: 10.5, color: Colors.white))),
                ),
              ]),
              const SizedBox(height: 4),
              const Text('客服开单 · 接单 · 到场 · 完工 · 验收留痕', style: TextStyle(fontSize: 12, color: Colors.white70)),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisExtent: 92, crossAxisSpacing: 10, mainAxisSpacing: 10),
            delegate: SliverChildListDelegate([
              _Entry(num: pending, label: '待接单', color: const Color(0xFFE8912C), onTap: () => _goList('woPending')),
              _Entry(num: processing, label: '处理中', color: const Color(0xFF5AA9F0), onTap: () => _goList('processing')),
              _Entry(num: done, label: '待验收', color: const Color(0xFFF0AA2C), onTap: () => _goList('woDone')),
              _Entry(num: closed, label: '已验收', color: const Color(0xFF1FB573), onTap: () => _goList('woClosed')),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(16, 20, 16, 8), child: Text('最近派工单', style: TextStyle(fontSize: 14, color: Colors.white70)))),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: recent.isEmpty
              ? const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: Text('还没有派工单，去「开单」建第一单', style: TextStyle(color: Colors.white38)))))
              : SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (c, i) => WorkOrderCard(
                      order: recent[i],
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InternalDetailPage(orderId: recent[i].id))),
                    ),
                    childCount: recent.length > 6 ? 6 : recent.length,
                  ),
                ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ]),
    );
  }

  void _goList(String filter) {
    internalTabFilter.value = filter;
    internalTabSwitcher.value = 1;
  }
}

class _Entry extends StatelessWidget {
  final int num; final String label; final Color color; final VoidCallback onTap;
  const _Entry({required this.num, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$num', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ]),
      ),
    );
  }
}

/// 派工单卡片（列表页复用）
class WorkOrderCard extends StatelessWidget {
  final WorkOrder order;
  final VoidCallback onTap;
  const WorkOrderCard({super.key, required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final st = kWoStatus[order.status] ?? kWoStatus[woPending]!;
    final store = context.read<AppStore>();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${order.serial} · ${order.room}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.4)),
              const SizedBox(height: 3),
              Text(order.content, style: const TextStyle(fontSize: 11.5, color: Colors.white54), maxLines: 2, overflow: TextOverflow.ellipsis),
            ])),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Color(st.color).withOpacity(0.16), borderRadius: BorderRadius.circular(8)), child: Text(st.label, style: TextStyle(fontSize: 10, color: Color(st.color)))),
          ]),
          const SizedBox(height: 9),
          Row(children: [
            Icon(Icons.person_outline, size: 12, color: Colors.white38),
            const SizedBox(width: 3),
            Text('接 ${store.userName(order.assigneeId)}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
            const SizedBox(width: 12),
            Icon(Icons.meeting_room_outlined, size: 12, color: Colors.white38),
            const SizedBox(width: 3),
            Text('开 ${store.userName(order.creatorId)}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
            const Spacer(),
            Text(order.reportTime.length > 10 ? order.reportTime.substring(5, 16) : order.reportTime, style: const TextStyle(fontSize: 11, color: Colors.white38)),
          ]),
        ]),
      ),
    );
  }
}

/// 内部模块「我的」：账号权限入口 + 返回模块选择
class _InternalMine extends StatelessWidget {
  const _InternalMine();
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final mineCount = store.workOrders.where((o) => o.assigneeId == me.id).length;
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(colors: [Color(0xFF3D8BF2), Color(0xFF1B4E86)])), child: const Icon(Icons.person, color: Colors.white, size: 24)),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(me.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text('${deptLabel(me.dept)} · ${me.isAdmin ? '系统管理员（最高权限）' : '执行人'}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
          ]),
        ])),
        const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF3D8BF2).withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF3D8BF2).withOpacity(0.3))), child: const Text('内部派单流程：客服开单 → 接单人接单 → 到现场 → 填完成情况和费用 → 开单人验收闭环。纸质单上的字段全部保留。', style: TextStyle(fontSize: 12, color: Color(0xFFA9CCFF)))),
        const SizedBox(height: 16),
        const Text('账号与权限', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        if (store.isAdmin) ...[
          FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPage())), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)), child: const Text('系统管理（审核 / 删人 / 授权 / 删单）')),
          const SizedBox(height: 10),
        ],
        FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountEntryPage())), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3D8BF2)), child: const Text('注册 / 切换身份')),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.apps_outlined, size: 18), label: const Text('返回模块选择（切换系统）'), style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white)),
        const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Column(children: [
          _kv('派工单总数', '${store.workOrders.length}'),
          _kv('派给我的', '$mineCount'),
          _kv('已验收', '${store.workOrders.where((o) => o.status == woClosed).length}'),
          _kv('注册人数', '${store.users.length}'),
        ])),
        const SizedBox(height: 24),
      ]),
    );
  }
  Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k, style: const TextStyle(fontSize: 12.5, color: Colors.white54)), Text(v, style: const TextStyle(fontSize: 12.5))]));
}
