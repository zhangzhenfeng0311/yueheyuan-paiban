/// 专项治理台账 Excel 导出（周期筛选 + 现场照片嵌进单元格）
/// 列头/字段口径与小程序 pages/stat/ledger-* 台账导出页一一对应。
///
/// 照片直接嵌在对应照片列的单元格里（OOXML drawing，见 xlsx_inline_images.dart），
/// 同一格多张竖排，行高自动按张数撑开；云图 cimg:// 优先取内存缓存，
/// 未命中走 paibanApi.photoUrls 批量取回；本地水印图直接读文件。

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../cloud_api.dart';
import '../constants.dart';
import '../models.dart';
import '../photo_service.dart';
import '../xlsx_inline_images.dart';

/// 各专项导出的 Excel 表头（与小程序 HEADERS 一致）
const Map<String, List<String>> kSpecialLedgerHeaders = {
  specWeiting: [
    '序号', '发现日期', '发现时间', '违停位置', '车牌号',
    '车辆类型', '违规类型', '处置方式', '处置人', '处置时间',
    '整改状态', '工单照片', '整改照片', '备注', '创建人',
    '创建时间', '工单状态',
  ],
  specNonmotor: [
    '序号', '发现位置', '车牌号', '车辆类型', '车辆描述',
    '处置方式', '处置人', '处置时间', '存放位置', '备注',
    '清理前照片', '清理后照片', '创建人', '创建时间', '工单状态',
  ],
  specPile: [
    '序号', '发现日期', '发现时间', '堆物位置', '堆物类型',
    '堆物描述', '具体位置', '处置方式', '处置人', '处置时间',
    '整改状态', '复查日期', '现场照片', '整改照片', '联合执法照片', '备注', '创建人',
    '创建时间', '工单状态',
  ],
  specRent: [
    '序号', '发现方式', '发现日期', '房号', '业主姓名',
    '居住人数', '核实人', '核实日期', '情况说明', '核实结果',
    '是否上报平安办', '是否治理完毕', '工单照片', '平安办执法照片', '整改照片',
    '复查照片', '备注', '创建人', '创建时间', '工单状态',
  ],
  specBuild: [
    '序号', '发现日期', '发现人', '违建位置', '当事人/业主',
    '违建类型', '违建面积(㎡)', '情况描述', '处置方式', '整改期限',
    '工单照片', '整改状态', '复查日期', '复查结果', '备注',
    '整改照片', '复查照片', '执法现场照片', '创建人', '创建时间', '工单状态',
  ],
  specRenovation: [
    '序号', '登记日期', '房号', '检查部门', '业主姓名', '联系电话',
    '装修公司', '装修开始日期', '装修结束日期', '巡查日期', '巡查人',
    '违规情况', '治理前照片', '处置方式', '处置人', '整改期限',
    '整改状态', '复查日期', '复查结果', '备注', '治理后照片',
  ],
};

/// 导出结果
class SpecialExportResult {
  final String fileName;
  final int ticketCount;
  final int photoCount;
  final int failedCount;
  SpecialExportResult({
    this.fileName = '', this.ticketCount = 0,
    this.photoCount = 0, this.failedCount = 0,
  });
  bool get ok => fileName.isNotEmpty;
}

/// 状态文案：小程序各台账的 STATUS_LABEL（与本 App 的 acting/submitted/closed 对齐）
Map<String, String> _statusLabel(String bizType) {
  switch (bizType) {
    case specNonmotor:
      return const {stActing: '待清理', stSubmitted: '已存放', stClosed: '已闭环', stRejected: '整改中'};
    case specRenovation:
      return const {stActing: '已登记', stSubmitted: '整改中', stClosed: '已完成', stRejected: '整改中'};
    case specRent:
      return const {stActing: '待核实', stSubmitted: '已上报', stClosed: '已闭环', stRejected: '治理中'};
    case specBuild:
      return const {stActing: '待处置', stSubmitted: '已复查', stClosed: '已闭环', stRejected: '整改中'};
    default:
      return const {stActing: '待处置', stSubmitted: '已处置', stClosed: '已闭环', stRejected: '整改中'};
  }
}

String _f(SpecialTicket s, String key) => (s.fields[key] ?? '').trim();

String _actor(SpecialTicket s, String Function(String) userName) {
  final a = _f(s, 'actor');
  return a.isNotEmpty ? a : userName(s.creatorId);
}

