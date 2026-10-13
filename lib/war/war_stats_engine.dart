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
          ? ((max(0.0, speedupHoursAvailable) / speedupHoursPer10k) * 10000).floor()
          : 0;
      factors.add(HealFactor(
        key: 'speedups',
        label: 'التسريعات',
        units: units,
        available: speedupHoursAvailable,
        unit: 'ساعة',
      ));
    }

    // العملات
    if (warType.usesCoins) {
      final units = coinsPer10k > 0
          ? ((max(0.0, coinsAvailable) / coinsPer10k) * 10000).floor()
          : 0;
      factors.add(HealFactor(
        key: 'coins',
        label: 'العملات',
        units: units,
        available: coinsAvailable,
        unit: 'عملة',
      ));
    }

    // الموارد
    if (warType.usesResources) {
      final defaultRates = resourceMillionsPer10k ?? {
        'wheat': 1.0,
        'wood': 1.0,
        'iron': 0.5,
        'silver': 0.1,
      };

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
      final totalResMillions = resourcesMillionsAvailable.values.fold(0.0, (a, b) => a + b);

      factors.add(HealFactor(
        key: 'resources',
        label: 'الموارد',
        units: finalUnits,
        available: totalResMillions,
        unit: 'مليون',
        bottleneckResource: bottleneckRes,
      ));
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
    final excess = validCumulative > validBudget ? validCumulative - validBudget : 0.0;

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
}
