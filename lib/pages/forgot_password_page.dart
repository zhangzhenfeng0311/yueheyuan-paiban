/// 忘记密码：提交重置申请（用户名 + 登记电话核验），管理员审批后新密码才生效
/// 提交后不会立即改密码，避免他人随意改账号。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../store.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _pwd = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _reason = TextEditingController();
  bool _obscure = true;
  String? _error;
  bool _done = false;

  @override
  void dispose() {
    _name.dispose(); _phone.dispose(); _pwd.dispose(); _confirm.dispose(); _reason.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() { _error = null; });
    final err = context.read<AppStore>().submitPasswordReset(
      userName: _name.text,
      phone: _phone.text,
      newPassword: _pwd.text,
      confirmPassword: _confirm.text,
      reason: _reason.text,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('忘记密码 · 申请重置')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.09), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.32))),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 16, color: Color(0xFFF0AA2C)),
                SizedBox(width: 8),
                Expanded(child: Text('提交后不会立即生效。系统管理员在系统管理里审批通过后，你填的新密码才能用来登录。请填写本人登记的用户名和联系电话，便于管理员核验。', style: TextStyle(fontSize: 11.5, color: Color(0xFFF4D9A4), height: 1.45))),
              ]),
            ),
            const SizedBox(height: 18),
            if (_done)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF1FB573).withOpacity(0.5))),
                child: Column(children: [
                  const Icon(Icons.check_circle_outline, size: 40, color: Color(0xFF6EE0AC)),
                  const SizedBox(height: 12),
                  const Text('重置申请已提交', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF6EE0AC))),
                  const SizedBox(height: 8),
                  const Text('请联系系统管理员（张振锋）在「系统管理 → 密码重置」中审批。批准后新密码立即生效，届时用新密码登录即可。', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.5)),
                  const SizedBox(height: 18),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), minimumSize: const Size(0, 46)), child: const Text('返回登录'))),
                ]),
              )
            else ...[
              _box('用户名 *', TextField(controller: _name, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('你的登录用户名（姓名）', Icons.person_outline))),
              _box('登记联系电话 *', TextField(controller: _phone, keyboardType: TextInputType.phone, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('注册时填写的手机号', Icons.phone_outlined))),
              _box('新密码 *', TextField(controller: _pwd, obscureText: _obscure, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('请设置新密码', Icons.lock_outline, suffix: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: Colors.white54), onPressed: () => setState(() => _obscure = !_obscure))))),
              _box('确认新密码 *', TextField(controller: _confirm, obscureText: _obscure, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('再输入一次新密码', Icons.lock_outline))),
              _box('申请说明（选填）', TextField(controller: _reason, maxLines: 3, style: const TextStyle(fontSize: 13.5, color: Colors.white), decoration: _deco('例如：原密码忘记了，请帮我重置', Icons.edit_note_outlined))),
              if (_error != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFFD4302B).withOpacity(0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFD4302B).withOpacity(0.55))),
                  child: Text('⚠️ $_error', style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB3AE), height: 1.4)),
                ),
              const SizedBox(height: 18),
              SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.send_outlined, size: 18), label: const Text('提交重置申请'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B), minimumSize: const Size(0, 48)))),
              const SizedBox(height: 12),
              const Text('同一账号同时只能有一笔待审批申请；重复提交会被拦截。', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white38)),
            ],
          ],
        ),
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
