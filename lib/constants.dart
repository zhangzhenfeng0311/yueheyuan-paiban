/// 全局常量：部门、角色、楼栋、状态
/// 口径与现有小程序 constants.js 保持一致

// ============ 部门 ============
class Dept {
  final String code;
  final String label;
  const Dept(this.code, this.label);
}

const List<Dept> kDepts = [
  Dept('kefu', '客服部'),
  Dept('gongcheng', '工程部'),
  Dept('zhiwei', '秩维部'),
];
const List<Dept> kOrgTypes = [
  Dept('community', '社区居委会'),
  Dept('property', '物业公司'),
];

String deptLabel(String code) {
  for (final d in kDepts) if (d.code == code) return d.label;
  if (code == 'community') return '社区居委会';
  if (code == 'manager') return '超级管理员';
  return code.isEmpty ? '未设置' : code;
}

// ============ 楼栋 ============
const List<String> kBuildings = [
  '3号楼', '4号楼', '5号楼', '6号楼', '7号楼',
  '8号楼', '9号楼', '10号楼', '11号楼', '13号楼',
];

/// 4号楼 3 个单元，其余都是 1、2 单元（另加"不属单元"）
List<String> unitsOf(String building) {
  final base = building == '4号楼'
      ? ['1单元', '2单元', '3单元']
      : ['1单元', '2单元'];
  return [...base, '不属单元'];
}

// ============ 工单状态 ============
const String stActing = 'acting';      // 待执行 / 整改中
const String stSubmitted = 'submitted';// 待复查
const String stClosed = 'closed';      // 已闭环
const String stRejected = 'rejected';  // 被打回

class StatusMeta {
  final String label;
  final int color;
  const StatusMeta(this.label, this.color);
}

const Map<String, StatusMeta> kStatus = {
  stActing: StatusMeta('待执行', 0xFFE8912C),
  stSubmitted: StatusMeta('待复查', 0xFF8F6CF2),
  stClosed: StatusMeta('已闭环', 0xFF1FB573),
  stRejected: StatusMeta('整改中', 0xFFE34B4B),
};

// ============ 两大模块 ============
/// 入口模块：patrol=社区物业日常巡视派单，internal=物业内部派单（客服→工程/秩维修缮单）
const String modPatrol = 'patrol';
const String modInternal = 'internal';
const String modSpecial = 'special';   // 轻量专项治理台账（复用巡视派单权限）
const String modVehicle = 'vehicle';   // 车辆查询（机动车台账 + 非机动车存放，复用巡视派单权限）
const String modBranch = 'branch';     // 分公司管理（安全管理：消防履职+隐患闭环 / 环保管理：工程项目+合同）
const String modSpecialOps = 'specialops'; // 特种作业审批（各项目申报 → 管理员批复 → 施工 → 完工验收）
const String modGov = 'gov';           // 综合治理台账（从画布/工单台账两个网站拉镜像，超管专属）

class ModuleMeta {
  final String code;
  final String title;
  final String desc;
  final int color;
  final String icon; // 用于入口卡展示 emoji，避免依赖图标字体差异
  const ModuleMeta(this.code, this.title, this.desc, this.color, this.icon);
}

const List<ModuleMeta> kModules = [
  ModuleMeta(modPatrol, '社区物业日常巡视派单系统', '巡视发现问题 → 派单 → 执行 → 复查销项', 0xFFD4302B, '🔍'),
  ModuleMeta(modInternal, '物业内部派单系统', '客服开派工单 → 接单 → 到场 → 完工 → 验收', 0xFF3D8BF2, '🔧'),
];

