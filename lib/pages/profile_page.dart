/// 个人中心：我涉及的工单、账号设置（密码/部门/电话）、提示音试听、权限、退出

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../notify_sound.dart';
import '../branch/specialops_constants.dart';
import 'change_password_page.dart';
import 'admin_page.dart';
import 'task_detail_page.dart';
import '../internal/internal_detail_page.dart';
import '../special/special_detail_page.dart';
import '../branch/specialops_detail_page.dart';
import '../branch/fire_hazard_detail_page.dart';
import 'worker_tracking_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final myId = me.id;

    // 我涉及的工单：按"我开/派给我/我处理"归集
    final myTasks = store.tasks.where((t) => t.creatorId == myId || t.assigneeId == myId).toList();
    final myOrders = store.workOrders.where((o) => o.creatorId == myId || o.assigneeId == myId).toList();
    final mySpecials = store.specialTickets.where((s) => s.creatorId == myId || s.assigneeId == myId).toList();
    final myOps = store.specialOps.where((s) =>
        s.submittedBy == me.name || s.submittedBy == myId ||
        s.approvedBy == me.name || s.startedBy == me.name ||
        s.completedBy == me.name).toList();
    final myHazards = store.fireHazards.where((h) =>
        h.foundById == myId || h.assigneeId == myId ||
        h.rectifyById == myId || h.reviewById == myId).toList();

    int openTasks = myTasks.where((t) => t.status != stClosed).length;
    int openOrders = myOrders.where((o) => o.status != woDone && o.status != woClosed).length;
    int openSpecials = mySpecials.where((s) => s.status != stClosed).length;
    int openOps = myOps.where((s) => s.isOpen).length;
    int openHazards = myHazards.where((h) => h.isOpen).length;
    final totalOpen = openTasks + openOrders + openSpecials + openOps + openHazards;

    return Scaffold(
      appBar: AppBar(title: const Text('个人中心')),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
        // ===== 个人信息卡 =====
        _card([
          Row(children: [
            Container(width: 54, height: 54, decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [Color(0xFFB32620), Color(0xFF7D1A17)])), child: const Icon(Icons.person, color: Colors.white, size: 28)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 4),
              Text('${deptLabel(me.dept)} · ${me.isSuperAdmin ? '超级管理员' : (me.isAdmin ? '系统管理员' : '执行人')}', style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
              if (me.phone.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text('电话 ${me.phone}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
              ],
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: (me.approved ? const Color(0xFF1FB573) : const Color(0xFFF0AA2C)).withOpacity(0.15), borderRadius: BorderRadius.circular(8)), child: Text(me.approved ? '已审核' : '待审核', style: TextStyle(fontSize: 10.5, color: me.approved ? const Color(0xFF6EE0AC) : const Color(0xFFF0AA2C)))),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in kPermModules.where((x) => me.canUse(x.code)))
              _permTag(m.title, Color(m.color)),
            if (!me.isAdmin && kPermModules.every((x) => !me.canUse(x.code)))
              const Text('未授权任何模块，请联系管理员', style: TextStyle(fontSize: 11, color: Color(0xFFFFB3AE))),
          ]),
        ]),
        const SizedBox(height: 18),

        // ===== 我涉及的工单 =====
        Row(children: [
          const Text('我涉及的工单', style: TextStyle(fontSize: 14, color: Colors.white70)),
          const Spacer(),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.18), borderRadius: BorderRadius.circular(8)), child: Text('进行中 $totalOpen', style: const TextStyle(fontSize: 10.5, color: Color(0xFFFFB3AE)))),
        ]),
        const SizedBox(height: 8),
        _workGroup(
          context, '巡视派单', Icons.fact_check_outlined, const Color(0xFFD4302B),
          myTasks.length, openTasks,
          '我开 ${myTasks.where((t) => t.creatorId == myId).length} · 派给我 ${myTasks.where((t) => t.assigneeId == myId).length}',
          myTasks.map((t) => _row(
            t.title,
            '${t.building}${t.unit} · ${kStatus[t.status]?.label ?? t.status} · ${store.userName(t.assigneeId)}',
            kStatus[t.status]?.color ?? 0xFFFFFFFF,
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailPage(taskId: t.id))),
          )).toList(),
        ),
        const SizedBox(height: 10),
        _workGroup(
          context, '内部派工单', Icons.build_outlined, const Color(0xFF3D8BF2),
          myOrders.length, openOrders,
          '我开单 ${myOrders.where((o) => o.creatorId == myId).length} · 派给我 ${myOrders.where((o) => o.assigneeId == myId).length}',
          myOrders.map((o) => _row(
            '${o.room} · ${o.content}',
            '${kWoStatus[o.status]?.label ?? o.status} · 开单 ${store.userName(o.creatorId)}',
            kWoStatus[o.status]?.color ?? 0xFFFFFFFF,
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => InternalDetailPage(orderId: o.id))),
          )).toList(),
        ),
        const SizedBox(height: 10),
        _workGroup(
          context, '专项治理台账', Icons.assignment_outlined, const Color(0xFF1FB573),
          mySpecials.length, openSpecials,
          '我登记 ${mySpecials.where((s) => s.creatorId == myId).length} · 指派给我 ${mySpecials.where((s) => s.assigneeId == myId).length}',
          mySpecials.map((s) => _row(
            s.title,
            '${s.location} · ${kStatus[s.status]?.label ?? s.status}',
            kStatus[s.status]?.color ?? 0xFFFFFFFF,
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => SpecialDetailPage(id: s.id))),
          )).toList(),
        ),
        const SizedBox(height: 10),
        _workGroup(
          context, '危险作业审批', Icons.engineering_outlined, const Color(0xFF8E44AD),
          myOps.length, openOps,
          '我申报 ${myOps.where((s) => s.submittedBy == me.name || s.submittedBy == myId).length} · 我审批 ${myOps.where((s) => s.approvedBy == me.name).length}',
          myOps.map((s) => _row(
            '${s.opLabel} · ${s.location}',
            '${kSoStatusLabel[s.status] ?? s.status} · ${s.permitNo}',
            soStatusColor(s.status),
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => SpecialOpDetailPage(id: s.id))),
          )).toList(),
        ),
        const SizedBox(height: 10),
        _workGroup(
          context, '消防隐患', Icons.local_fire_department_outlined, const Color(0xFFE85C5C),
          myHazards.length, openHazards,
          '我发现 ${myHazards.where((h) => h.foundById == myId).length} · 派给我 ${myHazards.where((h) => h.assigneeId == myId).length} · 我整改 ${myHazards.where((h) => h.rectifyById == myId).length}',
          myHazards.map((h) => _row(
            h.desc,
            '${h.location} · ${h.isOpen ? '未闭环' : '已闭环'} · ${h.deadline}',
            h.isOpen ? 0xFFE8912C : 0xFF1FB573,
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => FireHazardDetailPage(id: h.id))),
          )).toList(),
        ),
        const SizedBox(height: 18),

        // ===== 账号设置 =====
        const Text('账号设置', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          _tile(Icons.lock_outline, '修改密码', '原密码 + 新密码，立即生效', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePasswordPage()))),
          const Divider(height: 1, color: Colors.white12),
          _tile(Icons.domain_outlined, '修改部门', deptLabel(me.dept), () => _pickDept(context, store)),
          const Divider(height: 1, color: Colors.white12),
          _tile(Icons.phone_outlined, '修改联系电话', me.phone.isEmpty ? '未登记' : me.phone, () => _editPhone(context, store)),
          const Divider(height: 1, color: Colors.white12),
          _tile(Icons.record_voice_over_outlined, '试听新单语音播报', '有工单时自动播报：您有新的工单，请及时处理', () async {
            await NotifySound.speak(NotifySound.demoText);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已语音播报：您有新的工单，请及时处理')));
          }),
        ]),
        const SizedBox(height: 18),

        // ===== 管理员专区：仅系统管理员可见 =====
        if (me.isAdmin) ...[
          Row(children: [
            const Icon(Icons.admin_panel_settings_outlined, size: 15, color: Color(0xFFF0AA2C)),
            const SizedBox(width: 6),
            const Text('管理员专区', style: TextStyle(fontSize: 14, color: Colors.white70)),
          ]),
          const SizedBox(height: 8),
          _card([
            _tile(Icons.admin_panel_settings_outlined, '系统管理',
                store.pendingApprovalCount > 0
                    ? '待你审批 ${store.pendingApprovalCount} 项 · 新人审核 / 删人 / 授权 / 删单'
                    : '新人审核 / 删人 / 授权 / 删单',
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPage()))),
          ]),
        ],
        // ===== 员工工作轨迹：仅超级管理员（内置 manager）可见 =====
        // 系统管理员看不到此区，入口不存在；云端 getLocations 也只放行 superadmin，双重保险。
        if (me.isSuperAdmin) ...[
          const SizedBox(height: 18),
          Row(children: [
            const Icon(Icons.track_changes, size: 15, color: Color(0xFF6EE0AC)),
            const SizedBox(width: 6),
            const Text('超级管理员专区', style: TextStyle(fontSize: 14, color: Colors.white70)),
          ]),
          const SizedBox(height: 8),
          _card([
            _tile(Icons.map_outlined, '员工工作轨迹',
                '实时查看员工位置 · 百度地图 · 仅超级管理员可见',
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkerTrackingPage()))),
          ]),
        ],
        const SizedBox(height: 18),

        // ===== 我的权限 =====
        const Text('我的模块权限', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          for (final m in kPermModules)
            Padding(padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4), child: Row(children: [
              Icon(Icons.circle, size: 9, color: me.canUse(m.code) ? Color(m.color) : Colors.white24),
              const SizedBox(width: 10),
              Expanded(child: Text(m.title, style: TextStyle(fontSize: 12.5, color: me.canUse(m.code) ? Colors.white : Colors.white38))),
              Text(me.canUse(m.code) ? '已开通' : '未开通', style: TextStyle(fontSize: 11, color: me.canUse(m.code) ? const Color(0xFF6EE0AC) : Colors.white38)),
            ])),
        ]),
        const SizedBox(height: 18),

        FilledButton.icon(
          onPressed: () { store.logout(); Navigator.of(context).popUntil((r) => r.isFirst); },
          icon: const Icon(Icons.logout, size: 17),
          label: const Text('退出登录'),
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 46), backgroundColor: const Color(0xFFD4302B)),
        ),
        const SizedBox(height: 16),
        Center(child: Text('悦和园 · 社区物业派单工作台  $kAppVersion', style: const TextStyle(fontSize: 11, color: Colors.white38))),
      ]),
    );
  }

  Widget _permTag(String label, Color color) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: color.withOpacity(0.16), borderRadius: BorderRadius.circular(8), border: Border.all(color: color.withOpacity(0.5))), child: Text(label, style: TextStyle(fontSize: 10.5, color: color)));

  Widget _card(List<Widget> children) => Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));

  Widget _tile(IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
    dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    leading: Icon(icon, size: 19, color: const Color(0xFFFFB3AE)),
    title: Text(title, style: const TextStyle(fontSize: 13, color: Colors.white)),
    subtitle: Text(subtitle, maxLines: 2, style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
    trailing: const Icon(Icons.chevron_right, size: 16, color: Colors.white30),
    onTap: onTap,
  );

  Widget _workGroup(BuildContext context, String title, IconData icon, Color color, int total, int open, String detail, List<Widget> rows) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withOpacity(0.35))),
    child: ExpansionTile(
      initiallyExpanded: false,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(top: 4),
      leading: Container(width: 34, height: 34, decoration: BoxDecoration(color: color.withOpacity(0.16), borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: color)),
      title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
      subtitle: Padding(padding: const EdgeInsets.only(top: 3), child: Text('共 $total · 进行中 $open · $detail', style: const TextStyle(fontSize: 10.5, color: Colors.white38))),
      children: rows.isEmpty
          ? [const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('暂无相关工单', style: TextStyle(fontSize: 11.5, color: Colors.white38)))]
          : rows,
    ),
  );

  Widget _row(String title, String sub, int color, VoidCallback onTap) => ListTile(
    dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
    leading: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(color))),
    title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white)),
    subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
    trailing: const Icon(Icons.chevron_right, size: 15, color: Colors.white30),
    onTap: onTap,
  );

  void _pickDept(BuildContext context, AppStore store) {
    final me = store.me;
    final options = <MapEntry<String, String>>[
      for (final d in kDepts) MapEntry(d.code, d.label),
      const MapEntry('community', '社区居委会'),
    ];
    showDialog(context: context, builder: (c) => AlertDialog(
      title: const Text('修改我的部门'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('选择后本地和云端同时更新，派单归属按新部门生效。', style: TextStyle(fontSize: 11.5, color: Colors.white54)),
        const SizedBox(height: 10),
        ...options.map((o) => RadioListTile<String>(
          dense: true, value: o.key, groupValue: me.dept, title: Text(o.value),
          activeColor: const Color(0xFFD4302B),
          onChanged: (v) {
            if (v == null) return;
            final err = store.updateMyProfile(dept: v);
            Navigator.pop(c);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? '部门已更新为 ${deptLabel(v)}')));
          },
        )),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消'))],
    ));
  }

  void _editPhone(BuildContext context, AppStore store) {
    final ctrl = TextEditingController(text: store.me.phone);
    showDialog(context: context, builder: (c) => AlertDialog(
      title: const Text('修改联系电话'),
      content: TextField(controller: ctrl, keyboardType: TextInputType.phone, style: const TextStyle(fontSize: 13, color: Colors.white), decoration: const InputDecoration(hintText: '请输入联系电话', hintStyle: TextStyle(fontSize: 12, color: Colors.white30))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')),
        TextButton(onPressed: () {
          final err = store.updateMyProfile(phone: ctrl.text);
          Navigator.pop(c);
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? '联系电话已更新')));
        }, child: const Text('保存')),
      ],
    ));
  }
}
