/// 数据模型：用户 + 工单
import 'constants.dart';

class AppUser {
  final String id;
  final String name;
  final String password;      // 试用版明文，正式版应加密存储
  final String phone;
  final String dept;          // kefu/gongcheng/zhiwei/community/manager
  final String org;           // property/community
  final String role;          // manager / executor

  AppUser({
    required this.id,
    required this.name,
    required this.password,
    required this.phone,
    required this.dept,
    required this.org,
    required this.role,
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'password': password, 'phone': phone,
        'dept': dept, 'org': org, 'role': role,
      };

  factory AppUser.fromJson(Map<String, dynamic> m) => AppUser(
        id: m['id'] ?? '',
        name: m['name'] ?? '',
        password: m['password'] ?? '',
        phone: m['phone'] ?? '',
        dept: m['dept'] ?? '',
        org: m['org'] ?? '',
        role: m['role'] ?? 'executor',
      );
}

class TaskFeedback {
  final String status;   // 已完成 / 进行中 / 未完成
  final String time;
  final String note;
  final int photoCount;
  TaskFeedback({required this.status, required this.time, required this.note, this.photoCount = 0});

  Map<String, dynamic> toJson() => {
        'status': status, 'time': time, 'note': note, 'photoCount': photoCount,
      };
  factory TaskFeedback.fromJson(Map<String, dynamic> m) => TaskFeedback(
        status: m['status'] ?? '', time: m['time'] ?? '', note: m['note'] ?? '',
        photoCount: m['photoCount'] ?? 0,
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
  final TaskFeedback? feedback;
  final Review? review;

  Task({
    required this.id, required this.title, required this.foundDate,
    required this.foundTime, required this.building, required this.unit,
    required this.detail, required this.dept, required this.assigneeId,
    required this.deadline, required this.reviewDate, required this.remark,
    required this.status, required this.creatorId, required this.created,
    this.photoCount = 0, this.feedback, this.review,
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'foundDate': foundDate, 'foundTime': foundTime,
        'building': building, 'unit': unit, 'detail': detail, 'dept': dept,
        'assigneeId': assigneeId, 'deadline': deadline, 'reviewDate': reviewDate,
        'remark': remark, 'status': status, 'creatorId': creatorId,
        'created': created, 'photoCount': photoCount,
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
        feedback: m['feedback'] != null ? TaskFeedback.fromJson(Map<String, dynamic>.from(m['feedback'])) : null,
        review: m['review'] != null ? Review.fromJson(Map<String, dynamic>.from(m['review'])) : null,
      );
}
