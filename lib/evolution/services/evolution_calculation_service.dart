import 'package:flutter/foundation.dart';

import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';

class EvolutionCalculationException implements Exception {
  final String messageArabic;
  const EvolutionCalculationException(this.messageArabic);

  @override
  String toString() => 'EvolutionCalculationException: $messageArabic';
}

/// صف تفصيلي في نتيجة الحساب لكل مستوى أو انتقال
@immutable
class EvolutionBreakdownRow {
  final int fromLevel;
  final int toLevel;
  final String stepLabel; // مثل: '1 → 2' أو 'مستوى 2'
  final Map<String, num>
  costs; // تكلفة كل مورد في هذا الانتقال (بعد تطبيق الخصم الإضافي)
  final Map<String, num>
  costsBeforeAdditionalDiscount; // التكلفة الأصلية المخزنة قبل الخصم الإضافي
  final Map<String, num> savings; // قيمة التوفير المحققة من الخصم الإضافي
  final Map<String, String> displayCosts; // للعرض (مثلاً '-' أو أرقام)
  final String? notes;

  // حقول التوسعة المستقبلية للتكلفة قبل التخفيض الأصلي للمصدر
  final Map<String, num>? preSourceOriginalCosts;
  final double? sourceDiscountPercentage;
  final String? calculationMethodSource;

  const EvolutionBreakdownRow({
    required this.fromLevel,
    required this.toLevel,
    required this.stepLabel,
    required this.costs,
    this.costsBeforeAdditionalDiscount = const {},
    this.savings = const {},
    required this.displayCosts,
    this.notes,
    this.preSourceOriginalCosts,
    this.sourceDiscountPercentage,
    this.calculationMethodSource,
  });

  int get targetLevel => toLevel;
}

/// نتيجة الحساب التراكمي الشاملة
@immutable
class EvolutionCalculationResult {
  final EvolutionTable table;
  final EvolutionRate rate;
  final int fromLevel;
  final int toLevel;
  final LevelCostMeaning levelMeaning;
  final String explanationArabic;
  final int transitionsCount;
  final Map<String, num> totalCosts; // إجمالي تكلفة كل مورد (بعد الخصم الإضافي)
  final Map<String, num>
  totalCostsBeforeAdditionalDiscount; // إجمالي التكاليف قبل الخصم الإضافي
  final Map<String, num> totalSavings; // إجمالي مبالغ التوفير
  final double additionalDiscountPercentage; // نسبة الخصم الإضافي المطبقة
  final Set<String>
  discountedResources; // الموارد التي طُبق عليها الخصم الإضافي
  final Map<String, num>
  originalTotalCosts; // التكلفة الأصلية بنسبة 100% إن كانت معروفة
  final double appliedDiscountPercentage; // نسبة الخصم المطبقة
  final String discountSource; // مصدر الخصم (من الجدول، مخصص، بدون)
  final String accuracyStatusArabic; // حالة دقة النتيجة
  final Map<String, num> currentBalances; // الرصيد الحالي إن أدخله المستخدم
  final Map<String, num> deficits; // العجز المتبقي إن وجد
  final Map<String, num> surplus; // الفائض المتبقي إن وجد
  final List<EvolutionBreakdownRow> breakdownRows;
  final bool hasMissingData;
  final List<int> missingLevels;

  // حقول التوسعة المستقبلية للتكلفة قبل تخفيض المصدر
  final double? preSourceDiscountPercentage;
  final String? sourceDiscountDocumentationStatus;

  const EvolutionCalculationResult({
    required this.table,
    required this.rate,
    required this.fromLevel,
    required this.toLevel,
    required this.levelMeaning,
    required this.explanationArabic,
    required this.transitionsCount,
    required this.totalCosts,
    this.totalCostsBeforeAdditionalDiscount = const {},
    this.totalSavings = const {},
    this.additionalDiscountPercentage = 0.0,
    this.discountedResources = const {},
    this.originalTotalCosts = const {},
    this.appliedDiscountPercentage = 0.0,
    this.discountSource = 'بدون تخفيض',
    this.accuracyStatusArabic = 'بيانات معتمدة ومؤكدة 100%',
    this.currentBalances = const {},
    this.deficits = const {},
    this.surplus = const {},
    this.breakdownRows = const [],
    this.hasMissingData = false,
    this.missingLevels = const [],
    this.preSourceDiscountPercentage,
    this.sourceDiscountDocumentationStatus,
  });

  bool get isSuccess => true;
}

