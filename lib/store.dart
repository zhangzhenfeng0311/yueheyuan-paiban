/// 全局状态管理：用户、工单、当前登录人
/// 数据持久化到本地；云端接口预留（接独立 CloudBase 环境时替换 save/load 实现）

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';
import 'models.dart';

class AppStore extends ChangeNotifier {
  List<AppUser> users = [];
  List<Task> tasks = [];
  List<WorkOrder> workOrders = [];
  String currentUserId = 'manager';
  bool loaded = false;

  static const String _kUsers = 'yhy_users_v1';
  static const String _kTasks = 'yhy_tasks_v1';
  static const String _kOrders = 'yhy_workorders_v1';
  static const String _kCur = 'yhy_cur_user_v1';

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    // 用户：内置演示账号
    final builtin = <AppUser>[
      AppUser(id: 'manager', name: '张振锋', password: '000000', phone: '13800000000', dept: 'manager', org: 'property', role: 'admin'),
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
    // v1.2 升级迁移：覆盖安装旧版时，把内置管理员统一为张振锋/最高权限/初始密码000000
    final ai = users.indexWhere((u) => u.id == 'manager');
    if (ai >= 0) {
      users[ai] = users[ai].copyWith(name: '张振锋', password: '000000', role: 'admin', approved: true, permPatrol: true, permInternal: true);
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
    currentUserId = sp.getString(_kCur) ?? 'manager';
    loaded = true;
    notifyListeners();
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

  Future<void> _persist() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kUsers, jsonEncode(users.map((u) => u.toJson()).toList()));
    await sp.setString(_kTasks, jsonEncode(tasks.map((t) => t.toJson()).toList()));
    await sp.setString(_kOrders, jsonEncode(workOrders.map((o) => o.toJson()).toList()));
    await sp.setString(_kCur, currentUserId);
    // TODO(云端): 接独立 CloudBase 环境后，在这里同步 users/tasks 到云端集合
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
  bool register({required String name, required String password, required String phone, required String org, String? dept, bool permPatrol = true, bool permInternal = true}) {
    if (users.any((u) => u.name == name.trim())) return false;
    final u = AppUser(
      id: 'u_reg_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(), password: password, phone: phone.trim(),
      dept: org == 'community' ? 'community' : (dept ?? 'kefu'),
      org: org, role: 'executor',
      permPatrol: permPatrol, permInternal: permInternal,
      approved: false,
    );
    users.add(u);
    _persist();
    notifyListeners();
    return true;
  }

  void switchUser(String id) {
    final u = userById(id);
    if (u == null || !u.approved) return; // 未审核账号不能切换到使用
    currentUserId = id; _persist(); notifyListeners();
  }

  void addTask(Task t) { tasks.insert(0, t); _persist(); notifyListeners(); }

  void submitFeedback(String id, TaskFeedback fb) {
    final i = tasks.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = tasks[i];
    tasks[i] = Task(id: t.id, title: t.title, foundDate: t.foundDate, foundTime: t.foundTime,
      building: t.building, unit: t.unit, detail: t.detail, dept: t.dept, assigneeId: t.assigneeId,
      deadline: t.deadline, reviewDate: t.reviewDate, remark: t.remark, status: stSubmitted,
      creatorId: t.creatorId, created: t.created, photoCount: t.photoCount,
      photoPaths: t.photoPaths, feedback: fb);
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
    } else {
      users.removeAt(i);
    }
    _persist(); notifyListeners();
  }

  /// 删除人员：系统管理员本人及管理员账号不可删
  bool deleteUser(String id) {
    if (!me.isAdmin || id == currentUserId) return false;
    final u = userById(id);
    if (u == null || u.isAdmin) return false;
    users.removeWhere((x) => x.id == id);
    _persist(); notifyListeners();
    return true;
  }

  /// 人员板块授权：开关两个系统的入口权限
  void setPermissions(String userId, {required bool permPatrol, required bool permInternal}) {
    if (!me.isAdmin) return;
    final i = users.indexWhere((u) => u.id == userId);
    if (i < 0) return;
    users[i] = users[i].copyWith(permPatrol: permPatrol, permInternal: permInternal);
    _persist(); notifyListeners();
  }

  /// 删除工单（巡视单）
  void deleteTask(String id) {
    if (!me.isAdmin) return;
    tasks.removeWhere((t) => t.id == id);
    _persist(); notifyListeners();
  }

  /// 删除派工单（内部）
  void deleteWorkOrder(String id) {
    if (!me.isAdmin) return;
    workOrders.removeWhere((o) => o.id == id);
    _persist(); notifyListeners();
  }

  // ---- 内部派工单操作 ----
  void addWorkOrder(WorkOrder o) { workOrders.insert(0, o); _persist(); notifyListeners(); }

  void _replaceOrder(WorkOrder o) {
    final i = workOrders.indexWhere((x) => x.id == o.id);
    if (i >= 0) { workOrders[i] = o; _persist(); notifyListeners(); }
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

  void verifyOrder(String id, {required bool pass, required String note}) {
    final o = workOrders.firstWhere((x) => x.id == id, orElse: () => workOrders.first);
    _replaceOrder(o.copyWith(status: pass ? woClosed : woAccepted, verifyTime: _now(), verifyNote: note));
  }

  String _now() => DateTime.now().toString().slice(0, 16);

  void resetDemo() {
    users = [
      AppUser(id: 'manager', name: '张振锋', password: '000000', phone: '13800000000', dept: 'manager', org: 'property', role: 'admin'),
      AppUser(id: 'u_wang', name: '王桂兰', password: '000000', phone: '13800000001', dept: 'kefu', org: 'property', role: 'executor'),
      AppUser(id: 'u_li', name: '李建国', password: '000000', phone: '13800000002', dept: 'gongcheng', org: 'property', role: 'executor'),
      AppUser(id: 'u_zhao', name: '赵大勇', password: '000000', phone: '13800000003', dept: 'zhiwei', org: 'property', role: 'executor'),
      AppUser(id: 'u_sun', name: '孙梅', password: '000000', phone: '13800000004', dept: 'community', org: 'community', role: 'executor', permInternal: false),
    ];
    tasks = _demoTasks();
    workOrders = _demoOrders();
    currentUserId = 'manager';
    _persist(); notifyListeners();
  }
}

extension _Slice on String {
  String slice(int start, [int? end]) => substring(start, end ?? length);
}
