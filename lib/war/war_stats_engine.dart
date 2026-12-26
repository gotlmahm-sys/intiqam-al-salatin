import 'dart:math';

import 'models/war_models.dart';

/// نتيجة حساب قدرة العلاج والعامل المحدد (Bottleneck)
class HealFactor {
  final String key; // speedups | coins | resources
  final String label;
  final int units; // عدد الجنود القابلين للعلاج بهذا المورد
  final double available; // الكمية المتاحة (ساعات / عملات / ملايين)
  final String unit; // ساعة / عملة / مليون
  final String? bottleneckResource; // المورد الفرعي المحدد إن وجد (مثلا: فضة)

  const HealFactor({
    required this.key,
    required this.label,
    required this.units,
    required this.available,
    required this.unit,
    this.bottleneckResource,
  });
}

class HealCapacityResult {
  final bool applicable;
  final List<HealFactor> factors;
  final HealFactor? limitingFactor; // العامل المحدد (الأقل قدرة)
  final int healableUnits; // القدرة الفعلية المشتركة على العلاج
  final int unmetUnits; // الجنود الذين لا يمكن علاجهم بسبب نقص المورد المحدد

  const HealCapacityResult({
    required this.applicable,
    required this.factors,
    this.limitingFactor,
    required this.healableUnits,
    this.unmetUnits = 0,
  });
}

/// نتيجة تقييم خطة الاستهلاك والالتزام
class PlanComplianceResult {
  final double cumulativeUsed;
  final double intervalDelta;
  final double budgetLimit;
  final double remainingBudget;
  final double consumedPct;
  final double remainingPct;
  final PaceEvaluation pace;
  final bool isOverBudget;
  final double excessAmount;

  const PlanComplianceResult({
    required this.cumulativeUsed,
    required this.intervalDelta,
    required this.budgetLimit,
    required this.remainingBudget,
    required this.consumedPct,
    required this.remainingPct,
    required this.pace,
    required this.isOverBudget,
    required this.excessAmount,
  });
}

/// إحصائيات الجيش المحسوبة من اللقطات
class ArmyStatsComputation {
  final int baselineArmy;
  final int totalLost;
  final int totalHealed;
  final int totalAdded;
  final int currentArmy;
  final double lossPct;
  final double remainingPct;

  const ArmyStatsComputation({
    required this.baselineArmy,
    required this.totalLost,
    required this.totalHealed,
    required this.totalAdded,
    required this.currentArmy,
    required this.lossPct,
    required this.remainingPct,
  });
}

/// نموذج تخصيص المخزون للحرب (Inventory Allocation Model - REQ §9.1)
class WarInventoryAllocation {
  final double totalStock; // المخزون الكلي (مثلا 2000 ساعة)
  final double allocationPercentage; // نسبة التخصيص للحرب (مثلا 50%)
  final double baselineAllocated; // خط الأساس المخصص للحرب (1000 ساعة)
  final double inWarConsumption; // الاستهلاك المثبت داخل الحرب
  final double externalChanges; // التغيرات أو الزيادات من خارج الحرب
  final double remainingAllocated; // الرصيد المتبقي المخصص للحرب
  final bool isExceeded; // هل تجاوز الاستهلاك المخصص
  final double excessAmount; // مقدار التجاوز

  const WarInventoryAllocation({
    required this.totalStock,
    required this.allocationPercentage,
    required this.baselineAllocated,
    required this.inWarConsumption,
    this.externalChanges = 0.0,
    required this.remainingAllocated,
    required this.isExceeded,
    required this.excessAmount,
  });
}

/// تقدير وتيرة ومعدل الاستهلاك (Consumption Pace Estimation - REQ §9.3)
class ConsumptionPaceEstimation {
  final double expectedPacePerHour;
  final double actualPacePerHour;
  final double estimatedTotalAtEnd;
  final bool hasReliableData;
  final String statusMessage;