/// خدمة حساب تكاليف الترقية التراكمية واستعادة التكاليف واستنتاج الخصومات
class EvolutionCalculationService {
  /// دمج متطلبات المستويات متعددة الموارد وفق القواعد الإلزامية:
  /// 1. يتم قبول المستوى المكرر إذا كان يحدد موارد إضافية مختلفة.
  /// 2. لا يتضاعف احتساب المورد الأساسي بل يُحسب مرة واحدة تحت المستوى نفسه.
  /// 3. المستويات المعتمدة صراحة بصفر تدرج بتكلفة 0 دون اختراع تكلفة.
  static Map<int, EvolutionTableRow> buildMergedRowsByLevel(
    EvolutionTable table,
    List<String> resources,
  ) {
    final calcRows = table.calculationRows;
    final rowsByLevel = <int, List<EvolutionTableRow>>{};
    for (final r in calcRows) {
      rowsByLevel.putIfAbsent(r.level, () => []).add(r);
    }

    final merged = <int, EvolutionTableRow>{};
    for (final entry in rowsByLevel.entries) {
      final lvl = entry.key;
      final list = entry.value;
      if (list.length == 1) {
        merged[lvl] = list.first;
      } else {
        final combinedCosts = <String, num>{};
        final combinedOrigCosts = <String, num>{};
        final combinedTexts = <String, String>{};
        final notes = <String>[];

        for (final r in list) {
          r.costs.forEach((k, v) => combinedCosts[k] = v);
          r.originalCosts.forEach((k, v) => combinedOrigCosts[k] = v);
          r.textValues.forEach((k, v) => combinedTexts[k] = v);
          if (r.notes != null && r.notes!.isNotEmpty) notes.add(r.notes!);
        }

        final effectiveLabel = list
            .map((r) => r.rowLabel)
            .firstWhere(
              (lbl) => lbl != null && lbl.isNotEmpty,
              orElse: () => null,
            );

        merged[lvl] = EvolutionTableRow(
          level: lvl,
          rowLabel: effectiveLabel,
          costs: combinedCosts,
          originalCosts: combinedOrigCosts,
          textValues: combinedTexts,
          isMilestone: list.any((r) => r.isMilestone),
          isConfirmed: list.every((r) => r.isConfirmed),
          notes: notes.isNotEmpty ? notes.join(' | ') : null,
        );
      }
    }

    // إدراج المستويات المعتمدة صراحة بأن متطلباتها صفر
    for (final zeroLvl in table.explicitZeroCostLevels) {
      merged.putIfAbsent(
        zeroLvl,
        () => EvolutionTableRow(
          level: zeroLvl,
          costs: {for (final r in resources) r: 0},
          notes: 'مستوى معتمد صراحة بتكلفة صفرية',
        ),
      );
    }

    return merged;
  }

  /// استعادة التكلفة الأصلية بنسبة 100% من صورة مخفضة
  /// المعادلة: التكلفة الأصلية = التكلفة الظاهرة ÷ (1 - نسبة الخصم الأصلية / 100)
  num restoreOriginalCostValue({
    required num visibleCost,
    required double discountPercentage,
  }) {
    if (discountPercentage >= 100.0) {
      throw const EvolutionCalculationException(
        'لا يمكن استعادة التكلفة الأصلية بنسبة خصم 100% لأنها تؤدي إلى قسمة على صفر.',
      );
    }
    if (discountPercentage < 0.0) {
      throw const EvolutionCalculationException(
        'نسبة الخصم لا يمكن أن تكون سالبة.',
      );
    }
    if (discountPercentage == 0.0) {
      return visibleCost;
    }

    final factor = 1.0 - (discountPercentage / 100.0);
    final restored = visibleCost / factor;
    // تقريب لأقرب عدد صحيح
    return restored.round();
  }

  /// استعادة التكلفة الأصلية مع توضيح أثر التقريب
  DiscountRestorationResult restoreOriginalCostDetails({
    required num visibleCost,
    required double discountPercentage,
  }) {
    final restored = restoreOriginalCostValue(
      visibleCost: visibleCost,
      discountPercentage: discountPercentage,
    );

    return DiscountRestorationResult(
      visibleCost: visibleCost,
      originalDiscountPercentage: discountPercentage,
      restoredOriginalCost: restored,
      hasRoundingWarning: true,
      formulaExplanationArabic:
          'التكلفة الأصلية ($restored) = التكلفة الظاهرة ($visibleCost) ÷ (1 - $discountPercentage%) [قد تتأثر الأرقام المستنتجة بتقريب اللعبة الداخلي]',
    );
  }

  /// استنتاج نسبة الخصم من السعر الفعلي الظاهر والسعر الأصلي
  /// المعادلة: نسبة الخصم المستنتجة = (1 - السعر الظاهر ÷ السعر الأصلي) × 100
  DerivedDiscountResult deriveDiscountPercentage({
    required num visiblePrice,
    required num referenceOriginalPrice,
    int? level,
  }) {
    if (referenceOriginalPrice <= 0) {
      throw const EvolutionCalculationException(
        'السعر الأصلي المرجعي يجب أن يكون قيمة موجبة أكبر من صفر.',
      );
    }
    if (visiblePrice < 0) {
      throw const EvolutionCalculationException(
        'السعر الظاهر لا يمكن أن يكون قيمة سالبة.',
      );
    }

    if (visiblePrice >= referenceOriginalPrice) {
      return DerivedDiscountResult(
        level: level ?? 1,
        visiblePrice: visiblePrice,
        referenceOriginalPrice: referenceOriginalPrice,
        derivedDiscountPercentage: 0.0,
        isEstimated: true,
      );
    }

    final ratio = visiblePrice / referenceOriginalPrice;
    final derived = (1.0 - ratio) * 100.0;
    // تقريب لرقمين عشريين
    final rounded = double.parse(derived.toStringAsFixed(2));

    return DerivedDiscountResult(
      level: level ?? 1,
      visiblePrice: visiblePrice,
      referenceOriginalPrice: referenceOriginalPrice,
      derivedDiscountPercentage: rounded,
      isEstimated: true,
    );
  }

