/// 崩溃日志桥接：原生 MainActivity 装了 UncaughtExceptionHandler，
/// 把崩溃栈写到 files/crash.log；这里启动时读出来，有就弹窗显示，方便远程排障。
import 'package:flutter/services.dart';

class CrashReport {
  static const MethodChannel _ch = MethodChannel('yhy/crash');

  static Future<String?> read() async {
    try {
      return await _ch.invokeMethod<String?>('readCrash');
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      await _ch.invokeMethod('clearCrash');
    } catch (_) {}
  }
}
