/// 模块选择入口：两个系统分别进入，按当前用户权限显示
/// ① 社区物业日常巡视派单系统  ② 物业内部派单系统

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import 'home_page.dart';
import 'admin_page.dart';
import 'profile_page.dart';
import '../internal/internal_home_page.dart';
import '../special/special_home_page.dart';
import '../vehicle/vehicle_home_page.dart';
import '../branch/branch_home_page.dart';
import '../branch/specialops_list_page.dart';
import '../branch/specialops_constants.dart';
import '../branch/specialops_detail_page.dart';
import '../branch/zhiwei_dispatch_page.dart';
import '../gov/gov_list_page.dart';
import '../pull_refresh.dart';

class ModuleGatePage extends StatelessWidget {
  const ModuleGatePage({super.key});

  /// 待审批红条：按「最近一条审批」的类型直达对应界面，不再一律进系统管理
  void _openApproval(BuildContext context, AppStore store) {
    final kind = store.pendingApprovalKind;
    if (kind == 'specialop') {
      final ops = store.specialOps.where((s) => s.status == soPending).toList();
      // 优先定位红条上显示的那张单，找不到就取最新一张待审批单
      final hit = ops.where((s) => s.permitNo == store.pendingApprovalTitle).toList();
      final target = hit.isNotEmpty ? hit.first : (ops.isNotEmpty ? ops.last : null);
      if (target != null) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => SpecialOpDetailPage(id: target.id)));
        return;
      }
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SpecialOpsListPage()));
      return;
    }
    // 密码重置直达「密码重置」tab；新人注册或未知类型落「待审核」tab
    Navigator.push(context, MaterialPageRoute(builder: (_) => AdminPage(initialTab: kind == 'reset' ? 2 : 0)));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final me = store.me;
    final patrolCount = store.tasks.where((t) => t.status == stActing || t.status == stSubmitted).length;
    final internalCount = store.workOrders.where((o) => o.status == woPending || o.status == woDone).length;
    final specialCount = store.specialTickets.where((s) => s.status == stActing || s.status == stSubmitted).length;
    final hazardOpen = store.fireHazards.where((h) => h.isOpen).length;
    final soPendingCount = store.specialOps.where((s) => s.status == soPending).length;
    // 秩维标准作业：派给我的待办（负责人视角）
    final zhiweiTodo = store.zhiweiDispatches.where((d) => d.assigneeId == me.id && d.needsAction).length;
    final isZhiwei = me.dept == 'zhiwei';
    // 综合治理台账入口已隐藏（模块代码保留，仅首页不显示卡片）
    // final govCount = store.govTickets.length;

    return Scaffold(
      body: PullRefresh(message: '首页数据已刷新', child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 34, 20, 30),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFF7D1A17), Color(0xFFB32620), Color(0xFF8A1F1B)]),
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(26), bottomRight: Radius.circular(26)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // 标题行右侧：版本号（用户指定位置，截图红框处）
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Expanded(child: Text('悦和园 · 物业派单工作台', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white))),
                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(8)), child: Text(kAppVersion, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white))),
              ]),
              const SizedBox(height: 6),
              const Text('请选择要使用的系统', style: TextStyle(fontSize: 12.5, color: Colors.white70)),
              const SizedBox(height: 18),
              Row(children: [
                // 点头像/姓名 → 个人中心（我涉及的工单 / 密码 / 部门 / 电话 / 提示音试听）
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilePage())),
                  child: Row(children: [
                    Container(width: 34, height: 34, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.person, color: Colors.white, size: 18)),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${me.name} · ${deptLabel(me.dept)}', style: const TextStyle(fontSize: 13, color: Colors.white)),
                      Text(me.isSuperAdmin ? '超级管理员（最高权限）' : (me.isAdmin ? '系统管理员' : '执行人'), style: const TextStyle(fontSize: 11, color: Colors.white60)),
                    ]),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right, size: 16, color: Colors.white70),
                  ]),
                ),
                const Spacer(),
                // 退出登录：回到身份入口页，普通用户也能切换身份
                GestureDetector(
                  onTap: () {
                    store.logout();
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已退出，可重新选择身份')));
                  },
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(9)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.logout, size: 13, color: Colors.white), SizedBox(width: 4), Text('退出', style: TextStyle(fontSize: 11, color: Colors.white))])),
                ),
              ]),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilePage())),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.white.withOpacity(0.14), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white30)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.person_outline, size: 13, color: Colors.white), SizedBox(width: 5), Text('个人中心：我的工单 / 改密码 / 改部门 / 试听提示音', style: TextStyle(fontSize: 10.5, color: Colors.white))])),
              ),
            ]),
          ),
        ),
        // 管理员待审核提醒：常驻红条（只要云端还有没处理的申请就一直显示，不依赖响铃）
        if (store.isAdmin && store.pendingApprovalCount > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: GestureDetector(
                onTap: () => _openApproval(context, store),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0AA2C).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.6)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.fact_check_outlined, size: 16, color: Color(0xFFF0AA2C)),
                      const SizedBox(width: 7),
                      Expanded(child: Text('待你审批 ${store.pendingApprovalCount} 项', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFF4D9A4)))),
                      const Icon(Icons.chevron_right, size: 16, color: Color(0xFFF0AA2C)),
                    ]),
                    const SizedBox(height: 5),
                    Text([
                      if (store.pendingRegCount > 0) '新人注册 ${store.pendingRegCount}',
                      if (store.pendingResetCount > 0) '密码重置 ${store.pendingResetCount}',
                      if (store.pendingOpApprovalCount > 0) '特种作业 ${store.pendingOpApprovalCount}',
                    ].join(' · '), style: const TextStyle(fontSize: 11, color: Color(0xFFF4D9A4))),
                    if (store.pendingApprovalTitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('最近：${store.pendingApprovalTitle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        // 新派单提醒：轮询发现派给自己的单后响铃，这里显示内联红条（不是弹窗）
        if (store.newOrderBadge > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD4302B).withOpacity(0.13),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.55)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.notifications_active, size: 16, color: Color(0xFFFF8A80)),
                    const SizedBox(width: 7),
                    Expanded(child: Text('你有 ${store.newOrderBadge} 条新提醒', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFFFCDD2)))),
                  ]),
                  const SizedBox(height: 5),
                  Text([
                    if (store.newOrderTaskCount > 0) '新巡视单 ${store.newOrderTaskCount}',
                    if (store.newOrderOrderCount > 0) '新内部单 ${store.newOrderOrderCount}',
                    if (store.newVerifyCount > 0) '待你验收/复查 ${store.newVerifyCount}',
                    if (store.newReturnedCount > 0) '被退回/打回 ${store.newReturnedCount}',
                  ].join(' · '), style: const TextStyle(fontSize: 11, color: Color(0xFFFFCDD2))),
                  if (store.newOrderTitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('最近：${store.newOrderTitle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white60)),
                  ],
                  const SizedBox(height: 10),
                  Row(children: [
                    if (store.newOrderTaskCount > 0 && me.canUse(modPatrol))
                      Expanded(child: OutlinedButton.icon(
                        onPressed: () {
                          store.clearNewOrderTask();
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const HomePage()));
                        },
                        icon: const Icon(Icons.fact_check_outlined, size: 14),
                        label: Text('看巡视单 ${store.newOrderTaskCount}'),
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFFCDD2), side: const BorderSide(color: Color(0xFFD4302B)), padding: const EdgeInsets.symmetric(vertical: 6), textStyle: const TextStyle(fontSize: 11)),
                      )),
                    if (store.newOrderTaskCount > 0 && store.newInternalBadge > 0) const SizedBox(width: 8),
                    if (store.newInternalBadge > 0 && me.canUse(modInternal))
                      Expanded(child: OutlinedButton.icon(
                        onPressed: () {
                          store.clearNewOrderOrder();
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const InternalHomePage()));
                        },
                        icon: const Icon(Icons.build_outlined, size: 14),
                        label: Text('看内部单 ${store.newInternalBadge}'),
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFFCDD2), side: const BorderSide(color: Color(0xFFD4302B)), padding: const EdgeInsets.symmetric(vertical: 6), textStyle: const TextStyle(fontSize: 11)),
                      )),
                    const Spacer(),
                    IconButton(
                      onPressed: store.clearNewOrderBadge,
                      icon: const Icon(Icons.check_circle_outline, size: 18, color: Colors.white54),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: '全部标为已读',
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              // 秩维部负责人专属入口：直接进「我的任务」（水印执行 + 验收回执）
              if (isZhiwei) ...[
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ZhiweiDispatchPage(
                    project: me.visibleBranchProjectKeys().isNotEmpty ? me.visibleBranchProjectKeys().first : 'yueheyuan',
                  ))),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF1FB573).withOpacity(0.6))),
                    child: Row(children: [
                      Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.18), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.shield_outlined, color: Color(0xFF1FB573), size: 25)),
                      const SizedBox(width: 14),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('秩维标准作业 · 我的任务', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                        const SizedBox(height: 6),
                        const Text('按二级标准执行 → 水印拍照留痕 → 提交验收', style: TextStyle(fontSize: 11, color: Colors.white54, height: 1.4)),
                        const SizedBox(height: 8),
                        Row(children: [
                          Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: const BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.all(Radius.circular(6))), child: Text('待执行 $zhiweiTodo', style: const TextStyle(fontSize: 10.5, color: Color(0xFF1FB573)))),
                          const Spacer(),
                          const Text('进入 →', style: TextStyle(fontSize: 11, color: Color(0xFF1FB573))),
                        ]),
                      ])),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
              ],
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
              const SizedBox(height: 14),
              _moduleCard(
                context, store, modSpecial,
                icon: Icons.assignment_outlined,
                title: '专项治理台账',
                desc: '违停 / 非机动车 / 堆物 / 群租 / 违建 · 登记 → 处置 → 复查闭环',
                count: specialCount, countLabel: '待办',
                color: const Color(0xFF1FB573),
              ),
              const SizedBox(height: 14),
              _moduleCard(
                context, store, modVehicle,
                icon: Icons.directions_car_outlined,
                title: '车辆管理',
                desc: '机动车 / 非机动车两个独立台账 · 各自查询、导入、导出 Excel',
                count: store.vehicles.length + store.nonmotorVehicles.length, countLabel: '在册车',
                color: const Color(0xFF3D8BF2),
              ),
              const SizedBox(height: 14),
              _moduleCard(
                context, store, modBranch,
                icon: Icons.local_fire_department_outlined,
                title: '分公司管理',
                desc: '6 项目消防履职打卡 · 隐患派单 → 整改 → 复核签字闭环',
                count: hazardOpen, countLabel: '未闭环隐患',
                color: const Color(0xFFE85C5C),
              ),
              const SizedBox(height: 14),
              _moduleCard(
                context, store, modSpecialOps,
                icon: Icons.engineering_outlined,
                title: '特种作业审批',
                desc: '各项目申报 → 管理员核验资料批复 → 施工 → 完工验收（未批不得施工）',
                count: soPendingCount, countLabel: '待批复',
                color: const Color(0xFF8E44AD),
              ),
              // 综合治理台账：入口卡已隐藏（用户未要求该模块，v15.1 误加的空壳）
              // 模块代码全部保留，将来要用只需取消下面这段注释 + govCount 那行注释。
              // if (me.isSuperAdmin) ...[
              //   const SizedBox(height: 14),
              //   _moduleCard(
              //     context, store, modGov,
              //     icon: Icons.category_outlined,
              //     title: '综合治理台账',
              //     desc: '画布+工单台账 7 类治理工单向单镜像 · 一键导入 / 全字段 + 照片留痕',
              //     count: govCount, countLabel: '在册治理单',
              //     color: const Color(0xFFC0392B),
              //   ),
              // ],
            ]),
          ),
        ),
        // 两个管理入口已移入「个人中心 → 管理员专区」，仅管理员可见；此处不再单独显示
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        const SliverToBoxAdapter(child: Center(child: Text('多人协同版 · 数据云端同步', style: TextStyle(fontSize: 11, color: Colors.white38)))),
        const SliverToBoxAdapter(child: SizedBox(height: 30)),
      ])),
    );
  }

  Widget _moduleCard(BuildContext context, AppStore store, String mod, {
    required IconData icon, required String title, required String desc,
    required int count, required String countLabel, required Color color,
  }) {
    // 六个模块逐个独立授权；管理员默认全通（canUse 内部处理）
    final allowed = store.me.canUse(mod);
    return _ModuleCard(
      allowed: allowed, approved: store.me.approved,
      icon: icon, title: title, desc: desc, count: count, countLabel: countLabel, color: color,
      onTap: () {
        if (!store.me.approved) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('账号尚未通过系统管理员审核，暂时不能使用')));
          return;
        }
        if (!allowed) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前账号没有该系统的使用权限，请联系系统管理员开通')));
          return;
        }
        // 延迟 200ms 再跳页，让按下高亮动画播完（否则瞬间跳页看不到反馈）
        Future.delayed(const Duration(milliseconds: 200), () {
          if (!context.mounted) return;
          Navigator.push(context, MaterialPageRoute(builder: (_) {
            if (mod == modInternal) return const InternalHomePage();
            if (mod == modSpecial) return const SpecialHomePage();
            if (mod == modVehicle) return const VehicleHomePage();
            if (mod == modBranch) return const BranchHomePage();
            if (mod == modSpecialOps) return const SpecialOpsListPage();
            if (mod == modGov) return const GovListPage();
            return const HomePage();
          }));
        });
      },
    );
  }
}

