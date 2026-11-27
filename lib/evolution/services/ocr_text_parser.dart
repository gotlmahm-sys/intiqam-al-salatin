import 'package:flutter/foundation.dart';

import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import 'evolution_image_extraction_engine.dart';

/// نتيجة فحص والتحقق من ملف وبايتات الصورة
@immutable
class ImageValidationResult {
  final bool isValid;
  final String? detectedFormat; // png, jpeg, webp
  final int byteLength;
  final String? errorMessageArabic;

  const ImageValidationResult({
    required this.isValid,
    this.detectedFormat,
    required this.byteLength,
    this.errorMessageArabic,
  });

  factory ImageValidationResult.valid({
    required String format,
    required int byteLength,
  }) => ImageValidationResult(
    isValid: true,
    detectedFormat: format,
    byteLength: byteLength,
  );

  factory ImageValidationResult.invalid(String error, {int byteLength = 0}) =>
      ImageValidationResult(
        isValid: false,
        byteLength: byteLength,
        errorMessageArabic: error,
      );
}

/// أداة تطبيع النصوص والأرقام والنسب المئوية (Arabic & Western Digit Normalizer)
class OcrTextNormalizer {
  // خريطة الأرقام العربية-المشرقية (الهندية)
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

  // خريطة الأرقام الفارسية/الأردية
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

  /// تحويل أي أرقام مشرقية أو فارسية في النص إلى أرقام غربية (0-9)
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

  /// تنظيف وتوحيد الفواصل وعلامات النسبة المئوية
  static String normalizePunctuation(String input) {
    if (input.isEmpty) return '';
    var text = normalizeDigits(input);
    // توحيد علامات النسبة المئوية
    text = text.replaceAll('٪', '%');
    // توحيد الفاصلة العربية واللاتينية
    text = text.replaceAll('،', ',');
    // استبدال الشرطات الطويلة بشرطة عادية
    text = text.replaceAll('—', '-').replaceAll('–', '-');
    return text.trim();
  }

  /// استخراج قيمة عددية مع دعم الفواصل وفواصل الآلاف
  static num? parseNumber(String raw) {
    final cleaned = normalizePunctuation(raw).trim();
    if (cleaned.isEmpty) return null;

    // استثناء الرموز غير العددية الصريحة
    if (cleaned == '-' ||
        cleaned == '—' ||
        cleaned == 'مجاني' ||
        cleaned == 'free' ||
        cleaned == 'n/a') {
      return 0;
    }

    // إزالة علامة النسبة المئوية إن وجدت
    var numStr = cleaned.replaceAll('%', '').trim();

    // التعامل مع فواصل الآلاف (مثال: 1,500,000 أو 1.500.000)
    if (numStr.contains(',') && numStr.contains('.')) {
      // مثل: 1,500.50
      numStr = numStr.replaceAll(',', '');
    } else if (numStr.contains(',')) {
      // فحص إذا كانت فاصلة عشرية أم فاصلة آلاف
      final parts = numStr.split(',');
      if (parts.length == 2 && parts[1].length <= 2) {
        // فاصلة عشرية
        numStr = '${parts[0]}.${parts[1]}';
      } else {
        // فاصلة آلاف
        numStr = numStr.replaceAll(',', '');
      }
    }

    return num.tryParse(numStr);
  }

  /// فحص هل النص يمثل رمزاً غير عددي معروف
  static bool isNonNumericMarker(String raw) {
    final t = normalizePunctuation(raw).trim().toLowerCase();
    return t == '-' ||
        t == '—' ||
        t == 'مجاني' ||
        t == 'بدون' ||
        t == 'n/a' ||
        t == 'free';
  }

