/// 轻量专项工单首页：5 类专项入口卡片，各显示待办数
/// 点进去是通用的 列表 → 建单 → 详情，字段由 SpecType.fields 驱动。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import 'special_list_page.dart';

class SpecialHomePage extends StatelessWidget {
  const SpecialHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final totalPending = store.specialTickets
        .where((s) => s.status == stActing || s.status == stSubmitted).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('专项治理台账'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(child: Text('待办 $totalPending', style: const TextStyle(fontSize: 12, color: Color(0xFFFFB3AE)))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFD4302B).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.3)),
            ),
            child: const Text(
              '五类专项共用一套「登记 → 处置 → 复查闭环」流程，现场拍照自动加水印并存云端，多部门可查同一份台账。',
              style: TextStyle(fontSize: 12, color: Color(0xFFFFB3AE), height: 1.5),
            ),
          ),
          const SizedBox(height: 14),
          ...kSpecTypes.map((t) => _specCard(context, store, t)),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _specCard(BuildContext context, AppStore store, SpecType t) {
    final list = store.specialTickets.where((s) => s.bizType == t.code).toList();
    final pending = list.where((s) => s.status == stActing || s.status == stSubmitted).length;
    final closed = list.where((s) => s.status == stClosed).length;
    final c = Color(t.color);
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => SpecialListPage(bizType: t.code),
      )),
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.withOpacity(0.4)),
        ),
        child: Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(color: c.withOpacity(0.16), borderRadius: BorderRadius.circular(13)),
            child: Center(child: Text(t.icon, style: const TextStyle(fontSize: 23))),
          ),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text(t.desc, style: const TextStyle(fontSize: 11, color: Colors.white54)),
            const SizedBox(height: 7),
            Row(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: c.withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                child: Text('待办 $pending', style: TextStyle(fontSize: 10, color: c))),
              const SizedBox(width: 7),
              if (closed > 0)
                Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.16), borderRadius: BorderRadius.circular(6)),
                  child: Text('已闭环 $closed', style: const TextStyle(fontSize: 10, color: Color(0xFF6EE0AC)))),
            ]),
          ])),
          Icon(Icons.chevron_right, color: c.withOpacity(0.7)),
        ]),
      ),
    );
  }
}
