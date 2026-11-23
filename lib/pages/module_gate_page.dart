/// 模块选择入口：两个系统分别进入，按当前用户权限显示
/// ① 社区物业日常巡视派单系统  ② 物业内部派单系统

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import 'home_page.dart';
import 'register_page.dart';
import 'admin_page.dart';
import '../internal/internal_home_page.dart';

class ModuleGatePage extends StatelessWidget {
  const ModuleGatePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final patrolCount = store.tasks.where((t) => t.status == stActing || t.status == stSubmitted).length;
    final internalCount = store.workOrders.where((o) => o.status == woPending || o.status == woDone).length;

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 34, 20, 30),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFF7D1A17), Color(0xFFB32620), Color(0xFF8A1F1B)]),
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(26), bottomRight: Radius.circular(26)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('悦和园 · 物业派单工作台', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 6),
              const Text('请选择要使用的系统', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
              const SizedBox(height: 18),
              Row(children: [
                Container(width: 34, height: 34, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.person, color: Colors.white, size: 18)),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${me.name} · ${deptLabel(me.dept)}', style: const TextStyle(fontSize: 13, color: Colors.white)),
                  Text(me.isAdmin ? '系统管理员（最高权限）' : '执行人', style: const TextStyle(fontSize: 11, color: Colors.white60)),
                ]),
              ]),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              _moduleCard(
                context, store, modPatrol,
                icon: Icons.fact_check_outlined,
                title: '社区物业日常巡视派单系统',
                desc: '巡视发现问题 → 拍照建档 → 派单 → 执行 → 复查销项',
                count: patrolCount, countLabel: '待处理',
                color: const Color(0xFFD4302B),
              ),
              const SizedBox(height: 14),
              _moduleCard(
                context, store, modInternal,
                icon: Icons.build_outlined,
                title: '物业内部派单系统',
                desc: '客服开派工单 → 接单 → 到场 → 完工 → 开单人验收',
                count: internalCount, countLabel: '待办',
                color: const Color(0xFF3D8BF2),
              ),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              if (store.isAdmin) ...[
                FilledButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPage())),
                  icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                  label: const Text('系统管理（新人审核 / 删人 / 授权 / 删单）'),
                  style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 46), backgroundColor: const Color(0xFFD4302B)),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountEntryPage())),
                icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                label: const Text('账号与权限管理（注册 / 切换身份）'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 46), side: BorderSide(color: Colors.white24), foregroundColor: Colors.white),
              ),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 30)),
        const SliverToBoxAdapter(child: Center(child: Text('试用版 · 数据仅存本机', style: TextStyle(fontSize: 11, color: Colors.white38)))),
        const SliverToBoxAdapter(child: SizedBox(height: 30)),
      ]),
    );
  }

  Widget _moduleCard(BuildContext context, AppStore store, String mod, {
    required IconData icon, required String title, required String desc,
    required int count, required String countLabel, required Color color,
  }) {
    final allowed = store.me.canUse(mod);
    return GestureDetector(
      onTap: () {
        if (!store.me.approved) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('账号尚未通过系统管理员审核，暂时不能使用')));
          return;
        }
        if (!allowed) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前账号没有该系统的使用权限，请联系系统管理员开通')));
          return;
        }
        Navigator.push(context, MaterialPageRoute(builder: (_) => mod == modInternal ? const InternalHomePage() : const HomePage()));
      },
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: allowed ? const Color(0xFF1A1D24) : const Color(0xFF14161B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: allowed ? color.withOpacity(0.55) : Colors.white10),
        ),
        child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: (allowed ? color : Colors.grey).withOpacity(0.18), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: allowed ? color : Colors.white30, size: 25)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: allowed ? Colors.white : Colors.white38))),
              if (!allowed) const SizedBox(width: 6),
              if (!allowed) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)), child: Text(store.me.approved ? '无权限' : '待审核', style: const TextStyle(fontSize: 10, color: Colors.white38))),
            ]),
            const SizedBox(height: 6),
            Text(desc, style: const TextStyle(fontSize: 11, color: Colors.white54, height: 1.4)),
            const SizedBox(height: 8),
            Row(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)), child: Text('$countLabel $count', style: TextStyle(fontSize: 10.5, color: allowed ? color : Colors.white38))),
              const Spacer(),
              Text(allowed ? '进入 →' : '不可进入', style: TextStyle(fontSize: 11, color: allowed ? color : Colors.white30)),
            ]),
          ])),
        ]),
      ),
    );
  }
}

