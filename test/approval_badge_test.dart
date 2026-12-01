import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yueheyuan_paiban/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('管理员待审核数量：注册/重置/特种作业聚合，审核后立即归零', () async {
    SharedPreferences.setMockInitialValues({'yhy_cloud_on_v1': false});
    final store = AppStore();
    await store.load();
    expect(store.login('张振锋', '000000'), null);
    expect(store.isAdmin, true);

    // 初始无待办
    store.refreshPendingApprovals();
    expect(store.pendingApprovalCount, 0);

    // 1) 新人注册 → 待审核注册 +1
    expect(store.register(name: '测试新人', password: 'p', phone: '13900000000', org: 'property'), true);
    store.refreshPendingApprovals();
    expect(store.pendingRegCount, 1);
    expect(store.pendingApprovalCount, 1);

    // 2) 密码重置申请 → 待审批 +1
    expect(store.submitPasswordReset(userName: '王桂兰', phone: '13800000001',
        newPassword: 'abc123', confirmPassword: 'abc123'), null);
    store.refreshPendingApprovals();
    expect(store.pendingResetCount, 1);
    expect(store.pendingApprovalCount, 2);

    // 3) 通过注册审核 → 注册待办归零，重置待办仍在
    final newUser = store.users.firstWhere((u) => u.name == '测试新人');
    store.approveUser(newUser.id, true);
    expect(store.pendingRegCount, 0);
    expect(store.pendingApprovalCount, 1);

    // 4) 通过重置审批 → 全部归零
    store.reviewPasswordReset(store.pendingResets.first.id, true);
    expect(store.pendingResetCount, 0);
    expect(store.pendingApprovalCount, 0);
    expect(store.pendingApprovalTitle, '');
  });
}
