import 'package:flutter/services.dart';

/// 后台新消息提醒保活（Android 前台服务）。
///
/// App 退到后台后，系统冻结 Dart Timer，原来 20 秒一次的轮询会停摆，
/// 导致「后台有信息不响，打开 App 才响」。退后台时启动静默前台服务保活，
/// 让轮询继续运行；回前台 / 退出登录时停止。
class KeepAliveService {
  static const MethodChannel _channel = MethodChannel('yhy/keepalive');

  static Future<void> start() async {
    try {
      await _channel.invokeMethod<void>('start', <String, dynamic>{
        'title': '悦和园巡查派单',
        'text': '后台新消息提醒运行中',
      });
    } catch (_) {
      // 保活失败不影响前台功能
    }
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
  }
}
