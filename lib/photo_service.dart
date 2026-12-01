/// 照片服务：拍照 / 相册选图 → 烧录水印 → 本地保存 → 上传云端
/// 水印用 Flutter 原生 Canvas 绘制（支持中文），不依赖第三方图像包。
/// 上云：水印png转base64上传到云端PG表，成功返回 cimg://id；失败保留本地路径兜底。

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart';
import 'cloud_api.dart';
import 'location_service.dart';
import 'geocode_service.dart';

/// 水印上的业务信息
class PhotoMeta {
  final String project;   // 项目/系统名
  final String location;  // 位置（楼栋单元 / 房间号）
  final String shooter;   // 拍摄人
  final String note;      // 说明（单号 / 问题摘要）
  PhotoMeta({required this.project, required this.location, required this.shooter, this.note = ''});
}

class PhotoService {
  static final ImagePicker _picker = ImagePicker();
  /// 原生照片处理通道：PNG→JPEG 走 Android Bitmap.compress，避免纯 Dart 逐像素慢 10 秒
  static const MethodChannel _photoChannel = MethodChannel('yhy/photo');

  /// 云图 dataURL 缓存：cimg://id -> data:image/...;base64,...
  /// App 内拍照后立即显示用；下次启动由 store.pull 从云端重新填充。
  static final Map<String, String> urlCache = {};
  static const String cloudPrefix = 'cimg://';
  static bool isCloud(String path) => path.startsWith(cloudPrefix);

