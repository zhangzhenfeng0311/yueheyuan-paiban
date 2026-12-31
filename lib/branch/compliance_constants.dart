/// 拍照合规扫描 · 物业通用标准库（App 端离线清单，与云函数 compliance_rules.js 对齐）
///
/// 用途：
/// 1. AI 未开通/断网时的「标准清单核查」兜底：拍照后按场景逐项对照标准，不合规项同样可转隐患单；
/// 2. AI 模式下的场景快捷指定与依据展示。
/// 依据只写已核实的法规/标准名称与已确认条款，不编造条款号。

class ComplianceScene {
  final String code;
  final String name;
  final String icon;
  final String dept;
  final List<String> items;
  final List<String> basis;

  const ComplianceScene({
    required this.code,
    required this.name,
    required this.icon,
    required this.dept,
    required this.items,
    required this.basis,
  });
}

const String kBasisReg853 =
    '《生产安全事故隐患排查治理条例》（国务院令第853号，2027-01-01施行）第15条、第21条';
const String kBasisFireLaw = '《中华人民共和国消防法》第16条';
const String kBasisFireLaw21 = '《中华人民共和国消防法》第21条';
const String kBasisXftMark = '《住宅物业消防安全管理》XF/T 1283-2026 第4.3.3条（消防设施位置安全标记）';
const String kBasisXftSeal = '《住宅物业消防安全管理》XF/T 1283-2026 第6.1.20条（电缆出入口封闭、管口密封）';
const String kBasisXft1283 = '《住宅物业消防安全管理》XF/T 1283-2026';
const String kBasisExtinguisher = '《建筑灭火器配置验收及检查规范》GB 50444 / GB 50140';
const String kBasisElectric = '《低压配电设计规范》GB 50054 / GB 50254';
const String kBasisElevator = '《特种设备安全法》/《电梯监督检验和定期检验规则》TSG T7001';
const String kBasisRoad = '《道路交通安全法》及北京市非机动车管理规定';
const String kBasisWorkSafety = '《安全生产法》第43条、第49条';
const String kBasisProperty = '《物业管理条例》及公司物业安全管理制度';

/// 任何照片都要顺带核查的通用安全维度
const List<String> kComplianceCommonItems = [
  '疏散通道、安全出口、消防车道是否被占用、堵塞或锁闭',
  '消防器材、消火栓、配电箱、安全标识是否被遮挡、圈占或挪作他用',
  '是否存在私拉乱接电线、线头裸露、插排超负荷串接',
  '设施是否存在明显破损、锈蚀、漏水、松动、脱落、变形',
  '物品堆放是否超高、超宽、无固定、倾斜易倒，是否占用公共区域',
  '是否有清晰的责任标识、警示标志、有效期/检查记录卡',
  '作业现场是否有围挡、警示、个人防护与专人监护',
  '环境是否脏乱、积水、积存垃圾或存在异味',
];

