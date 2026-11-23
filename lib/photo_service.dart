/// 照片服务：拍照 / 相册选图 → 烧录水印 → 本地保存
/// 水印用 Flutter 原生 Canvas 绘制（支持中文），不依赖第三方图像包。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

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

  /// 调相机拍照，返回加水印后的本地文件路径；取消返回 null
  static Future<String?> takePhoto(PhotoMeta meta) async {
    final x = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2400);
    if (x == null) return null;
    return _bake(x.path, meta);
  }

  /// 从相册选一张
  static Future<String?> pickFromGallery(PhotoMeta meta) async {
    final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2400);
    if (x == null) return null;
    return _bake(x.path, meta);
  }

  /// 把时间/位置/拍摄人烧进照片像素
  static Future<String> _bake(String srcPath, PhotoMeta meta) async {
    final bytes = await File(srcPath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final src = frame.image;

    // 最长边压到 2000，避免照片几 MB 撑爆本地存储
    const int maxSide = 2000;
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
    // 第二行：位置
    _text(canvas, '📍 ${meta.location}', left, top + 50, 25, const Color(0xFFE8E8E8), ui.FontWeight.w500, maxTextW);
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
    final bd = await out.toByteData(format: ui.ImageByteFormat.png);

    final dir = await getApplicationDocumentsDirectory();
    final photoDir = Directory('${dir.path}/paiban_photos');
    if (!photoDir.existsSync()) photoDir.createSync(recursive: true);
    final file = File('${photoDir.path}/${now.toInt()}.png');
    await file.writeAsBytes(bd!.buffer.asUint8List());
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
}
