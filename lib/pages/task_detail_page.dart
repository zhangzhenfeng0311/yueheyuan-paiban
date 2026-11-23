/// 任务详情：信息只读 + 流转记录 + 执行反馈 / 复查处理

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';

class TaskDetailPage extends StatefulWidget {
  final String taskId;
  const TaskDetailPage({super.key, required this.taskId});
  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  final _fbNote = TextEditingController();
  final _rvNote = TextEditingController();
  String _fbStatus = '已完成';
  List<String> _fbPhotos = [];

  /// 点开水印照片大图
  void _previewPhoto(String path) {
    showDialog(context: context, builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Image.file(File(path), fit: BoxFit.contain),
        const SizedBox(height: 12),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭', style: TextStyle(color: Colors.white))),
      ]),
    ));
  }

  /// 照片缩略图行（派单现场照 / 反馈照通用）
  Widget _photoRow(List<String> paths) => Wrap(spacing: 8, runSpacing: 8, children: paths.map((p) => GestureDetector(
    onTap: () => _previewPhoto(p),
    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(p), width: 62, height: 62, fit: BoxFit.cover)),
  )).toList());

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final idx = store.tasks.indexWhere((t) => t.id == widget.taskId);
    if (idx < 0) return Scaffold(appBar: AppBar(title: const Text('任务详情')), body: const Center(child: Text('任务不存在')));
    final t = store.tasks[idx];
    final st = kStatus[t.status] ?? kStatus[stActing]!;
    final me = store.me;
    final isExec = me.id == t.assigneeId;
    final canReview = me.isAdmin || me.id == t.creatorId;

    return Scaffold(
      appBar: AppBar(title: const Text('任务详情'), actions: [
        Container(margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Color(st.color).withOpacity(0.2), borderRadius: BorderRadius.circular(8)), child: Text(st.label, style: TextStyle(fontSize: 11, color: Color(st.color)))),
      ]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Text(t.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.5)),
        const SizedBox(height: 12),
        _infoCard([
          _kv('位置', '${t.building} ${t.unit}${t.detail.isNotEmpty ? ' · ${t.detail}' : ''}'),
          _kv('接单部门', deptLabel(t.dept)),
          _kv('执行人', store.userName(t.assigneeId)),
          _kv('整改期限', t.deadline),
          _kv('复查日期', t.reviewDate.isEmpty ? '—' : t.reviewDate),
          _kv('整改要求', t.remark.isEmpty ? '—' : t.remark),
        ]),
        if (t.photoPaths.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('派单现场照片（带水印）', style: TextStyle(fontSize: 14, color: Colors.white70)),
          const SizedBox(height: 8),
          _infoCard([_photoRow(t.photoPaths)]),
        ],
        if (t.feedback != null && t.feedback!.photoPaths.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('执行反馈照片（带水印）', style: TextStyle(fontSize: 14, color: Colors.white70)),
          const SizedBox(height: 8),
          _infoCard([_photoRow(t.feedback!.photoPaths)]),
        ],
        const SizedBox(height: 16),
        const Text('流转记录', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _infoCard([
          _tl('派单', '${t.created} · ${store.userName(t.creatorId)} 下发任务', true),
          if (t.feedback != null) _tl('执行反馈', '${t.feedback!.time} · ${t.feedback!.status}${t.feedback!.note.isNotEmpty ? '：${t.feedback!.note}' : ''}', true)
          else _tl('执行反馈', '待执行人提交', false),
          if (t.review != null) _tl('复查', '${t.review!.time} · ${t.review!.result}${t.review!.note.isNotEmpty ? '：${t.review!.note}' : ''}', t.review!.result == '通过')
          else if (t.status == stClosed) const SizedBox.shrink()
          else _tl('复查销项', '待处理', false),
        ]),
        const SizedBox(height: 16),
        _action(context, store, t, isExec, canReview),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _action(BuildContext context, AppStore store, Task t, bool isExec, bool canReview) {
    if (isExec && (t.status == stActing || t.status == stRejected)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('我的执行反馈', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _infoCard([
          Row(children: [
            const SizedBox(width: 76, child: Text('整改状态', style: TextStyle(fontSize: 13, color: Colors.white70))),
            DropdownButton<String>(value: _fbStatus, dropdownColor: const Color(0xFF1A1D24), items: ['已完成', '进行中', '未完成'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => setState(() => _fbStatus = v!)),
          ]),
          TextField(controller: _fbNote, maxLines: 2, decoration: const InputDecoration(hintText: '干了什么、还有什么问题')),
          const SizedBox(height: 12),
          PhotoPickerWidget(
            paths: _fbPhotos,
            label: '整改后照片',
            metaBuilder: () => PhotoMeta(
              project: '悦和园社区物业日常巡查派单系统 · 执行反馈',
              location: '${t.building} ${t.unit}${t.detail.isNotEmpty ? ' · $t.detail' : ''}',
              shooter: store.me.name,
              note: '工单 ${t.id}',
            ),
            onChanged: (v) => setState(() => _fbPhotos = v),
          ),
        ]),
        const SizedBox(height: 10),
        FilledButton(onPressed: () {
          if (_fbNote.text.trim().isEmpty) return _toast('请填写执行备注');
          store.submitFeedback(t.id, TaskFeedback(status: _fbStatus, time: DateTime.now().toString().substring(0, 16), note: _fbNote.text.trim(), photoCount: _fbPhotos.length, photoPaths: _fbPhotos));
          _fbPhotos = [];
          _toast('执行反馈已提交，等待复查');
        }, child: const Text('提交执行反馈')),
      ]);
    }
    if (canReview && t.status == stSubmitted) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('复查处理', style: TextStyle(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 8),
        _infoCard([TextField(controller: _rvNote, maxLines: 2, decoration: const InputDecoration(hintText: '通过或打回，写明理由'))]),
        const SizedBox(height: 10),
        FilledButton(onPressed: () { store.review(t.id, '通过', _rvNote.text.trim()); _toast('已通过，销项闭环'); }, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)), child: const Text('✓ 复查通过 · 销项闭环')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () { store.review(t.id, '打回', _rvNote.text.trim()); _toast('已打回，等待整改'); }, style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80))), child: const Text('↩ 打回重做')),
      ]);
    }
    if (t.status == stClosed) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: const Text('✅ 本单已复查通过、闭环留痕。', style: TextStyle(color: Color(0xFF6EE0AC), fontSize: 13)));
    }
    return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF0AA2C).withOpacity(0.1), borderRadius: BorderRadius.circular(12)), child: Text('当前身份（${store.me.name}）无操作权限。到「我的」切换身份可体验执行 / 复查。', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12)));
  }

  Widget _infoCard(List<Widget> children) => Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 74, child: Text(k, style: const TextStyle(fontSize: 12, color: Colors.white38))), Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5), textAlign: TextAlign.right))]));
  Widget _tl(String title, String body, bool done) => Padding(padding: const EdgeInsets.only(left: 12, bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(done ? Icons.check_circle : Icons.radio_button_unchecked, size: 16, color: done ? const Color(0xFF1FB573) : Colors.white38), const SizedBox(width: 8), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)), const SizedBox(height: 2), Text(body, style: const TextStyle(fontSize: 11.5, color: Colors.white60))]))]));
  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
}
