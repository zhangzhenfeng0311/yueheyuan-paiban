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
  String currentUserId = 'manager';
  bool loaded = false;

  static const String _kUsers = 'yhy_users_v1';
  static const String _kTasks = 'yhy_tasks_v1';
  static const String _kCur = 'yhy_cur_user_v1';

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    // 用户：内置演示账号
    final builtin = <AppUser>[
      AppUser(id: 'manager', name: '张经理', password: '123456', phone: '13800000000', dept: 'manager', org: 'property', role: 'manager'),
      AppUser(id: 'u_wang', name: '王桂兰', password: '123456', phone: '13800000001', dept: 'kefu', org: 'property', role: 'executor'),
      AppUser(id: 'u_li', name: '李建国', password: '123456', phone: '13800000002', dept: 'gongcheng', org: 'property', role: 'executor'),
      AppUser(id: 'u_zhao', name: '赵大勇', password: '123456', phone: '13800000003', dept: 'zhiwei', org: 'property', role: 'executor'),
      AppUser(id: 'u_sun', name: '孙梅', password: '123456', phone: '13800000004', dept: 'community', org: 'community', role: 'executor'),
    ];
    final usersRaw = sp.getString(_kUsers);
    if (usersRaw != null) {
      try {
        users = (jsonDecode(usersRaw) as List).map((e) => AppUser.fromJson(e)).toList();
      } catch (_) { users = builtin; }
    } else {
      users = builtin;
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

  Future<void> _persist() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kUsers, jsonEncode(users.map((u) => u.toJson()).toList()));
    await sp.setString(_kTasks, jsonEncode(tasks.map((t) => t.toJson()).toList()));
    await sp.setString(_kCur, currentUserId);
    // TODO(云端): 接独立 CloudBase 环境后，在这里同步 users/tasks 到云端集合
  }

  AppUser get me => users.firstWhere((u) => u.id == currentUserId, orElse: () => users.first);
  bool get isManager => me.role == 'manager';
  AppUser? userById(String id) {
    for (final u in users) if (u.id == id) return u;
    return null;
  }
  String userName(String id) => userById(id)?.name ?? id;
  List<AppUser> usersOfDept(String code) => users.where((u) => u.dept == code).toList();

  // ---- 用户操作 ----
  bool register({required String name, required String password, required String phone, required String org, String? dept}) {
    if (users.any((u) => u.name == name.trim())) return false;
    final u = AppUser(
      id: 'u_reg_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(), password: password, phone: phone.trim(),
      dept: org == 'community' ? 'community' : (dept ?? 'kefu'),
      org: org, role: 'executor',
    );
    users.add(u);
    currentUserId = u.id;
    _persist();
    notifyListeners();
    return true;
  }

  void switchUser(String id) { currentUserId = id; _persist(); notifyListeners(); }

  void addTask(Task t) { tasks.insert(0, t); _persist(); notifyListeners(); }

  void submitFeedback(String id, TaskFeedback fb) {
    final i = tasks.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = tasks[i];
    tasks[i] = Task(id: t.id, title: t.title, foundDate: t.foundDate, foundTime: t.foundTime,
      building: t.building, unit: t.unit, detail: t.detail, dept: t.dept, assigneeId: t.assigneeId,
      deadline: t.deadline, reviewDate: t.reviewDate, remark: t.remark, status: stSubmitted,
      creatorId: t.creatorId, created: t.created, photoCount: t.photoCount, feedback: fb);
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
      feedback: t.feedback, review: rv);
    _persist(); notifyListeners();
  }

  void resetDemo() {
    users = [
      AppUser(id: 'manager', name: '张经理', password: '123456', phone: '13800000000', dept: 'manager', org: 'property', role: 'manager'),
      AppUser(id: 'u_wang', name: '王桂兰', password: '123456', phone: '13800000001', dept: 'kefu', org: 'property', role: 'executor'),
      AppUser(id: 'u_li', name: '李建国', password: '123456', phone: '13800000002', dept: 'gongcheng', org: 'property', role: 'executor'),
      AppUser(id: 'u_zhao', name: '赵大勇', password: '123456', phone: '13800000003', dept: 'zhiwei', org: 'property', role: 'executor'),
      AppUser(id: 'u_sun', name: '孙梅', password: '123456', phone: '13800000004', dept: 'community', org: 'community', role: 'executor'),
    ];
    tasks = _demoTasks();
    currentUserId = 'manager';
    _persist(); notifyListeners();
  }
}

extension _Slice on String {
  String slice(int start, [int? end]) => substring(start, end ?? length);
}
