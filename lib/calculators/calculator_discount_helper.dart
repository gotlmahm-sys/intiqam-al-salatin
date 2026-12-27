/// نتيجة حساب التكلفة بعد معالجة التخفيض دون خصم مزدوج
class DiscountEvaluationResult {
  final double? baseCost;
  final double? finalCost;
  final bool isBaseEstimated;
  final bool requiresBaseCostInput;
  final String? warningMessage;

  const DiscountEvaluationResult({
    this.baseCost,
    this.finalCost,
    this.isBaseEstimated = false,
    this.requiresBaseCostInput = false,
    this.warningMessage,
  });
}

/// محرك موحد لحساب تخفيضات الموارد في التدريب والعلاج (لا يطبق على الوقت أو القوة أو العملات الخاصة)
class CalculatorDiscountHelper {
  CalculatorDiscountHelper._();

  /// حساب التكلفة الجديدة عند تغيير نسبة التخفيض دون تطبيق التخفيض مرتين
  /// - [savedCost]: التكلفة المحفوظة في المعدل
  /// - [savedDiscountPct]: نسبة التخفيض عند الحفظ (0..100، أو null إذا كانت مجهولة)
  /// - [isCostAfterDiscount]: هل التكلفة المحفوظة مخفضة مسبقاً أم أصلية قبل التخفيض
  /// - [targetDiscountPct]: نسبة التخفيض المطلوب الحساب بها (0..100)
  static DiscountEvaluationResult evaluateResourceCost({
    required double savedCost,
    required double? savedDiscountPct,
    required bool isCostAfterDiscount,
    required double targetDiscountPct,
  }) {
    if (savedCost < 0) {
      return const DiscountEvaluationResult(
        requiresBaseCostInput: true,
        warningMessage: 'التكلفة المحفوظة غير صالحة.',
      );
    }

    final clampedTarget = (targetDiscountPct.clamp(0.0, 100.0)) / 100.0;

    // 1. إذا كانت التكلفة المحفوظة أصلية قبل التخفيض
    if (!isCostAfterDiscount) {
      final finalCost = savedCost * (1.0 - clampedTarget);
      return DiscountEvaluationResult(
        baseCost: savedCost,
        finalCost: finalCost,
        isBaseEstimated: false,
      );
    }

    // 2. إذا كانت التكلفة المحفوظة بعد التخفيض ونسبة التخفيض الأصلية مطابقة للنسبة المطلوبة -> لا نطبق خصماً ثانياً
    if (savedDiscountPct != null &&
        (savedDiscountPct - targetDiscountPct).abs() < 1e-6) {
      final d = savedDiscountPct.clamp(0.0, 100.0) / 100.0;
      final inferredBase = d < 1.0 ? (savedCost / (1.0 - d)) : null;
      return DiscountEvaluationResult(
        baseCost: inferredBase,
        finalCost: savedCost,
        isBaseEstimated: d > 0 && d < 1.0,
      );
    }

    // 3. إذا كانت نسبة التخفيض الأصلية مجهولة أو 100% -> لا نخترع أساساً حسابياً
    if (savedDiscountPct == null || savedDiscountPct >= 100.0) {
      return const DiscountEvaluationResult(
        requiresBaseCostInput: true,
        warningMessage: 'لا يمكن استنتاج التكلفة الأصلية لأن التخفيض الأصلي مجهول أو 100%؛ يرجى إدخال التكلفة الأساسية.',
      );
    }

    final savedDec = (savedDiscountPct.clamp(0.0, 99.9999)) / 100.0;
    final inferredBase = savedCost / (1.0 - savedDec);
    final newCost = inferredBase * (1.0 - clampedTarget);

    return DiscountEvaluationResult(
      baseCost: inferredBase,
      finalCost: newCost,
      isBaseEstimated: savedDec > 0,
      warningMessage: savedDec > 0
          ? 'تم استنتاج التكلفة الأساسية من القيمة المخفضة، وقد يكون الاستنتاج تقديرياً بسبب تقريب اللعبة.'
          : null,
    );
  }
}

