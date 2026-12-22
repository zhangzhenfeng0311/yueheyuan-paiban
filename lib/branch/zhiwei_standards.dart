/// 秩维部标准作业库（依据《住宅物业服务标准》二级 · 公共秩序维护）
/// 每项固化成"作业标准卡"：干什么、按什么标准、必拍哪几张水印照片、异常怎么上报。
/// 超管派单时按项目+岗位整包下发，负责人照卡执行、水印留痕、超管验收。

class ZdStandardItem {
  final String code;      // 作业项 code
  final String name;      // 名称
  final String icon;      // emoji
  final String freq;      // daily/weekly/once 默认周期
  final String freqLabel; // 频次口径（二级标准）
  final List<String> points;   // 标准要点（干什么、按什么标准）
  final List<String> photos;   // 必拍水印照片清单
  final String exception;      // 异常如何上报

  const ZdStandardItem({
    required this.code, required this.name, required this.icon,
    required this.freq, required this.freqLabel, required this.points,
    required this.photos, required this.exception,
  });

  String get pointsText => points.map((p) => '· $p').join('\n');
  String get photosText => photos.join('、');
}

const List<ZdStandardItem> kZdStandards = [
  ZdStandardItem(
    code: 'gate', name: '出入口值守', icon: '🛡️', freq: 'daily',
    freqLabel: '主出入口 24h 值守 · 每日',
    points: [
      '主出入口 24 小时专人值守，交接班有记录、无空岗',
      '外来人员、大件物品出入登记，物品放行凭业主确认',
      '对讲、门禁、道闸设备完好，异常情况及时报修',
      '着装规范、文明用语，岗亭及周边环境整洁',
    ],
    photos: ['门岗在岗全景', '外来人员/物品登记本', '交接班记录'],
    exception: '发现无登记放行、设备损坏、脱岗等，立即水印拍照并转隐患工单。',
  ),
  ZdStandardItem(
    code: 'patrol', name: '园区巡逻', icon: '🚶', freq: 'daily',
    freqLabel: '白天 2 次、夜间 2 次 · 重点部位每班 2 次',
    points: [
      '按巡更路线与点位逐点打卡，白天不少于 2 次、夜间不少于 2 次',
      '重点部位（楼道、地库、设备房、周界）每班巡查 2 次',
      '巡查楼道堆物、疏散通道、门窗、围墙、井盖等，发现异常即登记',
      '巡更记录真实完整，不得代签、漏签',
    ],
    photos: ['巡更点位打卡照', '重点部位巡查照', '异常点位照（如有）'],
    exception: '发现堆物占道、设施破损、可疑人员，现场劝阻并水印拍照转隐患工单。',
  ),
  ZdStandardItem(
    code: 'reno', name: '装修现场巡查', icon: '🏗️', freq: 'daily',
    freqLabel: '装修期间每日巡查',
    points: [
      '核对装修户施工许可、施工人员出入证',
      '检查动火作业审批、现场监护与灭火器材配备',
      '检查围挡、垃圾清运、是否破坏承重结构/管线',
      '装修时间合规，超时施工及时劝阻',
    ],
    photos: ['装修户现场全景', '动火/围挡措施照', '违规整改前后照（如有）'],
    exception: '发现违规动火、破坏结构、超时施工，立即制止、水印拍照并转隐患工单。',
  ),
  ZdStandardItem(
    code: 'parking', name: '停车秩序', icon: '🅿️', freq: 'weekly',
    freqLabel: '每周巡查',
    points: [
      '核对车位台账，车辆有序停放、无长期占用车位',
      '消防通道、消防车登高面严禁占用，标识标线清晰',
      '检查充电桩线路、插座、邻近灭火器材完好',
      '地库照明、排水、标识完好，无堆物占道',
    ],
    photos: ['消防通道畅通照', '停车秩序照', '充电桩检查照'],
    exception: '发现占用消防通道、私拉充电线、设施损坏，水印拍照并转隐患工单。',
  ),
  ZdStandardItem(
    code: 'fire', name: '消防安全防范', icon: '🧯', freq: 'weekly',
    freqLabel: '每周巡查',
    points: [
      '清理楼道、疏散通道堆物，保持安全出口畅通',
      '检查常闭防火门闭合、疏散指示与应急照明完好',
      '劝阻电动车进楼入户、飞线充电、占用消防通道',
      '发现隐患即时劝阻、告知、登记、上报',
    ],
    photos: ['楼道/通道堆物照', '疏散通道畅通照', '劝阻整改照（如有）'],
    exception: '发现堆物、电动车入户、通道堵塞，现场清理劝阻、水印拍照并转隐患工单。',
  ),
  ZdStandardItem(
    code: 'monitor', name: '监控中心', icon: '📹', freq: 'weekly',
    freqLabel: '24h 值守 · 每周设备巡检',
    points: [
      '监控中心 24 小时值守，值班记录在册',
      '巡检监控画面、存储、回放是否正常，盲区及时上报',
      '报警/对讲联动测试，故障及时报修跟踪',
      '值班室整洁、无关人员不得进入',
    ],
    photos: ['监控屏/值守照', '设备巡检记录照', '故障报修照（如有）'],
    exception: '发现监控黑屏、存储异常、脱岗，水印拍照并转隐患工单。',
  ),
];

ZdStandardItem? zdStandardByCode(String code) {
  for (final s in kZdStandards) if (s.code == code) return s;
  return null;
}

String zdCycleLabel(String cycle) {
  switch (cycle) {
    case 'daily': return '每日';
    case 'weekly': return '每周';
    default: return '一次性';
  }
}