/// 全平台七个可独立授权的模块（注册勾选 / 管理员授权 / 入口卡共用同一份口径）
const List<ModuleMeta> kPermModules = [
  ModuleMeta(modPatrol,     '巡视派单',   '社区物业日常巡视派单',        0xFFD4302B, '🔍'),
  ModuleMeta(modInternal,   '内部派单',   '客服→工程/秩维修缮单',        0xFF3D8BF2, '🔧'),
  ModuleMeta(modSpecial,    '专项治理台账','违停/非机动车/堆物/群租/违建/装修', 0xFF1FB573, '📋'),
  ModuleMeta(modVehicle,    '车辆管理',   '机动车/非机动车台账',          0xFF3D8BF2, '🚗'),
  ModuleMeta(modBranch,     '分公司管理', '安全管理 + 环保管理',          0xFFE85C5C, '🔥'),
  ModuleMeta(modSpecialOps, '特种作业审批','各项目申报→批复→施工→验收',   0xFF8E44AD, '🦺'),
  ModuleMeta(modGov,        '综合治理台账','对接画布+工单台账两网站',    0xFFC0392B, '🏛️'),
];

// ============ 内部派工单状态 ============
const String woPending = 'wo_pending';     // 待接单
const String woAccepted = 'wo_accepted';   // 已接单（处理中）
const String woArrived = 'wo_arrived';     // 已到场
const String woDone = 'wo_done';           // 已完工待验收
const String woClosed = 'wo_closed';       // 已验收闭环

const Map<String, StatusMeta> kWoStatus = {
  woPending: StatusMeta('待接单', 0xFFE8912C),
  woAccepted: StatusMeta('处理中', 0xFF5AA9F0),
  woArrived: StatusMeta('已到场', 0xFF8F6CF2),
  woDone: StatusMeta('待验收', 0xFFF0AA2C),
  woClosed: StatusMeta('已验收', 0xFF1FB573),
};

/// 满意度选项（派工单原件口径）
const List<String> kSatisfaction = ['非常满意', '满意', '一般', '不满意'];

// ============ 轻量专项工单（字段口径 100% 对照小程序 ticket-create / ticket-detail）============
/// 字段类型：小程序里的 picker(单选弹窗) / 标签多选 / 日期时间 / 楼栋单元联动 / 自动填充 / textarea
enum SpecFieldType {
  text,       // 单行输入
  textarea,   // 多行输入
  number,     // 数字输入
  picker,     // 单选弹窗（options）
  chips,      // 标签多选（options，逗号拼接）
  date,       // 日期
  time,       // 时间
  buildingUnit, // 楼号+单元联动 + 房号/具体位置输入 → 拼进 location
  auto,       // 自动填充（当前制单人，只读）
  readonly,   // 只读展示
}

class SpecField {
  final String key;      // 存进 SpecialTicket.fields 的键
  final String label;    // 表单标签（含 required 标记）
  final bool required;
  final String hint;
  final SpecFieldType type;
  final List<String> options; // picker / chips 的选项
  final String tip;      // 输入框下方提示（🔒 说明）
  const SpecField(
    this.key, this.label, {
    this.required = false, this.hint = '',
    this.type = SpecFieldType.text, this.options = const [], this.tip = '',
  });
}

/// 建单页的一张卡片（小程序 card 分组）
class SpecCard {
  final String title;
  final String sub;      // 卡片标题后缀，如（登记时拍）
  final List<SpecField> fields;
  final bool photo;      // 是否有照片区
  final int photoMax;
  final String photoRule; // 照片上方 🔒 提示
  const SpecCard(this.title, this.fields, {
    this.sub = '', this.photo = false, this.photoMax = 6, this.photoRule = '',
  });
}

/// 详情页的"照片留痕"环节区（对照小程序 photo-field 多环节拍法）
class SpecStage {
  final String key;   // 存进 SpecialTicket.stagePhotos 的键（如 before/inform/after/enforce）
  final String label; // ① 现场照片（登记时拍）
  final String hint;  // 环节说明
  final bool fromCreate; // 登记环节照片在"建单页"拍（before），其余在详情页拍
  const SpecStage(this.key, this.label, this.hint, {this.fromCreate = false});
}

