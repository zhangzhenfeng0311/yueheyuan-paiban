import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'theme.dart';
import 'store.dart';
import 'pages/login_page.dart';
import 'pages/register_page.dart';
import 'pages/module_gate_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppStore()..load(),
      child: MaterialApp(
        title: '悦和园社区物业日常巡查派单系统',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const AppGate(),
      ),
    );
  }
}

/// 启动门：数据加载完成后决定去登录页还是首页
class AppGate extends StatelessWidget {
  const AppGate({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    if (!store.loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: Color(0xFFD4302B))),
      );
    }
    // 启动先进模块选择页，按当前用户权限进入两个系统之一
    return const ModuleGatePage();
  }
}

/// 全局路由表（供各页面 navigate 使用）
final routes = <String, WidgetBuilder>{
  '/login': (_) => const LoginPage(),
  '/register': (_) => const RegisterPage(),
};
