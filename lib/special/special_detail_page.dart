/// 专项工单详情：100% 对照小程序 ticket-detail
/// 只读展示建单字段 + 多环节照片留痕（每环节独立拍照区） + 处置区（处置在详情页补录）

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../store.dart';
import '../models.dart';
import '../datepickers.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';

class SpecialDetailPage extends StatefulWidget {
  final String id;
  const SpecialDetailPage({super.key, required this.id});

  @override
  State<SpecialDetailPage> createState() => _SpecialDetailPageState();
}

class _SpecialDetailPageState extends State<SpecialDetailPage> {
  final _remark = TextEditingController();
  final _reviewResult = TextEditingController();
  String _action = '';
  String _rectify = '';
  String _actionTime = '';
  String _reviewDate = '';
  bool _reported = false;
  bool _confirmed = false;
  String _storeLoc = '';  // 存放位置（非机动车）
  /// 各环境照片留痕（环节 key → fileID 列表）
  final _stage = <String, List<String>>{};
  bool _loaded = false;
  // ===== 装修管理：巡查记录（inspections，可逐条新增/编辑）=====
  final List<Map<String, String>> _inspections = [];
  int _inspEditIdx = -1;
  bool _inspFormOpen = false;
  String _iDate = '', _iAction = '', _iDeadline = '', _iRectify = '', _iReviewDate = '';

  @override
  void dispose() {
    _remark.dispose(); _reviewResult.dispose();
    super.dispose();
  }