/// صف مدخل لعملية تدريب أو علاج متعددة المعدلات
class MultiRateAllocationInput {
  final String rateId;
  final String label;
  final int? explicitTroopCount;
  final double? budgetPercentage; // 0..100
  final double secondsPerTroop;
  final double powerPerTroop;
  final Map<String, double> resourceCostPerTroop;

  const MultiRateAllocationInput({
    required this.rateId,
    required this.label,
    this.explicitTroopCount,
    this.budgetPercentage,
    required this.secondsPerTroop,
    this.powerPerTroop = 0,
    required this.resourceCostPerTroop,
  });
}

/// نتيجة صف واحد داخل العملية متعددة المعدلات
class MultiRateAllocationRowResult {
  final String rateId;
  final String label;
  final int troopCount;
  final double totalSeconds;
  final double totalPowerGained;
  final Map<String, double> resourcesUsed;

  const MultiRateAllocationRowResult({
    required this.rateId,
    required this.label,
    required this.troopCount,
    required this.totalSeconds,
    required this.totalPowerGained,
    required this.resourcesUsed,
  });
}

/// نتيجة العملية متعددة المعدلات بمخزون مشترك واحد (منع الاستخدام المزدوج)
class MultiRateBatchResult {
  final bool isValid;
  final String? errorMessage;
  final List<MultiRateAllocationRowResult> rows;
  final int totalTroops;
  final double totalSeconds;
  final double totalPowerGained;
  final Map<String, double> totalResourcesUsed;
  final Map<String, double> remainingResources;
  final double remainingSpeedupSeconds;
  final double unallocatedPercentage;

  const MultiRateBatchResult({
    required this.isValid,
    this.errorMessage,
    required this.rows,
    required this.totalTroops,
    required this.totalSeconds,
    required this.totalPowerGained,
    required this.totalResourcesUsed,
    required this.remainingResources,
    required this.remainingSpeedupSeconds,
    this.unallocatedPercentage = 0,
  });
}

/// محرك تعدد المعدلات بمخزون مشترك (Shared Budget Pool) للتدريب والعلاج
class MultiRatePoolEngine {
  MultiRatePoolEngine._();

  /// حساب تكلفة ونتيجة عدة معدلات بأعداد جنود مستقلة، مع تتبع الموارد والتسريعات المتبقية من مخزون مشترك
  static MultiRateBatchResult calculateByExplicitCounts({
    required List<MultiRateAllocationInput> items,
    Map<String, double> availableResources = const {},
    double availableSpeedupSeconds = 0,
  }) {
    final remRes = Map<String, double>.from(availableResources);
    var remSec = availableSpeedupSeconds;
    final usedTotal = <String, double>{};
    final rows = <MultiRateAllocationRowResult>[];
    var totalTroops = 0;
    var totalSec = 0.0;
    var totalPow = 0.0;

    for (final item in items) {
      final count = (item.explicitTroopCount ?? 0).clamp(0, 1 << 30);
      final sec = count * item.secondsPerTroop;
      final pow = count * item.powerPerTroop;
      final rowRes = <String, double>{};

      item.resourceCostPerTroop.forEach((k, perTroop) {
        if (perTroop <= 0) return;
        final cost = perTroop * count;
        rowRes[k] = cost;
        usedTotal[k] = (usedTotal[k] ?? 0.0) + cost;
        if (remRes.containsKey(k)) {
          remRes[k] = remRes[k]! - cost;
        }
      });

      remSec -= sec;
      totalTroops += count;
      totalSec += sec;
      totalPow += pow;

      rows.add(
        MultiRateAllocationRowResult(
          rateId: item.rateId,
          label: item.label,
          troopCount: count,
          totalSeconds: sec,
          totalPowerGained: pow,
          resourcesUsed: rowRes,
        ),
      );
    }

    return MultiRateBatchResult(
      isValid: true,
      rows: rows,
      totalTroops: totalTroops,
      totalSeconds: totalSec,
      totalPowerGained: totalPow,
      totalResourcesUsed: usedTotal,
      remainingResources: remRes,
      remainingSpeedupSeconds: remSec,
    );
  }