  /// مقارنة نسبة الخصم عبر عدة مستويات للتحقق من تطابقها
  MultiLevelDiscountComparison compareMultiLevelDiscounts(
    List<DerivedDiscountInput> inputs,
  ) {
    if (inputs.isEmpty) {
      return const MultiLevelDiscountComparison(
        results: [],
        isConsistent: false,
        averageDiscountPercentage: 0.0,
        statusDescriptionArabic: 'لا توجد مستويات مدخلة للمقارنة',
      );
    }

    final results = <DerivedDiscountResult>[];
    for (final inp in inputs) {
      results.add(
        deriveDiscountPercentage(
          visiblePrice: inp.visiblePrice,
          referenceOriginalPrice: inp.referenceOriginalPrice,
          level: inp.level,
        ),
      );
    }

    final firstPct = results.first.derivedDiscountPercentage;
    // التحقق من اتساق النسبة ضمن هامش تفاوت أقصاه 1.5% لاختلاف تقريب اللعبة
    final isConsistent = results.every(
      (r) => (r.derivedDiscountPercentage - firstPct).abs() <= 1.5,
    );

    final sum = results
        .map((r) => r.derivedDiscountPercentage)
        .reduce((a, b) => a + b);
    final avg = double.parse((sum / results.length).toStringAsFixed(2));

    final status = isConsistent
        ? 'نسبة الخصم موحدة ومتسقة عبر المستويات المقارنة بمعدل تقريبي $avg%'
        : 'نسب الخصم متباينة بين المستويات المدخلة؛ قد تختلف نسب التطوير بحسب الفئة';

    return MultiLevelDiscountComparison(
      results: results,
      isConsistent: isConsistent,
      averageDiscountPercentage: avg,
      statusDescriptionArabic: status,
    );
  }

  /// التحقق من صحة نسبة الخصم الإضافي (1% إلى 100%)
  static void validateAdditionalDiscount(double? discountPercentage) {
    if (discountPercentage == null) return;
    if (discountPercentage < 1.0 || discountPercentage > 100.0) {
      throw EvolutionCalculationException(
        'نسبة الخصم الإضافي ($discountPercentage%) غير صالحة؛ يجب أن تكون بين 1% و 100%.',
      );
    }
  }

  /// حساب التكلفة بعد الخصم الإضافي لقيمة مفردة وفق المعادلة: C × (1 - D / 100)
  static num calculateAdditionalDiscount({
    required num baseCost,
    required double discountPercentage,
    RoundingRule roundingRule = RoundingRule.round,
  }) {
    validateAdditionalDiscount(discountPercentage);
    if (baseCost <= 0) return 0;
    final factor = 1.0 - (discountPercentage / 100.0);
    final raw = baseCost * factor;
    switch (roundingRule) {
      case RoundingRule.round:
        return raw.round();
      case RoundingRule.floor:
        return raw.floor();
      case RoundingRule.ceil:
        return raw.ceil();
    }
  }