/// 详情页处置区（小程序里处置字段全部移至详情页补录）
class SpecDispose {
  final String title;
  final String rule;                       // 🔒 提示
  final List<String> actions;              // 处置方式单选
  final List<String> rectify;              // 整改状态单选
  final String closedValue;                // 整改状态=该值即闭环
  final bool hasReviewDate;                // 是否有复查日期
  final bool hasReviewResult;              // 是否有复查结果输入
  final String? reporter;                  // 额外上报开关（群租：上报平安办）
  final String? confirm;                   // 额外确认开关（群租：治理完毕确认）
  final String? storeLabel;                // 存放位置卡片标签（非机动车：清理后·存放位置）
  final List<String> storeOptions;         // 存放位置下拉选项
  final String storeRule;                  // 存放位置卡片 🔒 提示
  final String storeDonePrefix;            // 已写明后的绿色确认条前缀，如「该车辆已清理并存放到 」
  final String copyLabel;                  // 复制认领信息按钮文字（空则不显示）
  const SpecDispose(this.title, this.rule, this.actions, this.rectify, this.closedValue, {
    this.hasReviewDate = false, this.hasReviewResult = false, this.reporter, this.confirm,
    this.storeLabel, this.storeOptions = const [], this.storeRule = '',
    this.storeDonePrefix = '', this.copyLabel = '',
  });
}

class SpecType {
  final String code;
  final String name;
  final String icon;
  final int color;
  final String desc;
  final List<SpecCard> cards;    // 建单页卡片组
  final String submitLabel;      // 底部按钮文字
  final SpecDispose dispose;     // 详情页处置区
  final List<SpecStage> stages;  // 详情页多环节照片留痕
  const SpecType(this.code, this.name, this.icon, this.color, this.desc,
                 this.cards, this.submitLabel, this.dispose,
                 {this.stages = const []});

  /// 兼容旧代码：把所有卡片字段拼平
  List<SpecField> get fields => cards.expand((c) => c.fields).toList();
}

const String specWeiting = 'weiting';     // 机动车违停
const String specNonmotor = 'nonmotor';   // 非机动车清理（台账式：无闭环处置）
const String specPile = 'riwp';           // 日常堆物（对齐小程序 bizType=riwp）
const String specRent = 'qunzufang';      // 群租房（对齐小程序 bizType=qunzufang）
const String specBuild = 'weijian';       // 违法建设（对齐小程序 bizType=weijian）
const String specRenovation = 'renovation'; // 装修管理（对齐小程序 bizType=renovation）

// ---- 小程序原版选项值常量 ----
const List<String> kWeitingVehicleTypes = ['私家车', '电动车', '货车', '其他'];
const List<String> kWeitingViolations = ['占用消防通道', '占用盲道', '占用绿地', '其他'];
const List<String> kRiwPileTypes = ['纸箱杂物', '废旧家具', '建筑垃圾', '装修垃圾', '大件/绿化废弃物', '其他'];
const List<String> kFoundMethods = ['巡视发现', '举报', '其他'];
const List<String> kVerifyResults = ['确认', '未确认'];
const List<String> kBuildTypes = ['封顶', '扩建', '改变外立面', '占用公共区域', '其他'];
const List<String> kNonmotorTypes = ['自行车', '三轮车', '电动自行车'];
// 非机动车工单（fz）：发现位置 + 车辆类型
const List<String> kFzFoundLocations = [
  '3号楼车棚', '4号楼车棚', '5号楼南侧车棚', '9号楼北侧车棚', '6号楼车棚',
  '3号楼门前', '4号楼门前', '5号楼门前', '6号楼门前', '7号楼门前',
  '8号楼门前', '9号楼门前', '10号楼门前', '11号楼门前', '13号楼门前'
];
const List<String> kFzVehicleTypes = ['自行车', '电动车', '三轮车', '其他'];
const List<String> kFzActions = ['清理', '拖移', '暂存', '其他'];
// 非机动车清理后存放位置（各楼地下室 + 办公楼南侧，对照 fz-constants STORE_LOCATIONS）
const List<String> kFzStoreLocations = [
  '3号楼地下室', '4号楼地下室', '5号楼地下室', '6号楼地下室', '7号楼地下室',
  '8号楼地下室', '9号楼地下室', '10号楼地下室', '11号楼地下室', '13号楼地下室',
  '办公楼南侧'
];
// 装修管理（renovation）：处置方式 + 整改状态（对照小程序 ticket-detail RECTIFY / DISPOSE_OPTS）
const List<String> kRenovationDispose = ['口头警告', '书面通知', '上报', '其他'];
const List<String> kRenovationRectify = ['已整改', '未整改', '进行中'];