  const ConsumptionPaceEstimation({
    required this.expectedPacePerHour,
    required this.actualPacePerHour,
    required this.estimatedTotalAtEnd,
    required this.hasReliableData,
    required this.statusMessage,
  });
}

/// محرك إحصائيات الحروب والقدرات الحسابية المتكامل
/// مستمد بدقة من war-stats-engine.ts و war-config.ts في المشروع المرجعي
class WarStatsEngine {
  /// 1. المعادلة المركزية لحساب حجم الجيش الصافي من اللقطات:
  /// Current Army = max(0, Baseline - Lost + Healed + Added)
  static ArmyStatsComputation computeArmyStats({
    required int baselineArmy,
    required int armyLost,
    required int armyHealed,
    required int armyAdded,
  }) {
    final validBaseline = max(0, baselineArmy);
    final validLost = max(0, armyLost);
    final validHealed = max(0, armyHealed);
    final validAdded = max(0, armyAdded);

    final currentArmy = max(
      0,
      validBaseline - validLost + validHealed + validAdded,
    );

    final lossPct = validBaseline > 0
        ? (validLost / validBaseline) * 100.0
        : 0.0;
    final remainingPct = validBaseline > 0
        ? (currentArmy / validBaseline) * 100.0
        : 0.0;

    return ArmyStatsComputation(
      baselineArmy: validBaseline,
      totalLost: validLost,
      totalHealed: validHealed,
      totalAdded: validAdded,
      currentArmy: currentArmy,
      lossPct: lossPct,
      remainingPct: remainingPct,
    );
  }

  /// 2. حساب قدرة العلاج الفعلية والعامل المحدد (Limiting Factor / Bottleneck)
  /// يستند إلى معدلات الاستهلاك الموثقة:
  /// - التسريعات: ساعات لكل وحدة جنود (مثلا 1.5 ساعة لكل 10,000 جندي)
  /// - العملات: عملات لكل وحدة جنود (مثلا 20 عملة لكل 10,000 جندي)
  /// - الموارد: قمح/خشب/حديد/فضة لكل وحدة جنود
  static HealCapacityResult computeHealCapacity({
    required WarType warType,
    required double speedupHoursAvailable,
    required double coinsAvailable,
    required Map<String, double> resourcesMillionsAvailable,
    // معدلات استهلاك اختيارية لكل 10,000 جندي (افتراضية إذا لم تحدد)
    double speedupHoursPer10k = 1.0,
    double coinsPer10k = 10.0,
    Map<String, double>? resourceMillionsPer10k,
    int? woundedArmyTotal,
  }) {
    if (warType == WarType.armyLossOnly) {
      return const HealCapacityResult(
        applicable: false,
        factors: [],
        healableUnits: 0,
      );
    }

    final factors = <HealFactor>[];

    // التسريعات
    if (warType.usesSpeedups) {
      final units = speedupHoursPer10k > 0
          ? ((max(0.0, speedupHoursAvailable) / speedupHoursPer10k) * 10000)
                .floor()
          : 0;
      factors.add(
        HealFactor(
          key: 'speedups',
          label: 'التسريعات',
          units: units,
          available: speedupHoursAvailable,
          unit: 'ساعة',
        ),
      );
    }

    // العملات
    if (warType.usesCoins) {
      final units = coinsPer10k > 0
          ? ((max(0.0, coinsAvailable) / coinsPer10k) * 10000).floor()
          : 0;
      factors.add(
        HealFactor(
          key: 'coins',
          label: 'العملات',
          units: units,
          available: coinsAvailable,
          unit: 'عملة',
        ),
      );
    }

    // الموارد
    if (warType.usesResources) {
      final defaultRates =
          resourceMillionsPer10k ??
          {'wheat': 1.0, 'wood': 1.0, 'iron': 0.5, 'silver': 0.1};

      int minResourceUnits = 1 << 30; // Max int
      String? bottleneckRes;

      for (final entry in defaultRates.entries) {
        final resKey = entry.key;
        final costPer10k = entry.value;
        if (costPer10k <= 0) continue;

        final avail = resourcesMillionsAvailable[resKey] ?? 0.0;
        final units = ((max(0.0, avail) / costPer10k) * 10000).floor();
        if (units < minResourceUnits) {
          minResourceUnits = units;
          bottleneckRes = resKey;
        }
      }

      final finalUnits = minResourceUnits == (1 << 30) ? 0 : minResourceUnits;
      final totalResMillions = resourcesMillionsAvailable.values.fold(
        0.0,
        (a, b) => a + b,
      );

      factors.add(
        HealFactor(
          key: 'resources',
          label: 'الموارد',
          units: finalUnits,
          available: totalResMillions,
          unit: 'مليون',
          bottleneckResource: bottleneckRes,
        ),
      );
    }

    if (factors.isEmpty) {
      return const HealCapacityResult(
        applicable: true,
        factors: [],
        healableUnits: 0,
      );
    }

    // العامل المحدد هو صاحب أقل قدرة على العلاج
    HealFactor limiting = factors.first;
    for (final f in factors) {
      if (f.units < limiting.units) {
        limiting = f;
      }
    }

    final healable = limiting.units;
    final unmet = woundedArmyTotal != null && woundedArmyTotal > healable
        ? woundedArmyTotal - healable
        : 0;

    return HealCapacityResult(
      applicable: true,
      factors: factors,
      limitingFactor: limiting,
      healableUnits: healable,
      unmetUnits: unmet,
    );
  }

