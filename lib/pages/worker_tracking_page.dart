/// 员工工作轨迹（仅超级管理员可见）：全部注册员工名单 + 各自最新位置 + 一键在百度地图网页版看点位。
///
/// 数据来源（两条并行拉取）：
///   1) 注册用户名单：CloudApi.pull() 的 users（云端 app_users 表），已审核通过的自动进列表；
///   2) 最新位置：CloudApi.getLocations(me.id)（云端 worker_locations 表），按 userId 匹配到用户。
/// 权限：位置读取由云端强校验 callerId 必须是超管；本页入口用 me.isSuperAdmin 控制，双重保险。
///
/// ⚠️ 为什么不内嵌地图 SDK：flutter_baidu_mapapi 插件在本工程打包环境下 native
/// 核心类未进 dex，Flutter 启动自动注册插件时直接崩溃（"屡次停止运行"）。
/// 故改为纯列表 + 打开百度地图网页版 URI，零地图 SDK 依赖，App 启动绝不被地图拖垮。

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../cloud_api.dart';
import '../constants.dart';
import '../store.dart';
import 'package:provider/provider.dart';

class WorkerTrackingPage extends StatefulWidget {
  const WorkerTrackingPage({super.key});
  @override
  State<WorkerTrackingPage> createState() => _WorkerTrackingPageState();
}

class _WorkerTrackingPageState extends State<WorkerTrackingPage> {
  static const MethodChannel _browser = MethodChannel('yhy/browser');

  /// 每行 = 一个注册用户 + 可选位置（loc 为 null 表示未上报）
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  /// 开发期内置演示占位账号（云端并不存在这些人），不进入真实员工轨迹名单。
  static const Set<String> _demoIds = {'u_wang', 'u_li', 'u_zhao', 'u_sun'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final store = context.read<AppStore>();
    final me = store.me;
    // 客户端兜底：非超管直接不发请求
    if (!me.isSuperAdmin) {
      setState(() { _loading = false; _error = '仅超级管理员可查看员工位置'; });
      return;
    }
    // 并行拉：注册用户名单 + 员工位置
    final results = await Future.wait([
      CloudApi.pull(),
      CloudApi.getLocations(me.id),
    ]);
    final userData = results[0] as Map<String, dynamic>?;
    final locData = results[1] as Map<String, dynamic>?;
    if (!mounted) return;
    if (locData == null) {
      setState(() { _loading = false; _error = '读取失败，请检查网络后重试'; });
      return;
    }

    // 用户名单：优先云端实时名单（新注册审核通过后立即可见），失败回退本地 store
    List<Map<String, dynamic>> rawUsers;
    final cloudUsers = (userData?['users'] as List?)?.cast<Map<String, dynamic>>();
    if (cloudUsers != null && cloudUsers.isNotEmpty) {
      rawUsers = cloudUsers;
    } else {
      rawUsers = store.users.map((u) => u.toJson()).toList();
    }

    // 位置按 userId 建索引；顺便过滤开发期 curl 测试写入的假坐标（三重锁定，不误伤真实上报）
    final locMap = <String, Map<String, dynamic>>{};
    for (final r in (locData['locations'] as List?)?.cast<Map<String, dynamic>>() ?? []) {
      final uid = (r['userId'] ?? '').toString();
      final lat = (r['lat'] as num?)?.toDouble() ?? 0;
      final lng = (r['lng'] as num?)?.toDouble() ?? 0;
      final ts = (r['reportedAt'] ?? '').toString();
      final isTestPoint = (lat - 39.928617).abs() < 0.00001 && (lng - 116.40329).abs() < 0.00001;
      final isFixedTestTime = ts == '2026-11-30T16:18:00+08:00';
      if (uid == 'u_wang' && isTestPoint && isFixedTestTime) continue;
      locMap[uid] = r;
    }

    // 合并：以注册用户为主，每人附上自己的最新位置
    final rows = <Map<String, dynamic>>[];
    for (final u in rawUsers) {
      final id = (u['id'] ?? '').toString();
      if (id.isEmpty || _demoIds.contains(id)) continue;
      if (u['approved'] == false) continue; // 待审核的用户不显示
      rows.add({
        'userId': id,
        'userName': (u['name'] ?? id).toString(),
        'dept': (u['dept'] ?? '').toString(),
        'loc': locMap[id],
      });
    }
    // 有位置的排前面（按上报时间从新到旧），未上报的按姓名排后面
    rows.sort((a, b) {
      final al = a['loc'] as Map<String, dynamic>?;
      final bl = b['loc'] as Map<String, dynamic>?;
      if (al != null && bl == null) return -1;
      if (al == null && bl != null) return 1;
      if (al != null && bl != null) {
        final at = DateTime.tryParse((al['reportedAt'] ?? '').toString());
        final bt = DateTime.tryParse((bl['reportedAt'] ?? '').toString());
        if (at != null && bt != null) return bt.compareTo(at);
      }
      return (a['userName'] as String).compareTo(b['userName'] as String);
    });
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  String _ago(dynamic ts) {
    if (ts == null) return '';
    final t = DateTime.tryParse(ts.toString());
    if (t == null) return '';
    final diff = DateTime.now().difference(t.toLocal());
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    return '${diff.inDays}天前';
  }

  /// 在系统浏览器打开百度地图网页版，定位到该员工坐标。
  /// 百度地图网页版用 BD09LL 坐标，员工上报 WGS84，需先转换。
  Future<void> _openInBaiduMap(double lat, double lng, String name) async {
    final bd = wgs84ToBd09(lat, lng);
    final uri = 'https://api.map.baidu.com/marker?location=${bd[0]},${bd[1]}&title=${Uri.encodeComponent(name)}&content=${Uri.encodeComponent('悦和园员工实时位置')}&output=html&coord_type=bd09ll';
    try {
      final ok = await _browser.invokeMethod<bool>('openUrl', {'url': uri}) ?? false;
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未能打开地图，请确认手机已安装浏览器')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('打开地图失败，请稍后重试')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reported = _rows.where((r) => r['loc'] != null).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('员工工作轨迹'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: '刷新')],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70))))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    child: Row(children: [
                      const Icon(Icons.groups_outlined, size: 16, color: Color(0xFF6EE0AC)),
                      const SizedBox(width: 6),
                      Text('注册员工 ${_rows.length} 人 · 已上报 $reported 人', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                    ]),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(14, 0, 14, 6),
                    child: Text('新人审核通过后自动加入 · 点右侧图标在百度地图看位置', style: TextStyle(fontSize: 11, color: Colors.white54)),
                  ),
                  if (_rows.isEmpty)
                    const Expanded(
                      child: Center(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.person_off_outlined, size: 44, color: Colors.white38),
                          SizedBox(height: 12),
                          Text('暂无已审核员工', style: TextStyle(fontSize: 13, color: Colors.white54)),
                          SizedBox(height: 8),
                          Text('员工注册并经管理员审核后会自动出现在这里', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white38)),
                        ]),
                      ),
                    )
                  else
                    Expanded(child: ListView.builder(
                      itemCount: _rows.length,
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        final loc = r['loc'] as Map<String, dynamic>?;
                        final lat = loc == null ? null : (loc['lat'] as num?)?.toDouble();
                        final lng = loc == null ? null : (loc['lng'] as num?)?.toDouble();
                        final name = (r['userName'] ?? '员工').toString();
                        final dept = (r['dept'] ?? '').toString();
                        final deptText = dept.isEmpty ? '' : ' · ${deptLabel(dept)}';
                        return Card(
                          margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                          color: const Color(0xFF1B2430),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: loc != null ? const Color(0xFF2E7D5B) : Colors.grey.shade700,
                              child: Text(name.isEmpty ? '员' : name.substring(0, 1), style: const TextStyle(color: Colors.white)),
                            ),
                            title: Text('$name$deptText', style: const TextStyle(fontSize: 13)),
                            subtitle: Text(lat != null && lng != null
                                ? '坐标 ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)} · ${_ago(loc!['reportedAt'])}'
                                : '暂未上报位置 · 员工App保持前台每90秒自动上报',
                                style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
                            trailing: (lat != null && lng != null)
                                ? IconButton(
                                    icon: const Icon(Icons.map_outlined, size: 22, color: Color(0xFF6EE0AC)),
                                    tooltip: '在百度地图查看',
                                    onPressed: () => _openInBaiduMap(lat, lng, name),
                                  )
                                : null,
                          ),
                        );
                      },
                    )),
                ]),
    );
  }
}

