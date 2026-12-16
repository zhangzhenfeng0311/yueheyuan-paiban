/// 分公司管理 · 安全管理 · 巡查留痕 · C4 商业消防安全检查
/// 悦和园商业底商名录（来源：副本悦和园商户统计表3.10.xls，用户 2026-12-16 修订版）
/// 以【房间号】为稳定主键：同一字号多铺分别建档，互不覆盖。
/// 48 家在营 + 3 户空置；空置户不计入应检查数。

class CommercialMerchant {
  final String room;    // 房间号，如 9-101
  final String name;    // 店名（租户注册名称）
  final bool vacant;    // 是否空置
  const CommercialMerchant(this.room, this.name, {this.vacant = false});
}

const List<CommercialMerchant> kYueheyuanMerchants = [
  // 9 号楼（32 铺）
  CommercialMerchant('9-101', '仙源专卖老酱铺'),
  CommercialMerchant('9-102', '彩票烟店'),
  CommercialMerchant('9-103', '钢串大排档'),
  CommercialMerchant('9-104', '李记鲜鲜饺子馆'),
  CommercialMerchant('9-105', '李记鲜鲜饺子'),
  CommercialMerchant('9-106', '沐尚美发'),
  CommercialMerchant('9-107', '链家'),
  CommercialMerchant('9-108', '吴裕泰'),
  CommercialMerchant('9-109', '邓保金'),
  CommercialMerchant('9-110', '代购'),
  CommercialMerchant('9-111', '普发地产'),
  CommercialMerchant('9-112', '京城菜鸟'),
  CommercialMerchant('9-113', '京城菜鸟'),
  CommercialMerchant('9-114', '京城菜鸟'),
  CommercialMerchant('9-115', '川菜馆'),
  CommercialMerchant('9-116', '川菜馆'),
  CommercialMerchant('9-117', '北京雨桐康顺餐饮管理有限公司'),
  CommercialMerchant('9-118', '北京迪亚鲜食道商贸有限责任公司'),
  CommercialMerchant('9-119', '北京迪亚鲜食道商贸有限责任公司'),
  CommercialMerchant('9-120', '北京迪亚鲜食道商贸有限责任公司'),
  CommercialMerchant('9-121', '刀削面'),
  CommercialMerchant('9-201', '赤炉坊烧烤'),
  CommercialMerchant('9-202', '赤炉坊烧烤'),
  CommercialMerchant('9-203', '赤炉坊烧烤'),
  CommercialMerchant('9-204', '电子烟悦刻'),
  CommercialMerchant('9-205', '溢香阁羊蝎子'),
  CommercialMerchant('9-206', '溢香阁羊蝎子'),
  CommercialMerchant('9-207', '溢香阁羊蝎子'),
  CommercialMerchant('9-208', '溢香阁羊蝎子'),
  CommercialMerchant('9-209', '鹿鸣'),
  CommercialMerchant('9-210', '鹿鸣'),
  CommercialMerchant('9-211', '鹿鸣'),
  // 5 号楼（18 铺，含 2 空置）
  CommercialMerchant('5-101', '印刷'),
  CommercialMerchant('5-102', '云知 艺术文化工作室'),
  CommercialMerchant('5-103', '喜猫喜狗宠物店'),
  CommercialMerchant('5-104', '空置', vacant: true),
  CommercialMerchant('5-105', '宠物医院'),
  CommercialMerchant('5-106', '兔喜快递'),
  CommercialMerchant('5-107', '空置', vacant: true),
  CommercialMerchant('5-108', '北京青岱花艺设计有限公司'),
  CommercialMerchant('5-109', '焦糖糖宠物用品'),
  CommercialMerchant('5-110', '尊宝披萨'),
  CommercialMerchant('5-111', '麻辣香锅'),
  CommercialMerchant('5-112', '小屋烧烤'),
  CommercialMerchant('5-113', '沂蒙羊汤馆'),
  CommercialMerchant('5-114', '镜尚丝艺'),
  CommercialMerchant('5-115', '我爱我家'),
  CommercialMerchant('5-201', '海塘无国界餐吧'),
  CommercialMerchant('5-202', '海塘无国界餐吧'),
  CommercialMerchant('5-203', '海塘无国界餐吧'),
  // 2 号楼（1 铺，空置）
  CommercialMerchant('2-102', '空置', vacant: true),
];

/// 目前只有悦和园有商业台账；其他项目名录为空，走"手动填商户"保持可用。
List<CommercialMerchant> merchantsFor(String project) =>
    project == 'yueheyuan' ? kYueheyuanMerchants : const [];

int get merchantTotal => kYueheyuanMerchants.where((m) => !m.vacant).length;

/// 月份 key：patrol_C4_<房间号>，每户每月独立一条，互不覆盖
String c4CheckCode(String room) => 'patrol_C4_$room';
/// 烟道档案 code（跨月留存清洗日期 / 不涉及标记）
String c4FlueCode(String room) => 'patrol_C4_flue_$room';

/// 烟道清洗档案编码进 note（复用 fireChecklist 集合，不动云函数）
String encodeFlueArchive({required String cleanDate, required bool notApplicable}) =>
    'FLUE|clean=$cleanDate|na=${notApplicable ? 1 : 0}';

Map<String, dynamic> decodeFlueArchive(String note) {
  String clean = '';
  bool na = false;
  if (note.startsWith('FLUE|')) {
    for (final part in note.split('|').skip(1)) {
      if (part.startsWith('clean=')) clean = part.substring(6);
      if (part.startsWith('na=')) na = part.substring(3) == '1';
    }
  }
  return {'cleanDate': clean, 'notApplicable': na};
}

/// 月份加法（自动处理月末溢出，如 11-30 + 3 个月 = 次年 2-28）
DateTime addMonthsClamped(DateTime d, int months) {
  final m = d.month + months;
  final y = d.year + ((m - 1) ~/ 12);
  final mm = ((m - 1) % 12) + 1;
  final lastDay = DateTime(y, mm + 1, 0).day;
  return DateTime(y, mm, d.day > lastDay ? lastDay : d.day);
}

/// 烟道清洗是否到期需要检查：无日期→要查；已满 3 个月→要查；未满→免检
bool flueDueNow(String cleanDate, {DateTime? now}) {
  if (cleanDate.isEmpty) return true;
  final last = DateTime.tryParse(cleanDate);
  if (last == null) return true;
  final due = addMonthsClamped(last, 3);
  final n = now ?? DateTime.now();
  // 按日期比较（忽略时分秒），到到期日当天即提示
  final dueDay = DateTime(due.year, due.month, due.day);
  final nowDay = DateTime(n.year, n.month, n.day);
  return !nowDay.isBefore(dueDay);
}

/// 下次应查日期文案
String flueNextDueText(String cleanDate) {
  final last = DateTime.tryParse(cleanDate);
  if (last == null) return '';
  final due = addMonthsClamped(last, 3);
  return '${due.year}-${due.month.toString().padLeft(2, '0')}-${due.day.toString().padLeft(2, '0')}';
}