  /// استخراج نسبة التخفيض من النص إن وجدت (مثال: "تخفيض 20%" أو "-20%" أو "خصم 30%")
  static double? extractDiscountPercentage(String text) {
    final normalized = normalizePunctuation(text);
    // أنماط متعددة: 20%, -20%, تخفيض 20%, خصم 20%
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

    // فحص نمط "لـ 350" أو أرقام بدون % مسبوقة بكلمة تخفيض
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

/// مدقق ترويسة وصحة ملف الصورة بيكسلياً
class ImageFormatValidator {
  static const int minValidBytes = 32;

  static ImageValidationResult validate(Uint8List bytes, String fileName) {
    if (bytes.isEmpty) {
      return ImageValidationResult.invalid(
        'ملف الصورة فارغ (الحجم 0 بايت).',
        byteLength: 0,
      );
    }

    final lowerName = fileName.toLowerCase();
    final hasValidExt =
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.webp');

    // 1. PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return ImageValidationResult.valid(
        format: 'png',
        byteLength: bytes.length,
      );
    }

    // 2. JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return ImageValidationResult.valid(
        format: 'jpeg',
        byteLength: bytes.length,
      );
    }

    // 3. WebP: RIFF ... WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return ImageValidationResult.valid(
        format: 'webp',
        byteLength: bytes.length,
      );
    }

    // فحص الامتداد كاحتياط مع التحقق من وجود بايتات
    if (hasValidExt) {
      final ext = lowerName.split('.').last;
      return ImageValidationResult.valid(format: ext, byteLength: bytes.length);
    }

    return ImageValidationResult.invalid(
      'تنسيق الصورة غير مدعوم. الصيغ المعتمدة هي PNG و JPG و WEBP فقط.',
      byteLength: bytes.length,
    );
  }

  /// تحويل الامتداد إلى نوع MIME ملائم
  static String mimeTypeFromExtension(String ext) {
    switch (ext.toLowerCase().replaceAll('.', '')) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }
}

