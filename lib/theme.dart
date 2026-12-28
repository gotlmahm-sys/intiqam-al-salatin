import 'package:flutter/material.dart';

/// نظام الألوان الموحد لمنصة «انتقام السلاطين» (Compact UI + Royal Blue #1746A2 + Dark Support)
class AppColors {
  AppColors._();

  // Light Palette (الهوية البصرية المعتمدة - OD-03)
  static const Color lightBackground = Color(0xFFF5F6F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceSubtle = Color(0xFFF1F3F7);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightPrimary = Color(0xFF1746A2);
  static const Color lightPrimaryActive = Color(0xFF145DE0);
  static const Color lightPrimarySoft = Color(0xFFE8EFFB);
  static const Color lightTextPrimary = Color(0xFF172033);
  static const Color lightNumericText = Color(0xFF111827);
  static const Color lightTextSecondary = Color(0xFF52607A);

  // Dark Palette (الوضع الداكن الاختياري)
  static const Color darkBackground = Color(0xFF0F141C);
  static const Color darkSurface = Color(0xFF161E2B);
  static const Color darkSurfaceSubtle = Color(0xFF1D2636);
  static const Color darkBorder = Color(0xFF283548);
  static const Color darkTextPrimary = Color(0xFFE5E9F0);
  static const Color darkNumericText = Color(0xFFF3F4F6);
  static const Color darkTextSecondary = Color(0xFF909BB0);

  // Legacy/Shared Accents (للتوافق مع المكونات القائمة دون استخدام الذهبي/الأخضر)
  static const Color primaryBronze = lightPrimary;
  static const Color primaryBronzeDark = lightPrimary;
  static const Color primaryBronzeLight = lightPrimaryActive;
  static const Color primaryGold = lightPrimary;
  static const Color secondaryNavy = Color(0xFF172033);

  // Status & Semantics
  static const Color statusSuccess = Color(0xFF065F46);
  static const Color confirmGreen = Color(0xFF15803D);
  static const Color confirmGreenDark = Color(0xFF166534);
  static const Color powerAccent = Color(0xFF1746A2);
  static const Color statusWarning = Color(0xFFB45309);
  static const Color statusDanger = Color(0xFF991B1B);
  static const Color statusInfo = lightPrimaryActive;
}

/// ThemeExtension موحد للألوان الدلالية (Phase 3)
@immutable
class AppColorsExtension extends ThemeExtension<AppColorsExtension> {
  final Color background;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color primary;
  final Color primarySoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;

  const AppColorsExtension({
    required this.background,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.primary,
    required this.primarySoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
  });

  static const light = AppColorsExtension(
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    surfaceSubtle: AppColors.lightSurfaceSubtle,
    border: AppColors.lightBorder,
    primary: AppColors.lightPrimary,
    primarySoft: AppColors.lightPrimarySoft,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    success: Color(0xFF065F46),
    successSoft: Color(0xFFECFDF5),
    warning: Color(0xFFB45309),
    warningSoft: Color(0xFFFEF3C7),
    danger: Color(0xFF991B1B),
    dangerSoft: Color(0xFFFEF2F2),
    info: Color(0xFF1D4ED8),
    infoSoft: Color(0xFFE8F1FE),
  );

  static const dark = AppColorsExtension(
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    surfaceSubtle: AppColors.darkSurfaceSubtle,
    border: AppColors.darkBorder,
    primary: Color(0xFF5A9DF2),
    primarySoft: Color(0xFF1A2D4A),
    textPrimary: Color(0xFFE5E9F0),
    textSecondary: Color(0xFF909BB0),
    success: Color(0xFF4A8F66),
    successSoft: Color(0xFF162C22),
    warning: Color(0xFFC98B32),
    warningSoft: Color(0xFF2D2314),
    danger: Color(0xFFBA4B4B),
    dangerSoft: Color(0xFF2F181A),
    info: Color(0xFF5A9DF2),
    infoSoft: Color(0xFF1A2D4A),
  );

  @override
  AppColorsExtension copyWith({
    Color? background,
    Color? surface,
    Color? surfaceSubtle,
    Color? border,
    Color? primary,
    Color? primarySoft,
    Color? textPrimary,
    Color? textSecondary,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
    Color? info,
    Color? infoSoft,
  }) {
    return AppColorsExtension(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      primarySoft: primarySoft ?? this.primarySoft,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
    );
  }