  /// توزيع ميزانية الموارد والتسريعات المتاحة بالنسب المئوية (<= 100%) على عدة معدلات دون استخدام مزدوج
  static MultiRateBatchResult allocateBudgetByPercentages({
    required List<MultiRateAllocationInput> items,
    required Map<String, double> availableResources,
    required double availableSpeedupSeconds,
  }) {
    final pctSum = items.fold<double>(
      0.0,
      (sum, item) => sum + (item.budgetPercentage ?? 0.0),
    );
    if (pctSum > 100.0 + 1e-6) {
      return const MultiRateBatchResult(
        isValid: false,
        errorMessage: 'مجموع نسب التوزيع يتجاوز 100%.',
        rows: [],
        totalTroops: 0,
        totalSeconds: 0,
        totalPowerGained: 0,
        totalResourcesUsed: {},
        remainingResources: {},
        remainingSpeedupSeconds: 0,
      );
    }

    final remRes = Map<String, double>.from(availableResources);
    var remSec = availableSpeedupSeconds;
    final usedTotal = <String, double>{};
    final rows = <MultiRateAllocationRowResult>[];
    var totalTroops = 0;
    var totalSec = 0.0;
    var totalPow = 0.0;

    for (final item in items) {
      final pct = (item.budgetPercentage ?? 0.0).clamp(0.0, 100.0) / 100.0;
      if (pct <= 0) {
        rows.add(
          MultiRateAllocationRowResult(
            rateId: item.rateId,
            label: item.label,
            troopCount: 0,
            totalSeconds: 0,
            totalPowerGained: 0,
            resourcesUsed: const {},
          ),
        );
        continue;
      }

      // الحصة المخصصة من التسريعات والموارد لا تتجاوز المتاح الفعلي في الوعاء المشترك
      final sliceSec = (availableSpeedupSeconds * pct).clamp(0.0, remSec);
      int? limit = item.secondsPerTroop > 0
          ? (sliceSec / item.secondsPerTroop).floor()
          : null;

      item.resourceCostPerTroop.forEach((k, perTroop) {
        if (perTroop <= 0) return;
        final availPool = remRes[k] ?? 0.0;
        final sliceRes = ((availableResources[k] ?? 0.0) * pct).clamp(
          0.0,
          availPool,
        );
        final byRes = (sliceRes / perTroop).floor();
        if (limit == null || byRes < limit!) limit = byRes;
      });

      final maxTroops = limit ?? 0;
      final sec = maxTroops * item.secondsPerTroop;
      final pow = maxTroops * item.powerPerTroop;
      final rowRes = <String, double>{};
      item.resourceCostPerTroop.forEach((k, perTroop) {
        if (perTroop <= 0) return;
        final cost = perTroop * maxTroops;
        rowRes[k] = cost;
        usedTotal[k] = (usedTotal[k] ?? 0.0) + cost;
        remRes[k] = ((remRes[k] ?? 0.0) - cost).clamp(0.0, double.infinity);
      });
      remSec = (remSec - sec).clamp(0.0, double.infinity);

      totalTroops += maxTroops;
      totalSec += sec;
      totalPow += pow;
      rows.add(
        MultiRateAllocationRowResult(
          rateId: item.rateId,
          label: item.label,
          troopCount: maxTroops,
          totalSeconds: sec,
          totalPowerGained: pow,
          resourcesUsed: rowRes,
        ),
      );
    }

    return MultiRateBatchResult(
      isValid: true,
      rows: rows,
      totalTroops: totalTroops,
      totalSeconds: totalSec,
      totalPowerGained: totalPow,
      totalResourcesUsed: usedTotal,
      remainingResources: remRes,
      remainingSpeedupSeconds: remSec,
      unallocatedPercentage: (100.0 - pctSum).clamp(0.0, 100.0),
    );
  }
}
