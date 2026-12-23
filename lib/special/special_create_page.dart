/// 专项工单登记：100% 对照小程序 ticket-create 页面
/// 字段类型驱动：单选弹窗 / 标签多选 / 日期时间 / 楼栋单元联动 / 自动填充 / textarea

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../photo_service.dart';
import '../photo_picker_widget.dart';
import '../datepickers.dart';

class SpecialCreatePage extends StatefulWidget {
  final String bizType;
  const SpecialCreatePage({super.key, required this.bizType});

  @override
  State<SpecialCreatePage> createState() => _SpecialCreatePageState();
}

class _SpecialCreatePageState extends State<SpecialCreatePage> {
  final _controllers = <String, TextEditingController>{};
  final _detailCtrl = TextEditingController();  // 楼栋联动里的房号/具体位置
  final _chips = <String, List<String>>{};
  String? _building;
  String? _unit;
  List<String> _photos = [];

  late final SpecType _type;
  // 装修台账·在册房号下拉（仅 bizType=renovation 且台账非空时启用）
  String? _renoRoomNorm;
  bool _deptPrefilled = false; // 检查部门按登录人所属部门预填（仅一次）

  void _prefillCheckDept() {
    if (_deptPrefilled) return;
    _deptPrefilled = true;
    final store = context.read<AppStore>();
    final myDept = store.me.dept; // kefu/gongcheng/zhiwei/community/manager
    if (myDept.isEmpty) return;
    // 仅当检查部门字段的选项里含本部门中文名时预填，避免选项不一致填错
    for (final card in _type.cards) {
      for (final f in card.fields) {
        if (f.key == 'checkDept' && f.type == SpecFieldType.picker) {
          final label = deptLabel(myDept);
          if (f.options.contains(label)) {
            _controllers['checkDept']!.text = label;
          }
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _type = specTypeOf(widget.bizType) ?? kSpecTypes.first;
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final time = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    for (final card in _type.cards) {
      for (final f in card.fields) {
        _controllers[f.key] = TextEditingController();
        // 登记/发现日期默认今天，发现时间默认当前时刻；均可点开手动改
        if (f.type == SpecFieldType.date) _controllers[f.key]!.text = today;
        if (f.type == SpecFieldType.time) _controllers[f.key]!.text = time;
        if (f.type == SpecFieldType.chips) _chips[f.key] = [];
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) c.dispose();
    _detailCtrl.dispose();
    super.dispose();
  }

  RenoLedger? _renoByNorm(String norm) {
    for (final r in context.read<AppStore>().renoLedger) {
      if (r.roomNorm == norm) return r;
    }
    return null;
  }

  /// 楼栋联动拼接的 location
  String get joinedLocation {
    // 装修：选了台账在册房号 → 直接用房号原文（对齐小程序台账房号下拉）
    if (_type.code == specRenovation && _renoRoomNorm != null) {
      return _renoByNorm(_renoRoomNorm!)?.room ?? '';
    }
    final p = <String>[];
    if (_building != null) p.add(_building!);
    if (_unit != null && _unit != '不属单元') p.add(_unit!);
    if (_detailCtrl.text.isNotEmpty) p.add(_detailCtrl.text.trim());
    return p.join(' ');
  }

  Future<void> _pickDate(String key) async {
    final now = DateTime.now();
    final d = await cnPickDate(
      context, initialDate: now,
      firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 1),
    );
    if (d != null) setState(() => _controllers[key]!.text = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
  }

  Future<void> _pickTime(String key) async {
    final t = await cnPickTime(context, initialTime: TimeOfDay.now());
    if (t != null) setState(() => _controllers[key]!.text = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }

  /// 单选弹窗（小程序 picker mode=selector）
  Future<void> _pickOption(SpecField f) async {
    final picked = await showModalBottomSheet<String>(
      context: context, backgroundColor: const Color(0xFF1A1D24),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(f.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
        ...f.options.map((o) => InkWell(onTap: () => Navigator.pop(context, o),
          child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 15),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white10))),
            child: Center(child: Text(o, style: const TextStyle(fontSize: 14, color: Colors.white)))))),
        const SizedBox(height: 8),
      ])),
    );
    if (picked != null) setState(() => _controllers[f.key]!.text = picked);
  }

  void _toggleChip(String key, String opt) {
    setState(() {
      final list = _chips[key] ?? [];
      if (list.contains(opt)) list.remove(opt); else list.add(opt);
      _chips[key] = list;
    });
  }

  String _val(SpecField f) {
    if (f.type == SpecFieldType.buildingUnit) return joinedLocation;
    if (f.type == SpecFieldType.chips) return (_chips[f.key] ?? []).join(',');
    return _controllers[f.key]?.text.trim() ?? '';
  }

  void _submit() {
    final store = context.read<AppStore>();
    final fields = <String, String>{};
    String location = '';
    for (final card in _type.cards) {
      for (final f in card.fields) {
        final v = _val(f);
        if (f.type == SpecFieldType.buildingUnit) location = v;
        if (f.type == SpecFieldType.auto) {
          fields[f.key] = store.me.name;
        } else {
          fields[f.key] = v;
        }
        if (f.required && v.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('请填写：${f.label}')));
          return;
        }
        if (f.type == SpecFieldType.chips && f.required && (_chips[f.key] ?? []).isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('请选择：${f.label}')));
          return;
        }
      }
    }
    // 照片必填校验（小程序：违建/装修要求至少1张）
    final photoRequired = _type.cards.any((c) => c.sub.contains('必填'));
    if (photoRequired && _photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请至少拍摄 1 张现场照片')));
      return;
    }
    final foundDate = fields['foundDate'] ?? '';
    final foundTime = fields['foundTime'] ?? '';
    final now = DateTime.now();
    // 登记环节照片（建单页拍的）存进 stagePhotos['before']，其余环节在详情页拍
    final s = SpecialTicket(
      id: 'sp_${widget.bizType}_${now.millisecondsSinceEpoch}',
      bizType: widget.bizType,
      title: _buildTitle(fields, location),
      location: location,
      foundDate: foundDate, foundTime: foundTime,
      status: stActing,
      fields: fields,
      photoPaths: _photos,
      stagePhotos: {'before': List<String>.from(_photos)},
      creatorId: store.currentUserId,
      created: '$foundDate $foundTime',
    );
    store.addSpecial(s);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已登记，进入待处置')));
  }

  String _buildTitle(Map<String, String> f, String loc) {
    switch (widget.bizType) {
      case specWeiting:
        return '${f['plateNumber'] ?? ''} ${f['vehicleType'] ?? ''} ${f['location'] ?? ''}'.trim();
      case specPile:
        return '${f['pileType'] ?? ''} ${loc}'.trim();
      case specRent:
        return '群租 ${loc} ${f['ownerName'] ?? ''}'.trim();
      case specBuild:
        return '违建 ${loc} ${f['buildType'] ?? ''}'.trim();
      case specNonmotor:
        return '${f['vehicleType'] ?? ''} ${f['plateNumber'] ?? ''} ${f['foundLocation'] ?? ''}'.trim();
      case specRenovation:
        return '装修 $loc ${f['violation'] ?? ''}'.trim();
      default:
        return loc.isEmpty ? _type.name : loc;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    _prefillCheckDept(); // 按登录人所属部门预填检查部门（一次性）
    final c = Color(_type.color);
    return Scaffold(
      appBar: AppBar(title: Text('新建${_type.name}工单'), backgroundColor: const Color(0xFF7D1A17)),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ..._type.cards.map(_buildCard),
          const SizedBox(height: 22),
          SizedBox(height: 48, child: FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(backgroundColor: c),
            child: Text(_type.submitLabel, style: const TextStyle(fontSize: 14)),
          )),
        ],
      ),
    );
  }

  Widget _buildCard(SpecCard card) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${card.title}${card.sub}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 14),
          ...card.fields.map((f) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _buildField(f))),
          if (card.photo) ...[
            if (card.photoRule.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(color: const Color(0xFFFFF3CD), borderRadius: BorderRadius.circular(8)),
                child: Text(card.photoRule, style: const TextStyle(fontSize: 11, color: Color(0xFF856404), height: 1.4)),
              ),
            PhotoPickerWidget(
              paths: _photos,
              label: card.title,
              kind: 'tasks',
              metaBuilder: () => PhotoMeta(
                project: '悦和园 · ${_type.name}',
                location: joinedLocation.isEmpty ? '未填位置' : joinedLocation,
                shooter: context.read<AppStore>().me.name,
                note: _type.name,
              ),
              onChanged: (v) => setState(() => _photos = v),
            ),
          ],
        ]),
      );

  Widget _buildField(SpecField f) {
    final requiredMark = f.required ? ' *' : '';
    switch (f.type) {
      case SpecFieldType.date:
        return _fieldGroup(f.label + requiredMark, _tapBox(
          _controllers[f.key]!.text.isEmpty ? '请选择' : _controllers[f.key]!.text,
          () => _pickDate(f.key), Icons.calendar_today_outlined));
      case SpecFieldType.time:
        return _fieldGroup(f.label + requiredMark, _tapBox(
          _controllers[f.key]!.text.isEmpty ? '请选择' : _controllers[f.key]!.text,
          () => _pickTime(f.key), Icons.access_time));
      case SpecFieldType.picker:
        return _fieldGroup(f.label + requiredMark, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _tapBox(
            _controllers[f.key]!.text.isEmpty ? '请选择' : _controllers[f.key]!.text,
            () => _pickOption(f), Icons.expand_more),
          if (f.tip.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 5),
              child: Text(f.tip, style: const TextStyle(fontSize: 10.5, color: Color(0xFFF0AA2C)))),
        ]));
      case SpecFieldType.chips:
        return _fieldGroup(f.label + requiredMark, Wrap(spacing: 8, runSpacing: 8, children: f.options.map((o) {
          final on = (_chips[f.key] ?? []).contains(o);
          return ChoiceChip(
            label: Text(o, style: TextStyle(fontSize: 11.5, color: on ? Colors.white : Colors.white70)),
            selected: on,
            selectedColor: const Color(0xFFD4302B),
            backgroundColor: const Color(0xFF101218),
            onSelected: (_) => _toggleChip(f.key, o),
          );
        }).toList()));
      case SpecFieldType.buildingUnit:
        // 装修管理 + 台账非空 → 房号改「台账在册房号」下拉（带业主/施工期预填），对齐小程序
        if (_type.code == specRenovation && context.read<AppStore>().renoLedger.isNotEmpty) {
          return _renoRoomField(f);
        }
        return _fieldGroup(f.label + requiredMark, Column(children: [
          Row(children: [
            Expanded(child: _dropdown('楼栋', _building, kBuildings, (v) => setState(() { _building = v; _unit = null; }), hint: '请选择')),
            const SizedBox(width: 10),
            Expanded(child: _dropdown('单元', _unit, _building == null ? const [] : unitsOf(_building!), (v) => setState(() => _unit = v), hint: '先选楼栋')),
          ]),
          const SizedBox(height: 8),
          _fieldCtrl(_detailCtrl, hint: f.hint.isEmpty ? '具体位置（选填）' : f.hint),
          if (joinedLocation.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('📍 $joinedLocation', style: const TextStyle(fontSize: 11, color: Color(0xFF6EE0AC)))),
        ]));
      case SpecFieldType.auto:
        return _fieldGroup(f.label, Container(
          width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(10)),
          child: Text(context.watch<AppStore>().me.name, style: const TextStyle(fontSize: 12.5, color: Colors.white54))));
      case SpecFieldType.textarea:
        return _fieldGroup(f.label + requiredMark, _fieldCtrl(
          _controllers[f.key]!, hint: f.hint, maxLines: 3));
      case SpecFieldType.number:
        return _fieldGroup(f.label + requiredMark, _fieldCtrl(
          _controllers[f.key]!, hint: f.hint, keyboard: TextInputType.number));
      case SpecFieldType.readonly:
        return _fieldGroup(f.label, Text(_controllers[f.key]!.text, style: const TextStyle(fontSize: 12.5, color: Colors.white54)));
      case SpecFieldType.text:
        return _fieldGroup(f.label + requiredMark, _fieldCtrl(_controllers[f.key]!, hint: f.hint));
    }
  }

  /// 装修·房号：台账在册房号下拉 + 业主/施工期预填提示（对齐小程序 reno 台账房号）
  Widget _renoRoomField(SpecField f) {
    final store = context.watch<AppStore>();
    final rooms = store.renoLedger;
    final picked = _renoByNorm(_renoRoomNorm ?? '');
    return _fieldGroup('房号' + (f.required ? ' *' : ''), Column(children: [
      _dropdown(
        '在册房号',
        _renoRoomNorm,
        rooms.map((r) => r.room).toList(),
        (v) => setState(() => _renoRoomNorm = v),
        hint: '请选择在册房号（${rooms.length} 户）',
      ),
      if (picked != null && _renoRoomNorm != null) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFF1FB573).withOpacity(0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF1FB573).withOpacity(0.3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('✅ 在册装修户：${picked.ownerName.isEmpty ? '业主未登记' : picked.ownerName}',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF6EE0AC), fontWeight: FontWeight.w600)),
            if (picked.periodRaw.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('施工期 ${picked.periodRaw}',
                    style: const TextStyle(fontSize: 11, color: Colors.white54)),
              ),
          ]),
        ),
      ],
      if (picked == null)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('🔒 房号取自《二次装修》台账在册户；未在册请先到「装修台账」页导入。',
              style: TextStyle(fontSize: 11, color: Color(0xFFF0AA2C))),
        ),
    ]));
  }

  Widget _fieldGroup(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70))),
    child,
  ]);

  Widget _fieldCtrl(TextEditingController ctrl, {String hint = '', int maxLines = 1, TextInputType? keyboard}) => TextField(
        controller: ctrl, maxLines: maxLines, keyboardType: keyboard,
        style: const TextStyle(fontSize: 12.5, color: Colors.white),
        decoration: _fieldDecoration(hint));

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        hintText: hint, hintStyle: const TextStyle(fontSize: 11.5, color: Colors.white30),
        filled: true, fillColor: const Color(0xFF101218),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.white12)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.white12)),
      );

  Widget _tapBox(String text, VoidCallback onTap, IconData icon) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
          child: Row(children: [
            Icon(icon, size: 15, color: Colors.white54),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, color: text == '请选择' ? Colors.white30 : Colors.white))),
          ]),
        ),
      );

  Widget _dropdown(String label, String? value, List<String> items, ValueChanged<String?> onChanged, {String hint = '请选择'}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: const Color(0xFF101218), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white12)),
            child: DropdownButton<String>(
              value: value, hint: Text(hint, style: const TextStyle(fontSize: 11.5, color: Colors.white30)),
              isExpanded: true, dropdownColor: const Color(0xFF1A1D24),
              style: const TextStyle(fontSize: 11.5, color: Colors.white),
              items: items.map((x) => DropdownMenuItem(value: x, child: Text(x, style: const TextStyle(fontSize: 11.5)))).toList(),
              onChanged: onChanged,
            ),
          ),
        ],
      );
}