/// محلل الجداول الرقمية والبيانات التكتيكية من مخرجات التعرف الضوئي
class OcrTabularGridParser {
  /// تحليل النص واستخراج صفوف وأعمدة الجدول وتصنيف التكاليف والمستويات
  static ExtractedTableCandidate parseTable({
    required String ocrText,
    String? hintText,
    String? fileName,
    double defaultDiscount = 0.0,
  }) {
    final normalized = OcrTextNormalizer.normalizePunctuation(ocrText);
    final lines = normalized
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    // 1. استنتاج نسبة التخفيض من النص أو التلميح
    double detectedDiscount = defaultDiscount;
    final hintDiscount = OcrTextNormalizer.extractDiscountPercentage(
      hintText ?? '',
    );
    final textDiscount = OcrTextNormalizer.extractDiscountPercentage(
      normalized,
    );
    if (textDiscount != null) {
      detectedDiscount = textDiscount;
    } else if (hintDiscount != null) {
      detectedDiscount = hintDiscount;
    }

    // 2. استنتاج اسم الجدول ونوع التطوير
    String tableName = (hintText != null && hintText.trim().isNotEmpty)
        ? hintText.trim()
        : '';

    if (tableName.isEmpty && lines.isNotEmpty) {
      final firstLine = lines.first;
      if (firstLine.contains('جدول') ||
          firstLine.contains('تطوير') ||
          firstLine.toLowerCase().contains('table')) {
        tableName = firstLine;
      }
    }

    if (tableName.isEmpty) {
      tableName = 'جدول تطوير مستخرج من ${fileName ?? "الصورة"}';
    }

    String evolutionType = 'تطوير';
    final lower = tableName.toLowerCase();
    if (lower.contains('مارد') || lower.contains('titan')) {
      evolutionType = 'تطوير المارد';
    } else if (lower.contains('قلع') || lower.contains('castle')) {
      evolutionType = 'تطوير القلاع';
    } else if (lower.contains('بطل') || lower.contains('hero')) {
      evolutionType = 'مقام البطل';
    }

    // 3. استنتاج الموارد المعتمدة ورصد ترويسة الأعمدة إن وجدت
    final detectedResources = <String>[];
    final columnResources = <int, String>{};

    for (final line in lines) {
      if (line.contains('المستوى') || line.toLowerCase().contains('level')) {
        final headers = line
            .split(RegExp(r'[\t|,]'))
            .map((h) => h.trim())
            .toList();
        for (int i = 0; i < headers.length; i++) {
          final h = headers[i];
          if (h.contains('اللهب')) {
            columnResources[i] = 'اللهب';
            if (!detectedResources.contains('اللهب'))
              detectedResources.add('اللهب');
          } else if (h.contains('الذهب')) {
            columnResources[i] = 'الذهب';
            if (!detectedResources.contains('الذهب'))
              detectedResources.add('الذهب');
          } else if (h.contains('الصلب')) {
            columnResources[i] = 'الصلب';
            if (!detectedResources.contains('الصلب'))
              detectedResources.add('الصلب');
          } else if (h.contains('الحديد')) {
            columnResources[i] = 'الحديد';
            if (!detectedResources.contains('الحديد'))
              detectedResources.add('الحديد');
          } else if (h.contains('الخشب')) {
            columnResources[i] = 'الخشب';
            if (!detectedResources.contains('الخشب'))
              detectedResources.add('الخشب');
          } else if (h.contains('شارات')) {
            columnResources[i] = 'شارات الشجاعة';
            if (!detectedResources.contains('شارات الشجاعة'))
              detectedResources.add('شارات الشجاعة');
          }
        }
      }
    }

    // فحص الموارد العامة في النص إذا لم تُرصد في ترويسة الأعمدة
    if (normalized.contains('اللهب') && !detectedResources.contains('اللهب')) {
      detectedResources.add('اللهب');
    }
    if (normalized.contains('الذهب') && !detectedResources.contains('الذهب')) {
      detectedResources.add('الذهب');
    }
    if (normalized.contains('الصلب') && !detectedResources.contains('الصلب')) {
      detectedResources.add('الصلب');
    }
    if (normalized.contains('الحديد') &&
        !detectedResources.contains('الحديد')) {
      detectedResources.add('الحديد');
    }
    if (normalized.contains('الخشب') && !detectedResources.contains('الخشب')) {
      detectedResources.add('الخشب');
    }
    if (normalized.contains('شارات') &&
        !detectedResources.contains('شارات الشجاعة')) {
      detectedResources.add('شارات الشجاعة');
    }

    if (detectedResources.isEmpty) {
      detectedResources.add('اللهب');
    }

    final primaryResource = detectedResources.first;
    final extractedRows = <EvolutionTableRow>[];
    int unconfirmedCount = 0;

    // 4. تحليل الأسطر لاستخراج الصفوف والأعمدة
    for (final line in lines) {
      if (line == tableName ||
          line.contains('المستوى') &&
              (line.contains('|') || line.contains(','))) {
        continue;
      }

      final normalizedLine = OcrTextNormalizer.normalizeDigits(line);

      // أ) محاولة التفكيك كجدول مقسم بأعمدة (| أو , أو Tabs أو مسافات بين أرقام)
      List<String> cells = [];
      if (normalizedLine.contains('|') ||
          normalizedLine.contains('\t') ||
          (normalizedLine.contains(',') &&
              normalizedLine.contains(RegExp(r'\d+')))) {
        cells = normalizedLine
            .split(RegExp(r'[\t|,]'))
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty)
            .toList();
      } else {
        final spaceTokens = normalizedLine
            .split(RegExp(r'\s+'))
            .where((c) => c.isNotEmpty)
            .toList();
        if (spaceTokens.length >= 2 &&
            RegExp(r'^\d+$').hasMatch(spaceTokens[0])) {
          cells = spaceTokens;
        }
      }

      if (cells.length >= 2) {
        final levelMatch = RegExp(r'^(\d+)').firstMatch(cells[0]);
        if (levelMatch != null) {
          final lvl = int.tryParse(levelMatch.group(1)!);
          if (lvl != null && lvl > 0 && lvl <= 1000) {
            if (extractedRows.any((r) => r.level == lvl)) continue;

            final costs = <String, num>{};
            final originalCosts = <String, num>{};
            final textValues = <String, String>{};
            bool isConfirmed = true;
            String? note;

            for (int c = 1; c < cells.length; c++) {
              final cellStr = cells[c];
              final resName =
                  columnResources[c] ??
                  (c - 1 < detectedResources.length
                      ? detectedResources[c - 1]
                      : primaryResource);

              if (OcrTextNormalizer.isNonNumericMarker(cellStr)) {
                textValues[resName] = cellStr;
                isConfirmed = false;
                unconfirmedCount++;
                note = 'قيمة نصية تحتاج تأكيد المالك';
              } else {
                final numVal = OcrTextNormalizer.parseNumber(cellStr);
                if (numVal != null) {
                  costs[resName] = numVal;
                  if (detectedDiscount > 0.0 && detectedDiscount < 100.0) {
                    final originalVal =
                        (numVal / (1.0 - (detectedDiscount / 100.0))).round();
                    originalCosts[resName] = originalVal;
                  }
                } else {
                  textValues[resName] = cellStr;
                  isConfirmed = false;
                  unconfirmedCount++;
                }
              }
            }

            final isMilestone =
                (lvl % 10 == 0) ||
                line.contains('إجمالي') ||
                line.contains('مجموع');

            extractedRows.add(
              EvolutionTableRow(
                level: lvl,
                costs: costs,
                originalCosts: originalCosts,
                textValues: textValues,
                isMilestone: isMilestone,
                isConfirmed: isConfirmed,
                notes: note,
              ),
            );
            continue;
          }
        }
      }

      // ب) النمط العادي: مستوى متبوع برقم أو علامة
      final match = RegExp(
        r'(?:مستوى|Level|Lvl)?\s*(\d+)\s*[:|=|\s]\s*([0-9\.,]+|-|—|مجاني)',
        caseSensitive: false,
      ).firstMatch(normalizedLine);
      if (match != null) {
        final lvl = int.tryParse(match.group(1)!);
        final valStr = match.group(2)!;
        if (lvl != null && lvl > 0 && lvl <= 1000) {
          if (extractedRows.any((r) => r.level == lvl)) continue;

          final costs = <String, num>{};
          final originalCosts = <String, num>{};
          final textValues = <String, String>{};
          bool isConfirmed = true;
          String? note;

          if (OcrTextNormalizer.isNonNumericMarker(valStr)) {
            textValues[primaryResource] = valStr;
            isConfirmed = false;
            unconfirmedCount++;
            note = 'قيمة نصية تحتاج تأكيد المالك';
          } else {
            final parsedNum = OcrTextNormalizer.parseNumber(valStr);
            if (parsedNum != null) {
              costs[primaryResource] = parsedNum;
              if (detectedDiscount > 0.0 && detectedDiscount < 100.0) {
                originalCosts[primaryResource] =
                    (parsedNum / (1.0 - (detectedDiscount / 100.0))).round();
              }
            } else {
              textValues[primaryResource] = valStr;
              isConfirmed = false;
              unconfirmedCount++;
            }
          }

          final isMilestone =
              (lvl % 10 == 0) ||
              line.contains('إجمالي') ||
              line.contains('مجموع');

          extractedRows.add(
            EvolutionTableRow(
              level: lvl,
              costs: costs,
              originalCosts: originalCosts,
              textValues: textValues,
              isMilestone: isMilestone,
              isConfirmed: isConfirmed,
              notes: note,
            ),
          );
        }
      }
    }