/// 12 大物业日常检查场景（覆盖日常几乎所有工作/设备设施）
const List<ComplianceScene> kComplianceScenes = [
  ComplianceScene(
    code: 'extinguisher', name: '灭火器 / 消防器材', icon: '🧯', dept: '秩维部',
    basis: [kBasisExtinguisher, kBasisXftMark, kBasisFireLaw],
    items: [
      '压力表指针是否在绿色区域（红区欠压、黄区超压均不合格）',
      '铅封、保险销是否完好，未被启封或私自拆除',
      '瓶体是否锈蚀、变形、开裂，喷管/喷嘴是否老化堵塞',
      '是否在有效期内，检查卡是否按期填写并有检查人签字',
      '摆放是否稳固、显眼、便于取用，高度符合规范要求',
      '周边是否堆放杂物遮挡，是否有红白相间消防器材定位标识',
    ],
  ),
  ComplianceScene(
    code: 'hydrant', name: '消火栓 / 消防泵房 / 消防车道', icon: '🚒', dept: '秩维部',
    basis: [kBasisFireLaw, kBasisXft1283, kBasisXftMark],
    items: [
      '消火栓箱门是否完好可开启、玻璃无破损、标识清晰',
      '水带、水枪、接口是否齐全完好并干燥盘卷，无发霉破损',
      '栓口是否漏水、阀门启闭是否灵活、无锈蚀卡死',
      '箱前是否堆放物品，是否被车辆或杂物遮挡占用',
      '消防车道/登高面是否畅通，有无违停、地锁、临时围挡',
      '泵房设备、压力仪表、阀门状态是否正常，有无巡检记录',
    ],
  ),
  ComplianceScene(
    code: 'evacuation', name: '疏散通道 / 安全出口 / 防火门 / 应急照明', icon: '🚪', dept: '客服部',
    basis: [kBasisFireLaw, kBasisXft1283, kBasisReg853],
    items: [
      '疏散通道、楼梯间是否堆放杂物、垃圾、自行车或快递柜',
      '安全出口是否常开畅通，无锁闭封堵、无卷帘门占用',
      '防火门是否完好，闭门器/顺位器有效，常闭门保持关闭',
      '应急照明灯、疏散指示标志是否通电完好、方向正确、无遮挡',
      '楼道内是否违规停放电动车或拉线充电',
      '管道井、电缆井门是否完好锁闭，井内是否堆放杂物',
    ],
  ),
  ComplianceScene(
    code: 'electric', name: '配电箱 / 配电室 / 电缆管口 / 电气线路', icon: '⚡', dept: '工程部',
    basis: [kBasisXftSeal, kBasisElectric, kBasisXft1283, kBasisReg853],
    items: [
      '箱门是否完好，有责任人及警示标识、门锁有效，箱内无积尘杂物',
      '电缆进出线管口是否封闭、封堵严密，无孔洞、无裸露缝隙',
      '接线是否整齐规范、压接牢固，无裸线、无铜丝外露、无乱搭乱接',
      '漏电保护器、空气开关是否完好有效，无烧蚀、异味、发热痕迹',
      '箱体接地是否可靠，周边是否堆放易燃物或积水',
      '是否有安全标记（含警示色带）、定期巡检记录与检测标签',
    ],
  ),
  ComplianceScene(
    code: 'elevator', name: '电梯 / 机房 / 轿厢', icon: '🛗', dept: '工程部',
    basis: [kBasisElevator, kBasisProperty],
    items: [
      '轿厢内是否张贴有效检验合格标志、使用登记标志、困人救援电话',
      '五方对讲/报警装置、应急照明、报警铃是否完好可用',
      '轿厢是否整洁、无异味、无杂物堆放，照明与风扇正常',
      '门缝、门刀、地坎是否无异物、无异常磨损或异响风险',
      '电梯机房是否锁闭、通风散热良好、无漏油积水杂物',
      '扶梯扶手带、梳齿板、急停按钮是否完好有效',
    ],
  ),
  ComplianceScene(
    code: 'cleaning_vehicle', name: '保洁三轮车 / 垃圾清运 / 垃圾房', icon: '🛺', dept: '客服部',
    basis: [kBasisRoad, kBasisReg853, kBasisProperty],
    items: [
      '车辆是否登记上牌/有内部编号与所属部门标识',
      '后视镜（反光镜）是否齐全、安装牢固、镜面完好',
      '装载是否超高、超宽、超长，垃圾袋/工具是否悬挂在车把或车外',
      '垃圾桶、清运物是否固定绑扎牢靠，有无沿途遗撒风险',
      '车况：刹车、灯光、转向、轮胎、车把是否完好有效',
      '是否违规占用消防通道、单元门口或盲道停放，是否规范停放充电',
      '垃圾房/桶站是否密闭、无满溢、无污水横流，分类标识清晰',
    ],
  ),
  ComplianceScene(
    code: 'corridor_facility', name: '楼道 / 墙面 / 扶手 / 井盖 / 公共设施', icon: '🧱', dept: '工程部',
    basis: [kBasisProperty, kBasisReg853],
    items: [
      '墙面、吊顶是否开裂、脱落、渗水、发霉，有无高空坠物风险',
      '楼梯扶手、栏杆、护栏是否牢固，无松动缺件、无尖锐毛刺',
      '井盖、沟盖板是否齐全平整，无破损缺失、无松动异响',
      '公共照明、楼道灯、路灯是否完好点亮，无裸露接线盒',
      '门窗、闭门器、门禁是否完好，无破损影响安全',
      '台阶、坡道、地面是否平整防滑，无积水结冰或凸起绊脚',
    ],
  ),
  ComplianceScene(
    code: 'garage', name: '地下车库 / 车位 / 充电桩 / 排水', icon: '🅿️', dept: '秩维部',
    basis: [kBasisFireLaw, kBasisElectric, kBasisProperty],
    items: [
      '车位线、编号、行车导向及限速标识是否清晰完整',
      '消防管道、喷淋头、消火栓、应急照明是否被车辆或杂物遮挡',
      '是否占用消防通道、堵塞车道、在车位外违规停放',
      '充电桩线缆是否完好无破损，无私拉乱接，周边无易燃堆放',
      '排水沟、集水坑盖板是否齐全，有无积水、油污、垃圾淤积',
      '车库照明是否充足，出入口标识、反光设施是否完好',
    ],
  ),
  ComplianceScene(
    code: 'security', name: '门岗 / 监控室 / 安防 / 访客登记', icon: '📹', dept: '秩维部',
    basis: [kBasisProperty, kBasisReg853],
    items: [
      '门岗是否在岗、着装规范，登记台账本/电子登记是否齐全',
      '监控画面是否清晰、无遮挡、无黑屏，存储与回放是否正常',
      '道闸、门禁、人脸识别设备是否完好，有无尾随放行隐患',
      '值班室是否存放易燃物、违规使用大功率电器或私拉电线',
      '安保器械、对讲机、应急物资是否齐备可用',
      '外来人员/大件物品放行登记、车辆出入登记是否规范留痕',
    ],
  ),
  ComplianceScene(
    code: 'construction', name: '装修施工 / 动火 / 危险作业', icon: '🚧', dept: '工程部',
    basis: [kBasisFireLaw21, kBasisWorkSafety, kBasisReg853, kBasisElectric],
    items: [
      '是否办理装修备案/危险作业审批并现场公示，是否在允许时段作业',
      '动火作业是否有动火证、清理周边易燃物、配备灭火器与专人监护',
      '高处作业是否系安全带、搭设合规脚手架/梯子、下方设警戒区',
      '临时用电是否规范布线、装漏保，无裸线拖地泡水',
      '现场是否设置围挡、警示标识、防尘降噪措施，垃圾及时清运',
      '是否擅自拆改承重结构、消防设施、管线或封堵疏散通道',
    ],
  ),
  ComplianceScene(
    code: 'signage', name: '安全标识 / 公示栏 / 应急疏散图', icon: '🪧', dept: '客服部',
    basis: [kBasisXftMark, kBasisProperty, kBasisReg853],
    items: [
      '安全警示标志是否齐全、清晰、牢固、无褪色脱落（含红白消防定位条纹）',
      '楼栋/单元/楼层标识、应急疏散平面图是否准确张贴可见',
      '禁烟、限速、禁止停车、禁止堆放等提示是否与实际风险匹配',
      '公示栏内容是否及时更新，收费/维修/安全通知是否规范公示',
      '反光标识、夜间警示设施是否完好，有无被遮挡或错误安装',
    ],
  ),
  ComplianceScene(
    code: 'green_water', name: '园区绿化 / 排水 / 健身游乐设施', icon: '🌳', dept: '工程部',
    basis: [kBasisProperty, kBasisReg853],
    items: [
      '树木是否倾斜、枯枝断裂、支撑不牢，有无倒伏或砸伤风险',
      '健身/游乐设施是否牢固，无尖锐破损缺件，地面缓冲是否完好',
      '使用说明与安全警示是否张贴，老化部件是否及时更换',
      '雨水井、排水沟、化粪池盖板是否完好，有无积水、外溢、异味',
      '农药/工具是否规范存放，绿化作业是否设置警示隔离',
      '景观水体是否有防滑、防坠落提示与必要防护',
    ],
  ),
];

