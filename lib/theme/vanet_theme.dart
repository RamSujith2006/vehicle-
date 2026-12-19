import 'package:flutter/material.dart';

class VanetColors {
  static const Color navyBar = Color(0xFF0E3A75);
  static const Color primaryBlue = Color(0xFF1363DF);
  static const Color softBlueBg = Color(0xFFEAF2FD);
  static const Color highlightCardBg = Color(0xFFF2F7FF);

  static const Color background = Color(0xFFF5F7FA);
  static const Color surface = Colors.white;
  static const Color border = Color(0xFFE2E8F0);

  static const Color warningOrange = Color(0xFFEA580C);
  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color alertRed = Color(0xFFDC2626);
  static const Color successGreen = Color(0xFF16A34A);
  static const Color successGreenSoft = Color(0xFFDCFCE7);

  static const Color textDark = Color(0xFF111827);
  static const Color textMuted = Color(0xFF6B7280);
}

class VanetTheme {
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: VanetColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: VanetColors.navyBar,
        primary: VanetColors.primaryBlue,
        surface: VanetColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: VanetColors.navyBar,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: VanetColors.primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(double.infinity, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
