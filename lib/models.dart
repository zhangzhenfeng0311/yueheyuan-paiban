/// 数据模型：用户 + 工单
import 'dart:convert';
import 'package:flutter/material.dart' show IconData;
import 'constants.dart';

class AppUser {
  final String id;
  final String name;
  final String password;      // 试用版明文，正式版应加密存储
  final String phone;
  final String dept;          // kefu/gongcheng/zhiwei/community/manager
  final String org;           // property/community
  final String role;          // superadmin(超级管理员,唯一,能看员工轨迹) / admin(系统管理员) / executor
  final bool permPatrol;      // 旧版权限位（保留兼容，逐模块权限以 perms 为准）
  final bool permInternal;    // 旧版权限位（保留兼容）
  /// 逐模块使用权限：module code → 是否可用（patrol/internal/special/vehicle/branch/specialops）
  final Map<String, bool> perms;
  /// 分公司项目授权：可访问的 6 项目 key 列表（kBranchProjects）。
  /// 空 = 未配置 = 全部 6 项目可见（升级兼容老数据）；管理员全通。
  final List<String> branchProjects;
  final bool approved;        // 新人注册需管理员审核，未通过不能使用系统

  AppUser({
    required this.id,
    required this.name,
    required this.password,
    required this.phone,
    required this.dept,
    required this.org,
    required this.role,
    this.permPatrol = true,
    this.permInternal = true,
    Map<String, bool>? perms,
    List<String>? branchProjects,
    this.approved = true,
  })  : perms = perms ?? const {},
        branchProjects = branchProjects ?? const [];

  /// 超级管理员：仅内置 manager（张振锋）一人，独有「员工工作轨迹」权限。
  bool get isSuperAdmin => role == 'superadmin';
  /// 系统管理员：普通管理员 + 超级管理员都算，享有全部管理权限。
  bool get isAdmin => role == 'admin' || role == 'superadmin';

  /// 分公司项目是否可见：管理员全通；其余严格按 branchProjects。
  /// 空列表（未配置 / 授权被清）不再全通——只给悦和园本部，防止授权丢失时越权看到 6 个项目。
  /// 要开放全部项目的，授权界面会把 6 个全部清空存空；但安全优先，空一律退回本部。
  bool canSeeBranchProject(String projectKey) {
    if (!approved) return false;
    if (isAdmin) return true;
    if (branchProjects.isEmpty) return projectKey == 'yueheyuan'; // 未配置 = 仅本部，不再全通
    return branchProjects.contains(projectKey);
  }

  /// 逐模块权限：管理员全通；其余按 perms 精确控制。
  /// 老数据没有 perms 时回退到旧的两个权限位，保证升级不丢权限。
  bool canUse(String module) {
    if (!approved) return false;
    if (isAdmin) return true;
    if (perms.containsKey(module)) return perms[module]!;
    return module == modInternal ? permInternal : permPatrol;
  }

  /// 当前账号可见的项目 key 列表（顺序按 kBranchProjects 定义）。
  /// 需要 import branch_constants.dart 才能拿到顺序；这里用固定顺序避免循环依赖。
  static const List<String> allBranchProjectKeys = [
    'yueheyuan', 'huijingyuan', 'jingheyuan', 'yiqu', 'q235', 'xinheyuan',
  ];
  List<String> visibleBranchProjectKeys() {
    if (!approved) return const [];
    if (isAdmin) return allBranchProjectKeys;
    if (branchProjects.isEmpty) return const ['yueheyuan']; // 未配置 = 仅本部
    return allBranchProjectKeys.where(branchProjects.contains).toList();
  }

  AppUser copyWith({String? name, String? password, String? phone, String? dept, String? org, String? role, bool? permPatrol, bool? permInternal, Map<String, bool>? perms, List<String>? branchProjects, bool? approved}) => AppUser(
        id: id, name: name ?? this.name, password: password ?? this.password,
        phone: phone ?? this.phone, dept: dept ?? this.dept, org: org ?? this.org,
        role: role ?? this.role, permPatrol: permPatrol ?? this.permPatrol,
        permInternal: permInternal ?? this.permInternal,
        perms: perms ?? this.perms,
        branchProjects: branchProjects ?? this.branchProjects,
        approved: approved ?? this.approved,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'password': password, 'phone': phone,
        'dept': dept, 'org': org, 'role': role,
        'permPatrol': permPatrol, 'permInternal': permInternal,
        'perms': perms, 'branchProjects': branchProjects, 'approved': approved,
      };

  factory AppUser.fromJson(Map<String, dynamic> m) => AppUser(
        id: m['id'] ?? '',
        name: m['name'] ?? '',
        password: m['password'] ?? '',
        phone: m['phone'] ?? '',
        dept: m['dept'] ?? '',
        org: m['org'] ?? '',
        // 老数据里 manager 升级为系统管理员
        role: m['role'] == 'manager' ? 'admin' : (m['role'] ?? 'executor'),
        permPatrol: m['permPatrol'] ?? true,
        permInternal: m['permInternal'] ?? true,
        perms: (m['perms'] is Map ? (m['perms'] as Map).map((k, v) => MapEntry(k.toString(), v == true)) : <String, bool>{}),
        branchProjects: (m['branchProjects'] is List ? (m['branchProjects'] as List).map((e) => e.toString()).toList() : <String>[]),
        // 升级前已存在的用户视为已审核
        approved: m['approved'] ?? true,
      );
}

/// 密码重置申请：忘记密码 → 提交新密码申请 → 管理员审批后新密码才生效
/// status: pending / approved / rejected
class PasswordResetRequest {
  final String id;
  final String userId;       // 申请人用户 id
  final String userName;     // 申请人用户名（登录名）
  final String phone;        // 登记的联系电话（身份核验用）
  final String newPassword;  // 申请的新密码
  final String reason;       // 申请说明
  final String status;
  final String appliedAt;
  final String reviewedBy;
  final String reviewedAt;
  final String reviewNote;

  PasswordResetRequest({
    required this.id,
    required this.userId,
    required this.userName,
    required this.phone,
    required this.newPassword,
    this.reason = '',
    this.status = 'pending',
    this.appliedAt = '',
    this.reviewedBy = '',
    this.reviewedAt = '',
    this.reviewNote = '',
  });

  bool get isPending => status == 'pending';

  PasswordResetRequest copyWith({String? status, String? reviewedBy, String? reviewedAt, String? reviewNote}) => PasswordResetRequest(
        id: id, userId: userId, userName: userName, phone: phone,
        newPassword: newPassword, reason: reason,
        status: status ?? this.status,
        appliedAt: appliedAt,
        reviewedBy: reviewedBy ?? this.reviewedBy,
        reviewedAt: reviewedAt ?? this.reviewedAt,
        reviewNote: reviewNote ?? this.reviewNote,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'userId': userId, 'userName': userName, 'phone': phone,
        'newPassword': newPassword, 'reason': reason, 'status': status,
        'appliedAt': appliedAt, 'reviewedBy': reviewedBy,
        'reviewedAt': reviewedAt, 'reviewNote': reviewNote,
      };

