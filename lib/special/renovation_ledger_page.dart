/// 装修台账·在册房号（对齐小程序 renovation 台账导入）
/// 入口：装修管理列表页顶部「📋 装修台账·在册房号 N 户」入口卡 → 本页面
/// 功能：统计 + 搜索 + 在册清单 + 📥 导入 Excel（本地解析，覆盖式，同一房号留最新）
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xlsx;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Border;
import 'package:flutter/painting.dart' show Border;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../constants.dart';
import '../models.dart';
import '../store.dart';

class RenovationLedgerPage extends StatefulWidget {
  const RenovationLedgerPage({super.key});

  @override
  State<RenovationLedgerPage> createState() => _RenovationLedgerPageState();
}

class _RenovationLedgerPageState extends State<RenovationLedgerPage> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  bool _importing = false;
  String _importMsg = ''; // 最近一次导入结果
  bool _selMode = false;
  final Set<String> _selected = <String>{};
  bool _confirmDelete = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 在册房号清单
  List<RenoLedger> _rows(AppStore store) {
    final all = List<RenoLedger>.from(store.renoLedger);
    if (_search.isEmpty) return all;
    final kw = _search.toLowerCase();
    all.removeWhere((r) =>
        !(r.room.toLowerCase().contains(kw) ||
            r.ownerName.toLowerCase().contains(kw) ||
            r.periodRaw.toLowerCase().contains(kw)));
    return all;
  }

  /// 已建单 / 未巡查统计
  int _ticketCountFor(AppStore store, String roomNorm) =>
      store.specialTickets
          .where((s) => s.bizType == specRenovation &&
              renoNormRoom(s.location) == roomNorm)
          .length;

  /// 本年统计：施工期年份 == 当前年（workYear 为 0 则取 importedAt 年份）
  int _currentYearCount(AppStore store) {
    final y = DateTime.now().year;
    int c = 0;
    for (final r in store.renoLedger) {
      final yr = r.workYear != 0 ? r.workYear : int.tryParse(r.importedAt.substring(0, 4)) ?? 0;
      if (yr == y) c++;
    }
    return c;
  }

  /// 从指定文件路径解析导入（本地 xlsx → 在册房号）
  Future<void> _importFile(File file) async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _importMsg = '';
    });
    if (!await file.exists()) {
      setState(() {
        _importing = false;
        _importMsg = '未选择文件，导入取消';
      });
      return;
    }
    try {
      final bytes = await file.readAsBytes();
      // 先归一化 xlsx（去 WPS 的 customHeight/customWidth 标记），规避 excel 4.0.6 的
      // 「custom numOfmtId starts at N」解析 bug（WPS 保存的表带大量 cellXfs + 高序号自定义数字格式）
      final norm = _normalizeXlsx(bytes);
      final excel = xlsx.Excel.decodeBytes(norm);
      // 优先读第一个有「房号」列的工作表，否则读第一个工作表
      final sheets = excel.sheets;
      xlsx.Sheet? target;
      for (final s in sheets.values) {
        if (_locateHeaderRow(s) >= 0) {
          target = s;
          break;
        }
      }
      target ??= sheets.values.first;
      final rows = _parseSheet(target!);
      if (rows.isEmpty) {
        setState(() {
          _importing = false;
          _importMsg = '未读取到在册房号（请确认表内有「房号」列）';
        });
        return;
      }
      // 覆盖式导入：本地+云端按 roomNorm 去重，同一房号留最新
      context.read<AppStore>().importRenoLedger(rows);
      setState(() {
        _importing = false;
        _importMsg = '✅ 已导入 ${rows.length} 户在册房号（覆盖式）';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('✅ 导入成功！已导入 ${rows.length} 户装修台账'),
          backgroundColor: const Color(0xFF1FB573),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ));
      }
    } catch (e) {
      setState(() {
        _importing = false;
        _importMsg = '导入失败：$e';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('❌ 导入失败：$e'),
          backgroundColor: const Color(0xFFD4302B),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ));
      }
    }
  }

  /// 打开系统文件选择器（过滤 xlsx）→ 解析导入
  /// 在手机上：选「从微信导入」时，选择器里能直接翻到微信发来的《二次装修》表
  Future<void> _pickAndImport() async {    if (_importing) return;
    File? file;
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'xls'],
        dialogTitle: '选择装修台账 Excel（《二次装修》表）',
        withData: false,
      );
      file = res != null ? File(res.files.first.path!) : null;
    } catch (_) {}
    if (file == null || !await file.exists()) {
      setState(() => _importMsg = '未选择文件，导入取消');
      return;
    }
    await _importFile(file);
  }

  /// 归一化 xlsx 字节：剥掉 styles.xml 里的 <numFmts>（自定义数字格式 41-44），
  /// 并把 cellXfs 里引用这些自定义格式的 numFmtId="4x" 重映射回 "0"（General）。
  /// 规避 excel 4.0.6 解析 WPS 保存的表时「custom numFmtId starts at 164」崩溃。
  /// 关键：重打包时除 styles 外的条目全部用 STORE 原样拷贝，避免 DEFLATE 重压缩把 zip 弄坏。
  /// 失败/无可解析内容则原样返回，不阻塞导入。
  Uint8List _normalizeXlsx(List<int> bytes) {
    final out = Uint8List.fromList(bytes);
    try {
      final zc = ZipDecoder().decodeBytes(out);
      final newArc = Archive();
      var patched = false;
      for (final f in zc) {
        final raw = f.content as List<int>;
        if (f.name == 'xl/styles.xml') {
          var s = utf8.decode(raw, allowMalformed: true);
          final hadNumFmts = RegExp(r'<numFmts count="\d+">.*?</numFmts>', dotAll: true).hasMatch(s);
          s = s.replaceAll(RegExp(r'<numFmts count="\d+">.*?</numFmts>', dotAll: true), '');
          s = s.replaceAll(RegExp(r'numFmtId="4\d"'), 'numFmtId="0"');
          newArc.addFile(ArchiveFile(f.name, 0, s, ArchiveFile.STORE));
          patched = patched || hadNumFmts;
        } else {
          newArc.addFile(ArchiveFile(f.name, 0, raw, ArchiveFile.STORE));
        }
      }
      if (!patched) return out; // 没有 numFmts，原表 excel 能直接读
      return Uint8List.fromList(ZipEncoder().encode(newArc)!);
    } catch (_) {
      return out; // 归一化失败则用原字节，交给 parse 自行兜底
    }
  }

  /// 前 10 行内定位含「房号」的表头行；找不到返回 -1
  int _locateHeaderRow(xlsx.Sheet sheet) {
    final max = sheet.maxRows;
    final scan = max < 10 ? max : 10;
    for (var i = 0; i < scan; i++) {
      final row = sheet.row(i);
      if (row.isEmpty) continue;
      for (var j = 0; j < row.length; j++) {
        final v = row[j]?.value?.toString().trim() ?? '';
        if (v == '房号' || v.contains('房号')) return i;
      }
    }
    return -1;
  }

  /// 解析单个工作表 → List<RenoLedger>
  List<RenoLedger> _parseSheet(xlsx.Sheet sheet) {
    final headerRow = _locateHeaderRow(sheet);
    if (headerRow < 0) return <RenoLedger>[];
    final row = sheet.row(headerRow);
    final headers = <String>[];
    for (var j = 0; j < row.length; j++) {
      headers.add(row[j]?.value?.toString().trim() ?? '');
    }
    int findCol(String kw) {
      for (var j = 0; j < headers.length; j++) {
        if (headers[j].contains(kw)) return j;
      }
      return -1;
    }
    final cRoom = findCol('房号');
    if (cRoom < 0) return <RenoLedger>[];
    final cOwner = findCol('业主姓名') >= 0
        ? findCol('业主姓名')
        : (findCol('业主') >= 0 ? findCol('业主') : findCol('房主'));
    // 施工期：优先「施工起始日期」，退化到「施工期 / 工期 / 进场 / 日期」
    int cPeriod = findCol('施工起始日期');
    if (cPeriod < 0) cPeriod = findCol('施工期');
    if (cPeriod < 0) cPeriod = findCol('工期');
    if (cPeriod < 0) cPeriod = findCol('进场');
    if (cPeriod < 0) cPeriod = findCol('日期');

    final now = DateTime.now().toIso8601String();
    final out = <RenoLedger>[];
    for (var i = headerRow + 1; i < sheet.maxRows; i++) {
      final cells = sheet.row(i);
      if (cells.length <= cRoom) continue;
      final room = cells[cRoom]?.value?.toString().trim() ?? '';
      if (room.isEmpty) continue;
      final norm = renoNormRoom(room);
      if (norm.isEmpty) continue;
      final owner = cOwner >= 0 ? (cells[cOwner]?.value?.toString().trim() ?? '') : '';
      final periodRaw = cPeriod >= 0 ? (cells[cPeriod]?.value?.toString().trim() ?? '') : '';
      final p = renoParsePeriod(periodRaw);
      out.add(RenoLedger(
        room: room,
        roomNorm: norm,
        ownerName: owner,
        periodRaw: periodRaw,
        workStart: p.workStart,
        workEnd: p.workEnd,
        workYear: p.year,
        importedAt: now,
      ));
    }
    return out;
  }

  void _deleteOne(String roomNorm) {
    final store = context.read<AppStore>();
    showDialog(context: context, builder: (_) => AlertDialog(
      backgroundColor: const Color(0xFF1A1D24),
      title: const Text('删除在册房号', style: TextStyle(color: Colors.white, fontSize: 15)),
      content: Text('确认从台账删除「$roomNorm」？删除后建单页不再预填该房号。',
          style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context),
            child: const Text('取消', style: TextStyle(color: Colors.white54))),
        TextButton(onPressed: () {
          store.deleteRenoLedger(roomNorm);
          Navigator.pop(context);
        }, child: const Text('删除', style: TextStyle(color: Color(0xFFE85C5C), fontWeight: FontWeight.w700))),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final total = store.renoLedger.length;
    final withTicket = store.renoLedger.where((r) => _ticketCountFor(store, r.roomNorm) > 0).length;
    final rows = _rows(store);
    final c = const Color(0xFF9B6BE8); // 装修紫
    final isAdmin = store.me.isAdmin;

    void _toggleSel(String roomNorm) {
      setState(() {
        if (_selected.contains(roomNorm)) _selected.remove(roomNorm);
        else _selected.add(roomNorm);
      });
    }

    Future<void> _exportExcel(List<RenoLedger> picked, String label) async {
      final excel = xlsx.Excel.createExcel();
      final sheet = excel['装修台账'];
      excel.delete('Sheet1');
      sheet.appendRow(['序号', '房号', '业主姓名', '施工期原文', '施工开始', '施工结束', '施工年份', '导入时间'].map((h) => xlsx.TextCellValue(h)).toList());
      int i = 0;
      for (final r in picked) {
        sheet.appendRow([
          xlsx.TextCellValue('${++i}'),
          xlsx.TextCellValue(r.room),
          xlsx.TextCellValue(r.ownerName),
          xlsx.TextCellValue(r.periodRaw),
          xlsx.TextCellValue(r.workStart),
          xlsx.TextCellValue(r.workEnd),
          xlsx.TextCellValue(r.workYear.toString()),
          xlsx.TextCellValue(r.importedAt),
        ]);
      }
      final raw = excel.encode();
      if (raw == null) return;
      final dir = Directory.systemTemp;
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '').substring(0, 15);
      final file = File('${dir.path}/悦和园装修台账_${label}_$stamp.xlsx');
      await file.writeAsBytes(raw);
      await Share.shareXFiles([XFile(file.path)], subject: '装修台账·$label');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出 ${picked.length} 户（$label）')));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_selMode ? '已选 ${_selected.length} 户' : '装修台账 · 在册房号'),
        backgroundColor: const Color(0xFF7D1A17),
        actions: [
          if (_selMode) ...[
            IconButton(tooltip: '全选/取消', icon: Icon(_selected.length == rows.length ? Icons.deselect : Icons.select_all), onPressed: () => setState(() {
              if (_selected.length == rows.length) _selected.clear();
              else _selected.addAll(rows.map((r) => r.roomNorm));
            })),
            IconButton(tooltip: '退出多选', icon: const Icon(Icons.close), onPressed: () => setState(() {
              _selMode = false; _selected.clear(); _confirmDelete = false;
            })),
          ] else ...[
            IconButton(tooltip: '导出Excel', icon: const Icon(Icons.file_download_outlined), onPressed: () async {
              if (store.renoLedger.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无在册房号可导出')));
                return;
              }
              await _exportExcel(store.renoLedger, '全量');
            }),
            IconButton(tooltip: '多选删除/导出', icon: const Icon(Icons.checklist_outlined), onPressed: () => setState(() {
              _selMode = true; _selected.clear(); _confirmDelete = false;
            })),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 统计卡
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.withOpacity(0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withOpacity(0.4))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Text('📋 在册房号', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                const Spacer(),
                Text('$total 户', style: TextStyle(fontSize: 13, color: c, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _stat('已建单', '$withTicket', const Color(0xFF6EE0AC)),
                _stat('未巡查', '${total - withTicket}', const Color(0xFFE8912C)),
                _stat('本年在册', '${_currentYearCount(store)}', const Color(0xFF4C8CE8)),
                _stat('年度累计装修', '${store.renoYearTotal(DateTime.now().year)}', const Color(0xFFFF8A80)),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          // 搜索框
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _search = v.trim()),
            style: const TextStyle(fontSize: 12.5, color: Colors.white),
            decoration: InputDecoration(
              hintText: '搜索房号 / 业主 / 施工期',
              hintStyle: const TextStyle(fontSize: 11.5, color: Colors.white30),
              prefixIcon: const Icon(Icons.search, size: 17, color: Colors.white38),
              filled: true, fillColor: const Color(0xFF1A1D24),
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2A2E3A))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2A2E3A))),
            ),
          ),
          const SizedBox(height: 12),
          // 导入入口（对齐小程序：从微信发来的《二次装修》表直接导入）
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('📥 导入《二次装修》台账', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 6),
              const Text('先收到 Excel 到手机，再从这里导入：', style: TextStyle(fontSize: 11, color: Colors.white38)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: _importing ? null : _pickAndImport,
                      style: FilledButton.styleFrom(backgroundColor: c),
                      icon: _importing
                          ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 1.6, color: Colors.white))
                          : const Icon(Icons.chat_outlined, size: 17),
                      label: Text(_importing ? '导入中…' : '📱 从微信导入'),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: _importing ? null : _pickAndImport,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c,
                        side: const BorderSide(color: Color(0xFF3A3F4B)),
                        backgroundColor: const Color(0xFF101218),
                      ),
                      icon: const Icon(Icons.folder_outlined, size: 17),
                      label: const Text('📁 从手机文件', style: TextStyle(fontSize: 12.5)),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 7),
              const Text('两个入口都走系统文件选择器：从微信发来的《二次装修》表，在弹窗里点「微信 / 来自微信」就能选到。',
                  style: TextStyle(fontSize: 10.5, color: Colors.white38, height: 1.4)),
            ]),
          ),
          if (_importMsg.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_importMsg, style: TextStyle(fontSize: 11.5, color: _importMsg.startsWith('✅') ? const Color(0xFF6EE0AC) : const Color(0xFFE8912C))),
            ),
          const SizedBox(height: 8),
          if (_selMode)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(children: [
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: _selected.isEmpty ? null : () async {
                    final picked = rows.where((r) => _selected.contains(r.roomNorm)).toList();
                    await _exportExcel(picked, '选中 ${picked.length} 户');
                  },
                  icon: const Icon(Icons.file_download_outlined, size: 17),
                  label: Text('导出选中 ${_selected.length} 户'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 42), foregroundColor: const Color(0xFF6EE0AC), side: const BorderSide(color: Color(0xFF1FB573))),
                )),
                const SizedBox(height: 8),
                if (!isAdmin)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('删除在册房号仅系统管理员可用', style: TextStyle(fontSize: 11, color: Colors.white38)))
                else if (!_confirmDelete)
                  SizedBox(width: double.infinity, child: OutlinedButton.icon(
                    onPressed: _selected.isEmpty ? null : () => setState(() => _confirmDelete = true),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: Text('删除选中 ${_selected.length} 户'),
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80), side: const BorderSide(color: Color(0xFFFF8A80))),
                  ))
                else
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFF8A80).withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFF8A80))),
                    child: Column(children: [
                      const Text('删除后在册房号将从台账移除（已建工单不受影响），确定吗？', style: TextStyle(fontSize: 12, color: Color(0xFFFFCDD2))),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: OutlinedButton(onPressed: () => setState(() => _confirmDelete = false), child: const Text('取消'))),
                        const SizedBox(width: 10),
                        Expanded(child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD4302B)),
                          onPressed: () {
                            final ids = List<String>.from(_selected);
                            setState(() { _selected.clear(); _confirmDelete = false; });
                            for (final id in ids) { store.deleteRenoLedger(id); }
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已删除 ${ids.length} 户')));
                          },
                          child: const Text('确认删除'),
                        )),
                      ]),
                    ]),
                  ),
              ]),
            ),
          Text('在册房号共 $total 户${_search.isNotEmpty ? '（已过滤 ${rows.length}）' : ''}', style: const TextStyle(fontSize: 11, color: Colors.white38)),
          const SizedBox(height: 8),
          // 在册清单
          if (rows.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
              child: Column(children: [
                const Icon(Icons.table_restaurant, size: 40, color: Colors.white30),
                const SizedBox(height: 10),
                Text(total == 0 ? '还没有在册房号' : '没有匹配的在册房号', style: const TextStyle(fontSize: 12.5, color: Colors.white54)),
                if (total == 0)
                  const Padding(padding: EdgeInsets.only(top: 6), child: Text('点上方「📥 导入装修台账 Excel」把《二次装修》表导入', style: TextStyle(fontSize: 11, color: Colors.white38))),
              ]),
            )
          else
            ...rows.map((r) {
              final card = _tile(r);
              if (!_selMode) return card;
              final sel = _selected.contains(r.roomNorm);
              return GestureDetector(
                onTap: () => _toggleSel(r.roomNorm),
                child: Stack(children: [
                  Opacity(opacity: sel ? 0.55 : 1.0, child: card),
                  Positioned(right: 14, top: 14, child: Checkbox(
                    value: sel,
                    onChanged: (_) => _toggleSel(r.roomNorm),
                    activeColor: c,
                  )),
                ]),
              );
            }),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _stat(String label, String val, Color col) => Padding(
        padding: const EdgeInsets.only(right: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: col)),
          Text(label, style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
        ]),
      );

  Widget _tile(RenoLedger r) {
    final tickets = _ticketCountFor(context.read<AppStore>(), r.roomNorm);
    final period = r.periodRaw.isEmpty ? '未填施工期' : r.periodRaw;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(r.room, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(width: 8),
          if (r.ownerName.isNotEmpty) Text(r.ownerName, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: (tickets > 0 ? const Color(0xFF1FB573) : const Color(0xFFE8912C)).withOpacity(0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(tickets > 0 ? '已建单 $tickets' : '未巡查', style: TextStyle(fontSize: 10, color: tickets > 0 ? const Color(0xFF6EE0AC) : const Color(0xFFE8912C))),
          ),
        ]),
        const SizedBox(height: 7),
        Row(children: [
          const Icon(Icons.date_range, size: 13, color: Colors.white38),
          const SizedBox(width: 4),
          Text(period, style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
        ]),
        if (r.workStart.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text('施工 ${r.workStart} ~ ${r.workEnd.isEmpty ? '?' : r.workEnd}', style: const TextStyle(fontSize: 10.5, color: Colors.white38)),
          ),
        if (context.read<AppStore>().me.isAdmin)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              GestureDetector(
                onTap: () => _deleteOne(r.roomNorm),
                child: const Text('删除该房号', style: TextStyle(fontSize: 11, color: Color(0xFFE85C5C), fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
      ]),
    );
  }
}
