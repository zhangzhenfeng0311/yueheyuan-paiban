import 'package:flutter_test/flutter_test.dart';
import 'package:yueheyuan_paiban/branch/branch_constants.dart';
import 'package:yueheyuan_paiban/models.dart';

void main() {
  FireHazard h(String code, String status, {String project = 'yueheyuan'}) => FireHazard(
        id: code, no: code, project: project, sourceCode: code, status: status,
      );

  test('完整编码 patrol_C1 有关联工单 → 判定未闭环', () {
    final list = [h('patrol_C1', 'pending')];
    expect(hasOpenHazardForCheck(list, 'yueheyuan', 'patrol', 'C1'), isTrue);
  });

  test('裸编码 C1（历史数据）也能识别', () {
    expect(hasOpenHazardForCheck([h('C1', 'rectified')], 'yueheyuan', 'patrol', 'C1'), isTrue);
  });

  test('工单闭环后不再警示；其他项目/其他检查项不串', () {
    expect(hasOpenHazardForCheck([h('patrol_C1', 'closed')], 'yueheyuan', 'patrol', 'C1'), isFalse);
    expect(hasOpenHazardForCheck([h('patrol_C1', 'pending', project: 'huijingyuan')], 'yueheyuan', 'patrol', 'C1'), isFalse);
    expect(hasOpenHazardForCheck([h('patrol_C2', 'pending')], 'yueheyuan', 'patrol', 'C1'), isFalse);
  });
}