  /// تنفيذ الحساب التراكمي وفق قواعد النطاق والمعنى ومعدل التخفيض والخصم الإضافي
  EvolutionCalculationResult calculate({
    required EvolutionTable table,
    required EvolutionRate rate,
    required int fromLevel,
    required int toLevel,
    Map<String, num>? userCurrentBalances,
    List<String>? selectedResources,
    double? customDiscountPercentage, // خصم مخصص اختياري من 1% إلى 100%
    double? additionalDiscountPercentage, // الخصم الإضافي من 1% إلى 100% فوق قيم الجدول المخفضة
    Set<String>? additionalDiscountResources, // الموارد المحددة للخصم الإضافي
    RoundingRule additionalDiscountRoundingRule = RoundingRule.round,
  }) {
    // 0. التحقق من دعم الجدول لطريقة حساب تكلفة النطاق
    if (!table.isCalculationMethodSupported(TableCalculationMethod.rangeCost)) {
      throw const EvolutionCalculationException(
        'طريقة حساب تكلفة النطاق (rangeCost) غير مدعومة لهذا الجدول وفق تعريفه المعتمد.',
      );
    }

    // 1. التحقق من منطقية النطاق
    if (fromLevel < 0 || toLevel < 0) {
      throw const EvolutionCalculationException(
        'أرقام المستويات لا يمكن أن تكون سالبة.',
      );
    }
    if (fromLevel > toLevel) {
      throw EvolutionCalculationException(
        'مستوى البداية ($fromLevel) أعلى من المستوى المستهدف ($toLevel). لا يمكن الحساب بصورة عكسية.',
      );
    }
    if (table.availableLevels.isNotEmpty) {
      if (!table.availableLevels.contains(fromLevel)) {
        throw EvolutionCalculationException(
          'مستوى البداية ($fromLevel) غير مدعوم في بيانات هذا الجدول (${table.tableName}). المستويات المتاحة فقط هي المدعومة.',
        );
      }
      if (!table.availableLevels.contains(toLevel)) {
        throw EvolutionCalculationException(
          'المستوى المستهدف ($toLevel) غير مدعوم في بيانات هذا الجدول (${table.tableName}). المستويات المتاحة فقط هي المدعومة.',
        );
      }
    }

    if (customDiscountPercentage != null) {
      if (customDiscountPercentage < 0 || customDiscountPercentage > 100) {
        throw const EvolutionCalculationException(
          'نسبة الخصم المخصص يجب أن تكون بين 0% و 100%.',
        );
      }
    }

    // التحقق من نسبة الخصم الإضافي (يجب أن تكون بين 1% و 100%)
    if (additionalDiscountPercentage != null) {
      validateAdditionalDiscount(additionalDiscountPercentage);
    }

    final allTableResources = table.resources
        .toSet()
        .union(table.rows.expand((r) => r.costs.keys).toSet())
        .toList();
    final resources = selectedResources ?? allTableResources;
    final balances = userCurrentBalances ?? {};
    final effectiveDiscountedResources =
        additionalDiscountResources ?? resources.toSet();

    // 2. حالة التساوي: البداية = النهاية (التكلفة صفر)
    if (fromLevel == toLevel) {
      final zeroTotals = {for (final r in resources) r: 0};
      final zeroDeficits = <String, num>{};
      final surplus = <String, num>{};

      for (final r in resources) {
        final bal = balances[r] ?? 0;
        surplus[r] = bal;
      }

      return EvolutionCalculationResult(
        table: table,
        rate: rate,
        fromLevel: fromLevel,
        toLevel: toLevel,
        levelMeaning: table.levelMeaning,
        explanationArabic:
            'مستوى البداية يساوي المستوى المستهدف ($fromLevel)، التكلفة الإضافية صفر.',
        transitionsCount: 0,
        totalCosts: zeroTotals,
        totalCostsBeforeAdditionalDiscount: zeroTotals,
        totalSavings: zeroTotals,
        additionalDiscountPercentage: additionalDiscountPercentage ?? 0.0,
        discountedResources: effectiveDiscountedResources,
        originalTotalCosts: zeroTotals,
        appliedDiscountPercentage: 0.0,
        discountSource: 'لا يوجد',
        accuracyStatusArabic: 'تكلفة صفرية مؤكدة',
        currentBalances: balances,
        deficits: zeroDeficits,
        surplus: surplus,
        breakdownRows: const [],
      );
    }

    // 3. تحديد المستويات المطلوبة للدخول في الحساب مع دمج الموارد الإضافية للمستوى نفسه
    final mergedRowByLevel = buildMergedRowsByLevel(table, resources);

    final targetLevelsToSum = <int>[];
    final breakdown = <EvolutionBreakdownRow>[];

    if (table.levelMeaning == LevelCostMeaning.transitionToLevel) {
      for (int lvl = fromLevel + 1; lvl <= toLevel; lvl++) {
        targetLevelsToSum.add(lvl);
      }
    } else {
      for (int lvl = fromLevel; lvl < toLevel; lvl++) {
        targetLevelsToSum.add(lvl);
      }
    }

    // 4. التحقق من اكتمال البيانات وعدم وجود مستويات ناقصة غير معتمدة
    final missing = <int>[];
    for (final lvl in targetLevelsToSum) {
      if (!mergedRowByLevel.containsKey(lvl)) {
        missing.add(lvl);
      }
    }

    if (missing.isNotEmpty) {
      throw EvolutionCalculationException(
        'بيانات الجدول غير مكتملة، المستويات التالية مفقودة في النطاق: ${missing.take(5).join(", ")}${missing.length > 5 ? "..." : ""}. لا يمكن افتراض تكلفتها مجانية دون تأكيد صريح بأن متطلباتها صفر.',
      );
    }

    // 5. تحديد نسبة الخصم المطبقة ومصدرها ومنع تطبيق الخصم مرتين
    double effectiveDiscountPct = 0.0;
    String discountSource = 'بدون تخفيض';
    String accuracyStatus = 'بيانات معتمدة ومؤكدة 100%';

    if (customDiscountPercentage != null && customDiscountPercentage > 0) {
      effectiveDiscountPct = customDiscountPercentage;
      discountSource = 'خصم مخصص ($customDiscountPercentage%)';
      accuracyStatus = 'نتائج تقديرية بناءً على نسبة خصم مخصصة';
    } else if (rate.rateType == EvolutionRateType.calculatedDiscount &&
        rate.discountPercentage > 0) {
      // منع تطبيق الخصم إذا كان الجدول في الأصل جدولاً مخفضاً بالفعل
      final isAlreadyDiscountedTable =
          table.originalDiscountPercentage != null &&
          table.originalDiscountPercentage! > 0;

      if (!isAlreadyDiscountedTable) {
        effectiveDiscountPct = rate.discountPercentage;
        discountSource = '${rate.name} (${rate.discountPercentage}%)';
        accuracyStatus = 'محسوبة وفق معدل التخفيض المعتمد بالجدول';
      } else {
        // الجدول مخفض بالفعل في بياناته الأساسية، لا يُطبق عليه تخفيض إضافي تلقائي
        effectiveDiscountPct = 0.0;
        discountSource = 'بيانات الجدول الفعلية المخفضة (تجنب التخفيض المزدوج)';
        accuracyStatus = 'بيانات معتمدة من جدول مخفض أصلاً';
      }
    } else if (rate.rateType == EvolutionRateType.actualTable) {
      effectiveDiscountPct = 0.0;
      discountSource = 'الجدول الفعلي المستقل (${rate.name})';
      accuracyStatus = 'بيانات معتمدة من الجدول المباشر';
    }

    if (additionalDiscountPercentage != null &&
        additionalDiscountPercentage > 0) {
      discountSource =
          '$discountSource + خصم إضافي ($additionalDiscountPercentage%)';
    }

    // 6. تجميع التكاليف وتطبيق معدل التخفيض والخصم الإضافي
    final totals = <String, num>{for (final r in resources) r: 0};
    final totalsBeforeAdditionalDiscount = <String, num>{
      for (final r in resources) r: 0,
    };
    final totalSavings = <String, num>{for (final r in resources) r: 0};
    final originalTotals = <String, num>{for (final r in resources) r: 0};

    for (final lvl in targetLevelsToSum) {
      final row = mergedRowByLevel[lvl]!;
      final stepCosts = <String, num>{};
      final stepCostsBeforeDiscount = <String, num>{};
      final stepSavings = <String, num>{};
      final stepDisplay = <String, String>{};

      for (final resName in resources) {
        final baseNum = row.costs[resName] ?? 0;
        final textVal = row.textValues[resName];

        // 1. حساب التكلفة الأصلية (100%) إن كان الجدول مخفضاً أصلاً
        num originalCost = baseNum;
        if (table.originalDiscountPercentage != null &&
            table.originalDiscountPercentage! > 0) {
          originalCost = restoreOriginalCostValue(
            visibleCost: baseNum,
            discountPercentage: table.originalDiscountPercentage!,
          );
        }
        originalTotals[resName] = (originalTotals[resName] ?? 0) + originalCost;

        // 2. تطبيق معدل الجدول العادي إن وجد
        num tableAdjustedCost = baseNum;
        if (effectiveDiscountPct > 0 && baseNum > 0) {
          final factor = 1.0 - (effectiveDiscountPct / 100.0);
          final rawDiscounted = baseNum * factor;
          switch (rate.roundingRule) {
            case RoundingRule.round:
              tableAdjustedCost = rawDiscounted.round();
              break;
            case RoundingRule.floor:
              tableAdjustedCost = rawDiscounted.floor();
              break;
            case RoundingRule.ceil:
              tableAdjustedCost = rawDiscounted.ceil();
              break;
          }
        }

        // التكلفة قبل الخصم الإضافي (وهي التكلفة المخزنة في الجدول)
        final costBeforeAdd = tableAdjustedCost;
        stepCostsBeforeDiscount[resName] = costBeforeAdd;
        totalsBeforeAdditionalDiscount[resName] =
            (totalsBeforeAdditionalDiscount[resName] ?? 0) + costBeforeAdd;

        // 3. تطبيق الخصم الإضافي (المعادلة: C × (1 - D / 100))
        num finalEffectiveCost = costBeforeAdd;
        num resSavings = 0;

        if (additionalDiscountPercentage != null &&
            additionalDiscountPercentage > 0 &&
            costBeforeAdd > 0 &&
            effectiveDiscountedResources.contains(resName)) {
          final addFactor = 1.0 - (additionalDiscountPercentage / 100.0);
          final rawAddDiscounted = costBeforeAdd * addFactor;
          switch (additionalDiscountRoundingRule) {
            case RoundingRule.round:
              finalEffectiveCost = rawAddDiscounted.round();
              break;
            case RoundingRule.floor:
              finalEffectiveCost = rawAddDiscounted.floor();
              break;
            case RoundingRule.ceil:
              finalEffectiveCost = rawAddDiscounted.ceil();
              break;
          }
          resSavings = costBeforeAdd - finalEffectiveCost;
        }

        stepCosts[resName] = finalEffectiveCost;
        stepSavings[resName] = resSavings;
        totals[resName] = (totals[resName] ?? 0) + finalEffectiveCost;
        totalSavings[resName] = (totalSavings[resName] ?? 0) + resSavings;

        if (textVal != null &&
            textVal.trim().isNotEmpty &&
            finalEffectiveCost == 0) {
          stepDisplay[resName] = textVal;
        } else {
          stepDisplay[resName] = finalEffectiveCost.toString();
        }
      }

      final label = table.levelMeaning == LevelCostMeaning.transitionToLevel
          ? '${lvl - 1} → $lvl'
          : 'مستوى $lvl';

      breakdown.add(
        EvolutionBreakdownRow(
          fromLevel: table.levelMeaning == LevelCostMeaning.transitionToLevel
              ? lvl - 1
              : lvl,
          toLevel: table.levelMeaning == LevelCostMeaning.transitionToLevel
              ? lvl
              : lvl + 1,
          stepLabel: label,
          costs: stepCosts,
          costsBeforeAdditionalDiscount: stepCostsBeforeDiscount,
          savings: stepSavings,
          displayCosts: stepDisplay,
          notes: row.notes,
        ),
      );
    }

    // 7. حساب العجز والفائض بعد مقارنة الرصيد الحالي
    final deficits = <String, num>{};
    final surplus = <String, num>{};

    for (final resName in resources) {
      final totalNeeded = totals[resName] ?? 0;
      final currentBal = balances[resName] ?? 0;

      if (currentBal >= totalNeeded) {
        deficits[resName] = 0;
        surplus[resName] = currentBal - totalNeeded;
      } else {
        deficits[resName] = totalNeeded - currentBal;
        surplus[resName] = 0;
      }
    }

    // 8. صياغة التفسير العربي الدقيق للنطاق
    final explanation = table.levelMeaning == LevelCostMeaning.transitionToLevel
        ? 'الحساب من المستوى $fromLevel إلى المستوى $toLevel شاملًا تكلفة الوصول إلى المستوى $toLevel، ولا يشمل أي تطوير بعده.'
        : 'الحساب من المستوى $fromLevel إلى المستوى $toLevel شاملًا تكلفة تطوير كل مستوى للوصول إلى المستوى $toLevel.';

    return EvolutionCalculationResult(
      table: table,
      rate: rate,
      fromLevel: fromLevel,
      toLevel: toLevel,
      levelMeaning: table.levelMeaning,
      explanationArabic: explanation,
      transitionsCount: targetLevelsToSum.length,
      totalCosts: totals,
      totalCostsBeforeAdditionalDiscount: totalsBeforeAdditionalDiscount,
      totalSavings: totalSavings,
      additionalDiscountPercentage: additionalDiscountPercentage ?? 0.0,
      discountedResources: effectiveDiscountedResources,
      originalTotalCosts: originalTotals,
      appliedDiscountPercentage: effectiveDiscountPct,
      discountSource: discountSource,
      accuracyStatusArabic: accuracyStatus,
      currentBalances: balances,
      deficits: deficits,
      surplus: surplus,
      breakdownRows: breakdown,
      hasMissingData: false,
      missingLevels: const [],
    );
  }