/// 一条结构化不合规项（AI 与清单模式统一数据结构）
class ComplianceIssue {
  final String item;
  final String observed;
  final String violation;
  final String basis;
  final String fix;
  final String dept;
  final String severity; // high / mid / low

  const ComplianceIssue({
    required this.item,
    this.observed = '',
    this.violation = '',
    this.basis = '',
    this.fix = '',
    this.dept = '工程部',
    this.severity = 'mid',
  });

  factory ComplianceIssue.fromJson(Map<String, dynamic> j) => ComplianceIssue(
        item: (j['item'] ?? '检查项').toString(),
        observed: (j['observed'] ?? '').toString(),
        violation: (j['violation'] ?? '').toString(),
        basis: (j['basis'] ?? '').toString(),
        fix: (j['fix'] ?? '').toString(),
        dept: (j['dept'] ?? '工程部').toString(),
        severity: (j['severity'] ?? 'mid').toString(),
      );

  Map<String, dynamic> toJson() => {
        'item': item, 'observed': observed, 'violation': violation,
        'basis': basis, 'fix': fix, 'dept': dept, 'severity': severity,
      };
}

/// 严重程度文案与颜色
String severityLabel(String s) =>
    s == 'high' ? '严重' : s == 'low' ? '一般' : '较重';
int severityColor(String s) =>
    s == 'high' ? 0xFFE34B4B : s == 'low' ? 0xFFE8912C : 0xFFF08C3A;
