// lib/theme/app_theme.dart
import 'package:flutter/material.dart';

const Color primaryColor = Color(0xFF0D47A1);
const Color accentColor = Color(0xFFFF9800);
const Color darkSurfaceColor = Color(0xFF0F172A);

class AppTheme {
  static final ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    primaryColor: primaryColor,
    scaffoldBackgroundColor: darkSurfaceColor, // خلفية موحدة لمنع الوميض
    canvasColor: darkSurfaceColor,
    fontFamily: 'Cairo',
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF1E2230),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    colorScheme: const ColorScheme.dark(
      primary: primaryColor,
      secondary: accentColor,
      surface: Color(0xFF1E2230),
    ),
  );

  static final ThemeData lightTheme =
      darkTheme; // اعتماد نفس الأساس اللوني الموحد
}
