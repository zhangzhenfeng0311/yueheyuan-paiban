/// 新人注册页：用户名/密码/电话/单位/部门 全必填

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _name = TextEditingController();
  final _pwd = TextEditingController();
  final _phone = TextEditingController();
  String? _org;   // community / property
  String? _dept;  // kefu / gongcheng / zhiwei

  void _submit() {
    if (_name.text.trim().isEmpty) return _toast('请填写用户名');
    if (_pwd.text.trim().isEmpty) return _toast('请设置密码');
    if (_phone.text.trim().isEmpty) return _toast('请填写联系电话');
    if (_org == null) return _toast('请选择所属单位');
    if (_org == 'property' && _dept == null) return _toast('请选择物业部门');
    final store = context.read<AppStore>();
    final ok = store.register(
      name: _name.text, password: _pwd.text, phone: _phone.text,
      org: _org!, dept: _dept,
    );
    if (!ok) return _toast('用户名已存在');
    _toast('注册成功：${_name.text.trim()}');
    Navigator.pop(context);
  }
  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('新人注册')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.3))), child: const Text('注册后即加入系统：物业人员可在派单时按部门选中，社区人员归属社区居委会。', style: TextStyle(fontSize: 12, color: Color(0xFFF4D9A4)))),
        const SizedBox(height: 14),
        _card([
          _input('用户名 *', _name, '请输入姓名/用户名'),
          _input('密码 *', _pwd, '请设置密码', obscure: true),
          _input('联系电话 *', _phone, '请输入手机号', inputType: TextInputType.phone),
        ]),
        const SizedBox(height: 16),
        const Text('所属单位 *', style: TextStyle(fontSize: 13, color: Colors.white70)),
        const SizedBox(height: 8),
        Row(children: kOrgTypes.map((o) => Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: SizedBox(width: double.infinity, child: Text(o.label, textAlign: TextAlign.center)), selected: _org == o.code, onSelected: (_) => setState(() { _org = o.code; _dept = null; }), selectedColor: const Color(0xFFD4302B).withOpacity(0.3))))).toList()),
        if (_org == 'property') ...[
          const SizedBox(height: 16),
          const Text('选择部门 *', style: TextStyle(fontSize: 13, color: Colors.white70)),
          const SizedBox(height: 8),
          Row(children: kDepts.map((dp) => Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: SizedBox(width: double.infinity, child: Text(dp.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))), selected: _dept == dp.code, onSelected: (_) => setState(() => _dept = dp.code), selectedColor: const Color(0xFFD4302B).withOpacity(0.3))))).toList()),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: _submit, child: const Text('完成注册')),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => Navigator.pop(context), style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 44), foregroundColor: Colors.white, side: BorderSide(color: Colors.white24)), child: const Text('取消')),
        const SizedBox(height: 24),
      ]),
    );
  }
  Widget _card(List<Widget> children) => Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Column(children: children));
  Widget _input(String label, TextEditingController c, String hint, {bool obscure = false, TextInputType inputType = TextInputType.text}) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [SizedBox(width: 84, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70))), Expanded(child: TextField(controller: c, obscureText: obscure, keyboardType: inputType, decoration: InputDecoration(hintText: hint)))]));
}
