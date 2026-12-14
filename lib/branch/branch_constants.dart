/// 分公司管理（东坝分公司 · 消防履职）常量
/// 口径照搬小程序 utils/constants.js：6 个项目 + 7 类消防动作 + 隐患字典

import '../models.dart';

class BranchProject {
  final String key;
  final String name;
  final String type;
  const BranchProject(this.key, this.name, this.type);
}

const List<BranchProject> kBranchProjects = [
  BranchProject('yueheyuan', '悦和园', '住宅'),
  BranchProject('huijingyuan', '汇景苑', '住宅'),
  BranchProject('jingheyuan', '景和园', '住宅'),
  BranchProject('yiqu', '一区', '住宅'),
  BranchProject('q235', '235 区', '住宅'),
  BranchProject('xinheyuan', '欣和园', '住宅'),
];

String branchProjectName(String key) {
  for (final p in kBranchProjects) if (p.key == key) return p.name;
  return key;
}

/// 消防检查项（小程序 FIRE_CHECK_CATEGORIES）
class FireCheckItem {
  final String code;   // A1 / B1 / ...
  final String label;
  final String freq;   // monthly / weekly / yearly / holiday / onDetect / onEvent / onContract
  final String work;   // 专业工作内容（详情展示）
  const FireCheckItem(this.code, this.label, this.freq, this.work);
}

class FireCheckCategory {
  final String key;    // facility / hazard / patrol / train / ev / contract / emergency
  final String name;
  final String icon;
  final String desc;
  final List<FireCheckItem> items;
  const FireCheckCategory(this.key, this.name, this.icon, this.desc, this.items);
}

const List<FireCheckCategory> kFireCheckCategories = [
  FireCheckCategory('facility', 'A · 消防设施设备', '🧯', '灭火器/消火栓/喷淋/报警/疏散指示 月度普查', [
    FireCheckItem('A1', '消防设施完好性普查（逐点打勾）', 'monthly', '逐点检查灭火器压力指针处于绿区、喷嘴软管无堵塞、铅封完好；消火栓箱门可正常开启、水带无霉变水枪齐全；喷淋头无遮挡、报警按钮完好、疏散指示标志常亮；当场在《消防设施巡查记录》逐点打勾签字。'),
    FireCheckItem('A2', '维保单位维保记录收签归档', 'monthly', '核对消防维保单位本月/本季维保报告，确认所列维保项目全部完成、签字盖章齐全有效，将报告归入消防档案，发现问题督促限期整改并留痕。'),
    FireCheckItem('A3', '节假日前专项隐患大排查', 'holiday', '节假日前对小区全部消防设施、疏散通道、重点部位开展专项隐患大排查，逐项登记、建立排查台账并签字确认，重大隐患即时上报。'),
  ]),
  FireCheckCategory('hazard', 'B · 内页管理', '📑', '合同台账 + 作业指导书，受控发放与更新留痕', [
    FireCheckItem('B1', '合同管理（台账清晰 · 在履行 · 到期提醒）', 'monthly', '梳理消防相关合同（维保、检测、安全评估），核对台账清晰、合同在履行期内、到期前提前提醒续签，合同原件归档可查。'),
    FireCheckItem('B2', '作业指导书管理（受控 · 版本现行 · 现场可查）', 'monthly', '确认消防作业指导书、操作规程为受控现行有效版本，现场岗位可随时查阅，发放/回收记录完整，作废版本及时回收。'),
  ]),
  FireCheckCategory('patrol', 'C · 巡查留痕', '📷', '楼宇或车库月度抽查，照片带水印', [
    FireCheckItem('C1', '楼宇或车库抽查 1 次', 'monthly', '对抽查到的楼宇或地下车库开展巡查，重点查楼道堆物、疏散通道畅通、常闭防火门闭合、消防器材在位、电动车违规停放，巡查照片带水印实时留痕。'),
    FireCheckItem('C2', '消防车通道畅通性检查', 'weekly', '检查小区消防车通道、消防救援场地无被车辆占用、无锁闭、无设置固定障碍物，地面禁停标识标线清晰完好，发现占用立即劝离。'),
    FireCheckItem('C3', '电动车进楼入户充电巡查', 'weekly', '巡查各住宅楼门厅、楼道、疏散走道，制止电动车进楼入户充电、飞线充电行为，发现即当场劝阻清理，拒不改正的开具隐患告知单。'),
    FireCheckItem('C4', '商业消防安全检查（4项逐项拍照）', 'monthly', '商业底商消防专项检查，四项逐项拍照留痕：①消防设备设施是否完好 ②安全指示灯是否完好 ③消火栓有无遮挡 ④烟道清洗记录。每项照片水印自动带检查项名称/部位/检查人/时间；任一项异常须填写说明，并提交后自动立隐患工单跟踪闭环。'),
  ]),
  FireCheckCategory('train', 'D · 培训与演练', '🎓', '年度演练 + 年度培训，留签到表与照片', [
    FireCheckItem('D1', '消防灭火演练 1 次', 'yearly', '组织本项目消防灭火演练 1 次，制定演练方案、实操灭火器与消防设施，留存演练通知、签到表、现场照片与总结评估报告。'),
    FireCheckItem('D2', '全员消防培训（新员工入职前必训）', 'yearly', '开展全员消防培训（含新员工入职前必训），培训一懂三会、灭火器与消火栓使用、疏散引导方法，留存培训签到与考核记录。'),
    FireCheckItem('D3', '逃生疏散演练（灭火与应急疏散）', 'yearly', '组织本项目灭火与应急疏散（逃生）演练 1 次，制定演练方案、明确疏散路线与集合点、引导人员有序逃生、实操灭火器，留存演练通知、签到表、现场照片与总结评估报告。'),
  ]),
  FireCheckCategory('ev', 'E · 电动车与充电', '🔌', '充电设施每周巡查，私拉电线立即立单', [
    FireCheckItem('E1', '电动车充电棚巡查（栓/器/线路）', 'weekly', '巡查电动车集中充电棚，检查灭火器/消火栓完好有效、充电线路无老化私拉、插座无过载发热、棚内无可燃杂物堆积，异常即报修。'),
    FireCheckItem('E2', '私拉电线立即立单限期整改', 'onDetect', '发现住户从户内私拉电线至公共区域充电，立即现场劝阻并开具《隐患告知单》限期整改，到期复查闭环；拒不整改的报送执法部门。'),
    FireCheckItem('E3', '电动车棚堆物清理', 'weekly', '清理电动车棚内纸板、废旧车辆等可燃杂物堆积，保持棚内整洁、通道畅通，消除火灾隐患，清理前后拍照对比留痕。'),
  ]),
  FireCheckCategory('contract', 'F · 分包责任留痕', '📝', '责任书年度签字 + 外包动火告知书', [
    FireCheckItem('F1', '年度安全管理责任书签字', 'yearly', '组织项目全员逐级签订年度消防安全管理责任书，明确各岗位消防职责，层层压实责任，签字原件归档备查。'),
    FireCheckItem('F2', '外包维保/动火安全告知书归档', 'onContract', '对进场外包维保、施工动火作业签发消防安全告知书，明确动火审批、现场监护、器材配备等要求，告知书归档可查。'),
  ]),
  FireCheckCategory('emergency', 'G · 应急与上报', '🚨', '事故 1h 内上报，全过程留痕可查', [
    FireCheckItem('G2', '火灾/重大隐患 1 小时内上报', 'onEvent', '发生火灾或判定为重大火灾隐患，1 小时内逐级上报（现场负责人 → 分公司负责人 → 社区/街道），留存上报时间、对象、内容记录与后续处置过程；填写事件详细地址与经过描述，不得迟报、漏报、瞒报。'),
  ]),
];