  /// حساب أقصى مستوى يمكن الوصول إليه بناءً على الأرصدة المتوفرة ومعدلات الخصم
  EvolutionReachableLevelResult calculateReachableLevel({
    required EvolutionTable table,
    required int currentLevel,
    required Map<String, num> availableBalances,
    int? targetGoalLevel,
    double? additionalDiscountPercentage,
    Set<String>? additionalDiscountResources,
    RoundingRule additionalDiscountRoundingRule = RoundingRule.round,
  }) {
    if (!table.isCalculationMethodSupported(
      TableCalculationMethod.reachableLevel,
    )) {
      throw const EvolutionCalculationException(
        'طريقة حساب أقصى مستوى ممكن (reachableLevel) غير مدعومة لهذا الجدول وفق تعريفه المعتمد.',
      );
    }

    if (currentLevel < 0) {
      throw const EvolutionCalculationException(
        'المستوى الحالي لا يمكن أن يكون سالباً.',
      );
    }
    if (targetGoalLevel != null && targetGoalLevel < currentLevel) {
      throw EvolutionCalculationException(
        'المستوى المستهدف ($targetGoalLevel) أقل من المستوى الحالي ($currentLevel).',
      );
    }
    if (additionalDiscountPercentage != null &&
        additionalDiscountPercentage > 0) {
      validateAdditionalDiscount(additionalDiscountPercentage);
    }

    final resources = table.resources
        .toSet()
        .union(table.rows.expand((r) => r.costs.keys).toSet())
        .toList();
    final balances = Map<String, num>.from(availableBalances);
    for (final r in resources) {
      balances.putIfAbsent(r, () => 0);
    }

    final effectiveDiscountedResources =
        additionalDiscountResources ?? resources.toSet();
    final mergedRowByLevel = buildMergedRowsByLevel(table, resources);

    int reachedLevel = currentLevel;
    final consumed = <String, num>{for (final r in resources) r: 0};
    final remaining = Map<String, num>.from(balances);
    final totalBeforeDiscount = <String, num>{for (final r in resources) r: 0};
    final totalAfterDiscount = <String, num>{for (final r in resources) r: 0};
    final totalSavings = <String, num>{for (final r in resources) r: 0};
    final stepsTaken = <EvolutionBreakdownRow>[];

    final maxAvailableLevel = table.maxLevel;
    int candidateNextLevel = currentLevel + 1;

    while (candidateNextLevel <= maxAvailableLevel) {
      if (targetGoalLevel != null && reachedLevel >= targetGoalLevel) {
        break;
      }

      final row = mergedRowByLevel[candidateNextLevel];
      if (row == null) {
        break;
      }

      final stepCosts = <String, num>{};
      final stepCostsBefore = <String, num>{};
      final stepSavings = <String, num>{};
      final stepDisplay = <String, String>{};
      bool canAfford = true;

      for (final res in resources) {
        final baseNum = row.costs[res] ?? 0;
        num costAfter = baseNum;
        num resSaving = 0;

        if (additionalDiscountPercentage != null &&
            additionalDiscountPercentage > 0 &&
            baseNum > 0 &&
            effectiveDiscountedResources.contains(res)) {
          costAfter = calculateAdditionalDiscount(
            baseCost: baseNum,
            discountPercentage: additionalDiscountPercentage,
            roundingRule: additionalDiscountRoundingRule,
          );
          resSaving = baseNum - costAfter;
        }

        stepCosts[res] = costAfter;
        stepCostsBefore[res] = baseNum;
        stepSavings[res] = resSaving;
        stepDisplay[res] = costAfter.toString();

        if ((remaining[res] ?? 0) < costAfter) {
          canAfford = false;
        }
      }

      if (!canAfford) {
        break;
      }

      for (final res in resources) {
        final cost = stepCosts[res]!;
        remaining[res] = (remaining[res] ?? 0) - cost;
        consumed[res] = (consumed[res] ?? 0) + cost;
        totalBeforeDiscount[res] =
            (totalBeforeDiscount[res] ?? 0) + stepCostsBefore[res]!;
        totalAfterDiscount[res] = (totalAfterDiscount[res] ?? 0) + cost;
        totalSavings[res] = (totalSavings[res] ?? 0) + stepSavings[res]!;
      }

      reachedLevel = candidateNextLevel;
      stepsTaken.add(
        EvolutionBreakdownRow(
          fromLevel: candidateNextLevel - 1,
          toLevel: candidateNextLevel,
          stepLabel: '${candidateNextLevel - 1} → $candidateNextLevel',
          costs: stepCosts,
          costsBeforeAdditionalDiscount: stepCostsBefore,
          savings: stepSavings,
          displayCosts: stepDisplay,
          notes: row.notes,
        ),
      );

      candidateNextLevel++;
    }

    // حساب متطلبات وعجز المستوى التالي مباشرة (Mode A و Mode C)
    final nextCandidate = reachedLevel + 1;
    final nextRow = mergedRowByLevel[nextCandidate];
    final nextLevelCosts = <String, num>{};
    final nextLevelDeficits = <String, num>{};
    final nextLevelMissing = <String>[];
    bool isNextBlockedByAdditional = false;

    if (nextRow != null) {
      for (final res in resources) {
        final baseNum = nextRow.costs[res] ?? 0;
        num costAfter = baseNum;
        if (additionalDiscountPercentage != null &&
            additionalDiscountPercentage > 0 &&
            baseNum > 0 &&
            effectiveDiscountedResources.contains(res)) {
          costAfter = calculateAdditionalDiscount(
            baseCost: baseNum,
            discountPercentage: additionalDiscountPercentage,
            roundingRule: additionalDiscountRoundingRule,
          );
        }
        nextLevelCosts[res] = costAfter;
        final rem = remaining[res] ?? 0;
        if (rem < costAfter) {
          nextLevelDeficits[res] = costAfter - rem;
          nextLevelMissing.add(res);
          if (res != resources.first) {
            isNextBlockedByAdditional = true;
          }
        } else {
          nextLevelDeficits[res] = 0;
        }
      }
    }

    final shortageForTarget = <String, num>{};
    bool reachedTarget = false;
    if (targetGoalLevel != null) {
      reachedTarget = reachedLevel >= targetGoalLevel;
      if (!reachedTarget) {
        for (int l = reachedLevel + 1; l <= targetGoalLevel; l++) {
          final row = mergedRowByLevel[l];
          if (row != null) {
            for (final res in resources) {
              final baseNum = row.costs[res] ?? 0;
              num cost = baseNum;
              if (additionalDiscountPercentage != null &&
                  additionalDiscountPercentage > 0 &&
                  baseNum > 0 &&
                  effectiveDiscountedResources.contains(res)) {
                cost = calculateAdditionalDiscount(
                  baseCost: baseNum,
                  discountPercentage: additionalDiscountPercentage,
                  roundingRule: additionalDiscountRoundingRule,
                );
              }
              shortageForTarget[res] = (shortageForTarget[res] ?? 0) + cost;
            }
          }
        }
        for (final res in resources) {
          final rem = remaining[res] ?? 0;
          final totalNeeded = shortageForTarget[res] ?? 0;
          shortageForTarget[res] = (totalNeeded > rem)
              ? (totalNeeded - rem)
              : 0;
        }
      }
    }

    final levelsUp = reachedLevel - currentLevel;
    final explanation = levelsUp == 0
        ? 'الرصيد الحالي لا يكفي للانتقال حتى إلى المستوى التالي (${currentLevel + 1}).'
        : 'تم الوصول بنجاح من المستوى $currentLevel إلى المستوى $reachedLevel (ترقية $levelsUp مستويات).';

    return EvolutionReachableLevelResult(
      table: table,
      initialLevel: currentLevel,
      reachedLevel: reachedLevel,
      targetGoalLevel: targetGoalLevel,
      reachedTarget: reachedTarget,
      initialBalances: availableBalances,
      consumedResources: consumed,
      remainingBalances: remaining,
      shortageForTarget: shortageForTarget,
      totalCostBeforeDiscount: totalBeforeDiscount,
      totalCostAfterDiscount: totalAfterDiscount,
      totalSavings: totalSavings,
      stepsTaken: stepsTaken,
      additionalDiscountPercentage: additionalDiscountPercentage ?? 0.0,
      nextLevelCosts: nextLevelCosts,
      nextLevelDeficits: nextLevelDeficits,
      nextLevelMissingResources: nextLevelMissing,
      isNextLevelBlockedByAdditionalResource: isNextBlockedByAdditional,
      explanationArabic: explanation,
    );
  }

