/// 分公司 6 项目授权开关网格（管理员「人员管理」页专用）
/// 给每个非管理员用户设置可见的分公司项目范围（例如只开悦和园）。
/// 勾选 = 该用户可见该项目；空集合 = 未配置 = 仅悦和园本部可见（11-25 越权修复兜底，不再全通）。
/// 改完即时调 store.setBranchProjects 同步云端。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../branch/branch_constants.dart';

class BranchPermChips extends StatelessWidget {
  final AppUser user;
  const BranchPermChips({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final canEdit = store.isAdmin && !user.isAdmin; // 管理员账号自身不改（始终全通）
    // 开通分公司模块才显示项目开关（没开分公司模块的人无需配项目）
    if (!user.canUse(modBranch)) return const SizedBox.shrink();

    final selected = <String>{...user.branchProjects};
    // 管理员始终全通（models.canSeeBranchProject 里 isAdmin 直接 true），显示 6 项全勾
    final isAdminUser = user.isAdmin;
    // 非管理员：未配置（空）= 安全兜底，仅悦和园本部可见，视觉默认只勾 yueheyuan
    final allOn = !isAdminUser && user.branchProjects.isEmpty;
    bool isOn(String key) {
      if (isAdminUser) return true;              // 管理员：6 个项目全部可见
      return allOn ? key == 'yueheyuan' : selected.contains(key);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('分公司项目权限', style: TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(width: 8),
          // 管理员全通；其余按配置，空=仅本部（11-25 越权修复兜底）
          Text(isAdminUser
              ? '全部项目 · 管理员全通'
              : (user.branchProjects.isEmpty
                  ? '仅悦和园本部'
                  : '已开通 ${user.branchProjects.length} 个'),
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF6EE0AC))),
          const Spacer(),
          // 快捷：全开（6 个全勾 = 存空集合 = 全通）
          if (canEdit) ...[
            TextButton(onPressed: () => store.setBranchProjects(user.id, projects: kBranchProjects.map((p) => p.key).toList()),
                child: const Text('全开', style: TextStyle(fontSize: 11, color: Color(0xFF6EE0AC)))),
          ],
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 7, runSpacing: 7, children: [
          for (final p in kBranchProjects)
            _chip(
              p.name,
              isOn(p.key),
              canEdit ? () {
                // 基于「当前有效集合」翻转：未配置(空)视为仅悦和园本部选中，勾选本部=取消
                // 全开→6 个全勾时存空集合（=全通），与「全清」语义区分
                final effective = allOn
                    ? {'yueheyuan'}
                    : <String>{...user.branchProjects};
                if (effective.contains(p.key)) {
                  effective.remove(p.key);
                } else {
                  effective.add(p.key);
                }
                store.setBranchProjects(
                  user.id,
                  projects: effective.length == kBranchProjects.length ? const [] : effective.toList(),
                );
              } : null,
            ),
        ]),
      ]),
    );
  }

  Widget _chip(String label, bool on, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: on ? const Color(0xFF1FB573).withOpacity(0.16) : Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? const Color(0xFF1FB573) : Colors.white12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(on ? Icons.check_circle : Icons.radio_button_unchecked, size: 12, color: on ? const Color(0xFF6EE0AC) : Colors.white38),
            const SizedBox(width: 4),
            Text('$label ${on ? "✓" : "✗"}', style: TextStyle(fontSize: 10.5, color: on ? const Color(0xFF6EE0AC) : Colors.white38)),
          ]),
        ),
      );
}
