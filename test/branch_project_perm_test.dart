import 'package:flutter_test/flutter_test.dart';
import 'package:yueheyuan_paiban/models.dart';

void main() {
  AppUser user(List<String> projects, {String role = 'executor'}) => AppUser(
        id: 'u1', name: '测试', password: '', phone: '', dept: 'kefu', org: 'property',
        role: role, branchProjects: projects,
      );

  test('只授权汇景苑：仅汇景苑可见，景和园/悦和园都不可见', () {
    final u = user(['huijingyuan']);
    expect(u.canSeeBranchProject('huijingyuan'), isTrue);
    expect(u.canSeeBranchProject('jingheyuan'), isFalse);
    expect(u.canSeeBranchProject('yueheyuan'), isFalse);
    expect(u.visibleBranchProjectKeys(), ['huijingyuan']);
  });

  test('空授权不再全通：仅退回悦和园本部', () {
    final u = user([]);
    expect(u.canSeeBranchProject('yueheyuan'), isTrue);
    expect(u.canSeeBranchProject('huijingyuan'), isFalse);
    expect(u.canSeeBranchProject('jingheyuan'), isFalse);
  });

  test('管理员仍全通 6 项目', () {
    final admin = user([], role: 'admin');
    expect(admin.visibleBranchProjectKeys().length, 6);
    expect(admin.canSeeBranchProject('jingheyuan'), isTrue);
  });

  test('未审批用户无任何项目权限', () {
    final u = AppUser(
      id: 'u2', name: '待审', password: '', phone: '', dept: 'kefu', org: 'property',
      role: 'executor', branchProjects: ['huijingyuan'], approved: false,
    );
    expect(u.canSeeBranchProject('huijingyuan'), isFalse);
    expect(u.visibleBranchProjectKeys(), isEmpty);
  });
}
