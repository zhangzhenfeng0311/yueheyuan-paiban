/// 全局状态管理：用户、工单、当前登录人
/// 数据持久化到本地；云端接口预留（接独立 CloudBase 环境时替换 save/load 实现）

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';
import 'models.dart';
import 'cloud_api.dart';
import 'photo_service.dart';
import 'photo_repair.dart';
import 'notify_sound.dart';
import 'app_badge.dart';
import 'location_service.dart';
import 'branch/branch_constants.dart';
import 'branch/specialops_constants.dart';

class AppStore extends ChangeNotifier {
  List<AppUser> users = [];
  List<Task> tasks = [];
  List<WorkOrder> workOrders = [];
  List<SpecialTicket> specialTickets = [];
  /// 装修台账·在册房号（导入自 Excel，本地秒开 + 上云共享）
  List<RenoLedger> renoLedger = [];
  /// 装修年度档案：只增不减，元素 "年份|房号规范化键"。
  /// 在册台账是覆盖式（每次导入全量替换），被覆盖/删除的历史装修户会丢失；
  /// 此档案独立记录"某年某房装修过一次"，用于统计年度累计装修户。
  Set<String> renoArchive = <String>{};
  /// 机动车台账（车辆查询·对齐小程序 vehicles 集合）
  List<Vehicle> vehicles = [];
  /// 非机动车台账（对齐小程序 nonmotor_vehicles 集合，独立表）
  List<NonmotorVehicle> nonmotorVehicles = [];
  /// 分公司消防履职打卡（项目+月份+检查项 唯一）
  List<FireCheckRecord> fireChecklist = [];
  /// 分公司消防隐患台账（派单→整改→复核闭环）
  List<FireHazard> fireHazards = [];
  /// 特种作业审批台账（申报→审批→施工→完工验收闭环）
  List<SpecialOpTicket> specialOps = [];
  /// 密码重置申请（忘记密码 → 管理员审批后新密码生效）
  List<PasswordResetRequest> passwordResets = [];
  /// 分公司环保 · 工程项目台账（按项目分开：垃圾分类/绿化养护/噪声管理等）
  List<EnvItem> envItems = [];
  /// 分公司环保 · 工程合同台账（按项目分开：履行中/已到期/待续签）
  List<EnvContract> envContracts = [];
  /// 秩维标准作业派单（二级标准 · 超管派单 → 负责人水印执行 → 超管验收）
  List<ZhiweiDispatch> zhiweiDispatches = [];
  /// 综合治理台账（超管专属；画布+工单台账 7 类治理工单向单镜像）
  List<GovTicket> govTickets = [];
  /// 综合治理最近一次拉取/导入时间（用于列表页"数据更新于"提示）
  String govLastSyncAt = '';
  String currentUserId = 'manager';
  bool loaded = false;

  /// 云端同步开关（默认开启；云端不可用时自动降级为纯本地）
  bool cloudEnabled = true;
  /// 派工单流水号：只增不减。删单后绝不复用旧号，避免撞上云端删除墓碑。
  int orderSeq = 0;
  /// 最近一次云端同步状态：'' / 'syncing' / 'ok' / 'offline'
  String cloudStatus = '';
  static const String _kCloudOn = 'yhy_cloud_on_v1';
  static const String _kOrderSeq = 'yhy_order_seq_v1';

  /// 云端是否有新数据被拉下（用于提示用户）
  bool get isCloudOk => cloudStatus == 'ok';

  static const String _kUsers = 'yhy_users_v1';
  static const String _kTasks = 'yhy_tasks_v1';
  static const String _kOrders = 'yhy_workorders_v1';
  static const String _kSpecial = 'yhy_special_v1';
  static const String _kRenoLedger = 'yhy_reno_ledger_v1';
  static const String _kRenoArchive = 'yhy_reno_archive_v1';
  static const String _kVehicles = 'yhy_vehicles_v1';
  static const String _kNonmotorVehicles = 'yhy_nonmotor_vehicles_v1';
  static const String _kFireChecklist = 'yhy_fire_checklist_v1';
  static const String _kFireHazards = 'yhy_fire_hazards_v1';
  static const String _kSpecialOps = 'yhy_special_ops_v1';
  static const String _kPasswordResets = 'yhy_password_resets_v1';
  static const String _kEnvItems = 'yhy_env_items_v1';
  static const String _kEnvContracts = 'yhy_env_contracts_v1';
  static const String _kZhiweiDispatches = 'yhy_zhiwei_dispatches_v1';
  static const String _kGovTickets = 'yhy_gov_tickets_v1';
  static const String _kGovLastSync = 'yhy_gov_last_sync_v1';
  static const String _kCur = 'yhy_cur_user_v1';
  /// 是否已完成首次身份选择/登录（false=首次打开先进身份入口页）
  static const String _kLoggedIn = 'yhy_logged_in_v1';
  bool loggedIn = false;

  // ---- 新派单提醒（前台轮询 + 系统提示音）----
  /// 已知"派给我"的工单 id 基线；轮询发现不在基线且不是我派给自己的 → 响铃
  final Set<String> _seenIncomingIds = <String>{};
  /// 工单状态基线：id -> status。用于识别"完工待验收""验收退回"等状态变化通知。
  /// 仅在首次（map 为空）时用本地数据初始化，之后由轮询持续更新，
  /// 保证回前台时不会把已提醒过的变化重复响铃。
  final Map<String, String> _seenOrderStatus = <String, String>{};
  /// 状态提醒冷却：key = id|状态，value = 上次响铃时间(ms)。
  /// 工单状态在多设备间短暂来回跳（done↔closed）时，避免同一状态反复响铃。
  final Map<String, int> _statusNotifyCooldown = <String, int>{};
  static const int _statusCooldownMs = 90 * 1000;
  /// 巡视单状态基线：与工单共用一张表但加 t: 前缀（两类 id 可能重名）
  void _rememberStatus(String key, String status) => _seenOrderStatus[key] = status;
  String? _previousStatus(String key) => _seenOrderStatus[key];
  /// 未读新提醒条数（模块页顶部红条显示）：新派单 + 待我验收 + 我被退回
  int newOrderBadge = 0;
  /// 分模块未读：巡视派单 / 内部派单（新派单）
  int newOrderTaskCount = 0;
  int newOrderOrderCount = 0;
  /// 未读：待我验收（我是开单人，接单人完工提交了）
  int newVerifyCount = 0;
  /// 未读：我的单被退回（我是接单人，开单人验收不通过）
  int newReturnedCount = 0;
  /// 内部派单相关未读合计（新派单 + 待验收 + 被退回）
  int get newInternalBadge => newOrderOrderCount + newVerifyCount + newReturnedCount;
  /// 最近一条新提醒标题
  String newOrderTitle = '';

  // ---- 管理员待审核提醒（常驻红条 + 新申请响铃）----
  /// 待审核数量（常驻显示，只要没处理就一直在，不依赖响铃基线）
  int pendingRegCount = 0;      // 待审核注册
  int pendingResetCount = 0;    // 待审批密码重置
  int pendingOpApprovalCount = 0; // 待审批特种作业
  String pendingApprovalTitle = '';
  /// 最近一条待审批的类型：reg=新人 / reset=密码重置 / specialop=特种作业
  /// 首页红条按这个类型直达对应审批界面，不再一律跳系统管理
  String pendingApprovalKind = '';
  int get pendingApprovalCount => pendingRegCount + pendingResetCount + pendingOpApprovalCount;
  /// 已提醒过的审核申请 id（响铃用，避免重复响）；红条不依赖它
  final Set<String> _seenApprovalIds = <String>{};

