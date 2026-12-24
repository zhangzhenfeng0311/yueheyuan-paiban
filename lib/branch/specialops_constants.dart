/// 特种作业审批常量
///
/// 资料清单以公司施工许可证样本为基础，按现行国家/行业标准逐项标注出处，
/// 并补齐国标明确要求、原清单缺失的关键留痕项（作业票/气体检测/监护/气象条件）。
///
/// 适用口径（2026-11 核准/更新，避免拿错标准）：
/// - 《安全生产法》(2021修正) 第30/43/49条 —— 物业企业直接适用（持证、危险作业专人管理、发包签安全协议）
/// - 《消防法》第21条 + 消防〔2025〕20号《人员密集场所加强动火作业安全管理通告》—— 动火审批/公告/监护
/// - GB 23525《座板式单人吊具悬吊作业安全技术规范》—— 蜘蛛人直接适用（2009版现行；2025版2027-01-01实施）
/// - GB 46768-2025《有限空间作业安全技术规范》—— 强制性国标，2025-10-31发布、2026-05-01实施（现已生效）；
///   适用于工贸/建设/市政等全行业（危化/化工/医药/船舶除外），物业化粪池/污水井直接适用 → 有限空间第一依据
/// - 应急管理部令第13号《工贸企业有限空间作业安全规定》(2024-01-01施行) —— 仅工贸规章，物业配套参照（GB 46768-2025 优先）
/// - GB 30871-2022《危险化学品企业特殊作业安全规范》—— 危化/化工企业标准，物业不直接适用，仅作作业票/气体检测做法参照
///
/// 流程：申报 → 待审批 → (批准/驳回) → 已批准 → 施工中 → 已完工验收
///       驳回 → 可重新提交（pending）。只有「已批准」后才能开始施工。

/// 作业类型（对齐 specialops-api OP_TYPES）
class OpType {
  final String key;
  final String label;
  final String icon;
  final int color;
  const OpType(this.key, this.label, this.icon, this.color);
}

const List<OpType> kOpTypes = [
  OpType('spiderman', '蜘蛛人高空作业（座板式吊绳悬吊）', '🕷️', 0xFFE74C3C),
  OpType('waterproof', '外墙防水维修（含动火热熔）', '🔥', 0xFFE67E22),
  OpType('hotwork', '动火作业', '🔥', 0xFFC0392B),
  OpType('confined', '有限空间作业', '⚠️', 0xFF8E44AD),
  OpType('high_altitude', '高处作业（非吊绳）', '⛰️', 0xFF2980B9),
  OpType('other', '其他特种作业', '📋', 0xFF7F8C8D),
];

OpType? opTypeOf(String key) {
  for (final t in kOpTypes) {
    if (t.key == key) return t;
  }
  return null;
}

String opTypeLabel(String key) => opTypeOf(key)?.label ?? '未分类';
int opTypeColor(String key) => opTypeOf(key)?.color ?? 0xFF666666;
String opTypeIcon(String key) => opTypeOf(key)?.icon ?? '📋';

/// 执行依据清单（申报页/详情页展示，让审批有据可查）
class ExecStandard {
  final String name;
  final String code;
  final String scope; // 适用性说明：直接适用 / 参照
  const ExecStandard(this.name, this.code, this.scope);
}

const List<ExecStandard> kExecStandards = [
  ExecStandard('中华人民共和国安全生产法（2021修正）', '第30、43、49条',
      '直接适用：特种作业持证上岗、危险作业专人现场管理、发包必须签安全生产管理协议'),
  ExecStandard('中华人民共和国消防法', '第21条',
      '直接适用：动火作业须事先办理审批手续、落实消防安全措施'),
  ExecStandard('关于人员密集场所加强动火作业安全管理的通告', '消防〔2025〕20号',
      '动火参照：内部审批公告、持证上岗、清除可燃物、配灭火器材、现场监护'),
  ExecStandard('座板式单人吊具悬吊作业安全技术规范', 'GB 23525（2009现行 / 2025版2027-01-01实施）',
      '直接适用：蜘蛛人企业资质、人员体检、安全绳/自锁器、风力>4级或气温>35℃停工'),
  ExecStandard('有限空间作业安全技术规范', 'GB 46768-2025（强制性国标，2026-05-01实施）',
      '直接适用：物业化粪池/污水井等有限空间——作业审批、先通风再检测后作业、全程监护、进入确认、完工验收闭环'),
  ExecStandard('危险化学品企业特殊作业安全规范', 'GB 30871-2022',
      '仅作参照（危化企业标准，物业不直接适用）：作业票、气体分析、监护的做法'),
];