const List<SpecType> kSpecTypes = [
  // ========== 违停：pages/weiting/ticket-create ==========
  SpecType(specWeiting, '机动车违停', '🚗', 0xFFE8912C, '发现违停 → 劝离/处置 → 闭环', [
    SpecCard('违规信息', [
      SpecField('foundDate', '发现日期', required: true, type: SpecFieldType.date),
      SpecField('foundTime', '发现时间', type: SpecFieldType.time),
      SpecField('location', '违规位置/区域', required: true, hint: '如 3号楼前消防通道'),
      SpecField('plateNumber', '车牌号', required: true, hint: '如 京A·1234X'),
      SpecField('vehicleType', '车辆类型', required: true, type: SpecFieldType.picker, options: kWeitingVehicleTypes),
      SpecField('violationType', '违规类型（可多选）', required: true, type: SpecFieldType.chips, options: kWeitingViolations),
    ]),
    SpecCard('工单照片', [], sub: '（登记时拍）', photo: true, photoMax: 6,
      photoRule: '🔒 登记环节只拍工单照片；车辆驶离/整改完成后再到工单详情页拍「整改照片」。'),
  ], '建立违停工单', const SpecDispose('处置信息',
    '🔒 建单只登记「发现」，处置方式/处置人/处置时间/整改状态在这里填写。整改状态=已整改 即闭环。',
    ['劝离', '贴条', '拖移', '其他'], ['已整改', '未整改', '无法联系'], '已整改'),
    stages: const [
      SpecStage('before', '① 现场照片（登记时拍）', '违停车辆现场，含位置与车牌全貌', fromCreate: true),
      SpecStage('after', '② 整改照片（整改时拍）', '车辆驶离 / 拖移后现场'),
    ]),

  // ========== 非机动车：pages/fz/ticket-create（工单式：发现登记 + 清理前照片必拍） ==========
  SpecType(specNonmotor, '非机动车清理', '🛵', 0xFF3D8BF2, '发现废旧非机动车 → 清理 → 写明存放位置 → 闭环', [
    SpecCard('发现信息', [
      SpecField('foundDate', '登记日期', required: true, type: SpecFieldType.date),
      SpecField('foundLocation', '发现位置', required: true, type: SpecFieldType.picker, options: kFzFoundLocations,
        hint: '请选择（车棚/各楼门前）'),
      SpecField('plateNumber', '车牌 / 识别码', hint: '选填，如 京A·12345'),
      SpecField('vehicleType', '车辆类型', required: true, type: SpecFieldType.picker, options: kFzVehicleTypes),
      SpecField('vehicleDesc', '车辆描述', hint: '如 红色山地自行车，车架有划痕',
        tip: '颜色/品牌/特征，无车牌时必填'),
    ]),
    SpecCard('清理前照片', [], sub: '（必拍 · 自动加水印）', photo: true, photoMax: 6,
      photoRule: '🔒 清理前必须先拍照留痕，照片自动叠加时间/位置/记录人水印；清理后到工单详情页写明「存放位置」。'),
  ], '建立非机动车工单', const SpecDispose('处置与清理',
    '🔒 建单只登记「发现」，处置方式/处置人/处置时间/存放位置在这里填写；处置人自动按当前操作账号生成。写明存放位置即进入「已存放」，车主认领/处置完毕点「确认闭环」。',
    kFzActions, const [], '',
    storeLabel: '清理后 · 存放位置',
    storeOptions: kFzStoreLocations,
    storeRule: '🔒 清理后请写明存放位置，居民来寻车时据此告知被集中存放的地点。',
    storeDonePrefix: '✅ 该车辆已清理并存放到 ',
    copyLabel: '复制认领信息'),
    stages: const [
      SpecStage('before', '① 清理前照片（发现时拍）', '废旧车辆现场情况', fromCreate: true),
      SpecStage('after', '② 清理后照片（存放到指定点后拍）', '车辆已集中存放'),
    ]),

  // ========== 堆物：pages/riwp/ticket-create ==========
  SpecType(specPile, '日常堆物', '📦', 0xFFD4302B, '发现堆物 → 处置清理 → 复查闭环', [
    SpecCard('堆物信息', [
      SpecField('foundDate', '发现日期', required: true, type: SpecFieldType.date),
      SpecField('foundTime', '发现时间', type: SpecFieldType.time),
      SpecField('location', '堆物位置', required: true, type: SpecFieldType.buildingUnit,
        tip: '🔒 3~13 号楼（无 12 号楼）；仅 4 号楼 3 个单元，其余 2 个。车棚 / 园区道路选「不属单元」。'),
      SpecField('pileType', '堆物类型', required: true, type: SpecFieldType.picker, options: kRiwPileTypes),
      SpecField('pileDesc', '堆物描述', hint: '如 废旧纸箱约5袋、旧沙发1个（选填）', type: SpecFieldType.textarea),
    ]),
    SpecCard('现场照片', [], sub: '（登记时拍）', photo: true, photoMax: 6,
      photoRule: '🔒 登记环节只拍现场照片；堆物清理/移走后再到工单详情页拍「整改照片」。'),
  ], '登记堆物工单', const SpecDispose('处置、整改与复查',
    '🔒 建单只登记「发现」，处置方式/处置时间/整改状态/复查日期在这里填写；处置人自动按当前操作账号生成。整改状态=已清理 即闭环。',
    ['清理', '劝导移走', '已告知劝阻', '联合执法', '其他'],
    ['已清理', '待清理', '未清理', '无法联系'], '已清理', hasReviewDate: true,
  ),
    stages: const [
      SpecStage('before', '① 现场照片（登记时拍）', '堆物现场情况，含位置与堆物全貌', fromCreate: true),
      SpecStage('inform', '② 告知记录（张贴或告知堆物人）', '张贴告知单 / 现场告知堆物人的现场照片'),
      SpecStage('after', '③ 整改照片（整改时拍）', '现场已清理 / 堆物已移走'),
      SpecStage('enforce', '④ 联合执法现场照片（联合执法时拍）', '联合执法到场处置的现场情况，含执法人员在场与处置结果'),
    ]),

  // ========== 群租：pages/qunzufang/ticket-create ==========
  SpecType(specRent, '群租房治理', '🏠', 0xFF8F6CF2, '发现 → 物业社区联合核实 → 报平安办 → 治理闭环', [
    SpecCard('基本信息', [
      SpecField('foundMethod', '发现方式', type: SpecFieldType.picker, options: kFoundMethods),
      SpecField('foundDate', '发现日期', type: SpecFieldType.date),
      SpecField('location', '楼号/房号', required: true, type: SpecFieldType.buildingUnit,
        hint: '房号，如 1201', tip: '🔒 3~13 号楼（无 12 号楼）；仅 4 号楼 3 个单元，其余 2 个。'),
      SpecField('ownerName', '业主/房主姓名', required: true, hint: '必填'),
      SpecField('occupantCount', '租户人数', required: true, hint: '必填', type: SpecFieldType.number),
    ]),
    SpecCard('物业+社区联合核实', [
      SpecField('verifier', '核实人', type: SpecFieldType.auto, tip: '🔒 默认制单人，无需填写'),
      SpecField('verifyDate', '核实日期', type: SpecFieldType.date),
      SpecField('verifyResult', '核实结果', type: SpecFieldType.picker, options: kVerifyResults),
      SpecField('situation', '现场情况', hint: '描述群租类型，如客厅隔断出租、超员居住', type: SpecFieldType.textarea),
    ]),
    SpecCard('现场照片', [], sub: '（带水印）', photo: true, photoMax: 6),
  ], '建立群租工单', const SpecDispose('处置与闭环',
    '🔒 核实结果在此确认；上报平安办、治理完毕确认后闭环。',
    const [], ['确认', '未确认'], '确认',
    reporter: '上报平安办', confirm: '治理完毕确认'),
    stages: const [
      SpecStage('before', '① 现场照片（登记时拍）', '群租房现场，含隔断/居住情况', fromCreate: true),
      SpecStage('after', '② 治理后照片（治理时拍）', '治理完成后的现场'),
    ]),

  // ========== 违建：pages/weijian/ticket-create ==========
  SpecType(specBuild, '违法建设', '🏗️', 0xFFE34B4B, '发现 → 劝阻停工 → 限期整改 → 复查闭环', [
    SpecCard('违建基本信息', [
      SpecField('foundDate', '发现日期', required: true, type: SpecFieldType.date),
      SpecField('foundBy', '发现人/巡查人', type: SpecFieldType.auto, tip: '🔒 默认制单人，无需填写'),
      SpecField('location', '违建位置', required: true, type: SpecFieldType.buildingUnit,
        hint: '具体位置，如 1201室南阳台（选填）',
        tip: '🔒 3~13 号楼（无 12 号楼）；仅 4 号楼 3 个单元，其余 2 个。楼顶/外墙/公共区域选「不属单元」。'),
      SpecField('ownerName', '当事人/业主', required: true, hint: '必填'),
      SpecField('buildType', '违建类型', required: true, type: SpecFieldType.picker, options: kBuildTypes),
      SpecField('buildArea', '违建面积(㎡)', type: SpecFieldType.number, hint: '选填'),
      SpecField('description', '违建情况描述', hint: '详细描述违建情况', type: SpecFieldType.textarea),
    ]),
    SpecCard('工单照片', [], sub: '（登记时拍 · 必填）', photo: true, photoMax: 6,
      photoRule: '🔒 登记环节只拍工单照片；整改照片、执法现场照片、复查照片请在工单详情页对应环节拍。'),
  ], '建立违建工单', const SpecDispose('处置与整改',
    '🔒 建单只登记「发现违建并登记」，处置方式/整改期限/整改状态在详情页补录。整改状态=已整改 即闭环。',
    ['劝阻停工', '限期整改', '上报城管', '其他'], ['已整改', '未整改', '进行中'], '已整改',
    hasReviewDate: true, hasReviewResult: true),
    stages: const [
      SpecStage('before', '① 工单照片（登记时拍）', '违建发现时的现场情况', fromCreate: true),
      SpecStage('after', '② 整改照片（整改时拍）', '拆除/整改完成后的现场'),
      SpecStage('enforce', '③ 执法现场照片（执法时拍）', '执法部门到场处置现场'),
      SpecStage('review', '④ 复查照片（复查时拍）', '复查时的现场'),
    ]),

  // ========== 装修管理：pages/renovation/ticket-create（1:1 照搬）==========
  SpecType(specRenovation, '装修管理', '🛠️', 0xFF9B6BE8, '装修登记 → 现场巡查 → 竣工核验', [
    SpecCard('装修登记信息', [
      SpecField('foundDate', '登记日期', required: true, type: SpecFieldType.date),
      SpecField('location', '房号', required: true, type: SpecFieldType.buildingUnit,
        hint: '如 5-2-401（楼栋-单元-房号），或 1201',
        tip: '🔒 房号以小区在册为准；小程序此栏为装修台账在册房号下拉，App 暂用手输楼栋/单元/房号，选填信息随工单留痕。'),
      SpecField('phone', '装修负责人电话', type: SpecFieldType.number, hint: '选填，用于联系整改责任人'),
      SpecField('company', '装修公司', hint: '选填'),
      SpecField('violation', '发现的问题', hint: '如 现场未配备灭火器 / 拆改承重墙；没问题可留空', type: SpecFieldType.textarea),
    ]),
    SpecCard('工单照片', [], sub: '（登记时拍 · 必填）', photo: true, photoMax: 6,
      photoRule: '🔒 登记环节只拍工单照片；整改/复查照片请在工单详情页「整改复查照片」环节补拍。'),
    SpecCard('备注', [
      SpecField('remark', '备注', hint: '其他说明', type: SpecFieldType.textarea),
    ]),
  ], '登记装修工单', const SpecDispose('处置、整改与复查',
    '🔒 建单只做「装修登记」；每次巡查在下方「巡查记录」逐条登记（巡查人/发现问题/处置方式/整改期限/整改状态/复查结果）。整改状态=已整改 即闭环。',
    kRenovationDispose, kRenovationRectify, '已整改',
    hasReviewDate: true, hasReviewResult: true),
    stages: const [
      SpecStage('before', '① 工单照片（登记时拍）', '登记时的现场情况，如已发现违规问题', fromCreate: true),
      SpecStage('after', '② 整改复查照片（整改/复查时拍）', '整改完成或复查时的现场，可拍多张'),
    ]),
];