  Timer? _pollTimer;
  bool _polling = false;
  static const Duration _pollInterval = Duration(seconds: 20);

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    // 用户：内置演示账号
    final builtin = <AppUser>[
      AppUser(id: 'manager', name: '张振锋', password: '000000', phone: '13800000000', dept: 'manager', org: 'property', role: 'superadmin'),
      AppUser(id: 'u_wang', name: '王桂兰', password: '000000', phone: '13800000001', dept: 'kefu', org: 'property', role: 'executor'),
      AppUser(id: 'u_li', name: '李建国', password: '000000', phone: '13800000002', dept: 'gongcheng', org: 'property', role: 'executor'),
      AppUser(id: 'u_zhao', name: '赵大勇', password: '000000', phone: '13800000003', dept: 'zhiwei', org: 'property', role: 'executor'),
      AppUser(id: 'u_sun', name: '孙梅', password: '000000', phone: '13800000004', dept: 'community', org: 'community', role: 'executor', permInternal: false),
    ];
    final usersRaw = sp.getString(_kUsers);
    if (usersRaw != null) {
      try {
        users = (jsonDecode(usersRaw) as List).map((e) => AppUser.fromJson(e)).toList();
      } catch (_) { users = builtin; }
    } else {
      users = builtin;
    }
    // 升级迁移：内置管理员统一为张振锋/最高权限；密码仅在为空时给初始值，
    // 绝不覆盖用户已修改或已审批重置的密码。
    final ai = users.indexWhere((u) => u.id == 'manager');
    if (ai >= 0) {
      users[ai] = users[ai].copyWith(
        name: '张振锋',
        password: users[ai].password.isEmpty ? '000000' : users[ai].password,
        // 只有内置 manager 一人可升为超级管理员；云端老数据 role=admin 会在这里被纠正。
        role: 'superadmin', approved: true, permPatrol: true, permInternal: true);
    }
    // 防越权：任何非 manager 账号即使云端被误设成 superadmin，一律降级为 admin。
    // 超级管理员身份是内置单例，不允许通过管理界面/云端数据授予他人。
    for (var i = 0; i < users.length; i++) {
      if (users[i].id != 'manager' && users[i].role == 'superadmin') {
        users[i] = users[i].copyWith(role: 'admin');
      }
    }
    // 密码重置申请
    final prRaw = sp.getString(_kPasswordResets);
    if (prRaw != null) {
      try {
        passwordResets = (jsonDecode(prRaw) as List)
            .map((e) => PasswordResetRequest.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } catch (_) { passwordResets = []; }
    }
    // 工单
    final tasksRaw = sp.getString(_kTasks);
    if (tasksRaw != null) {
      try {
        tasks = (jsonDecode(tasksRaw) as List).map((e) => Task.fromJson(e)).toList();
      } catch (_) { tasks = _demoTasks(); }
    } else {
      tasks = _demoTasks();
    }
    // 内部派工单
    final ordersRaw = sp.getString(_kOrders);
    if (ordersRaw != null) {
      try {
        workOrders = (jsonDecode(ordersRaw) as List).map((e) => WorkOrder.fromJson(e)).toList();
      } catch (_) { workOrders = _demoOrders(); }
    } else {
      workOrders = _demoOrders();
    }
    // 轻量专项工单
    final specialRaw = sp.getString(_kSpecial);
    if (specialRaw != null) {
      try {
        specialTickets = (jsonDecode(specialRaw) as List).map((e) => SpecialTicket.fromJson(e)).toList();
      } catch (_) { specialTickets = []; }
    }
    // 装修台账·在册房号
    final renoRaw = sp.getString(_kRenoLedger);
    if (renoRaw != null) {
      try {
        renoLedger = (jsonDecode(renoRaw) as List).map((e) => RenoLedger.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { renoLedger = []; }
    }
    // 装修年度档案（只增不减）；老版本无此字段，从现有在册台账迁移补全
    final archRaw = sp.getString(_kRenoArchive);
    if (archRaw != null) {
      try {
        renoArchive = (jsonDecode(archRaw) as List).map((e) => e.toString()).toSet();
      } catch (_) { renoArchive = <String>{}; }
    }
    _absorbRenoArchive(renoLedger);
    // 机动车台账
    final vehRaw = sp.getString(_kVehicles);
    if (vehRaw != null) {
      try {
        vehicles = (jsonDecode(vehRaw) as List).map((e) => Vehicle.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { vehicles = []; }
    }
    // 非机动车台账
    final nmRaw = sp.getString(_kNonmotorVehicles);
    if (nmRaw != null) {
      try {
        nonmotorVehicles = (jsonDecode(nmRaw) as List).map((e) => NonmotorVehicle.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { nonmotorVehicles = []; }
    }
    // 分公司消防履职打卡
    final fcRaw = sp.getString(_kFireChecklist);
    if (fcRaw != null) {
      try {
        fireChecklist = (jsonDecode(fcRaw) as List).map((e) => FireCheckRecord.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { fireChecklist = []; }
    }
    // 分公司消防隐患台账
    final fhRaw = sp.getString(_kFireHazards);
    if (fhRaw != null) {
      try {
        fireHazards = (jsonDecode(fhRaw) as List).map((e) => FireHazard.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { fireHazards = []; }
    }
    // 分公司环保：工程项目 + 工程合同（按项目分开）
    final eiRaw = sp.getString(_kEnvItems);
    if (eiRaw != null) {
      try {
        envItems = (jsonDecode(eiRaw) as List).map((e) => EnvItem.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { envItems = []; }
    }
    final ecRaw = sp.getString(_kEnvContracts);
    if (ecRaw != null) {
      try {
        envContracts = (jsonDecode(ecRaw) as List).map((e) => EnvContract.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { envContracts = []; }
    }
    // 秩维标准作业派单（本地缓存，秒开）
    final zdRaw = sp.getString(_kZhiweiDispatches);
    if (zdRaw != null) {
      try {
        zhiweiDispatches = (jsonDecode(zdRaw) as List).map((e) => ZhiweiDispatch.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { zhiweiDispatches = []; }
    }
    // 综合治理台账（本地缓存，秒开；云端 govList 异步覆盖）
    final govRaw = sp.getString(_kGovTickets);
    if (govRaw != null) {
      try {
        govTickets = (jsonDecode(govRaw) as List).map((e) => GovTicket.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { govTickets = []; }
    }
    govLastSyncAt = sp.getString(_kGovLastSync) ?? '';
    // 特种作业审批台账
    final soRaw = sp.getString(_kSpecialOps);
    if (soRaw != null) {
      try {
        specialOps = (jsonDecode(soRaw) as List).map((e) => SpecialOpTicket.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) { specialOps = []; }
    }
    final cloudOn = sp.getBool(_kCloudOn);
    if (cloudOn != null) cloudEnabled = cloudOn;
    orderSeq = sp.getInt(_kOrderSeq) ?? 0;
    for (final o in workOrders) absorbOrderNo(o.id);
    currentUserId = sp.getString(_kCur) ?? 'manager';
    // 首次打开默认未登录；老用户（本地已有身份标记）保持登录态，不打断使用
    loggedIn = sp.getBool(_kLoggedIn) ?? false;
    if (loggedIn && userById(currentUserId) == null) loggedIn = false;
    loaded = true;
    notifyListeners();
    // 已登录则一开 App 就按前台处理，启动新派单轮询
    if (loggedIn) startIncomingPolling();
    // 云端可用时异步拉取，覆盖本地（本地已先秒开，不阻塞界面）
    if (cloudEnabled) _pullFromCloud();
  }

  /// 吸收历史单号（含墓碑号），保证之后开新单不复用
  void absorbOrderNo(String id) {
    final m = RegExp(r'JHY-DBF-YHY-25-(\d+)$').firstMatch(id.trim());
    if (m == null) return;
    final n = int.tryParse(m.group(1)!) ?? 0;
    if (n > orderSeq) orderSeq = n;
  }

  /// 生成全新工单号：本地计数只增不减
  String nextOrderId() {
    orderSeq++;
    return 'JHY-DBF-YHY-25-${orderSeq.toString().padLeft(4, '0')}';
  }

  /// 老照片补传：把本机仍存有文件的本地路径照片上传云端，换成 cimg:// 并 upsert。
  /// 只有哪些设备持有该文件，才由哪些设备补传——这正是历史工单"提交方能看到、
  /// 别人看不到"的根治手段。整轮异步执行，失败静默，绝不影响主流程。
  Future<void> _repairLocalPhotosAsync() async {
    if (!cloudEnabled || !loggedIn) return;
    await PhotoRepair.run(() async {
      int fixed = 0;
      // 内部派工单（下单报修照 + 完工现场照都要补传）
      for (final o in workOrders) {
        final j = o.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photoPaths', 'reportPhotoPaths']);
        if (changed && await CloudApi.upsertOne('orders', j)) {
          final idx = workOrders.indexWhere((x) => x.id == o.id);
          if (idx >= 0) workOrders[idx] = WorkOrder.fromJson(j);
          fixed++;
        }
      }
      // 巡视单（派单照 + 阶段照 + 执行反馈照；反馈照嵌在 feedback 对象里）
      for (final t in tasks) {
        final j = t.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photoPaths', 'resultPhotos'], mapKeys: const ['stagePhotos'], nestedListKeys: const ['feedback.photoPaths']);
        if (changed && await CloudApi.upsertOne('tasks', j)) {
          final idx = tasks.indexWhere((x) => x.id == t.id);
          if (idx >= 0) tasks[idx] = Task.fromJson(j);
          fixed++;
        }
      }
      // 专项工单（违停/堆物/群租等）
      for (final s in specialTickets) {
        final j = s.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photoPaths', 'resultPhotos'], mapKeys: const ['stagePhotos']);
        if (changed && await CloudApi.upsertOne('special', j)) {
          final idx = specialTickets.indexWhere((x) => x.id == s.id);
          if (idx >= 0) specialTickets[idx] = SpecialTicket.fromJson(j);
          fixed++;
        }
      }
      // 特种作业（申报照 + 资料照 + 完工照）
      for (final s in specialOps) {
        final j = s.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photos', 'completionPhotos'], mapKeys: const ['docPhotos']);
        if (changed && await CloudApi.upsertOne('specialOps', j)) {
          final idx = specialOps.indexWhere((x) => x.id == s.id);
          if (idx >= 0) specialOps[idx] = SpecialOpTicket.fromJson(j);
          fixed++;
        }
      }
      // 消防履职打卡（现场照 + PDF）
      for (final r in fireChecklist) {
        final j = r.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photos', 'pdfs']);
        if (changed && await CloudApi.upsertOne('fireChecklist', j)) {
          final idx = fireChecklist.indexWhere((x) => x.id == r.id);
          if (idx >= 0) fireChecklist[idx] = FireCheckRecord.fromJson(j);
          fixed++;
        }
      }
      // 隐患台账（发现照 + 整改照）
      for (final h in fireHazards) {
        final j = h.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photos', 'rectifyPhotos']);
        if (changed && await CloudApi.upsertOne('fireHazards', j)) {
          final idx = fireHazards.indexWhere((x) => x.id == h.id);
          if (idx >= 0) fireHazards[idx] = FireHazard.fromJson(j);
          fixed++;
        }
      }
      // 环保工程（照片）/ 合同（PDF）
      for (final e in envItems) {
        final j = e.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photos']);
        if (changed && await CloudApi.upsertOne('envItems', j)) {
          final idx = envItems.indexWhere((x) => x.id == e.id);
          if (idx >= 0) envItems[idx] = EnvItem.fromJson(j);
          fixed++;
        }
      }
      for (final c in envContracts) {
        final j = c.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['pdfs']);
        if (changed && await CloudApi.upsertOne('envContracts', j)) {
          final idx = envContracts.indexWhere((x) => x.id == c.id);
          if (idx >= 0) envContracts[idx] = EnvContract.fromJson(j);
          fixed++;
        }
      }
      // 秩维派单执行水印照
      for (final d in zhiweiDispatches) {
        final j = d.toJson();
        final changed = await PhotoRepair.repairJsonPhotos(j, listKeys: const ['photos']);
        if (changed && await CloudApi.upsertOne('zhiweiDispatches', j)) {
          final idx = zhiweiDispatches.indexWhere((x) => x.id == d.id);
          if (idx >= 0) zhiweiDispatches[idx] = ZhiweiDispatch.fromJson(j);
          fixed++;
        }
      }
      if (fixed > 0) {
        await _persistLocalOnly();
        notifyListeners();
        debugPrint('[photoRepair] 已补传 $fixed 条记录的本地照片到云端');
      }
    });
  }

  /// 从云端拉取全量数据并覆盖本地
  Future<void> _pullFromCloud() async {
    cloudStatus = 'syncing';
    notifyListeners();
    final data = await CloudApi.pull();
    if (data == null) {
      cloudStatus = 'offline';
      notifyListeners();
      return; // 云端不可用 → 保留本地数据
    }
    try {
      // 云端照片 dataURL 映射 → 注入照片显示缓存
      final pu = data['photoUrls'] as Map<String, dynamic>?;
      if (pu != null) {
        pu.forEach((k, v) => PhotoService.urlCache[k] = v.toString());
      }
      final cu = (data['users'] as List?)?.map((e) => AppUser.fromJson(Map<String, dynamic>.from(e))).toList();
      final ct = (data['tasks'] as List?)?.map((e) => Task.fromJson(Map<String, dynamic>.from(e))).toList();
      final co = (data['orders'] as List?)?.map((e) => WorkOrder.fromJson(Map<String, dynamic>.from(e))).toList();
      final cs = (data['special'] as List?)?.map((e) => SpecialTicket.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cu != null && cu.isNotEmpty) users = cu;
      // 超级管理员是内置单例：云端旧数据/其他设备可能把 manager 存成普通 admin，
      // 每次拉取后强制纠正，确保「我」永远是超级管理员、他人永不能被提为超管。
      final ci = users.indexWhere((u) => u.id == 'manager');
      if (ci >= 0) users[ci] = users[ci].copyWith(role: 'superadmin');
      for (var i = 0; i < users.length; i++) {
        if (users[i].id != 'manager' && users[i].role == 'superadmin') {
          users[i] = users[i].copyWith(role: 'admin');
        }
      }
      if (ct != null) tasks = ct;
      if (co != null) workOrders = co;
      // 云端已有单号 + 墓碑单号一并吸收，防止多设备同号覆盖
      for (final o in workOrders) { absorbOrderNo(o.id); }
      final ordDeleted = (data['deleted'] as Map<String, dynamic>?)?['orders'] as List?;
      for (final id in ordDeleted ?? const <dynamic>[]) { absorbOrderNo(id.toString()); }
      if (cs != null) specialTickets = cs;
      // 装修台账·在册房号
      final crl = (data['renoLedger'] as List?)?.map((e) => RenoLedger.fromJson(Map<String, dynamic>.from(e))).toList();
      if (crl != null) renoLedger = crl;
      // 云端在册台账并入年度档案（只增不减，多设备累计不丢失）
      _absorbRenoArchive(renoLedger);
      // 机动车台账
      final cv = (data['vehicles'] as List?)?.map((e) => Vehicle.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cv != null) vehicles = cv;
      // 非机动车台账
      final cnv = (data['nonmotorVehicles'] as List?)?.map((e) => NonmotorVehicle.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cnv != null) nonmotorVehicles = cnv;
      // 分公司消防履职 / 隐患台账
      final cfc = (data['fireChecklist'] as List?)?.map((e) => FireCheckRecord.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cfc != null) fireChecklist = cfc;
      final cfh = (data['fireHazards'] as List?)?.map((e) => FireHazard.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cfh != null) fireHazards = cfh;
      // 特种作业审批台账
      final cso = (data['specialOps'] as List?)?.map((e) => SpecialOpTicket.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cso != null) specialOps = cso;
      // 密码重置申请
      final cpr = (data['passwordResets'] as List?)?.map((e) => PasswordResetRequest.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cpr != null) passwordResets = cpr;
      // 分公司环保：工程项目 + 工程合同（独立表，云端无表时拉 null 跳过，保留本地）
      final eir = await CloudApi.pullTable('envItems');
      final cei = (eir?['envItems'] as List?)?.map((e) => EnvItem.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cei != null) envItems = cei;
      final ecr = await CloudApi.pullTable('envContracts');
      final cec = (ecr?['envContracts'] as List?)?.map((e) => EnvContract.fromJson(Map<String, dynamic>.from(e))).toList();
      if (cec != null) envContracts = cec;
      // 秩维标准作业派单（独立表，随主 pull 一起返回）
      final czd = (data['zhiweiDispatches'] as List?)?.map((e) => ZhiweiDispatch.fromJson(Map<String, dynamic>.from(e))).toList();
      if (czd != null) zhiweiDispatches = czd;
      // 处理云端墓碑：删除本地对应记录
      final del = data['deleted'] as Map<String, dynamic>?;
      if (del != null) {
        String idOf(dynamic x) {
          if (x is AppUser || x is Task || x is WorkOrder || x is SpecialTicket) return x.id;
          if (x is Vehicle || x is NonmotorVehicle) return x.pk;
          if (x is FireCheckRecord || x is FireHazard) return x.id;
          if (x is ZhiweiDispatch) return x.id;
          if (x is SpecialOpTicket) return x.id;
          if (x is PasswordResetRequest) return x.id;
          return '';
        }
        void tomb(List<dynamic>? ids, List<dynamic> list) {
          if (ids == null) return;
          for (final id in ids) {
            list.removeWhere((x) => idOf(x) == id);
          }
        }
        tomb(del['users'] as List?, users);
        tomb(del['tasks'] as List?, tasks);
        tomb(del['orders'] as List?, workOrders);
        tomb(del['special'] as List?, specialTickets);
        tomb(del['vehicles'] as List?, vehicles);
        tomb(del['nonmotorVehicles'] as List?, nonmotorVehicles);
        tomb(del['fireChecklist'] as List?, fireChecklist);
        tomb(del['fireHazards'] as List?, fireHazards);
        tomb(del['specialOps'] as List?, specialOps);
        tomb(del['passwordResets'] as List?, passwordResets);
        tomb(del['envItems'] as List?, envItems);
        tomb(del['envContracts'] as List?, envContracts);
        tomb(del['zhiweiDispatches'] as List?, zhiweiDispatches);
      }
      cloudStatus = 'ok';
      _resetSeenIncoming(); // 全量同步后重建基线，历史单不当新单响铃
      await _persistLocalOnly(); // 云端数据落到本地缓存
      notifyListeners();
      // 老照片补传：本机还留着本地路径照片的（历史工单），上传上云换 cimg://，
      // 别的设备才能看到。异步跑，不阻塞同步。
      _repairLocalPhotosAsync();
      // 综合治理台账：仅超管身份才拉取（govList 云函数强校验 callerId 是超级管理员）
      if (loggedIn && userById(currentUserId)?.isSuperAdmin == true) {
        _pullGovTickets();
      }
    } catch (_) {
      cloudStatus = 'offline';
      notifyListeners();
    }
  }

  /// 手动触发同步（供界面按钮调用）：先推本地再拉云端
  Future<void> syncNow() async {
    if (!cloudEnabled) return;
    await pushToCloud();
    await _pullFromCloud();
  }

  /// 切换云端开关
  void setCloudEnabled(bool on) {
    cloudEnabled = on;
    _persistLocalOnly();
    notifyListeners();
    if (on) _pullFromCloud();
  }

  List<Task> _demoTasks() {
    String today() => DateTime.now().toIso8601String().slice(0, 10);
    String plus(int n) => DateTime.now().add(Duration(days: n)).toIso8601String().slice(0, 10);
    return [
      Task(id: 't1', title: '3号楼2单元楼道纸箱废品堆物，堵塞疏散通道', foundDate: today(), foundTime: '08:30', building: '3号楼', unit: '2单元', detail: '2层楼梯平台', dept: 'kefu', assigneeId: 'u_wang', deadline: plus(2), reviewDate: plus(3), remark: '限两日内清理完毕，清理前后拍照', status: stActing, creatorId: 'manager', created: '$today 08:30'),
      Task(id: 't2', title: '7号楼消防车通道电动车占道', foundDate: plus(-1), foundTime: '15:10', building: '7号楼', unit: '不属单元', detail: '单元门前消防通道', dept: 'zhiwei', assigneeId: 'u_zhao', deadline: plus(1), reviewDate: plus(2), remark: '立即劝离并规范停放', status: stSubmitted, creatorId: 'manager', created: '${plus(-1)} 15:10', feedback: TaskFeedback(status: '已完成', time: '$today 09:20', note: '已将3辆电动车移至车棚，通道恢复畅通')),
      Task(id: 't3', title: '10号楼1单元废旧家具堆放公共区域', foundDate: plus(-4), foundTime: '10:00', building: '10号楼', unit: '1单元', detail: '1层电梯厅', dept: 'gongcheng', assigneeId: 'u_li', deadline: plus(-2), reviewDate: plus(-1), remark: '联系业主清运', status: stClosed, creatorId: 'manager', created: '${plus(-4)} 10:00', feedback: TaskFeedback(status: '已完成', time: '${plus(-2)} 16:40', note: '已清运并现场复核无遗留'), review: Review(result: '通过', time: '${plus(-1)} 09:00', note: '现场干净，闭环')),
    ];
  }

  List<WorkOrder> _demoOrders() {
    final now = DateTime.now();
    final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final pre = '${now.subtract(const Duration(days: 2)).year}-${now.subtract(const Duration(days: 2)).month.toString().padLeft(2, '0')}-${now.subtract(const Duration(days: 2)).day.toString().padLeft(2, '0')}';
    return [
      WorkOrder(id: 'JHY-DBF-YHY-25-0001', serial: 'No.0000651', room: '5号楼2单元301', content: '厨房水管接口渗水，需上门检修', creatorId: 'u_wang', assigneeId: 'u_li', reportTime: '$day 09:15', status: woPending),
      WorkOrder(id: 'JHY-DBF-YHY-25-0002', serial: 'No.0000652', room: '8号楼1单元1202', content: '卫生间地漏返味，现场查看', creatorId: 'u_wang', assigneeId: 'u_li', reportTime: '$day 10:20', acceptTime: '$day 10:35', status: woAccepted),
      WorkOrder(id: 'JHY-DBF-YHY-25-0003', serial: 'No.0000653', room: '10号楼2单元602', content: '楼道照明灯不亮，需更换灯管', creatorId: 'u_wang', assigneeId: 'u_zhao', reportTime: '$day 13:05', acceptTime: '$day 13:20', arriveTime: '$day 13:45', status: woArrived),
      WorkOrder(id: 'JHY-DBF-YHY-25-0004', serial: 'No.0000654', room: '3号楼1单元402', content: '客厅插座跳闸，业主报修', creatorId: 'u_wang', assigneeId: 'u_li', reportTime: '$pre 14:10', acceptTime: '$pre 14:25', arriveTime: '$pre 14:50', finishTime: '$pre 15:40', result: '更换空气开关，线路排查正常', fee: '85', feeUpper: '捌拾伍元整', satisfaction: '满意', ownerSign: '业主已签字', status: woDone),
      WorkOrder(id: 'JHY-DBF-YHY-25-0005', serial: 'No.0000650', room: '6号楼2单元901', content: '入户门门锁故障，开关不畅', creatorId: 'u_wang', assigneeId: 'u_zhao', reportTime: '$pre 08:30', acceptTime: '$pre 08:45', arriveTime: '$pre 09:10', finishTime: '$pre 10:00', result: '门锁调试并加润滑油，使用正常', fee: '0', feeUpper: '零元整', satisfaction: '非常满意', ownerSign: '业主已签字', status: woClosed, verifyTime: '$pre 11:00', verifyNote: '客服回访确认已完成'),
    ];
  }

  /// 只写本地缓存
  Future<void> _persistLocalOnly() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kUsers, jsonEncode(users.map((u) => u.toJson()).toList()));
    await sp.setString(_kTasks, jsonEncode(tasks.map((t) => t.toJson()).toList()));
    await sp.setString(_kOrders, jsonEncode(workOrders.map((o) => o.toJson()).toList()));
    await sp.setString(_kSpecial, jsonEncode(specialTickets.map((s) => s.toJson()).toList()));
    await sp.setString(_kRenoLedger, jsonEncode(renoLedger.map((r) => r.toJson()).toList()));
    await sp.setString(_kRenoArchive, jsonEncode(renoArchive.toList()));
    await sp.setString(_kVehicles, jsonEncode(vehicles.map((v) => v.toJson()).toList()));
    await sp.setString(_kNonmotorVehicles, jsonEncode(nonmotorVehicles.map((v) => v.toJson()).toList()));
    await sp.setString(_kFireChecklist, jsonEncode(fireChecklist.map((r) => r.toJson()).toList()));
    await sp.setString(_kFireHazards, jsonEncode(fireHazards.map((h) => h.toJson()).toList()));
    await sp.setString(_kSpecialOps, jsonEncode(specialOps.map((s) => s.toJson()).toList()));
    await sp.setString(_kPasswordResets, jsonEncode(passwordResets.map((r) => r.toJson()).toList()));
    await sp.setString(_kEnvItems, jsonEncode(envItems.map((i) => i.toJson()).toList()));
    await sp.setString(_kEnvContracts, jsonEncode(envContracts.map((c) => c.toJson()).toList()));
    await sp.setString(_kZhiweiDispatches, jsonEncode(zhiweiDispatches.map((d) => d.toJson()).toList()));
    await sp.setString(_kGovTickets, jsonEncode(govTickets.map((g) => g.toJson()).toList()));
    await sp.setString(_kGovLastSync, govLastSyncAt);
    await sp.setString(_kCur, currentUserId);
    await sp.setBool(_kLoggedIn, loggedIn);
    await sp.setBool(_kCloudOn, cloudEnabled);
    await sp.setInt(_kOrderSeq, orderSeq);
  }

  /// 写本地（写操作各自负责推单条到云端）
  Future<void> _persist() async {
    await _persistLocalOnly();
  }

  // ============ 综合治理台账（超管专属）============
  /// 从 App 环境 PG 拉治理数据（govList 云函数强校验超管；非超管调用返回 403）
  Future<List<GovTicket>> refreshGovTickets() async {
    final me = userById(currentUserId);
    if (me?.isSuperAdmin != true) {
      // 非超管：保留本地已有数据，不报错也不拉（接口会 403）
      return govTickets;
    }
    try {
      final r = await CloudApi.govList(me!.id);
      final cloudList = ((r?['list'] as List?) ?? const [])
          .map((e) => GovTicket.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      // v15.3 合并保护：云端数据 + 本地 origin='app' 但云端没有的（未上云录入不丢）。
      final cloudIds = cloudList.map((g) => g.id).toSet();
      final localOnly = govTickets.where((g) => g.origin == 'app' && !cloudIds.contains(g.id)).toList();
      govTickets = [...localOnly, ...cloudList];
      govLastSyncAt = _nowStr();
      await _persistLocalOnly();
      notifyListeners();
      return govTickets;
    } catch (_) {
      // 拉取失败保留本地缓存，界面不崩
      notifyListeners();
      return govTickets;
    }
  }

  /// 后台静默拉取（_pullFromCloud 末尾调用）
  Future<void> _pullGovTickets() async {
    await refreshGovTickets();
  }

  /// 重新导入（govClear + govImport）：清空本环境 PG 治理数据后，
  /// 从画布+工单台账两网站 7 类台账全量拉回，刷新整批照片 URL（超管维护用）。
  /// 返回云端 govImport 的 summary（ok/total/canvas/taizhang/...）。
  Future<Map<String, dynamic>> importGovTickets() async {
    final me = userById(currentUserId);
    if (me?.isSuperAdmin != true) {
      return {'ok': false, 'message': '仅超级管理员可重新导入'};
    }
    try {
      final clear = await CloudApi.govClear(me!.id);
      final r = await CloudApi.govImport(me!.id);
      if (r == null) {
        return {'ok': false, 'message': '导入响应为空'};
      }
      // 导入后刷新本地
      await refreshGovTickets();
      return {
        'ok': r['ok'] ?? false,
        'total': r['total'] ?? 0,
        'canvas': r['canvas'] ?? 0,
        'taizhang': r['taizhang'] ?? 0,
        'imported': r['imported'] ?? 0,
        'skipped': r['skipped'] ?? 0,
        'clear': (clear?['ok'] ?? false),
        'govVersion': r['govVersion'] ?? '',
        'message': r['message'] ?? '',
      };
    } catch (e) {
      return {'ok': false, 'message': '$e'};
    }
  }

  /// v15.3：App 作为数据源——保存一条治理工单（新增或编辑，超管专属）
  /// 【修复静默失败】先推云，云端成功才写本地并视为已保存；
  /// 云端失败则仍写本地兜底（供补推），但返回 false 让 UI 明确提示"未同步云端"。
  Future<bool> saveGovTicket(GovTicket t) async {
    final me = userById(currentUserId);
    if (me?.isSuperAdmin != true) return false;
    final ok = await CloudApi.govUpsert(me!.id, t.toJson());
    // 无论云端成功与否都写本地：成功→缓存最新；失败→保留待补推
    final idx = govTickets.indexWhere((g) => g.id == t.id);
    if (idx >= 0) {
      govTickets[idx] = t;
    } else {
      govTickets.insert(0, t);
    }
    await _persistLocalOnly();
    notifyListeners();
    return ok;
  }

  /// v15.2：软删除一条治理工单（超管专属）
  /// 同样先推云：云端删除成功才清本地；失败保留本地，避免误删。
  Future<bool> deleteGovTicket(String id) async {
    final me = userById(currentUserId);
    if (me?.isSuperAdmin != true) return false;
    final ok = await CloudApi.govDelete(me!.id, id);
    if (!ok) return false; // 云端没删掉，本地保留，等下次重试
    govTickets.removeWhere((g) => g.id == id);
    await _persistLocalOnly();
    notifyListeners();
    return true;
  }

  /// v15.3：补推本地尚未同步到云端的 App 录入工单（origin='app' 且云端不存在）。
  /// 返回 (成功数, 失败数)。用于修复"本地有、云端无"的历史遗留。
  Future<Map<String, int>> retryPendingGov() async {
    final me = userById(currentUserId);
    if (me?.isSuperAdmin != true) return {'ok': 0, 'fail': 0};
    int ok = 0, fail = 0;
    try {
      final r = await CloudApi.govList(me!.id);
      final cloudIds = <String>{};
      for (final e in ((r?['list'] as List?) ?? const [])) {
        final id = (e is Map ? e['id'] : null)?.toString();
        if (id != null && id.isNotEmpty) cloudIds.add(id);
      }
      for (final g in List<GovTicket>.from(govTickets)) {
        if (g.origin != 'app' || cloudIds.contains(g.id)) continue;
        final done = await CloudApi.govUpsert(me.id, g.toJson());
        if (done) ok++; else fail++;
      }
    } catch (_) {
      fail++;
    }
    notifyListeners();
    return {'ok': ok, 'fail': fail};
  }

  /// 生成 App 本地治理工单 id（源镜像 id 是 mongo _id，本地用前缀区分）
  String newGovId() => 'app_${DateTime.now().microsecondsSinceEpoch}';

  String _nowStr() {
    final n = DateTime.now();
    String p(int x) => x.toString().padLeft(2, '0');
    return '${n.year}-${p(n.month)}-${p(n.day)} ${p(n.hour)}:${p(n.minute)}:${p(n.second)}';
  }

  /// 增量推一条用户
  void _pushUser(AppUser u) {
    if (cloudEnabled) CloudApi.upsertOne('users', u.toJson());
  }
  /// 增量推一条巡视工单
  void _pushTask(Task t) {
    if (cloudEnabled) CloudApi.upsertOne('tasks', t.toJson());
  }
  /// 增量推一条派工单
  void _pushOrder(WorkOrder o) {
    if (cloudEnabled) CloudApi.upsertOne('orders', o.toJson());
  }
  /// 增量推一条专项工单
  void _pushSpecial(SpecialTicket s) {
    if (cloudEnabled) CloudApi.upsertOne('special', s.toJson());
  }

  /// 全量推本地到云端（仅首次初始化/手动同步用；多设备日常不用它避免覆盖）
  /// 注意：users 不再整表推送——普通设备下拉刷新会把本地旧的用户授权整表覆盖云端，
  /// 导致管理员刚设的项目权限被打回空（=全通）。用户表只由管理员操作/注册/审批
  /// 走 _pushUser 增量写，其余设备一律以云端 pull 为准。
  Future<void> pushToCloud() async {
    if (!cloudEnabled) return;
    final r = await CloudApi.push(
      users: const <Map<String, dynamic>>[], // 不整表覆盖用户授权，见方法注释
      tasks: tasks.map((t) => t.toJson()).toList(),
      orders: workOrders.map((o) => o.toJson()).toList(),
      special: specialTickets.map((s) => s.toJson()).toList(),
      fireChecklist: fireChecklist.map((r) => r.toJson()).toList(),
      fireHazards: fireHazards.map((h) => h.toJson()).toList(),
      specialOps: specialOps.map((s) => s.toJson()).toList(),
      passwordResets: passwordResets.map((r) => r.toJson()).toList(),
      envItems: envItems.map((i) => i.toJson()).toList(),
      envContracts: envContracts.map((c) => c.toJson()).toList(),
      zhiweiDispatches: zhiweiDispatches.map((d) => d.toJson()).toList(),
    );
    cloudStatus = r != null ? 'ok' : 'offline';
    notifyListeners();
  }

  AppUser get me => users.firstWhere((u) => u.id == currentUserId, orElse: () => users.first);
  bool get isAdmin => me.isAdmin;
  List<AppUser> get pendingUsers => users.where((u) => !u.approved).toList();
  AppUser? userById(String id) {
    for (final u in users) if (u.id == id) return u;
    return null;
  }
  String userName(String id) => userById(id)?.name ?? id;
  List<AppUser> usersOfDept(String code) => users.where((u) => u.dept == code && u.approved).toList();

  // ---- 用户操作 ----
  /// 新人注册：进入待审核状态，不自动登录；须系统管理员审核通过后才能使用
  bool register({required String name, required String password, required String phone, required String org, String? dept, List<String>? branchProjects, bool permPatrol = true, bool permInternal = true, Map<String, bool>? perms}) {
    if (users.any((u) => u.name == name.trim())) return false;
    final u = AppUser(
      id: 'u_reg_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(), password: password, phone: phone.trim(),
      dept: org == 'community' ? 'community' : (dept ?? 'kefu'),
      org: org, role: 'executor',
      permPatrol: permPatrol, permInternal: permInternal,
      perms: perms,
      branchProjects: branchProjects,
      approved: false,
    );
    users.add(u);
    _pushUser(u);
    _persist();
    notifyListeners();
    return true;
  }

  /// 用户名 + 密码登录（唯一登录入口）。返回 null = 成功，否则返回错误文案。
  String? login(String name, String password) {
    final n = name.trim();
    if (n.isEmpty) return '请输入用户名';
    if (password.isEmpty) return '请输入密码';
    final matched = users.where((u) => u.name == n).toList();
    if (matched.isEmpty) return '用户名不存在，请先注册或联系管理员';
    final u = matched.first;
    if (u.password != password) return '密码错误，请重新输入';
    if (!u.approved) return '账号待管理员审核，通过后才能登录';
    currentUserId = u.id;
    loggedIn = true;
    _persist(); notifyListeners();
    startIncomingPolling();
    return null;
  }

  /// 管理员内部切换身份（仅已登录管理员可用；普通登录必须走 login 输密码）
  bool loginAs(String id) {
    if (!loggedIn || !me.isAdmin) return false;
    final u = userById(id);
    if (u == null || !u.approved) return false;
    currentUserId = id;
    _persist(); notifyListeners();
    startIncomingPolling();
    return true;
  }

  List<PasswordResetRequest> get pendingResets => passwordResets.where((r) => r.isPending).toList();

  /// 忘记密码：提交重置申请（用户名 + 登记电话核验），须管理员审批后新密码才生效
  String? submitPasswordReset({
    required String userName,
    required String phone,
    required String newPassword,
    required String confirmPassword,
    String reason = '',
  }) {
    final n = userName.trim();
    if (n.isEmpty) return '请输入用户名';
    if (newPassword.trim().isEmpty) return '请输入新密码';
    if (newPassword != confirmPassword) return '两次输入的新密码不一致';
    final idx = users.indexWhere((u) => u.name == n);
    if (idx < 0) return '用户名不存在，请核对后重试';
    final u = users[idx];
    if (u.phone.trim().isNotEmpty && u.phone.trim() != phone.trim()) {
      return '联系电话与登记信息不一致，请联系管理员';
    }
    if (passwordResets.any((r) => r.userId == u.id && r.isPending)) {
      return '你已有待审批的重置申请，请等待管理员处理';
    }
    final r = PasswordResetRequest(
      id: 'pr_${DateTime.now().millisecondsSinceEpoch}',
      userId: u.id,
      userName: n,
      phone: phone.trim(),
      newPassword: newPassword,
      reason: reason.trim(),
      appliedAt: DateTime.now().toIso8601String(),
    );
    passwordResets.insert(0, r);
    CloudApi.upsertOne('passwordResets', r.toJson());
    _persist(); notifyListeners();
    return null;
  }

  /// 管理员审批密码重置：批准 → 用户密码立即改为申请的新密码
  bool reviewPasswordReset(String id, bool approve, {String note = ''}) {
    if (!me.isAdmin) return false;
    final i = passwordResets.indexWhere((r) => r.id == id);
    if (i < 0 || !passwordResets[i].isPending) return false;
    final r = passwordResets[i];
    if (approve) {
      final ui = users.indexWhere((u) => u.id == r.userId);
      if (ui < 0) return false;
      users[ui] = users[ui].copyWith(password: r.newPassword);
      CloudApi.upsertOne('users', users[ui].toJson());
    }
    passwordResets[i] = r.copyWith(
      status: approve ? 'approved' : 'rejected',
      reviewedBy: me.name,
      reviewedAt: DateTime.now().toIso8601String(),
      reviewNote: note,
    );
    CloudApi.upsertOne('passwordResets', passwordResets[i].toJson());
    _persist(); notifyListeners();
    refreshPendingApprovals();
    return true;
  }

  /// 修改当前登录账号密码
  String? changePassword(String oldPwd, String newPwd) {
    if (newPwd.trim().isEmpty) return '新密码不能为空';
    if (me.password != oldPwd) return '原密码不正确';
    if (newPwd == oldPwd) return '新密码不能与原密码相同';
    final i = users.indexWhere((u) => u.id == currentUserId);
    if (i < 0) return '账号不存在';
    users[i] = users[i].copyWith(password: newPwd);
    CloudApi.upsertOne('users', users[i].toJson());
    _persist(); notifyListeners();
    return null;
  }

  /// 个人中心：修改本人部门 / 联系电话（本地 + 云端同步，立即生效）
  /// 部门可选客服部/工程部/秩维部/社区居委会；返回 null = 成功。
  String? updateMyProfile({String? dept, String? phone}) {
    final i = users.indexWhere((u) => u.id == currentUserId);
    if (i < 0) return '账号不存在，请重新登录';
    final d = dept?.trim() ?? users[i].dept;
    final p = phone?.trim() ?? users[i].phone;
    if (d.isNotEmpty) {
      final allowed = <String>{'kefu', 'gongcheng', 'zhiwei', 'community', 'manager'};
      if (!allowed.contains(d)) return '部门不在可选范围内';
    }
    users[i] = users[i].copyWith(dept: d, phone: p);
    CloudApi.upsertOne('users', users[i].toJson());
    _persist(); notifyListeners();
    return null;
  }

  /// 退出登录：回到身份入口页（不清数据，只清登录态）
  void logout() {
    loggedIn = false;
    stopIncomingPolling();
    newOrderBadge = 0;
    newOrderTaskCount = 0;
    newOrderOrderCount = 0;
    newVerifyCount = 0;
    newReturnedCount = 0;
    newOrderTitle = '';
    _seenOrderStatus.clear();
    pendingRegCount = 0;
    pendingResetCount = 0;
    pendingOpApprovalCount = 0;
    pendingApprovalTitle = '';
    pendingApprovalKind = '';
    _seenApprovalIds.clear();
    _persist(); notifyListeners();
    AppBadge.setCount(0); // 退出即清桌面角标
  }

  void switchUser(String id) {
    if (!loggedIn || !me.isAdmin) return; // 仅已登录管理员可在账号管理页切换
    final u = userById(id);
    if (u == null || !u.approved) return; // 未审核账号不能切换到使用
    currentUserId = id; loggedIn = true; _persist(); notifyListeners();
    startIncomingPolling();
  }

  // ---------- 新派单提醒（前台轮询 + 系统提示音）----------
  /// 把当前"派给我"的工单登记为已知基线（历史单不响铃）
  void _resetSeenIncoming() {
    _seenIncomingIds.clear();
    final myId = currentUserId;
    if (myId.isEmpty) return;
    for (final t in tasks) {
      if (t.assigneeId == myId) _seenIncomingIds.add(t.id);
    }
    for (final o in workOrders) {
      if (o.assigneeId == myId) _seenIncomingIds.add(o.id);
    }
    // 状态基线只在首次建立：用本地已知的"我相关"工单当前状态做起点，
    // 历史状态不响铃；之后由轮询持续更新，回前台不重建。
    if (_seenOrderStatus.isEmpty) {
      for (final o in workOrders) {
        if (o.id.isEmpty) continue;
        if (o.creatorId == myId || o.assigneeId == myId) _seenOrderStatus[o.id] = o.status;
      }
      for (final t in tasks) {
        if (t.id.isEmpty) continue;
        if (t.creatorId == myId || t.assigneeId == myId) _seenOrderStatus['t:${t.id}'] = t.status;
      }
    }
  }

  /// App 回到前台：每 20 秒查一次有没有新派单；同时启动员工位置上报
  void startIncomingPolling() {
    if (_pollTimer != null || !cloudEnabled || !loggedIn) return;
    _resetSeenIncoming();
    _syncBadge();   // 重新登录/回前台先按当前未读恢复角标
    // 员工工作轨迹：前台每 90 秒上报本人坐标（超级管理员本人也上报，便于查看自己）
    if (loggedIn && me.id.isNotEmpty) {
      LocationReporter.instance.start(userId: me.id, userName: me.name);
    }
    _pollOnce();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _pollOnce());
  }

  /// App 进入后台：停轮询 + 停位置上报，省电省流量
  void stopIncomingPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    LocationReporter.instance.stop();
  }

  Future<void> _pollOnce() async {
    if (_polling || !cloudEnabled || !loggedIn) return;
    _polling = true;
    try {
      final d = await CloudApi.pollIncoming();
      if (d == null || !loggedIn) return;
      final myId = currentUserId;
      if (myId.isEmpty) return;

      // 0) 墓碑即时同步：别的设备删掉的工单/巡视单/特种作业，本机立刻移除，
      //    不等全量 pull（pull 曾因照片过大 504，导致删除一直同步不过来）。
      final del = d['deleted'] as Map<String, dynamic>?;
      bool tombChanged = false;
      if (del != null) {
        if (applyTombstones((del['orders'] as List?) ?? const <dynamic>[], workOrders)) tombChanged = true;
        if (applyTombstones((del['tasks'] as List?) ?? const <dynamic>[], tasks)) tombChanged = true;
        if (applyTombstones((del['specialOps'] as List?) ?? const <dynamic>[], specialOps)) tombChanged = true;
        for (final raw in (del['orders'] as List?) ?? const <dynamic>[]) { absorbOrderNo(raw.toString()); }
      }
      if (tombChanged) {
        _resetSeenIncoming();       // 重建提醒基线，已删单不再触发旧提醒
        await _persistLocalOnly();
        notifyListeners();          // 让正在显示的列表立刻移除已删工单
      }

      final fresh = <Map<String, String>>[];
      int taskN = 0, orderN = 0, verifyN = 0, returnedN = 0;
      bool statusChanged = false; // 任何状态推进都要拉全量：验收通过(woClosed)对接单人无提醒，但不拉就永远卡在待验收
      void scan(List<dynamic>? rows, bool isTask) {
        for (final e in rows ?? const <dynamic>[]) {
          if (e is! Map<String, dynamic>) continue;
          final id = (e['id'] ?? '').toString();
          if (id.isEmpty) continue;
          final assignee = (e['assigneeId'] ?? '').toString();
          final creator = (e['creatorId'] ?? '').toString();
          final title = (e['title'] ?? '').toString();
          final status = (e['status'] ?? '').toString();

          // A) 状态变化提醒（内部派单 + 巡视单）：
          //    内部：完工→待验收通知开单人；验收退回→通知接单人
          //    巡视：提交待复查→通知开单人；复查打回→通知执行人
          final stKey = isTask ? 't:$id' : id;
          final prev = _previousStatus(stKey);
          _rememberStatus(stKey, status); // 无论是否响铃都推进基线
          if (prev != null && prev != status) {
            statusChanged = true;
            // 状态提醒冷却：同一单同一状态 90 秒内只响一次，杜绝来回跳造成重复通知
            final coolKey = '$stKey|$status';
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            final lastMs = _statusNotifyCooldown[coolKey] ?? 0;
            final cooled = isStatusNotifyCooling(lastMs, nowMs, cooldownMs: _statusCooldownMs);

            // 闭环通过也要通知执行人/接单人（原本只对开单人的待办、被打回有提醒）
            if (!cooled && !isTask && status == woClosed && assignee == myId) {
              fresh.add({'id': id, 'title': '你的单已验收通过：$title'});
              _statusNotifyCooldown[coolKey] = nowMs;
            }
            if (!cooled && isTask && status == stClosed && assignee == myId) {
              fresh.add({'id': id, 'title': '你的巡视单已复查通过：$title'});
              _statusNotifyCooldown[coolKey] = nowMs;
            }
            String? kind;
            if (!isTask) {
              if (status == woDone && creator == myId) kind = '待你验收';
              if (status == woAccepted && prev == woDone && assignee == myId) kind = '你的单被退回';
            } else {
              if (status == stSubmitted && creator == myId) kind = '待你复查';
              if (status == stRejected && prev == stSubmitted && assignee == myId) kind = '你的单被打回';
            }
            if (kind != null) {
              if (!cooled) {
                fresh.add({'id': id, 'title': '$kind：$title'});
                _statusNotifyCooldown[coolKey] = nowMs;
              }
              if (kind == '待你验收' || kind == '待你复查') verifyN++; else returnedN++;
            }
          }

          // B) 新派单提醒（沿用原逻辑）：只提醒派给我的，我自己派给自己的不响
          if (assignee == myId && creator != myId) {
            if (!_seenIncomingIds.add(id)) continue;
            fresh.add({'id': id, 'title': title});
            if (isTask) taskN++; else orderN++;
          }
        }
      }
      scan(d['tasks'] as List?, true);
      scan(d['orders'] as List?, false);

      // C) 特种作业审批状态变化：审批通过/驳回了申报人 → 通知提交人并触发全量同步。
      //    提交方字段是名字（submittedBy），用 me.name 匹配；key 加 so: 前缀避免与工单 id 撞。
      void scanSpecialOps(List<dynamic>? rows) {
        for (final e in rows ?? const <dynamic>[]) {
          if (e is! Map<String, dynamic>) continue;
          final id = (e['id'] ?? '').toString();
          if (id.isEmpty) continue;
          final status = (e['status'] ?? '').toString();
          final submittedBy = (e['submittedBy'] ?? '').toString();
          final title = (e['title'] ?? '').toString();
          final sKey = 'so:$id';
          final prev = _previousStatus(sKey);
          _rememberStatus(sKey, status);
          if (prev == null || prev == status) continue;
          statusChanged = true; // 任何审批状态推进都要拉全量，提交方本地才会更新
          // 只通知申报人本人（submittedBy 存的是名字）
          if (submittedBy.isEmpty || submittedBy != me.name) continue;
          final coolKey = '$sKey|$status';
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final lastMs = _statusNotifyCooldown[coolKey] ?? 0;
          if (isStatusNotifyCooling(lastMs, nowMs, cooldownMs: _statusCooldownMs)) continue;
          String? headline;
          if (status == soApproved) headline = '你的特种作业已批准：$title';
          if (status == soRejected) headline = '你的特种作业被驳回：$title';
          if (headline == null) continue;
          fresh.add({'id': id, 'title': headline});
          _statusNotifyCooldown[coolKey] = nowMs;
        }
      }
      scanSpecialOps(d['specialOpStatus'] as List?);

      // 管理员审核提醒：待审核数量常驻；新出现的申请响铃
      bool approvalChanged = false;
      bool approvalNew = false;
      if (me.isAdmin) {
        String latest = '';
        String latestKind = '';
        void scanApproval(List<dynamic>? rows, String kind, void Function(int) bump) {
          int n = 0;
          for (final e in rows ?? const <dynamic>[]) {
            if (e is! Map<String, dynamic>) continue;
            final id = (e['id'] ?? '').toString();
            if (id.isEmpty) continue;
            n++;
            if (latest.isEmpty) {
              latest = (e['name'] ?? e['title'] ?? e['permitNo'] ?? '').toString();
              latestKind = kind;
            }
            if (_seenApprovalIds.add(id)) approvalNew = true;
          }
          bump(n);
        }
        int pr = 0, rr = 0, op = 0;
        scanApproval(d['pendingUsers'] as List?, 'reg', (v) => pr = v);
        scanApproval(d['pendingResets'] as List?, 'reset', (v) => rr = v);
        scanApproval(d['pendingOps'] as List?, 'specialop', (v) => op = v);
        if (pr != pendingRegCount || rr != pendingResetCount || op != pendingOpApprovalCount || latest != pendingApprovalTitle || latestKind != pendingApprovalKind) {
          approvalChanged = true;
        }
        pendingRegCount = pr;
        pendingResetCount = rr;
        pendingOpApprovalCount = op;
        if (latest.isNotEmpty) pendingApprovalTitle = latest;
        if (latestKind.isNotEmpty) pendingApprovalKind = latestKind;
      }

      if (fresh.isEmpty && !approvalChanged && !approvalNew && !statusChanged) return;
      if (fresh.isNotEmpty) {
        newOrderTaskCount += taskN;
        newOrderOrderCount += orderN;
        newVerifyCount += verifyN;
        newReturnedCount += returnedN;
        newOrderBadge = newOrderTaskCount + newOrderOrderCount + newVerifyCount + newReturnedCount;
        newOrderTitle = fresh.first['title'] ?? '';
      }
      if (fresh.isNotEmpty || approvalNew || (approvalChanged && pendingApprovalCount > 0)) {
        // 有工单 → 中文语音播报（无中文语音包时原生自动回退铃声 + 震动）
        final speech = NotifySound.messageFor(
          fresh.map((e) => e['title'] ?? '').toList(),
          approvalNew: approvalNew || (approvalChanged && pendingApprovalCount > 0),
        );
        NotifySound.speak(speech);
      }
      _syncBadge(); // 桌面图标角标 = 新派单未读 + 管理员待审批
      notifyListeners();
      await _pullFromCloud();     // 立即拉全量，点开列表就能看到新单/新申请
    } catch (_) {
      // 轮询失败静默，下轮再试
    } finally {
      _polling = false;
    }
  }

  /// 同步桌面图标角标：新派单未读数 + 管理员待审批数（普通用户不含审批）
  void _syncBadge() {
    if (!loggedIn) {
      AppBadge.setCount(0);
      return;
    }
    AppBadge.setCount(newOrderBadge + (isAdmin ? pendingApprovalCount : 0));
  }

  /// 管理员审核操作后立刻重算本地待办数，让红条马上消失（不等下一轮轮询）
  void refreshPendingApprovals() {
    if (!me.isAdmin) return;
    pendingRegCount = users.where((u) => !u.approved && !u.isAdmin).length;
    pendingResetCount = passwordResets.where((r) => r.isPending).length;
    final pendingOps = specialOps.where((s) => s.status == soPending).toList();
    pendingOpApprovalCount = pendingOps.length;
    // 本地审批后立即同步红条类型，保证点进去直达对应审批界面
    if (pendingRegCount > 0) {
      pendingApprovalKind = 'reg';
    } else if (pendingResetCount > 0) {
      pendingApprovalKind = 'reset';
    } else if (pendingOps.isNotEmpty) {
      pendingApprovalKind = 'specialop';
      if (pendingOps.last.permitNo.isNotEmpty) pendingApprovalTitle = pendingOps.last.permitNo;
    } else {
      pendingApprovalKind = '';
      pendingApprovalTitle = '';
    }
    _syncBadge(); // 审完一项角标立即减，全清完消失
    notifyListeners();
  }

  /// 点顶部红条后清除未读标记
  void clearNewOrderBadge() {
    if (newOrderBadge == 0 && newOrderTitle.isEmpty) return;
    newOrderBadge = 0;
    newOrderTaskCount = 0;
    newOrderOrderCount = 0;
    newVerifyCount = 0;
    newReturnedCount = 0;
    newOrderTitle = '';
    _syncBadge();
    notifyListeners();
  }

  void clearNewOrderTask() {
    if (newOrderTaskCount == 0) return;
    newOrderTaskCount = 0;
    newOrderBadge = newOrderTaskCount + newInternalBadge;
    _syncBadge();
    notifyListeners();
  }

  void clearNewOrderOrder() {
    if (newInternalBadge == 0) return;
    newOrderOrderCount = 0;
    newVerifyCount = 0;
    newReturnedCount = 0;
    newOrderBadge = newOrderTaskCount + newInternalBadge;
    _syncBadge();
    notifyListeners();
  }

  void addTask(Task t) { tasks.insert(0, t); _pushTask(t); _persist(); notifyListeners(); }

  void submitFeedback(String id, TaskFeedback fb) {
    final i = tasks.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = tasks[i];
    tasks[i] = Task(id: t.id, title: t.title, foundDate: t.foundDate, foundTime: t.foundTime,
      building: t.building, unit: t.unit, detail: t.detail, dept: t.dept, assigneeId: t.assigneeId,
      deadline: t.deadline, reviewDate: t.reviewDate, remark: t.remark, status: stSubmitted,
      creatorId: t.creatorId, created: t.created, photoCount: t.photoCount,
      photoPaths: t.photoPaths, feedback: fb);
    _pushTask(tasks[i]);
    _persist(); notifyListeners();
  }

  void review(String id, String result, String note) {
    final i = tasks.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = tasks[i];
    final rv = Review(result: result, time: DateTime.now().toString().slice(0, 16), note: note);
    tasks[i] = Task(id: t.id, title: t.title, foundDate: t.foundDate, foundTime: t.foundTime,
      building: t.building, unit: t.unit, detail: t.detail, dept: t.dept, assigneeId: t.assigneeId,
      deadline: t.deadline, reviewDate: t.reviewDate, remark: t.remark,
      status: result == '通过' ? stClosed : stRejected,
      creatorId: t.creatorId, created: t.created, photoCount: t.photoCount,
      photoPaths: t.photoPaths, feedback: t.feedback, review: rv);
    _pushTask(tasks[i]);
    _persist(); notifyListeners();
  }

  // ---- 系统管理员专属：审核 / 删人 / 授权 / 删单 ----
  /// 新人注册审核：通过或拒绝（拒绝=直接移出用户库）
  void approveUser(String id, bool pass) {
    if (!me.isAdmin) return;
    final i = users.indexWhere((u) => u.id == id);
    if (i < 0) return;
    if (pass) {
      users[i] = users[i].copyWith(approved: true);
      _pushUser(users[i]);
    } else {
      final removedId = users[i].id;
      users.removeAt(i);
      if (cloudEnabled) CloudApi.remove('users', removedId, callerId: currentUserId);
    }
    _persist(); notifyListeners();
    refreshPendingApprovals();
  }

  /// 删除人员：系统管理员本人及管理员账号不可删
  bool deleteUser(String id) {
    if (!me.isAdmin || id == currentUserId) return false;
    final u = userById(id);
    if (u == null || u.isAdmin) return false;
    users.removeWhere((x) => x.id == id);
    if (cloudEnabled) CloudApi.remove('users', id, callerId: currentUserId);
    _persist(); notifyListeners();
    return true;
  }

  /// 人员模块授权：逐模块开关六个入口权限（改完即时同步云端）
  void setPermissions(String userId, {required Map<String, bool> perms}) {
    if (!me.isAdmin) return;
    final i = users.indexWhere((u) => u.id == userId);
    if (i < 0) return;
    // 同步更新旧的两个权限位，兼容尚未升级的客户端
    final p = Map<String, bool>.from(perms);
    users[i] = users[i].copyWith(
      perms: p,
      permPatrol: p[modPatrol] ?? false,
      permInternal: p[modInternal] ?? false,
    );
    _pushUser(users[i]);
    _persist(); notifyListeners();
  }

  /// 分公司项目授权：设置某用户可见的 6 项目范围。改完即时同步云端。
  /// - 传 6 个 key（全开）→ 存 `[]`（空集合 = 全通）；
  /// - 传 0 个 key（全清）→ 存 `[]`（空集合 = 安全兜底，仅悦和园本部，11-25 越权修复）。
  /// ⚠️ 两种"全"语义不同：「全开」=6 个全通；「全清」=仅本部。UI 在 branch_perm_chips.dart 区分。
  /// 管理员账号不参与（始终全通）。
  void setBranchProjects(String userId, {required List<String> projects}) {
    if (!me.isAdmin) return;
    final i = users.indexWhere((u) => u.id == userId);
    if (i < 0 || users[i].isAdmin) return;
    users[i] = users[i].copyWith(branchProjects: List<String>.from(projects));
    _pushUser(users[i]);
    _persist(); notifyListeners();
  }

  /// 删除工单（巡视单）。与派工单一致：先落云端墓碑，再删本地，
  /// 云端不可达时保留本地并报错，杜绝「本机删了、云端还在、下次 pull 又拉回」的假删除。
  Future<bool> deleteTask(String id) async {
    if (!me.isSuperAdmin) return false;
    if (cloudEnabled) {
      final cloudOk = await CloudApi.remove('tasks', id, callerId: currentUserId);
      if (!cloudOk) {
        cloudStatus = 'offline';
        notifyListeners();
        return false;
      }
    }
    tasks.removeWhere((t) => t.id == id);
    _persist(); notifyListeners();
    return true;
  }

  /// 删除派工单（内部）。
  /// 顺序：先把墓碑落到云端 → 再删本地。反过来会出现「本机删了、云端没删，
  /// 下次 pull 又把单拉回来」的假删除。云端不可达时保留本地单并明确报错。
  Future<bool> deleteWorkOrder(String id) async {
    if (!me.isSuperAdmin) return false;
    if (cloudEnabled) {
      final cloudOk = await CloudApi.remove('orders', id, callerId: currentUserId);
      if (!cloudOk) {
        cloudStatus = 'offline';
        notifyListeners();
        return false;
      }
    }
    workOrders.removeWhere((o) => o.id == id);
    _persist(); notifyListeners();
    return true;
  }

  // ---- 轻量专项工单操作（5类共用）----
  void addSpecial(SpecialTicket s) {
    specialTickets.insert(0, s);
    _pushSpecial(s);
    _persist(); notifyListeners();
  }

  /// 处置：填结果+处置照片 → 待复查
  void handleSpecial(String id, {required String result, List<String> resultPhotos = const []}) {
    final i = specialTickets.indexWhere((s) => s.id == id);
    if (i < 0) return;
    specialTickets[i] = specialTickets[i].copyWith(
      status: stSubmitted, result: result, resultPhotos: resultPhotos,
    );
    _pushSpecial(specialTickets[i]);
    _persist(); notifyListeners();
  }

  /// 详情页处置补录（小程序口径：处置字段存进 fields，整改状态达闭环值即闭环）
  void saveSpecialDispose(String id, {
    required Map<String, String> fields,
    List<String> resultPhotos = const [],
    Map<String, List<String>> stagePhotos = const {},
    required bool closed,
  }) {
    final i = specialTickets.indexWhere((s) => s.id == id);
    if (i < 0) return;
    final old = specialTickets[i];
    specialTickets[i] = old.copyWith(
      fields: fields,
      resultPhotos: resultPhotos.isNotEmpty ? resultPhotos : old.resultPhotos,
      stagePhotos: stagePhotos.isNotEmpty ? stagePhotos : old.stagePhotos,
      status: closed ? stClosed : stSubmitted,
      closeTime: closed ? _now() : '',
    );
    _pushSpecial(specialTickets[i]);
    _persist(); notifyListeners();
  }

  /// 复查：通过→闭环，打回→待处置
  void reviewSpecial(String id, {required bool pass, required String note}) {
    final i = specialTickets.indexWhere((s) => s.id == id);
    if (i < 0) return;
    final s = specialTickets[i];
    final verdict = pass ? '通过' : '打回';
    final newResult = note.isNotEmpty ? '${s.result}\n复查($verdict): $note' : s.result;
    specialTickets[i] = s.copyWith(
      status: pass ? stClosed : stActing,
      result: newResult,
      closeTime: pass ? _now() : '',
    );
    _pushSpecial(specialTickets[i]);
    _persist(); notifyListeners();
  }

  /// 删除专项工单：仅超级管理员（张振锋）可用。
  /// 顺序：先落云端墓碑 → 再删本地。云端不可达时保留本地并报错，
  /// 杜绝「本机删了、云端还在、下次 pull 又拉回」的假删除。
  Future<bool> deleteSpecial(String id) async {
    if (!me.isSuperAdmin) return false;
    if (cloudEnabled) {
      final cloudOk = await CloudApi.remove('special', id, callerId: currentUserId);
      if (!cloudOk) {
        cloudStatus = 'offline';
        notifyListeners();
        return false;
      }
    }
    specialTickets.removeWhere((s) => s.id == id);
    _persist(); notifyListeners();
    return true;
  }

  /// 批量删除专项工单：仅超级管理员可用；逐条等云端墓碑确认后再删本地。
  /// 返回实际删除成功的条数（云端失败的条目保留在本地，提示用户重试）。
  Future<int> deleteSpecialBatch(List<String> ids) async {
    if (!me.isSuperAdmin) return 0;
    if (ids.isEmpty) return 0;
    int ok = 0;
    for (final id in ids) {
      if (cloudEnabled) {
        final cloudOk = await CloudApi.remove('special', id, callerId: currentUserId);
        if (!cloudOk) continue;
      }
      specialTickets.removeWhere((s) => s.id == id);
      ok++;
    }
    if (ok > 0) _persist();
    notifyListeners();
    return ok;
  }

  // ===== 装修台账·在册房号（导入 Excel）=====
  /// 导入一批在册房号（覆盖语义：同一房号只留最新；多设备 upsertOne 共享）
  int importRenoLedger(List<RenoLedger> rows, {String operator = ''}) {
    if (rows.isEmpty) return 0;
    // 先把本次导入的房号并入年度档案（只增不减），再覆盖在册台账
    _absorbRenoArchive(rows);
    // 本地按 roomNorm 覆盖：同一房号留最新一条
    final map = <String, RenoLedger>{};
    for (final r in rows) map[r.roomNorm] = r;
    renoLedger = map.values.toList()
      ..sort((a, b) => a.roomNorm.compareTo(b.roomNorm));
    if (cloudEnabled) {
      for (final r in rows) {
        final row = r.toJson();
        row['id'] = r.roomNorm; // 云表主键 = 规范化房号
        CloudApi.upsertOne('renoLedger', row);
      }
    }
    _persist(); notifyListeners();
    return rows.length;
  }

  /// 把房号按施工年份并入年度档案：元素 "年份|规范化房号"。
  /// workYear 为 0 时用 importedAt 的年份兜底。
  void _absorbRenoArchive(Iterable<RenoLedger> rows) {
    final nowYear = DateTime.now().year;
    for (final r in rows) {
      if (r.roomNorm.isEmpty) continue;
      var yr = r.workYear;
      if (yr == 0 && r.importedAt.length >= 4) {
        yr = int.tryParse(r.importedAt.substring(0, 4)) ?? 0;
      }
      if (yr == 0) yr = nowYear;
      renoArchive.add('$yr|${r.roomNorm}');
    }
  }

  /// 年度累计装修户数：该年装修过的房号去重数（含已从在册台账移除的历史户）
  int renoYearTotal(int year) =>
      renoArchive.where((k) => k.startsWith('$year|')).length;

  /// 删除一条在册房号
  void deleteRenoLedger(String roomNorm) {
    if (!me.isAdmin) return;
    renoLedger.removeWhere((r) => r.roomNorm == roomNorm);
    if (cloudEnabled) CloudApi.remove('renoLedger', roomNorm, callerId: currentUserId);
    _persist(); notifyListeners();
  }

  /// 在册房号 → 建单预填（业主/施工期）
  RenoLedger? renoByRoom(String room) {
    final rn = renoNormRoom(room);
    for (final r in renoLedger) {
      if (r.roomNorm == rn) return r;
    }
    return null;
  }

  // ===== 机动车台账（车辆查询）=====
  /// 导入车辆台账：按车牌主键覆盖（同一车牌保留最新），多设备 upsertOne 共享。
  /// 返回 {added, updated}：added 为新车牌数，updated 为补全/变更数。
  Map<String, int> importVehicles(List<Vehicle> rows) {
    if (rows.isEmpty) return {'added': 0, 'updated': 0};
    var added = 0, updated = 0;
    final map = <String, Vehicle>{};
    for (final v in vehicles) map[v.pk] = v;
    for (final v in rows) {
      final key = v.pk;
      if (key.isEmpty) continue;
      if (!map.containsKey(key)) {
        added++;
      } else {
        final old = map[key]!;
        // 空字段不覆盖已有值（对齐小程序 vehicleImportChunk「补全电话/姓名/房号」语义）
        map[key] = Vehicle(
          id: key,
          plateNumber: v.plateNumber.isNotEmpty ? v.plateNumber : old.plateNumber,
          vehicleType: v.vehicleType.isNotEmpty ? v.vehicleType : old.vehicleType,
          ownerName: v.ownerName.isNotEmpty ? v.ownerName : old.ownerName,
          phone: v.phone.isNotEmpty ? v.phone : old.phone,
          room: v.room.isNotEmpty ? v.room : old.room,
          registerDate: v.registerDate.isNotEmpty ? v.registerDate : old.registerDate,
          importedAt: v.importedAt.isNotEmpty ? v.importedAt : old.importedAt,
        );
        updated++;
      }
      if (cloudEnabled) {
        final row = map[key]!.toJson();
        row['id'] = key;
        CloudApi.upsertOne('vehicles', row);
      }
    }
    vehicles = map.values.toList()
      ..sort((a, b) => a.plateNumber.compareTo(b.plateNumber));
    _persist(); notifyListeners();
    return {'added': added, 'updated': updated};
  }

  /// 新增/编辑一条车（管理员）
  void upsertVehicle(Vehicle v) {
    final key = v.pk;
    final i = vehicles.indexWhere((x) => x.pk == key);
    final saved = Vehicle(
      id: key, plateNumber: v.plateNumber.trim(), vehicleType: v.vehicleType.trim(),
      ownerName: v.ownerName.trim(), phone: v.phone.trim(), room: v.room.trim(),
      registerDate: v.registerDate, importedAt: v.importedAt,
    );
    if (i >= 0) vehicles[i] = saved; else vehicles.insert(0, saved);
    if (cloudEnabled) {
      final row = saved.toJson();
      row['id'] = key;
      CloudApi.upsertOne('vehicles', row);
    }
    _persist(); notifyListeners();
  }

  /// 删除一条车（仅超级管理员，软删墓碑同步）
  void deleteVehicle(String plateKey) {
    if (!me.isSuperAdmin) return;
    vehicles.removeWhere((v) => v.pk == plateKey);
    if (cloudEnabled) CloudApi.remove('vehicles', plateKey, callerId: currentUserId);
    _persist(); notifyListeners();
  }

  // ---- 非机动车台账（独立集合 nonmotor_ledger）----
  /// 批量导入非机动车台账：按 pk 去重，空字段不覆盖已有值（补全语义）
  Map<String, int> importNonmotorVehicles(List<NonmotorVehicle> rows) {
    if (rows.isEmpty) return {'added': 0, 'updated': 0};
    var added = 0, updated = 0;
    final map = <String, NonmotorVehicle>{};
    for (final v in nonmotorVehicles) map[v.pk] = v;
    for (final v in rows) {
      final key = v.pk;
      if (key.isEmpty) continue;
      if (!map.containsKey(key)) {
        added++;
      } else {
        final old = map[key]!;
        map[key] = NonmotorVehicle(
          id: key,
          vehicleType: v.vehicleType.isNotEmpty ? v.vehicleType : old.vehicleType,
          plateNumber: v.plateNumber.isNotEmpty ? v.plateNumber : old.plateNumber,
          selfCode: v.selfCode.isNotEmpty ? v.selfCode : old.selfCode,
          ownerName: v.ownerName.isNotEmpty ? v.ownerName : old.ownerName,
          phone: v.phone.isNotEmpty ? v.phone : old.phone,
          room: v.room.isNotEmpty ? v.room : old.room,
          photo: v.photo.isNotEmpty ? v.photo : old.photo,
          importedAt: v.importedAt.isNotEmpty ? v.importedAt : old.importedAt,
        );
        updated++;
      }
      if (cloudEnabled) {
        final row = map[key]!.toJson();
        row['id'] = key;
        CloudApi.upsertOne('nonmotorVehicles', row);
      }
    }
    nonmotorVehicles = map.values.toList()
      ..sort((a, b) => a.plateNumber.compareTo(b.plateNumber));
    _persist(); notifyListeners();
    return {'added': added, 'updated': updated};
  }

  /// 新增/编辑一条非机动车（管理员）
  void upsertNonmotor(NonmotorVehicle v) {
    if (!me.isAdmin) return;
    final key = v.pk;
    if (key.isEmpty) return;
    final saved = NonmotorVehicle(
      id: key, vehicleType: v.vehicleType.trim(), plateNumber: v.plateNumber.trim(),
      selfCode: v.selfCode.trim(), ownerName: v.ownerName.trim(), phone: v.phone.trim(),
      room: v.room.trim(), photo: v.photo.trim(), importedAt: v.importedAt,
    );
    final i = nonmotorVehicles.indexWhere((x) => x.pk == key);
    if (i >= 0) nonmotorVehicles[i] = saved; else nonmotorVehicles.insert(0, saved);
    if (cloudEnabled) {
      final row = saved.toJson(); row['id'] = key;
      CloudApi.upsertOne('nonmotorVehicles', row);
    }
    _persist(); notifyListeners();
  }

  /// 删除一条非机动车台账（仅超级管理员，软删墓碑同步）
  void deleteNonmotor(String pk) {
    if (!me.isSuperAdmin) return;
    nonmotorVehicles.removeWhere((v) => v.pk == pk);
    if (cloudEnabled) CloudApi.remove('nonmotorVehicles', pk, callerId: currentUserId);
    _persist(); notifyListeners();
  }

  // ---- 内部派工单操作 ----
  void addWorkOrder(WorkOrder o) { workOrders.insert(0, o); _pushOrder(o); _persist(); notifyListeners(); }

  void _replaceOrder(WorkOrder o) {
    final i = workOrders.indexWhere((x) => x.id == o.id);
    if (i >= 0) { workOrders[i] = o; _pushOrder(o); _persist(); notifyListeners(); }
  }

  void acceptOrder(String id) {
    final o = workOrders.firstWhere((x) => x.id == id, orElse: () => workOrders.first);
    _replaceOrder(o.copyWith(acceptTime: _now(), status: woAccepted));
  }

  void arriveOrder(String id) {
    final o = workOrders.firstWhere((x) => x.id == id, orElse: () => workOrders.first);
    _replaceOrder(o.copyWith(arriveTime: _now(), status: woArrived));
  }

  void finishOrder(String id, {required String result, required String fee, required String feeUpper, required String satisfaction, required String ownerSign, int photoCount = 0, List<String> photoPaths = const []}) {
    final o = workOrders.firstWhere((x) => x.id == id, orElse: () => workOrders.first);
    _replaceOrder(o.copyWith(
      finishTime: _now(), result: result, fee: fee, feeUpper: feeUpper,
      satisfaction: satisfaction, ownerSign: ownerSign,
      photoCount: photoCount > 0 ? photoCount : o.photoCount,
      photoPaths: photoPaths.isNotEmpty ? photoPaths : o.photoPaths,
      status: woDone,
    ));
  }

  /// 验收：先落云端再改本地。返回 false = 云端不可达，未生效，勿提示闭环。
  Future<bool> verifyOrder(String id, {required bool pass, required String note}) async {
    final i = workOrders.indexWhere((x) => x.id == id);
    if (i < 0) return false;
    final next = workOrders[i].copyWith(
      status: pass ? woClosed : woAccepted, verifyTime: _now(), verifyNote: note,
    );
    if (cloudEnabled && !(await CloudApi.upsertOne('orders', next.toJson()))) return false;
    workOrders[i] = next;
    _seenOrderStatus[id] = next.status; // 立即更新基线，防止下一轮轮询把刚验收的单误判为状态变化
    _persist(); notifyListeners();
    return true;
  }

  // ============ 分公司管理 · 消防履职 ============

  /// 某项目某月某检查项的打卡记录（只读）
  FireCheckRecord? fireCheckOf(String project, String month, String code) {
    final id = '$project|$month|$code';
    for (final r in fireChecklist) if (r.id == id) return r;
    return null;
  }

  /// 提交 / 撤销打卡（done=false 只保留记录，前端按 done 过滤）
  Future<void> saveFireCheck(
    String project, String month, String code, {
    required bool done,
    List<String> photos = const [],
    List<String> pdfs = const [],
    List<String> pdfNames = const [],
    String area = '', String note = '',
    bool hasIssue = false, String issueDesc = '',
  }) async {
    final id = '$project|$month|$code';
    final idx = fireChecklist.indexWhere((r) => r.id == id);
    final r = FireCheckRecord(
      id: id, project: project, month: month, code: code, done: done,
      doneAt: done ? DateTime.now().toIso8601String() : '',
      photos: photos, pdfs: pdfs, pdfNames: pdfNames,
      area: area, note: note,
      hasIssue: hasIssue, issueDesc: issueDesc,
      byId: currentUserId, byName: me.name,
    );
    if (idx >= 0) fireChecklist[idx] = r; else fireChecklist.add(r);
    if (cloudEnabled) await CloudApi.upsertOne('fireChecklist', r.toJson());
    await _persist();
    notifyListeners();
  }

  /// 撤销打卡（二次确认由页面负责）
  /// 仅超级管理员可撤销检查记录，普通管理员/员工一律拒绝（前端硬校验）
  /// C4 逐户检查撤销时，同步清空该户烟道清洗档案（跨月免检依据），避免"撤销后仍免检"。
  Future<bool> revokeFireCheck(String id) async {
    if (!me.isSuperAdmin) return false;
    final idx = fireChecklist.indexWhere((r) => r.id == id);
    if (idx < 0) return false;
    final prev = fireChecklist[idx];
    final r = FireCheckRecord(
      id: prev.id, project: prev.project, month: prev.month, code: prev.code,
      done: false, photos: const [], area: '', note: '',
      hasIssue: false, issueDesc: '', byId: currentUserId, byName: me.name,
    );
    fireChecklist[idx] = r;
    if (cloudEnabled) await CloudApi.upsertOne('fireChecklist', r.toJson());

    // C4 逐户检查：本次检查产生的烟道清洗档案一并清空，回到"待查"
    const c4p = 'patrol_C4_';
    if (prev.code.startsWith(c4p) && !prev.code.startsWith('${c4p}flue_')) {
      final room = prev.code.substring(c4p.length);
      final flueCode = '${c4p}flue_$room';
      final fid = '${prev.project}|archive|$flueCode';
      final fi = fireChecklist.indexWhere((x) => x.id == fid);
      if (fi >= 0) {
        final fr = FireCheckRecord(
          id: fid, project: prev.project, month: 'archive', code: flueCode,
          done: false, photos: const [], area: prev.area, note: '',
          hasIssue: false, issueDesc: '', byId: currentUserId, byName: me.name,
        );
        fireChecklist[fi] = fr;
        if (cloudEnabled) await CloudApi.upsertOne('fireChecklist', fr.toJson());
      }
    }
    await _persist();
    notifyListeners();
    return true;
  }

  /// 打卡时开启「发现消防隐患」→ 自动生成隐患工单（照搬小程序 openDispatch 带入 + createHazard）
  /// 只处理本轮新标记的隐患；已在 [checkCode] 上派过单的不重复生成。
  /// 返回新建工单号（未新建返回 ''）。
  Future<String> createHazardFromFireCheck({
    required String project,
    required String checkCode,   // 形如 facility_A1
    required String desc,
    required String area,
    required List<String> photos,
    String sourceLabel = '',
    String risk = 'mid',
    int deadlineDays = 7,
    String assigneeId = '',
    String assigneeName = '',
  }) async {
    // 同一检查项同一项目已有未闭环的同源工单 → 不重复派单
    final dup = fireHazards.any((h) =>
        h.project == project && h.sourceCode == checkCode && h.isOpen);
    if (dup) return '';
    final days = deadlineDays <= 0 ? hazardDeadlineDays(risk) : deadlineDays;
    final now = DateTime.now();
    final deadline = now.add(Duration(days: days));
    final row = await addFireHazard(FireHazard(
      project: project,
      part: '其他',
      location: area,
      desc: desc,
      risk: risk,
      deadlineDays: days,
      deadline: '${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}',
      assigneeId: assigneeId,
      assigneeName: assigneeName,
      photos: photos,
      sourceType: 'checklist',
      sourceCode: checkCode,
      sourceLabel: sourceLabel,
    ));
    return row.no;
  }

  /// 历史补漏：此前打卡标记了隐患但没自动生成工单的，首次打开时补建。
  /// 每条打卡记录按 checkCode 同源去重。返回补建条数。
  Future<int> backfillHazardsFromChecks() async {
    int created = 0;
    final snapshot = List<FireCheckRecord>.from(fireChecklist);
    for (final r in snapshot) {
      if (!r.done || !r.hasIssue || r.issueDesc.trim().isEmpty) continue;
      final dup = fireHazards.any((h) => h.project == r.project && h.sourceCode == r.code && h.isOpen);
      if (dup) continue;
      final now = DateTime.now();
      final deadline = now.add(Duration(days: hazardDeadlineDays('mid')));
      await addFireHazard(FireHazard(
        project: r.project,
        part: '其他',
        location: r.area,
        desc: r.issueDesc.trim(),
        risk: 'mid',
        deadlineDays: hazardDeadlineDays('mid'),
        deadline: '${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}',
        assigneeId: r.byId.isNotEmpty ? r.byId : currentUserId,
        assigneeName: r.byName.isNotEmpty ? r.byName : me.name,
        photos: r.photos,
        foundAt: r.doneAt,
        sourceType: 'checklist',
        sourceCode: r.code,
        sourceLabel: '历史打卡隐患',
      ));
      created++;
    }
    return created;
  }

  // ============ 秩维标准作业派单（二级标准）============
  /// 超管派单：可单条或整包下发。非超管一律拒绝（前端硬校验，云端 remove 另有硬校验）。
  Future<List<ZhiweiDispatch>> createZhiweiDispatch(List<ZhiweiDispatch> rows) async {
    if (!me.isSuperAdmin || rows.isEmpty) return const [];
    final now = DateTime.now().toIso8601String();
    final out = <ZhiweiDispatch>[];
    for (final r in rows) {
      final row = ZhiweiDispatch(
        id: r.id.isEmpty ? 'zd_${now}_${out.length}_${r.assigneeId}_${r.itemKey}' : r.id,
        project: r.project, itemKey: r.itemKey, itemName: r.itemName,
        assigneeId: r.assigneeId, assigneeName: r.assigneeName,
        creatorId: currentUserId, creatorName: me.name,
        cycle: r.cycle, deadline: r.deadline, createdAt: now, status: zdPending,
      );
      zhiweiDispatches.add(row);
      out.add(row);
      if (cloudEnabled) await CloudApi.upsertOne('zhiweiDispatches', row.toJson());
    }
    await _persist();
    notifyListeners();
    return out;
  }

  /// 负责人提交执行（水印照片 + 说明 + 异常）。仅该单负责人本人可提交。
  Future<bool> submitZhiweiDispatch(String id, {
    required List<String> photos, required String note,
    required bool hasIssue, required String issueDesc,
  }) async {
    final idx = zhiweiDispatches.indexWhere((d) => d.id == id);
    if (idx < 0) return false;
    final prev = zhiweiDispatches[idx];
    if (prev.assigneeId != currentUserId) return false; // 只有负责人本人能提交
    if (!prev.needsAction) return false;
    String hazardId = prev.hazardId;
    // 异常 → 自动立隐患工单（复用消防隐患闭环）
    if (hasIssue && hazardId.isEmpty && cloudEnabled) {
      final h = await addFireHazard(FireHazard(
        id: '', project: prev.project,
        part: '秩维作业', location: prev.itemName,
        desc: issueDesc.isNotEmpty ? issueDesc : '${prev.itemName}执行中发现异常',
        risk: 'mid', deadlineDays: 7,
        deadline: DateTime.now().add(const Duration(days: 7)).toIso8601String().slice(0, 10),
        assigneeId: prev.assigneeId, assigneeName: prev.assigneeName,
        photos: photos, status: 'pending', sourceType: 'zhiwei',
        sourceCode: prev.itemKey, sourceLabel: '秩维标准作业·${prev.itemName}',
      ));
      hazardId = h.id;
    }
    final row = ZhiweiDispatch(
      id: prev.id, project: prev.project, itemKey: prev.itemKey, itemName: prev.itemName,
      assigneeId: prev.assigneeId, assigneeName: prev.assigneeName,
      creatorId: prev.creatorId, creatorName: prev.creatorName,
      cycle: prev.cycle, deadline: prev.deadline, createdAt: prev.createdAt,
      status: zdSubmitted, photos: photos, note: note,
      hasIssue: hasIssue, issueDesc: issueDesc, hazardId: hazardId,
      submittedAt: DateTime.now().toIso8601String(), round: prev.round,
    );
    zhiweiDispatches[idx] = row;
    if (cloudEnabled) await CloudApi.upsertOne('zhiweiDispatches', row.toJson());
    await _persist();
    notifyListeners();
    return true;
  }

  /// 超管验收：通过 / 打回（打回填原因）。通过写 reviewAt/reviewBy。
  Future<bool> reviewZhiweiDispatch(String id, {required bool pass, String note = ''}) async {
    if (!me.isSuperAdmin) return false;
    final idx = zhiweiDispatches.indexWhere((d) => d.id == id);
    if (idx < 0) return false;
    final prev = zhiweiDispatches[idx];
    if (!prev.needsReview) return false;
    final row = ZhiweiDispatch(
      id: prev.id, project: prev.project, itemKey: prev.itemKey, itemName: prev.itemName,
      assigneeId: prev.assigneeId, assigneeName: prev.assigneeName,
      creatorId: prev.creatorId, creatorName: prev.creatorName,
      cycle: prev.cycle, deadline: prev.deadline, createdAt: prev.createdAt,
      status: pass ? zdPassed : zdReturned,
      photos: prev.photos, note: prev.note, hasIssue: prev.hasIssue,
      issueDesc: prev.issueDesc, hazardId: prev.hazardId,
      submittedAt: prev.submittedAt, reviewAt: DateTime.now().toIso8601String(),
      reviewBy: currentUserId, reviewNote: note,
      round: pass ? prev.round : prev.round + 1,
    );
    zhiweiDispatches[idx] = row;
    if (cloudEnabled) await CloudApi.upsertOne('zhiweiDispatches', row.toJson());
    await _persist();
    notifyListeners();
    return true;
  }

  /// 超管批量通过待验收单
  Future<int> batchPassZhiweiDispatch(List<String> ids) async {
    if (!me.isSuperAdmin) return 0;
    int n = 0;
    for (final id in ids) {
      if (await reviewZhiweiDispatch(id, pass: true)) n++;
    }
    return n;
  }

  /// 超管撤销派单（软删除，云端硬校验 callerId）
  Future<bool> removeZhiweiDispatch(String id) async {
    if (!me.isSuperAdmin) return false;
    final idx = zhiweiDispatches.indexWhere((d) => d.id == id);
    if (idx < 0) return false;
    final row = zhiweiDispatches[idx];
    if (cloudEnabled) {
      final ok = await CloudApi.remove('zhiweiDispatches', id, callerId: currentUserId);
      if (!ok) return false;
    }
    zhiweiDispatches.removeAt(idx);
    await _persist();
    notifyListeners();
    return true;
  }

  /// 新增隐患派单
  Future<FireHazard> addFireHazard(FireHazard h) async {
    final now = DateTime.now();
    final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final seq = fireHazards.where((x) => x.no.startsWith('FH-$stamp-')).length + 1;
    final row = FireHazard(
      id: h.id.isEmpty ? 'fh_${now.microsecondsSinceEpoch}' : h.id,
      no: h.no.isEmpty ? 'FH-$stamp-${seq.toString().padLeft(3, '0')}' : h.no,
      project: h.project, part: h.part, location: h.location, desc: h.desc,
      risk: h.risk, deadlineDays: h.deadlineDays, deadline: h.deadline,
      assigneeId: h.assigneeId, assigneeName: h.assigneeName, photos: h.photos,
      foundAt: now.toIso8601String(), foundById: currentUserId, foundByName: me.name,
      status: 'pending', sourceType: h.sourceType, sourceCode: h.sourceCode,
      sourceLabel: h.sourceLabel,
      history: [
        {'at': now.toIso8601String(), 'by': me.name, 'action': '派单', 'note': '派发至 ${h.assigneeName}，限期 ${h.deadlineDays} 天'},
      ],
    );
    fireHazards.add(row);
    if (cloudEnabled) await CloudApi.upsertOne('fireHazards', row.toJson());
    await _persist();
    notifyListeners();
    return row;
  }

  /// 整改提交（必须带整改后照片）→ 待复核
  Future<void> rectifyFireHazard(String id, {required List<String> photos, required String note}) async {
    final idx = fireHazards.indexWhere((h) => h.id == id);
    if (idx < 0) return;
    final p = fireHazards[idx];
    final now = DateTime.now().toIso8601String();
    final row = FireHazard(
      id: p.id, no: p.no, project: p.project, part: p.part, location: p.location,
      desc: p.desc, risk: p.risk, deadlineDays: p.deadlineDays, deadline: p.deadline,
      assigneeId: p.assigneeId, assigneeName: p.assigneeName, photos: p.photos,
      foundAt: p.foundAt, foundById: p.foundById, foundByName: p.foundByName,
      status: 'rectified', sourceType: p.sourceType, sourceCode: p.sourceCode,
      sourceLabel: p.sourceLabel,
      rectifyPhotos: photos, rectifyNote: note, rectifyAt: now,
      rectifyById: currentUserId, rectifyByName: me.name,
      reviewNote: p.reviewNote, reviewAt: p.reviewAt,
      reviewById: p.reviewById, reviewByName: p.reviewByName,
      history: [...p.history, {'at': now, 'by': me.name, 'action': '整改提交', 'note': note}],
    );
    fireHazards[idx] = row;
    if (cloudEnabled) await CloudApi.upsertOne('fireHazards', row.toJson());
    await _persist();
    notifyListeners();
  }

  /// 分公司复核：通过=闭环；驳回=退回待整改
  Future<void> reviewFireHazard(String id, {required bool pass, required String note}) async {
    final idx = fireHazards.indexWhere((h) => h.id == id);
    if (idx < 0) return;
    final p = fireHazards[idx];
    final now = DateTime.now().toIso8601String();
    final row = FireHazard(
      id: p.id, no: p.no, project: p.project, part: p.part, location: p.location,
      desc: p.desc, risk: p.risk, deadlineDays: p.deadlineDays, deadline: p.deadline,
      assigneeId: p.assigneeId, assigneeName: p.assigneeName, photos: p.photos,
      foundAt: p.foundAt, foundById: p.foundById, foundByName: p.foundByName,
      status: pass ? 'closed' : 'pending',
      sourceType: p.sourceType, sourceCode: p.sourceCode, sourceLabel: p.sourceLabel,
      rectifyPhotos: p.rectifyPhotos, rectifyNote: p.rectifyNote,
      rectifyAt: p.rectifyAt, rectifyById: p.rectifyById, rectifyByName: p.rectifyByName,
      reviewNote: note, reviewAt: now, reviewById: currentUserId, reviewByName: me.name,
      history: [...p.history, {'at': now, 'by': me.name, 'action': pass ? '复核通过' : '驳回整改', 'note': note}],
    );
    fireHazards[idx] = row;
    if (cloudEnabled) await CloudApi.upsertOne('fireHazards', row.toJson());
    await _persist();
    notifyListeners();
  }

  /// 删除隐患（仅超级管理员，墓碑同步）
  Future<void> deleteFireHazard(String id) async {
    if (!me.isSuperAdmin) return;
    fireHazards.removeWhere((h) => h.id == id);
    if (cloudEnabled) await CloudApi.remove('fireHazards', id, callerId: currentUserId);
    await _persist();
    notifyListeners();
  }

  // ============ 分公司管理 · 环保（工程项目 + 工程合同）============
  /// 新增工程项目
  Future<EnvItem> addEnvItem(EnvItem i) async {
    final now = DateTime.now();
    final row = EnvItem(
      id: i.id.isEmpty ? 'envi_${now.microsecondsSinceEpoch}' : i.id,
      project: i.project, name: i.name, category: i.category,
      owner: i.owner, budget: i.budget, startDate: i.startDate,
      deadline: i.deadline, status: i.status, progressNote: i.progressNote,
      photos: i.photos,
      updatedAt: now.toIso8601String(), updatedBy: me.name,
    );
    envItems.add(row);
    if (cloudEnabled) await CloudApi.upsertOne('envItems', row.toJson());
    await _persist(); notifyListeners();
    return row;
  }

  /// 更新工程项目（状态/进度/照片/备注）
  Future<void> updateEnvItem(EnvItem i) async {
    final idx = envItems.indexWhere((x) => x.id == i.id);
    if (idx < 0) return;
    final p = envItems[idx];
    final row = EnvItem(
      id: p.id, project: p.project, name: i.name, category: i.category,
      owner: i.owner, budget: i.budget, startDate: i.startDate,
      deadline: i.deadline, status: i.status, progressNote: i.progressNote,
      photos: i.photos,
      updatedAt: DateTime.now().toIso8601String(), updatedBy: me.name,
    );
    envItems[idx] = row;
    if (cloudEnabled) await CloudApi.upsertOne('envItems', row.toJson());
    await _persist(); notifyListeners();
  }

  /// 删除工程项目（墓碑同步）
  Future<void> deleteEnvItem(String id) async {
    envItems.removeWhere((x) => x.id == id);
    if (cloudEnabled) await CloudApi.remove('envItems', id, callerId: currentUserId);
    await _persist(); notifyListeners();
  }

  /// 新增工程合同
  Future<EnvContract> addEnvContract(EnvContract c) async {
    final now = DateTime.now();
    final row = EnvContract(
      id: c.id.isEmpty ? 'envc_${now.microsecondsSinceEpoch}' : c.id,
      project: c.project, title: c.title, partyB: c.partyB,
      amount: c.amount, startDate: c.startDate, expireDate: c.expireDate,
      status: c.status, note: c.note, pdfs: c.pdfs, pdfNames: c.pdfNames,
      updatedAt: now.toIso8601String(), updatedBy: me.name,
    );
    envContracts.add(row);
    if (cloudEnabled) await CloudApi.upsertOne('envContracts', row.toJson());
    await _persist(); notifyListeners();
    return row;
  }

  /// 更新工程合同
  Future<void> updateEnvContract(EnvContract c) async {
    final idx = envContracts.indexWhere((x) => x.id == c.id);
    if (idx < 0) return;
    final p = envContracts[idx];
    final row = EnvContract(
      id: p.id, project: p.project, title: c.title, partyB: c.partyB,
      amount: c.amount, startDate: c.startDate, expireDate: c.expireDate,
      status: c.status, note: c.note, pdfs: c.pdfs, pdfNames: c.pdfNames,
      updatedAt: DateTime.now().toIso8601String(), updatedBy: me.name,
    );
    envContracts[idx] = row;
    if (cloudEnabled) await CloudApi.upsertOne('envContracts', row.toJson());
    await _persist(); notifyListeners();
  }

  /// 删除工程合同（墓碑同步）
  Future<void> deleteEnvContract(String id) async {
    envContracts.removeWhere((x) => x.id == id);
    if (cloudEnabled) await CloudApi.remove('envContracts', id, callerId: currentUserId);
    await _persist(); notifyListeners();
  }

  String _now() => DateTime.now().toString().slice(0, 16);

  // ============ 特种作业审批（申报 → 审批 → 施工 → 完工验收）============

  /// 生成许可证编号 JHY-DBE-XKZ-GC[YYYY]字第NNN号（按年内已建单数自增）
  String _genPermitNo() {
    final y = DateTime.now().year;
    final prefix = 'JHY-DBE-XKZ-GC[$y]';
    final seq = specialOps.where((x) => x.permitNo.startsWith(prefix)).length + 1;
    return '$prefix 字第${seq.toString().padLeft(3, '0')}号';
  }

  /// 申报特种作业（提交即进入待审批，只有批准后才能施工）
  Future<SpecialOpTicket> addSpecialOp(SpecialOpTicket t) async {
    final now = DateTime.now();
    final row = SpecialOpTicket(
      id: t.id.isEmpty ? 'so_${now.microsecondsSinceEpoch}' : t.id,
      permitNo: t.permitNo.isEmpty ? _genPermitNo() : t.permitNo,
      project: t.project, opType: t.opType, opLabel: t.opLabel,
      location: t.location, desc: t.desc, contractor: t.contractor,
      contactPerson: t.contactPerson, contactPhone: t.contactPhone,
      safetyOfficer: t.safetyOfficer, startDate: t.startDate, endDate: t.endDate,
      submittedBy: t.submittedBy.isEmpty ? me.name : t.submittedBy,
      submittedAt: now.toIso8601String(),
      status: soPending, photos: t.photos,
      // 逐项必备资料照片：表单拍的照片必须带进工单，否则审批页全是「未上传资料照片」
      docPhotos: t.docPhotos,
      history: [
        {'at': now.toIso8601String(), 'by': me.name, 'action': '申报', 'note': t.contractor.isNotEmpty ? '施工单位：${t.contractor}' : ''},
      ],
    );
    specialOps.add(row);
    if (cloudEnabled) await CloudApi.upsertOne('specialOps', row.toJson());
    await _persist();
    notifyListeners();
    return row;
  }

  /// 管理员批准（只有 pending 可批准；批准后即可施工）
  /// 返回是否真正落地（云端开启时须写成功），供调用方按结果提示，杜绝"假批准"。
  Future<bool> approveSpecialOp(String id, {required String note}) async {
    final idx = specialOps.indexWhere((x) => x.id == id);
    if (idx < 0) return false;
    final p = specialOps[idx];
    if (!soCanTransition(p.status, soApproved)) return false;
    final now = DateTime.now().toIso8601String();
    final next = p.copyWith(
      status: soApproved, approvedBy: me.name, approvedAt: now,
      history: [...p.history, {'at': now, 'by': me.name, 'action': '批准', 'note': note}],
    );
    if (cloudEnabled && !(await CloudApi.upsertOne('specialOps', next.toJson()))) return false;
    specialOps[idx] = next;
    _seenOrderStatus['so:$id'] = soApproved; // 立即推进基线，避免本机把刚批的单误判成新变化
    await _persist(); notifyListeners();
    refreshPendingApprovals();
    return true;
  }

  /// 管理员驳回（附原因 + 指定不合格/缺失的资料照片项；驳回后可补充重提回到待审批）
  /// 返回是否真正落地，供调用方按结果提示。
  Future<bool> rejectSpecialOp(String id, {required String reason, List<String> rejectDocs = const []}) async {
    final idx = specialOps.indexWhere((x) => x.id == id);
    if (idx < 0) return false;
    final p = specialOps[idx];
    if (!soCanTransition(p.status, soRejected)) return false;
    final now = DateTime.now().toIso8601String();
    final fullReason = rejectDocs.isEmpty
        ? reason
        : '$reason；需补充/整改：${rejectDocs.map((k) {
            final d = opDocsOf(p.opType).firstWhere((x) => x.key == k, orElse: () => OpDoc(k, k));
            return d.label;
          }).join('、')}';
    final next = p.copyWith(
      status: soRejected, rejectReason: fullReason, rejectDocs: rejectDocs,
      approvedBy: me.name, approvedAt: now,
      history: [...p.history, {'at': now, 'by': me.name, 'action': '驳回', 'note': fullReason}],
    );
    if (cloudEnabled && !(await CloudApi.upsertOne('specialOps', next.toJson()))) return false;
    specialOps[idx] = next;
    _seenOrderStatus['so:$id'] = soRejected;
    await _persist(); notifyListeners();
    refreshPendingApprovals();
    return true;
  }

  /// 开始施工（仅已批准可发起；记录施工负责人）
  Future<void> startSpecialOp(String id, {required String leader}) async {
    final idx = specialOps.indexWhere((x) => x.id == id);
    if (idx < 0) return;
    final p = specialOps[idx];
    if (!soCanTransition(p.status, soInProgress)) return;
    final now = DateTime.now().toIso8601String();
    specialOps[idx] = p.copyWith(
      status: soInProgress, startedBy: leader.isEmpty ? me.name : leader, startedAt: now,
      history: [...p.history, {'at': now, 'by': me.name, 'action': '开始施工', 'note': leader.isNotEmpty ? '施工负责人：$leader' : ''}],
    );
    if (cloudEnabled) await CloudApi.upsertOne('specialOps', specialOps[idx].toJson());
    await _persist(); notifyListeners();
  }

  /// 确认完工（仅施工中可发起；必须带完工照片 + 验收人签字）
  Future<void> completeSpecialOp(String id, {required List<String> completionPhotos, required String note}) async {
    final idx = specialOps.indexWhere((x) => x.id == id);
    if (idx < 0) return;
    final p = specialOps[idx];
    if (!soCanTransition(p.status, soCompleted)) return;
    final now = DateTime.now().toIso8601String();
    specialOps[idx] = p.copyWith(
      status: soCompleted, completionPhotos: completionPhotos,
      completedBy: me.name, completedAt: now, completionNote: note,
      history: [...p.history, {'at': now, 'by': me.name, 'action': '完工验收', 'note': note}],
    );
    if (cloudEnabled) await CloudApi.upsertOne('specialOps', specialOps[idx].toJson());
    await _persist(); notifyListeners();
  }

  /// 保存施工中三级巡查留痕：
  ///   - 照片存 docPhotos[key]（复用现有 JSON 列，云端零改动）
  ///   - 巡查人/说明/时间追加进 history，闭环可追溯
  /// key: insp_engineering / insp_manager / insp_branch
  Future<void> saveSpecialOpInspection(
    String id, {
    required String key,
    required String label,
    required List<String> photos,
    required String by,
    required String note,
  }) async {
    final idx = specialOps.indexWhere((x) => x.id == id);
    if (idx < 0) return;
    final p = specialOps[idx];
    if (p.status != soInProgress && p.status != soCompleted) return;
    final now = DateTime.now().toIso8601String();
    final np = Map<String, List<String>>.from(p.docPhotos);
    np[key] = photos;
    specialOps[idx] = p.copyWith(
      docPhotos: np,
      history: [
        ...p.history,
        {
          'at': now,
          'by': by.trim().isEmpty ? me.name : by.trim(),
          'action': label,
          'note': '${note.trim()}（巡查照片 ${photos.length} 张）',
        },
      ],
    );
    if (cloudEnabled) await CloudApi.upsertOne('specialOps', specialOps[idx].toJson());
    await _persist(); notifyListeners();
  }

  /// 驳回后补充资料重新提交（回到待审批，清空原驳回原因与缺项）。
  /// [docPhotos] 传补充后的完整资料照片表（含原照片 + 新补照片）。
  /// 返回是否真正落地，供调用方按结果提示。
  Future<bool> resubmitSpecialOp(String id, {String note = '补充资料后重新申报', Map<String, List<String>>? docPhotos}) async {
    final idx = specialOps.indexWhere((x) => x.id == id);
    if (idx < 0) return false;
    final p = specialOps[idx];
    if (!soCanTransition(p.status, soPending)) return false;
    final now = DateTime.now().toIso8601String();
    final next = p.copyWith(
      status: soPending, rejectReason: '', rejectDocs: const [], approvedBy: '', approvedAt: '',
      docPhotos: docPhotos ?? p.docPhotos,
      history: [...p.history, {'at': now, 'by': me.name, 'action': '重新提交', 'note': note}],
    );
    if (cloudEnabled && !(await CloudApi.upsertOne('specialOps', next.toJson()))) return false;
    specialOps[idx] = next;
    _seenOrderStatus['so:$id'] = soPending;
    await _persist(); notifyListeners();
    return true;
  }

  /// 删除（仅超级管理员，墓碑同步）
  Future<void> deleteSpecialOp(String id) async {
    if (!me.isSuperAdmin) return;
    specialOps.removeWhere((x) => x.id == id);
    if (cloudEnabled) await CloudApi.remove('specialOps', id, callerId: currentUserId);
    await _persist();
    notifyListeners();
  }

  void resetDemo() {
    users = [
      AppUser(id: 'manager', name: '张振锋', password: '000000', phone: '13800000000', dept: 'manager', org: 'property', role: 'superadmin'),
      AppUser(id: 'u_wang', name: '王桂兰', password: '000000', phone: '13800000001', dept: 'kefu', org: 'property', role: 'executor'),
      AppUser(id: 'u_li', name: '李建国', password: '000000', phone: '13800000002', dept: 'gongcheng', org: 'property', role: 'executor'),
      AppUser(id: 'u_zhao', name: '赵大勇', password: '000000', phone: '13800000003', dept: 'zhiwei', org: 'property', role: 'executor'),
      AppUser(id: 'u_sun', name: '孙梅', password: '000000', phone: '13800000004', dept: 'community', org: 'community', role: 'executor', permInternal: false),
    ];
    tasks = _demoTasks();
    workOrders = _demoOrders();
    specialTickets = [];
    fireChecklist = [];
    fireHazards = [];
    specialOps = [];
    passwordResets = [];
    currentUserId = 'manager';
    _persist(); notifyListeners();
  }
}

extension _Slice on String {
  String slice(int start, [int? end]) => substring(start, end ?? length);
}

/// poll 墓碑清理：从本地对象取用于比对的主键 id（不同模型主键字段名不同）。
/// 抽成顶层纯函数便于单测；返回 '' 表示该类不参与墓碑清理。
String tombstoneIdOf(dynamic x) {
  if (x is WorkOrder || x is Task || x is SpecialOpTicket) return x.id;
  if (x is Vehicle || x is NonmotorVehicle) return x.pk;
  return '';
}

/// 按墓碑 id 列表从本地列表移除已删除记录，返回是否确实移除了记录。
/// 供 poll 即时清理（不等全量 pull）使用。
bool applyTombstones(List<dynamic> ids, List<dynamic> localList) {
  bool changed = false;
  for (final raw in ids) {
    final id = raw.toString();
    final before = localList.length;
    localList.removeWhere((x) => tombstoneIdOf(x) == id);
    if (localList.length != before) changed = true;
  }
  return changed;
}

/// 状态提醒冷却判断：距上次响铃不足 [cooldownMs] 视为冷却中（不重复响铃）。
/// 首次（lastMs=0）不冷却。抽成纯函数便于测试状态来回跳场景。
bool isStatusNotifyCooling(int lastMs, int nowMs, {int cooldownMs = 90 * 1000}) =>
    lastMs > 0 && nowMs - lastMs < cooldownMs;