  /// الوضع B: كم أحتاج للوصول إلى مستوى محدد؟ (مع حساب العجز والمتبقي وتعدد الموارد)
  EvolutionModeBResult calculateTargetRequirements({
    required EvolutionTable table,
    required int currentLevel,
    required int targetLevel,
    Map<String, num>? currentInventory,
    double? additionalDiscountPercentage,
    Set<String>? additionalDiscountResources,
    RoundingRule additionalDiscountRoundingRule = RoundingRule.round,
  }) {
    if (currentLevel < 0 || targetLevel < 0) {
      throw const EvolutionCalculationException(
        'أرقام المستويات لا يمكن أن تكون سالبة.',
      );
    }
    if (currentLevel > targetLevel) {
      throw EvolutionCalculationException(
        'المستوى الحالي ($currentLevel) أكبر من المستوى المستهدف ($targetLevel).',
      );
    }

    final rate = table.rates.isNotEmpty
        ? table.rates.first
        : const EvolutionRate(id: 'std', name: 'بدون تخفيض');

    final calcResult = calculate(
      table: table,
      rate: rate,
      fromLevel: currentLevel,
      toLevel: targetLevel,
      userCurrentBalances: currentInventory,
      additionalDiscountPercentage: additionalDiscountPercentage,
      additionalDiscountResources: additionalDiscountResources,
      additionalDiscountRoundingRule: additionalDiscountRoundingRule,
    );

    final additionalReqs = <int, Map<String, num>>{};
    for (final row in calcResult.breakdownRows) {
      if (row.costs.length > 1) {
        additionalReqs[row.toLevel] = Map<String, num>.from(row.costs);
      }
    }

    final isFullyAffordable = calcResult.deficits.values.every((v) => v <= 0);

    return EvolutionModeBResult(
      table: table,
      currentLevel: currentLevel,
      targetLevel: targetLevel,
      totalCosts: calcResult.totalCosts,
      availableBalances: currentInventory ?? {},
      deficits: calcResult.deficits,
      surplus: calcResult.surplus,
      additionalRequirementsByLevel: additionalReqs,
      breakdownRows: calcResult.breakdownRows,
      isFullyAffordable: isFullyAffordable,
      explanationArabic: calcResult.explanationArabic,
    );
  }
}