SpecType? specTypeOf(String code) {
  for (final s in kSpecTypes) if (s.code == code) return s;
  return null;
}

/// 装修管理 SpecType（详情页巡查记录区引用其处置/整改选项）
SpecType get specRenovationType => specTypeOf(specRenovation)!;

String specName(String code) => specTypeOf(code)?.name ?? code;

// ============ 装修台账解析工具（照搬小程序 busService renoNormRoom / renoParsePeriod）============

/// 房号规范化：全角数字/横杠转半角、去空白、统一大写（查重唯一键）
String renoNormRoom(String s) {
  var out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final code = s.codeUnitAt(i);
    if (code >= 0xFF10 && code <= 0xFF19) {
      out.write(String.fromCharCode(code - 0xFEE0));
    } else if ('－—–﹣_'.contains(s[i])) {
      out.write('-');
    } else if (s[i] == ' ' || s[i] == '\t') {
      // 跳过空白
    } else {
      out.write(s[i]);
    }
  }
  return out.toString().trim().toUpperCase();
}

/// 施工期解析：'2026.8.11-2026.11.11' → { periodRaw, workStart, workEnd, year }；跨年取起始年
class RenoPeriod {
  final String periodRaw;
  final String workStart;
  final String workEnd;
  final int year;
  RenoPeriod(this.periodRaw, this.workStart, this.workEnd, this.year);
}

