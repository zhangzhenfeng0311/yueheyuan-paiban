/// 启动动画页：3 秒「综合工作台」玻璃拟态中枢开场
/// 复刻参考视觉：深蓝压场 + 玻璃中枢面板 + 四象限派单卡片 + 中央调度节点 + 霓虹连线
/// + 标题「综合工作台 / 统一派单·高效协同·智能调度」逐层点亮。
/// 作为 MaterialApp home：数据加载完成前保持占位，加载完成触发 2s 开场，
/// 播完自动切入模块选择页。控制器由页面 State 持有，整段生命周期只播一次。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'store.dart';
import 'pages/entry_page.dart';
import 'pages/module_gate_page.dart';

class LaunchPage extends StatefulWidget {
  const LaunchPage({super.key});

  @override
  State<LaunchPage> createState() => _LaunchPageState();
}

class _LaunchPageState extends State<LaunchPage> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  bool _played = false;

  // 逐层点亮的曲线（3s 版本，各段拉开节奏）：面板(0-0.5s)→连线(0.3-1.8s)→标题(1.0-2.4s)→扫光全程
  late final Animation<double> _panel = CurvedAnimation(parent: _c, curve: const Interval(0.0, 0.5, curve: Curves.easeOut));
  late final Animation<double> _net = CurvedAnimation(parent: _c, curve: const Interval(0.1, 0.6, curve: Curves.easeOut));
  late final Animation<double> _title = CurvedAnimation(parent: _c, curve: const Interval(0.35, 0.8, curve: Curves.easeIn));
  late final Animation<Offset> _rise = Tween(
    begin: const Offset(0, 18),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    if (store.loaded && !_played) {
      _played = true;
      _c.forward();
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        if (store.loaded && _c.isCompleted) {
          // 首次打开/已退出 → 身份入口（登录或注册）；已登录 → 直接进模块页
          return store.loggedIn ? const ModuleGatePage() : const EntryPage();
        }
        return _splash();
      },
    );
  }

  // ================= 启动画面 =================
  Widget _splash() {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.5,
            colors: [Color(0xFF12203A), Color(0xFF0B1220), Color(0xFF070A12)],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(flex: 1, child: Align(alignment: Alignment.center, child: _hub())),
              const SizedBox(height: 26),
              AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Opacity(
                  opacity: _title.value,
                  child: Transform.translate(
                    offset: _rise.value,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: const [
                      Text('综合工作台', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 6, shadows: [Shadow(color: Color(0xFF3D8BF2), blurRadius: 18, offset: Offset(0, 2))])),
                      SizedBox(height: 12),
                      Text('统一派单 · 高效协同 · 智能调度', style: TextStyle(fontSize: 13, color: Color(0xFFB9C7DA), letterSpacing: 3)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 30),
              // 底部进度扫光条
              SizedBox(
                width: 220,
                height: 3,
                child: ClipRect(
                  child: Stack(alignment: Alignment.center, children: [
                    Container(height: 3, color: Colors.white.withOpacity(0.10)),
                    AnimatedBuilder(
                      animation: _c,
                      builder: (context, _) => Transform.translate(
                        offset: Offset(_c.value * 220 - 70, 0),
                        child: Container(width: 70, height: 3, decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [Colors.transparent, Color(0xFF3D8BF2), Color(0xFFF0AA2C), Colors.transparent]),
                        )),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // 玻璃中枢面板：四象限派单卡片 + 中央调度节点 + 霓虹连线
  Widget _hub() {
    return FadeTransition(
      opacity: _panel,
      child: Container(
        width: 300,
        height: 250,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.14), width: 1),
          boxShadow: [
            BoxShadow(color: const Color(0xFF3D8BF2).withOpacity(0.28), blurRadius: 34, spreadRadius: 2),
            BoxShadow(color: const Color(0xFF1FB573).withOpacity(0.18), blurRadius: 24),
          ],
        ),
        child: Stack(children: [
          Positioned.fill(child: FadeTransition(opacity: _net, child: _network())),
          Positioned(left: 0, top: 0, child: _card(Icons.checklist, '巡查', const Color(0xFF6FCF97))),
          Positioned(right: 0, top: 0, child: _card(Icons.local_fire_department, '消防', const Color(0xFFF0AA2C))),
          Positioned(left: 0, bottom: 0, child: _card(Icons.assignment, '派单', const Color(0xFF3D8BF2))),
          Positioned(right: 0, bottom: 0, child: _card(Icons.report, '台账', const Color(0xFFE85C5C))),
          Center(child: FadeTransition(opacity: _net, child: _centerNode())),
        ]),
      ),
    );
  }

  Widget _card(IconData icon, String label, Color c) {
    return Container(
      width: 104,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.withOpacity(0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withOpacity(0.45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(height: 7),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white)),
        const SizedBox(height: 5),
        _bar(c), _bar(c, 0.6), _bar(c, 0.35),
      ]),
    );
  }

  Widget _bar(Color c, [double w = 1.0]) => Container(
        height: 4,
        margin: const EdgeInsets.only(bottom: 4),
        width: 78 * w,
        decoration: BoxDecoration(color: c.withOpacity(0.35), borderRadius: BorderRadius.circular(2)),
      );

  Widget _centerNode() {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: const Color(0xFF3D8BF2).withOpacity(0.6), blurRadius: 16, spreadRadius: 1)],
      ),
      child: const Center(child: Icon(Icons.hub, size: 26, color: Color(0xFF12203A))),
    );
  }

  Widget _network() => CustomPaint(painter: _NetPainter(), size: const Size(300, 250));
}

/// 中央节点 → 四个象限卡片的霓虹连线 + 光点
class _NetPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final dx = size.width / 4.5;
    final dy = size.height / 3.6;
    final corners = [
      Offset(c.dx - dx, c.dy - dy),
      Offset(c.dx + dx, c.dy - dy),
      Offset(c.dx - dx, c.dy + dy),
      Offset(c.dx + dx, c.dy + dy),
    ];
    final line = Paint()
      ..strokeWidth = 1.4
      ..color = const Color(0xFF3D8BF2).withOpacity(0.55);
    for (final p in corners) {
      canvas.drawLine(c, p, line);
      final dot = Paint()
        ..color = const Color(0xFFF0AA2C).withOpacity(0.9)
        ..isAntiAlias = true;
      canvas.drawCircle(p, 3.5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