/// 当前该做的频次集合（与小程序 activeFreqs 一致）
Map<String, bool> fireActiveFreqs(DateTime d) {
  final dow = d.weekday; // DateTime.weekday: 1=周一 7=周日
  return {
    'monthly': true, 'yearly': true, 'onDetect': true, 'onEvent': true, 'onContract': true,
    'weekly': dow == 1 || dow == 4,
    'holiday': fireUpcomingFestivals(d).isNotEmpty,
  };
}

/// 未来 7 天内重大节假日（按小程序近似日期）
List<String> fireUpcomingFestivals(DateTime d) {
  final y = d.year;
  final today = DateTime(d.year, d.month, d.day);
  final list = [
    ('元旦', DateTime(y, 1, 1)),
    ('春节', DateTime(y, 2, 16)),
    ('清明', DateTime(y, 4, 4)),
    ('劳动节', DateTime(y, 5, 1)),
    ('端午', DateTime(y, 6, 19)),
    ('中秋', DateTime(y, 9, 25)),
    ('国庆', DateTime(y, 10, 1)),
  ];
  return list.where((x) {
    final diff = x.$2.difference(today).inDays;
    return diff >= 0 && diff <= 7;
  }).map((x) => x.$1).toList();
}

String fireFreqText(String freq) {
  switch (freq) {
    case 'monthly': return '月';
    case 'weekly': return '周';
    case 'yearly': return '年';
    case 'holiday': return '节';
    default: return '即';
  }
}

/// 消防隐患字典
const String hsPending = 'pending';
const String hsRectified = 'rectified';
const String hsClosed = 'closed';

const Map<String, String> kHazardStatusLabel = {
  hsPending: '待整改', hsRectified: '待复核', hsClosed: '已闭环',
};

const List<String> kHazardParts = [
  '消防车通道', '疏散楼梯间', '安全出口', '消火栓', '灭火器点位',
  '电动车充电棚', '地下车库', '配电室', '消防泵房', '屋顶/竖井', '其他',
];

class HazardRisk {
  final String key;
  final String label;
  final int deadline;
  const HazardRisk(this.key, this.label, this.deadline);
}

const List<HazardRisk> kHazardRisks = [
  HazardRisk('high', '重大', 3),
  HazardRisk('mid', '一般', 7),
  HazardRisk('low', '轻微', 15),
];

int hazardDeadlineDays(String risk) {
  for (final r in kHazardRisks) if (r.key == risk) return r.deadline;
  return 7;
}

String hazardRiskLabel(String risk) {
  for (final r in kHazardRisks) if (r.key == risk) return r.label;
  return '一般';
}

/// 检查项是否仍有「未闭环」隐患工单。
/// 兼容两种历史口径：完整编码 `分类_检查项`（如 patrol_C1，App 打卡派单写入）
/// 与裸编码 `C1`（小程序/历史数据），避免有关联工单却显示绿色完成态。
bool hasOpenHazardForCheck(
  List<FireHazard> hazards,
  String project,
  String catKey,
  String itemCode,
) {
  final full = '${catKey}_$itemCode';
  return hazards.any((h) =>
      h.project == project &&
      h.isOpen &&
      (h.sourceCode == full || h.sourceCode == itemCode));
}
