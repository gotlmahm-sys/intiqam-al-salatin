import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// خيارات تنسيق عرض الأرقام للموارد والقوة القتالية والجيش
enum NumberDisplayUnit {
  exact, // كامل الرقم الدقيق (مثال: 500,000)
  compactThousands, // بالآلاف (مثال: 500 ألف)
  compactTenThousands, // بعشرات الآلاف (مثال: 50 عشرات آلاف)
  compactHundredThousands, // بمئات الآلاف (مثال: 5 مئات آلاف)
  compactMillions, // بالملايين (مثال: 0.5 مليون)
}

/// خيارات تنسيق عرض الزمن
enum TimeDisplayUnit {
  secondsOnly, // بالثواني فقط
  hoursOnly, // بالساعات فقط
  detailedComponents, // أيام، ساعات، دقائق، ثواني
}

/// إعدادات وحدات العرض المفضلة للمستخدم (محفوظة محلياً بشكل دائم)
class CalculatorDisplaySettings {
  final NumberDisplayUnit resourceUnit;
  final NumberDisplayUnit powerUnit;
  final NumberDisplayUnit troopUnit;
  final TimeDisplayUnit timeUnit;
  final bool unifiedResourceMultiplier; // توحيد وحدة العرض لجميع الموارد
  final int defaultResourceMultiplier; // 1, 1000, 10000, 100000, 1000000
  final double textScaleFactor; // مقياس حجم الخط العام (0.85, 1.0, 1.15, 1.3)

  const CalculatorDisplaySettings({
    this.resourceUnit = NumberDisplayUnit.exact,
    this.powerUnit = NumberDisplayUnit.exact,
    this.troopUnit = NumberDisplayUnit.exact,
    this.timeUnit = TimeDisplayUnit.detailedComponents,
    this.unifiedResourceMultiplier = false,
    this.defaultResourceMultiplier = 1000,
    this.textScaleFactor = 1.0,
  });

  Map<String, dynamic> toMap() => {
    'resource_unit': resourceUnit.name,
    'power_unit': powerUnit.name,
    'troop_unit': troopUnit.name,
    'time_unit': timeUnit.name,
    'unified_resource_multiplier': unifiedResourceMultiplier,
    'default_resource_multiplier': defaultResourceMultiplier,
    'text_scale_factor': textScaleFactor,
  };

  factory CalculatorDisplaySettings.fromMap(Map<String, dynamic> map) {
    return CalculatorDisplaySettings(
      resourceUnit: NumberDisplayUnit.values.firstWhere(
        (e) => e.name == map['resource_unit'],
        orElse: () => NumberDisplayUnit.exact,
      ),
      powerUnit: NumberDisplayUnit.values.firstWhere(
        (e) => e.name == map['power_unit'],
        orElse: () => NumberDisplayUnit.exact,
      ),
      troopUnit: NumberDisplayUnit.values.firstWhere(
        (e) => e.name == map['troop_unit'],
        orElse: () => NumberDisplayUnit.exact,
      ),
      timeUnit: TimeDisplayUnit.values.firstWhere(
        (e) => e.name == map['time_unit'],
        orElse: () => TimeDisplayUnit.detailedComponents,
      ),
      unifiedResourceMultiplier:
          map['unified_resource_multiplier'] as bool? ?? false,
      defaultResourceMultiplier:
          (map['default_resource_multiplier'] as num?)?.toInt() ?? 1000,
      textScaleFactor: (map['text_scale_factor'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

/// مستودع إدارة إعدادات العرض محلياً
class CalculatorSettingsRepository {
  static const String _key = 'intiqam_calc_display_settings';

  Future<CalculatorDisplaySettings> getSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const CalculatorDisplaySettings();
    try {
      return CalculatorDisplaySettings.fromMap(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const CalculatorDisplaySettings();
    }
  }

  Future<void> saveSettings(CalculatorDisplaySettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(settings.toMap()));
  }

  /// دالة مساعدة لتنسيق الموارد والقوة حسب إعداد المستخدم دون المساس بالأصل
  /// أمثلة إلزامية:
  /// - 500,000 تظهر "500 ألف" أو "0.5 مليون" بحسب الوحدة المختارة.
  /// - 10,000 تظهر "10 آلاف" عند وحدة الآلاف وليس "0.01 مليون".
  /// - 105,000 تظهر "105 آلاف" عند وحدة الآلاف وليس "0.105 مليون".
  static String formatNumberWithUnit(num value, NumberDisplayUnit unit) {
    if (value <= 0) return '0';

    String formatExact(num n) {
      final parts = n.toString().split('.');
      final intPart = parts[0].replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]},',
      );
      if (parts.length > 1 && parts[1] != '0') {
        return '$intPart.${parts[1]}';
      }
      return intPart;
    }

    String formatCleanDecimal(double v) {
      if (v == v.roundToDouble()) {
        return formatExact(v.round());
      }
      // إزالة الأصفار الزائدة من الكسر مع حد أقصى 3 منازل
      var str = v.toStringAsFixed(3);
      while (str.contains('.') && (str.endsWith('0') || str.endsWith('.'))) {
        str = str.substring(0, str.length - 1);
      }
      return str;
    }

    switch (unit) {
      case NumberDisplayUnit.exact:
        return formatExact(value.round());

      case NumberDisplayUnit.compactThousands:
        final k = value / 1000.0;
        final cleanK = formatCleanDecimal(k);
        // التمييز اللغوي السليم (آلاف vs ألف)
        final unitWord =
            (k.round() >= 3 && k.round() <= 10 && k == k.roundToDouble())
            ? 'آلاف'
            : 'ألف';
        return '$cleanK $unitWord';

      case NumberDisplayUnit.compactTenThousands:
        final tenK = value / 10000.0;
        return '${formatCleanDecimal(tenK)} عشرات آلاف';

      case NumberDisplayUnit.compactHundredThousands:
        final hundredK = value / 100000.0;
        return '${formatCleanDecimal(hundredK)} مئات آلاف';

      case NumberDisplayUnit.compactMillions:
        final m = value / 1000000.0;
        return '${formatCleanDecimal(m)} مليون';
    }
  }
}
