import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yueheyuan_paiban/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('派工单号只增不减，删单后不复用旧号', () async {
    SharedPreferences.setMockInitialValues({'yhy_cloud_on_v1': false});
    final store = AppStore();
    await store.load();
    store.orderSeq = 2; // 模拟 0001/0002 已删除（云端墓碑仍在）
    expect(store.nextOrderId(), 'JHY-DBF-YHY-25-0003');
    expect(store.nextOrderId(), 'JHY-DBF-YHY-25-0004');
    // 老单号吸收后也不回退
    store.absorbOrderNo('JHY-DBF-YHY-25-0002');
    expect(store.nextOrderId(), 'JHY-DBF-YHY-25-0005');
  });
}
