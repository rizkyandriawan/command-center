import 'package:flutter/material.dart';

class AppTheme {
  // Windows 11 Task Manager inspired dark theme
  static const background = Color(0xFF1C1C1C);
  static const surface = Color(0xFF2D2D2D);
  static const surfaceLight = Color(0xFF383838);
  static const surfaceHover = Color(0xFF404040);
  static const border = Color(0xFF404040);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFAAAAAA);
  static const accent = Color(0xFF60CDFF);
  static const accentDim = Color(0xFF0078D4);
  static const danger = Color(0xFFFF6B6B);
  static const warning = Color(0xFFFFB347);
  static const success = Color(0xFF4ECB71);
  static const chartBlue = Color(0xFF60CDFF);
  static const chartOrange = Color(0xFFFF8C00);
  static const chartGreen = Color(0xFF4ECB71);
  static const chartPurple = Color(0xFFB4A0FF);

  static ThemeData get darkTheme => ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          surface: surface,
          onSurface: textPrimary,
        ),
        fontFamily: 'Segoe UI',
        textTheme: const TextTheme(
          bodyMedium: TextStyle(fontSize: 13, color: textPrimary),
          bodySmall: TextStyle(fontSize: 12, color: textSecondary),
          titleMedium: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w600, color: textPrimary),
          headlineSmall: TextStyle(
              fontSize: 20, fontWeight: FontWeight.w600, color: textPrimary),
        ),
        dividerColor: border,
        scrollbarTheme: ScrollbarThemeData(
          thumbColor: WidgetStateProperty.all(surfaceLight),
          radius: const Radius.circular(4),
        ),
      );
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

String formatBytesPerSec(int bytes) {
  return '${formatBytes(bytes)}/s';
}
