import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'theme.dart';
import 'store.dart';
import 'crash_report.dart';
import 'launch_page.dart';
import 'pages/login_page.dart';
import 'pages/register_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 注意：不内嵌百度地图 SDK——其 Flutter 插件 native 核心类在本工程打包环境下
  // 未进 dex，插件一注册就崩（表现为"屡次停止运行"）。员工轨迹改为
  // 「列表 + 一键跳转百度地图网页版」，零 SDK 依赖，App 启动绝不会被地图拖垮。
  // Provider 必须放在 MyApp 外层：MyApp 的生命周期监听要读 AppStore，
  // 放在 build 里面创建的话外层读不到，会导致启动直接白屏/灰屏。
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppStore()..load(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  AppStore? _store;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 诊断：若上次启动崩溃过，首帧后弹出崩溃栈（仅诊断版保留，可复制文本发我）
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowCrash());
  }

  Future<void> _maybeShowCrash() async {
    final crash = await CrashReport.read();
    if (crash == null || crash.trim().isEmpty || !mounted) return;
    await CrashReport.clear();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('上次崩溃日志', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(crash, style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('知道了'))],
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store ??= context.read<AppStore>();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final store = _store;
    if (store == null) return;
    if (state == AppLifecycleState.resumed) {
      // 回前台：确保轮询在跑，并恢复员工位置上报
      store.startIncomingPolling();
    } else if (state == AppLifecycleState.paused) {
      // 退后台：启动静默前台保活服务，保持消息轮询与新单语音提醒
      store.enterBackground();
    } else if (state == AppLifecycleState.detached) {
      // 真正销毁：停轮询、停位置、停保活服务
      store.stopIncomingPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store?.stopIncomingPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navKey,
      title: '悦和园社区物业日常巡查派单系统',
      debugShowCheckedModeBanner: false,
      // 全局中文化：日期/时间选择器等系统 Material 弹窗（年月日、几点几分、确定/取消）
      // 默认英文，挂上中文 Localizations 后全 App 自动中文。
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(),
      home: const LaunchPage(),
    );
  }
}

/// 全局路由表（供各页面 navigate 使用）
final routes = <String, WidgetBuilder>{
  '/login': (_) => const LoginPage(),
  '/register': (_) => const RegisterPage(),
};
