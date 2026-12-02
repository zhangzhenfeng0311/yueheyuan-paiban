/// 综合治理台账 · 7 类业务定制录入字段定义（数据驱动表单）
/// 分类定制：每类业务字段不同，录入页按 biz 读取本表动态渲染，避免 7 套重复页面。
/// 字段值存入 GovTicket.bizFields（Map<String,String>），推云时随 raw 一起带。

import 'gov_constants.dart';

/// 字段类型
enum GovFieldType { text, number, select, date, textarea }

/// 单个字段定义
class GovFieldDef {
  final String key;          // 存 bizFields 的 key
  final String label;        // 界面显示文字
  final GovFieldType type;
  final bool required;
  final List<String> options; // select 用
  final String hint;          // placeholder

  const GovFieldDef(
    this.key, this.label, this.type, {
    this.required = false,
    this.options = const [],
    this.hint = '',
  });
}

/// 7 类业务各自的定制字段（用户 2026-12-02 确认的字段清单）
const Map<String, List<GovFieldDef>> kGovFieldDefs = {
  // ① 机动车违停
  'weiting': [
    GovFieldDef('plateNo', '车牌号', GovFieldType.text, required: true, hint: '如 京A12345'),
    GovFieldDef('carType', '车型', GovFieldType.select, options: ['轿车', 'SUV', '货车', '客车', '电动车', '其他']),
    GovFieldDef('parkLocation', '违停位置', GovFieldType.text, required: true, hint: '如 10号楼门口'),
    GovFieldDef('movePhone', '挪车电话', GovFieldType.text, hint: '车主联系方式'),
  ],
  // ② 非机动车清理
  'fz': [
    GovFieldDef('vehicleType', '车辆类型', GovFieldType.select, required: true, options: ['电动车', '自行车', '三轮车', '老年代步车', '其他']),
    GovFieldDef('count', '数量', GovFieldType.number, required: true, hint: '辆'),
    GovFieldDef('owner', '车主', GovFieldType.text, hint: '如知道姓名'),
    GovFieldDef('storeLocation', '存放位置', GovFieldType.text, hint: '清理后存放到哪'),
  ],
  // ③ 日常堆物
  'riwp': [
    GovFieldDef('pileType', '堆物类型', GovFieldType.select, required: true, options: ['纸箱', '旧家具', '建筑垃圾', '杂物', '其他']),
    GovFieldDef('involvedHousehold', '涉及住户', GovFieldType.text, hint: '房号/姓名，可多户'),
  ],
  // ④ 群租房治理（字段最多）
  'qunzufang': [
    GovFieldDef('landlord', '房东', GovFieldType.text, required: true),
    GovFieldDef('tenantCount', '承租人数量', GovFieldType.number, required: true, hint: '人'),
    GovFieldDef('residentCount', '实际居住人数', GovFieldType.number, required: true, hint: '人'),
    GovFieldDef('partition', '隔断情况', GovFieldType.textarea, hint: '如 客厅打隔断、卫生间改住人'),
    GovFieldDef('pingAnBan', '上报平安办', GovFieldType.text, hint: '上报时间/单号'),
  ],
  // ⑤ 违法建设
  'weijian': [
    GovFieldDef('buildType', '违建类型', GovFieldType.select, required: true, options: ['楼顶加盖', '阳台扩建', '私搭棚', '院内自建', '其他']),
    GovFieldDef('area', '违建面积', GovFieldType.text, hint: '如 12㎡'),
    GovFieldDef('reportDept', '上报部门', GovFieldType.text, hint: '如 综合执法/规自委'),
  ],
  // ⑥ 装修管理
  'renovation': [
    GovFieldDef('owner', '业主', GovFieldType.text, required: true),
    GovFieldDef('company', '装修公司', GovFieldType.text),
    GovFieldDef('period', '预计工期', GovFieldType.text, hint: '如 2026-12-10 至 2027-01-20'),
    GovFieldDef('violation', '违规记录', GovFieldType.textarea, hint: '违规施工内容，如 拆承重墙/夜间施工'),
  ],
  // ⑦ 动物管理
  'dongwu': [
    GovFieldDef('animalType', '动物类型', GovFieldType.select, required: true, options: ['流浪猫', '流浪狗', '宠物扰民', '其他']),
    GovFieldDef('count', '数量', GovFieldType.number, hint: '只'),
    GovFieldDef('result', '处理结果', GovFieldType.text, hint: '如 已联系救助/已劝导'),
  ],
  // legacy 兜底
  'legacy': [
    GovFieldDef('category', '分类', GovFieldType.text, hint: '其他治理事项'),
  ],
};

/// 取某业务字段定义（未匹配用 legacy）
List<GovFieldDef> govFieldDefsOf(String biz) => kGovFieldDefs[biz] ?? kGovFieldDefs['legacy']!;

/// 取某业务的状态下拉选项（从 statusMap 的 key 提取，保持与展示一致）
List<String> govStatusOptionsOf(String biz) {
  final meta = biz == 'legacy' ? kGovLegacy : govBizOf(biz);
  return meta.statusMap.keys.toList();
}
