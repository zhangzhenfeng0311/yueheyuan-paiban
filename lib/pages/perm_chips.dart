/// 六模块授权开关网格（管理员授权页 / 账号管理页共用）
/// 每个模块独立开关，改完调 store.setPermissions 即时同步云端。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';

class PermChipsGrid extends StatelessWidget {
  final AppUser user;
  const PermChipsGrid({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final canEdit = store.isAdmin && !user.isAdmin; // 管理员账号自身不改（始终全通）
    return Wrap(spacing: 7, runSpacing: 7, children: [
      for (final m in kPermModules)
        _chip(
          m.title,
          user.canUse(m.code),
          canEdit
              ? () {
                  final p = Map<String, bool>.from(user.perms);
                  // 首次点按：用旧权限位初始化六模块，避免一次点击丢掉其它模块
                  if (p.isEmpty) {
                    for (final x in kPermModules) {
                      p[x.code] = x.code == modInternal ? user.permInternal : user.permPatrol;
                    }
                  }
                  p[m.code] = !(p[m.code] ?? false);
                  store.setPermissions(user.id, perms: p);
                }
              : null,
          Color(m.color),
        ),
    ]);
  }

  Widget _chip(String label, bool on, VoidCallback? onTap, Color color) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: on ? color.withOpacity(0.14) : Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? color : Colors.white12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(on ? Icons.check_circle : Icons.radio_button_unchecked, size: 12, color: on ? color : Colors.white38),
            const SizedBox(width: 4),
            Text('$label ${on ? "✓" : "✗"}', style: TextStyle(fontSize: 10.5, color: on ? color : Colors.white38)),
          ]),
        ),
      );
}
