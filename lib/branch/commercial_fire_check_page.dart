/// 分公司管理 · 安全管理 · 巡查留痕
/// C4 商业消防安全检查：4 个子项逐项拍照 + 逐项标正常/异常。
/// 数据仍存一条 fire_checklist（code=patrol_C4），4 组照片顺序合并，
/// 每张照片水印 note 带子项名；异常项说明汇总进 note，并自动立隐患工单闭环。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../photo_picker_widget.dart';
import '../photo_service.dart';
import 'branch_constants.dart';

/// 4 个检查子项（顺序固定，与 note 汇总、照片水印一一对应）
const List<String> kCommercialFireItems = [
  '消防设备设施是否完好',
  '安全指示灯是否完好',
  '消火栓有无遮挡',
  '烟道清洗记录',
];

class CommercialFireCheckPage extends StatefulWidget {
  final String project;
  final String month;
  const CommercialFireCheckPage({super.key, required this.project, required this.month});

  @override
  State<CommercialFireCheckPage> createState() => _CommercialFireCheckPageState();
}

class _CommercialFireCheckPageState extends State<CommercialFireCheckPage> {
  final _area = TextEditingController();
  // 每项：true=正常 / false=异常（默认正常，异常需填说明）
  final List<bool> _ok = List.filled(kCommercialFireItems.length, true);
  // 每项照片
  final List<List<String>> _photos = List.generate(kCommercialFireItems.length, (_) => <String>[]);
  // 每项异常说明
  final List<TextEditingController> _issueCtrls =
      List.generate(kCommercialFireItems.length, (_) => TextEditingController());
  bool _saving = false;