/// 模块卡片：低调高级的按压反馈（按下微缩 + 边框提亮 + 柔和光晕 + 图标轻放大 + 箭头位移）
class _ModuleCard extends StatefulWidget {
  final bool allowed;
  final bool approved;
  final IconData icon;
  final String title;
  final String desc;
  final int count;
  final String countLabel;
  final Color color;
  final VoidCallback onTap;
  const _ModuleCard({
    super.key,
    required this.allowed, required this.approved,
    required this.icon, required this.title, required this.desc,
    required this.count, required this.countLabel, required this.color,
    required this.onTap,
  });

  @override
  State<_ModuleCard> createState() => _ModuleCardState();
}

class _ModuleCardState extends State<_ModuleCard> {
  bool _pressed = false;
  bool _flash = false; // 点击后保持高亮一小段，确保人眼能看到反馈
  bool get _active => _pressed || _flash;

  void _onTapUp(_) {
    setState(() { _pressed = false; _flash = true; });
    Future.delayed(const Duration(milliseconds: 280), () {
      if (mounted) setState(() => _flash = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final allowed = widget.allowed;
    final c = widget.color;
    final on = allowed && _active;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: _onTapUp,
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _active ? 0.972 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            // 按下时整卡泛起主题色微光（明显但不高调）
            color: on ? c.withOpacity(0.13) : (allowed ? const Color(0xFF1A1D24) : const Color(0xFF14161B)),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: allowed ? c.withOpacity(on ? 1.0 : 0.55) : Colors.white10,
              width: on ? 1.8 : 1.0,
            ),
            boxShadow: on
              ? [BoxShadow(color: c.withOpacity(0.34), blurRadius: 26, spreadRadius: 2)]
              : [],
          ),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: _active ? 54 : 48,
              height: _active ? 54 : 48,
              decoration: BoxDecoration(
                color: (allowed ? c : Colors.grey).withOpacity(_active ? 0.34 : 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(widget.icon, color: allowed ? c : Colors.white30, size: _active ? 29 : 25),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(widget.title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: allowed ? Colors.white : Colors.white38))),
                if (!allowed) const SizedBox(width: 6),
                if (!allowed) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)), child: Text(widget.approved ? '无权限' : '待审核', style: const TextStyle(fontSize: 10, color: Colors.white38))),
              ]),
              const SizedBox(height: 6),
              Text(widget.desc, style: const TextStyle(fontSize: 11, color: Colors.white54, height: 1.4)),
              const SizedBox(height: 8),
              Row(children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)), child: Text('${widget.countLabel} ${widget.count}', style: TextStyle(fontSize: 10.5, color: allowed ? c : Colors.white38))),
                const Spacer(),
                AnimatedSlide(
                  offset: on ? const Offset(0.10, 0) : Offset.zero,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: Text(allowed ? '进入 →' : '不可进入', style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w700 : FontWeight.normal, color: allowed ? c : Colors.white30)),
                ),
              ]),
            ])),
          ]),
        ),
      ),
    );
  }
}

/// 账号与权限管理已并入「系统管理」（AdminPage 四 tab：新人审核 / 人员授权删人 / 密码重置 / 删单）
/// 注册入口在登录页；原“点名字切换身份”与“必须用户名+密码登录”冲突，已移除。