  factory PasswordResetRequest.fromJson(Map<String, dynamic> m) => PasswordResetRequest(
        id: m['id'] ?? '',
        userId: m['userId'] ?? '',
        userName: m['userName'] ?? '',
        phone: m['phone'] ?? '',
        newPassword: m['newPassword'] ?? '',
        reason: m['reason'] ?? '',
        status: m['status'] ?? 'pending',
        appliedAt: m['appliedAt'] ?? '',
        reviewedBy: m['reviewedBy'] ?? '',
        reviewedAt: m['reviewedAt'] ?? '',
        reviewNote: m['reviewNote'] ?? '',
      );
}

class TaskFeedback {
  final String status;   // 已完成 / 进行中 / 未完成
  final String time;
  final String note;
  final int photoCount;
  final List<String> photoPaths;
  TaskFeedback({required this.status, required this.time, required this.note, this.photoCount = 0, this.photoPaths = const []});

  Map<String, dynamic> toJson() => {
        'status': status, 'time': time, 'note': note, 'photoCount': photoCount,
        'photoPaths': photoPaths,
      };
  factory TaskFeedback.fromJson(Map<String, dynamic> m) => TaskFeedback(
        status: m['status'] ?? '', time: m['time'] ?? '', note: m['note'] ?? '',
        photoCount: m['photoCount'] ?? 0,
        photoPaths: (m['photoPaths'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
}

class Review {
  final String result;   // 通过 / 打回
  final String time;
  final String note;
  Review({required this.result, required this.time, required this.note});

  Map<String, dynamic> toJson() => {'result': result, 'time': time, 'note': note};
  factory Review.fromJson(Map<String, dynamic> m) => Review(
        result: m['result'] ?? '', time: m['time'] ?? '', note: m['note'] ?? '',
      );
}

class Task {
  final String id;
  final String title;         // 问题描述
  final String foundDate;
  final String foundTime;
  final String building;
  final String unit;
  final String detail;
  final String dept;          // 接单部门 code
  final String assigneeId;
  final String deadline;
  final String reviewDate;
  final String remark;
  final String status;
  final String creatorId;
  final String created;
  final int photoCount;
  final List<String> photoPaths;   // 现场照片（含水印）本地路径
  final TaskFeedback? feedback;
  final Review? review;

  Task({
    required this.id, required this.title, required this.foundDate,
    required this.foundTime, required this.building, required this.unit,
    required this.detail, required this.dept, required this.assigneeId,
    required this.deadline, required this.reviewDate, required this.remark,
    required this.status, required this.creatorId, required this.created,
    this.photoCount = 0, this.photoPaths = const [], this.feedback, this.review,
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'foundDate': foundDate, 'foundTime': foundTime,
        'building': building, 'unit': unit, 'detail': detail, 'dept': dept,
        'assigneeId': assigneeId, 'deadline': deadline, 'reviewDate': reviewDate,
        'remark': remark, 'status': status, 'creatorId': creatorId,
        'created': created, 'photoCount': photoCount, 'photoPaths': photoPaths,
        'feedback': feedback?.toJson(), 'review': review?.toJson(),
      };

  factory Task.fromJson(Map<String, dynamic> m) => Task(
        id: m['id'] ?? '',
        title: m['title'] ?? '',
        foundDate: m['foundDate'] ?? '',
        foundTime: m['foundTime'] ?? '',
        building: m['building'] ?? '',
        unit: m['unit'] ?? '',
        detail: m['detail'] ?? '',
        dept: m['dept'] ?? '',
        assigneeId: m['assigneeId'] ?? '',
        deadline: m['deadline'] ?? '',
        reviewDate: m['reviewDate'] ?? '',
        remark: m['remark'] ?? '',
        status: m['status'] ?? stActing,
        creatorId: m['creatorId'] ?? '',
        created: m['created'] ?? '',
        photoCount: m['photoCount'] ?? 0,
        photoPaths: (m['photoPaths'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        feedback: m['feedback'] != null ? TaskFeedback.fromJson(Map<String, dynamic>.from(m['feedback'])) : null,
        review: m['review'] != null ? Review.fromJson(Map<String, dynamic>.from(m['review'])) : null,
      );
}

/// 物业内部派工单（照金海燕物业东坝分公司悦和园项目纸质派工单字段）
/// 流程：客服开单 → 接单人接单 → 到现场 → 完工(费用/满意度/业主签字) → 开单人验收
class WorkOrder {
  final String id;            // 派工单号 JHY-DBF-YHY-25-xxxx
  final String serial;        // No. 0000654
  final String room;          // 房间号
  final String content;       // 报修内容
  final String creatorId;     // 开单人
  final String assigneeId;    // 接单人
  final String reportTime;    // 报修时间
  final String acceptTime;    // 接单时间
  final String arriveTime;    // 到现场时间
  final String finishTime;    // 完成时间
  final String result;        // 完成情况
  final String fee;           // 产生费用（元）
  final String feeUpper;      // 费用大写
  final String satisfaction;  // 满意度
  final String ownerSign;     // 业主签字
  final String status;
  final int photoCount;
  final List<String> photoPaths;  // 完工现场照片（含水印）
  final List<String> reportPhotoPaths;  // 下单时报修现场照（与完工照前后对比）
  final String verifyTime;    // 验收时间
  final String verifyNote;    // 验收意见

  WorkOrder({
    required this.id, required this.serial, required this.room,
    required this.content, required this.creatorId, required this.assigneeId,
    required this.reportTime, this.acceptTime = '', this.arriveTime = '',
    this.finishTime = '', this.result = '', this.fee = '', this.feeUpper = '',
    this.satisfaction = '', this.ownerSign = '',
    this.status = woPending, this.photoCount = 0,
    this.photoPaths = const [],
    this.reportPhotoPaths = const [],
    this.verifyTime = '', this.verifyNote = '',
  });

  WorkOrder copyWith({
    String? acceptTime, String? arriveTime, String? finishTime, String? result,
    String? fee, String? feeUpper, String? satisfaction, String? ownerSign,
    String? status, int? photoCount, List<String>? photoPaths, List<String>? reportPhotoPaths, String? verifyTime, String? verifyNote,
  }) => WorkOrder(
        id: id, serial: serial, room: room, content: content,
        creatorId: creatorId, assigneeId: assigneeId, reportTime: reportTime,
        acceptTime: acceptTime ?? this.acceptTime,
        arriveTime: arriveTime ?? this.arriveTime,
        finishTime: finishTime ?? this.finishTime,
        result: result ?? this.result,
        fee: fee ?? this.fee,
        feeUpper: feeUpper ?? this.feeUpper,
        satisfaction: satisfaction ?? this.satisfaction,
        ownerSign: ownerSign ?? this.ownerSign,
        status: status ?? this.status,
        photoCount: photoCount ?? this.photoCount,
        photoPaths: photoPaths ?? this.photoPaths,
        reportPhotoPaths: reportPhotoPaths ?? this.reportPhotoPaths,
        verifyTime: verifyTime ?? this.verifyTime,
        verifyNote: verifyNote ?? this.verifyNote,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'serial': serial, 'room': room, 'content': content,
        'creatorId': creatorId, 'assigneeId': assigneeId, 'reportTime': reportTime,
        'acceptTime': acceptTime, 'arriveTime': arriveTime, 'finishTime': finishTime,
        'result': result, 'fee': fee, 'feeUpper': feeUpper,
        'satisfaction': satisfaction, 'ownerSign': ownerSign,
        'status': status, 'photoCount': photoCount, 'photoPaths': photoPaths,
        'reportPhotoPaths': reportPhotoPaths,
        'verifyTime': verifyTime, 'verifyNote': verifyNote,
      };

  factory WorkOrder.fromJson(Map<String, dynamic> m) => WorkOrder(
        id: m['id'] ?? '', serial: m['serial'] ?? '', room: m['room'] ?? '',
        content: m['content'] ?? '', creatorId: m['creatorId'] ?? '',
        assigneeId: m['assigneeId'] ?? '', reportTime: m['reportTime'] ?? '',
        acceptTime: m['acceptTime'] ?? '', arriveTime: m['arriveTime'] ?? '',
        finishTime: m['finishTime'] ?? '', result: m['result'] ?? '',
        fee: m['fee'] ?? '', feeUpper: m['feeUpper'] ?? '',
        satisfaction: m['satisfaction'] ?? '', ownerSign: m['ownerSign'] ?? '',
        status: m['status'] ?? woPending, photoCount: m['photoCount'] ?? 0,
        photoPaths: (m['photoPaths'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        reportPhotoPaths: (m['reportPhotoPaths'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        verifyTime: m['verifyTime'] ?? '', verifyNote: m['verifyNote'] ?? '',
      );
}

/// 轻量专项工单：违停 / 非机动车 / 堆物 / 群租 / 违建 共用模型
/// bizType 决定类型，fields 存各类型特有字段，流程统一三步：待处置→待复查→闭环
class SpecialTicket {
  final String id;
  final String bizType;
  final String title;
  final String location;
  final String foundDate;
  final String foundTime;
  final String status;
  final Map<String, String> fields;
  final List<String> photoPaths;
  final String assigneeId;
  final String assigneeName;
  final String creatorId;
  final String created;
  final String deadline;
  final String result;
  final List<String> resultPhotos;
  final String closeTime;
  /// 多环节照片留痕：环节名 → 照片 fileID 列表（如 堆物: 现场/告知/整改/联合执法）
  final Map<String, List<String>> stagePhotos;

  SpecialTicket({
    required this.id, required this.bizType, required this.title,
    required this.location, required this.foundDate, required this.foundTime,
    this.status = stActing, this.fields = const {}, this.photoPaths = const [],
    this.assigneeId = '', this.assigneeName = '', this.creatorId = '',
    this.created = '', this.deadline = '', this.result = '',
    this.resultPhotos = const [], this.closeTime = '',
    this.stagePhotos = const {},
  });

  SpecialTicket copyWith({
    String? status, String? result, String? closeTime, String? deadline,
    String? assigneeId, String? assigneeName, List<String>? resultPhotos,
    String? location, Map<String, String>? fields,
    Map<String, List<String>>? stagePhotos,
  }) => SpecialTicket(
        id: id, bizType: bizType, title: title, location: location ?? this.location,
        foundDate: foundDate, foundTime: foundTime,
        status: status ?? this.status, fields: fields ?? this.fields, photoPaths: photoPaths,
        assigneeId: assigneeId ?? this.assigneeId,
        assigneeName: assigneeName ?? this.assigneeName,
        creatorId: creatorId, created: created, deadline: deadline ?? this.deadline,
        result: result ?? this.result, resultPhotos: resultPhotos ?? this.resultPhotos,
        closeTime: closeTime ?? this.closeTime,
        stagePhotos: stagePhotos ?? this.stagePhotos,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'bizType': bizType, 'title': title, 'location': location,
        'foundDate': foundDate, 'foundTime': foundTime, 'status': status,
        'fields': fields, 'photoPaths': photoPaths,
        'assigneeId': assigneeId, 'assigneeName': assigneeName,
        'creatorId': creatorId, 'created': created, 'deadline': deadline,
        'result': result, 'resultPhotos': resultPhotos, 'closeTime': closeTime,
        'stagePhotos': stagePhotos,
      };

  factory SpecialTicket.fromJson(Map<String, dynamic> m) => SpecialTicket(
        id: m['id'] ?? '', bizType: m['bizType'] ?? '', title: m['title'] ?? '',
        location: m['location'] ?? '', foundDate: m['foundDate'] ?? '',
        foundTime: m['foundTime'] ?? '', status: m['status'] ?? stActing,
        fields: (m['fields'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())) ?? {},
        photoPaths: (m['photoPaths'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        assigneeId: m['assigneeId'] ?? '', assigneeName: m['assigneeName'] ?? '',
        creatorId: m['creatorId'] ?? '', created: m['created'] ?? '',
        deadline: m['deadline'] ?? '', result: m['result'] ?? '',
        resultPhotos: (m['resultPhotos'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        closeTime: m['closeTime'] ?? '',
        stagePhotos: (m['stagePhotos'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), (v as List?)?.map((e) => e.toString()).toList() ?? const [])) ?? {},
      );
}

/// 装修台账·在册房号（导入自《二次装修》Excel）
/// 对齐小程序 busService.renovationLedgerList / renovationImportChunk 落库字段
class RenoLedger {
  final String id;       // 云表主键 = 规范化房号（roomNorm）
  final String room;      // 房号，如 4-1-1101
  final String roomNorm;  // 规范化唯一键（全角→半角、去空白、大写）
  final String ownerName; // 业主姓名
  final String periodRaw; // 施工期原文，如 2026.11.18-2026.12.30
  final String workStart; // 解析出的 YYYY-MM-DD
  final String workEnd;
  final int workYear;
  final String importedAt; // 导入时间戳（ISO）

  RenoLedger({
    this.id = '',
    required this.room, required this.roomNorm,
    this.ownerName = '', this.periodRaw = '',
    this.workStart = '', this.workEnd = '', this.workYear = 0,
    this.importedAt = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id.isEmpty ? roomNorm : id,
        'room': room, 'roomNorm': roomNorm, 'ownerName': ownerName,
        'periodRaw': periodRaw, 'workStart': workStart, 'workEnd': workEnd,
        'workYear': workYear, 'importedAt': importedAt,
      };

  factory RenoLedger.fromJson(Map<String, dynamic> m) => RenoLedger(
        id: m['id'] ?? '',
        room: m['room'] ?? '', roomNorm: m['roomNorm'] ?? '',
        ownerName: m['ownerName'] ?? '', periodRaw: m['periodRaw'] ?? '',
        workStart: m['workStart'] ?? '', workEnd: m['workEnd'] ?? '',
        workYear: (m['workYear'] as num?)?.toInt() ?? 0,
        importedAt: m['importedAt'] ?? '',
      );
}

/// 机动车台账（对齐小程序 cloud1 vehicles 集合）
/// 主键 id = 规范化车牌（去空格/横线/大小写统一），保证同一车牌多设备不重复。
class Vehicle {
  final String id;
  final String plateNumber; // 车牌号（原文展示）
  final String vehicleType; // 车辆分类：月租车 / 免费车 / 临时车…
  final String ownerName;   // 车主姓名
  final String phone;       // 联系电话
  final String room;        // 地址 / 房号
  final String registerDate;
  final String importedAt;

  Vehicle({
    this.id = '',
    required this.plateNumber,
    this.vehicleType = '', this.ownerName = '', this.phone = '', this.room = '',
    this.registerDate = '', this.importedAt = '',
  });

  String get pk => id.isEmpty ? vehiclePlateKey(plateNumber) : id;

  Map<String, dynamic> toJson() => {
        'id': pk,
        'plateNumber': plateNumber, 'vehicleType': vehicleType,
        'ownerName': ownerName, 'phone': phone, 'room': room,
        'registerDate': registerDate, 'importedAt': importedAt,
      };

  factory Vehicle.fromJson(Map<String, dynamic> m) => Vehicle(
        id: m['id'] ?? '',
        plateNumber: m['plateNumber'] ?? '', vehicleType: m['vehicleType'] ?? '',
        ownerName: m['ownerName'] ?? '', phone: m['phone'] ?? '', room: m['room'] ?? '',
        registerDate: m['registerDate'] ?? '', importedAt: m['importedAt'] ?? '',
      );

  Vehicle copyWith({String? plateNumber, String? vehicleType, String? ownerName, String? phone, String? room, String? registerDate}) => Vehicle(
        id: id.isEmpty ? (plateNumber ?? this.plateNumber) : id,
        plateNumber: plateNumber ?? this.plateNumber,
        vehicleType: vehicleType ?? this.vehicleType,
        ownerName: ownerName ?? this.ownerName,
        phone: phone ?? this.phone,
        room: room ?? this.room,
        registerDate: registerDate ?? this.registerDate,
        importedAt: importedAt,
      );
}

/// 车牌规范化：去所有空白/中点/连字符，转大写（用于唯一键与模糊比对）
String vehiclePlateKey(String s) => s.replaceAll(RegExp(r'[\s·•\-—_（）()]'), '').toUpperCase();

/// 非机动车台账（对齐小程序 nonmotor_vehicles 集合，独立表，不与机动车/工单混）
class NonmotorVehicle {
  final String id;
  final String vehicleType;   // 车辆类型：电动自行车 / 三轮车 / 自行车
  final String plateNumber;   // 车牌号码（如 AY7323）
  final String selfCode;      // 自编编号
  final String ownerName;     // 车主姓名
  final String phone;         // 联系电话
  final String room;          // 地址/房号
  final String photo;         // 照片（导出表文本占位，如「（见右侧照片）」）
  final String importedAt;

  NonmotorVehicle({
    this.id = '', this.vehicleType = '', this.plateNumber = '', this.selfCode = '',
    this.ownerName = '', this.phone = '', this.room = '', this.photo = '', this.importedAt = '',
  });

  /// 唯一键优先车牌，车牌空则用自编编号，两者都空用 id；统一归一化大写
  String get pk => id.isNotEmpty
      ? id
      : (plateNumber.isNotEmpty ? vehiclePlateKey(plateNumber)
          : (selfCode.trim().isNotEmpty ? 'SELF-' + vehiclePlateKey(selfCode) : ''));

  Map<String, dynamic> toJson() => {
        'id': pk, 'vehicleType': vehicleType, 'plateNumber': plateNumber,
        'selfCode': selfCode, 'ownerName': ownerName, 'phone': phone,
        'room': room, 'photo': photo, 'importedAt': importedAt,
      };

  factory NonmotorVehicle.fromJson(Map<String, dynamic> m) => NonmotorVehicle(
        id: m['id'] ?? '', vehicleType: m['vehicleType'] ?? '',
        plateNumber: m['plateNumber'] ?? '', selfCode: m['selfCode'] ?? '',
        ownerName: m['ownerName'] ?? '', phone: m['phone'] ?? '',
        room: m['room'] ?? '', photo: m['photo'] ?? '', importedAt: m['importedAt'] ?? '',
      );

  NonmotorVehicle copyWith({String? vehicleType, String? plateNumber, String? selfCode,
      String? ownerName, String? phone, String? room, String? photo}) => NonmotorVehicle(
        id: id, vehicleType: vehicleType ?? this.vehicleType,
        plateNumber: plateNumber ?? this.plateNumber, selfCode: selfCode ?? this.selfCode,
        ownerName: ownerName ?? this.ownerName, phone: phone ?? this.phone,
        room: room ?? this.room, photo: photo ?? this.photo, importedAt: importedAt,
      );
}

/// 特种作业审批申请（对齐画布 specialops-api：6 类作业 + 资料清单 + 审批状态机）
/// 流程：申报(pending) → 批准(approved)/驳回(rejected) → 施工(in_progress) → 完工验收(completed)
/// 只有「已批准」后才能开始施工；完工必须带现场完工照片 + 验收人签字。
class SpecialOpTicket {
  final String id;
  final String permitNo;      // 许可证编号，如 JHY-DBE-XKZ-GC[2026]字第001号
  final String project;       // 项目 key（悦和园/汇景苑…）
  final String opType;        // spiderman/waterproof/hotwork/confined/high_altitude/other
  final String opLabel;       // 作业类型中文名
  final String location;      // 作业地点
  final String desc;          // 作业内容说明
  final String contractor;    // 施工单位/承包商名称
  final String contactPerson; // 联系人
  final String contactPhone;  // 联系电话
  final String safetyOfficer; // 现场安全员
  final String startDate;     // 计划开始 YYYY-MM-DD
  final String endDate;       // 计划结束 YYYY-MM-DD
  final String submittedBy;   // 申报人
  final String submittedAt;   // 申报时间 ISO
  final String status;        // pending/approved/in_progress/completed/rejected
  final List<String> photos;  // 申报现场照
  /// 逐项必备资料照片：资料 key → 照片引用列表（cimg:// 或本地路径）
  final Map<String, List<String>> docPhotos;
  // 审批
  final String approvedBy;
  final String approvedAt;
  final String rejectReason;
  /// 驳回时指定的不合格/缺失资料照片项 key 列表（如 hotwork_permit），提交方据此补照
  final List<String> rejectDocs;
  // 施工
  final String startedBy;
  final String startedAt;
  // 完工验收
  final String completedBy;
  final String completedAt;
  final String completionNote;
  final List<String> completionPhotos;
  /// 流转留痕：{at, by, action, note}
  final List<Map<String, String>> history;

  SpecialOpTicket({
    this.id = '', this.permitNo = '', this.project = '', this.opType = 'other',
    this.opLabel = '', this.location = '', this.desc = '', this.contractor = '',
    this.contactPerson = '', this.contactPhone = '', this.safetyOfficer = '',
    this.startDate = '', this.endDate = '', this.submittedBy = '', this.submittedAt = '',
    this.status = 'pending', this.photos = const [], this.docPhotos = const {},
    this.approvedBy = '', this.approvedAt = '', this.rejectReason = '', this.rejectDocs = const [],
    this.startedBy = '', this.startedAt = '',
    this.completedBy = '', this.completedAt = '', this.completionNote = '',
    this.completionPhotos = const [], this.history = const [],
  });

  bool get isOpen => status == 'pending' || status == 'approved' || status == 'in_progress';

  SpecialOpTicket copyWith({
    String? project, String? opType, String? opLabel, String? location, String? desc,
    String? contractor, String? contactPerson, String? contactPhone, String? safetyOfficer,
    String? startDate, String? endDate, String? submittedBy, String? submittedAt,
    String? status, List<String>? photos, Map<String, List<String>>? docPhotos,
    String? approvedBy, String? approvedAt, String? rejectReason, List<String>? rejectDocs,
    String? startedBy, String? startedAt,
    String? completedBy, String? completedAt, String? completionNote,
    List<String>? completionPhotos, List<Map<String, String>>? history,
  }) => SpecialOpTicket(
        id: id, permitNo: permitNo, project: project ?? this.project,
        opType: opType ?? this.opType, opLabel: opLabel ?? this.opLabel,
        location: location ?? this.location, desc: desc ?? this.desc,
        contractor: contractor ?? this.contractor, contactPerson: contactPerson ?? this.contactPerson,
        contactPhone: contactPhone ?? this.contactPhone, safetyOfficer: safetyOfficer ?? this.safetyOfficer,
        startDate: startDate ?? this.startDate, endDate: endDate ?? this.endDate,
        submittedBy: submittedBy ?? this.submittedBy, submittedAt: submittedAt ?? this.submittedAt,
        status: status ?? this.status, photos: photos ?? this.photos,
        docPhotos: docPhotos ?? this.docPhotos,
        approvedBy: approvedBy ?? this.approvedBy, approvedAt: approvedAt ?? this.approvedAt,
        rejectReason: rejectReason ?? this.rejectReason,
        rejectDocs: rejectDocs ?? this.rejectDocs,
        startedBy: startedBy ?? this.startedBy, startedAt: startedAt ?? this.startedAt,
        completedBy: completedBy ?? this.completedBy, completedAt: completedAt ?? this.completedAt,
        completionNote: completionNote ?? this.completionNote,
        completionPhotos: completionPhotos ?? this.completionPhotos,
        history: history ?? this.history,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'permitNo': permitNo, 'project': project, 'opType': opType, 'opLabel': opLabel,
        'location': location, 'desc': desc, 'contractor': contractor,
        'contactPerson': contactPerson, 'contactPhone': contactPhone, 'safetyOfficer': safetyOfficer,
        'startDate': startDate, 'endDate': endDate, 'submittedBy': submittedBy, 'submittedAt': submittedAt,
        'status': status, 'photos': photos, 'docPhotos': docPhotos,
        'approvedBy': approvedBy, 'approvedAt': approvedAt, 'rejectReason': rejectReason, 'rejectDocs': rejectDocs,
        'startedBy': startedBy, 'startedAt': startedAt,
        'completedBy': completedBy, 'completedAt': completedAt, 'completionNote': completionNote,
        'completionPhotos': completionPhotos, 'history': jsonEncode(history),
      };

  factory SpecialOpTicket.fromJson(Map<String, dynamic> m) {
    List<Map<String, String>> hist = const [];
    final raw = m['history'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final dec = jsonDecode(raw);
        if (dec is List) {
          hist = dec.map((e) => e is Map ? e.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')) : <String, String>{}).toList();
        }
      } catch (_) {}
    } else if (raw is List) {
      hist = raw.map((e) => e is Map ? e.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')) : <String, String>{}).toList();
    }
    List<String> list(String k) => (m[k] as List?)?.map((e) => e.toString()).toList() ?? const [];
    Map<String, List<String>> docPhotosOf(dynamic raw) {
      Map? src;
      if (raw is Map) {
        src = raw;
      } else if (raw is String && raw.isNotEmpty) {
        try {
          final d = jsonDecode(raw);
          if (d is Map) src = d;
        } catch (_) {}
      }
      if (src == null) return const {};
      return src.map((k, v) => MapEntry(
          k.toString(), (v as List?)?.map((e) => e.toString()).toList() ?? const <String>[]));
    }
    return SpecialOpTicket(
      id: m['id'] ?? '', permitNo: m['permitNo'] ?? '', project: m['project'] ?? '',
      opType: m['opType'] ?? 'other', opLabel: m['opLabel'] ?? '',
      location: m['location'] ?? '', desc: m['desc'] ?? '',
      contractor: m['contractor'] ?? '', contactPerson: m['contactPerson'] ?? '',
      contactPhone: m['contactPhone'] ?? '', safetyOfficer: m['safetyOfficer'] ?? '',
      startDate: m['startDate'] ?? '', endDate: m['endDate'] ?? '',
      submittedBy: m['submittedBy'] ?? '', submittedAt: m['submittedAt'] ?? '',
      status: m['status'] ?? 'pending', photos: list('photos'),
      docPhotos: docPhotosOf(m['docPhotos']),
      approvedBy: m['approvedBy'] ?? '', approvedAt: m['approvedAt'] ?? '', rejectReason: m['rejectReason'] ?? '',
      rejectDocs: list('rejectDocs'),
      startedBy: m['startedBy'] ?? '', startedAt: m['startedAt'] ?? '',
      completedBy: m['completedBy'] ?? '', completedAt: m['completedAt'] ?? '',
      completionNote: m['completionNote'] ?? '', completionPhotos: list('completionPhotos'),
      history: hist,
    );
  }
}

/// 分公司消防履职打卡记录（对齐小程序 adminManage.getChecklist）
/// id = project|month|code，如 yueheyuan|2026-11|facility_A1
class FireCheckRecord {
  final String id;
  final String project;
  final String month;
  final String code;
  final bool done;
  final String doneAt;     // ISO 时间字符串
  final List<String> photos;
  final List<String> pdfs;      // PDF 附件引用：cimg://id 或本地路径
  final List<String> pdfNames;  // 与 pdfs 平行的文件名
  final String area;
  final String note;
  final bool hasIssue;
  final String issueDesc;
  final String byId;
  final String byName;

  FireCheckRecord({
    required this.id, required this.project, required this.month, required this.code,
    this.done = true, this.doneAt = '', this.photos = const [],
    this.pdfs = const [], this.pdfNames = const [],
    this.area = '',
    this.note = '', this.hasIssue = false, this.issueDesc = '',
    this.byId = '', this.byName = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'project': project, 'month': month, 'code': code,
        'done': done, 'doneAt': doneAt, 'photos': photos,
        'pdfs': pdfs, 'pdfNames': pdfNames,
        'area': area, 'note': note, 'hasIssue': hasIssue, 'issueDesc': issueDesc,
        'byId': byId, 'byName': byName,
      };

  factory FireCheckRecord.fromJson(Map<String, dynamic> m) => FireCheckRecord(
        id: m['id'] ?? '',
        project: m['project'] ?? '', month: m['month'] ?? '', code: m['code'] ?? '',
        done: m['done'] == true || m['done'] == 'true',
        doneAt: m['doneAt'] ?? '',
        photos: (m['photos'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        pdfs: (m['pdfs'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        pdfNames: (m['pdfNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        area: m['area'] ?? '', note: m['note'] ?? '',
        hasIssue: m['hasIssue'] == true || m['hasIssue'] == 'true',
        issueDesc: m['issueDesc'] ?? '',
        byId: m['byId'] ?? '', byName: m['byName'] ?? '',
      );
}

/// 消防隐患台账（对齐小程序 adminManage.listHazards）
/// 流程：pending 待整改 → rectified 待复核 → closed 已闭环（复核驳回退回 pending）
class FireHazard {
  final String id;
  final String no;             // FH-YYYYMMDD-XXX
  final String project;
  final String part;
  final String location;
  final String desc;
  final String risk;           // high / mid / low
  final int deadlineDays;
  final String deadline;       // YYYY-MM-DD
  final String assigneeId;
  final String assigneeName;
  final List<String> photos;
  final String foundAt;        // ISO
  final String foundById;
  final String foundByName;
  final String status;
  final String sourceType;     // manual / checklist
  final String sourceCode;     // 检查项 code
  final String sourceLabel;
  final List<String> rectifyPhotos;
  final String rectifyNote;
  final String rectifyAt;
  final String rectifyById;
  final String rectifyByName;
  final String reviewNote;
  final String reviewAt;
  final String reviewById;
  final String reviewByName;
  final List<Map<String, String>> history;

  FireHazard({
    this.id = '', this.no = '', this.project = '', this.part = '', this.location = '',
    this.desc = '', this.risk = 'mid', this.deadlineDays = 7, this.deadline = '',
    this.assigneeId = '', this.assigneeName = '', this.photos = const [],
    this.foundAt = '', this.foundById = '', this.foundByName = '',
    this.status = 'pending', this.sourceType = 'manual', this.sourceCode = '', this.sourceLabel = '',
    this.rectifyPhotos = const [], this.rectifyNote = '', this.rectifyAt = '',
    this.rectifyById = '', this.rectifyByName = '',
    this.reviewNote = '', this.reviewAt = '', this.reviewById = '', this.reviewByName = '',
    this.history = const [],
  });

  bool get isOpen => status != 'closed';
  bool get isOverdue {
    if (status == 'closed' || deadline.isEmpty) return false;
    final d = DateTime.tryParse(deadline);
    if (d == null) return false;
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    return d.isBefore(today);
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'no': no, 'project': project, 'part': part, 'location': location,
        'desc': desc, 'risk': risk, 'deadlineDays': deadlineDays, 'deadline': deadline,
        'assigneeId': assigneeId, 'assigneeName': assigneeName, 'photos': photos,
        'foundAt': foundAt, 'foundById': foundById, 'foundByName': foundByName,
        'status': status, 'sourceType': sourceType, 'sourceCode': sourceCode,
        'sourceLabel': sourceLabel,
        'rectifyPhotos': rectifyPhotos, 'rectifyNote': rectifyNote, 'rectifyAt': rectifyAt,
        'rectifyById': rectifyById, 'rectifyByName': rectifyByName,
        'reviewNote': reviewNote, 'reviewAt': reviewAt, 'reviewById': reviewById,
        'reviewByName': reviewByName,
        'history': jsonEncode(history),
      };

  factory FireHazard.fromJson(Map<String, dynamic> m) {
    List<Map<String, String>> hist = const [];
    final raw = m['history'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final dec = jsonDecode(raw);
        if (dec is List) {
          hist = dec.map((e) => e is Map
              ? e.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''))
              : <String, String>{}).toList();
        }
      } catch (_) {}
    } else if (raw is List) {
      hist = raw.map((e) => e is Map
          ? e.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''))
          : <String, String>{}).toList();
    }
    return FireHazard(
      id: m['id'] ?? '', no: m['no'] ?? '', project: m['project'] ?? '',
      part: m['part'] ?? '', location: m['location'] ?? '', desc: m['desc'] ?? '',
      risk: m['risk'] ?? 'mid',
      deadlineDays: (m['deadlineDays'] as num?)?.toInt() ?? 7,
      deadline: m['deadline'] ?? '',
      assigneeId: m['assigneeId'] ?? '', assigneeName: m['assigneeName'] ?? '',
      photos: (m['photos'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      foundAt: m['foundAt'] ?? '', foundById: m['foundById'] ?? '',
      foundByName: m['foundByName'] ?? '', status: m['status'] ?? 'pending',
      sourceType: m['sourceType'] ?? 'manual', sourceCode: m['sourceCode'] ?? '',
      sourceLabel: m['sourceLabel'] ?? '',
      rectifyPhotos: (m['rectifyPhotos'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      rectifyNote: m['rectifyNote'] ?? '', rectifyAt: m['rectifyAt'] ?? '',
      rectifyById: m['rectifyById'] ?? '', rectifyByName: m['rectifyByName'] ?? '',
      reviewNote: m['reviewNote'] ?? '', reviewAt: m['reviewAt'] ?? '',
      reviewById: m['reviewById'] ?? '', reviewByName: m['reviewByName'] ?? '',
      history: hist,
    );
  }
}

// ============ 分公司管理 · 环保（工程项目 + 工程合同，按项目分开）============
class EnvItem {
  final String id;
  final String project;      // 6 项目 key（kBranchProjects）
  final String name;
  final String category;     // 垃圾分类 / 绿化养护 / 噪声管理 / 水管理 / 大气 / 其他
  final String owner;         // 负责人
  final String budget;        // 预算/费用
  final String startDate;
  final String deadline;
  final String status;       // not_started / in_progress / done
  final String progressNote;
  final List<String> photos;
  final String updatedAt;
  final String updatedBy;

  EnvItem({
    this.id = '', this.project = '', this.name = '', this.category = '其他',
    this.owner = '', this.budget = '', this.startDate = '', this.deadline = '',
    this.status = 'not_started', this.progressNote = '', this.photos = const [],
    this.updatedAt = '', this.updatedBy = '',
  });

  EnvItem copyWith({String? project, String? name, String? category, String? owner, String? budget,
    String? startDate, String? deadline, String? status, String? progressNote, List<String>? photos,
    String? updatedAt, String? updatedBy, bool clearPhotos = false}) => EnvItem(
        id: id,
        project: project ?? this.project, name: name ?? this.name, category: category ?? this.category,
        owner: owner ?? this.owner, budget: budget ?? this.budget,
        startDate: startDate ?? this.startDate, deadline: deadline ?? this.deadline,
        status: status ?? this.status, progressNote: progressNote ?? this.progressNote,
        photos: clearPhotos ? const [] : (photos ?? this.photos),
        updatedAt: updatedAt ?? this.updatedAt, updatedBy: updatedBy ?? this.updatedBy,
      );

  String get statusLabel => status == 'done' ? '已完成' : (status == 'in_progress' ? '进行中' : '未开始');
  bool get isOverdue {
    if (status == 'done' || deadline.isEmpty) return false;
    final d = DateTime.tryParse(deadline);
    if (d == null) return false;
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    return d.isBefore(today);
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'project': project, 'name': name, 'category': category,
        'owner': owner, 'budget': budget, 'startDate': startDate, 'deadline': deadline,
        'status': status, 'progressNote': progressNote, 'photos': photos,
        'updatedAt': updatedAt, 'updatedBy': updatedBy,
      };

  factory EnvItem.fromJson(Map<String, dynamic> m) => EnvItem(
        id: m['id'] ?? '', project: m['project'] ?? '', name: m['name'] ?? '',
        category: m['category'] ?? '其他', owner: m['owner'] ?? '', budget: m['budget'] ?? '',
        startDate: m['startDate'] ?? '', deadline: m['deadline'] ?? '',
        status: m['status'] ?? 'not_started', progressNote: m['progressNote'] ?? '',
        photos: (m['photos'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        updatedAt: m['updatedAt'] ?? '', updatedBy: m['updatedBy'] ?? '',
      );
}

class EnvContract {
  final String id;
  final String project;      // 6 项目 key
  final String title;
  final String partyB;       // 乙方单位
  final String amount;
  final String startDate;
  final String expireDate;
  final String status;       // 履行中 / 已到期 / 待续签 / 已终止
  final String note;
  final List<String> pdfs;
  final List<String> pdfNames;
  final String updatedAt;
  final String updatedBy;

  EnvContract({
    this.id = '', this.project = '', this.title = '', this.partyB = '',
    this.amount = '', this.startDate = '', this.expireDate = '',
    this.status = '履行中', this.note = '', this.pdfs = const [], this.pdfNames = const [],
    this.updatedAt = '', this.updatedBy = '',
  });

  EnvContract copyWith({String? project, String? title, String? partyB, String? amount,
    String? startDate, String? expireDate, String? status, String? note,
    List<String>? pdfs, List<String>? pdfNames, String? updatedAt, String? updatedBy,
    bool clearPdfs = false}) => EnvContract(
        id: id,
        project: project ?? this.project, title: title ?? this.title, partyB: partyB ?? this.partyB,
        amount: amount ?? this.amount, startDate: startDate ?? this.startDate,
        expireDate: expireDate ?? this.expireDate, status: status ?? this.status, note: note ?? this.note,
        pdfs: clearPdfs ? const [] : (pdfs ?? this.pdfs), pdfNames: clearPdfs ? const [] : (pdfNames ?? this.pdfNames),
        updatedAt: updatedAt ?? this.updatedAt, updatedBy: updatedBy ?? this.updatedBy,
      );

  bool get expiringSoon {
    if (status != '履行中' || expireDate.isEmpty) return false;
    final d = DateTime.tryParse(expireDate);
    if (d == null) return false;
    final limit = DateTime.now().add(const Duration(days: 60));
    return !d.isBefore(DateTime.now().subtract(const Duration(days: 1))) && d.isBefore(limit);
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'project': project, 'title': title, 'partyB': partyB,
        'amount': amount, 'startDate': startDate, 'expireDate': expireDate,
        'status': status, 'note': note, 'pdfs': pdfs, 'pdfNames': pdfNames,
        'updatedAt': updatedAt, 'updatedBy': updatedBy,
      };

  factory EnvContract.fromJson(Map<String, dynamic> m) => EnvContract(
        id: m['id'] ?? '', project: m['project'] ?? '', title: m['title'] ?? '',
        partyB: m['partyB'] ?? '', amount: m['amount'] ?? '',
        startDate: m['startDate'] ?? '', expireDate: m['expireDate'] ?? '',
        status: m['status'] ?? '履行中', note: m['note'] ?? '',
        pdfs: (m['pdfs'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        pdfNames: (m['pdfNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        updatedAt: m['updatedAt'] ?? '', updatedBy: m['updatedBy'] ?? '',
      );
}

// ============ 综合治理台账（数据源：小程序 cloud1 → 画布/工单台账镜像 → App 环境）============
// 只读快照模型：字段对齐小程序 7 类治理工单 + 画布 gov_tickets 镜像结构。
// 照片 URL 在 govImport 时已解析存好（photoUrls），App 直接展示。
class GovTicket {
  final String id;            // 源文档 _id（主键，幂等去重）
  final String source;        // 'yueheyuanshuju' | 'zzfzzf180'
  final String biz;          // dongwu/fz/qunzufang/weiting/weijian/renovation/riwp/legacy
  final String status;       // 源 status 原文
  final String ticketNo;
  final String title;
  final String building;
  final String unit;
  final String owner;
  final String detail;
  final String deadline;
  final String assigneeName;
  final String importedAt;
  /// 照片 URL 映射：field → [url]（beforePhotos/afterPhotos/photos/...）
  /// App 本地录入时存 cimg://id；导入镜像时存 http url
  final Map<String, List<String>> photoUrls;
  /// 源记录全量快照（raw），详情页按需展开
  final Map<String, dynamic> raw;
  /// ===== App 本地录入扩展（v15.2 起，App 成为数据源）=====
  /// 数据来源标记：'app' = App 端录入；'yueheyuanshuju'/'zzfzzf180' = 网站镜像导入
  final String origin;
  /// 分类定制字段：field key → 值（车牌/住户数/违建面积…按 7 类业务不同）
  final Map<String, String> bizFields;
  /// 记录创建人 / 创建时间 / 最后修改时间（App 录入时写）
  final String createdBy;
  final String createdAt;
  final String updatedAt;

  GovTicket({
    this.id = '', this.source = '', this.biz = 'legacy', this.status = '',
    this.ticketNo = '', this.title = '', this.building = '', this.unit = '',
    this.owner = '', this.detail = '', this.deadline = '', this.assigneeName = '',
    this.importedAt = '', this.photoUrls = const {}, this.raw = const {},
    this.origin = '', this.bizFields = const {},
    this.createdBy = '', this.createdAt = '', this.updatedAt = '',
  });

  /// 按业务键取主照片 URL（beforePhotos 优先，再 afterPhotos）
  List<String> get primaryPhotoUrls {
    final b = photoUrls['beforePhotos'];
    if (b != null && b.isNotEmpty) return b;
    final a = photoUrls['afterPhotos'];
    if (a != null && a.isNotEmpty) return a;
    final p = photoUrls['photos'];
    if (p != null && p.isNotEmpty) return p;
    return const [];
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'source': source, 'biz': biz, 'status': status,
        'ticketNo': ticketNo, 'title': title, 'building': building, 'unit': unit,
        'owner': owner, 'detail': detail, 'deadline': deadline,
        'assigneeName': assigneeName, 'importedAt': importedAt,
        'photoUrls': photoUrls, 'raw': raw,
        'origin': origin, 'bizFields': bizFields,
        'createdBy': createdBy, 'createdAt': createdAt, 'updatedAt': updatedAt,
      };

  factory GovTicket.fromJson(Map<String, dynamic> m) {
    Map<String, List<String>> parsePhotoUrls(dynamic v) {
      if (v is Map) {
        return v.map((k, v2) => MapEntry(k.toString(), (v2 is List ? v2 : const []).map((e) => e.toString()).toList()));
      }
      if (v is List) return {'photos': v.map((e) => e.toString()).toList()};
      return {};
    }

    Map<String, dynamic> parseRaw(dynamic v) {
      if (v is Map) return v.map((k, v2) => MapEntry(k.toString(), v2));
      if (v is String && v.isNotEmpty) {
        try {
          final d = jsonDecode(v);
          if (d is Map) return d.map((k, v2) => MapEntry(k.toString(), v2));
        } catch (_) {}
      }
      return {};
    }

    return GovTicket(
      id: m['id']?.toString() ?? '', source: m['source']?.toString() ?? '',
      biz: m['biz']?.toString() ?? 'legacy', status: m['status']?.toString() ?? '',
      ticketNo: m['ticketNo']?.toString() ?? '', title: m['title']?.toString() ?? '',
      building: m['building']?.toString() ?? '', unit: m['unit']?.toString() ?? '',
      owner: m['owner']?.toString() ?? '', detail: m['detail']?.toString() ?? '',
      deadline: m['deadline']?.toString() ?? '',
      assigneeName: m['assigneeName']?.toString() ?? '',
      importedAt: m['importedAt']?.toString() ?? '',
      photoUrls: parsePhotoUrls(m['photoUrls']),
      raw: parseRaw(m['raw']),
      origin: m['origin']?.toString() ?? '',
      bizFields: (m['bizFields'] is Map)
          ? (m['bizFields'] as Map).map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''))
          : <String, String>{},
      createdBy: m['createdBy']?.toString() ?? '',
      createdAt: m['createdAt']?.toString() ?? '',
      updatedAt: m['updatedAt']?.toString() ?? '',
    );
  }
}

/// 综合治理分类元信息（与小程序 7 类业务对齐）
/// 完整定义见 lib/gov/gov_constants.dart

/// 秩维标准作业派单（物业二级服务标准 · 各项目秩维部执行 → 超管验收）
/// 闭环：超管派单(pending) → 负责人水印拍照提交(submitted) → 超管验收通过(passed)/打回(returned)
/// 打回后负责人重新提交（round+1）。
class ZhiweiDispatch {
  final String id;
  final String project;      // 项目 key
  final String itemKey;      // 作业项 code（gate/patrol/reno/parking/fire/monitor）
  final String itemName;     // 作业项名称
  final String assigneeId;   // 负责人 id
  final String assigneeName; // 负责人姓名
  final String creatorId;    // 派单人 id（超管）
  final String creatorName;
  final String cycle;        // daily/weekly/once
  final String deadline;     // 截止日期 YYYY-MM-DD
  final String createdAt;    // 派单时间 ISO
  final String status;       // pending/submitted/passed/returned
  final List<String> photos; // 执行水印照片
  final String note;         // 执行说明
  final bool hasIssue;       // 是否发现异常
  final String issueDesc;    // 异常描述
  final String hazardId;     // 转出的隐患单 id
  final String submittedAt;
  final String reviewAt;
  final String reviewBy;     // 验收人 id
  final String reviewNote;   // 验收意见（打回原因）
  final int round;           // 第几轮提交

  ZhiweiDispatch({
    required this.id, required this.project, required this.itemKey,
    required this.itemName, required this.assigneeId, required this.assigneeName,
    required this.creatorId, required this.creatorName, required this.cycle,
    required this.deadline, required this.createdAt, required this.status,
    this.photos = const [], this.note = '', this.hasIssue = false,
    this.issueDesc = '', this.hazardId = '', this.submittedAt = '',
    this.reviewAt = '', this.reviewBy = '', this.reviewNote = '', this.round = 1,
  });

  bool get isPending => status == zdPending;
  bool get isSubmitted => status == zdSubmitted;
  bool get isPassed => status == zdPassed;
  bool get isReturned => status == zdReturned;
  /// 待负责人处理（待执行 / 被打回）
  bool get needsAction => isPending || isReturned;
  /// 待超管验收
  bool get needsReview => isSubmitted;

  Map<String, dynamic> toJson() => {
        'id': id, 'project': project, 'itemKey': itemKey, 'itemName': itemName,
        'assigneeId': assigneeId, 'assigneeName': assigneeName,
        'creatorId': creatorId, 'creatorName': creatorName,
        'cycle': cycle, 'deadline': deadline, 'createdAt': createdAt,
        'status': status, 'photos': photos, 'note': note,
        'hasIssue': hasIssue, 'issueDesc': issueDesc, 'hazardId': hazardId,
        'submittedAt': submittedAt, 'reviewAt': reviewAt, 'reviewBy': reviewBy,
        'reviewNote': reviewNote, 'round': round,
      };

  factory ZhiweiDispatch.fromJson(Map<String, dynamic> m) => ZhiweiDispatch(
        id: m['id'] ?? '', project: m['project'] ?? '', itemKey: m['itemKey'] ?? '',
        itemName: m['itemName'] ?? '', assigneeId: m['assigneeId'] ?? '',
        assigneeName: m['assigneeName'] ?? '', creatorId: m['creatorId'] ?? '',
        creatorName: m['creatorName'] ?? '', cycle: m['cycle'] ?? 'once',
        deadline: m['deadline'] ?? '', createdAt: m['createdAt'] ?? '',
        status: m['status'] ?? zdPending,
        photos: (m['photos'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        note: m['note'] ?? '',
        hasIssue: m['hasIssue'] == true || m['hasIssue'] == 'true',
        issueDesc: m['issueDesc'] ?? '', hazardId: m['hazardId'] ?? '',
        submittedAt: m['submittedAt'] ?? '', reviewAt: m['reviewAt'] ?? '',
        reviewBy: m['reviewBy'] ?? '', reviewNote: m['reviewNote'] ?? '',
        round: m['round'] is int ? m['round'] : int.tryParse('${m['round']}') ?? 1,
      );
}
