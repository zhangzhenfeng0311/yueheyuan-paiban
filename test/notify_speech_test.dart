import 'package:flutter_test/flutter_test.dart';
import 'package:yueheyuan_paiban/notify_sound.dart';

void main() {
  test('新工单：播报标题摘要', () {
    final s = NotifySound.messageFor(['3号楼203漏水']);
    expect(s, contains('您有新的工单'));
    expect(s, contains('3号楼203漏水'));
    expect(s, contains('请及时处理'));
  });

  test('待验收 / 被退回分别播报', () {
    expect(NotifySound.messageFor(['待你验收：3号楼漏水']), contains('您有待验收的工单'));
    expect(NotifySound.messageFor(['你的单被退回：电梯维修']), contains('您的工单被退回'));
  });

  test('验收通过闭环：通知接单人，不混为新工单', () {
    final s = NotifySound.messageFor(['你的单已验收通过：3号楼漏水']);
    expect(s, contains('您的工单已验收通过'));
    expect(s, contains('已闭环'));
    expect(s, isNot(contains('您有新的工单')));
  });

  test('多事件合并成一条，审批也播报', () {
    final s = NotifySound.messageFor([
      '巡视单A',
      '待你验收：内部单B',
      '你的单被打回：巡视单C',
    ], approvalNew: true);
    expect(s, contains('您有新的工单'));
    expect(s, contains('您有待验收的工单'));
    expect(s, contains('您的工单被退回'));
    expect(s, contains('您有新的审批申请'));
  });

  test('特种作业审批通过/驳回分别播报，不混为新工单', () {
    final ok = NotifySound.messageFor(['你的特种作业已批准：动火作业TEST-001']);
    expect(ok, contains('特种作业审批已通过'));
    expect(ok, contains('可以开工'));
    expect(ok, isNot(contains('您有新的工单')));
    final no = NotifySound.messageFor(['你的特种作业被驳回：有限空间作业TEST-002']);
    expect(no, contains('特种作业审批被驳回'));
    expect(no, contains('补充资料'));
  });

  test('无消息不播报，长标题截断', () {
    expect(NotifySound.messageFor(const []), isEmpty);
    final s = NotifySound.messageFor(['一号院二号楼三单元四层五号六室七栋八区九号楼十单元复杂漏水点需要尽快处理']);
    expect(s.length, lessThan(60));
    expect(s, contains('等，请及时处理'));
  });
}