/// 各作业类型的现场合规要点（审批时提示，国标硬要求）
const Map<String, List<String>> kOpCompliance = {
  'spiderman': [
    '企业须具备座板式吊具悬吊作业资质，作业人员经培训持证（GB 23525）',
    '作业前体检合格，无高处作业禁忌症（GB 23525）',
    '风力>4级、气温>35℃或黄色及以上预警，停止悬吊作业（GB 23525）',
    '设地面警戒区和专人监护，安全绳/自锁器逐项检查（GB 23525）',
  ],
  'waterproof': [
    '热熔防水属动火，须办动火审批并清理周边可燃物（消防法第21条）',
    '动火人员持焊接与热切割特种作业操作证（安全生产法第30条）',
    '现场配灭火器材、设专人监护（消防〔2025〕20号）',
  ],
  'hotwork': [
    '动火前办理审批并在作业现场公告（消防法第21条、消防〔2025〕20号）',
    '焊割人员持证上岗，人证相符（安全生产法第30条）',
    '清除可燃物、配灭火器材、专人全程监护（安全生产法第43条）',
  ],
  'confined': [
    '作业前须风险评估、作业审批、安全交底；严禁远程或事后补批作业票（GB 46768-2025 第5章）',
    '先通风、再检测、后作业：O₂ 19.5%~23.5%、可燃气≤10%LEL、H₂S≤10mg/m³、CO≤30mg/m³（第5.8/5.9条）',
    '检测不合格须机械通风后再次检测，合格方可进入（第5.10/5.11条）',
    '全程监护，监护人不得离岗或进入；每15分钟记录气体，中断30分钟以上重新检测（第6章）',
    '佩戴安全帽、全身式安全带+安全绳，配逃生呼吸器；金属空间照明≤24V（第5.12条）',
    '作业后人员撤离、工具清场、完工验收归档（第7章）',
    '发包作业须签安全生产管理协议（安全生产法第49条）',
  ],
  'high_altitude': [
    '高处作业人员持特种作业操作证（安全生产法第30条）',
    '吊篮/脚手架验收合格后方可作业，安全带高挂低用',
    '恶劣天气停止作业，设专人现场管理（安全生产法第43条）',
  ],
  'other': [
    '对应特种作业人员持证上岗（安全生产法第30条）',
    '危险作业安排专人现场安全管理（安全生产法第43条）',
    '发包须签安全生产管理协议（安全生产法第49条）',
  ],
};

/// 各作业类型必备资料清单
/// key → 名称 / 是否必填 / 依据条款（basis）
class OpDoc {
  final String key;
  final String label;
  final bool required;
  final String icon;
  /// 依据条款（国家/行业标准出处）
  final String basis;
  const OpDoc(this.key, this.label, {this.required = true, this.icon = '📄', this.basis = '安全生产法第49条'});
}

