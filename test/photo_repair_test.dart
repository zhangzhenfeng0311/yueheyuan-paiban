import 'package:flutter_test/flutter_test.dart';
import 'package:yueheyuan_paiban/photo_repair.dart';
import 'package:yueheyuan_paiban/photo_service.dart';
import 'package:yueheyuan_paiban/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('云图引用 / 空路径 / 非本地路径保持不变', () async {
    await PhotoRepair.run(() async {
      final json = <String, dynamic>{
        'photoPaths': ['cimg://p_abc', '', 'http://x/y.png'],
      };
      final changed = await PhotoRepair.repairJsonPhotos(json, listKeys: const ['photoPaths']);
      expect(changed, isFalse);
      expect(json['photoPaths'], ['cimg://p_abc', '', 'http://x/y.png']);
    });
  });

  test('不存在的本地文件跳过（其他设备无该文件）', () async {
    await PhotoRepair.run(() async {
      final json = <String, dynamic>{
        'photoPaths': ['/data/user/0/com.yueheyuan.yueheyuan_paiban/not_exist_999.png'],
      };
      final changed = await PhotoRepair.repairJsonPhotos(json, listKeys: const ['photoPaths']);
      expect(changed, isFalse);
      expect(json['photoPaths'][0], startsWith('/data/'));
    });
  });

  test('docPhotos map 字段结构被正确保留', () async {
    await PhotoRepair.run(() async {
      final json = <String, dynamic>{
        'docPhotos': <String, dynamic>{
          'biz_license': ['cimg://p_1'],
          'worker_certs': <String>[],
        },
      };
      final changed = await PhotoRepair.repairJsonPhotos(json, mapKeys: const ['docPhotos']);
      expect(changed, isFalse);
      final m = json['docPhotos'] as Map<String, List<String>>;
      expect(m['biz_license'], ['cimg://p_1']);
      expect(m['worker_certs'], isEmpty);
    });
  });

  test('嵌套 feedback.photoPaths 结构被正确保留（巡视反馈照补传）', () async {
    await PhotoRepair.run(() async {
      final json = <String, dynamic>{
        'feedback': <String, dynamic>{
          'status': '已完成', 'note': 'x',
          'photoPaths': ['cimg://fb_1', 'cimg://fb_2'],
        },
      };
      final changed = await PhotoRepair.repairJsonPhotos(json, nestedListKeys: const ['feedback.photoPaths']);
      expect(changed, isFalse);
      final fb = json['feedback'] as Map<String, dynamic>;
      expect(fb['status'], '已完成');
      expect(fb['photoPaths'], ['cimg://fb_1', 'cimg://fb_2']);
    });
  });

  test('派工单下单照与完工照双字段各自独立 round-trip', () {
    final o = WorkOrder(
      id: 'o1', serial: 'No.0001', room: '1-101', content: '漏水',
      creatorId: 'a', assigneeId: 'b', reportTime: '2026-11-27 13:00',
      reportPhotoPaths: ['cimg://before1'],   // 下单报修照
      photoPaths: ['cimg://after1'],          // 完工现场照
    );
    final j = o.toJson();
    expect(j['reportPhotoPaths'], ['cimg://before1']);
    expect(j['photoPaths'], ['cimg://after1']);
    final back = WorkOrder.fromJson(j);
    expect(back.reportPhotoPaths, ['cimg://before1']);
    expect(back.photoPaths, ['cimg://after1']);
    // copyWith 改完工照不应动下单照
    final done = o.copyWith(photoPaths: ['cimg://after2']);
    expect(done.photoPaths, ['cimg://after2']);
    expect(done.reportPhotoPaths, ['cimg://before1']);
  });

  test('isCloud 识别', () {
    expect(PhotoService.isCloud('cimg://p_x'), isTrue);
    expect(PhotoService.isCloud('/data/user/0/a.png'), isFalse);
  });
}
