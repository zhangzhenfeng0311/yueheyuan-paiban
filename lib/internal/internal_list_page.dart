/// 内部派工单列表：状态筛选 + 卡片 + 台账导出

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../export_excel.dart';
import 'internal_home_page.dart';
import 'internal_detail_page.dart';

class InternalListPage extends StatefulWidget {
  const InternalListPage({super.key});
  @override
  State<InternalListPage> createState() => _InternalListPageState();
}

class _InternalListPageState extends State<InternalListPage> {
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _filter = internalTabFilter.value;
    internalTabFilter.addListener(_onFilter);
  }

  void _onFilter() {
    if (mounted) setState(() => _filter = internalTabFilter.value);
  }

  @override
  void dispose() {
    internalTabFilter.removeListener(_onFilter);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final filters = [
      ('all', '全部'), ('woPending', '待接单'), ('processing', '处理中'),
      ('woDone', '待验收'), ('woClosed', '已验收'), ('toMe', '派给我的'), ('mine', '我开的'),
    ];

    final list = store.workOrders.where((o) {
      switch (_filter) {
        case 'woPending': return o.status == woPending;
        case 'processing': return o.status == woAccepted || o.status == woArrived;
        case 'woDone': return o.status == woDone;
        case 'woClosed': return o.status == woClosed;
        case 'toMe': return o.assigneeId == me.id;
        case 'mine': return o.creatorId == me.id;
        default: return true;
      }
    }).toList()..sort((a, b) => b.reportTime.compareTo(a.reportTime));

    return Scaffold(
      appBar: AppBar(title: const Text('内部派工单')),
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
                selectedColor: const Color(0xFF3D8BF2).withOpacity(0.35),
                side: BorderSide(color: on ? const Color(0xFF3D8BF2) : Colors.white12),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: OutlinedButton.icon(
            onPressed: () async {
              await exportWorkOrdersExcel(store.workOrders, userName: (id) => store.userName(id));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('内部派工单台账已导出')));
            },
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('导出派工单台账 Excel'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('这个分类下暂时没有派工单', style: TextStyle(color: Colors.white38)))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: list.length,
                  itemBuilder: (c, i) => WorkOrderCard(
                    order: list[i],
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InternalDetailPage(orderId: list[i].id))),
                  ),
                ),
        ),
      ]),
    );
  }
}