/// WGS84（GPS 原始坐标）→ BD09LL（百度坐标）。标准转换公式（WGS84→GCJ02→BD09）。
/// 返回 [lat, lng]。
List<double> wgs84ToBd09(double wgsLat, double wgsLng) {
  const pi = 3.1415926535897932384626;
  const a = 6378245.0;
  const ee = 0.00669342162296594323;
  final x = wgsLng - 105.0, y = wgsLat - 35.0;
  double dLat = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * math.sqrt(x.abs());
  dLat += (20.0 * math.sin(6.0 * x * pi) + 20.0 * math.sin(2.0 * x * pi)) * 2.0 / 3.0;
  dLat += (20.0 * math.sin(y * pi) + 40.0 * math.sin(y / 3.0 * pi)) * 2.0 / 3.0;
  dLat += (160.0 * math.sin(y / 12.0 * pi) + 320 * math.sin(y * pi / 30.0)) * 2.0 / 3.0;
  double dLng = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * math.sqrt(x.abs());
  dLng += (20.0 * math.sin(6.0 * x * pi) + 20.0 * math.sin(2.0 * x * pi)) * 2.0 / 3.0;
  dLng += (20.0 * math.sin(x * pi) + 40.0 * math.sin(x / 3.0 * pi)) * 2.0 / 3.0;
  dLng += (150.0 * math.sin(x / 12.0 * pi) + 300.0 * math.sin(x / 30.0 * pi)) * 2.0 / 3.0;
  final radLat = wgsLat / 180.0 * pi;
  final magic = 1 - ee * math.sin(radLat) * math.sin(radLat);
  final sqrtMagic = math.sqrt(magic);
  final mgLat = wgsLat + (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * pi);
  final mgLng = wgsLng + (dLng * 180.0) / (a / sqrtMagic * math.cos(radLat) * pi);
  // GCJ02 → BD09LL
  const xPi = 3.14159265358979324 * 3000.0 / 180.0;
  final z = math.sqrt(mgLng * mgLng + mgLat * mgLat) + 0.00002 * math.sin(mgLat * xPi);
  final theta = math.atan2(mgLat, mgLng) + 0.000003 * math.cos(mgLng * xPi);
  final bdLng = z * math.cos(theta) + 0.0065;
  final bdLat = z * math.sin(theta) + 0.006;
  return [bdLat, bdLng];
}