    // ترتيب الصفوف تصاعدياً بحسب المستوى
    extractedRows.sort((a, b) => a.level.compareTo(b.level));

    // حساب درجة الثقة بناء على دقة وعدد الصفوف المؤكدة
    double confidence = 0.92;
    if (extractedRows.isEmpty) {
      confidence = 0.0;
    } else {
      final confirmedRate =
          (extractedRows.length - unconfirmedCount) / extractedRows.length;
      confidence = double.parse((confirmedRate * 0.95).toStringAsFixed(2));
    }

    // تجهيز معدلات التطوير للجدول
    final rates = <EvolutionRate>[
      const EvolutionRate(
        id: 'r_std',
        name: 'بدون تخفيض',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 0.0,
      ),
    ];

    if (detectedDiscount > 0.0) {
      rates.add(
        EvolutionRate(
          id: 'r_detected',
          name: 'تخفيض ${detectedDiscount.toInt()}%',
          rateType: EvolutionRateType.calculatedDiscount,
          discountPercentage: detectedDiscount,
        ),
      );
    } else {
      rates.add(
        const EvolutionRate(
          id: 'r_d20',
          name: 'تخفيض 20%',
          rateType: EvolutionRateType.calculatedDiscount,
          discountPercentage: 20.0,
        ),
      );
    }

