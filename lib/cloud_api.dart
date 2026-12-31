/// 云端接口封装：与 paibanApi 云函数通信
/// 环境：yueheyuan-app-d5ghab1v885d5f838（独立新环境）
/// 设计：所有调用都有超时；失败静默返回 null/false，由 store 保留本地数据兜底。

import 'dart:convert';
import 'package:http/http.dart' as http;

class CloudApi {
  static const String baseUrl =
      'https://yueheyuan-app-d5ghab1v885d5f838-1456028104.ap-shanghai.app.tcloudbase.com/api';
  static const Duration _timeout = Duration(seconds: 15);

  static Future<Map<String, dynamic>?> _call(Map<String, dynamic> body) async {
    try {
      final resp = await http
          .post(
            Uri.parse(baseUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      if (resp.statusCode != 200) return null;
      final m = jsonDecode(resp.body) as Map<String, dynamic>;
      if (m['success'] != true) return null;
      return m['data'] as Map<String, dynamic>?;
    } catch (_) {
      return null; // 断网/超时 → 走本地兜底
    }
  }

  /// 健康检查
  static Future<bool> ping() async {
    final d = await _call({'action': 'ping'});
    return d != null;
  }

  /// 轻量轮询：只取派单摘要，用于前台新单提示音（不拉照片、不覆盖本地）
  static Future<Map<String, dynamic>?> pollIncoming() => _call({'action': 'poll'});

  /// 拉取全量数据。返回 null 表示云端不可用。
  static Future<Map<String, dynamic>?> pull() => _call({'action': 'pull'});

  /// 拉取单表（分公司环保：工程项目 / 工程合同）。云端无该表时返回 null。
  static Future<Map<String, dynamic>?> pullTable(String table) =>
      _call({'action': 'pull', 'table': table});

  /// 整表推送（users/tasks/orders）。返回推送条数或 null。
  static Future<Map<String, dynamic>?> push({
    required List<Map<String, dynamic>> users,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> orders,
    List<Map<String, dynamic>> special = const [],
    List<Map<String, dynamic>> fireChecklist = const [],
    List<Map<String, dynamic>> fireHazards = const [],
    List<Map<String, dynamic>> specialOps = const [],
    List<Map<String, dynamic>> passwordResets = const [],
    List<Map<String, dynamic>> envItems = const [],
    List<Map<String, dynamic>> envContracts = const [],
  }) =>
      _call({
        'action': 'push',
        'data': {
          'users': users, 'tasks': tasks, 'orders': orders, 'special': special,
          'fireChecklist': fireChecklist, 'fireHazards': fireHazards, 'specialOps': specialOps,
          'passwordResets': passwordResets,
          'envItems': envItems, 'envContracts': envContracts,
        },
      });

  /// 员工工作轨迹：上报本人坐标（前台定时）。任何人只能报自己的位置。
  static Future<bool> reportLocation({
    required String userId, required String userName,
    required double lat, required double lng,
    double? accuracy, String? timestamp,
  }) async {
    final d = await _call({
      'action': 'reportLocation',
      'userId': userId, 'userName': userName,
      'lat': lat, 'lng': lng,
      'accuracy': accuracy, 'timestamp': timestamp,
    });
    return d != null;
  }

  /// 员工工作轨迹：拉取全部员工最新位置。云端强校验 callerId 必须是超级管理员。
  /// 返回 {locations: [{userId,userName,lat,lng,accuracy,updatedAt}]} 或 null（权限不足/失败）。
  static Future<Map<String, dynamic>?> getLocations(String callerId) =>
      _call({'action': 'getLocations', 'callerId': callerId});

  // ============ 综合治理台账（数据源：画布/工单台账 gov_tickets 镜像 → 本 App 环境）============
  // 超管专属：云端 govImport/govList 都强校验 callerId 必须是超级管理员。
  // 数据是"只读快照"，App 不做写操作；照片 URL 在导入时已解析存好，1 小时过期后
  // 用户点「重新导入」会刷新整批 URL（govClear + govImport 两步）。

  /// 重新拉取画布/工单台账的 gov_tickets 数据（幂等，仅补新 ID；老数据 URL 不刷新）。
  /// 返回 {imported: [{source, fetched, imported}], ...} 或 null（权限不足/网络失败）。
  /// 用长超时：首次导入要拉两个源 + 批量解析照片 URL，15s 不够。
  static Future<Map<String, dynamic>?> govImport(String callerId) =>
      _callLong({'action': 'govImport', 'callerId': callerId});

  /// 拉取本 App 环境已导入的综合治理台账（分类统计 + 全量列表）。
  static Future<Map<String, dynamic>?> govList(String callerId) =>
      _call({'action': 'govList', 'callerId': callerId});

  /// 清空本 App 环境已导入的治理数据（超管维护用，配合 govImport 做全量刷新）。
  static Future<Map<String, dynamic>?> govClear(String callerId) =>
      _call({'action': 'govClear', 'callerId': callerId});

  /// v15.2 App 作为数据源：新增/编辑一条治理工单（超管专属）。
  static Future<bool> govUpsert(String callerId, Map<String, dynamic> row) async {
    final d = await _callLong({'action': 'govUpsert', 'callerId': callerId, 'row': row});
    return d != null;
  }

  /// v15.2：软删除一条治理工单（超管专属）。
  static Future<bool> govDelete(String callerId, String id) async {
    final d = await _call({'action': 'govDelete', 'callerId': callerId, 'id': id});
    return d != null;
  }

  /// 增量推送单条记录（多设备协作安全，避免整表互相覆盖）
  static Future<bool> upsertOne(String kind, Map<String, dynamic> row) async {
    final d = await _call({'action': 'upsertOne', 'kind': kind, 'row': row});
    return d != null;
  }

  /// 软删除单条（callerId 供云函数校验：工单/台账删除仅超级管理员）
  static Future<bool> remove(String kind, String id, {String? callerId}) async {
    final body = <String, dynamic>{'action': 'remove', 'kind': kind, 'id': id};
    if (callerId != null && callerId.isNotEmpty) body['callerId'] = callerId;
    final d = await _call(body);
    return d != null;
  }

  /// 批量取云端文件 base64：返回 {cimg://id: 'data:...;base64,...'}，失败返回 null
  static Future<Map<String, dynamic>?> photoUrls(List<String> fileIDs) async {
    if (fileIDs.isEmpty) return null;
    return _call({'action': 'photoUrls', 'fileIDs': fileIDs});
  }

  /// 大图取回专用：单张照片 base64 可达 5~8MB，15s 普通超时基本必超时（破图根因）。
  /// PhotoImage 补拉走这里，180s 足够把大图从 PG 取回并过网关。
  static Future<Map<String, dynamic>?> photoUrlsLarge(List<String> fileIDs) async {
    if (fileIDs.isEmpty) return null;
    try {
      final resp = await http
          .post(
            Uri.parse(baseUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'action': 'photoUrls', 'fileIDs': fileIDs}),
          )
          .timeout(const Duration(seconds: 180));
      if (resp.statusCode != 200) return null;
      final m = jsonDecode(resp.body) as Map<String, dynamic>;
      if (m['success'] != true) return null;
      return m['data'] as Map<String, dynamic>?;
    } catch (_) {
      return null; // 断网/超时 → 占位图兜底，重试补拉时再取
    }
  }

  /// 分片上传一片照片（网关 body 硬上限约 100KB，整张照片会被 413 拦掉）。
  /// [base64] 是纯 base64 分片，单片建议 ≤ 90000 字符。
  static Future<bool> uploadPhotoChunk({
    required String uploadId,
    required int index,
    required int total,
    required String base64,
    String ext = 'png',
  }) async {
    final d = await _callLong({
      'action': 'uploadPhotoChunk',
      'uploadId': uploadId,
      'index': index,
      'total': total,
      'base64': base64,
      'ext': ext,
    });
    return d != null && d['received'] == true;
  }

  /// 合并分片为一张正式照片，返回 {fileID, url}；失败返回 null（走本地兜底）。
  static Future<Map<String, dynamic>?> finishPhotoUpload({
    required String uploadId,
    required int total,
    String ext = 'png',
  }) =>
      _callLong({
        'action': 'finishPhotoUpload',
        'uploadId': uploadId,
        'total': total,
        'ext': ext,
      });

  /// 长超时调用（照片上传/合并耗时远超 15s）。
  static Future<Map<String, dynamic>?> _callLong(Map<String, dynamic> body) async {
    try {
      final resp = await http
          .post(
            Uri.parse(baseUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 90));
      if (resp.statusCode != 200) return null;
      final m = jsonDecode(resp.body) as Map<String, dynamic>;
      if (m['success'] != true) return null;
      return m['data'] as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  /// 上传一张照片（base64）。返回 {fileID, url}，失败返回 null（走本地兜底）
  /// 图片较大，单独用更长超时，不走 _call 的 15s。
  static Future<Map<String, dynamic>?> uploadPhoto(
    String base64Data, {
    String ext = 'jpeg',
    String kind = 'misc',
  }) async {
    try {
      final resp = await http
          .post(
            Uri.parse(baseUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'action': 'uploadPhoto',
              'base64': base64Data,
              'ext': ext,
              'kind': kind,
            }),
          )
          .timeout(const Duration(seconds: 60));
      if (resp.statusCode != 200) return null;
      final m = jsonDecode(resp.body) as Map<String, dynamic>;
      if (m['success'] != true) return null;
      return m['data'] as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  /// 拍照合规扫描：探测云端视觉模型是否已开通
  static Future<Map<String, dynamic>> complianceProbe() async {
    try {
      final resp = await http
          .post(Uri.parse(baseUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'action': 'complianceProbe'}))
          .timeout(const Duration(seconds: 40));
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {'success': false, 'message': '连接失败: $e', 'code': 'NETWORK'};
    }
  }

  /// 拍照合规扫描：传已上传照片 fileID(cimg://)，可选场景与补充信息。
  /// 返回 {success, data? / message?, code?}，视觉模型耗时较长，超时给 90 秒。
  static Future<Map<String, dynamic>> complianceScan(
    String fileID, {
    String scene = '',
    String note = '',
  }) async {
    try {
      final resp = await http
          .post(Uri.parse(baseUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'action': 'complianceScan',
                'fileID': fileID,
                'scene': scene,
                'note': note,
              }))
          .timeout(const Duration(seconds: 90));
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {'success': false, 'message': '连接失败: $e', 'code': 'NETWORK'};
    }
  }
}
