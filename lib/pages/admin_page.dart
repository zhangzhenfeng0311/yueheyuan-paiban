/// 系统管理（仅系统管理员张振锋可进）
/// 五大特权：新人注册审核 / 删除人员 / 人员板块授权 / 密码重置审批 / 工单删除

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../branch/branch_constants.dart';
import 'perm_chips.dart';
import 'branch_perm_chips.dart';

class AdminPage extends StatefulWidget {
  /// 初始 tab：0=待审核 1=人员管理 2=密码重置 3=工单删除（首页红条按审批类型直达）
  final int initialTab;
  const AdminPage({super.key, this.initialTab = 0});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _tab = 0;        // 0=待审核 1=人员管理 2=密码重置 3=工单删除
  int _orderType = 0;  // 0=巡视单 1=内部派工单
  /// 人员管理的项目筛选：null=全部 / 项目 key / 'community'=社区居委会
  String? _peopleProject;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }
  String? _confirmKind; // user / reject / task / order / resetApprove / resetReject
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
              Text('${store.me.name} · ${store.me.isSuperAdmin ? '超级管理员（最高权限）' : '系统管理员'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFFFB3AE))),
              const Text('新人审核 · 删除人员 · 板块授权 · 密码重置审批 · 工单删除', style: TextStyle(fontSize: 11, color: Colors.white54)),
            ])),
          ]),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            _tabBtn(0, '待审核', pendingCount),
            const SizedBox(width: 6),
            _tabBtn(1, '人员管理', store.users.length),
            const SizedBox(width: 6),
            _tabBtn(2, '密码重置', store.pendingResets.length),
            // 工单删除仅超级管理员（张振锋）可见，普通管理员不给入口
            if (store.me.isSuperAdmin) ...[
              const SizedBox(width: 6),
              _tabBtn(3, '工单删除', store.tasks.length + store.workOrders.length),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        Expanded(child: switch (_tab) {
          0 => _pendingTab(context, store),
          1 => _usersTab(context, store),
          2 => _resetsTab(context, store),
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
      final apply = kPermModules.where((m) => u.canUse(m.code)).map((m) => m.title).join(' / ');
      return _userBox(u, store, subtitle: '申请模块：${apply.isEmpty ? "未选" : apply}', extra: Row(children: [
        Expanded(child: FilledButton(onPressed: () { store.approveUser(u.id, true); _toast('已通过 ${u.name} 的注册申请'); }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), minimumSize: const Size(0, 40)), child: const Text('✓ 通过'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(onPressed: () => _ask('reject', u.id, u.name), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80)), minimumSize: const Size(0, 40)), child: const Text('✗ 拒绝'))),
      ]), confirm: _confirmKind == 'reject' && _confirmId == u.id ? _confirmBar(context, '拒绝后将直接删除该申请人，确定吗？', () { store.approveUser(u.id, false); _cancel(); _toast('已拒绝 ${u.name} 的注册申请'); }) : null);
    });
  }

  // ---------- ② 人员管理：项目分组 + 删除 + 板块授权 ----------
  Widget _usersTab(BuildContext context, AppStore store) {
    // 按所选项目/单位过滤人员：null=全部 / 项目 key / 'community'=社区居委会
    final list = store.users.where((u) {
      final p = _peopleProject;
      if (p == null) return true;
      if (p == 'community') return u.org == 'community';
      return u.branchProjects.contains(p);
    }).toList();

    return Column(children: [
      // 项目筛选标签行：全部 + 6 项目 + 社区居委会
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Wrap(spacing: 7, runSpacing: 7, children: [
          _projectFilterChip(null, '全部', store.users.length),
          ...kBranchProjects.map((p) => _projectFilterChip(
                p.key, p.name,
                store.users.where((u) => u.branchProjects.contains(p.key)).length,
              )),
          _projectFilterChip('community', '社区居委会', store.users.where((u) => u.org == 'community').length),
        ]),
      ),
      Expanded(child: list.isEmpty
        ? const Center(child: Text('该项目暂无人员', style: TextStyle(color: Colors.white38)))
        : ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: list.length, itemBuilder: (c, i) {
          final u = list[i];
          final self = u.id == store.currentUserId;
          // 卡片副标题直接标出所属项目 + 部门（一眼看清是哪个项目哪部门的人）
          final projText = u.org == 'community'
              ? '社区居委会'
              : (u.isAdmin
                  ? '全项目·管理员'
                  : (u.branchProjects.isEmpty
                      ? '悦和园本部'
                      : u.branchProjects.map(branchProjectName).join('/')));
          return _userBox(u, store, subtitle: '$projText · ${u.approved ? "已审核" : "待审核"} · 手机 ${u.phone.isEmpty ? "—" : u.phone}', extra: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('模块权限', style: TextStyle(fontSize: 11, color: Colors.white54)),
              const Spacer(),
              self
                  ? const Text('当前账号', style: TextStyle(fontSize: 11, color: Colors.white38))
                  : TextButton(onPressed: () => _ask('user', u.id, u.name), child: const Text('删除人员', style: TextStyle(color: Color(0xFFFF8A80), fontSize: 12))),
            ]),
            const SizedBox(height: 6),
            PermChipsGrid(user: u),
            const SizedBox(height: 8),
            BranchPermChips(user: u),
          ]), confirm: _confirmKind == 'user' && _confirmId == u.id ? _confirmBar(context, '删除后 ${u.name} 将无法登录，且不能恢复。确定删除吗？', () { final ok = store.deleteUser(u.id); _cancel(); _toast(ok ? '已删除 ${u.name}' : '系统管理员账号不可删除'); }) : null);
        })),
    ]);
  }

  /// 项目筛选标签（选中=红底白字，带人数角标）
  Widget _projectFilterChip(String? key, String label, int count) {
    final on = _peopleProject == key;
    return GestureDetector(
      onTap: () => setState(() => _peopleProject = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFD4302B).withOpacity(0.25) : const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: on ? const Color(0xFFD4302B) : Colors.white12),
        ),
        child: Text('$label $count', style: TextStyle(fontSize: 11.5, color: on ? Colors.white : Colors.white60)),
      ),
    );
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
            if (u.isAdmin) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.25), borderRadius: BorderRadius.circular(6)), child: Text(u.isSuperAdmin ? '超级管理员' : '系统管理员', style: const TextStyle(fontSize: 10, color: Color(0xFFFFB3AE)))),
          ]),
          const SizedBox(height: 4),
          Padding(padding: const EdgeInsets.only(left: 26), child: Text('${deptLabel(u.dept)} · $subtitle', style: const TextStyle(fontSize: 11, color: Colors.white38))),
          const SizedBox(height: 10),
          extra,
          if (confirm != null) ...[const SizedBox(height: 8), confirm],
        ]),
      );

  // ---------- ③ 密码重置审批 ----------
  Widget _resetsTab(BuildContext context, AppStore store) {
    if (store.passwordResets.isEmpty) {
      return const Center(child: Text('暂无密码重置申请', style: TextStyle(color: Colors.white38)));
    }
    return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 14), itemCount: store.passwordResets.length, itemBuilder: (c, i) {
      final r = store.passwordResets[i];
      final Color sc = r.status == 'approved'
          ? const Color(0xFF6EE0AC)
          : (r.isPending ? const Color(0xFFF0AA2C) : Colors.white38);
      final String st = r.status == 'approved' ? '已批准 · 新密码已生效' : (r.isPending ? '待审批' : '已驳回');
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: r.isPending ? const Color(0xFFF0AA2C).withOpacity(0.45) : Colors.white12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.lock_reset_outlined, size: 18, color: sc),
            const SizedBox(width: 8),
            Expanded(child: Text(r.userName, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: sc.withOpacity(0.14), borderRadius: BorderRadius.circular(6)), child: Text(st, style: TextStyle(fontSize: 10, color: sc))),
          ]),
          const SizedBox(height: 6),
          Text('联系电话：${r.phone.isEmpty ? "—" : r.phone}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
          if (r.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('申请说明：${r.reason}', style: const TextStyle(fontSize: 11, color: Colors.white54, height: 1.4)),
          ],
          Text('申请时间：$_fmt(r.appliedAt)', style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
          const SizedBox(height: 10),
          if (r.isPending) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.04), borderRadius: BorderRadius.circular(9)),
              child: Text('申请的新密码：${r.newPassword}', style: const TextStyle(fontSize: 12, color: Color(0xFF8FBBFF), fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FilledButton(onPressed: () => _ask('resetApprove', r.id, r.userName), style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573), minimumSize: const Size(0, 40)), child: const Text('✓ 批准并生效'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: () => _ask('resetReject', r.id, r.userName), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80)), minimumSize: const Size(0, 40)), child: const Text('✗ 驳回'))),
            ]),
            if (_confirmKind == 'resetApprove' && _confirmId == r.id) ...[
              const SizedBox(height: 8),
              _confirmBar(context, '批准后「${r.userName}」的密码会立即改为上面申请的新密码，确定吗？', () {
                final ok = store.reviewPasswordReset(r.id, true);
                _cancel(); _toast(ok ? '已批准，${r.userName} 的新密码生效' : '审批失败，请重试');
              }, label: '确认批准'),
            ],
            if (_confirmKind == 'resetReject' && _confirmId == r.id) ...[
              const SizedBox(height: 8),
              _confirmBar(context, '驳回后本次重置申请作废，${r.userName} 的密码不变。确定吗？', () {
                final ok = store.reviewPasswordReset(r.id, false, note: '管理员驳回');
                _cancel(); _toast(ok ? '已驳回 ${r.userName} 的重置申请' : '审批失败，请重试');
              }, label: '确认驳回'),
            ],
          ] else
            Text('审批：${r.reviewedBy.isEmpty ? "—" : r.reviewedBy} · $_fmt(r.reviewedAt)', style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
        ]),
      );
    });
  }

  String _fmt(String iso) {
    if (iso.isEmpty) return '—';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  // ---------- ④ 工单删除 ----------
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
        confirm: _confirmKind == 'task' && _confirmId == t.id ? _confirmBar(context, '删除后该巡视工单及流转记录将永久消失。确定吗？', () { store.deleteTask(t.id).then((ok) { _cancel(); _toast(ok ? '巡视工单已删除' : '云端未响应，删除未生效请重试'); }); }) : null,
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
        confirm: _confirmKind == 'order' && _confirmId == o.id ? _confirmBar(context, '删除后该派工单及处理记录将永久消失。确定吗？', () { store.deleteWorkOrder(o.id).then((ok) { _cancel(); if (ok) _toast('派工单已删除'); }); }) : null,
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
  Widget _confirmBar(BuildContext context, String text, VoidCallback onConfirm, {String label = '确认删除'}) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.6))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('⚠️ $text', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), height: 1.4)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: FilledButton(onPressed: onConfirm, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), minimumSize: const Size(0, 36)), child: Text(label, style: const TextStyle(fontSize: 12)))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: _cancel, style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white24), minimumSize: const Size(0, 36)), child: const Text('取消', style: TextStyle(fontSize: 12)))),
          ]),
        ]),
      );
}
