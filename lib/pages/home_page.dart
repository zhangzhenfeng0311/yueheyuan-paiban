/// 任务台首页：四入口 + 角标 + 最近任务 + 底部导航

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import 'task_create_page.dart';
import 'task_list_page.dart';
import 'task_detail_page.dart';
import 'mine_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  final _pages = const [
    _HomeBody(), TaskListPage(), TaskCreatePage(), MinePage(),
  ];

  @override
  void initState() {
    super.initState();
    tabSwitcher.addListener(_onTabSignal);
  }

  void _onTabSignal() {
    if (mounted) setState(() => _tab = tabSwitcher.value);
  }

  @override
  void dispose() {
    tabSwitcher.removeListener(_onTabSignal);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: _pages.map((p) => _withStore(p)).toList()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: const Color(0xFF0D0F15),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: '任务台'),
          NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: '任务'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: '派单'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '我的'),
        ],
      ),
    );
  }

  // 每个 tab 页都挂一个 Consumer 以便拿到 store；实际页面内部自行 watch
  Widget _withStore(Widget child) => child;
}

class _HomeBody extends StatelessWidget {
  const _HomeBody();
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final acting = store.tasks.where((t) => t.status == stActing || t.status == stRejected).length;
    final submitted = store.tasks.where((t) => t.status == stSubmitted).length;
    final toMe = store.tasks.where((t) => t.assigneeId == me.id && (t.status == stActing || t.status == stRejected)).length;
    final closed = store.tasks.where((t) => t.status == stClosed).length;
    final recent = [...store.tasks]..sort((a, b) => b.created.compareTo(a.created));

    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF7D1A17), Color(0xFFB32620), Color(0xFF8A1F1B)]),
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(24), bottomRight: Radius.circular(24)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Expanded(child: Text('悦和园社区物业日常巡查派单系统', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white30)), child: const Text('切换模块', style: TextStyle(fontSize: 10.5, color: Colors.white))),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  const Text('发现 · 派单 · 执行 · 复查 · 留痕', style: TextStyle(fontSize: 12, color: Colors.white70)),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisExtent: 92, crossAxisSpacing: 10, mainAxisSpacing: 10),
              delegate: SliverChildListDelegate([
                _Entry(num: acting, label: '待派 / 待执行', color: const Color(0xFFE8912C), onTap: () => _goList(context, 'acting')),
                _Entry(num: submitted, label: '待我复查', color: const Color(0xFF8F6CF2), onTap: () => _goList(context, 'submitted')),
                _Entry(num: toMe, label: '派给我的', color: const Color(0xFF5AA9F0), onTap: () => _goList(context, 'toMe')),
                _Entry(num: closed, label: '已闭环', color: const Color(0xFF1FB573), onTap: () => _goList(context, 'closed')),
              ]),
            ),
          ),
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(16, 20, 16, 8), child: Text('最近任务', style: TextStyle(fontSize: 14, color: Colors.white70)))),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: recent.isEmpty
                ? const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: Text('还没有任务，去「派单」建第一单', style: TextStyle(color: Colors.white38)))))
                : SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (c, i) => TaskCard(task: recent[i], onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailPage(taskId: recent[i].id)))),
                      childCount: recent.length > 6 ? 6 : recent.length,
                    ),
                  ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  void _goList(BuildContext context, String filter) {
    // 通过全局信号切到任务 tab 并带筛选
    tabFilter.value = filter;
    tabSwitcher.value = 1;
  }
}

/// 全局 tab 切换信号 + 筛选信号（首页入口跳任务 tab）
final ValueNotifier<int> tabSwitcher = ValueNotifier<int>(0);
final ValueNotifier<String> tabFilter = ValueNotifier<String>('all');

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

/// 通用工单卡片
class TaskCard extends StatelessWidget {
  final Task task; final VoidCallback onTap;
  const TaskCard({super.key, required this.task, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final st = kStatus[task.status] ?? kStatus[stActing]!;
    final store = context.read<AppStore>();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(task.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.4))),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Color(st.color).withOpacity(0.16), borderRadius: BorderRadius.circular(8)), child: Text(st.label, style: TextStyle(fontSize: 10, color: Color(st.color)))),
          ]),
          const SizedBox(height: 9),
          Row(children: [
            Icon(Icons.place_outlined, size: 12, color: Colors.white38),
            const SizedBox(width: 3),
            Text('${task.building}${task.unit != '不属单元' ? task.unit : ''}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
            const SizedBox(width: 12),
            Icon(Icons.person_outline, size: 12, color: Colors.white38),
            const SizedBox(width: 3),
            Text(store.userName(task.assigneeId), style: const TextStyle(fontSize: 11, color: Colors.white38)),
            const SizedBox(width: 12),
            Icon(Icons.schedule, size: 12, color: Colors.white38),
            const SizedBox(width: 3),
            Text(task.deadline, style: const TextStyle(fontSize: 11, color: Colors.white38)),
          ]),
        ]),
      ),
    );
  }
}
