/// أداة تطبيع النصوص والأرقام والنسب المئوية (Arabic & Western Digit Normalizer)
class OcrTextNormalizer {
  static const Map<String, String> _arabicIndicDigits = {
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
  };

  static const Map<String, String> _persianDigits = {
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
  };

  static String normalizeDigits(String input) {
    if (input.isEmpty) return '';
    var result = input;
    _arabicIndicDigits.forEach((ar, en) {
      result = result.replaceAll(ar, en);
    });
    _persianDigits.forEach((pe, en) {
      result = result.replaceAll(pe, en);
    });
    return result;
  }

  static String normalizePunctuation(String input) {
    if (input.isEmpty) return '';
    var text = normalizeDigits(input);
    text = text.replaceAll('٪', '%');
    text = text.replaceAll('،', ',');
    text = text.replaceAll('—', '-').replaceAll('–', '-');
    return text.trim();
  }

  static num? parseNumber(String raw) {
    final cleaned = normalizePunctuation(raw).trim();
    if (cleaned.isEmpty) return null;

    if (cleaned == '-' ||
        cleaned == '—' ||
        cleaned == 'مجاني' ||
        cleaned == 'free' ||
        cleaned == 'n/a') {
      return 0;
    }

    var numStr = cleaned.replaceAll('%', '').trim();

    if (numStr.contains(',') && numStr.contains('.')) {
      numStr = numStr.replaceAll(',', '');
    } else if (numStr.contains(',')) {
      final parts = numStr.split(',');
      if (parts.length == 2 && parts[1].length <= 2) {
        numStr = '${parts[0]}.${parts[1]}';
      } else {
        numStr = numStr.replaceAll(',', '');
      }
    }

    return num.tryParse(numStr);
  }

  static bool isNonNumericMarker(String raw) {
    final t = normalizePunctuation(raw).trim().toLowerCase();
    return t == '-' ||
        t == '—' ||
        t == 'مجاني' ||
        t == 'بدون' ||
        t == 'n/a' ||
        t == 'free';
  }

  static double? extractDiscountPercentage(String text) {
    final normalized = normalizePunctuation(text);
    final regExp = RegExp(
      r'(?:تخفيض|خصم|-)?\s*(\d+(?:\.\d+)?)\s*%',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(normalized);
    if (match != null) {
      final valStr = match.group(1);
      if (valStr != null) {
        final val = double.tryParse(valStr);
        if (val != null && val >= 0 && val < 100) {
          return val;
        }
      }
    }

    final textDiscountExp = RegExp(
      r'(?:تخفيض|خصم)\s*(?:بنسبة)?\s*(\d+(?:\.\d+)?)',
      caseSensitive: false,
    );
    final match2 = textDiscountExp.firstMatch(normalized);
    if (match2 != null) {
      final valStr = match2.group(1);
      if (valStr != null) {
        final val = double.tryParse(valStr);
        if (val != null && val > 0 && val < 100) {
          return val;
        }
      }
    }

    return null;
  }
}
