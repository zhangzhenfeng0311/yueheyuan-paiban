/// 逆地理编码：GPS 坐标 → 中文地名（如「北京市朝阳区东坝乡」）
///
/// 设计原则（吸取百度地图 SDK 导致启动崩溃的教训）：
///  - 纯 HTTP 请求，不引入任何地图 SDK / native so，绝不影响 App 启动与稳定。
///  - 用免费无 key 的公共地名服务，用户不用再去申请地图 AK。
///  - 内存缓存 + 全局节流：平时上报轨迹时顺带查好，拍照烧水印时直接读缓存，零等待。
///  - 任何失败都静默返回 null，水印自动回退显示经纬度，绝不影响拍照主流程。

import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class GeocodeService {
  static final GeocodeService instance = GeocodeService._();
  GeocodeService._();

  final Map<String, String> _cache = {};
  DateTime _lastFetch = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastName;

  /// 全 App 最快 60 秒查一次，避免频繁请求（省流量、也礼貌对待免费服务）。
  static const Duration _minInterval = Duration(seconds: 60);

  /// 粗略坐标做 key（约 100 米精度）：小幅移动复用同一地名。
  String _key(double lat, double lng) =>
      '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';

  /// 坐标 → 中文地名；失败返回 null。
  Future<String?> lookup(double lat, double lng) async {
    final k = _key(lat, lng);
    final cached = _cache[k];
    if (cached != null) return cached;

    // 节流：60 秒内查过，直接复用上次地名（同一片区地名几乎不变）
    if (_lastName != null &&
        DateTime.now().difference(_lastFetch) < _minInterval) {
      return _lastName;
    }

    try {
      final uri = Uri.parse(
        'https://api.bigdatacloud.net/data/reverse-geocode-client'
        '?latitude=$lat&longitude=$lng&localityLanguage=zh',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        final parts = <String>[];
        final city = (d['city'] ?? '').toString();
        final locality = (d['locality'] ?? '').toString();
        String? township;
        final li = d['localityInfo'] as Map<String, dynamic>?;
        final admin = li?['administrative'] as List?;
        if (admin != null) {
          for (final a in admin) {
            if (a is Map && a['order'] == 9) {
              township = a['name']?.toString();
              break;
            }
          }
        }
        if (city.isNotEmpty && !parts.contains(city)) parts.add(city);
        if (locality.isNotEmpty && locality != city && !parts.contains(locality)) {
          parts.add(locality);
        }
        if (township != null && township.isNotEmpty && !parts.contains(township)) {
          parts.add(township);
        }
        var name = _toSimplified(parts.join(''));
        if (name.isNotEmpty) {
          _cache[k] = name;
          _lastName = name;
          _lastFetch = DateTime.now();
          return name;
        }
      }
    } catch (_) {
      // 断网 / 超时 / 解析失败：静默，水印回退坐标
    }
    return null;
  }

  /// 免费服务返回部分繁体字，转成简体，避免水印出现「朝陽區」。
  String _toSimplified(String s) {
    const map = {
      '朝陽': '朝阳', '區': '区', '臺': '台', '縣': '县',
      '鄉': '乡', '鎮': '镇', '樓': '楼', '東': '东', '門': '门',
    };
    var r = s;
    map.forEach((k, v) => r = r.replaceAll(k, v));
    return r;
  }
}