final Map<String, List<OpDoc>> kOpDocSchemas = {
  'spiderman': [
    OpDoc('biz_license', '企业营业执照', icon: '📄', basis: '安全生产法第49条（核验承包方资质）'),
    OpDoc('worker_certs', '吊绳操作证/高处作业证', icon: '🆔', basis: '安全生产法第30条（特种作业持证上岗）'),
    OpDoc('equipment_docs', '吊绳/座板/安全绳检测报告', icon: '🔍', basis: 'GB 23525（悬吊装备检查）'),
    OpDoc('safety_plan', '专项施工方案', icon: '📋', basis: '安全生产法第43条（安全措施落实）'),
    OpDoc('emergency_plan', '应急预案', icon: '🚨', basis: '安全生产法第81条（应急预案）'),
    OpDoc('health_reports', '人员体检报告', icon: '💊', basis: 'GB 23525（无高处作业禁忌症）'),
    OpDoc('weather_check', '作业气象条件确认（风力≤4级/气温≤35℃/无预警）', icon: '🌤️', basis: 'GB 23525 9.3（恶劣天气停工）【国标补项】'),
    OpDoc('guardian', '地面警戒区与专人监护照片', icon: '🦺', basis: 'GB 23525 + 安全生产法第43条【国标补项】'),
    OpDoc('qiaaan_report', '企安安报备截图', icon: '📱', basis: '公司安全管理要求（作业前在「企安安」完成报备并截图留痕）'),
    OpDoc('safety_agreement', '安全管理协议书', icon: '📝', basis: '安全生产法第49条（发包签协议）'),
    OpDoc('env_agreement', '环保管理协议书', required: false, icon: '🌿', basis: '公司环保管理要求（选填）'),
  ],
  'waterproof': [
    OpDoc('biz_license', '企业营业执照', icon: '📄', basis: '安全生产法第49条'),
    OpDoc('qual_cert', '防水防腐保温工程专业承包资质', icon: '🏗️', basis: '安全生产法第49条（不得发包给无资质单位）'),
    OpDoc('safety_license', '安全生产许可证', icon: '🛡️', basis: '安全生产许可证条例'),
    OpDoc('worker_certs', '特种作业人员操作证', icon: '🆔', basis: '安全生产法第30条'),
    OpDoc('safety_plan', '防水维修专项施工方案', icon: '📋', basis: '安全生产法第43条'),
    OpDoc('emergency_plan', '应急预案', icon: '🚨', basis: '安全生产法第81条'),
    OpDoc('health_reports', '人员体检报告', icon: '💊', basis: '高处作业健康管理要求'),
    OpDoc('hotwork_permit', '动火作业许可证（热熔施工必需）', icon: '🔥', basis: '消防法第21条（动火审批）'),
    OpDoc('fire_watch', '现场监护与灭火器材配置照片', icon: '🧯', basis: '消防〔2025〕20号第四条【国标补项】'),
    OpDoc('qiaaan_report', '企安安报备截图', icon: '📱', basis: '公司安全管理要求（作业前在「企安安」完成报备并截图留痕）'),
    OpDoc('safety_agreement', '安全管理协议书', icon: '📝', basis: '安全生产法第49条'),
    OpDoc('env_agreement', '环保管理协议书', required: false, icon: '🌿', basis: '公司环保管理要求（选填）'),
  ],
  'hotwork': [
    OpDoc('biz_license', '企业营业执照', icon: '📄', basis: '安全生产法第49条'),
    OpDoc('safety_license', '安全生产许可证', icon: '🛡️', basis: '安全生产许可证条例'),
    OpDoc('worker_certs', '动火证/焊工操作证', icon: '🆔', basis: '安全生产法第30条（焊接与热切割持证）'),
    OpDoc('hotwork_permit', '动火作业许可证（现场审批）', icon: '🔥', basis: '消防法第21条 + 消防〔2025〕20号'),
    OpDoc('safety_plan', '动火专项施工方案', icon: '📋', basis: '安全生产法第43条'),
    OpDoc('emergency_plan', '消防应急预案', icon: '🚨', basis: '安全生产法第81条'),
    OpDoc('fire_watch', '现场监护与灭火器材配置照片', icon: '🧯', basis: '消防〔2025〕20号第四条 + 安全生产法第43条【国标补项】'),
    OpDoc('health_reports', '人员体检报告', required: false, icon: '💊', basis: '高处/高温作业健康管理（选填）'),
    OpDoc('qiaaan_report', '企安安报备截图', icon: '📱', basis: '公司安全管理要求（作业前在「企安安」完成报备并截图留痕）'),
    OpDoc('safety_agreement', '安全管理协议书', icon: '📝', basis: '安全生产法第49条'),
    OpDoc('env_agreement', '环保管理协议书', required: false, icon: '🌿', basis: '公司环保管理要求（选填）'),
  ],
  'confined': [
    OpDoc('biz_license', '企业营业执照', icon: '📄', basis: '安全生产法第49条'),
    OpDoc('qual_cert', '专业承包资质', icon: '🏗️', basis: '安全生产法第49条'),
    OpDoc('safety_license', '安全生产许可证', icon: '🛡️', basis: '安全生产许可证条例'),
    OpDoc('worker_certs', '有限空间作业培训合格证', icon: '🆔', basis: 'GB 46768-2025（年度培训考核合格上岗）'),
    OpDoc('work_permit', '有限空间作业审批表（现场审批、禁止事后补批）', icon: '📝', basis: 'GB 46768-2025 第5章 + 附录C【国标补项】'),
    OpDoc('gas_test', '初始+再次气体检测记录表（先通风再检测后作业）', icon: '🧪', basis: 'GB 46768-2025 第5.8/5.9/5.11条 + 附录E'),
    OpDoc('safety_plan', '有限空间作业方案+风险评估', icon: '📋', basis: 'GB 46768-2025 第5章 + 安全生产法第43条'),
    OpDoc('guardian', '全程监护+救援装备+全身式安全带照片', icon: '🦺', basis: 'GB 46768-2025 第5.12/6章【国标补项】'),
    OpDoc('emergency_plan', '专项应急预案+救援器材', icon: '🚨', basis: 'GB 46768-2025 第4章 + 安全生产法第81条'),
    OpDoc('health_reports', '人员体检报告（无高血压/心脏病）', icon: '💊', basis: '有限空间作业健康要求'),
    OpDoc('qiaaan_report', '企安安报备截图', icon: '📱', basis: '公司安全管理要求（作业前在「企安安」完成报备并截图留痕）'),
    OpDoc('safety_agreement', '安全管理协议书（发包作业）', icon: '📝', basis: 'GB 46768-2025 发包作业管理 + 安全生产法第49条'),
    OpDoc('env_agreement', '环保管理协议书', required: false, icon: '🌿', basis: '公司环保管理要求（选填）'),
  ],
  'high_altitude': [
    OpDoc('biz_license', '企业营业执照', icon: '📄', basis: '安全生产法第49条'),
    OpDoc('qual_cert', '高处作业相关资质', icon: '🏗️', basis: '安全生产法第49条'),
    OpDoc('safety_license', '安全生产许可证', icon: '🛡️', basis: '安全生产许可证条例'),
    OpDoc('worker_certs', '高处作业操作证', icon: '🆔', basis: '安全生产法第30条'),
    OpDoc('equipment_docs', '吊篮/脚手架验收合格证明', icon: '🔍', basis: '安全生产法第43条（安全措施落实）'),
    OpDoc('weather_check', '作业气象条件确认（恶劣天气停工）', icon: '🌤️', basis: '高处作业安全规范【国标补项】'),
    OpDoc('safety_plan', '专项施工方案', icon: '📋', basis: '安全生产法第43条'),
    OpDoc('emergency_plan', '应急预案', icon: '🚨', basis: '安全生产法第81条'),
    OpDoc('health_reports', '人员体检报告', icon: '💊', basis: '高处作业健康管理要求'),
    OpDoc('guardian', '专人现场管理/警戒照片', icon: '🦺', basis: '安全生产法第43条【国标补项】'),
    OpDoc('qiaaan_report', '企安安报备截图', icon: '📱', basis: '公司安全管理要求（作业前在「企安安」完成报备并截图留痕）'),
    OpDoc('safety_agreement', '安全管理协议书', icon: '📝', basis: '安全生产法第49条'),
    OpDoc('env_agreement', '环保管理协议书', required: false, icon: '🌿', basis: '公司环保管理要求（选填）'),
  ],
  'other': [
    OpDoc('biz_license', '企业营业执照', icon: '📄', basis: '安全生产法第49条'),
    OpDoc('qual_cert', '对应特种作业资质', icon: '🏗️', basis: '安全生产法第49条'),
    OpDoc('safety_license', '安全生产许可证', icon: '🛡️', basis: '安全生产许可证条例'),
    OpDoc('worker_certs', '特种作业人员操作证', icon: '🆔', basis: '安全生产法第30条'),
    OpDoc('safety_plan', '专项施工方案+安全措施', icon: '📋', basis: '安全生产法第43条'),
    OpDoc('emergency_plan', '应急预案', icon: '🚨', basis: '安全生产法第81条'),
    OpDoc('guardian', '专人现场管理照片', icon: '🦺', basis: '安全生产法第43条【国标补项】'),
    OpDoc('health_reports', '人员体检报告', required: false, icon: '💊', basis: '特殊作业健康管理（选填）'),
    OpDoc('qiaaan_report', '企安安报备截图', icon: '📱', basis: '公司安全管理要求（作业前在「企安安」完成报备并截图留痕）'),
    OpDoc('safety_agreement', '安全管理协议书', icon: '📝', basis: '安全生产法第49条'),
    OpDoc('env_agreement', '环保管理协议书', required: false, icon: '🌿', basis: '公司环保管理要求（选填）'),
  ],
};

