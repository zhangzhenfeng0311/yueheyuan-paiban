/// 综合治理台账 · 业务分类元数据（7 类 + legacy 兜底）
/// 字段口径对齐小程序 7 类治理工单 + 画布 gov_tickets 镜像

import 'package:flutter/material.dart';
import '../models.dart';

class GovBizMeta {
  final String code;       // dongwu/fz/qunzufang/weiting/weijian/renovation/riwp/legacy
  final String label;      // 业务中文名
  final IconData icon;
  final int colorInt;      // 0xAARRGGBB
  /// 状态标签映射：源 status 原文 → (显示文字, 颜色Hex, 是否已闭环)
  final Map<String, List<String>> statusMap;

  const GovBizMeta(
    this.code, this.label, this.icon, this.colorInt,
    this.statusMap,
  );

  Color get color => Color(colorInt);
}

/// 7 类业务元数据（与小程序 7 个模块 1:1 对齐）
const List<GovBizMeta> kGovBizList = [
  GovBizMeta(
    'weiting', '机动车违停', Icons.local_car_outlined, 0xFFE8912C,
    {
      '待处理':  ['待处理', 'FFE8912C', '0'],
      '处理中':  ['处理中', 'FF8F6CF2', '0'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
      '整改中':  ['整改中', 'FFE34B4B', '0'],
      '已整改':  ['已整改', 'FF1FB573', '1'],
      '未整改':  ['未整改', 'FFE8912C', '0'],
      '已清理':  ['已清理', 'FF1FB573', '1'],
      '待清理':  ['待清理', 'FFE8912C', '0'],
      '已存放':  ['已存放', 'FF1FB573', '1'],
      '确认':    ['已确认', 'FF1FB573', '1'],
      '未确认':  ['未确认', 'FFE8912C', '0'],
    },
  ),
  GovBizMeta(
    'fz', '非机动车清理', Icons.electric_bike_outlined, 0xFF3D8BF2,
    {
      '待处理':  ['待处理', 'FFE8912C', '0'],
      '清理中':  ['清理中', 'FF8F6CF2', '0'],
      '已存放':  ['已存放', 'FF1FB573', '1'],
      '待清理':  ['待清理', 'FFE8912C', '0'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
      '已整改':  ['已整改', 'FF1FB573', '1'],
      '未整改':  ['未整改', 'FFE8912C', '0'],
      '进行中':  ['进行中', 'FF8F6CF2', '0'],
    },
  ),
  GovBizMeta(
    'riwp', '日常堆物', Icons.storage_outlined, 0xFFD4302B,
    {
      '待处理':  ['待处理', 'FFE8912C', '0'],
      '已清理':  ['已清理', 'FF1FB573', '1'],
      '待清理':  ['待清理', 'FFE8912C', '0'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
      '未清理':  ['未清理', 'FFE8912C', '0'],
      '无法联系': ['无法联系', 'FFE34B4B', '0'],
    },
  ),
  GovBizMeta(
    'qunzufang', '群租房治理', Icons.apartment_outlined, 0xFF8F6CF2,
    {
      '待处理':  ['待处理', 'FFE8912C', '0'],
      '核实中':  ['核实中', 'FF8F6CF2', '0'],
      '已确认':  ['已确认', 'FF1FB573', '1'],
      '未确认':  ['未确认', 'FFE8912C', '0'],
      '已上报':  ['已上报', 'FFF0AA2C', '0'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
    },
  ),
  GovBizMeta(
    'weijian', '违法建设', Icons.construction_outlined, 0xFFE34B4B,
    {
      '待处理':  ['待处理', 'FFE8912C', '0'],
      '整改中':  ['整改中', 'FF8F6CF2', '0'],
      '已整改':  ['已整改', 'FF1FB573', '1'],
      '未整改':  ['未整改', 'FFE8912C', '0'],
      '进行中':  ['进行中', 'FF8F6CF2', '0'],
      '已复查':  ['已复查', 'FF1FB573', '1'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
    },
  ),
  GovBizMeta(
    'renovation', '装修管理', Icons.construction_outlined, 0xFF9B6BE8,
    {
      '登记':    ['登记', 'FFE8912C', '0'],
      '巡查中':  ['巡查中', 'FF8F6CF2', '0'],
      '已整改':  ['已整改', 'FF1FB573', '1'],
      '未整改':  ['未整改', 'FFE8912C', '0'],
      '进行中':  ['进行中', 'FF8F6CF2', '0'],
      '竣工':    ['竣工', 'FF1FB573', '1'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
    },
  ),
  GovBizMeta(
    'dongwu', '动物管理', Icons.pets_outlined, 0xFF1ABC9C,
    {
      '待处理':  ['待处理', 'FFE8912C', '0'],
      '处理中':  ['处理中', 'FF8F6CF2', '0'],
      '已闭环':  ['已闭环', 'FF1FB573', '1'],
    },
  ),
];

/// legacy 兜底分类：未知 biz 时用
const GovBizMeta kGovLegacy = GovBizMeta(
  'legacy', '综合治理', Icons.category_outlined, 0xFF707B8E,
  {
    '待处理':  ['待处理', 'FFE8912C', '0'],
    '处理中':  ['处理中', 'FF8F6CF2', '0'],
    '已闭环':  ['已闭环', 'FF1FB573', '1'],
  },
);

GovBizMeta govBizOf(String biz) {
  for (final b in kGovBizList) {
    if (b.code == biz) return b;
  }
  return kGovLegacy;
}

String govBizLabel(String biz) => govBizOf(biz).label;

/// 状态 → 显示三元组 [text, colorHex, isClosed]；未匹配回退 [原文, 灰, '0']
List<String> govStatusMeta(GovTicket ticket) {
  final meta = govBizOf(ticket.biz);
  final s = ticket.status.trim();
  if (s.isEmpty) return const ['未填写', '0xFF707B8E', '0'];
  final hit = meta.statusMap[s];
  if (hit != null) return hit;
  return [s, '0xFF707B8E', '0'];
}

int _parseColor(String hex) {
  final raw = hex.startsWith('0x') ? hex.substring(2) : hex;
  return int.parse(raw, radix: 16);
}

Color govStatusColor(GovTicket t) => Color(_parseColor(govStatusMeta(t)[1]));
String govStatusLabel(GovTicket t) => govStatusMeta(t)[0];
bool govIsClosed(GovTicket t) => govStatusMeta(t)[2] == '1';
