/// PDF 在线预览 / 下载页
/// 打开流程：从云端取回 base64（或读本地兜底路径）→ 写系统临时目录 → 系统分享面板
/// （手机装了 WPS/浏览器等 PDF 阅读器即可直接在线翻页看）；
/// 下载按钮：保存到 Download 目录（WPS 可访问），方便随时再打开。
/// 断网时云端取回失败 → 提示改用系统应用打开兜底。

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../cloud_api.dart';
import '../photo_service.dart';

class PdfPreviewPage extends StatefulWidget {
  final String ref; // cimg://id 或本地路径
  final String name;
  const PdfPreviewPage({super.key, required this.ref, required this.name});

  @override
  State<PdfPreviewPage> createState() => _PdfPreviewPageState();
}

class _PdfPreviewPageState extends State<PdfPreviewPage> {
  String? _localPath; // 已取回/下载好的本地 PDF 路径
  String _errMsg = '';
  bool _opening = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final path = await _fetchLocal();
      setState(() {
        _localPath = path;
        _errMsg = '';
      });
      // 取回后直接弹系统 PDF 阅读器「在线预览」
      await _openWithSystem();
    } catch (e) {
      setState(() => _errMsg = '在线预览失败：$e');
    }
  }

  /// 云端 cimg://id → 取 base64 写临时文件；本地路径直接返回
  Future<String> _fetchLocal() async {
    if (PhotoService.isCloud(widget.ref)) {
      String? dataUrl = PhotoService.urlCache[widget.ref];
      if (dataUrl == null) {
        final res = await CloudApi.photoUrls([widget.ref]);
        if (res != null && res['photoUrls'] is Map) {
          final m = (res['photoUrls'] as Map).cast<String, dynamic>();
          dataUrl = m[widget.ref]?.toString();
          if (dataUrl != null) PhotoService.urlCache[widget.ref] = dataUrl;
        }
      }
      if (dataUrl == null) throw '云端文件取回失败，请检查网络';
      final comma = dataUrl.indexOf(',');
      final bytes = base64Decode(dataUrl.substring(comma + 1));
      final safeName = widget.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/paiban_pdf_$safeName');
      await f.writeAsBytes(bytes, flush: true);
      return f.path;
    }
    final f = File(widget.ref);
    if (!await f.exists()) throw '本地文件不存在（断网上传失败时可能已失效）';
    return f.path;
  }

  /// 弹系统分享面板：WPS / 浏览器等 PDF 阅读器直接打开（在线预览体验）
  Future<void> _openWithSystem() async {
    final p = _localPath;
    if (p == null) return;
    setState(() => _opening = true);
    try {
      await Share.shareXFiles([XFile(p, mimeType: 'application/pdf')], text: widget.name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('打开失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// 下载到手机 Download 目录（WPS 等可直接管理）
  Future<void> _save() async {
    final p = _localPath;
    if (p == null) return;
    setState(() => _saving = true);
    try {
      final dl = await getDownloadsDirectory();
      final safeName = widget.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final f = dl == null
          ? File(p) // iOS 无 Download 目录 → 直接分享临时文件
          : File('${dl.path}/$safeName');
      if (dl != null) {
        final src = File(p);
        await f.writeAsBytes(await src.readAsBytes(), flush: true);
      }
      await Share.shareXFiles([XFile(f.path, mimeType: 'application/pdf')], text: safeName);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('保存失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _localPath != null;
    return Scaffold(
      backgroundColor: const Color(0xFF101218),
      appBar: AppBar(
        backgroundColor: const Color(0xFF7D1A17),
        title: Row(children: [
          const Icon(Icons.picture_as_pdf, size: 16, color: Color(0xFFE85C5C)),
          const SizedBox(width: 6),
          Expanded(child: Text(widget.name, style: const TextStyle(fontSize: 14, color: Colors.white), overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          if (ready)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton.icon(
                onPressed: _saving ? null : _save,
                icon: Icon(_saving ? Icons.hourglass_top : Icons.download_outlined, size: 15),
                label: Text(_saving ? '保存中…' : '下载', style: const TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFF0AA2C),
                  side: const BorderSide(color: Color(0xFFF0AA2C)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                ),
              ),
            ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _errMsg.isNotEmpty || !ready && _errMsg.isEmpty
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  if (_errMsg.isEmpty)
                    const Icon(Icons.file_open, size: 44, color: Color(0xFFF0AA2C))
                  else
                    const Icon(Icons.error_outline, size: 44, color: Color(0xFFE85C5C)),
                  const SizedBox(height: 14),
                  Text(
                    _errMsg.isEmpty ? '正在从云端取回文件…' : _errMsg,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.6),
                  ),
                  const SizedBox(height: 16),
                  if (_errMsg.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _openWithSystem,
                      icon: const Icon(Icons.share, size: 16),
                      label: const Text('改用系统应用打开'),
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFF0AA2C), side: const BorderSide(color: Color(0xFFF0AA2C))),
                    ),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.file_open, size: 44, color: Color(0xFFF0AA2C)),
                  const SizedBox(height: 14),
                  Text('已弹出系统应用选择，选 WPS 或浏览器即可在线查看\n「$widget.name」', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.7)),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: _opening ? null : _openWithSystem,
                    icon: Icon(_opening ? Icons.hourglass_top : Icons.visibility_outlined, size: 15, color: const Color(0xFFF0AA2C)),
                    label: Text(_opening ? '打开中…' : '再次打开', style: const TextStyle(color: Color(0xFFF0AA2C), fontSize: 12.5)),
                  ),
                ]),
        ),
      ),
    );
  }
}