    final errorMessage = extractedRows.isEmpty
        ? 'لم يتم العثور على أرقام أو مستويات مجدولة واضحة في الصورة. يرجى استخدام الإدخال اليدوي.'
        : null;

    return ExtractedTableCandidate(
      detectedTableName: tableName,
      detectedEvolutionType: evolutionType,
      detectedResources: detectedResources,
      detectedLevelMeaning: LevelCostMeaning.transitionToLevel,
      detectedRates: rates,
      extractedRows: extractedRows,
      totalRowsCount: extractedRows.length,
      unconfirmedCount: unconfirmedCount,
      confidenceScore: confidence,
      rawOcrText: ocrText,
      hasMultiColumnLayout: columnResources.length > 1,
      errorMessage: errorMessage,
      detectedDiscountPercentage: detectedDiscount > 0.0
          ? detectedDiscount
          : null,
    );
  }
}

/// محلل بطاقات المارد والخصائص التكتيكية من نصوص التعرف الضوئي
class OcrCardGridParser {
  static List<EvolutionCardRecord> parseCards(String ocrText) {
    final normalized = OcrTextNormalizer.normalizePunctuation(ocrText);
    final lines = normalized
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final cards = <EvolutionCardRecord>[];

    // نمط البطاقة المعتمد في اللعبة:
    // ترتيب | اسم البطاقة | الخصائص | التأثير الخاص
    // مثال: 1 | قمع الحرب | 179.4% | احتمال 100% لنزع سلاح 10% من الجنود
    final cardPattern = RegExp(
      r'^(\d+)\s*[|:,\t]\s*([^|:,\t]+)\s*[|:,\t]\s*([0-9\.,%]+)\s*(?:[|:,\t]\s*(.*))?$',
    );

    for (final line in lines) {
      final match = cardPattern.firstMatch(line);
      if (match != null) {
        final orderStr = match.group(1);
        final name = match.group(2)?.trim() ?? '';
        final attrs = match.group(3)?.trim() ?? '';
        final effect = match.group(4)?.trim() ?? '';

        final order = int.tryParse(orderStr ?? '') ?? (cards.length + 1);

        // تدقيق هل الخصائص أو الاسم يحتاج مراجعة
        final isConfirmed =
            name.isNotEmpty && attrs.isNotEmpty && !name.contains('؟');

        cards.add(
          EvolutionCardRecord(
            id: 'card_ocr_${order}_${DateTime.now().microsecondsSinceEpoch}',
            cardOrder: order,
            cardName: name,
            fullAttributes: attrs,
            specialEffect: effect,
            rawExtractedText: line,
            keywords: [name, if (effect.isNotEmpty) effect],
            isConfirmed: isConfirmed,
          ),
        );
      }
    }

    return cards;
  }
}