  @override
  AppColorsExtension lerp(ThemeExtension<AppColorsExtension>? other, double t) {
    if (other is! AppColorsExtension) return this;
    return AppColorsExtension(
      background: Color.lerp(background, other.background, t) ?? background,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t) ?? surfaceSubtle,
      border: Color.lerp(border, other.border, t) ?? border,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t) ?? primarySoft,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      success: Color.lerp(success, other.success, t) ?? success,
      successSoft: Color.lerp(successSoft, other.successSoft, t) ?? successSoft,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t) ?? warningSoft,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t) ?? dangerSoft,
      info: Color.lerp(info, other.info, t) ?? info,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t) ?? infoSoft,
    );
  }
}

extension AppColorsContextExt on BuildContext {
  AppColorsExtension get appColors =>
      Theme.of(this).extension<AppColorsExtension>() ?? AppColorsExtension.light;
}

/// إعدادات السمة (Theme) الرسمية للتطبيق
class AppTheme {
  AppTheme._();

  static const String fontFamily = 'IBM Plex Sans Arabic';
  static const List<String> fontFamilyFallback = [
    'IBM Plex Sans Arabic',
    'Tahoma',
    'Arial',
    'sans-serif',
  ];

  static const TextTheme _tabularTextTheme = TextTheme(
    bodyLarge: TextStyle(fontSize: 15, fontFeatures: [FontFeature.tabularFigures()]),
    bodyMedium: TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
    bodySmall: TextStyle(fontSize: 11, fontFeatures: [FontFeature.tabularFigures()]),
    titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
    titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
    titleSmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
    labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
    labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()]),
  );

  /// الثيم الفاتح الافتراضي (Light Theme)
  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: AppColors.lightPrimary,
      onPrimary: Colors.white,
      secondary: AppColors.lightPrimaryActive,
      onSecondary: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightTextPrimary,
      error: AppColors.statusDanger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      textTheme: _tabularTextTheme.apply(
        bodyColor: AppColors.lightTextPrimary,
        displayColor: AppColors.lightTextPrimary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.lightPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.lightPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.lightTextPrimary,
          minimumSize: const Size(44, 44),
          side: const BorderSide(color: AppColors.lightBorder, width: 1.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.lightSurface,
        selectedColor: AppColors.lightPrimarySoft,
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppColors.lightTextPrimary,
          fontSize: 11,
        ),
        side: const BorderSide(color: AppColors.lightBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      iconTheme: const IconThemeData(
        size: 18,
        color: AppColors.lightTextPrimary,
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.lightBorder, width: 1.0),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurfaceSubtle,
        labelStyle: const TextStyle(color: AppColors.lightTextSecondary, fontWeight: FontWeight.w600, fontSize: 12),
        hintStyle: const TextStyle(color: AppColors.lightTextSecondary, fontSize: 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        constraints: const BoxConstraints(minHeight: 44),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.lightBorder, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.lightBorder, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.lightPrimaryActive, width: 1.6),
        ),
      ),
      extensions: const [AppColorsExtension.light],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightSurface,
        foregroundColor: AppColors.lightTextPrimary,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          fontFamily: fontFamily,
        ),
        iconTheme: IconThemeData(color: AppColors.lightPrimary, size: 20),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// الثيم الداكن (Dark Theme)
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: Color(0xFF5A9DF2),
      onPrimary: Colors.white,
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
      fontFamilyFallback: fontFamilyFallback,
      textTheme: _tabularTextTheme.apply(
        bodyColor: AppColors.darkTextPrimary,
        displayColor: AppColors.darkTextPrimary,
      ),
      iconTheme: const IconThemeData(
        size: 18,
        color: AppColors.darkTextPrimary,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurfaceSubtle,
        labelStyle: const TextStyle(color: AppColors.darkTextSecondary, fontWeight: FontWeight.w600, fontSize: 12),
        hintStyle: const TextStyle(color: AppColors.darkTextSecondary, fontSize: 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        constraints: const BoxConstraints(minHeight: 44),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF5A9DF2), width: 1.6),
        ),
      ),
      extensions: const [AppColorsExtension.dark],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          fontFamily: fontFamily,
        ),
        iconTheme: IconThemeData(color: Color(0xFF5A9DF2), size: 20),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// تنسيق الأرقام الموحد: أسود (#111827) في الوضع الفاتح، متباين (#F3F4F6) في الداكن، مع Tabular Figures
  static TextStyle numericStyle(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: isDark ? AppColors.darkNumericText : AppColors.lightNumericText,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
