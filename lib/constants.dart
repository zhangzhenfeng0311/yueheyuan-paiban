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
  if (code == 'manager') return '项目经理';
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

// ============ 主题色 ============
const int colorRed = 0xFFD4302B;
const int colorRedDeep = 0xFF7D1A17;
const int colorGold = 0xFFF0AA2C;
const int colorBg = 0xFF101218;
const int colorPanel = 0xFF1A1D24;
