import 'package:flutter_test/flutter_test.dart';
import 'package:yueheyuan_paiban/branch/branch_constants.dart';
import 'package:yueheyuan_paiban/models.dart';

void main() {
  FireHazard h(String no, String status, {String project = 'yueheyuan'}) =>
      FireHazard(id: no, no: no, project: project, status: status, foundAt: '2026-11-27T06:25:00');

  test('隐患台账筛选：未闭环 = 待整改 + 待复核，已闭环单列', () {
    final all = [
      h('FH-001', hsPending),
      h('FH-002', hsRectified),
      h('FH-003', hsClosed),
      h('FH-004', hsPending),
    ];
    final open = all.where((x) => x.isOpen).toList();
    final closed = all.where((x) => x.status == hsClosed).toList();
    expect(open.length, 3);
    expect(closed.length, 1);
    expect(open.map((x) => x.no).toList(), ['FH-001', 'FH-002', 'FH-004']);
  });

  test('多选导出：按选中 id 精确取单，跨项目不串', () {
    final all = [
      h('FH-001', hsPending),
      h('FH-002', hsClosed),
      h('FH-003', hsPending, project: 'huijingyuan'),
    ];
    final selected = {'FH-002'};
    final picked = all.where((x) => selected.contains(x.id)).toList();
    expect(picked.length, 1);
    expect(picked.first.no, 'FH-002');
  });

  test('风险 / 状态字典映射完整（导出列不显示原始英文）', () {
    expect(hazardRiskLabel('high'), '重大');
    expect(hazardRiskLabel('mid'), '一般');
    expect(hazardRiskLabel('low'), '轻微');
    expect(kHazardStatusLabel[hsPending], '待整改');
    expect(kHazardStatusLabel[hsRectified], '待复核');
    expect(kHazardStatusLabel[hsClosed], '已闭环');
  });
}
