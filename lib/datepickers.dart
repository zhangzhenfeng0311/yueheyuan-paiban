/// 中文日期/时间选择器统一入口。
///
/// 根因：系统 Material 选择器默认英文（Mon, Aug 24 / S M T W T F S / Cancel / OK），
/// 因为整个 App 没挂中文 Localizations。现已在 main.dart 的 MaterialApp 挂上
/// 全局中文 locale，日期选择器的"年/月/日、星期表头"会自动中文化。
/// 本文件统一封装调用：中文 确定/取消 文本 + 时间选择器套深色主题，
/// 让"几点几分"不刺眼、更顺眼，全 App 风格一致。
///
/// 用法：把原来 showDatePicker(...) / showTimePicker(...) 的调用替换为
/// cnPickDate(...) / cnPickTime(...)，参数基本一致。

import 'package:flutter/material.dart';

/// 中文日期选择器（年月日自动中文，来自 MaterialApp 全局 locale）。
Future<DateTime?> cnPickDate(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String helpText = '选择日期',
}) {
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    helpText: helpText,
    cancelText: '取消',
    confirmText: '确定',
  );
}

/// 中文时间选择器，套深色玻璃拟态主题，"几点几分"更顺眼。
Future<TimeOfDay?> cnPickTime(
  BuildContext context, {
  required TimeOfDay initialTime,
}) {
  final dark = ColorScheme.fromSeed(
    seedColor: const Color(0xFFD4302B),
    brightness: Brightness.dark,
  );
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    helpText: '选择时间',
    cancelText: '取消',
    confirmText: '确定',
    builder: (context, child) => Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: dark,
        dialogBackgroundColor: const Color(0xFF1A1D24),
        cardColor: const Color(0xFF1A1D24),
      ),
      child: child!,
    ),
  );
}

/// 格式化 TimeOfDay → "08:30"。
String fmtTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// 格式化 DateTime → "2026-08-24"。
String fmtDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
