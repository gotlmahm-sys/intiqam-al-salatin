/// InputUtils — خدمات توحيد المدخلات وتنسيق الأرقام
///
/// يُعالج هذه الملف:
/// 1. تحويل الأرقام العربية ١٢٣ إلى إنجليزية 123 قبل الحفظ (D-NEW)
/// 2. تحويل الأرقام للعرض بالصيغة المناسبة للمستخدم
/// 3. التحقق من صحة الإدخال الرقمي
library;

class InputUtils {
  /// يحوّل الأرقام العربية/الهندية إلى الأرقام الإنجليزية المعيارية
  /// للتخزين الموحد في قاعدة البيانات
  ///
  /// مثال: '١٢٣٤' → '1234'
  ///       '١,٢٣٤' → '1,234' (يحافظ على الفاصلة)
  ///       '١٢٣.٤٥' → '123.45' (يحافظ على النقطة العشرية)
  static String normalizeNumericInput(String input) {
    if (input.isEmpty) return input;

    const arabicToEnglish = {
      '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4',
      '٥': '5', '٦': '6', '٧': '7', '٨': '8', '٩': '9',
      // الأرقام الفارسية/الهندية أيضاً
      '۰': '0', '۱': '1', '۲': '2', '۳': '3', '۴': '4',
      '۵': '5', '۶': '6', '۷': '7', '۸': '8', '۹': '9',
    };

    final buffer = StringBuffer();
    for (final char in input.runes) {
      final arabicChar = String.fromCharCode(char);
      buffer.write(arabicToEnglish[arabicChar] ?? arabicChar);
    }
    return buffer.toString();
  }

  /// يحوّل الأرقام الإنجليزية إلى عربية للعرض
  ///
  /// يُستخدم فقط عند طلب المستخدم عرض الأرقام بالعربية
  static String toArabicNumerals(String input) {
    if (input.isEmpty) return input;

    const englishToArabic = {
      '0': '٠',
      '1': '١',
      '2': '٢',
      '3': '٣',
      '4': '٤',
      '5': '٥',
      '6': '٦',
      '7': '٧',
      '8': '٨',
      '9': '٩',
    };

    final buffer = StringBuffer();
    for (final char in input.split('')) {
      buffer.write(englishToArabic[char] ?? char);
    }
    return buffer.toString();
  }

  /// يُحوّل النص إلى int مع تطبيع الأرقام أولاً
  /// يُرجع null إذا لم يكن الإدخال رقماً صالحاً
  static int? parseIntSafe(String input) {
    final normalized = normalizeNumericInput(input.trim().replaceAll(',', ''));
    return int.tryParse(normalized);
  }

  /// يُحوّل النص إلى double مع تطبيع الأرقام أولاً
  static double? parseDoubleSafe(String input) {
    final normalized = normalizeNumericInput(input.trim().replaceAll(',', ''));
    return double.tryParse(normalized);
  }

  /// يُنسّق العدد الكبير بالشكل المختصر
  /// 1500000 → '1.5M' | 1500 → '1.5K'
  static String formatCompact(num value, {bool arabicNumerals = false}) {
    String result;
    if (value.abs() >= 1e9) {
      result = '${(value / 1e9).toStringAsFixed(2)}B';
    } else if (value.abs() >= 1e6) {
      result = '${(value / 1e6).toStringAsFixed(2)}M';
    } else if (value.abs() >= 1e3) {
      result = '${(value / 1e3).toStringAsFixed(1)}K';
    } else {
      result = value.toStringAsFixed(0);
    }

    return arabicNumerals ? toArabicNumerals(result) : result;
  }

  /// يُنسّق العدد بفاصل الآلاف
  /// 1234567 → '1,234,567'
  static String formatWithCommas(num value, {bool arabicNumerals = false}) {
    final parts = value.toStringAsFixed(0).split('');
    final buffer = StringBuffer();
    int count = 0;

    for (int i = parts.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0 && parts[i] != '-') {
        buffer.write(',');
      }
      buffer.write(parts[i]);
      count++;
    }

    final result = buffer.toString().split('').reversed.join();
    return arabicNumerals ? toArabicNumerals(result) : result;
  }

  /// يتحقق إن كان النص عدداً صحيحاً موجباً (بعد التطبيع)
  static bool isPositiveInteger(String input) {
    final normalized = normalizeNumericInput(input.trim().replaceAll(',', ''));
    final value = int.tryParse(normalized);
    return value != null && value > 0;
  }

  /// يتحقق إن كان النص عدداً غير سالب (بعد التطبيع)
  static bool isNonNegativeInteger(String input) {
    final normalized = normalizeNumericInput(input.trim().replaceAll(',', ''));
    final value = int.tryParse(normalized);
    return value != null && value >= 0;
  }

  /// ينظّف المدخل الرقمي للإدخال النظيف
  /// يُزيل كل الرموز غير الرقمية عدا النقطة العشرية
  static String sanitizeNumericInput(
    String input, {
    bool allowDecimal = false,
  }) {
    final normalized = normalizeNumericInput(input);
    if (allowDecimal) {
      return normalized.replaceAll(RegExp(r'[^\d.]'), '');
    }
    return normalized.replaceAll(RegExp(r'[^\d]'), '');
  }

  /// تطبيع النصوص والكلمات العربية لتسهيل البحث والمقارنة:
  /// - إزالة التشكيل
  /// - تطبيع الألف والهمزات [إأآا] -> ا
  /// - تطبيع التاء المربوطة ة -> ه
  /// - تطبيع الياء المقصورة ى -> ي
  /// - تطبيع الأرقام المشرقية والفارسية إلى أرقام قياسية
  /// - تطبيع مصطلح ليفيل إلى ليفل (المعتمد في المشروع)
  /// - إزالة "لـ" والزوائد الشائعة
  static String normalizeArabicSearchQuery(String text) {
    if (text.isEmpty) return text;
    var s = normalizeNumericInput(text.toLowerCase().trim());
    // إزالة التشكيل
    s = s.replaceAll(RegExp(r'[\u064B-\u0652]'), '');
    // توحيد مصطلح ليفيل إلى ليفل
    s = s.replaceAll('ليفيل', 'ليفل');
    // تطبيع الألف والهمزات
    s = s.replaceAll(RegExp(r'[إأآا]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll('ى', 'ي');
    // إزالة "لـ"
    s = s.replaceAll('لـ', '');
    return s;
  }
}
