import 'package:flutter/services.dart';

/// 桌面图标角标（小红点 / 新消息数）。
///
/// Android 端通过一条静默通知的 number 实现，不依赖第三方库：
///  - count>0：显示角标（新派单 + 管理员待审批数量）
///  - count=0：撤销通知，角标消失
///  - 部分国产机型需在「设置 → 通知 → 桌面图标角标」里打开本应用
/// iOS / 原生未接入时静默，不影响任何功能。
class AppBadge {
  // 必须与 MainActivity.kt 注册的 CHANNEL 一致，否则角标调用永远打不到原生
  static const MethodChannel _channel = MethodChannel('yhy/notify');

  static Future<void> setCount(int count) async {
    try {
      await _channel.invokeMethod<void>('setBadge', {'count': count < 0 ? 0 : count});
    } catch (_) {
      // 静默：角标失败不能影响派单数据
    }
  }
}
