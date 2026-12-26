import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const Color bgPrimary = Color(0xFF0B0F17);
  static const Color bgSurface = Color(0xFF131A26);
  static const Color bgCard = Color(0xFF1A2332);

  static const Color accentCyan = Color(0xFF00E5FF);
  static const Color accentFuchsia = Color(0xFFC2185B);
  static const Color accentYellow = Color(0xFFF59E0B);
  static const Color accentGreen = Color(0xFF10B981);

  static ThemeData darkTheme({double textScale = 1.0}) {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bgPrimary,
      colorScheme: const ColorScheme.dark(
        primary: accentCyan,
        secondary: accentFuchsia,
        tertiary: accentGreen,
        surface: bgSurface,
        error: accentFuchsia,
      ),
      cardColor: bgCard,
      appBarTheme: const AppBarTheme(
        backgroundColor: bgSurface,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      textTheme: base.textTheme.apply(
        fontSizeFactor: textScale,
        bodyColor: Colors.white,
        displayColor: Colors.white,
      ),
    );
  }
}