RenoPeriod renoParsePeriod(String raw) {
  final s = (raw ?? '').trim();
  // 匹配所有 YYYY.M.D 或 YYYY-M-D 或 YYYY年M月D
  final re = RegExp(r'(\d{4})[.\-\/年](\d{1,2})[.\-\/月](\d{1,2})', multiLine: true);
  final matches = re.allMatches(s).toList();
  String norm(String x) {
    final m = RegExp(r'(\d{4})[.\-\/年](\d{1,2})[.\-\/月](\d{1,2})').firstMatch(x);
    if (m == null) return '';
    return '${m.group(1)}-${m.group(2)!.padLeft(2, '0')}-${m.group(3)!.padLeft(2, '0')}';
  }
  final start = matches.isNotEmpty ? norm(matches.first.group(0)!) : '';
  final end = matches.isNotEmpty ? norm(matches.last.group(0)!) : '';
  final year = start.isNotEmpty ? int.tryParse(start.substring(0, 4)) ?? 0 : 0;
  return RenoPeriod(s, start, end, year);
}

// ============ 版本号 ============
/// 当前版本（与发版文件名一致，供入口页/个人中心展示）
const String kAppVersion = 'v15.3';

// ============ 主题色 ============
const int colorRed = 0xFFD4302B;
const int colorRedDeep = 0xFF7D1A17;
const int colorGold = 0xFFF0AA2C;
const int colorBg = 0xFF101218;
const int colorPanel = 0xFF1A1D24;

// ============ 秩维标准作业派单状态 ============
const String zdPending   = 'pending';    // 待执行
const String zdSubmitted = 'submitted';  // 待验收
const String zdPassed    = 'passed';     // 已通过
const String zdReturned  = 'returned';   // 已打回（返回负责人重做）

const Map<String, StatusMeta> kZdStatus = {
  zdPending:   StatusMeta('待执行', 0xFFE8912C),
  zdSubmitted: StatusMeta('待验收', 0xFF5AA9F0),
  zdPassed:    StatusMeta('已通过', 0xFF1FB573),
  zdReturned:  StatusMeta('已打回', 0xFFD4302B),
};
