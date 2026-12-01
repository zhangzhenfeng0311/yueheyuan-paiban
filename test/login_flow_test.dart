import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yueheyuan_paiban/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('登录 / 重置申请 / 审批 / 改密码全链路', () async {
    SharedPreferences.setMockInitialValues({'yhy_cloud_on_v1': false});
    final store = AppStore();
    await store.load();

    // 1. 未登录时不能绕过密码切身份
    expect(store.loggedIn, false);
    expect(store.loginAs('manager'), false);

    // 2. 正确密码登录
    expect(store.login('张振锋', '000000'), null);
    expect(store.loggedIn, true);
    expect(store.me.name, '张振锋');
    expect(store.isAdmin, true);

    // 3. 错误密码 / 不存在用户名被拒
    store.logout();
    expect(store.login('张振锋', 'wrong'), '密码错误，请重新输入');
    expect(store.login('不存在的人', '000000'), contains('用户名不存在'));

    // 4. 普通用户提交重置申请
    expect(store.submitPasswordReset(
      userName: '王桂兰', phone: '13800000001',
      newPassword: 'new888', confirmPassword: 'new888',
    ), null);
    expect(store.pendingResets.length, 1);

    // 5. 未生效前旧密码仍可登录、新密码不行
    expect(store.login('王桂兰', '000000'), null);
    store.logout();
    expect(store.login('王桂兰', 'new888'), '密码错误，请重新输入');

    // 6. 管理员审批后新密码生效
    expect(store.login('张振锋', '000000'), null);
    final id = store.pendingResets.first.id;
    expect(store.reviewPasswordReset(id, true), true);
    expect(store.pendingResets.isEmpty, true);
    expect(store.login('王桂兰', 'new888'), null);
    store.logout();
    expect(store.login('王桂兰', '000000'), '密码错误，请重新输入');

    // 7. 本人改密码
    expect(store.login('张振锋', '000000'), null);
    expect(store.changePassword('000000', 'admin999'), null);
    store.logout();
    expect(store.login('张振锋', 'admin999'), null);

    store.stopIncomingPolling();
  });
}