  @override
  void dispose() {
    _area.dispose();
    for (final c in _issueCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    // 1. 每项必须拍照
    for (var i = 0; i < kCommercialFireItems.length; i++) {
      if (_photos[i].isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('「${kCommercialFireItems[i]}」尚未拍照，请逐项拍照留痕')));
        return;
      }
    }
    // 2. 异常项必须填说明
    for (var i = 0; i < kCommercialFireItems.length; i++) {
      if (!_ok[i] && _issueCtrls[i].text.trim().length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('「${kCommercialFireItems[i]}」标记为异常，请填写问题描述')));
        return;
      }
    }

    setState(() => _saving = true);
    final store = context.read<AppStore>();
    final code = 'patrol_C4';

    // 3. 合并 4 项照片（顺序与子项一致）
    final allPhotos = <String>[];
    for (final p in _photos) {
      allPhotos.addAll(p);
    }
    // 4. note 汇总每项结论，可读留痕
    final noteBuf = StringBuffer('【商业消防安全检查·4项】');
    final issues = <String>[];
    for (var i = 0; i < kCommercialFireItems.length; i++) {
      if (_ok[i]) {
        noteBuf.write('${i + 1}.${kCommercialFireItems[i]}：正常；');
      } else {
        final d = _issueCtrls[i].text.trim();
        noteBuf.write('${i + 1}.${kCommercialFireItems[i]}：异常—$d；');
        issues.add('【${kCommercialFireItems[i]}】$d');
      }
    }

    // 5. 保存打卡记录
    final hasIssue = issues.isNotEmpty;
    await store.saveFireCheck(
      widget.project, widget.month, code,
      done: true,
      photos: allPhotos,
      area: _area.text.trim().isEmpty ? '商业底商' : _area.text.trim(),
      note: noteBuf.toString(),
      hasIssue: hasIssue,
      issueDesc: issues.join(' / '),
    );

    // 6. 异常 → 自动立隐患工单（合并一条，描述列出全部异常项）
    String no = '';
    if (hasIssue) {
      no = await store.createHazardFromFireCheck(
        project: widget.project,
        checkCode: code,
        desc: '【商业消防安全检查】${issues.join('；')}',
        area: _area.text.trim(),
        photos: allPhotos,
        sourceLabel: 'C · 巡查留痕 · 商业消防安全检查',
        risk: 'mid',
        deadlineDays: 7,
        assigneeId: store.currentUserId,
        assigneeName: store.me.name,
      );
    }

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        no.isNotEmpty ? '商业消防检查已留痕，异常已入隐患台账（$no）' : '商业消防检查已留痕，4 项证据已上传',
      )));
    }
  }

  Widget _itemCard(BuildContext context, int i, AppStore store) {
    final label = kCommercialFireItems[i];
    final ok = _ok[i];
    final me = store.me;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1D24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ok ? Colors.white10 : const Color(0xFFD4302B).withOpacity(0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 24, height: 24,
            decoration: BoxDecoration(color: ok ? const Color(0xFF1FB573) : const Color(0xFFD4302B), borderRadius: BorderRadius.circular(7)),
            child: Center(child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700))),
          ),
          const SizedBox(width: 9),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white))),
        ]),
        const SizedBox(height: 10),
        // 正常 / 异常 切换
        Row(children: [
          _stateChip(ok: true, selected: ok, onTap: () => setState(() => _ok[i] = true)),
          const SizedBox(width: 8),
          _stateChip(ok: false, selected: !ok, onTap: () => setState(() => _ok[i] = false)),
        ]),
        if (!ok) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _issueCtrls[i],
            maxLines: 2,
            style: const TextStyle(fontSize: 12, color: Colors.white),
            decoration: InputDecoration(
              hintText: '请描述异常情况，如：3层安全指示灯不亮 / 消火栓被杂物遮挡',
              hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
              filled: true, fillColor: const Color(0xFF101218),
              contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: const Color(0xFFD4302B).withOpacity(0.5))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: const Color(0xFFD4302B).withOpacity(0.5))),
            ),
          ),
        ],
        const SizedBox(height: 10),
        PhotoPickerWidget(
          paths: _photos[i],
          label: '现场照片（必拍）',
          kind: 'firecheck',
          metaBuilder: () => PhotoMeta(
            project: '悦和园 · 分公司商业消防检查 · ${branchProjectName(widget.project)}',
            location: _area.text.trim().isEmpty ? '商业底商' : _area.text.trim(),
            shooter: me.name,
            note: 'C4 商业消防安全检查 · $label',
          ),
          onChanged: (v) => setState(() => _photos[i] = v),
        ),
      ]),
    );
  }

  Widget _stateChip({required bool ok, required bool selected, required VoidCallback onTap}) {
    final color = ok ? const Color(0xFF1FB573) : const Color(0xFFD4302B);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.18) : const Color(0xFF101218),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? color : Colors.white12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ok ? Icons.check_circle_outline : Icons.error_outline, size: 15, color: selected ? color : Colors.white38),
          const SizedBox(width: 5),
          Text(ok ? '正常' : '异常', style: TextStyle(fontSize: 12, color: selected ? color : Colors.white54, fontWeight: selected ? FontWeight.w700 : FontWeight.normal)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('C4 · 商业消防安全检查'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF0AA2C).withOpacity(0.3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.local_fire_department, size: 17, color: Color(0xFFF0AA2C)),
              SizedBox(width: 7),
              Text('商业消防安全检查 · 4 项', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
            ]),
            const SizedBox(height: 8),
            const Text('4 项须逐项拍照留痕，照片水印自动带检查项、部位、检查人与时间；标记「异常」的项会自动立隐患工单跟踪整改闭环。',
                style: TextStyle(fontSize: 11.5, color: Colors.white60, height: 1.5)),
          ]),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('检查部位 / 商户', style: TextStyle(fontSize: 12, color: Colors.white70)),
            const SizedBox(height: 5),
            TextField(
              controller: _area,
              style: const TextStyle(fontSize: 12.5, color: Colors.white),
              decoration: InputDecoration(
                hintText: '如 商业街 3 号底商 / 底商餐饮烟道',
                hintStyle: const TextStyle(fontSize: 11, color: Colors.white30),
                filled: true, fillColor: const Color(0xFF101218),
                contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
              ),
            ),
          ]),
        ),
        ...List.generate(kCommercialFireItems.length, (i) => _itemCard(context, i, store)),
        const SizedBox(height: 6),
        SizedBox(height: 46, child: FilledButton(
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
          child: Text(_saving ? '提交中…' : '提交商业消防检查（4 项）', style: const TextStyle(fontSize: 14, color: Colors.white)),
        )),
      ]),
    );
  }
}
