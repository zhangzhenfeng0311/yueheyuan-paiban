/// 分公司管理 · 环保管理详情页
/// 工程项目 + 工程合同，按项目分开（与安全管理架构对齐）
/// 由 BranchHomePage 的「环保管理」卡片进入，携带当前项目与内层子页。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import 'branch_constants.dart';
import 'env_home_page.dart';
class EnvBranchPage extends StatefulWidget {
  final String project;
  const EnvBranchPage({super.key, required this.project});

  @override
  State<EnvBranchPage> createState() => _EnvBranchPageState();
}

class _EnvBranchPageState extends State<EnvBranchPage> {
  int _envSub = 0;
  String get _project => widget.project;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('环保管理'),
        backgroundColor: const Color(0xFF146B4C),
      ),
      body: _envTab(store, _project),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _envSub == 0 ? EnvItemFormPage(defaultProject: _project) : EnvContractFormPage(defaultProject: _project),
        )),
        backgroundColor: const Color(0xFF1FB573),
        icon: const Icon(Icons.add),
        label: Text(_envSub == 0 ? '新增项目' : '新增合同'),
      ),
    );
  }

  Widget _envTab(AppStore store, String project) {
    final storeProj = store;
    // 当前项目（与安全管理共享的 _project 状态）下的环保台账
    final contracts = storeProj.envContracts.where((c) => c.project == project).toList()
      ..sort((a, b) => (b.startDate.isNotEmpty ? b.startDate : '0000').compareTo(a.startDate.isNotEmpty ? a.startDate : '0000'));
    final items = storeProj.envItems.where((i) => i.project == project).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final done = items.where((i) => i.status == 'done').length;
    final progress = items.isEmpty ? 0 : (done * 100 / items.length).round();
    final active = contracts.where((c) => c.status == '履行中').length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        _envBrandCard(progress, active, items.length, contracts.length),
        const SizedBox(height: 10),
        // 内层小 tab：工程项目 / 工程合同
        Row(children: [
          _envSubChip('工程项目', 0),
          const SizedBox(width: 8),
          _envSubChip('工程合同', 1),
        ]),
        const SizedBox(height: 12),
        if (_envSub == 0) ...[
          if (items.isEmpty)
            _emptyTip('暂无工程项目，点右下角「新增项目」登记')
          else
            ...items.map((i) => _envItemTile(i, storeProj)),
        ] else ...[
          if (contracts.isEmpty)
            _emptyTip('暂无工程合同，点右下角「新增合同」登记')
          else
            ...contracts.map((c) => _envContractTile(c, storeProj)),
        ],
      ],
    );
  }


  Widget _envSubChip(String label, int index) {
    final selected = _envSub == index;
    return GestureDetector(
      onTap: () => setState(() => _envSub = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1FB573).withOpacity(0.18) : const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? const Color(0xFF1FB573) : Colors.white12),
        ),
        child: Text(label, style: TextStyle(fontSize: 12, color: selected ? const Color(0xFF6EE0AC) : Colors.white60)),
      ),
    );
  }


  Widget _envBrandCard(int progress, int active, int itemCount, int contractCount) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF146B4C), Color(0xFF0F3D2E)]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(11)), child: const Center(child: Text('环保', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w700)))),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('分公司环保管理', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 3),
              const Text('工程项目 + 工程合同 · 按项目分开 · 6 项目', style: TextStyle(fontSize: 10.5, color: Color(0xFFBFE8D8))),
            ])),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('工程完成率 $progress%', style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600))),
            Text('在履行合同 $active 份', style: const TextStyle(fontSize: 11, color: Color(0xFFBFE8D8))),
          ]),
          const SizedBox(height: 7),
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: progress / 100, backgroundColor: Colors.white24, color: const Color(0xFF6EE0AC), minHeight: 6)),
          const SizedBox(height: 6),
          Text('项目共 $itemCount 项 · 合同共 $contractCount 份', style: const TextStyle(fontSize: 10.5, color: Color(0xFF9FD3BC))),
        ]),
      );

  Widget _envItemTile(EnvItem i, AppStore store) {
    final stColor = i.status == 'done' ? const Color(0xFF6EE0AC) : (i.status == 'in_progress' ? const Color(0xFF3D8BF2) : const Color(0xFFE8912C));
    final d = DateTime.tryParse(i.deadline);
    final overdue = d != null && i.status != 'done' && d.isBefore(DateTime.now());
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvItemDetailPage(id: i.id))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: overdue ? const Color(0xFFE85C5C).withOpacity(0.6) : Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(branchProjectName(i.project), style: const TextStyle(fontSize: 11, color: Color(0xFF6EE0AC), fontWeight: FontWeight.w600)),
            const SizedBox(width: 7),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: stColor.withOpacity(0.16), borderRadius: BorderRadius.circular(6)), child: Text(i.statusLabel, style: TextStyle(fontSize: 9.5, color: stColor))),
            if (i.owner.isNotEmpty) ...[const SizedBox(width: 7), Text('· 负责 ${i.owner}', style: const TextStyle(fontSize: 10, color: Colors.white54))],
            const Spacer(),
            if (overdue) const Text('已逾期', style: TextStyle(fontSize: 10.5, color: Color(0xFFE85C5C), fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 7),
          Text(i.name, style: const TextStyle(fontSize: 12.5, color: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 5),
          Row(children: [
            if (i.deadline.isNotEmpty) ...[const Icon(Icons.event_outlined, size: 12, color: Colors.white38), const SizedBox(width: 4), Text('截止 ${i.deadline}', style: const TextStyle(fontSize: 10.5, color: Colors.white38)), const SizedBox(width: 10)],
            Text('更新 ${i.updatedAt}', style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
          ]),
        ]),
      ),
    );
  }


  Widget _envContractTile(EnvContract c, AppStore store) {
    final stColor = c.status == '履行中' ? const Color(0xFF6EE0AC) : (c.status == '已到期' ? const Color(0xFFE85C5C) : const Color(0xFFE8912C));
    final expiringSoon = c.expiringSoon;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EnvContractDetailPage(id: c.id))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: expiringSoon ? const Color(0xFFE8912C).withOpacity(0.6) : Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(branchProjectName(c.project), style: const TextStyle(fontSize: 11, color: Color(0xFF6EE0AC), fontWeight: FontWeight.w600)),
            const SizedBox(width: 7),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: stColor.withOpacity(0.16), borderRadius: BorderRadius.circular(6)), child: Text(c.status, style: TextStyle(fontSize: 9.5, color: stColor))),
            if (c.partyB.isNotEmpty) ...[const SizedBox(width: 7), Text('· 乙方 ${c.partyB}', style: const TextStyle(fontSize: 10, color: Colors.white54))],
            const Spacer(),
            if (expiringSoon) const Text('60 天内到期', style: TextStyle(fontSize: 10, color: Color(0xFFE8912C), fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 7),
          Text(c.title, style: const TextStyle(fontSize: 12.5, color: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 5),
          Row(children: [
            if (c.startDate.isNotEmpty) ...[const Icon(Icons.date_range_outlined, size: 12, color: Colors.white38), const SizedBox(width: 4), Text('${c.startDate} → ${c.expireDate}', style: const TextStyle(fontSize: 10.5, color: Colors.white38)), const SizedBox(width: 10)],
            if (c.amount.isNotEmpty) ...[const Icon(Icons.payments_outlined, size: 12, color: Colors.white38), const SizedBox(width: 4), Text(c.amount, style: const TextStyle(fontSize: 10.5, color: Colors.white38))],
          ]),
        ]),
      ),
    );
  }


  Widget _emptyTip(String text) => Container(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Center(child: Text(text, style: const TextStyle(fontSize: 12, color: Colors.white38))),
      );


}
