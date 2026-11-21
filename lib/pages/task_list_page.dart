/// 任务列表页：状态筛选 + 卡片 + Excel 导出

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../export_excel.dart';
import '../models.dart';
import 'task_detail_page.dart';
import 'home_page.dart';

class TaskListPage extends StatefulWidget {
  const TaskListPage({super.key});
  @override
  State<TaskListPage> createState() => _TaskListPageState();
}

class _TaskListPageState extends State<TaskListPage> {
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _filter = tabFilter.value;
    tabFilter.addListener(_onFilterSignal);
  }

  void _onFilterSignal() {
    if (mounted) setState(() => _filter = tabFilter.value);
  }

  @override
  void dispose() {
    tabFilter.removeListener(_onFilterSignal);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final filters = [
      ('all', '全部'), ('acting', '待执行'), ('submitted', '待复查'),
      ('mine', '我发起的'), ('closed', '已闭环'), ('toMe', '派给我的'),
    ];

    final list = store.tasks.where((t) {
      switch (_filter) {
        case 'acting': return t.status == stActing || t.status == stRejected;
        case 'submitted': return t.status == stSubmitted;
        case 'closed': return t.status == stClosed;
        case 'mine': return t.creatorId == me.id || me.role == 'manager';
        case 'toMe': return t.assigneeId == me.id;
        default: return true;
      }
    }).toList()..sort((a, b) => b.created.compareTo(a.created));

    return Scaffold(
      appBar: AppBar(title: const Text('任务列表')),
      body: Column(children: [
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (c, i) {
              final f = filters[i];
              final on = _filter == f.$1;
              return ChoiceChip(
                label: Text(f.$2),
                selected: on,
                onSelected: (_) => setState(() => _filter = f.$1),
                selectedColor: const Color(0xFFD4302B).withOpacity(0.3),
                side: BorderSide(color: on ? const Color(0xFFD4302B) : Colors.white12),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: OutlinedButton.icon(
            onPressed: () async {
              await exportTasksExcel(store.tasks, userName: (id) => store.userName(id));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('台账已导出，选择保存位置即可')));
            },
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('导出台账 Excel'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('这个分类下暂时没有任务', style: TextStyle(color: Colors.white38)))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: list.length,
                  itemBuilder: (c, i) => TaskCard(
                    task: list[i],
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailPage(taskId: list[i].id))),
                  ),
                ),
        ),
      ]),
    );
  }
}
