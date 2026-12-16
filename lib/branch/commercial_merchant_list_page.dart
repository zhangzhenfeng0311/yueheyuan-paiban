/// C4 商业消防安全检查 · 商户名录入口页
/// 按房间号逐户列出，显示本月是否检查、烟道清洗状态（待查/免检/不涉及），
/// 点击某户进入该户的 4 项检查页。名录为空的项目可手动添加商户。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import 'commercial_fire_check_page.dart';
import 'commercial_merchants.dart';

class CommercialMerchantListPage extends StatefulWidget {
  final String project;
  final String month;
  const CommercialMerchantListPage({super.key, required this.project, required this.month});

  @override
  State<CommercialMerchantListPage> createState() => _CommercialMerchantListPageState();
}

class _CommercialMerchantListPageState extends State<CommercialMerchantListPage> {
  final _manualCtrl = TextEditingController();

  @override
  void dispose() {
    _manualCtrl.dispose();
    super.dispose();
  }

  /// 本月该户是否已检查
  bool _checked(AppStore store, String room) => store.fireChecklist.any(
      (r) => r.code == c4CheckCode(room) && r.month == widget.month && r.done);

  /// 烟道档案
  Map<String, dynamic> _flue(AppStore store, String room) {
    final arch = store.fireChecklist.where((r) => r.code == c4FlueCode(room)).toList();
    if (arch.isEmpty) return {'cleanDate': '', 'notApplicable': false};
    arch.sort((a, b) => b.doneAt.compareTo(a.doneAt));
    return decodeFlueArchive(arch.first.note);
  }

  void _openCheck(String room, String name) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => CommercialFireCheckPage(
      project: widget.project, month: widget.month, room: room, shopName: name,
    )));
  }

  void _addManual(AppStore store) {
    final name = _manualCtrl.text.trim();
    if (name.isEmpty) return;
    _manualCtrl.clear();
    Navigator.pop(context);
    _openCheck(name, name);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final merchants = merchantsFor(widget.project);
    final checkedCount = merchants.where((m) => !m.vacant && _checked(store, m.room)).length;
    final total = merchants.where((m) => !m.vacant).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('C4 · 商业消防检查 · 商户'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '手动添加商户',
            onPressed: () => showModalBottomSheet(
              context: context,
              backgroundColor: const Color(0xFF1A1D24),
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
              builder: (_) => SafeArea(child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('手动添加商户（本商户未列入台账时使用）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 10),
                  TextField(controller: _manualCtrl, style: const TextStyle(fontSize: 13, color: Colors.white),
                    decoration: InputDecoration(hintText: '输入商户名称/房间号', hintStyle: const TextStyle(color: Colors.white30),
                      filled: true, fillColor: const Color(0xFF101218),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, height: 44, child: FilledButton(
                    onPressed: () => _addManual(store),
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
                    child: const Text('进入该商户检查', style: TextStyle(fontSize: 13, color: Colors.white)),
                  )),
                ]),
              )),
            ),
          ),
        ],
      ),
      body: Column(children: [
        // 顶部进度
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.local_fire_department, size: 18, color: Color(0xFFF0AA2C)),
              const SizedBox(width: 7),
              const Text('本月检查进度', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
              const Spacer(),
              Text(total == 0 ? '—' : '$checkedCount / $total 家', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF6EE0AC))),
            ]),
            const SizedBox(height: 9),
            ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(
              value: total == 0 ? 0 : checkedCount / total,
              backgroundColor: Colors.white12, color: const Color(0xFF1FB573), minHeight: 7,
            )),
            const SizedBox(height: 8),
            const Text('烟道清洗：每户每 3 个月查一次，录入清洗日期后自动顺延；不涉及的商户点「不涉及」永久免检。',
              style: TextStyle(fontSize: 10.5, color: Colors.white54, height: 1.4)),
          ]),
        ),
        Expanded(child: merchants.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(30), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.storefront_outlined, size: 48, color: Colors.white24),
              const SizedBox(height: 12),
              Text('「${widget.month}」该项目暂无商业商户台账', style: const TextStyle(fontSize: 13, color: Colors.white70), textAlign: TextAlign.center),
              const SizedBox(height: 6),
              const Text('点右上角 + 手动添加商户开始检查', style: TextStyle(fontSize: 11.5, color: Colors.white38), textAlign: TextAlign.center),
            ])))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 30),
              itemCount: merchants.length,
              separatorBuilder: (_, __) => const SizedBox(height: 7),
              itemBuilder: (_, idx) {
                final m = merchants[idx];
                final done = _checked(store, m.room);
                final flue = _flue(store, m.room);
                final na = flue['notApplicable'] as bool;
                final clean = flue['cleanDate'] as String;
                final flueDue = !na && (clean.isEmpty || flueDueNow(clean));
                return Container(
                  decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: m.vacant ? Colors.white10 : (done ? const Color(0xFF1FB573).withOpacity(0.35) : Colors.white12))),
                  child: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    leading: Container(width: 34, height: 34,
                      decoration: BoxDecoration(color: m.vacant ? Colors.white10 : (done ? const Color(0xFF1FB573).withOpacity(0.18) : const Color(0xFF7D1A17).withOpacity(0.4)), borderRadius: BorderRadius.circular(9)),
                      child: Center(child: m.vacant
                        ? const Icon(Icons.lock_outline, size: 15, color: Colors.white30)
                        : (done ? const Icon(Icons.check, size: 17, color: Color(0xFF6EE0AC)) : Text(m.room.split('-').last, style: const TextStyle(fontSize: 11, color: Color(0xFFFFB3AE), fontWeight: FontWeight.w600)))),
                    ),
                    title: Row(children: [
                      Expanded(child: Text('${m.room}  ${m.name}', style: TextStyle(fontSize: 12.5, color: m.vacant ? Colors.white38 : Colors.white, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                    ]),
                    subtitle: Padding(padding: const EdgeInsets.only(top: 3), child: Row(children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: m.vacant ? Colors.white10 : (done ? const Color(0xFF1FB573).withOpacity(0.16) : const Color(0xFFF0AA2C).withOpacity(0.16)), borderRadius: BorderRadius.circular(5)),
                        child: Text(m.vacant ? '空置' : (done ? '本月已查' : '待检查'), style: TextStyle(fontSize: 9.5, color: m.vacant ? Colors.white38 : (done ? const Color(0xFF6EE0AC) : const Color(0xFFF0AA2C))))),
                      const SizedBox(width: 6),
                      if (!m.vacant) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: na ? Colors.white10 : (flueDue ? const Color(0xFFE85C5C).withOpacity(0.16) : const Color(0xFF1FB573).withOpacity(0.12)), borderRadius: BorderRadius.circular(5)),
                        child: Text(na ? '烟道不涉及' : (flueDue ? '烟道待查' : '烟道免检'), style: TextStyle(fontSize: 9.5, color: na ? Colors.white38 : (flueDue ? const Color(0xFFFF8A80) : const Color(0xFF6EE0AC))))),
                      if (!m.vacant && !na && !flueDue && clean.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Text('下次 ${flueNextDueText(clean)}', style: const TextStyle(fontSize: 9.5, color: Colors.white38)),
                      ],
                    ])),
                    trailing: m.vacant ? null : const Icon(Icons.chevron_right, size: 16, color: Colors.white30),
                    onTap: m.vacant ? null : () => _openCheck(m.room, m.name),
                  ),
                );
              },
            ),
        ),
      ]),
    );
  }
}
