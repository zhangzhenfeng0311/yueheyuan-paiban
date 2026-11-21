/// 登录页（预留：试用版默认免登录进入，正式版接云端鉴权时启用）

import 'package:flutter/material.dart';
import 'register_page.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.security, size: 64, color: Color(0xFFD4302B)),
          const SizedBox(height: 16),
          const Text('悦和园社区物业日常巡查派单系统', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 24),
          const Text('试用版默认免登录，正式版启用账号密码校验', style: TextStyle(fontSize: 12, color: Colors.white38)),
          const SizedBox(height: 24),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 40), child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('返回'))),
          const SizedBox(height: 10),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterPage())), child: const Text('新人注册')),
        ]),
      ),
    );
  }
}
