/// 任务列表页：状态筛选 + 卡片 + 多选（导出选中 / 批量删除）+ 全量导出

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../export_excel.dart';
import 'task_detail_page.dart';
import 'home_page.dart';

class TaskListPage extends StatefulWidget {
  const TaskListPage({super.key});
  @override
  State<TaskListPage> createState() => _TaskListPageState();
}

class _TaskListPageState extends State<TaskListPage> {
  String _filter = 'all';
  bool _selMode = false;
  final Set<String> _selected = <String>{};
  bool _confirmDelete = false;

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

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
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
        case 'mine': return t.creatorId == me.id || me.isAdmin;
        case 'toMe': return t.assigneeId == me.id;
        default: return true;
      }
    }).toList()..sort((a, b) => b.created.compareTo(a.created));

    return Scaffold(
      appBar: AppBar(
        title: Text(_selMode ? '已选 ${_selected.length} 单' : '任务列表'),
        actions: [
          if (_selMode) ...[
            TextButton(onPressed: () => setState(() {
              if (_selected.length == list.length) _selected.clear();
              else _selected.addAll(list.map((t) => t.id));
            }), child: Text(_selected.length == list.length ? '取消全选' : '全选', style: const TextStyle(color: Colors.white))),
            IconButton(tooltip: '退出多选', icon: const Icon(Icons.close), onPressed: () => setState(() {
              _selMode = false; _selected.clear(); _confirmDelete = false;
            })),
          ] else
            IconButton(tooltip: '多选导出 / 删除', icon: const Icon(Icons.checklist_outlined), onPressed: () => setState(() {
              _selMode = true; _selected.clear(); _confirmDelete = false;
            })),
        ],
      ),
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
        if (_selMode)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(children: [
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: _selected.isEmpty ? null : () async {
                  final picked = store.tasks.where((t) => _selected.contains(t.id)).toList()
                    ..sort((a, b) => b.created.compareTo(a.created));
                  await exportTasksExcel(picked, userName: (id) => store.userName(id));
                  _toast('已导出 ${picked.length} 单');
                },
                icon: const Icon(Icons.file_download_outlined, size: 17),
                label: Text('导出选中 ${_selected.length} 单'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 42), foregroundColor: const Color(0xFF6EE0AC), side: const BorderSide(color: Color(0xFF1FB573))),
              )),
              const SizedBox(height: 8),
              if (!me.isSuperAdmin)
                const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('删除工单仅超级管理员张振锋可用，如需删除请联系管理员', style: TextStyle(fontSize: 11, color: Colors.white38)))
              else if (!_confirmDelete)
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: _selected.isEmpty ? null : () => setState(() => _confirmDelete = true),
                  icon: const Icon(Icons.delete_outline, size: 17),
                  label: Text('删除选中 ${_selected.length} 单'),
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80))),
                ))
              else
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFFFF8A80).withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFF8A80))),
                  child: Column(children: [
                    const Text('删除后任务及流转记录将永久消失，确定吗？', style: TextStyle(fontSize: 12, color: Color(0xFFFFCDD2))),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: OutlinedButton(onPressed: () => setState(() => _confirmDelete = false), child: const Text('取消'))),
                      const SizedBox(width: 10),
                      Expanded(child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
                        onPressed: () async {
                          final n = _selected.length;
                          final ids = List<String>.from(_selected);
                          setState(() { _selected.clear(); _confirmDelete = false; });
                          int okN = 0;
                          for (final id in ids) {
                            if (await store.deleteTask(id)) okN++;
                          }
                          if (!mounted) return;
                          _toast(okN == n
                              ? '已删除 $n 单'
                              : '已删除 $okN 单，${n - okN} 单云端同步失败请重试');
                        },
                        child: const Text('确认删除'),
                      )),
                    ]),
                  ]),
                ),
            ]),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: OutlinedButton.icon(
              onPressed: () async {
                final all = List<Task>.from(store.tasks)..sort((a, b) => b.created.compareTo(a.created));
                await exportTasksExcel(all, userName: (id) => store.userName(id));
                _toast('全量台账已导出');
              },
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('导出全量台账 Excel'),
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
                  itemBuilder: (c, i) {
                    final t = list[i];
                    final card = TaskCard(
                      task: t,
                      onTap: () {
                        if (_selMode) {
                          setState(() {
                            if (_selected.contains(t.id)) _selected.remove(t.id);
                            else _selected.add(t.id);
                          });
                        } else {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailPage(taskId: t.id)));
                        }
                      },
                    );
                    if (!_selMode) return card;
                    return Stack(children: [
                      card,
                      Positioned(right: 16, top: 20, child: Checkbox(
                        value: _selected.contains(t.id),
                        onChanged: (_) => setState(() {
                          if (_selected.contains(t.id)) _selected.remove(t.id);
                          else _selected.add(t.id);
                        }),
                        activeColor: const Color(0xFFD4302B),
                      )),
                    ]);
                  },
                ),
        ),
      ]),
    );
  }
}
