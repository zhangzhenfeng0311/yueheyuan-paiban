/// 老照片补传：历史工单里存的是「提交方手机本地路径」(/data/user/0/...)，
/// 别的设备读不到 → 显示破图。这里在持有本地文件的设备上，把这些照片上传云端，
/// 换成 cimg:// 引用，再 upsert 回云端，其他设备即可看到。
///
/// 用法：对每条记录的 toJson() 调 [repairJsonPhotos]，返回 true 表示有路径被替换，
/// 调用方据此重建实体并 CloudApi.upsertOne(kind, json)。

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'photo_service.dart';

class PhotoRepair {
  /// 去重：同一本地路径本轮只传一次（多字段/多记录可能引用同图）
  static final Map<String, String> _done = <String, String>{};
  static bool _running = false;
  static bool get isRunning => _running;

  /// 把 json 中照片字段里的本地路径替换为云端引用。
  /// [listKeys] 照片字符串数组字段；[mapKeys] Map<String,List<String>> 照片字段；
  /// [nestedListKeys] 嵌套对象里的照片数组字段，点号路径如 'feedback.photoPaths'
  /// （巡视单执行反馈照嵌在 feedback 里，需单独指定才能补传）。
  /// 返回是否有改动（有改动才需要 upsert 回云端）。
  static Future<bool> repairJsonPhotos(
    Map<String, dynamic> json, {
    List<String> listKeys = const [],
    List<String> mapKeys = const [],
    List<String> nestedListKeys = const [],
  }) async {
    if (!_running) return false;
    var changed = false;

    Future<String> fixOne(String path, {String ext = 'png'}) async {
      if (PhotoService.isCloud(path)) return path;
      if (path.isEmpty || !path.startsWith('/')) return path;
      final cached = _done[path];
      if (cached != null) return cached;
      try {
        final f = File(path);
        if (!await f.exists()) return path; // 文件已不在本机，跳过
        // 按文件真实后缀定 ext（旧数据是 .png，新数据是 .jpg），不写死 png
        final realExt = path.toLowerCase().endsWith('.png') ? 'png' : (path.toLowerCase().endsWith('.jpg') || path.toLowerCase().endsWith('.jpeg') ? 'jpeg' : ext);
        final fid = await PhotoService.uploadFile(path, ext: realExt);
        if (fid == null) return path;
        _done[path] = fid;
        return fid;
      } catch (_) {
        return path;
      }
    }

    for (final key in listKeys) {
      final raw = json[key];
      if (raw is! List) continue;
      final isPdf = key.toLowerCase().contains('pdf');
      final out = <String>[];
      for (final e in raw) {
        final p = e.toString();
        final fixed = await fixOne(p, ext: isPdf ? 'pdf' : 'png');
        out.add(fixed);
        if (fixed != p) changed = true;
      }
      json[key] = out;
    }

    for (final key in mapKeys) {
      final raw = json[key];
      if (raw is! Map) continue;
      final out = <String, List<String>>{};
      for (final entry in raw.entries) {
        final arr = entry.value;
        if (arr is! List) {
          out[entry.key.toString()] = const [];
          continue;
        }
        final fixed = <String>[];
        for (final e in arr) {
          final p = e.toString();
          final f = await fixOne(p);
          fixed.add(f);
          if (f != p) changed = true;
        }
        out[entry.key.toString()] = fixed;
      }
      json[key] = out;
    }

    // 嵌套对象里的照片数组：如 feedback.photoPaths（巡视单执行反馈照）
    for (final pathKey in nestedListKeys) {
      final parts = pathKey.split('.');
      if (parts.length != 2) continue;
      final parent = json[parts[0]];
      if (parent is! Map) continue;
      final raw = parent[parts[1]];
      if (raw is! List) continue;
      final fixed = <String>[];
      for (final e in raw) {
        final p = e.toString();
        final f = await fixOne(p);
        fixed.add(f);
        if (f != p) changed = true;
      }
      parent[parts[1]] = fixed;
    }
    return changed;
  }

  /// 一轮补传开始/结束（store 调用，防止并发重复跑）。
  static Future<T> run<T>(Future<T> Function() body) async {
    if (_running) return body();
    _running = true;
    _done.clear();
    try {
      return await body();
    } finally {
      _running = false;
      _done.clear();
    }
  }
}