  /// 调相机拍照，返回水印后云端 fileID（断网则本地路径）；取消返回 null
  static Future<String?> takePhoto(PhotoMeta meta, {String kind = 'misc'}) async {
    final x = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2400);
    if (x == null) return null;
    return _bakeAndUpload(x.path, meta, kind);
  }

  /// 从相册选一张
  static Future<String?> pickFromGallery(PhotoMeta meta, {String kind = 'misc'}) async {
    final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2400);
    if (x == null) return null;
    return _bakeAndUpload(x.path, meta, kind);
  }

  /// 从相册一次勾选多张：逐张烧水印 + 上传，返回处理成功的全部引用。
  /// 取消返回空列表；其中某一张处理失败不影响其余张。
  static Future<List<String>> pickMultiFromGallery(PhotoMeta meta, {String kind = 'misc'}) async {
    final xs = await _picker.pickMultiImage(imageQuality: 85, maxWidth: 2400);
    if (xs.isEmpty) return const <String>[];
    final out = <String>[];
    for (final x in xs) {
      try {
        out.add(await _bakeAndUpload(x.path, meta, kind));
      } catch (_) {
        // 单张失败跳过，继续处理后面选中的照片
      }
    }
    return out;
  }

  /// 应用内多选相册选出的原图路径 → 逐张烧水印 + 上传（单张失败跳过）
  static Future<List<String>> bakeUploadMany(List<String> paths, PhotoMeta meta, {String kind = 'misc'}) async {
    final out = <String>[];
    for (final p in paths) {
      try {
        out.add(await _bakeAndUpload(p, meta, kind));
      } catch (_) {}
    }
    return out;
  }

  /// 烧水印 → 上传云端 → 返回 fileID（失败保留本地路径）
  static Future<String> _bakeAndUpload(String src, PhotoMeta meta, String kind) async {
    final localPath = await _bake(src, meta);
    // 落盘按实际扩展名（水印 JPEG）决定上传 ext，避免硬编码 png
    final ext = localPath.endsWith('.png') ? 'png' : 'jpeg';
    try {
      final fid = await uploadFile(localPath, ext: ext);
      if (fid != null) {
        // 上传成功，本地临时文件可删（省空间）；删失败也无妨
        try { final f = File(localPath); if (await f.exists()) await f.delete(); } catch (_) {}
        return fid;
      }
    } catch (_) {}
    return localPath; // 断网/上传失败 → 本地路径兜底
  }

  /// 把本地文件字节上传到云端，成功返回 cimg://id，失败返回 null。
  /// 小图走单次上传；大图自动分片（网关 body 上限约 100KB，整张必被 413 拦）。
  /// 供拍照上传 + 老照片补传共用。
  static Future<String?> uploadFile(String localPath, {String ext = 'png'}) async {
    try {
      final bytes = await File(localPath).readAsBytes();
      return await uploadBytes(bytes, ext: ext);
    } catch (_) {
      return null;
    }
  }

  /// 字节数组上传：≤ 90KB base64 直接传；更大自动分片再合并。
  static Future<String?> uploadBytes(List<int> bytes, {String ext = 'png'}) async {
    try {
      final b64 = base64Encode(bytes);
      const int chunkSize = 96000; // 网关 body 上限约 100KB，加大单片(留 4KB 余量给 JSON 外壳) → 分片次数更少、上传更快
      if (b64.length <= chunkSize) {
        final res = await CloudApi.uploadPhoto(b64, ext: ext);
        if (res != null && res['fileID'] != null) {
          final fid = res['fileID'] as String;
          if (res['url'] != null) urlCache[fid] = res['url'] as String;
          return fid;
        }
        return null;
      }
      // 分片上传
      final uploadId = 'u${DateTime.now().microsecondsSinceEpoch}${bytes.length}';
      final total = (b64.length + chunkSize - 1) ~/ chunkSize;
      for (var i = 0; i < total; i++) {
        final piece = b64.substring(i * chunkSize,
            (i + 1) * chunkSize < b64.length ? (i + 1) * chunkSize : b64.length);
        final ok = await CloudApi.uploadPhotoChunk(
          uploadId: uploadId, index: i, total: total, base64: piece, ext: ext);
        if (!ok) return null;
      }
      final res = await CloudApi.finishPhotoUpload(uploadId: uploadId, total: total, ext: ext);
      if (res != null && res['fileID'] != null) {
        final fid = res['fileID'] as String;
        if (res['url'] != null) urlCache[fid] = res['url'] as String;
        return fid;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 把时间/位置/拍摄人烧进照片像素
  static Future<String> _bake(String srcPath, PhotoMeta meta) async {
    final bytes = await File(srcPath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final src = frame.image;

    // 最长边压到 1500：现场留痕足够看清水印，同时控制 base64 体积（上云走 HTTP）
    const int maxSide = 1500;
    final double scale = (src.width > maxSide || src.height > maxSide)
        ? maxSide / (src.width > src.height ? src.width : src.height)
        : 1.0;
    final int w = (src.width * scale).round();
    final int h = (src.height * scale).round();

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      src,
      ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint(),
    );

    final double barH = 118;
    final double top = h - barH;
    // 底部半透明黑条
    canvas.drawRect(ui.Rect.fromLTWH(0, top, w.toDouble(), barH), ui.Paint()..color = const Color(0xC4000000));
    // 顶部党建红压边
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), 8), ui.Paint()..color = const Color(0xFFD4302B));

    final double left = 22;
    final double maxTextW = w - 44;
    final double now = DateTime.now().millisecondsSinceEpoch.toDouble();
    final String stamp =
        '${DateTime.now().year}-${_p(DateTime.now().month)}-${_p(DateTime.now().day)} '
        '${_p(DateTime.now().hour)}:${_p(DateTime.now().minute)}';

    // 第一行：项目名（红底白字标签感）
    _text(canvas, meta.project, left, top + 12, 30, const Color(0xFFFFFFFF), ui.FontWeight.w700, maxTextW);
    // 第二行：位置（房间号 + GPS 坐标双保险）
    // GPS 优先读缓存（App 前台每 90 秒上报时顺带缓存，零耗时）；无缓存才现场快速定位 3 秒。
    // 这样即使拍照时房间号还没填，水印上也有真实经纬度，不会是空的。
    final gps = await LocationReporter.instance.currentForWatermark();
    // 中文地名优先（平时上报时已缓存，拍照零等待）；拿不到再回退经纬度。
    String place = '';
    if (gps != null) {
      place = await GeocodeService.instance.lookup(gps[0], gps[1]) ?? '';
    }
    final coord = gps != null
        ? '${gps[0].toStringAsFixed(6)}, ${gps[1].toStringAsFixed(6)}'
        : '';
    // 地名和坐标同时有：地名为主、坐标附后（小字）；只有其一就显示其一。
    final geoPart = place.isNotEmpty
        ? (coord.isNotEmpty ? '$place · $coord' : place)
        : coord;
    final room = meta.location.trim();
    final String locLine;
    if (room.isNotEmpty && geoPart.isNotEmpty) locLine = '位置：$room · $geoPart';
    else if (room.isNotEmpty) locLine = '位置：$room';
    else if (geoPart.isNotEmpty) locLine = '位置：$geoPart';
    else locLine = '位置：未获取（请授权定位）';
    _text(canvas, locLine, left, top + 50, 21, const Color(0xFFE8E8E8), ui.FontWeight.w500, maxTextW);
    // 第三行：拍摄人 + 时间
    _text(canvas, '拍摄：${meta.shooter}   $stamp', left, top + 82, 23, const Color(0xFFBFBFBF), ui.FontWeight.normal, maxTextW);
    // 右下角单号（若有）
    if (meta.note.isNotEmpty) {
      _text(canvas, meta.note, left, top + 108, 18, const Color(0xFF9E9E9E), ui.FontWeight.normal, maxTextW);
    }
    // 防篡改角标
    _text(canvas, '现场留存 · 时间戳 ${now.toInt()}', left, 16, 20, const Color(0xFFFFFFFF), ui.FontWeight.w600, maxTextW);

    final picture = recorder.endRecording();
    final out = await picture.toImage(w, h);
    // 先出 PNG 字节（引擎原生编码），再转 JPEG。
    // 关键提速：PNG→JPEG 交给 Android 原生 Bitmap.compress（毫秒级），
    // 不再用 image 包 decodePng+encodeJpg 纯 Dart 逐像素（1500px 大图要 10+ 秒）。
    final pngBytes = (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    Uint8List jpgBytes;
    try {
      final native = await _photoChannel.invokeMethod<dynamic>('pngToJpeg', {
        'png': pngBytes, 'quality': 82,
      });
      if (native == null || (native as List).isEmpty) throw 'empty jpeg';
      // 通道可能返回 Uint8List 或 List<int>，统一转成 Uint8List
      jpgBytes = native is Uint8List ? native : Uint8List.fromList(native.cast<int>());
    } catch (_) {
      // 原生通道不可用（如模拟器/异常）时回退 image 包，保证功能不丢
      jpgBytes = img.encodeJpg(img.decodePng(pngBytes)!, quality: 82);
    }

    final dir = await getApplicationDocumentsDirectory();
    final photoDir = Directory('${dir.path}/paiban_photos');
    if (!photoDir.existsSync()) photoDir.createSync(recursive: true);
    final file = File('${photoDir.path}/${now.toInt()}.jpg');
    await file.writeAsBytes(jpgBytes);
    return file.path;
  }

  static String _p(int n) => n.toString().padLeft(2, '0');

  /// 用 Paragraph 绘制中文（Canvas 直接 drawText 不支持中文）
  static void _text(ui.Canvas canvas, String text, double x, double y, double size,
      Color color, ui.FontWeight weight, double maxWidth) {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      fontSize: size,
      fontWeight: weight,
      textAlign: ui.TextAlign.left,
      maxLines: 1,
      ellipsis: '…',
    ))
      ..pushStyle(ui.TextStyle(color: color, fontSize: size, fontWeight: weight))
      ..addText(text);
    final p = builder.build();
    p.layout(ui.ParagraphConstraints(width: maxWidth));
    canvas.drawParagraph(p, ui.Offset(x, y));
  }

  /// 删除照片文件（删单时清理）
  static Future<void> remove(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// ===== PDF 附件 =====

  /// 选一个 PDF 并上传云端（base64 存 paiban_photos，与照片同通道）
  /// 返回 {'ref': 'cimg://id' 或本地路径, 'name': 文件名}；取消返回 null；出错返回 {'error': 提示}
  static Future<Map<String, String>?> pickPdf({String kind = 'firecheck'}) async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: false,
    );
    if (r == null || r.files.isEmpty) return null;
    final f = r.files.single;
    if (f.size > 30 * 1024 * 1024) {
      return {'error': 'PDF 超过 30MB 上限（当前 ${(f.size / 1024 / 1024).toStringAsFixed(1)}MB），请压缩后再传'};
    }
    final name = f.name;
    try {
      final bytes = f.size > 0 && f.path != null
          ? await File(f.path!).readAsBytes()
          : f.bytes!;
      final fid = await uploadBytes(bytes, ext: 'pdf');
      if (fid != null) return {'ref': fid, 'name': name};
      // 断网兜底：PDF 留本地（不上云，跨设备不共享，联网后重新上传即可）
      return {'ref': f.path ?? '', 'name': name};
    } catch (e) {
      return {'error': '读取 PDF 失败：$e'};
    }
  }

  /// 打开一个 PDF 引用（cimg://id 或本地路径）：
  /// 云端的取 base64 写临时文件 → 系统分享面板（WPS/浏览器等打开）
  static Future<void> openPdf(String ref, String name) async {
    String? path;
    if (isCloud(ref)) {
      String? dataUrl = urlCache[ref];
      if (dataUrl == null) {
        final res = await CloudApi.photoUrls([ref]);
        if (res != null && res['photoUrls'] is Map) {
          final m = (res['photoUrls'] as Map).cast<String, dynamic>();
          dataUrl = m[ref]?.toString();
          if (dataUrl != null) urlCache[ref] = dataUrl;
        }
      }
      if (dataUrl == null) throw '云端文件取回失败，请检查网络后重试';
      final comma = dataUrl.indexOf(',');
      final bytes = base64Decode(dataUrl.substring(comma + 1));
      final dir = await getTemporaryDirectory();
      final safeName = name.isEmpty ? '附件_${DateTime.now().millisecondsSinceEpoch}.pdf' : name;
      path = '${dir.path}/$safeName';
      await File(path).writeAsBytes(bytes, flush: true);
    } else {
      path = ref;
      if (!await File(path).exists()) throw '本地文件不存在';
    }
    await Share.shareXFiles([XFile(path, mimeType: 'application/pdf')], text: name);
  }
}
