import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yueheyuan_paiban/models.dart';
import 'package:yueheyuan_paiban/store.dart';
import 'package:yueheyuan_paiban/branch/specialops_constants.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('特种作业批量删除：本地逐单移除，云端关闭时仍可用', () async {
    SharedPreferences.setMockInitialValues({'yhy_cloud_on_v1': false});
    final store = AppStore();
    await store.load();
    store.specialOps.addAll([
      SpecialOpTicket(id: 'op_a', permitNo: 'A', status: 'completed'),
      SpecialOpTicket(id: 'op_b', permitNo: 'B', status: 'completed'),
      SpecialOpTicket(id: 'op_c', permitNo: 'C', status: 'pending'),
    ]);
    await store.deleteSpecialOp('op_a');
    await store.deleteSpecialOp('op_b');
    expect(store.specialOps.map((e) => e.id).toList(), ['op_c']);
  });

  test('特作驳回缺项 rejectDocs 序列化 round-trip 不丢失', () {
    final so = SpecialOpTicket(
      id: 'so_1', opType: 'hotwork', status: 'rejected',
      rejectReason: '缺动火证；需补充/整改：动火作业许可证、现场监护与灭火器材配置照片',
      rejectDocs: ['hotwork_permit', 'fire_watch'],
    );
    final json = so.toJson();
    final back = SpecialOpTicket.fromJson(json);
    expect(back.rejectDocs, ['hotwork_permit', 'fire_watch']);
    expect(back.rejectReason, contains('动火作业许可证'));
    expect(back.status, 'rejected');
  });

  test('特作状态机：驳回/重提合法，已批准不可倒回待审批由云端守卫兜底', () {
    expect(soCanTransition('pending', 'approved'), isTrue);
    expect(soCanTransition('pending', 'rejected'), isTrue);
    expect(soCanTransition('rejected', 'pending'), isTrue); // 补照重提
    expect(soCanTransition('approved', 'pending'), isFalse); // 正常流转不允许倒退
    expect(soCanTransition('approved', 'in_progress'), isTrue);
  });
}