  /// 3. حساب ميزانية المشاركة كنسبة تاريخية ثابتة من مخزون البداية
  /// إذا كان المخزون 2000 ساعة والنسبة 50% => الميزانية 1000 ساعة (لا تتغير بتغير المخزون)
  static double calculateParticipationBudget({
    required double initialStock,
    required double participationPercentage,
  }) {
    final validStock = max(0.0, initialStock);
    final validPct = max(0.0, min(100.0, participationPercentage));
    return validStock * (validPct / 100.0);
  }

  /// حساب الاستهلاك التراكمي والفروقات بين الإدخالات عند تتبع رصيد المخزون المتناقص:
  /// مثال: رصيد البداية 2,000 -> 1,700 -> 1,200:
  /// - الإدخال الأول: استهلاك 300 (تراكمي 300)
  /// - الإدخال الثاني: استهلاك 500 (تراكمي 800)
  static Map<String, double> computeBalanceStepConsumption({
    required double baselineStock,
    required double currentStock,
    required double previousStock,
  }) {
    final stepDelta = max(0.0, previousStock - currentStock);
    final cumulativeUsed = max(0.0, baselineStock - currentStock);
    return {
      'step_delta': stepDelta,
      'cumulative_used': cumulativeUsed,
      'remaining_stock': max(0.0, currentStock),
    };
  }

  /// 4. تقييم خطة الاستهلاك التراكمي والفروقات بين الإدخالات
  static PlanComplianceResult computePlanCompliance({
    required double budgetLimit,
    required double cumulativeUsed,
    required double previousUsed,
    double expectedPaceLoss = 0.0,
  }) {
    final validBudget = max(0.0, budgetLimit);
    final validCumulative = max(0.0, cumulativeUsed);
    final validPrev = max(0.0, previousUsed);

    final intervalDelta = max(0.0, validCumulative - validPrev);
    final remainingBudget = max(0.0, validBudget - validCumulative);
    final excess = validCumulative > validBudget
        ? validCumulative - validBudget
        : 0.0;

    final consumedPct = validBudget > 0
        ? (validCumulative / validBudget) * 100.0
        : 0.0;
    final remainingPct = validBudget > 0
        ? (remainingBudget / validBudget) * 100.0
        : 0.0;

    final pace = compareToPlan(
      actualLost: validCumulative.round(),
      expectedLost: expectedPaceLoss.round(),
    );

    return PlanComplianceResult(
      cumulativeUsed: validCumulative,
      intervalDelta: intervalDelta,
      budgetLimit: validBudget,
      remainingBudget: remainingBudget,
      consumedPct: consumedPct,
      remainingPct: remainingPct,
      pace: pace,
      isOverBudget: excess > 0,
      excessAmount: excess,
    );
  }