List<OpDoc> opDocsOf(String opType) => kOpDocSchemas[opType] ?? kOpDocSchemas['other']!;

// ============ 状态机（对齐 specialops-api STATUSES）============
const String soPending = 'pending';       // 待审批
const String soApproved = 'approved';      // 已批准（可施工）
const String soInProgress = 'in_progress'; // 施工中
const String soCompleted = 'completed';    // 已完工验收
const String soRejected = 'rejected';      // 已驳回

const Map<String, String> kSoStatusLabel = {
  soPending: '待审批', soApproved: '已批准', soInProgress: '施工中',
  soCompleted: '已完工', soRejected: '已驳回',
};

int soStatusColor(String s) {
  switch (s) {
    case soPending: return 0xFFE8912C;
    case soApproved: return 0xFF1FB573;
    case soInProgress: return 0xFF5AA9F0;
    case soCompleted: return 0xFF6EE0AC;
    case soRejected: return 0xFFE85C5C;
    default: return 0xFF95A5A6;
  }
}

/// 合法状态流转（对齐 specialops-api validTransitions）
Map<String, List<String>> get _soTransitions => {
      soPending: [soApproved, soRejected],
      soApproved: [soInProgress],
      soInProgress: [soCompleted],
      soCompleted: [],
      soRejected: [soPending],
    };

bool soCanTransition(String from, String to) =>
    (_soTransitions[from] ?? []).contains(to);
