/// 通用照片显示组件：自动识别路径类型
///   cimg://xxx  → 云端照片，从 PhotoService.urlCache 取 dataURL 显示
///   /data/...   → 本地照片文件（旧数据 / 断网兜底）
/// 统一缩略图与大图预览都走这里，图片加载失败给占位图，不崩。

import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'cloud_api.dart';
import 'photo_service.dart';

/// 云端照片显示组件：
///   - 命中 PhotoService.urlCache → 直接显示
///   - 未命中（重启/换设备/别人拍的图）→ 主动调云端批量补拉，拉到后自动重绘
/// 之前是 StatelessWidget，只从内存缓存取，没命中就永远显示破图，这是测试单看不到照片的根因。
class PhotoImage extends StatefulWidget {
  final String path;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget Function(BuildContext)? errorBuilder;

  const PhotoImage(
    this.path, {
    super.key,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.errorBuilder,
  });

  @override
  State<PhotoImage> createState() => _PhotoImageState();
}

class _PhotoImageState extends State<PhotoImage> {
  static final Set<String> _fetching = <String>{};

  @override
  void initState() {
    super.initState();
    _ensureCloudPhoto();
  }

  @override
  void didUpdateWidget(covariant PhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _ensureCloudPhoto();
  }

  /// 云端图缓存没命中 → 按需补拉（同一张只拉一次，避免多卡片重复请求）
  Future<void> _ensureCloudPhoto() async {
    final path = widget.path;
    if (!PhotoService.isCloud(path)) return;
    if (PhotoService.urlCache.containsKey(path)) return;
    if (!_fetching.add(path)) return;
    try {
      // 大图（隐患/特作等照片 base64 可达 5~8MB）走长超时，避免 15s 普通超时→破图
      final res = await CloudApi.photoUrlsLarge([path]);
      final m = res?['photoUrls'];
      if (m is Map) {
        final v = m[path]?.toString();
        if (v != null && v.isNotEmpty) PhotoService.urlCache[path] = v;
      }
    } catch (_) {
    } finally {
      _fetching.remove(path);
    }
    if (mounted) setState(() {});
  }

  Widget _placeholder() => Container(
        width: widget.width, height: widget.height,
        color: const Color(0xFF2A2F3A),
        child: const Icon(Icons.broken_image_outlined, color: Colors.white30, size: 24),
      );

  @override
  Widget build(BuildContext context) {
    Widget fallback = _placeholder();
    if (widget.errorBuilder != null) fallback = widget.errorBuilder!(context);

    if (PhotoService.isCloud(widget.path)) {
      final dataUrl = PhotoService.urlCache[widget.path];
      if (dataUrl != null) {
        final comma = dataUrl.indexOf(',');
        if (comma > 0) {
          try {
            final bytes = base64Decode(dataUrl.substring(comma + 1));
            return Image.memory(bytes, fit: widget.fit, width: widget.width, height: widget.height,
                errorBuilder: (_, __, ___) => fallback);
          } catch (_) {
            return fallback;
          }
        }
      }
      // 正在补拉或补拉失败 → 占位（补拉完成会 setState 重绘）
      return fallback;
    }
    // 本地文件
    return Image.file(File(widget.path), fit: widget.fit, width: widget.width, height: widget.height,
        errorBuilder: (_, __, ___) => fallback);
  }
}

/// 大图预览弹窗（统一入口）：全屏 + 手势捏合缩放 / 拖动 / 双击放大还原
void previewPhoto(BuildContext context, String path) {
  showDialog(
    context: context,
    builder: (_) => Dialog.fullscreen(
      backgroundColor: const Color(0xFF0A0A0C),
      child: _ZoomPreview(path: path),
    ),
  );
}

/// 手势缩放大图：双指捏合、单指拖动、双击切换 1x/2.5x
class _ZoomPreview extends StatefulWidget {
  final String path;
  const _ZoomPreview({super.key, required this.path});

  @override
  State<_ZoomPreview> createState() => _ZoomPreviewState();
}

class _ZoomPreviewState extends State<_ZoomPreview> {
  final TransformationController _ctrl = TransformationController();
  double _scale = 1.0;

  void _zoomBy(double factor) {
    final next = (_scale * factor).clamp(1.0, 6.0);
    _ctrl.value = Matrix4.identity()..scale(next);
    setState(() => _scale = next);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Stack(children: [
      Positioned.fill(child: GestureDetector(
        // 双击：放大到 2.5x / 还原
        onDoubleTap: () {
          final next = _scale > 1.2 ? 1.0 : 2.5;
          _ctrl.value = Matrix4.identity()..scale(next);
          setState(() => _scale = next);
        },
        child: InteractiveViewer(
          transformationController: _ctrl,
          minScale: 1.0,
          maxScale: 6.0,
          panEnabled: true,
          boundaryMargin: EdgeInsets.zero,
          onInteractionEnd: (_) {
            final s = _ctrl.value.getMaxScaleOnAxis();
            if ((s - _scale).abs() > 0.01) setState(() => _scale = s);
          },
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: PhotoImage(widget.path, fit: BoxFit.contain),
          ),
        ),
      )),
      // 顶部关闭
      Positioned(top: 0, left: 0, right: 0, child: SafeArea(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 26),
              onPressed: () => Navigator.pop(context)),
          const Spacer(),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
            child: Text('${(_scale * 100).round()}%', style: const TextStyle(fontSize: 12, color: Colors.white))),
        ]),
      ))),
      // 底部：操作提示 + 缩放按钮 + 关闭
      Positioned(bottom: 0, left: 0, right: 0, child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('双指捏合缩放 · 单指拖动 · 双击放大',
            style: TextStyle(fontSize: 11, color: Colors.white54)),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _zoomBtn(Icons.remove, () => _zoomBy(0.7)),
          const SizedBox(width: 18),
          _zoomBtn(Icons.refresh, () {
            _ctrl.value = Matrix4.identity();
            setState(() => _scale = 1.0);
          }),
          const SizedBox(width: 18),
          _zoomBtn(Icons.add, () => _zoomBy(1.4)),
          const SizedBox(width: 28),
          SizedBox(height: 40, child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
            child: const Text('关闭'))),
        ]),
        const SizedBox(height: 12),
      ]))),
    ]);
  }

  Widget _zoomBtn(IconData icon, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(width: 42, height: 42,
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.14), shape: BoxShape.circle),
      child: Icon(icon, color: Colors.white, size: 22)),
  );
}
