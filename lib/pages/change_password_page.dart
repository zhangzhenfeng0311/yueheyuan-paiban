/// 修改当前登录账号密码：原密码 + 新密码，成功后更新本地与云端

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../store.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final TextEditingController _old = TextEditingController();
  final TextEditingController _new = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _old.dispose(); _new.dispose(); _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _error = null);
    if (_new.text != _confirm.text) {
      setState(() => _error = '两次输入的新密码不一致');
      return;
    }
    final err = context.read<AppStore>().changePassword(_old.text, _new.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('密码已修改，下次登录请用新密码')));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('修改密码')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF3D8BF2).withOpacity(0.09), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF3D8BF2).withOpacity(0.3))),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 16, color: Color(0xFF8FBBFF)),
              SizedBox(width: 8),
              Expanded(child: Text('修改后本地与云端同时更新，其他设备下次拉取数据时会同步新密码。若忘记密码，请在登录页走「忘记密码」申请，由系统管理员审批。', style: TextStyle(fontSize: 11.5, color: Color(0xFFA9CCFF), height: 1.45))),
            ]),
          ),
          const SizedBox(height: 18),
          _box('原密码 *', TextField(controller: _old, obscureText: _obscure, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('请输入当前密码', Icons.lock_outline))),
          _box('新密码 *', TextField(controller: _new, obscureText: _obscure, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('请输入新密码', Icons.lock_outline))),
          _box('确认新密码 *', TextField(controller: _confirm, obscureText: _obscure, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('再输入一次新密码', Icons.lock_outline, suffix: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: Colors.white54), onPressed: () => setState(() => _obscure = !_obscure))))),
          if (_error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.55))),
              child: Text('⚠️ $_error', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), height: 1.4)),
            ),
          const SizedBox(height: 18),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.save_outlined, size: 18), label: const Text('保存新密码'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), minimumSize: const Size(0, 48)))),
        ],
      ),
    );
  }

  InputDecoration _deco(String hint, IconData icon, {Widget? suffix}) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 11.5, color: Colors.white30),
        prefixIcon: Icon(icon, size: 17, color: Colors.white38),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xFF1A1D24),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white12)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white12)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Color(0xFFD4302B))),
      );

  Widget _box(String label, Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
          const SizedBox(height: 7),
          child,
        ]),
      );
}
