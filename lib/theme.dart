import 'package:flutter/material.dart';

/// نظام الألوان والأناقة البصرية لمشروع «انتقام السلاطين»
/// تم اختيار ألوان هادئة ومتناسقة بعيداً عن التوهج الصارخ:
/// درجات الكحلي والرمادي الدافئ مع لمسات برونزية مطفية.
class AppColors {
  AppColors._();

  // Dark Palette (الوضع الداكن الأساسي)
  static const Color darkBackground = Color(0xFF0F141C);
  static const Color darkSurface = Color(0xFF161E2B);
  static const Color darkSurfaceSubtle = Color(0xFF1D2636);
  static const Color darkBorder = Color(0xFF283548);

  // Light Palette (الوضع الفاتح المعتدل)
  static const Color lightBackground = Color(0xFFF7F8FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceSubtle = Color(0xFFEDF0F5);
  static const Color lightBorder = Color(0xFFD6DCE5);

  // Accent Colors (البرونز النبيل الهادئ)
  static const Color primaryBronze = Color(0xFFC5A059);
  static const Color primaryBronzeDark = Color(0xFFA68442);
  static const Color primaryBronzeLight = Color(0xFFDEC386);
  static const Color primaryGold = primaryBronze;

  // Secondary Accent (كحلي ملكي وسيط)
  static const Color secondaryNavy = Color(0xFF2A3D59);

  // Status & Semantics
  static const Color statusSuccess = Color(0xFF4A8F66);
  static const Color statusWarning = Color(0xFFC98B32);
  static const Color statusDanger = Color(0xFFBA4B4B);
  static const Color statusInfo = Color(0xFF4C7B9E);
}

/// إعدادات السمة (Theme) الرسمية للتطبيق
class AppTheme {
  AppTheme._();

  static const String fontFamily =
      'Arial'; // خط نظيف وواضح مع العربية افتراضياً

  /// الثيم الداكن (Dark Theme)
  static ThemeData get darkTheme {
    final colorScheme = const ColorScheme.dark(
      primary: AppColors.primaryBronze,
      onPrimary: Color(0xFF1A1408),
      secondary: AppColors.secondaryNavy,
      onSecondary: Color(0xFFEDF2F7),
      surface: AppColors.darkSurface,
      onSurface: Color(0xFFE5E9F0),
      error: AppColors.statusDanger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      fontFamily: fontFamily,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        elevation: 0,
        centerTitle: true,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Color(0xFFE5E9F0),
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: AppColors.primaryBronze, size: 20),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// الثيم الفاتح (Light Theme)
  static ThemeData get lightTheme {
    final colorScheme = const ColorScheme.light(
      primary: AppColors.primaryBronzeDark,
      onPrimary: Colors.white,
      secondary: AppColors.secondaryNavy,
      onSecondary: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: Color(0xFF1E2633),
      error: AppColors.statusDanger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      fontFamily: fontFamily,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        elevation: 0,
        centerTitle: true,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: Color(0xFF1E2633),
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: AppColors.primaryBronzeDark, size: 20),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
