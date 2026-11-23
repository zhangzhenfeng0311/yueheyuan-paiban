/// 通用照片组件：拍照 / 相册选图 → 自动加水印 → 缩略图预览（可删、可放大）
/// 用于巡视建单、执行反馈、内部开单、完工填报四处。

import 'dart:io';
import 'package:flutter/material.dart';
import 'photo_service.dart';

class PhotoPickerWidget extends StatefulWidget {
  final List<String> paths;
  final ValueChanged<List<String>> onChanged;
  /// 返回水印业务信息（每次拍照时取当前表单最新值）
  final PhotoMeta Function() metaBuilder;
  final String label;

  const PhotoPickerWidget({
    super.key,
    required this.paths,
    required this.onChanged,
    required this.metaBuilder,
    this.label = '现场照片',
  });

  @override
  State<PhotoPickerWidget> createState() => _PhotoPickerWidgetState();
}

class _PhotoPickerWidgetState extends State<PhotoPickerWidget> {
  bool _busy = false;

  Future<void> _add(bool camera) async {
    setState(() => _busy = true);
    try {
      final path = camera
          ? await PhotoService.takePhoto(widget.metaBuilder())
          : await PhotoService.pickFromGallery(widget.metaBuilder());
      if (path != null) {
        widget.onChanged([...widget.paths, path]);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('照片处理失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _preview(String path) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.file(File(path), fit: BoxFit.contain),
          const SizedBox(height: 12),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭', style: TextStyle(color: Colors.white))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        SizedBox(width: 76, child: Text(widget.label, style: const TextStyle(fontSize: 13, color: Colors.white70))),
        Expanded(child: Row(children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _add(true),
            icon: const Icon(Icons.photo_camera_outlined, size: 16),
            label: const Text('拍照'),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF6EE0AC), side: const BorderSide(color: Color(0xFF1FB573)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _add(false),
            icon: const Icon(Icons.photo_library_outlined, size: 16),
            label: const Text('相册'),
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFA9CCFF), side: const BorderSide(color: Color(0xFF3D8BF2)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
          ),
        ])),
      ]),
      if (_busy) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Row(children: [SizedBox(width: 76), SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 8), Text('水印处理中…', style: TextStyle(fontSize: 12, color: Colors.white60))])),
      if (widget.paths.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10, left: 76),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            ...widget.paths.asMap().entries.map((e) => GestureDetector(
                  onTap: () => _preview(e.value),
                  child: Stack(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(e.value), width: 68, height: 68, fit: BoxFit.cover)),
                    Positioned(right: 0, top: 0, child: GestureDetector(
                      onTap: () {
                        PhotoService.remove(e.value);
                        widget.onChanged(widget.paths.where((p) => p != e.value).toList());
                      },
                      child: Container(padding: const EdgeInsets.all(3), decoration: const BoxDecoration(color: Color(0xFFD4302B), shape: BoxShape.circle), child: const Icon(Icons.close, size: 11, color: Colors.white)),
                    )),
                  ]),
                )),
          ]),
        ),
      if (widget.paths.isEmpty)
        const Padding(padding: EdgeInsets.only(top: 8, left: 76), child: Text('未添加照片（拍照自动带水印）', style: TextStyle(fontSize: 11, color: Colors.white38))),
    ]);
  }
}
