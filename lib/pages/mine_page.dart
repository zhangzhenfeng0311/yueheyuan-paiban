/// 我的页（巡视派单模块内）：账号权限管理入口、数据、返回模块选择

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import 'module_gate_page.dart';
import 'admin_page.dart';

class MinePage extends StatelessWidget {
  const MinePage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final closed = store.tasks.where((t) => t.status == stClosed).length;
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _card([
          Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(colors: [Color(0xFFB32620), Color(0xFF7D1A17)])), child: const Icon(Icons.person, color: Colors.white, size: 24)),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text('${deptLabel(me.dept)} · ${me.isAdmin ? '系统管理员（最高权限）' : '执行人'}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
            ]),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            _permTag('巡视派单', me.permPatrol, const Color(0xFFD4302B)),
            const SizedBox(width: 8),
            _permTag('内部派单', me.permInternal, const Color(0xFF3D8BF2)),
          ]),
        ]),
        const SizedBox(height: 16),
        const Text('账号与权限', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        if (store.isAdmin) ...[
          FilledButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPage())),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
            child: const Text('系统管理（审核 / 删人 / 授权 / 删单）'),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountEntryPage())),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3D8BF2)),
          child: const Text('注册 / 切换身份'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.apps_outlined, size: 18),
          label: const Text('返回模块选择（切换系统）'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white),
        ),
        const SizedBox(height: 16),
        const Text('数据', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          _kv('巡视单总数', '${store.tasks.length}'),
          _kv('已闭环', '$closed'),
          _kv('内部派工单', '${store.workOrders.length}'),
          _kv('注册人数', '${store.users.length}'),
        ]),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () {
          showDialog(context: context, builder: (c) => AlertDialog(
            title: const Text('重置演示数据'),
            content: const Text('当前改动会清空，恢复初始演示数据。确定吗？'),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')), TextButton(onPressed: () { store.resetDemo(); Navigator.pop(c); }, child: const Text('确定'))],
          ));
        }, style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), foregroundColor: Colors.white, side: BorderSide(color: Colors.white24)), child: const Text('重置演示数据')),
        const SizedBox(height: 24),
        const Center(child: Text('试用版 · 数据仅存本机\n正式版将接独立云端实现多人同步', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white38, height: 1.6))),
      ]),
    );
  }

  Widget _permTag(String label, bool on, Color color) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: on ? color.withOpacity(0.16) : Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? color : Colors.white12)), child: Text('$label ${on ? "✓" : "✗"}', style: TextStyle(fontSize: 10.5, color: on ? color : Colors.white38)));

  Widget _card(List<Widget> children) => Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Column(children: children));
  Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k, style: const TextStyle(fontSize: 12.5, color: Colors.white54)), Text(v, style: const TextStyle(fontSize: 12.5))]));
}
