/// 员工工作轨迹：前台定时采集 GPS 坐标并上报云端。
///
/// 设计原则（贴合红米4X 等老机器）：
///  - 只在 App 前台运行，进后台立即停止 —— 不引后台常驻服务，不耗电、不触发 MIUI 杀后台。
///  - 每 90 秒采一次，用低精度省电，失败静默重试，绝不影响主流程。
///  - 首次使用弹一次定位授权；被拒后不再打扰，只在上报方法里静默跳过。
///  - 上报的是 WGS84 原始 GPS 坐标；百度地图端统一转 BD09LL 显示。

import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'cloud_api.dart';
import 'geocode_service.dart';

class LocationReporter {
  static final LocationReporter instance = LocationReporter._();
  LocationReporter._();

  Timer? _timer;
  bool _running = false;
  bool _reporting = false;
  bool _permissionAsked = false;

  /// 最近一次成功定位的坐标（水印复用：App 前台每 90 秒上报时顺带缓存，
  /// 拍照烧水印直接读缓存，零额外定位耗时，不拖慢拍照）。
  double? cachedLat;
  double? cachedLng;
  DateTime? cachedAt;

  /// 水印取坐标：优先用 5 分钟内的缓存，否则现场快速定位一次（3 秒超时）。
  /// 绝不抛异常、绝不长时间阻塞；失败返回 null，水印退化为只显示房间号。
  Future<List<double>?> currentForWatermark() async {
    final now = DateTime.now();
    if (cachedLat != null && cachedLng != null && cachedAt != null &&
        now.difference(cachedAt!).inMinutes < 5) {
      return [cachedLat!, cachedLng!];
    }
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(seconds: 3),
      );
      cachedLat = pos.latitude;
      cachedLng = pos.longitude;
      cachedAt = DateTime.now();
      return [pos.latitude, pos.longitude];
    } catch (_) {
      return null;
    }
  }

  /// App 回前台、已登录时调用：立即上报一次 + 每 90 秒一次。
  void start({required String userId, required String userName}) {
    if (_running) return;
    _running = true;
    _report(userId: userId, userName: userName);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 90), (_) {
      _report(userId: userId, userName: userName);
    });
  }

  /// App 进入后台：停上报，省电省流量。
  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
  }

  /// 上一次上报 diagnosed 状态（仅内存，供界面/排查读取）：成功为 'ok'，失败为原因文案。
  String lastReportState = '尚未上报';

  Future<void> _report({required String userId, required String userName}) async {
    if (_reporting || userId.isEmpty) return;
    _reporting = true;
    try {
      // GPS 总开关开着才尝试实时定位
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) {
        lastReportState = '手机GPS总开关未开';
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && !_permissionAsked) {
        _permissionAsked = true;
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.whileInUse &&
          perm != LocationPermission.always) {
        lastReportState = '定位权限未授予';
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.low,
          timeLimit: const Duration(seconds: 8),
        );
      } catch (_) {
        // 室内 / 高楼 / 老机器 GPS 常常 8 秒定不到位：用系统最近一次已知位置兜底
      }
      pos ??= await Geolocator.getLastKnownPosition();
      if (pos == null) {
        lastReportState = '定位失败（建议在室外或开窗边）';
        return;
      }
      // 顺带缓存坐标，拍照烧水印时复用，避免重复定位拖慢拍照
      cachedLat = pos.latitude;
      cachedLng = pos.longitude;
      cachedAt = DateTime.now();
      // 顺带查一次中文地名并缓存，拍照烧水印时直接读、零等待（不阻塞上报）。
      GeocodeService.instance.lookup(pos.latitude, pos.longitude);
      final sent = await CloudApi.reportLocation(
        userId: userId,
        userName: userName,
        lat: pos.latitude,
        lng: pos.longitude,
        accuracy: pos.accuracy,
        timestamp: DateTime.now().toIso8601String(),
      );
      lastReportState = sent ? '已上报 ${_hhmm(DateTime.now())}' : '上报云端失败（检查网络）';
    } catch (_) {
      lastReportState = '定位/上报异常';
      // 绝不影响派单主流程
    } finally {
      _reporting = false;
    }
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