List<Map<String, String>> _inspections(SpecialTicket s) {
  final raw = s.fields['inspections'];
  if (raw == null || raw.isEmpty) return const [];
  try {
    final dec = jsonDecode(raw);
    if (dec is List) {
      return dec.map((e) {
        if (e is! Map) return <String, String>{};
        return e.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
      }).toList();
    }
  } catch (_) {}
  return const [];
}

/// 工单归属日期：优先发现/登记日期，缺失时用创建日期
DateTime? ticketDateOf(SpecialTicket s) {
  final raw = s.foundDate.isNotEmpty ? s.foundDate : s.created;
  if (raw.length < 10) return null;
  return DateTime.tryParse(raw.substring(0, 10));
}

bool ticketInPeriod(SpecialTicket s, DateTime? start, DateTime? end) {
  if (start == null && end == null) return true;
  final d = ticketDateOf(s);
  if (d == null) return false;
  final day = DateTime(d.year, d.month, d.day);
  if (start != null && day.isBefore(DateTime(start.year, start.month, start.day))) return false;
  if (end != null && day.isAfter(DateTime(end.year, end.month, end.day))) return false;
  return true;
}

String _fmtDay(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _periodText(DateTime? start, DateTime? end) =>
    start == null ? '全部' : '${_fmtDay(start)}至${_fmtDay(end ?? start)}';

class _PhotoData {
  final Uint8List bytes;
  final String ext;
  final int w;
  final int h;
  _PhotoData(this.bytes, this.ext, {this.w = 0, this.h = 0});
}

/// 照片取回器：预取去重 → 直接登记为 Excel 单元格图片
class LedgerPhotoCollector {
  /// 每张缩略图占的像素高度（与 xlsx_inline_images 的 _thumbSlotH 一致）
  static const int slicePx = 54;
  final Map<String, _PhotoData> _cache = {};
  final List<XlsxImage> images = <XlsxImage>[];
  /// 行号 → 该行最多照片张数（用于撑高行高）
  final Map<int, int> rowCounts = <int, int>{};
  final Set<String> failed = <String>{};

  Future<void> prefetch(Iterable<String> refs) async {
    final cloud = <String>[];
    for (final ref in refs) {
      if (ref.isEmpty || _cache.containsKey(ref)) continue;
      if (PhotoService.isCloud(ref)) {
        final cached = PhotoService.urlCache[ref];
        if (cached != null) {
          await _putDataUrl(ref, cached);
        } else {
          cloud.add(ref);
        }
      } else {
        try {
          final f = File(ref);
          if (await f.exists()) {
            final raw = _PhotoData(await f.readAsBytes(), _extOfPath(ref));
            _cache[ref] = await _compressForExcel(raw);
          } else {
            failed.add(ref);
          }
        } catch (_) {
          failed.add(ref);
        }
      }
    }
    // 未命中缓存的云图：分批取回（云函数单批最多 40，这里留余量）
    for (int i = 0; i < cloud.length; i += 8) {
      final batch = cloud.skip(i).take(8).toList();
      try {
        final res = await CloudApi.photoUrls(batch);
        final m = res?['photoUrls'];
        if (m is Map) {
          for (final ref in batch) {
            final v = m[ref]?.toString();
            if (v != null && v.isNotEmpty) {
              await _putDataUrl(ref, v);
            } else {
              failed.add(ref);
            }
          }
        } else {
          failed.addAll(batch);
        }
      } catch (_) {
        failed.addAll(batch);
      }
    }
  }

  Future<void> _putDataUrl(String ref, String dataUrl) async {
    final comma = dataUrl.indexOf(',');
    if (comma < 0) {
      failed.add(ref);
      return;
    }
    final mime = dataUrl.substring(0, comma).toLowerCase();
    String ext = 'png';
    if (mime.contains('jpeg') || mime.contains('jpg')) ext = 'jpg';
    else if (mime.contains('webp')) ext = 'webp';
    else if (mime.contains('gif')) ext = 'gif';
    else if (mime.contains('pdf')) ext = 'pdf';
    try {
      final raw = _PhotoData(base64Decode(dataUrl.substring(comma + 1)), ext);
      _cache[ref] = await _compressForExcel(raw);
    } catch (_) {
      failed.add(ref);
    }
  }

  /// 导出专用压缩：拍照水印图是 1500px 的 PNG，照片类内容用 PNG 存储极浪费。
  /// 统一转成 JPEG（质量 82）+ 最长边限制 1600px：单元格里只有约 100px 高，
  /// 即使放大看也足够清晰；单张体积从 1~3MB 降到 100~300KB，整本台账缩小一个数量级。
  /// PDF / GIF 等非静态位图原样保留；压缩后反而更大也保留原样；任一步失败都不影响导出。
  static const int _maxSide = 1600;
  static const int _quality = 82;

  Future<_PhotoData> _compressForExcel(_PhotoData src) async {
    // 非位图（PDF 附件等）不碰
    if (['pdf', 'gif'].contains(src.ext) || src.bytes.isEmpty) return src;
    try {
      final decoded = img.decodeImage(src.bytes);
      if (decoded == null) return src;
      final sw = decoded.width;
      final sh = decoded.height;
      // 已经是很小的 JPEG（如二次导入）不必重复编码，但要记宽高供等比缩略
      if (src.ext == 'jpg' && src.bytes.length <= 120 * 1024) {
        return _PhotoData(src.bytes, src.ext, w: sw, h: sh);
      }
      final longest = sw > sh ? sw : sh;
      img.Image working = decoded;
      if (longest > _maxSide) {
        final s = _maxSide / longest;
        working = img.copyResize(
          decoded,
          width: (sw * s).round(),
          height: (sh * s).round(),
          interpolation: img.Interpolation.average,
        );
      }
      final out = img.encodeJpg(working, quality: _quality);
      // 压完更大（极小图 / 纯色图）就留原样
      if (out.length >= src.bytes.length) {
        return _PhotoData(src.bytes, src.ext, w: sw, h: sh);
      }
      return _PhotoData(Uint8List.fromList(out), 'jpg', w: working.width, h: working.height);
    } catch (_) {
      return src;
    }
  }

  String _extOfPath(String p) {
    final i = p.lastIndexOf('.');
    if (i < 0) return 'png';
    final e = p.substring(i + 1).toLowerCase();
    const allowed = {'png', 'jpg', 'jpeg', 'webp', 'gif', 'pdf'};
    if (!allowed.contains(e)) return 'png';
    return e == 'jpeg' ? 'jpg' : e;
  }

  /// 把 [refs] 的照片直接嵌到 (row,col) 单元格，返回单元格说明文字
  String cell({required int row, required int col, required List<String> refs}) {
    if (col < 0 || refs.isEmpty) return '';
    int ok = 0;
    for (int i = 0; i < refs.length; i++) {
      final d = _cache[refs[i]];
      if (d == null || d.bytes.isEmpty) {
        failed.add(refs[i]);
        continue;
      }
      images.add(XlsxImage(
        col: col,
        row: row,
        fromOffsetPx: i * slicePx,
        toOffsetPx: (i + 1) * slicePx,
        bytes: d.bytes,
        ext: d.ext,
        srcW: d.w,
        srcH: d.h,
      ));
      ok++;
    }
    final prev = rowCounts[row] ?? 0;
    if (ok > prev) rowCounts[row] = ok;
    final miss = refs.length - ok;
    if (miss > 0) return '$ok 张（$miss 张取回失败）';
    return ok > 0 ? '$ok 张' : '';
  }
}

void _appendRow(dynamic sheet, List<String> row) =>
    sheet.appendRow(row.map((c) => TextCellValue(c)).toList());

/// 导出指定专项类型、指定周期的台账（含照片）；返回 ZIP 文件名与统计
Future<SpecialExportResult> exportSpecialLedger(
  List<SpecialTicket> tickets, {
  required String bizType,
  required String Function(String) userName,
  List<RenoLedger> renoLedger = const [],
  DateTime? startDate,
  DateTime? endDate,
  List<String>? selectedIds,
}) async {
  final type = specTypeOf(bizType);
  final heads = kSpecialLedgerHeaders[bizType];
  if (type == null || heads == null) return SpecialExportResult();

  final scoped = (startDate == null && endDate == null)
      ? List<SpecialTicket>.from(tickets)
      : tickets.where((s) => ticketInPeriod(s, startDate, endDate)).toList();
  if (selectedIds != null && selectedIds.isNotEmpty) {
    final sel = selectedIds.toSet();
    scoped.removeWhere((s) => !sel.contains(s.id));
  }
  if (scoped.isEmpty) return SpecialExportResult(ticketCount: 0);

  // 先批量把这一周期涉及的照片取回来（缓存命中不重复请求）
  final photoRefs = <String>{};
  for (final s in scoped) {
    photoRefs.addAll(s.photoPaths.where((x) => x.isNotEmpty));
    photoRefs.addAll(s.resultPhotos.where((x) => x.isNotEmpty));
    for (final v in s.stagePhotos.values) {
      photoRefs.addAll(v.where((x) => x.isNotEmpty));
    }
  }
  final photos = LedgerPhotoCollector();
  await photos.prefetch(photoRefs);

  final excel = Excel.createExcel();
  final sheetName = '${type.name}台账';
  final sheet = excel[sheetName];
  excel.delete('Sheet1');

  final now = DateTime.now();
  final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  final period = _periodText(startDate, endDate);
  // 照片列加宽；行高按该行照片张数撑开（每张约 100px = 75pt）
  for (int i = 0; i < heads.length; i++) {
    if (heads[i].contains('照片')) sheet.setColumnWidth(i, 18);
  }
  String pcell(int row, String colName, List<String> refs) =>
      photos.cell(row: row, col: heads.indexOf(colName), refs: refs);
  sheet.appendRow([TextCellValue('悦和园 · ${type.name}台账｜周期 $period｜导出时间 $stamp｜共 ${scoped.length} 单｜照片已嵌入对应单元格')]);
  sheet.appendRow(heads.map((h) => TextCellValue(h)).toList());

  final sorted = [...scoped]..sort((a, b) => b.created.compareTo(a.created));
  final statusMap = _statusLabel(bizType);
  int serial = 0;

  // 装修台账：按「一次巡查一行」展开，与小程序 ledger-renovation 完全一致
  if (bizType == specRenovation) {
    final renoByName = <String, RenoLedger>{};
    for (final r in renoLedger) {
      renoByName[renoNormRoom(r.room)] = r;
    }
    for (final s in sorted) {
      final linked = renoByName[renoNormRoom(s.location)];
      final inspList = _inspections(s);
      final rows = inspList.isEmpty ? [<String, String>{}] : inspList;
      for (int i = 0; i < rows.length; i++) {
        final ins = rows[i];
        final str = (String key) => (ins[key] ?? '').toString();
        final top = ins.isEmpty;
        final inspector = str('inspector').isNotEmpty
            ? str('inspector')
            : (top ? userName(s.creatorId) : '');
        final line = serial + 1;
        final rowIdx = sheet.maxRows;
        _appendRow(sheet, [
          '$line',
          s.foundDate,
          s.location,
          _f(s, 'checkDept'),
          linked?.ownerName ?? _f(s, 'ownerName'),
          _f(s, 'phone'),
          _f(s, 'company'),
          linked?.workStart ?? '',
          linked?.workEnd ?? '',
          str('date'),
          inspector,
          str('violation').isNotEmpty ? str('violation') : (top ? _f(s, 'violation') : ''),
          i == 0 ? pcell(rowIdx, '治理前照片', s.stagePhotos['before'] ?? s.photoPaths) : '',
          str('action').isNotEmpty ? str('action') : (top ? _f(s, 'disposeAction') : ''),
          str('actor').isNotEmpty ? str('actor') : (top ? _actor(s, userName) : ''),
          str('deadline').isNotEmpty ? str('deadline') : (top ? s.deadline : ''),
          str('rectifyStatus').isNotEmpty ? str('rectifyStatus') : (top ? _f(s, 'rectifyStatus') : ''),
          str('reviewDate').isNotEmpty ? str('reviewDate') : (top ? _f(s, 'reviewDate') : ''),
          str('reviewResult').isNotEmpty ? str('reviewResult') : (top ? _f(s, 'reviewResult') : ''),
          _f(s, 'remark'),
          i == 0 ? pcell(rowIdx, '治理后照片', s.stagePhotos['after'] ?? s.resultPhotos) : '',
        ]);
        serial++;
      }
    }
  } else {
    for (final s in sorted) {
      final line = ++serial;
      final rowIdx = sheet.maxRows;
      final List<String> row;
      switch (bizType) {
        case specWeiting:
          // 违停的「违规位置/区域」是普通文本字段，录入时存进 fields['location']，
          // s.location 只在楼栋联动类型才写入，故这里要回退到 fields，兼容新旧数据。
          final weitingLoc = s.location.isNotEmpty ? s.location : _f(s, 'location');
          row = [
            '$line', s.foundDate, s.foundTime, weitingLoc,
            _f(s, 'plateNumber'), _f(s, 'vehicleType'),
            _f(s, 'violationType').replaceAll(',', '、'),
            _f(s, 'disposeAction'), _actor(s, userName), _f(s, 'actionTime'),
            _f(s, 'rectifyStatus'),
            pcell(rowIdx, '工单照片', s.stagePhotos['before'] ?? s.photoPaths),
            pcell(rowIdx, '整改照片', s.stagePhotos['after'] ?? s.resultPhotos),
            _f(s, 'remark'), userName(s.creatorId), s.created,
            statusMap[s.status] ?? s.status,
          ];
          break;
        case specNonmotor:
          row = [
            '$line', s.location.isEmpty ? _f(s, 'foundLocation') : s.location,
            _f(s, 'plateNumber'), _f(s, 'vehicleType'), _f(s, 'vehicleDesc'),
            _f(s, 'disposeAction'), _actor(s, userName), _f(s, 'actionTime'),
            _f(s, 'storeLocation'), _f(s, 'remark'),
            pcell(rowIdx, '清理前照片', s.stagePhotos['before'] ?? s.photoPaths),
            pcell(rowIdx, '清理后照片', s.stagePhotos['after'] ?? s.resultPhotos),
            userName(s.creatorId), s.created, statusMap[s.status] ?? s.status,
          ];
          break;
        case specPile:
          row = [
            '$line', s.foundDate, s.foundTime, s.location,
            _f(s, 'pileType'), _f(s, 'pileDesc'), _f(s, 'ownerRoom'),
            _f(s, 'disposeAction'), _actor(s, userName), _f(s, 'actionTime'),
            _f(s, 'rectifyStatus'), _f(s, 'reviewDate'),
            pcell(rowIdx, '现场照片', s.stagePhotos['before'] ?? s.photoPaths),
            pcell(rowIdx, '整改照片', s.stagePhotos['after'] ?? s.resultPhotos),
            pcell(rowIdx, '联合执法照片', s.stagePhotos['enforce'] ?? const []),
            _f(s, 'remark'), userName(s.creatorId), s.created,
            statusMap[s.status] ?? s.status,
          ];
          break;
        case specRent:
          row = [
            '$line', _f(s, 'foundMethod'), s.foundDate, s.location,
            _f(s, 'ownerName'), _f(s, 'occupantCount'),
            _f(s, 'verifier').isNotEmpty ? _f(s, 'verifier') : userName(s.creatorId),
            _f(s, 'verifyDate'), _f(s, 'situation'), _f(s, 'verifyResult'),
            _f(s, 'reportedToPinganban'), _f(s, 'governanceDone'),
            pcell(rowIdx, '工单照片', s.stagePhotos['before'] ?? s.photoPaths),
            pcell(rowIdx, '平安办执法照片', s.stagePhotos['enforce'] ?? const []),
            pcell(rowIdx, '整改照片', s.stagePhotos['after'] ?? s.resultPhotos),
            pcell(rowIdx, '复查照片', s.stagePhotos['review'] ?? const []),
            _f(s, 'remark'), userName(s.creatorId), s.created,
            statusMap[s.status] ?? s.status,
          ];
          break;
        case specBuild:
          row = [
            '$line', s.foundDate,
            _f(s, 'foundBy').isNotEmpty ? _f(s, 'foundBy') : userName(s.creatorId),
            s.location, _f(s, 'ownerName'), _f(s, 'buildType'), _f(s, 'buildArea'),
            _f(s, 'description'), _f(s, 'disposeAction'), s.deadline,
            pcell(rowIdx, '工单照片', s.stagePhotos['before'] ?? s.photoPaths),
            _f(s, 'rectifyStatus'), _f(s, 'reviewDate'), _f(s, 'reviewResult'),
            _f(s, 'remark'),
            pcell(rowIdx, '整改照片', s.stagePhotos['after'] ?? s.resultPhotos),
            pcell(rowIdx, '复查照片', s.stagePhotos['review'] ?? const []),
            pcell(rowIdx, '执法现场照片', s.stagePhotos['enforce'] ?? const []),
            userName(s.creatorId), s.created, statusMap[s.status] ?? s.status,
          ];
          break;
        default:
          row = [
            '$line', s.foundDate, s.location, s.title,
            pcell(rowIdx, '现场照片', s.photoPaths), _f(s, 'remark'),
            userName(s.creatorId), s.created, statusMap[s.status] ?? s.status,
          ];
      }
      _appendRow(sheet, row);
    }
  }

  // 行高：照片张数 × 100px（75pt），保证同格多张竖排不重叠
  for (final e in photos.rowCounts.entries) {
    sheet.setRowHeight(e.key, e.value * 42.0);
  }

  final raw = excel.encode();
  if (raw == null) return SpecialExportResult(ticketCount: scoped.length);
  final xlsx = XlsxEmbedder.embed(raw, photos.images);

  final dir = await getTemporaryDirectory();
  final name = '悦和园${type.name}台账_${period}_含照片.xlsx';
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(xlsx);
  await Share.shareXFiles([XFile(file.path)], subject: name);

  return SpecialExportResult(
    fileName: name,
    ticketCount: scoped.length,
    photoCount: photos.images.length,
    failedCount: photos.failed.length,
  );
}
