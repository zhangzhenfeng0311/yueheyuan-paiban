/// 数据模型：用户 + 工单
import 'constants.dart';

class AppUser {
  final String id;
  final String name;
  final String password;      // 试用版明文，正式版应加密存储
  final String phone;
  final String dept;          // kefu/gongcheng/zhiwei/community/manager
  final String org;           // property/community
  final String role;          // admin(系统管理员,最高权限) / executor
  final bool permPatrol;      // 社区物业日常巡视派单系统 使用权限
  final bool permInternal;    // 物业内部派单系统 使用权限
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
    this.approved = true,
  });

  bool get isAdmin => role == 'admin';
  bool canUse(String module) => approved && (module == modInternal ? permInternal : permPatrol);

  AppUser copyWith({String? name, String? password, String? phone, String? dept, String? org, String? role, bool? permPatrol, bool? permInternal, bool? approved}) => AppUser(
        id: id, name: name ?? this.name, password: password ?? this.password,
        phone: phone ?? this.phone, dept: dept ?? this.dept, org: org ?? this.org,
        role: role ?? this.role, permPatrol: permPatrol ?? this.permPatrol,
        permInternal: permInternal ?? this.permInternal, approved: approved ?? this.approved,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'password': password, 'phone': phone,
        'dept': dept, 'org': org, 'role': role,
        'permPatrol': permPatrol, 'permInternal': permInternal,
        'approved': approved,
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
        // 升级前已存在的用户视为已审核
        approved: m['approved'] ?? true,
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
  final List<String> photoPaths;  // 现场/完工照片（含水印）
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
    this.verifyTime = '', this.verifyNote = '',
  });

  WorkOrder copyWith({
    String? acceptTime, String? arriveTime, String? finishTime, String? result,
    String? fee, String? feeUpper, String? satisfaction, String? ownerSign,
    String? status, int? photoCount, List<String>? photoPaths, String? verifyTime, String? verifyNote,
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
        verifyTime: m['verifyTime'] ?? '', verifyNote: m['verifyNote'] ?? '',
      );
}
