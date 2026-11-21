import 'package:flutter/material.dart';
import 'constants.dart';

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(colorBg),
    colorScheme: ColorScheme.dark(
      primary: const Color(colorRed),
      secondary: const Color(colorGold),
      surface: const Color(colorPanel),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: const Color(colorRedDeep),
      foregroundColor: Colors.white,
      centerTitle: true,
      titleTextStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
    cardTheme: CardTheme(
      color: const Color(colorPanel),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(colorRed),
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withOpacity(0.06),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      hintStyle: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 13),
    ),
  );
}
