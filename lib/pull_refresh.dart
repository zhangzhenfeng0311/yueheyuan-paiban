/// 通用下拉刷新：下拉 → 先推本地再拉云端 → 顶部提示"已刷新"
/// 只包一层 RefreshIndicator，不改变原有滚动结构，避免破坏各页布局。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'store.dart';

class PullRefresh extends StatelessWidget {
  final Widget child;
  final String message;

  const PullRefresh({super.key, required this.child, this.message = '数据已刷新'});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        final store = context.read<AppStore>();
        await store.syncNow();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
        );
      },
      color: const Color(0xFFD4302B),
      backgroundColor: const Color(0xFF1A1D24),
      child: child,
    );
  }
}
