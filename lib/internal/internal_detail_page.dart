/// 派工单详情：完整字段只读 + 流转时间线 + 接单/到场/完工/验收操作

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';
import '../photo_image.dart';
import '../pull_refresh.dart';
import '../export_excel.dart';

class InternalDetailPage extends StatefulWidget {
  final String orderId;
  const InternalDetailPage({super.key, required this.orderId});
  @override
  State<InternalDetailPage> createState() => _InternalDetailPageState();
}

class _InternalDetailPageState extends State<InternalDetailPage> {
  final _result = TextEditingController();
  final _fee = TextEditingController();
  final _feeUpper = TextEditingController();
  final _ownerSign = TextEditingController();
  final _verifyNote = TextEditingController();
  String _satisfaction = '满意';
  List<String> _photos = [];

  Widget _photoRow(List<String> paths) => Wrap(spacing: 8, runSpacing: 8, children: paths.map((p) => GestureDetector(
    onTap: () => previewPhoto(context, p),
    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoImage(p, width: 62, height: 62)),
  )).toList());

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final idx = store.workOrders.indexWhere((o) => o.id == widget.orderId);
    if (idx < 0) return Scaffold(appBar: AppBar(title: const Text('派工单详情')), body: const Center(child: Text('派工单不存在')));
    final o = store.workOrders[idx];
    final st = kWoStatus[o.status] ?? kWoStatus[woPending]!;
    final me = store.me;
    final isAssignee = me.id == o.assigneeId;
    final canVerify = me.isAdmin || me.id == o.creatorId;

    return Scaffold(
      appBar: AppBar(title: const Text('派工单详情'), actions: [
        IconButton(tooltip: '导出本单 Excel（含照片）', icon: const Icon(Icons.file_download_outlined), onPressed: () async {
          await exportWorkOrdersExcelWithPhotos([o], userName: (id) => store.userName(id));
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('本单已导出（含报修前后照片）')));
        }),
        Container(margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Color(st.color).withOpacity(0.2), borderRadius: BorderRadius.circular(8)), child: Text(st.label, style: TextStyle(fontSize: 11, color: Color(st.color)))),
      ]),
      body: PullRefresh(message: '工单详情已刷新', child: ListView(padding: const EdgeInsets.all(14), children: [
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF1B4E86), Color(0xFF3D8BF2)]), borderRadius: BorderRadius.circular(16)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('北京金海燕物业管理有限公司东坝分公司悦和园项目 · 派工单', style: TextStyle(fontSize: 11, color: Colors.white70)),
          const SizedBox(height: 8),
          Text(o.id, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 3),
          Text(o.serial, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ])),
        const SizedBox(height: 14),
        _card([
          _kv('房间号', o.room),
          _kv('开单人', store.userName(o.creatorId)),
          _kv('接单人', store.userName(o.assigneeId)),
          _kv('报修时间', o.reportTime),
        ]),
        const SizedBox(height: 14),
        _card([
          _kvLong('报修内容', o.content),
        ]),
        if (o.reportPhotoPaths.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('下单报修照片（处理前）', style: TextStyle(fontSize: 14, color: Colors.white70)),
          const SizedBox(height: 8),
          _card([_photoRow(o.reportPhotoPaths)]),
        ],
        const SizedBox(height: 14),
        const Text('现场处理记录', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          _kv('接单时间', o.acceptTime.isEmpty ? '—' : o.acceptTime),
          _kv('到现场时间', o.arriveTime.isEmpty ? '—' : o.arriveTime),
          _kv('完成时间', o.finishTime.isEmpty ? '—' : o.finishTime),
          _kvLong('完成情况', o.result.isEmpty ? '—' : o.result),
          _kv('产生费用', o.fee.isEmpty ? '—' : '${o.fee} 元（${o.feeUpper.isEmpty ? "—" : o.feeUpper}）'),
          _kv('满意度', o.satisfaction.isEmpty ? '—' : o.satisfaction),
          _kv('业主签字', o.ownerSign.isEmpty ? '—' : o.ownerSign),
        ]),
        if (o.photoPaths.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('完工现场照片（处理后·带水印）', style: TextStyle(fontSize: 14, color: Colors.white70)),
          const SizedBox(height: 8),
          _card([_photoRow(o.photoPaths)]),
        ],
        const SizedBox(height: 14),
        const Text('验收记录', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          _kv('验收时间', o.verifyTime.isEmpty ? '—' : o.verifyTime),
          _kvLong('验收意见', o.verifyNote.isEmpty ? '—' : o.verifyNote),
        ]),
        const SizedBox(height: 16),
        const Text('流转时间线', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          _tl('客服开单', '${o.reportTime} · ${store.userName(o.creatorId)} 开出派工单', true),
          _tl('接单', o.acceptTime.isEmpty ? '待接单' : '${o.acceptTime} · ${store.userName(o.assigneeId)} 已接单', o.acceptTime.isNotEmpty),
          _tl('到现场', o.arriveTime.isEmpty ? '未到场' : '$o.arriveTime · 已到现场', o.arriveTime.isNotEmpty),
          _tl('完工', o.finishTime.isEmpty ? '未完工' : '$o.finishTime · ${o.result}', o.finishTime.isNotEmpty),
          _tl('验收', o.verifyTime.isEmpty ? '待验收' : '$o.verifyTime · ${o.verifyNote.isEmpty ? "已验收" : o.verifyNote}', o.verifyTime.isNotEmpty && o.status == woClosed),
        ]),
        const SizedBox(height: 16),
        _action(context, store, o, isAssignee, canVerify),
        const SizedBox(height: 24),
      ])),
    );
  }

  Widget _action(BuildContext context, AppStore store, WorkOrder o, bool isAssignee, bool canVerify) {
    if (isAssignee && o.status == woPending) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('接单人操作', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        FilledButton(onPressed: () { store.acceptOrder(o.id); _toast('已接单，请尽快到现场'); }, child: const Text('✓ 接单')),
      ]);
    }
    if (isAssignee && o.status == woAccepted) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('接单人操作', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        FilledButton(onPressed: () { store.arriveOrder(o.id); _toast('已记录到现场时间'); }, child: const Text('📍 已到现场')),
      ]);
    }
    if (isAssignee && o.status == woArrived) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('完工填报', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([
          _input('完成情况', _result, '怎么处理的、结果如何', maxLines: 3),
          Row(children: [
            const SizedBox(width: 76, child: Text('产生费用', style: TextStyle(fontSize: 13, color: Colors.white70))),
            Expanded(child: TextField(controller: _fee, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: '元，无费用填 0'))),
          ]),
          _input('费用大写', _feeUpper, '如：捌拾伍元整'),
          Row(children: [
            const SizedBox(width: 76, child: Text('满意度', style: TextStyle(fontSize: 13, color: Colors.white70))),
            Expanded(child: DropdownButton<String>(value: _satisfaction, isExpanded: true, dropdownColor: const Color(0xFF1A1D24), items: kSatisfaction.map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 13)))).toList(), onChanged: (v) => setState(() => _satisfaction = v ?? '满意'))),
          ]),
          _input('业主签字', _ownerSign, '业主确认签字'),
          const SizedBox(height: 8),
          PhotoPickerWidget(
            paths: _photos,
            label: '完工照片',
            kind: 'feedback',
            metaBuilder: () => PhotoMeta(
              project: '金海燕物业悦和园项目 · 完工',
              location: o.room,
              shooter: store.me.name,
              note: '派工单 ${o.id}',
            ),
            onChanged: (v) => setState(() => _photos = v),
          ),
        ]),
        const SizedBox(height: 10),
        FilledButton(onPressed: () {
          if (_result.text.trim().isEmpty) return _toast('请填写完成情况');
          store.finishOrder(o.id, result: _result.text.trim(), fee: _fee.text.trim().isEmpty ? '0' : _fee.text.trim(), feeUpper: _feeUpper.text.trim(), satisfaction: _satisfaction, ownerSign: _ownerSign.text.trim(), photoCount: _photos.length, photoPaths: _photos);
          _photos = [];
          _toast('已完工，等待开单人验收');
        }, child: const Text('提交完工')),
      ]);
    }
    if (canVerify && o.status == woDone) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('开单人验收', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _card([_input('验收意见', _verifyNote, '如：已现场复核，业主确认', maxLines: 2)]),
        const SizedBox(height: 10),
        FilledButton(onPressed: () { store.verifyOrder(o.id, pass: true, note: _verifyNote.text.trim().isEmpty ? '验收通过' : _verifyNote.text.trim()).then((ok) { if (ok) _toast('已验收，派工单闭环'); else _toast('云端未响应，验收未生效请重试'); }); }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)), child: const Text('✓ 验收通过 · 闭环')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () { store.verifyOrder(o.id, pass: false, note: _verifyNote.text.trim().isEmpty ? '验收未通过，需重新处理' : _verifyNote.text.trim()).then((ok) { if (ok) _toast('已打回，等待重新处理'); else _toast('云端未响应，请重试'); }); }, style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80))), child: const Text('↩ 验收不通过 · 打回')),
      ]);
    }
    if (o.status == woClosed) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: const Text('✅ 本单已验收闭环，全程留痕。', style: TextStyle(color: Color(0xFF6EE0AC), fontSize: 13)));
    }
    if (o.status == woPending) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Text('本单处于待接单：需「${store.userName(o.assigneeId)}」登录后点「接单」推进；开单人不能接自己的单，避免验收失去留痕意义。', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)));
    }
    if (o.status == woAccepted) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Text('本单处于待到场：需接单人「${store.userName(o.assigneeId)}」登录后点「已到现场」。', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)));
    }
    if (o.status == woArrived) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Text('本单处于待完工：需接单人「${store.userName(o.assigneeId)}」登录后填报完成情况并提交。', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)));
    }
    if (o.status == woDone) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Text('本单处于待验收：需开单人「${store.userName(o.creatorId)}」登录后验收闭环；超管也可代为验收。', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)));
    }
    return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Text('当前身份（${store.me.name}）无对应操作权限。', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)));
  }

  Widget _card(List<Widget> children) => Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 82, child: Text(k, style: const TextStyle(fontSize: 12, color: Colors.white38))), Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5), textAlign: TextAlign.right))]));
  Widget _kvLong(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 82, child: Text(k, style: const TextStyle(fontSize: 12, color: Colors.white38))), Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5, height: 1.5)))]));
  Widget _input(String label, TextEditingController c, String hint, {int maxLines = 1}) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 76, child: Padding(padding: const EdgeInsets.only(top: 12), child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70)))), Expanded(child: TextField(controller: c, maxLines: maxLines, decoration: InputDecoration(hintText: hint)))]));
  Widget _tl(String title, String body, bool done) => Padding(padding: const EdgeInsets.only(left: 12, bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(done ? Icons.check_circle : Icons.radio_button_unchecked, size: 16, color: done ? const Color(0xFF1FB573) : Colors.white38), const SizedBox(width: 8), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)), const SizedBox(height: 2), Text(body, style: const TextStyle(fontSize: 11.5, color: Colors.white60))]))]));
  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
}
