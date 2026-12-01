/// xlsx 兼容层：修复 excel 4.0.6 解析 WPS 保存表格时的崩溃
/// （custom numFmtId starts at 164 but found a value of 41）
///
/// 做法：解包 zip → 剥掉 styles.xml 的 <numFmts> 定义，把 cellXfs 里对自定义格式
/// numFmtId="4x" 的引用改回 0（General）→ 其余条目全部 STORE 原样拷贝重打包。
/// 已在「二次装修」WPS 表上实测通过（9 户在册房号正确读出）。
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

Uint8List normalizeXlsxForExcel(List<int> bytes) {
  final out = Uint8List.fromList(bytes);
  try {
    final zc = ZipDecoder().decodeBytes(out);
    final newArc = Archive();
    var patched = false;
    for (final f in zc) {
      final raw = f.content as List<int>;
      if (f.name == 'xl/styles.xml') {
        var s = utf8.decode(raw, allowMalformed: true);
        final had = RegExp(r'<numFmts count="\d+">.*?</numFmts>', dotAll: true).hasMatch(s);
        s = s.replaceAll(RegExp(r'<numFmts count="\d+">.*?</numFmts>', dotAll: true), '');
        s = s.replaceAll(RegExp(r'numFmtId="4\d"'), 'numFmtId="0"');
        newArc.addFile(ArchiveFile(f.name, 0, s, ArchiveFile.STORE));
        patched = patched || had;
      } else {
        newArc.addFile(ArchiveFile(f.name, 0, raw, ArchiveFile.STORE));
      }
    }
    if (!patched) return out;
    return Uint8List.fromList(ZipEncoder().encode(newArc)!);
  } catch (_) {
    return out; // 归一化失败 → 原字节交给解析器兜底
  }
}