  /// 5. مقارنة الأداء بالخطة المستهدفة
  static PaceEvaluation compareToPlan({
    required int actualLost,
    required int expectedLost,
  }) {
    if (expectedLost <= 0) {
      return actualLost > 0 ? PaceEvaluation.above : PaceEvaluation.onPlan;
    }

    final ratio = (actualLost / expectedLost) * 100.0;

    if (ratio > 105.0) {
      return PaceEvaluation.above;
    } else if (ratio < 95.0) {
      return PaceEvaluation.below;
    } else {
      return PaceEvaluation.onPlan;
    }
  }

  /// 6. حساب الفروقات (Delta) بين لقطتين زمنيتين متتابعتين
  static Map<String, int> computeSnapshotDelta({
    required WarSnapshot previous,
    required WarSnapshot current,
  }) {
    return {
      'lost_delta': current.armyLost - previous.armyLost,
      'healed_delta': current.armyHealed - previous.armyHealed,
      'added_delta': current.armyAdded - previous.armyAdded,
    };
  }

  /// 7. معالجة الإدخال المفقود (Carry-Forward / Inherited):
  /// إذا لم يدخل اللاعب بيانات جديدة في فترة، نستخدم آخر قيمة صحيحة معروفة
  /// ونميزها بصرياً كموروثة دون تحويلها لصفر.
  /// إذا لم توجد أي قيمة سابقة مطلقاً، نرجع حالة NoData.
  static WarEntry resolveEntryCarryForward({
    required String warId,
    required String intervalId,
    required int intervalNumber,
    required String playerId,
    required WarEntry? currentEntry,
    required WarEntry? previousValidEntry,
  }) {
    if (currentEntry != null) {
      return currentEntry;
    }

    if (previousValidEntry != null) {
      return WarEntry(
        id: 'inherited_${playerId}_int_$intervalNumber',
        warId: warId,
        intervalId: intervalId,
        playerId: playerId,
        intervalNumber: intervalNumber,
        recordedAt: DateTime.now(),
        entrySource: EntrySource.inherited,
        armyLost: previousValidEntry.armyLost,
        armyHealed: previousValidEntry.armyHealed,
        armyAdded: previousValidEntry.armyAdded,
        speedupsUsed: previousValidEntry.speedupsUsed,
        coinsUsed: previousValidEntry.coinsUsed,
        resourcesUsed: previousValidEntry.resourcesUsed,
      );
    }

    return WarEntry(
      id: 'nodata_${playerId}_int_$intervalNumber',
      warId: warId,
      intervalId: intervalId,
      playerId: playerId,
      intervalNumber: intervalNumber,
      recordedAt: DateTime.now(),
      entrySource: EntrySource.noData,
      armyLost: 0,
      armyHealed: 0,
      armyAdded: 0,
      speedupsUsed: 0.0,
      coinsUsed: 0.0,
      resourcesUsed: 0.0,
    );
  }

