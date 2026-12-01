/// 消防隐患详情：派单留痕 → 整改回传照片 → 分公司复核签字闭环
/// 对齐小程序 pages/firehazard 的 buildDetail / openRectify / onReview

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../photo_image.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';

class FireHazardDetailPage extends StatefulWidget {
  final String id;
  const FireHazardDetailPage({super.key, required this.id});

  @override
  State<FireHazardDetailPage> createState() => _FireHazardDetailPageState();
}

class _FireHazardDetailPageState extends State<FireHazardDetailPage> {
  final _note = TextEditingController();
  List<String> _photos = [];
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _fmt(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso.isEmpty ? '—' : iso;
    return '${t.month}-${t.day.toString().padLeft(2, '0')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _info(String k, String v, {Color? color}) => Padding(padding: const EdgeInsets.only(bottom: 9), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 76, child: Text(k, style: const TextStyle(fontSize: 11, color: Colors.white54))),
        Expanded(child: Text(v.isEmpty ? '—' : v, style: TextStyle(fontSize: 12, color: color ?? Colors.white, height: 1.45))),
      ]));

  Widget _photosRow(List<String> paths, String label) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
        const SizedBox(height: 8),
        if (paths.isEmpty) const Text('暂无照片', style: TextStyle(fontSize: 11, color: Colors.white38))
        else Wrap(spacing: 8, runSpacing: 8, children: paths.map((p) => GestureDetector(
              onTap: () => previewPhoto(context, p),
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoImage(p, width: 86, height: 86)),
            )).toList()),
      ]);

  Widget _card(List<Widget> children) => Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final idx = store.fireHazards.indexWhere((h) => h.id == widget.id);
    if (idx < 0) return Scaffold(appBar: AppBar(title: const Text('隐患详情')), body: const Center(child: Text('记录不存在')));
    final h = store.fireHazards[idx];
    final me = store.me;
    final stColor = h.status == hsClosed ? const Color(0xFF1FB573) : (h.status == hsRectified ? const Color(0xFFE8912C) : const Color(0xFFE85C5C));
    final canRectify = h.status == hsPending && (me.isAdmin || me.id == h.assigneeId);
    final canReview = h.status == hsRectified && me.isAdmin;

    return Scaffold(
      appBar: AppBar(title: const Text('消防隐患详情'), backgroundColor: const Color(0xFF7D1A17), actions: [
        if (me.isAdmin) IconButton(icon: const Icon(Icons.delete_outline), onPressed: () {
          showDialog(context: context, builder: (_) => AlertDialog(
            title: const Text('删除这条隐患？'), content: const Text('删除后所有设备同步移除，不可恢复。'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
              TextButton(onPressed: () async {
                await store.deleteFireHazard(h.id);
                if (context.mounted) { Navigator.pop(context); Navigator.pop(context); }
              }, child: const Text('删除', style: TextStyle(color: Colors.red))),
            ],
          ));
        }),
      ]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _card([
          Row(children: [
            Expanded(child: Text(h.no, style: const TextStyle(fontSize: 12, color: Colors.white54))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: stColor.withOpacity(0.17), borderRadius: BorderRadius.circular(6)), child: Text(kHazardStatusLabel[h.status] ?? h.status, style: TextStyle(fontSize: 10.5, color: stColor))),
          ]),
          const SizedBox(height: 9),
          Text(h.desc, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white, height: 1.4)),
          if (h.isOverdue) const Padding(padding: EdgeInsets.only(top: 8), child: Text('🔴 已超过整改期限，请立即督办', style: TextStyle(fontSize: 11.5, color: Color(0xFFE85C5C), fontWeight: FontWeight.w700))),
        ]),
        _card([
          const Text('派单信息', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 10),
          _info('项目', branchProjectName(h.project)),
          _info('隐患部位', h.part + (h.location.isNotEmpty ? ' · ${h.location}' : '')),
          _info('风险等级', hazardRiskLabel(h.risk), color: h.risk == 'high' ? const Color(0xFFE85C5C) : Colors.white),
          _info('整改期限', '${h.deadline}（限期 ${h.deadlineDays} 天）'),
          _info('整改责任人', h.assigneeName),
          _info('发现时间', '${_fmt(h.foundAt)} · ${h.foundByName}'),
          _info('来源', h.sourceCode.isNotEmpty ? '检查项 ${h.sourceCode} · ${h.sourceLabel}' : '手动派单'),
          const SizedBox(height: 10),
          _photosRow(h.photos, '发现现场照（${h.photos.length} 张）'),
        ]),
        if (h.status != hsPending)
          _card([
            const Text('整改回传', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 10),
            _info('整改人', h.rectifyByName),
            _info('整改时间', _fmt(h.rectifyAt)),
            _info('整改说明', h.rectifyNote),
            const SizedBox(height: 8),
            _photosRow(h.rectifyPhotos, '整改后照片（${h.rectifyPhotos.length} 张）'),
          ]),
        if (h.status == hsClosed)
          _card([
            const Text('复核结论', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF6EE0AC))),
            const SizedBox(height: 10),
            _info('复核人', h.reviewByName),
            _info('复核时间', _fmt(h.reviewAt)),
            _info('复核意见', h.reviewNote),
          ]),
        _card([
          Text('流转留痕（${h.history.length}）', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 10),
          ...h.history.map((x) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 78, child: Text(_fmt(x['at'] ?? ''), style: const TextStyle(fontSize: 10.5, color: Colors.white38))),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${x['action'] ?? ''} · ${x['by'] ?? ''}', style: const TextStyle(fontSize: 11.5, color: Color(0xFFF0AA2C))),
              if ((x['note'] ?? '').isNotEmpty) Text(x['note']!, style: const TextStyle(fontSize: 11, color: Colors.white60)),
            ])),
          ]))),
        ]),
        if (canRectify)
          _card([
            const Text('提交整改（必须带整改后照片）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 10),
            PhotoPickerWidget(
              paths: _photos, label: '整改照片', kind: 'firehazard',
              metaBuilder: () => PhotoMeta(project: '悦和园 · 分公司消防隐患整改', location: '${branchProjectName(h.project)} ${h.part} ${h.location}', shooter: me.name, note: h.no),
              onChanged: (v) => setState(() => _photos = v),
            ),
            const SizedBox(height: 10),
            TextField(controller: _note, maxLines: 3, style: const TextStyle(fontSize: 12.5, color: Colors.white), decoration: InputDecoration(hintText: '整改说明（至少 2 字）', hintStyle: const TextStyle(fontSize: 11, color: Colors.white30), filled: true, fillColor: const Color(0xFF101218), border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
            const SizedBox(height: 12),
            SizedBox(height: 44, child: FilledButton(onPressed: _busy ? null : () async {
              if (_photos.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请上传整改后照片'))); return; }
              if (_note.text.trim().length < 2) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写整改说明'))); return; }
              setState(() => _busy = true);
              await store.rectifyFireHazard(h.id, photos: _photos, note: _note.text.trim());
              if (mounted) { setState(() => _busy = false); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已提交，等待分公司复核'))); }
            }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)), child: const Text('提交整改', style: TextStyle(fontSize: 13.5, color: Colors.white)))),
          ]),
        if (canReview)
          _card([
            const Text('分公司复核', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: SizedBox(height: 42, child: OutlinedButton(onPressed: _busy ? null : () => _reject(context, store, h), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE85C5C), side: const BorderSide(color: Color(0xFFE85C5C))), child: const Text('驳回整改')))),
              const SizedBox(width: 10),
              Expanded(child: SizedBox(height: 42, child: FilledButton(onPressed: _busy ? null : () async {
                setState(() => _busy = true);
                await store.reviewFireHazard(h.id, pass: true, note: '复核通过');
                if (mounted) { setState(() => _busy = false); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复核通过并闭环'))); }
              }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)), child: const Text('复核通过并闭环', style: TextStyle(fontSize: 12, color: Colors.white))))),
            ]),
          ]),
        const SizedBox(height: 20),
      ]),
    );
  }

  Future<void> _reject(BuildContext context, AppStore store, FireHazard h) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('驳回整改'), content: TextField(controller: ctrl, autofocus: true, maxLines: 3, decoration: const InputDecoration(hintText: '填写驳回原因（必填）')),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('确认驳回'))],
    ));
    if (ok != true) return;
    final reason = ctrl.text.trim();
    if (reason.length < 2) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写驳回原因')));
      return;
    }
    setState(() => _busy = true);
    await store.reviewFireHazard(h.id, pass: false, note: reason);
    if (mounted) { setState(() => _busy = false); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已驳回，退回整改'))); }
  }
}
