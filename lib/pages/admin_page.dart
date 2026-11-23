/// 系统管理（仅系统管理员张振锋可进）
/// 四大特权：新人注册审核 / 删除人员 / 人员板块授权 / 工单删除

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _tab = 0;        // 0=待审核 1=人员管理 2=工单删除
  int _orderType = 0;  // 0=巡视单 1=内部派工单
  String? _confirmKind; // user / reject / task / order
  String? _confirmId;
  String? _confirmName;

  void _ask(String kind, String id, String name) => setState(() {
        _confirmKind = kind; _confirmId = id; _confirmName = name;
      });
  void _cancel() => setState(() { _confirmKind = null; _confirmId = null; _confirmName = null; });

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    if (!store.isAdmin) {
      return Scaffold(appBar: AppBar(title: const Text('系统管理')), body: const Center(child: Text('仅系统管理员可进入', style: TextStyle(color: Colors.white54))));
    }
    final pendingCount = store.pendingUsers.length;

    return Scaffold(
      appBar: AppBar(title: const Text('系统管理')),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.5))),
          child: Row(children: [
            const Icon(Icons.shield_outlined, size: 20, color: Color(0xFFFF8A80)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${store.me.name} · 系统管理员（最高权限）', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFFFB3AE))),
              const Text('新人审核 · 删除人员 · 板块授权 · 工单删除', style: TextStyle(fontSize: 11, color: Colors.white54)),
            ])),
          ]),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            _tabBtn(0, '待审核', pendingCount),
            const SizedBox(width: 8),
            _tabBtn(1, '人员管理', store.users.length),
            const SizedBox(width: 8),
            _tabBtn(2, '工单删除', store.tasks.length + store.workOrders.length),
          ]),
        ),
        const SizedBox(height: 12),
        Expanded(child: switch (_tab) {
          0 => _pendingTab(context, store),
          1 => _usersTab(context, store),
          _ => _ordersTab(context, store),
        }),
      ]),
    );
  }

  Widget _tabBtn(int i, String label, int count) => Expanded(
        child: GestureDetector(
          onTap: () => setState(() { _tab = i; _cancel(); }),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(color: _tab == i ? const Color(0xFFD4302B).withOpacity(0.25) : const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(10), border: Border.all(color: _tab == i ? const Color(0xFFD4302B) : Colors.white12)),
            child: Column(children: [
              Text(label, style: TextStyle(fontSize: 12, color: _tab == i ? Colors.white : Colors.white54)),
              Text('$count', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _tab == i ? const Color(0xFFFF8A80) : Colors.white38)),
            ]),
          ),
        ),
      );

  // ---------- ① 新人注册审核 ----------
  Widget _pendingTab(BuildContext context, AppStore store) {
    final list = store.pendingUsers;
    if (list.isEmpty) return const Center(child: Text('没有待审核的新人', style: TextStyle(color: Colors.white38)));
    return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: list.length, itemBuilder: (c, i) {
      final u = list[i];
      return _userBox(u, store, subtitle: '申请权限：${u.permPatrol ? "巡视派单" : ""}${u.permPatrol && u.permInternal ? " + " : ""}${u.permInternal ? "内部派单" : ""}', extra: Row(children: [
        Expanded(child: FilledButton(onPressed: () { store.approveUser(u.id, true); _toast('已通过 ${u.name} 的注册申请'); }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), minimumSize: const Size(0, 40)), child: const Text('✓ 通过'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(onPressed: () => _ask('reject', u.id, u.name), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80)), minimumSize: const Size(0, 40)), child: const Text('✗ 拒绝'))),
      ]), confirm: _confirmKind == 'reject' && _confirmId == u.id ? _confirmBar(context, '拒绝后将直接删除该申请人，确定吗？', () { store.approveUser(u.id, false); _cancel(); _toast('已拒绝 ${u.name} 的注册申请'); }) : null);
    });
  }

  // ---------- ② 人员管理：删除 + 板块授权 ----------
  Widget _usersTab(BuildContext context, AppStore store) {
    return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: store.users.length, itemBuilder: (c, i) {
      final u = store.users[i];
      final self = u.id == store.currentUserId;
      return _userBox(u, store, subtitle: '${u.approved ? "已审核" : "待审核"} · 手机 ${u.phone.isEmpty ? "—" : u.phone}', extra: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _permChip('巡视派单', u.permPatrol, self ? null : () => store.setPermissions(u.id, permPatrol: !u.permPatrol, permInternal: u.permInternal)),
          const SizedBox(width: 8),
          _permChip('内部派单', u.permInternal, self ? null : () => store.setPermissions(u.id, permPatrol: u.permPatrol, permInternal: !u.permInternal)),
          const Spacer(),
          self
              ? const Text('当前账号', style: TextStyle(fontSize: 11, color: Colors.white38))
              : TextButton(onPressed: () => _ask('user', u.id, u.name), child: const Text('删除人员', style: TextStyle(color: Color(0xFFFF8A80), fontSize: 12))),
        ]),
      ]), confirm: _confirmKind == 'user' && _confirmId == u.id ? _confirmBar(context, '删除后 ${u.name} 将无法登录，且不能恢复。确定删除吗？', () { final ok = store.deleteUser(u.id); _cancel(); _toast(ok ? '已删除 ${u.name}' : '系统管理员账号不可删除'); }) : null);
    });
  }

  Widget _userBox(AppUser u, AppStore store, {required String subtitle, required Widget extra, Widget? confirm}) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.person_outline, size: 18, color: u.isAdmin ? const Color(0xFFFFB3AE) : Colors.white38),
            const SizedBox(width: 8),
            Text(u.name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: u.isAdmin ? const Color(0xFFFFB3AE) : Colors.white)),
            if (u.isAdmin) const SizedBox(width: 6),
            if (u.isAdmin) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.25), borderRadius: BorderRadius.circular(6)), child: const Text('系统管理员', style: TextStyle(fontSize: 10, color: Color(0xFFFFB3AE)))),
          ]),
          const SizedBox(height: 4),
          Padding(padding: const EdgeInsets.only(left: 26), child: Text('${deptLabel(u.dept)} · $subtitle', style: const TextStyle(fontSize: 11, color: Colors.white38))),
          const SizedBox(height: 10),
          extra,
          if (confirm != null) ...[const SizedBox(height: 8), confirm],
        ]),
      );

  Widget _permChip(String label, bool on, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: on ? const Color(0xFF1FB573).withOpacity(0.16) : Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? const Color(0xFF1FB573) : Colors.white12)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(on ? Icons.check_circle : Icons.radio_button_unchecked, size: 12, color: on ? const Color(0xFF6EE0AC) : Colors.white38), const SizedBox(width: 4), Text('$label ${on ? "✓" : "✗"}', style: TextStyle(fontSize: 10.5, color: on ? const Color(0xFF6EE0AC) : Colors.white38))])),
      );

  // ---------- ③ 工单删除 ----------
  Widget _ordersTab(BuildContext context, AppStore store) {
    return Column(children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: [
        Expanded(child: ChoiceChip(label: const Text('巡视工单'), selected: _orderType == 0, onSelected: (_) => setState(() { _orderType = 0; _cancel(); }), selectedColor: const Color(0xFFD4302B).withOpacity(0.4))),
        const SizedBox(width: 8),
        Expanded(child: ChoiceChip(label: const Text('内部派工单'), selected: _orderType == 1, onSelected: (_) => setState(() { _orderType = 1; _cancel(); }), selectedColor: const Color(0xFF3D8BF2).withOpacity(0.4))),
      ])),
      const SizedBox(height: 10),
      Expanded(child: _orderType == 0 ? _taskList(context, store) : _workOrderList(context, store)),
    ]);
  }

  Widget _taskList(BuildContext context, AppStore store) {
    if (store.tasks.isEmpty) return const Center(child: Text('没有巡视工单', style: TextStyle(color: Colors.white38)));
    return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: store.tasks.length, itemBuilder: (c, i) {
      final t = store.tasks[i];
      return _orderBox(
        title: t.title,
        subtitle: '${t.building}${t.unit} · ${store.userName(t.assigneeId)} · ${kStatus[t.status]?.label ?? t.status}',
        onDelete: () => _ask('task', t.id, t.title),
        confirm: _confirmKind == 'task' && _confirmId == t.id ? _confirmBar(context, '删除后该巡视工单及流转记录将永久消失。确定吗？', () { store.deleteTask(t.id); _cancel(); _toast('巡视工单已删除'); }) : null,
      );
    });
  }

  Widget _workOrderList(BuildContext context, AppStore store) {
    if (store.workOrders.isEmpty) return const Center(child: Text('没有内部派工单', style: TextStyle(color: Colors.white38)));
    return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: store.workOrders.length, itemBuilder: (c, i) {
      final o = store.workOrders[i];
      return _orderBox(
        title: '${o.serial} · ${o.room}',
        subtitle: '${o.content} · ${kWoStatus[o.status]?.label ?? o.status}',
        onDelete: () => _ask('order', o.id, o.id),
        confirm: _confirmKind == 'order' && _confirmId == o.id ? _confirmBar(context, '删除后该派工单及处理记录将永久消失。确定吗？', () { store.deleteWorkOrder(o.id); _cancel(); _toast('派工单已删除'); }) : null,
      );
    });
  }

  Widget _orderBox({required String title, required String subtitle, required VoidCallback onDelete, Widget? confirm}) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(subtitle, style: const TextStyle(fontSize: 10.5, color: Colors.white38), maxLines: 2, overflow: TextOverflow.ellipsis),
            ])),
            const SizedBox(width: 6),
            TextButton(onPressed: onDelete, child: const Text('删除', style: TextStyle(color: Color(0xFFFF8A80), fontSize: 12))),
          ]),
          if (confirm != null) confirm,
        ]),
      );

  /// 内联红色二次确认条（不用弹窗）
  Widget _confirmBar(BuildContext context, String text, VoidCallback onConfirm) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.6))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('⚠️ $text', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), height: 1.4)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: FilledButton(onPressed: onConfirm, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), minimumSize: const Size(0, 36)), child: const Text('确认删除', style: TextStyle(fontSize: 12)))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: _cancel, style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white24), minimumSize: const Size(0, 36)), child: const Text('取消', style: TextStyle(fontSize: 12)))),
          ]),
        ]),
      );
}
