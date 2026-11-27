import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/utils/input_utils.dart';

void main() {
  group('InputUtils Tests (توحيد الأرقام والمدخلات الرقمية)', () {
    test('1. Normalize Arabic numerals to standard English digits', () {
      expect(InputUtils.normalizeNumericInput('١٢٣٤٥٦٧٨٩٠'), '1234567890');
      expect(InputUtils.normalizeNumericInput('١٥٠٠٠٠٠'), '1500000');
      expect(InputUtils.normalizeNumericInput('١,٢٥٠.٥٠'), '1,250.50');
    });

    test('2. Normalize Persian/Eastern digits to standard English digits', () {
      expect(InputUtils.normalizeNumericInput('۱۲۳۴۵۶۷۸۹۰'), '1234567890');
    });

    test('3. Convert English digits to Arabic numerals for display', () {
      expect(InputUtils.toArabicNumerals('12345'), '١٢٣٤٥');
      expect(InputUtils.toArabicNumerals('100'), '١٠٠');
    });

    test('4. Safe parseIntSafe with mixed numerals and commas', () {
      expect(InputUtils.parseIntSafe('١,٥٠٠,٠٠٠'), 1500000);
      expect(InputUtils.parseIntSafe('  250,000  '), 250000);
      expect(InputUtils.parseIntSafe('غير رقمي'), isNull);
    });

    test('5. Safe parseDoubleSafe with mixed numerals and decimal points', () {
      expect(InputUtils.parseDoubleSafe('١٢.٥'), 12.5);
      expect(InputUtils.parseDoubleSafe('99.95'), 99.95);
      expect(InputUtils.parseDoubleSafe('abc'), isNull);
    });

    test('6. Format compact numbers (K, M, B)', () {
      expect(InputUtils.formatCompact(1500), '1.5K');
      expect(InputUtils.formatCompact(2500000), '2.50M');
      expect(InputUtils.formatCompact(1200000000), '1.20B');
      expect(InputUtils.formatCompact(500), '500');
    });

    test('7. Format with commas', () {
      expect(InputUtils.formatWithCommas(1234567), '1,234,567');
      expect(InputUtils.formatWithCommas(100), '100');
    });

    test('8. Validate positive and non-negative integers', () {
      expect(InputUtils.isPositiveInteger('١٠'), isTrue);
      expect(InputUtils.isPositiveInteger('0'), isFalse);
      expect(InputUtils.isPositiveInteger('-5'), isFalse);

      expect(InputUtils.isNonNegativeInteger('٠'), isTrue);
      expect(InputUtils.isNonNegativeInteger('15'), isTrue);
      expect(InputUtils.isNonNegativeInteger('-1'), isFalse);
    });

    test('9. Sanitize numeric input (removing non-digits)', () {
      expect(InputUtils.sanitizeNumericInput('السعر: ١٢٥٠ ريال'), '1250');
      expect(
        InputUtils.sanitizeNumericInput('نسبة: ١٢.٥%', allowDecimal: true),
        '12.5',
      );
      expect(
        InputUtils.sanitizeNumericInput('نسبة: ١٢.٥%', allowDecimal: false),
        '125',
      );
    });
  });
}
