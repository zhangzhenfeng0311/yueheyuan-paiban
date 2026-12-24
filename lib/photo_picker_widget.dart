/// 通用照片组件：拍照 / 相册选图 → 自动加水印 → 缩略图预览（可放大；已上传照片仅管理员/超级管理员可删除，普通用户不可删除）
/// 用于巡视建单、执行反馈、内部开单、完工填报四处。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'photo_service.dart';
import 'photo_image.dart';
import 'gallery_multi_picker_page.dart';
import 'store.dart';

class PhotoPickerWidget extends StatefulWidget {
  final List<String> paths;
  final ValueChanged<List<String>> onChanged;
  /// 返回水印业务信息（每次拍照时取当前表单最新值）
  final PhotoMeta Function() metaBuilder;
  final String label;
  /// 云端归档分类：tasks(巡视) / orders(派工) / feedback(反馈)
  final String kind;

  const PhotoPickerWidget({
    super.key,
    required this.paths,
    required this.onChanged,
    required this.metaBuilder,
    this.label = '现场照片',
    this.kind = 'misc',
  });

  @override
  State<PhotoPickerWidget> createState() => _PhotoPickerWidgetState();
}

class _PhotoPickerWidgetState extends State<PhotoPickerWidget> {
  bool _busy = false;

  Future<void> _add(bool camera) async {
    setState(() => _busy = true);
    try {
      if (camera) {
        // 拍照仍是一次一张
        final path = await PhotoService.takePhoto(widget.metaBuilder(), kind: widget.kind);
        if (path != null) widget.onChanged([...widget.paths, path]);
      } else {
        // 应用内自选相册（微信式多选：勾选圈+数字+发送N），绕开国产 ROM 系统图库单选问题
        final rawPaths = await Navigator.of(context).push<List<String>>(
          MaterialPageRoute(builder: (_) => const GalleryMultiPickerPage()),
        );
        if (rawPaths != null && rawPaths.isNotEmpty) {
          if (mounted) setState(() => _busy = true);
          final picked = await PhotoService.bakeUploadMany(rawPaths, widget.metaBuilder(), kind: widget.kind);
          if (picked.isNotEmpty) widget.onChanged([...widget.paths, ...picked]);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('照片处理失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _preview(String path) => previewPhoto(context, path);

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    // 已上传照片不可被普通用户删除；仅管理员/超级管理员可删除（其他项目也遵循该规则）
    final canDelete = store.me.isAdmin || store.me.isSuperAdmin;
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
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoImage(e.value, width: 68, height: 68)),
                    if (canDelete)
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
        const Padding(padding: EdgeInsets.only(top: 8, left: 76), child: Text('未添加照片（相册可一次多选，均自动带水印）', style: TextStyle(fontSize: 11, color: Colors.white38))),
      if (widget.paths.isNotEmpty && !canDelete)
        const Padding(padding: EdgeInsets.only(top: 6, left: 76), child: Text('已上传照片仅管理员/超级管理员可删除', style: TextStyle(fontSize: 11, color: Colors.white38))),
    ]);
  }
}
