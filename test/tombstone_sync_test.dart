/// 回归测试：删除工单跨设备同步（poll 墓碑即时清理）
/// 背景：pull 曾因塞全量照片 base64 触发 504，导致别设备删单后本机墓碑同步不到。
/// 修复后 poll 直接带墓碑 id，本机无需等 pull 也能立即移除。
import 'package:flutter_test/flutter_test.dart';
import 'package:yueheyuan_paiban/store.dart';
import 'package:yueheyuan_paiban/models.dart';
import 'package:yueheyuan_paiban/constants.dart';

WorkOrder _order(String id) => WorkOrder(
      id: id, serial: '', room: '1号楼', content: 'test',
      creatorId: 'manager', assigneeId: 'u_li', reportTime: '2026-01-01 08:00',
    );

Task _task(String id) => Task(
      id: id, title: 'test', foundDate: '2026-01-01', foundTime: '08:00',
      building: '1号楼', unit: '', detail: '', dept: 'kefu', assigneeId: 'u_li',
      deadline: '2026-01-02', reviewDate: '2026-01-03', remark: '',
      status: stActing, creatorId: 'manager', created: '2026-01-01 08:00',
    );

void main() {
  test('tombstoneIdOf 能取到各模型主键', () {
    expect(tombstoneIdOf(_order('JHY-DBF-YHY-25-0010')), 'JHY-DBF-YHY-25-0010');
    expect(tombstoneIdOf(_task('t_9')), 't_9');
    expect(tombstoneIdOf(null), '');
    expect(tombstoneIdOf('plain string'), '');
  });

  test('applyTombstones 移除命中的工单，保留其它工单', () {
    final list = <dynamic>[
      _order('JHY-DBF-YHY-25-0001'),
      _order('JHY-DBF-YHY-25-0002'),
      _order('JHY-DBF-YHY-25-0003'),
    ];
    final changed = applyTombstones(['JHY-DBF-YHY-25-0002'], list);
    expect(changed, isTrue);
    expect(list.length, 2);
    expect(list.map((e) => (e as WorkOrder).id), ['JHY-DBF-YHY-25-0001', 'JHY-DBF-YHY-25-0003']);
  });

  test('applyTombstones 墓碑不匹配时不动数据', () {
    final list = <dynamic>[_order('JHY-DBF-YHY-25-0001')];
    final changed = applyTombstones(['JHY-DBF-YHY-25-9999'], list);
    expect(changed, isFalse);
    expect(list.length, 1);
  });

  test('applyTombstones 支持一次删多条 + 混合类型', () {
    final orders = <dynamic>[_order('A'), _order('B'), _order('C')];
    final tasks = <dynamic>[_task('t1'), _task('t2')];
    expect(applyTombstones(['A', 'C'], orders), isTrue);
    expect(orders.map((e) => (e as WorkOrder).id), ['B']);
    expect(applyTombstones(['t2'], tasks), isTrue);
    expect(tasks.map((e) => (e as Task).id), ['t1']);
  });

  test('状态提醒冷却：首次响铃，短时间内同状态不重复，超时后恢复', () {
    expect(isStatusNotifyCooling(0, 100000), isFalse); // 首次不冷却
    expect(isStatusNotifyCooling(100000, 100000 + 30000), isTrue); // 30秒内冷却
    expect(isStatusNotifyCooling(100000, 100000 + 91000), isFalse); // 91秒后恢复
  });
}
