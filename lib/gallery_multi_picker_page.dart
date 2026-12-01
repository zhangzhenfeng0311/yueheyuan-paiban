/// 应用内多选相册：自己画网格 + 右上角勾选圈 + 底部「发送(N)」
/// 绕开部分国产 ROM 系统图库不支持多选的问题（微信同款交互）。
/// 选中 AssetEntity → 确定后由 PhotoService 逐张加水印上传。

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

/// 返回选中的原图路径列表（本地临时路径，调用方负责加水印/上传/清理）
class GalleryMultiPickerPage extends StatefulWidget {
  final int max; // 最多可选张数，0=不限
  const GalleryMultiPickerPage({super.key, this.max = 0});

  @override
  State<GalleryMultiPickerPage> createState() => _GalleryMultiPickerPageState();
}

class _GalleryMultiPickerPageState extends State<GalleryMultiPickerPage> {
  List<AssetPathEntity> _albums = [];
  AssetPathEntity? _album;
  List<AssetEntity> _assets = [];
  final Set<String> _selected = <String>{}; // asset.id
  bool _loading = true;
  String? _error;
  int _page = 0;
  static const int _pageSize = 90;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final state = await PhotoManager.requestPermissionExtend();
      if (!state.isAuth && !state.isLimited) {
        setState(() { _loading = false; _error = '没有相册访问权限，请在系统设置里给本 App 开启「照片/相册」权限'; });
        return;
      }
      // 按创建时间倒序：最新的照片排在最前面（部分国产 ROM 默认是旧→新）
      final sortOption = FilterOptionGroup()
        ..addOrderOption(const OrderOption(type: OrderOptionType.createDate, asc: false));
      final albums = await PhotoManager.getAssetPathList(
        type: RequestType.image, hasAll: true, filterOption: sortOption,
      );
      if (albums.isEmpty) {
        setState(() { _loading = false; _error = '相册里没有图片'; });
        return;
      }
      _albums = albums;
      await _pickAlbum(albums.first);
    } catch (e) {
      setState(() { _loading = false; _error = '读取相册失败：$e'; });
    }
  }

  Future<void> _pickAlbum(AssetPathEntity a) async {
    setState(() { _album = a; _assets = []; _page = 0; _hasMore = true; _loading = true; });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_album == null || !_hasMore) return;
    final list = await _album!.getAssetListRange(start: _page * _pageSize, end: (_page + 1) * _pageSize);
    if (mounted) {
      setState(() {
        _assets.addAll(list);
        _page++;
        if (list.length < _pageSize) _hasMore = false;
        _loading = false;
      });
    }
  }

  void _toggle(AssetEntity a) {
    final id = a.id;
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        if (widget.max > 0 && _selected.length >= widget.max) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('最多只能选 ${widget.max} 张')));
          return;
        }
        _selected.add(id);
      }
    });
  }

  Future<void> _confirm() async {
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先勾选照片')));
      return;
    }
    final paths = <String>[];
    for (final a in _assets) {
      if (!_selected.contains(a.id)) continue;
      try {
        final f = await a.file;
        if (f != null) paths.add(f.path);
      } catch (_) {}
    }
    if (paths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('照片读取失败，请重试')));
      return;
    }
    if (mounted) Navigator.pop(context, paths);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1014),
      appBar: AppBar(
        title: _albums.isEmpty
            ? const Text('相册')
            : DropdownButton<AssetPathEntity>(
                value: _album,
                dropdownColor: const Color(0xFF1A1D24),
                underline: const SizedBox(),
                icon: const Icon(Icons.expand_more, color: Colors.white70),
                selectedItemBuilder: (_) => _albums.map((a) => Align(
                  alignment: Alignment.centerLeft,
                  child: Text(a.name, style: const TextStyle(fontSize: 16, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                )).toList(),
                items: _albums.map((a) => DropdownMenuItem(value: a, child: SizedBox(
                  width: 180, child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 14)),
                ))).toList(),
                onChanged: (a) { if (a != null) _pickAlbum(a); },
              ),
        actions: [
          if (_selected.isNotEmpty)
            TextButton(
              onPressed: _confirm,
              child: Text('确定(${_selected.length})', style: const TextStyle(color: Color(0xFF6EE0AC), fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.photo_library_outlined, size: 46, color: Colors.white24),
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.white60)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, style: FilledButton.styleFrom(backgroundColor: const Color(0xFF3D8BF2)), child: const Text('重新加载')),
            ])))
          : _loading && _assets.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : GridView.builder(
                  padding: const EdgeInsets.all(3),
                  itemCount: _assets.length + (_hasMore ? 1 : 0),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 3, mainAxisSpacing: 3),
                  itemBuilder: (_, i) {
                    if (i >= _assets.length) {
                      _loadMore();
                      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                    }
                    final a = _assets[i];
                    final sel = _selected.contains(a.id);
                    final order = _selected.toList().indexOf(a.id) + 1;
                    return Stack(children: [
                      Positioned.fill(child: FutureBuilder<Uint8List?>(
                        future: a.thumbnailDataWithSize(const ThumbnailSize(240, 240)),
                        builder: (_, snap) {
                          final bytes = snap.data;
                          if (bytes == null) return Container(color: const Color(0xFF1A1D24));
                          return Image.memory(bytes, fit: BoxFit.cover, width: double.infinity, height: double.infinity);
                        },
                      )),
                      Positioned.fill(child: Material(color: Colors.transparent, child: InkWell(onTap: () => _toggle(a), child: const SizedBox.expand()))),
                      Positioned(top: 5, right: 5, child: GestureDetector(
                        onTap: () => _toggle(a),
                        child: Container(
                          width: 24, height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: sel ? const Color(0xFF1FB573) : Colors.transparent,
                            border: Border.all(color: sel ? const Color(0xFF1FB573) : Colors.white70, width: 1.6),
                          ),
                          child: sel ? Center(child: Text('$order', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white))) : null,
                        ),
                      )),
                    ]);
                  },
                ),
      bottomNavigationBar: _assets.isEmpty ? null : SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: const BoxDecoration(color: Color(0xFF14161B), border: Border(top: BorderSide(color: Colors.white12))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Text('已选 ${_selected.length} 张', style: const TextStyle(fontSize: 14, color: Colors.white70)),
            const SizedBox(width: 12),
            // 自绘提交按钮：不依赖 FilledButton 主题，撑满剩余宽度，选中即可见可点
            Expanded(child: GestureDetector(
              onTap: _selected.isEmpty ? null : _confirm,
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _selected.isEmpty ? Colors.white12 : const Color(0xFF3D8BF2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.send, size: 17, color: _selected.isEmpty ? Colors.white38 : Colors.white),
                  const SizedBox(width: 7),
                  Text('发送(${_selected.length})', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _selected.isEmpty ? Colors.white38 : Colors.white)),
                ]),
              ),
            )),
          ]),
        ),
      ),
    );
  }
}