/// نتيجة حساب الوضع B: كم أحتاج للوصول إلى مستوى محدد
@immutable
class EvolutionModeBResult {
  final EvolutionTable table;
  final int currentLevel;
  final int targetLevel;
  final Map<String, num> totalCosts;
  final Map<String, num> availableBalances;
  final Map<String, num> deficits;
  final Map<String, num> surplus;
  final Map<int, Map<String, num>> additionalRequirementsByLevel;
  final List<EvolutionBreakdownRow> breakdownRows;
  final bool isFullyAffordable;
  final String explanationArabic;

  const EvolutionModeBResult({
    required this.table,
    required this.currentLevel,
    required this.targetLevel,
    required this.totalCosts,
    required this.availableBalances,
    required this.deficits,
    required this.surplus,
    required this.additionalRequirementsByLevel,
    required this.breakdownRows,
    required this.isFullyAffordable,
    required this.explanationArabic,
  });
}

/// نتيجة حساب أقصى مستوى يمكن الوصول إليه من الرصيد المتوفر
@immutable
class EvolutionReachableLevelResult {
  final EvolutionTable table;
  final int initialLevel;
  final int reachedLevel;
  final int? targetGoalLevel;
  final bool reachedTarget;
  final Map<String, num> initialBalances;
  final Map<String, num> consumedResources;
  final Map<String, num> remainingBalances;
  final Map<String, num> shortageForTarget;
  final Map<String, num> totalCostBeforeDiscount;
  final Map<String, num> totalCostAfterDiscount;
  final Map<String, num> totalSavings;
  final List<EvolutionBreakdownRow> stepsTaken;
  final double additionalDiscountPercentage;
  final Map<String, num> nextLevelCosts;
  final Map<String, num> nextLevelDeficits;
  final List<String> nextLevelMissingResources;
  final bool isNextLevelBlockedByAdditionalResource;
  final String explanationArabic;