/// 账号与权限管理：复用"我的"页，但顶层带返回按钮回到模块选择
class AccountEntryPage extends StatelessWidget {
  const AccountEntryPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('账号与权限管理'), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context))),
      body: const AccountBody(),
    );
  }
}

/// 抽出来的账号管理内容（与"我的"页共用），供模块选择页和模块内"我的"调用
class AccountBody extends StatelessWidget {
  const AccountBody({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    return ListView(padding: const EdgeInsets.all(14), children: [
      Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF3D8BF2).withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF3D8BF2).withOpacity(0.3))), child: Text(me.isAdmin ? '系统管理员可给每位人员设置两个系统的入口权限；新人注册后须在「系统管理」里审核通过才能使用。' : '你当前可使用的系统由系统管理员设置。下方为演示用身份切换。', style: const TextStyle(fontSize: 12, color: Color(0xFFA9CCFF)))),
      const SizedBox(height: 14),
      const Text('人员与权限', style: TextStyle(fontSize: 14, color: Colors.white70)),
      const SizedBox(height: 8),
      ...store.users.map((u) => _userTile(context, store, u, me)),
      const SizedBox(height: 10),
      FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _RegisterWithPermPage())), child: const Text('＋ 新人注册（提交后需管理员审核）')),
      const SizedBox(height: 24),
    ]);
  }

  Widget _userTile(BuildContext context, AppStore store, AppUser u, AppUser me) {
    final on = u.id == me.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? const Color(0xFFFFB3AE).withOpacity(0.6) : Colors.white12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
          dense: true, contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.person_outline, size: 18, color: on ? const Color(0xFFFFB3AE) : Colors.white38),
          title: Row(children: [
            Text(u.name, style: TextStyle(fontSize: 13, color: on ? const Color(0xFFFFB3AE) : Colors.white)),
            if (on) const Text(' 当前', style: TextStyle(fontSize: 10, color: Color(0xFFFFB3AE))),
          ]),
          subtitle: Text('${deptLabel(u.dept)}${u.phone.isNotEmpty ? ' · ${u.phone}' : ''}${u.approved ? '' : ' · 待审核'}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
          trailing: on ? null : (u.approved ? TextButton(onPressed: () { store.switchUser(u.id); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已切换为 ${u.name}'))); }, child: const Text('切换')) : const Text('待审核', style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C)))),
        ),
        Row(children: [
          _permChip('巡视派单', u.permPatrol, store.me.isAdmin ? () => store.setPermissions(u.id, permPatrol: !u.permPatrol, permInternal: u.permInternal) : null),
          const SizedBox(width: 8),
          _permChip('内部派单', u.permInternal, store.me.isAdmin ? () => store.setPermissions(u.id, permPatrol: u.permPatrol, permInternal: !u.permInternal) : null),
        ]),
      ]),
    );
  }

  Widget _permChip(String label, bool on, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: on ? const Color(0xFF1FB573).withOpacity(0.16) : Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? const Color(0xFF1FB573) : Colors.white12)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(on ? Icons.check_circle : Icons.radio_button_unchecked, size: 12, color: on ? const Color(0xFF6EE0AC) : Colors.white38), const SizedBox(width: 4), Text('$label ${on ? "✓" : "✗"}', style: TextStyle(fontSize: 10.5, color: on ? const Color(0xFF6EE0AC) : Colors.white38))])),
      );
}

/// 注册页封装：带返回按钮，提交后回退
class _RegisterWithPermPage extends StatelessWidget {
  const _RegisterWithPermPage();
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('新人注册')), body: const RegisterPageBody());
  }
}