  void _load(SpecialTicket s) {
    _action = s.fields['disposeAction'] ?? '';
    _rectify = s.fields['rectifyStatus'] ?? '';
    _actionTime = s.fields['actionTime'] ?? '';
    _reviewDate = s.fields['reviewDate'] ?? '';
    _remark.text = s.fields['remark'] ?? '';
    _reviewResult.text = s.fields['reviewResult'] ?? '';
    _reported = s.fields['reportedToPinganban'] == '是';
    _confirmed = s.fields['governanceDone'] == '是';
    _storeLoc = s.fields['storeLocation'] ?? '';
    // 回填环节照片
    _stage.clear();
    s.stagePhotos.forEach((k, v) => _stage[k] = List<String>.from(v));
    // 回填巡查记录（装修）：fields['inspections'] 存的是 JSON 字符串
    _inspEditIdx = -1;
    _inspFormOpen = false;
    _inspections.clear();
    final raw = s.fields['inspections'];
    if (raw != null && raw.isNotEmpty) {
      try {
        final dec = jsonDecode(raw);
        if (dec is List) {
          for (final it in dec) {
            if (it is Map) _inspections.add(it.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')));
          }
        }
      } catch (_) {}
    }
    _loaded = true;
  }

  Future<void> _pickDate(void Function(String) set) async {
    final now = DateTime.now();
    final d = await cnPickDate(context, initialDate: now,
      firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 2));
    if (d != null) set('${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
  }

  Future<void> _pickOption(BuildContext context, String label, List<String> opts, String current, void Function(String) set) async {
    final picked = await showModalBottomSheet<String>(
      context: context, backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
        ...opts.map((o) => InkWell(onTap: () => Navigator.pop(context, o),
          child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white10))),
            child: Center(child: Text(o, style: const TextStyle(fontSize: 14, color: Colors.white)))))),
        const SizedBox(height: 8),
      ])),
    );
    if (picked != null) set(picked);
  }

  void _save(SpecialTicket s, SpecType? type, {bool forceClosed = false}) {
    final fields = Map<String, String>.from(s.fields);
    fields.putIfAbsent('actor', () => context.read<AppStore>().me.name);
    fields['disposeAction'] = _action;
    fields['rectifyStatus'] = _rectify;
    fields['actionTime'] = _actionTime;
    fields['reviewDate'] = _reviewDate;
    fields['reviewResult'] = _reviewResult.text.trim();
    fields['remark'] = _remark.text.trim();
    // 装修：巡查记录整表存进 fields['inspections']（JSON 字符串，fields 值为 String）
    if (type?.code == specRenovation && _inspections.isNotEmpty) {
      fields['inspections'] = jsonEncode(_inspections);
    }
    if (type?.dispose.reporter != null) fields['reportedToPinganban'] = _reported ? '是' : '否';
    if (type?.dispose.confirm != null) fields['governanceDone'] = _confirmed ? '是' : '否';
    if (type?.dispose.storeLabel != null) fields['storeLocation'] = _storeLoc;

    // 闭环判定：普通专项=整改状态达标；非机动车(fz)=点"确认闭环"按钮 forceClosed
    final hasRectify = type != null && type.dispose.rectify.isNotEmpty;
    final byRectify = hasRectify && _rectify == type!.dispose.closedValue;
    final closed = forceClosed || byRectify;
    final store = context.read<AppStore>();
    store.saveSpecialDispose(s.id, fields: fields,
      stagePhotos: _stage,
      closed: closed);
    Navigator.pop(context);
    final msg = forceClosed ? '已确认闭环' : (closed ? '已保存，工单闭环' : '处置信息已保存');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// 复制存放位置认领信息（居民寻车快速告知）
  void _copyStore(SpecialTicket s, SpecType? type) {
    final txt = '悦和园 · ${type!.name}：车辆已清理并存放到「${_storeLoc.isEmpty ? '—' : _storeLoc}」，凭此信息可前往认领。';
    Clipboard.setData(ClipboardData(text: txt));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('认领信息已复制')));
  }

  Widget _card(List<Widget> children) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 88, child: Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white54))),
          Expanded(child: Text(value.isEmpty ? '—' : value, style: const TextStyle(fontSize: 12.5, color: Colors.white))),
        ]),
      );

  Widget _title(String text) => Padding(padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: const TextStyle(fontSize: 13.5, color: Colors.white, fontWeight: FontWeight.w700)));

  Widget _rule(String text, {bool success = false}) => Container(
        margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: success ? const Color(0xFFE6F8EF) : const Color(0xFFFFF3CD),
          borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(fontSize: 11, color: success ? const Color(0xFF1B7A4B) : const Color(0xFF856404), height: 1.4)));

  Widget _pickBox(String label, String value, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
      const SizedBox(height: 5),
      GestureDetector(onTap: onTap,
        child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white12)),
          child: Row(children: [
            Expanded(child: Text(value.isEmpty ? '请选择' : value, style: TextStyle(fontSize: 12.5, color: value.isEmpty ? Colors.white30 : Colors.white))),
            const Icon(Icons.expand_more, size: 16, color: Colors.white54),
          ]))),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final idx = store.specialTickets.indexWhere((s) => s.id == widget.id);
    if (idx < 0) return Scaffold(appBar: AppBar(title: const Text('专项详情')), body: const Center(child: Text('记录不存在')));
    final s = store.specialTickets[idx];
    final type = specTypeOf(s.bizType);
    final c = Color(type?.color ?? colorRed);
    final st = kStatus[s.status] ?? kStatus[stActing]!;
    final stColor = Color(st.color);
    final me = store.me;
    if (!_loaded) _load(s);
    final closed = s.status == stClosed;

    return Scaffold(
      appBar: AppBar(
        title: Text('${type?.name ?? '专项'}工单详情'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          // 删除权限：仅超级管理员（张振锋），已闭环工单也只有超管能删
          if (me.isSuperAdmin) IconButton(icon: const Icon(Icons.delete_outline), onPressed: () {
            showDialog(context: context, builder: (_) => AlertDialog(
              title: const Text('删除这条工单'),
              content: const Text('删除后所有设备同步移除，不可恢复。确定吗？'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
                TextButton(onPressed: () async {
                  final ok = await store.deleteSpecial(s.id);
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  if (ok) {
                    Navigator.pop(context);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('删除失败：云端未响应，工单已保留，请重试')));
                  }
                }, child: const Text('删除', style: TextStyle(color: Colors.red))),
              ],
            ));
          }),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 已闭环工单：非超管在屏幕上明确提示无权编辑/删除，须联系管理员张振锋
          if (closed && !me.isSuperAdmin)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFB74D).withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFFB74D).withOpacity(0.45)),
              ),
              child: const Row(children: [
                Icon(Icons.lock_outline, size: 18, color: Color(0xFFFFB74D)),
                SizedBox(width: 8),
                Expanded(child: Text('该工单已闭环，编辑或删除请联系管理员张振锋',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFFFFB74D), height: 1.4))),
              ]),
            ),
          _card([
            Row(children: [
              Expanded(child: Text(s.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: stColor.withOpacity(0.18), borderRadius: BorderRadius.circular(6)), child: Text(st.label, style: TextStyle(fontSize: 11, color: stColor))),
            ]),
          ]),
          // 建单字段只读展示（按小程序卡片分组）
          ...type!.cards.map((card) => _card([
            _title('${card.title}${card.sub}'),
            ...card.fields.where((f) => f.type != SpecFieldType.auto).map((f) {
              final v = f.type == SpecFieldType.buildingUnit
                ? s.location
                : (s.fields[f.key] ?? '');
              return _row(f.label.replaceAll(' *', ''), v);
            }),
            if (card.fields.any((f) => f.type == SpecFieldType.auto))
              _row('${card.fields.firstWhere((f) => f.type == SpecFieldType.auto).label}',
                s.fields[card.fields.firstWhere((f) => f.type == SpecFieldType.auto).key] ?? store.userName(s.creatorId)),
            // 非机动车：发现信息卡补"登记人/时间"行（对照小程序 created 展示）
            if (type.dispose.storeLabel != null && card.title == '发现信息')
              _row('登记人 / 时间', '${store.userName(s.creatorId)} · ${s.created}'),
          ])),

          // ===== 照片留痕（按环节拍摄，多环节各自独立拍照区）=====
          if (type.stages.isNotEmpty)
            _card([
              _title('照片留痕（按环节拍摄）'),
              _rule('🔒 每个处置环节到场时分别拍对应环节照片，自动叠加水印。'),
              ...type.stages.map((stg) {
                final photos = _stage[stg.key] ?? [];
                return Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${stg.label}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white)),
                    if (stg.hint.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 2, bottom: 8),
                        child: Text(stg.hint, style: const TextStyle(fontSize: 10.5, color: Colors.white38))),
                    // 统一用一个照片选择器：既有照片显示在下方，可单张删除、放大；
                    // 点「拍照/相册」即可在原照片基础上重新拍、重新选（不再重复渲染）
                    PhotoPickerWidget(
                      paths: photos,
                      label: stg.label,
                      kind: 'feedback',
                      metaBuilder: () => PhotoMeta(
                        project: '悦和园 · ${type.name} · ${stg.key}',
                        location: s.location,
                        shooter: me.name,
                        note: s.id,
                      ),
                      onChanged: (v) => setState(() => _stage[stg.key] = v),
                    ),
                  ]),
                );
              }),
            ]),
          // 存放位置卡片（非机动车专属）
          if (type.dispose.storeLabel != null)
            _card([
              _title(type.dispose.storeLabel!),
              if (type.dispose.storeRule.isNotEmpty) _rule(type.dispose.storeRule),
              Padding(padding: const EdgeInsets.only(bottom: 8), child: _pickBox('存放位置（下拉选择）', _storeLoc, () {
                if (closed) return;
                _pickOption(context, '存放位置', type.dispose.storeOptions, _storeLoc, (v) => setState(() => _storeLoc = v));
              })),
              if (_storeLoc.isNotEmpty)
                Container(padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.16), borderRadius: BorderRadius.circular(8)),
                  child: Row(children: [
                    Expanded(child: Text('${type.dispose.storeDonePrefix}${_storeLoc}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF6EE0AC)))),
                    if (type.dispose.copyLabel.isNotEmpty)
                      TextButton(onPressed: () => _copyStore(s, type), child: Text(type.dispose.copyLabel, style: const TextStyle(fontSize: 11.5, color: Color(0xFF6EE0AC)))),
                  ])),
            ]),
          // 处置区（小程序：处置字段全部在详情页补录）
          _card([
            _title(type.dispose.title),
            _rule(type.dispose.rule),
            if (type.dispose.actions.isNotEmpty)
              _pickBox('处置方式', _action, () => _pickOption(context, '处置方式', type.dispose.actions, _action, (v) => setState(() => _action = v))),
            _row('处置人', s.fields['actor'] ?? store.userName(s.creatorId)),
            _pickBox('处置时间', _actionTime, () => _pickDate((v) => setState(() => _actionTime = v))),
            if (type.dispose.rectify.isNotEmpty)
              _pickBox('整改状态', _rectify, () => _pickOption(context, '整改状态', type.dispose.rectify, _rectify, (v) => setState(() => _rectify = v))),
            if (type.dispose.hasReviewDate)
              _pickBox('复查日期', _reviewDate, () => _pickDate((v) => setState(() => _reviewDate = v))),
            if (type.dispose.hasReviewResult)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: _fieldBox('复查结果', _reviewResult, '如 已清理，无回潮')),
            if (type.dispose.reporter != null)
              SwitchListTile(value: _reported, onChanged: closed ? null : (v) => setState(() => _reported = v),
                title: Text(type.dispose.reporter!, style: const TextStyle(fontSize: 12.5, color: Colors.white)), activeColor: c, contentPadding: EdgeInsets.zero),
            if (type.dispose.confirm != null)
              SwitchListTile(value: _confirmed, onChanged: closed ? null : (v) => setState(() => _confirmed = v),
                title: Text(type.dispose.confirm!, style: const TextStyle(fontSize: 12.5, color: Colors.white)), activeColor: c, contentPadding: EdgeInsets.zero),
            Padding(padding: const EdgeInsets.only(bottom: 10), child: _fieldBox('备注', _remark, '其他说明', maxLines: 3)),
          ]),

          // ===== 装修管理：巡查记录（可逐条新增/编辑，对照小程序 inspections）=====
          if (type.code == specRenovation)
            _card([
              _title('巡查记录（${_inspections.length} 次）'),
              _rule('🔒 建单只做「装修登记」；每次巡查在这里登记一条：巡查人、发现的问题、处置方式、整改期限与状态、复查结果。'),
              // 历史巡查（只读 + 编辑）
              for (var i = 0; i < _inspections.length; i++) ...[
                _inspItem(i),
                if (i < _inspections.length - 1) const Divider(height: 12, color: Colors.white10),
              ],
              if (_inspections.isEmpty && !_inspFormOpen)
                const Padding(padding: EdgeInsets.all(8), child: Text('还没有巡查记录，点下面「新增一次巡查」开始登记。', style: TextStyle(fontSize: 11.5, color: Colors.white38))),
              if (_inspFormOpen) _inspForm(c),
              if (!closed && !_inspFormOpen)
                Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton.icon(
                  onPressed: _openInspForm,
                  icon: const Icon(Icons.add, size: 16), label: const Text('新增一次巡查'),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white30), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)))),
            ]),

          // 闭环提示 + 保存（小程序：闭环后仅供查阅）
          if (closed)
            _card([
              _rule('✅ 本工单已闭环（整改完成并保存），仅供查阅。如需更正请联系管理员张振锋删除后重新登记。', success: true),
            ])
          else
            Padding(padding: const EdgeInsets.only(bottom: 20), child: Row(
              children: [
                // 非机动车：写明存放位置后，可手动"确认闭环"
                if (type.dispose.storeLabel != null && _storeLoc.isNotEmpty)
                  Expanded(flex: type.dispose.storeLabel != null ? 1 : 0, child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(height: 46, child: FilledButton(
                      onPressed: () {
                        if (_storeLoc.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先写明存放位置，再确认闭环')));
                          return;
                        }
                        _save(s, type, forceClosed: true);
                      },
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FB573)),
                      child: const Text('确认闭环', style: TextStyle(fontSize: 13.5, color: Colors.white))),
                    ),
                  )),
                Expanded(child: SizedBox(height: 46,
                  child: FilledButton(onPressed: () => _save(s, type), style: FilledButton.styleFrom(backgroundColor: c),
                    child: Text(type.dispose.storeLabel != null && _storeLoc.isNotEmpty ? '保存补录' : '保存', style: const TextStyle(fontSize: 14, color: Colors.white))))),
              ],
            )),
        ],
      ),
    );
  }

  Widget _fieldBox(String label, TextEditingController ctrl, String hint, {int maxLines = 1}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
      const SizedBox(height: 5),
      TextField(controller: ctrl, maxLines: maxLines,
        style: const TextStyle(fontSize: 12.5, color: Colors.white),
        decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 11.5, color: Colors.white30),
          filled: true, fillColor: const Color(0xFF101218),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: Colors.white12)))),
    ],
  );

  // ===== 装修：巡查记录 编辑 =====
  void _openInspForm() {
    _inspEditIdx = -1;
    _iDate = ''; _iAction = ''; _iDeadline = ''; _iRectify = ''; _iReviewDate = '';
    _setText('巡查人', ''); _setText('发现的问题', ''); _setText('复查结果', '');
    setState(() => _inspFormOpen = true);
  }

  void _editInsp(int idx) {
    final it = _inspections[idx];
    _inspEditIdx = idx;
    _iDate = it['date'] ?? ''; _iAction = it['action'] ?? ''; _iDeadline = it['deadline'] ?? '';
    _iRectify = it['rectifyStatus'] ?? ''; _iReviewDate = it['reviewDate'] ?? '';
    _setText('巡查人', it['inspector'] ?? '');
    _setText('发现的问题', it['violation'] ?? '');
    _setText('复查结果', it['reviewResult'] ?? '');
    setState(() => _inspFormOpen = true);
  }

  /// 回填 / 读取巡查文本输入（巡查人 / 发现的问题 / 复查结果）
  void _setText(String label, String v) {
    final c = _iTextCtrls[label] ?? TextEditingController();
    _iTextCtrls[label] = c;
    c.text = v;
  }

  String _getI(String label) => _iTextCtrls[label]?.text ?? '';

  void _saveInsp(List<String> disposeOpts, List<String> rectifyOpts, Color c) {
    final rec = <String, String>{
      'date': _iDate,
      'inspector': _getI('巡查人').trim(),
      'violation': _getI('发现的问题').trim(),
      'action': _iAction,
      'deadline': _iDeadline,
      'rectifyStatus': _iRectify,
      'reviewDate': _iReviewDate,
      'reviewResult': _getI('复查结果').trim(),
    };
    if (_inspEditIdx >= 0 && _inspEditIdx < _inspections.length) {
      _inspections[_inspEditIdx] = rec;
    } else {
      _inspections.add(rec);
    }
    setState(() { _inspFormOpen = false; _inspEditIdx = -1; });
  }

  void _delInsp(int idx) {
    _inspections.removeAt(idx);
    setState(() { _inspEditIdx = -1; });
  }

  Widget _inspItem(int idx) {
    final it = _inspections[idx];
    final vio = (it['violation'] ?? '').trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('第 ${idx + 1} 次', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6EE0AC))),
        const SizedBox(width: 8),
        Text('${it['date'] ?? ''} ${it['inspector'] ?? ''}'.trim(), style: const TextStyle(fontSize: 11, color: Colors.white54)),
        const Spacer(),
        TextButton(onPressed: () => _editInsp(idx), child: const Text('编辑', style: TextStyle(fontSize: 11, color: Colors.white70))),
        TextButton(onPressed: () => _delInsp(idx), child: const Text('删', style: TextStyle(fontSize: 11, color: Color(0xFFE85C5C)))),
      ]),
      if (vio.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [
          const Text('发现的问题', style: TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(width: 8),
          Expanded(child: Text(vio, style: const TextStyle(fontSize: 11.5, color: Color(0xFFE85C5C)))),
        ])),
      _inspLine('处置方式', it['action'] ?? ''),
      _inspLine('整改期限', it['deadline'] ?? ''),
      _inspLine('整改状态', it['rectifyStatus'] ?? ''),
      _inspLine('复查日期', it['reviewDate'] ?? ''),
      _inspLine('复查结果', it['reviewResult'] ?? ''),
    ]);
  }

  Widget _inspLine(String k, String v) =>
      v.isEmpty ? SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 3), child: Row(children: [
        SizedBox(width: 70, child: Text(k, style: const TextStyle(fontSize: 11, color: Colors.white54))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 11.5, color: Colors.white70))),
      ]));

  /// 巡查记录 新增/编辑 表单
  Widget _inspForm(Color c) {
    final type = specRenovationType;
    final disposeOpts = type.dispose.actions;
    final rectifyOpts = type.dispose.rectify;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pickBox('巡查日期', _iDate, () => _pickDate((v) => setState(() => _iDate = v))),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: _iText('巡查人', '选填')),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: _iText('发现的问题', '如 拆改承重墙')),
        _pickBox('处置方式', _iAction, () => _pickOption(context, '处置方式', disposeOpts, _iAction, (v) => setState(() => _iAction = v))),
        _pickBox('整改期限', _iDeadline, () => _pickDate((v) => setState(() => _iDeadline = v))),
        _pickBox('整改状态', _iRectify, () => _pickOption(context, '整改状态', rectifyOpts, _iRectify, (v) => setState(() => _iRectify = v))),
        _pickBox('复查日期', _iReviewDate, () => _pickDate((v) => setState(() => _iReviewDate = v))),
        Padding(padding: const EdgeInsets.only(bottom: 10), child: _iText('复查结果', '如 已恢复墙体')),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => setState(() { _inspFormOpen = false; _inspEditIdx = -1; }),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white54, side: const BorderSide(color: Colors.white24)),
            child: const Text('取消'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(onPressed: () => _saveInsp(disposeOpts, rectifyOpts, c),
            style: FilledButton.styleFrom(backgroundColor: c),
            child: const Text('保存本次巡查'))),
        ]),
      ]),
    );
  }

  /// 巡查文本输入（巡查人/发现问题/复查结果）：按 label 建 controller，打开时回填、保存时读回
  Widget _iText(String label, String hint) {
    final c = _iTextCtrls[label] ?? TextEditingController();
    _iTextCtrls[label] = c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white70))),
      TextField(controller: c,
        style: const TextStyle(fontSize: 12.5, color: Colors.white),
        decoration: InputDecoration(
          hintText: hint, hintStyle: const TextStyle(fontSize: 11.5, color: Colors.white30),
          filled: true, fillColor: const Color(0xFF14161B),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.white12)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.white12)),
        ),
      ),
    ]);
  }

  final Map<String, TextEditingController> _iTextCtrls = {};
}