  const EvolutionReachableLevelResult({
    required this.table,
    required this.initialLevel,
    required this.reachedLevel,
    this.targetGoalLevel,
    this.reachedTarget = false,
    required this.initialBalances,
    required this.consumedResources,
    required this.remainingBalances,
    this.shortageForTarget = const {},
    required this.totalCostBeforeDiscount,
    required this.totalCostAfterDiscount,
    required this.totalSavings,
    required this.stepsTaken,
    this.additionalDiscountPercentage = 0.0,
    this.nextLevelCosts = const {},
    this.nextLevelDeficits = const {},
    this.nextLevelMissingResources = const [],
    this.isNextLevelBlockedByAdditionalResource = false,
    required this.explanationArabic,
  });

  int get levelsUpgraded => reachedLevel - initialLevel;
  bool get hasShortage => shortageForTarget.values.any((v) => v > 0);
  int get startingLevel => initialLevel;
  int? get targetLevel => targetGoalLevel;
  bool get isGoalReached => reachedTarget;
  Map<String, num> get consumedCosts => consumedResources;
  Map<String, num> get deficitsToTarget => shortageForTarget;
  Map<String, num> get costsBeforeDiscount => totalCostBeforeDiscount;
  Map<String, num> get savingsFromDiscount => totalSavings;
}
