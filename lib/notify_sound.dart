import 'package:flutter/services.dart';

/// 有工单 → 语音播报。
///
/// 走 Android 原生系统中文 TTS（不打包语音文件、包体不变）：
///  - 新派单 / 待验收 / 被退回 / 新审批，按事件拼成一句话念出来
///  - 手机没有中文语音包时，原生自动回退系统通知铃声 + 短震动，提醒不会丢
///  - 原生未接入（iOS / 模拟器）时静默，不影响任何功能
class NotifySound {
  static const MethodChannel _channel = MethodChannel('yhy/notify');

  /// 个人中心试听用的固定文案
  static const String demoText = '您有新的工单，请及时处理。';

  static Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await _channel.invokeMethod<void>('speak', <String, dynamic>{'text': text});
    } catch (_) {
      // 静默：播报失败不能影响派单数据
    }
  }

  /// 兼容旧调用：播报固定新单提示词
  static Future<void> playNewOrder() => speak(demoText);

  /// 把一轮轮询到的消息拼成播报词：新工单 → 待验收/复查 → 被退回/打回 → 待审批。
  /// [titles] 是轮询 fresh 里的标题，状态类标题形如「待你验收：xxx」「你的单被退回：xxx」。
  static String messageFor(List<String> titles, {bool approvalNew = false}) {
    final newOrders = <String>[];
    final verify = <String>[];
    final returned = <String>[];
    final accepted = <String>[]; // 验收通过闭环：通知接单人
    final opApproved = <String>[]; // 危险作业审批通过：通知申报人
    final opRejected = <String>[]; // 危险作业被驳回：通知申报人
    for (final raw in titles) {
      final t = raw.trim();
      if (t.isEmpty) continue;
      if (t.startsWith('待你验收：') || t.startsWith('待你复查：')) {
        verify.add(t.substring(t.indexOf('：') + 1));
      } else if (t.startsWith('你的单被退回：') || t.startsWith('你的单被打回：')) {
        returned.add(t.substring(t.indexOf('：') + 1));
      } else if (t.startsWith('你的单已验收通过：') || t.startsWith('你的巡视单已复查通过：')) {
        accepted.add(t.substring(t.indexOf('：') + 1));
      } else if (t.startsWith('你的危险作业已批准：')) {
        opApproved.add(t.substring(t.indexOf('：') + 1));
      } else if (t.startsWith('你的危险作业被驳回：')) {
        opRejected.add(t.substring(t.indexOf('：') + 1));
      } else {
        newOrders.add(t);
      }
    }
    final parts = <String>[];
    if (newOrders.isNotEmpty) {
      final first = _brief(newOrders.first);
      parts.add(first.isEmpty ? '您有新的工单，请及时处理' : '您有新的工单，$first，请及时处理');
    }
    if (verify.isNotEmpty) parts.add('您有待验收的工单，请及时处理');
    if (returned.isNotEmpty) parts.add('您的工单被退回，请查看');
    if (accepted.isNotEmpty) parts.add('您的工单已验收通过，已闭环');
    if (opApproved.isNotEmpty) parts.add('您的危险作业审批已通过，可以开工');
    if (opRejected.isNotEmpty) parts.add('您的危险作业审批被驳回，请补充资料后重提');
    if (approvalNew) parts.add('您有新的审批申请，请及时处理');
    if (parts.isEmpty) return '';
    final msg = parts.join('。');
    return msg.length > 90 ? msg.substring(0, 90) : msg;
  }

  /// 标题过长时只念前 18 个字，避免语音拖太长
  static String _brief(String title) {
    final s = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return '';
    return s.length <= 18 ? s : '${s.substring(0, 18)}等';
  }
}