  /// 8. تنسيق الثواني إلى نسق العد التنازلي HH:MM:SS أو MM:SS
  static String formatSecondsToCountdown(int seconds) {
    if (seconds <= 0) return '00:00';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// 9. حساب تخصيص المخزون للحرب والفصل بين الكلي والمخصص والاستهلاك (REQ §9.1)
  static WarInventoryAllocation computeDetailedInventoryAllocation({
    required double totalStock,
    required double allocationPercentage,
    required double inWarConsumption,
    double externalChanges = 0.0,
  }) {
    final validTotal = max(0.0, totalStock);
    final validPct = max(0.0, min(100.0, allocationPercentage));
    final baselineAllocated = validTotal * (validPct / 100.0);
    final validConsumption = max(0.0, inWarConsumption);
    final remainingAllocated = max(0.0, baselineAllocated - validConsumption);
    final isExceeded = validConsumption > baselineAllocated;
    final excessAmount = isExceeded
        ? (validConsumption - baselineAllocated)
        : 0.0;

    return WarInventoryAllocation(
      totalStock: validTotal,
      allocationPercentage: validPct,
      baselineAllocated: baselineAllocated,
      inWarConsumption: validConsumption,
      externalChanges: externalChanges,
      remainingAllocated: remainingAllocated,
      isExceeded: isExceeded,
      excessAmount: excessAmount,
    );
  }

  /// 10. حساب الاستهلاك التراكمي واستهلاك الفترة دون تكرار (REQ §9.2)
  static Map<String, double> computeCumulativeAndIntervalConsumption({
    required double previousCumulative,
    required double currentCumulative,
  }) {
    final prev = max(0.0, previousCumulative);
    final curr = max(0.0, currentCumulative);
    final intervalDelta = max(0.0, curr - prev);
    return {
      'previous_cumulative': prev,
      'interval_delta': intervalDelta,
      'current_cumulative': curr,
    };
  }

  /// 11. تقدير وتيرة الاستهلاك بموثوقية وحذر (REQ §9.3)
  static ConsumptionPaceEstimation estimateConsumptionPace({
    required double elapsedHours,
    required double totalDurationHours,
    required double actualConsumed,
    required double budgetLimit,
  }) {
    if (elapsedHours < 0.25 || actualConsumed <= 0) {
      return const ConsumptionPaceEstimation(
        expectedPacePerHour: 0.0,
        actualPacePerHour: 0.0,
        estimatedTotalAtEnd: 0.0,
        hasReliableData: false,
        statusMessage: 'البيانات غير كافية لحساب وتيرة الاستهلاك الموثوقة.',
      );
    }

    final validDuration = max(0.1, totalDurationHours);
    final expectedPacePerHour = budgetLimit > 0
        ? (budgetLimit / validDuration)
        : 0.0;
    final actualPacePerHour = actualConsumed / elapsedHours;
    final estimatedTotalAtEnd = actualPacePerHour * validDuration;

    return ConsumptionPaceEstimation(
      expectedPacePerHour: expectedPacePerHour,
      actualPacePerHour: actualPacePerHour,
      estimatedTotalAtEnd: estimatedTotalAtEnd,
      hasReliableData: true,
      statusMessage: actualPacePerHour > expectedPacePerHour * 1.05
          ? 'وتيرة الاستهلاك أعلى من المعدل المستهدف'
          : actualPacePerHour < expectedPacePerHour * 0.95
          ? 'وتيرة الاستهلاك أقل من المعدل المخطط'
          : 'وتيرة الاستهلاك متوافقة مع الخطة',
    );
  }

  /// تنسيق مختصر للتوقيت (الساعة والدقيقة)
  static String formatDateShort(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  /// تنسيق الأعداد الكبيرة (بالآلاف والملايين)
  static String formatLargeNumber(num value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return value.toString();
  }

  /// تقييم الاستهلاك وفق الأساليب الثلاثة المعتمدة دون اختراع معادلة للنمط المختلط:
  /// 1. التراكمي من بداية الحرب (`cumulativeFromStart`)
  /// 2. بين آخر إدخالين (`betweenLastTwoEntries`)
  /// 3. النمط المختلط/الاحتياطي (`hybridOrFallback` - معلق لحين اعتماد القاعدة)
  ///
  /// يميّز بين: استهلاك فعلي، إضافة جديدة، تغير في المخزون، بيانات غير مدخلة (null)، وصفر فعلي (0).
  /// لا يعتبر الفرق بين Snapshotين استهلاكاً خالصاً ما لم تتوفر معلومات الإضافات والحركات.
  static WarConsumptionEvaluationResult evaluateConsumptionMode({
    required WarConsumptionMode mode,
    required double? baselineStock,
    required double? previousStock,
    required double? currentStock,
    double? explicitAddedDuringWindow,
    bool hasAdditionMovementInfo = false,
  }) {
    if (mode == WarConsumptionMode.hybridOrFallback) {
      return const WarConsumptionEvaluationResult(
        mode: WarConsumptionMode.hybridOrFallback,
        classification: WarConsumptionClassification.unentered,
        actualConsumption: null,
        newAddition: null,
        stockChange: null,
        isPureConsumptionKnown: false,
        isPendingProductDecision: true,
        statusMessage:
            'النمط المختلط أو الاحتياطي معلق لحين اعتماد معادلته في سجل القرارات.',
      );
    }

    final referenceStock = mode == WarConsumptionMode.cumulativeFromStart
        ? baselineStock
        : previousStock;

    if (referenceStock == null || currentStock == null) {
      return WarConsumptionEvaluationResult(
        mode: mode,
        classification: WarConsumptionClassification.unentered,
        actualConsumption: null,
        newAddition: explicitAddedDuringWindow,
        stockChange: null,
        isPureConsumptionKnown: false,
        isPendingProductDecision: false,
        statusMessage: 'بيانات غير مدخلة — لا تُحتسب صفراً.',
      );
    }

    final rawChange = currentStock - referenceStock;
    final added = explicitAddedDuringWindow ?? 0.0;

    if (rawChange > 0 && !hasAdditionMovementInfo) {
      return WarConsumptionEvaluationResult(
        mode: mode,
        classification: WarConsumptionClassification.newAddition,
        actualConsumption: null,
        newAddition: rawChange,
        stockChange: rawChange,
        isPureConsumptionKnown: false,
        isPendingProductDecision: false,
        statusMessage: 'زيادة في المخزون (إضافة جديدة دون بيانات استهلاك خالصة).',
      );
    }

    if (!hasAdditionMovementInfo) {
      // الفرق بين Snapshotين بدون معلومات الإضافات والحركات يُسجل كتغير مخزون فقط
      return WarConsumptionEvaluationResult(
        mode: mode,
        classification: rawChange == 0
            ? WarConsumptionClassification.actualZero
            : WarConsumptionClassification.stockChange,
        actualConsumption: null,
        newAddition: null,
        stockChange: rawChange,
        isPureConsumptionKnown: false,
        isPendingProductDecision: false,
        statusMessage:
            'تغير في المخزون فقط؛ لا يُعامل كاستهلاك خالص لعدم توفر سجل الإضافات والحركات.',
      );
    }

    // عند توفر معلومات الإضافات والحركات: الاستهلاك الفعلي = reference + added - current
    final netConsumed = max(0.0, referenceStock + added - currentStock);
    final classification = netConsumed == 0.0
        ? (added > 0
            ? WarConsumptionClassification.newAddition
            : WarConsumptionClassification.actualZero)
        : WarConsumptionClassification.actualConsumption;

    return WarConsumptionEvaluationResult(
      mode: mode,
      classification: classification,
      actualConsumption: netConsumed,
      newAddition: added,
      stockChange: rawChange,
      isPureConsumptionKnown: true,
      isPendingProductDecision: false,
      statusMessage: netConsumed == 0.0
          ? 'صفر فعلي في الاستهلاك.'
          : 'استهلاك فعلي محسوب مع احتساب الإضافات والحركات.',
    );
  }
}

enum WarConsumptionMode {
  cumulativeFromStart,
  betweenLastTwoEntries,
  hybridOrFallback,
}

enum WarConsumptionClassification {
  actualConsumption,
  newAddition,
  stockChange,
  unentered,
  actualZero,
}

class WarConsumptionEvaluationResult {
  final WarConsumptionMode mode;
  final WarConsumptionClassification classification;
  final double? actualConsumption;
  final double? newAddition;
  final double? stockChange;
  final bool isPureConsumptionKnown;
  final bool isPendingProductDecision;
  final String statusMessage;

  const WarConsumptionEvaluationResult({
    required this.mode,
    required this.classification,
    required this.actualConsumption,
    required this.newAddition,
    required this.stockChange,
    required this.isPureConsumptionKnown,
    required this.isPendingProductDecision,
    required this.statusMessage,
  });
}
