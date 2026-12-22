import 'package:flutter/material.dart';

class AppColors {
  static const ink = Color(0xFF1A1A1E);
  static const inkSub = Color(0xFF46464E);
  static const muted = Color(0xFF6C6C75);
  static const faint = Color(0xFFA0A0A8);
  static const surface = Color(0xFFF3F3F4);
  static const card = Color(0xFFFFFFFF);
  static const cardTint = Color(0xFFF8F8F9);
  static const line = Color(0x14000000);
  static const lineStrong = Color(0x21000000);
  static const accent = Color(0xFF5E6AD2);
  static const accentInk = Color(0xFF4A54B0);
  static const selected = Color(0x175E6AD2);
  static const danger = Color(0xFFB42318);
}

class AppRadius {
  /// Thumbnails.
  static const small = BorderRadius.all(Radius.circular(4));

  /// Buttons, chips and inputs.
  static const control = BorderRadius.all(Radius.circular(6));

  /// Panels and rows.
  static const panel = BorderRadius.all(Radius.circular(8));
}

class AppTheme {
  static const fontFamily = 'Pretendard';

  static const _headline = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w500,
    color: AppColors.ink,
  );

  static const _title = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.ink,
  );

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: const ColorScheme.light(
        primary: AppColors.accent,
        onPrimary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        error: AppColors.danger,
      ),
      scaffoldBackgroundColor: AppColors.surface,
      textTheme: const TextTheme(
        headlineLarge: _headline,
        headlineSmall: _headline,
        titleMedium: _title,
        bodyMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: AppColors.ink,
        ),
        bodySmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: AppColors.muted,
        ),
      ),
      appBarTheme: AppBarTheme(
        // Replaces the default style entirely, so the family is repeated here.
        titleTextStyle: _title.copyWith(fontFamily: fontFamily),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 44),
          // Desktop and web densities would shrink the 44 minimum.
          visualDensity: VisualDensity.standard,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.control),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.card,
        selectedItemColor: AppColors.accentInk,
        unselectedItemColor: AppColors.muted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      dividerColor: Colors.transparent,
    );
  }
}
