/// 登录入口：必须输用户名 + 密码，不能点名字直接进
/// ① 已有账号 → 用户名/密码登录（须管理员审核通过）
/// ② 忘记密码 → 提交重置申请，管理员审批后新密码生效
/// ③ 新人 → 注册（提交后待审核）

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../store.dart';
import 'register_page.dart';
import 'forgot_password_page.dart';

class EntryPage extends StatefulWidget {
  const EntryPage({super.key});

  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _pwd = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pwd.dispose();
    super.dispose();
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void _login() {
    setState(() { _busy = true; _error = null; });
    final store = context.read<AppStore>();
    final err = store.login(_name.text, _pwd.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    _toast('登录成功');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final syncing = store.cloudStatus == 'syncing';

    return Scaffold(
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(22, 54, 22, 34),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF7D1A17), Color(0xFFB32620), Color(0xFF8A1F1B)]),
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 52, height: 52, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.hub, color: Colors.white, size: 28)),
                const SizedBox(height: 16),
                const Text('悦和园 · 社区物业派单工作台', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 8),
                const Text('请使用用户名和密码登录', style: TextStyle(fontSize: 13, color: Colors.white70)),
              ]),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.09), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.32))),
                  child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.info_outline, size: 16, color: Color(0xFFF0AA2C)),
                    SizedBox(width: 8),
                    Expanded(child: Text('新人请先注册，须系统管理员审核通过后才能登录；能看到哪些模块，由管理员逐个授权。忘记密码请在下方申请重置，管理员批准后方可使用新密码。', style: TextStyle(fontSize: 11.5, color: Color(0xFFF4D9A4), height: 1.45))),
                  ]),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('账号登录', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 14),
                    _field(controller: _name, hint: '用户名（姓名）', icon: Icons.person_outline),
                    const SizedBox(height: 12),
                    _field(
                      controller: _pwd,
                      hint: '密码',
                      icon: Icons.lock_outline,
                      obscure: _obscure,
                      suffix: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: Colors.white54),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(9), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.55))),
                        child: Text('⚠️ $_error', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), height: 1.4)),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy ? null : _login,
                      icon: const Icon(Icons.login, size: 18),
                      label: Text(_busy ? '登录中…' : '登 录'),
                      style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48), backgroundColor: const Color(0xFFD4302B)),
                    ),
                    const SizedBox(height: 10),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordPage())), child: const Text('忘记密码？申请重置', style: TextStyle(fontSize: 12, color: Color(0xFF8FBBFF)))),
                      Text(syncing ? '同步账号中…' : (store.isCloudOk ? '账号已同步' : '本地账号'), style: TextStyle(fontSize: 10.5, color: Colors.white38)),
                    ]),
                  ]),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterPage())),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('新人注册（提交后待管理员审核）'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48), side: const BorderSide(color: Color(0xFFD4302B)), foregroundColor: const Color(0xFFFFB3AE)),
                ),
                const SizedBox(height: 24),
                const Text('登录态按设备保存；数据云端同步', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white38)),
              ]),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 30)),
        ]),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffix,
  }) =>
      TextField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(fontSize: 14, color: Colors.white),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 12.5, color: Colors.white30),
          prefixIcon: Icon(icon, size: 18, color: Colors.white38),
          suffixIcon: suffix,
          filled: true,
          fillColor: const Color(0xFF101218),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white12)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white12)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Color(0xFFD4302B))),
        ),
      );
}
