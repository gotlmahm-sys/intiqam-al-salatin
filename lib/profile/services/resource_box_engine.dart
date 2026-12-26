import 'dart:math' as math;

import '../models/resource_boxes_and_speedups.dart';

/// خيار تحويل لصندوق اختياري واحد (يعطي خياراً واحداً فقط)
class BoxConversionOption {
  final String resourceKey;
  final double amountPerBox;

  const BoxConversionOption({
    required this.resourceKey,
    required this.amountPerBox,
  });
}

/// تعريف فئة صندوق قابلة للتوسع (يدعم الآمن وغير الآمن وخيارات التحويل المتعددة)
class BoxCategorySpec {
  final String id;
  final String labelArabic;
  final bool isSafe;
  final List<BoxConversionOption> options;
  final bool isEnabled;

  const BoxCategorySpec({
    required this.id,
    required this.labelArabic,
    required this.isSafe,
    required this.options,
    this.isEnabled = true,
  });

  double? amountForResource(String resourceKey) {
    for (final opt in options) {
      if (opt.resourceKey == resourceKey) return opt.amountPerBox;
    }
    return null;
  }
}

/// الفئة المؤكدة من اللعبة لصندوق اختياري واحد: 1.5M قمح أو 1.5M خشب أو 250K حديد أو 62.5K فضة
const BoxCategorySpec kConfirmedCoreOptionalBoxSpec = BoxCategorySpec(
  id: 'core_optional_1500k',
  labelArabic: 'صندوق موارد اختياري (1.5 مليون قمح)',
  isSafe: false,
  options: [
    BoxConversionOption(resourceKey: 'wheat', amountPerBox: 1500000),
    BoxConversionOption(resourceKey: 'wood', amountPerBox: 1500000),
    BoxConversionOption(resourceKey: 'iron', amountPerBox: 250000),
    BoxConversionOption(resourceKey: 'silver', amountPerBox: 62500),
  ],
);

/// عنصر صندوق متاح داخل المخزون المشترك أثناء الحساب
class AvailableBoxPoolItem {
  final String categoryId;
  final String labelArabic;
  final bool isSafe;
  final int availableCount;
  final List<BoxConversionOption> options;

  const AvailableBoxPoolItem({
    required this.categoryId,
    required this.labelArabic,
    required this.isSafe,
    required this.availableCount,
    required this.options,
  });

  double amountFor(String resourceKey) {
    for (final o in options) {
      if (o.resourceKey == resourceKey) return o.amountPerBox;
    }
    return 0;
  }
}

/// خطة فك صندوق مقترحة لمورد محدد
class BoxOpenRecommendation {
  final String categoryId;
  final String labelArabic;
  final bool isSafe;
  final String targetResource;
  final int boxesOpened;
  final double producedAmount;

  const BoxOpenRecommendation({
    required this.categoryId,
    required this.labelArabic,
    required this.isSafe,
    required this.targetResource,
    required this.boxesOpened,
    required this.producedAmount,
  });
}

/// نتيجة تغطية العجز أو توزيع الصناديق
class BoxCoverageResult {
  final List<BoxOpenRecommendation> recommendations;
  final Map<String, double> initialDeficits;
  final Map<String, double> producedByResource;
  final Map<String, double> remainingDeficits;
  final Map<String, double> surplusByResource;
  final Map<String, int> remainingBoxesByCategory;
  final bool isFullyCovered;
  final String algorithmNote;

  const BoxCoverageResult({
    required this.recommendations,
    required this.initialDeficits,
    required this.producedByResource,
    required this.remainingDeficits,
    required this.surplusByResource,
    required this.remainingBoxesByCategory,
    required this.isFullyCovered,
    required this.algorithmNote,
  });
}

/// نتيجة التوزيع بالنسب على الصناديق الصحيحة
class BoxPercentageAllocationResult {
  final bool isValid;
  final String? errorMessage;
  final Map<String, int> allocatedBoxesByResource;
  final Map<String, double> allocatedAmountsByResource;
  final double totalPercentageUsed;
  final double unallocatedPercentage;
  final int remainingBoxes;
  final String basisDescription;

  const BoxPercentageAllocationResult({
    required this.isValid,
    this.errorMessage,
    required this.allocatedBoxesByResource,
    required this.allocatedAmountsByResource,
    required this.totalPercentageUsed,
    required this.unallocatedPercentage,
    required this.remainingBoxes,
    required this.basisDescription,
  });
}

/// محرك حساب وتوزيع وتغطية عجز صناديق الموارد (Pure Dart — بدون تعديل المخزون الحقيقي)
class ResourceBoxEngine {
  ResourceBoxEngine._();

  /// بناء مخزون الصناديق القابلة للتحويل من `DetailedResourceBoxes`
  /// (يدعم استبعاد فئات محددة من عملية معينة دون حذفها، والإبقاء على الفئات المخفية بصرياً ضمن الحساب)
  static List<AvailableBoxPoolItem> buildPoolFromDetailedBoxes(
    DetailedResourceBoxes boxes, {
    Set<String> excludedCategoryKeys = const {},
  }) {
    final pool = <AvailableBoxPoolItem>[];

    void addFromMap(Map<String, Map<int, int>> src, bool isSafe) {
      src.forEach((resKey, tierMap) {
        final factor = ResourceConversionRates.getFactor(resKey);
        if (factor <= 0) return; // لا يدمج الذهب أو البلور أو النيزك دون قاعدة مؤكدة
        tierMap.forEach((size, count) {
          if (count <= 0 || size <= 0) return;
          final catKey = '${isSafe ? "safe" : "unsafe"}_${resKey}_$size';
          if (excludedCategoryKeys.contains(catKey)) return;
          final wheatEq = size * factor;
          pool.add(
            AvailableBoxPoolItem(
              categoryId: catKey,
              labelArabic: '${isSafe ? "آمن" : "غير آمن"} ($size)',
              isSafe: isSafe,
              availableCount: count,
              options: [
                BoxConversionOption(
                  resourceKey: 'wheat',
                  amountPerBox: wheatEq,
                ),
                BoxConversionOption(
                  resourceKey: 'wood',
                  amountPerBox: wheatEq,
                ),
                BoxConversionOption(
                  resourceKey: 'iron',
                  amountPerBox: wheatEq / ResourceConversionRates.ironToWheat,
                ),
                BoxConversionOption(
                  resourceKey: 'silver',
                  amountPerBox: wheatEq / ResourceConversionRates.silverToWheat,
                ),
              ],
            ),
          );
        });
      });
    }

    addFromMap(boxes.safeBoxes, true);
    addFromMap(boxes.unsafeBoxes, false);
    return pool;
  }

  /// التوزيع بالنسب على عدد صناديق متجانسة باستخدام Largest Remainder (وحدات صحيحة لا تتجزأ)
  static BoxPercentageAllocationResult allocateHomogeneousByPercentage({
    required int totalBoxes,
    required BoxCategorySpec category,
    required Map<String, double> percentages,
  }) {
    final sum = percentages.values.fold<double>(0, (a, b) => a + b);
    if (sum > 100.0 + 1e-6) {
      return const BoxPercentageAllocationResult(
        isValid: false,
        errorMessage: 'مجموع النسب المئوية يتجاوز 100%.',
        allocatedBoxesByResource: {},
        allocatedAmountsByResource: {},
        totalPercentageUsed: 0,
        unallocatedPercentage: 100,
        remainingBoxes: 0,
        basisDescription: 'توزيع عدد الصناديق (مرفوض لتجاوز 100%)',
      );
    }

    final targetTotalBoxes = ((totalBoxes * (sum / 100.0))).floor();
    final quotas = <String, double>{};
    final floored = <String, int>{};
    final remainders = <MapEntry<String, double>>[];

    for (final entry in percentages.entries) {
      if (entry.value <= 0) {
        floored[entry.key] = 0;
        continue;
      }
      final exact = totalBoxes * (entry.value / 100.0);
      quotas[entry.key] = exact;
      final base = exact.floor();
      floored[entry.key] = base;
      remainders.add(MapEntry(entry.key, exact - base));
    }

    var used = floored.values.fold<int>(0, (a, b) => a + b);
    remainders.sort((a, b) => b.value.compareTo(a.value));
    var idx = 0;
    while (used < targetTotalBoxes && remainders.isNotEmpty) {
      final k = remainders[idx % remainders.length].key;
      floored[k] = (floored[k] ?? 0) + 1;
      used++;
      idx++;
    }

    final amounts = <String, double>{};
    floored.forEach((res, count) {
      final perBox = category.amountForResource(res) ?? 0.0;
      amounts[res] = count * perBox;
    });

    return BoxPercentageAllocationResult(
      isValid: true,
      allocatedBoxesByResource: floored,
      allocatedAmountsByResource: amounts,
      totalPercentageUsed: sum,
      unallocatedPercentage: math.max(0.0, 100.0 - sum),
      remainingBoxes: math.max(0, totalBoxes - used),
      basisDescription: 'توزيع Largest Remainder على عدد الصناديق الصحيحة',
    );
  }

  /// تغطية عجز عدة موارد من مخزون صناديق مشترك بدون استخدام الصندوق مرتين
  /// - يدعم أولوية غير الآمنة أولاً أو الآمنة أولاً (إعداد قابل للتغيير وليس قاعدة لعبة صلبة)
  /// - يستخدم تحسّباً لحفظ الصناديق الأصغر للفائض الأقل وتجنب حجز صندوق ضخم لعجز صغير عند توفر بديل
  static BoxCoverageResult coverDeficits({
    required Map<String, double> requiredAmounts,
    required Map<String, double> availableDirectAndBag,
    required List<AvailableBoxPoolItem> boxPool,
    bool preferUnsafeFirst = true,
  }) {
    final deficits = <String, double>{};
    requiredAmounts.forEach((res, req) {
      if (req <= 0) return;
      final avail = availableDirectAndBag[res] ?? 0.0;
      final def = math.max(0.0, req - avail);
      if (def > 0) deficits[res] = def;
    });

    final remainingCounts = <String, int>{
      for (final item in boxPool) item.categoryId: item.availableCount,
    };
    final produced = <String, double>{};
    final recommendations = <BoxOpenRecommendation>[];

    // ترتيب الموارد ذات العجز: الأصعب تغطيةً أو ذات معامل التحويل الأعلى أولاً (فضة -> حديد -> خشب -> قمح)
    final orderedResources = deficits.keys.toList()
      ..sort((a, b) {
        final fa = ResourceConversionRates.getFactor(a);
        final fb = ResourceConversionRates.getFactor(b);
        return fb.compareTo(fa);
      });

    for (final res in orderedResources) {
      var need = deficits[res] ?? 0.0;
      if (need <= 0) continue;

      // فرز الصناديق حسب: أولوية الأمان المختارة، ثم ملاءمة الحجم لتقليل الهدر
      final candidates = boxPool
          .where((b) => (remainingCounts[b.categoryId] ?? 0) > 0 && b.amountFor(res) > 0)
          .toList()
        ..sort((a, b) {
          if (a.isSafe != b.isSafe) {
            if (preferUnsafeFirst) return a.isSafe ? 1 : -1;
            return a.isSafe ? -1 : 1;
          }
          final amtA = a.amountFor(res);
          final amtB = b.amountFor(res);
          // تفضيل الصندوق الذي يغطي الحاجة بأقل فائض أولاً، ثم الأكبر لتقليل عدد الفتحات
          final fitsA = amtA <= need;
          final fitsB = amtB <= need;
          if (fitsA != fitsB) return fitsA ? -1 : 1;
          return amtB.compareTo(amtA);
        });

      for (final box in candidates) {
        if (need <= 0) break;
        final availCount = remainingCounts[box.categoryId] ?? 0;
        if (availCount <= 0) continue;
        final perBox = box.amountFor(res);
        if (perBox <= 0) continue;

        final exactNeeded = (need / perBox).floor();
        var take = math.min(availCount, exactNeeded);
        if (take == 0 && need > 0) {
          // نتحقق إن كان هناك صندوق أصغر من نفس الأولوية يكفي لتغطية المتبقي بهدر أقل
          final hasSmaller = candidates.any(
            (other) =>
                other.categoryId != box.categoryId &&
                (remainingCounts[other.categoryId] ?? 0) > 0 &&
                other.amountFor(res) >= need &&
                other.amountFor(res) < perBox &&
                other.isSafe == box.isSafe,
          );
          if (!hasSmaller) {
            take = 1;
          }
        }

        if (take > 0) {
          remainingCounts[box.categoryId] = availCount - take;
          final gained = take * perBox;
          produced[res] = (produced[res] ?? 0.0) + gained;
          need = math.max(0.0, need - gained);
          recommendations.add(
            BoxOpenRecommendation(
              categoryId: box.categoryId,
              labelArabic: box.labelArabic,
              isSafe: box.isSafe,
              targetResource: res,
              boxesOpened: take,
              producedAmount: gained,
            ),
          );
        }
      }
    }

    final remainingDeficits = <String, double>{};
    final surplus = <String, double>{};
    deficits.forEach((res, def) {
      final prod = produced[res] ?? 0.0;
      if (prod >= def) {
        remainingDeficits[res] = 0.0;
        if (prod > def) surplus[res] = prod - def;
      } else {
        remainingDeficits[res] = def - prod;
      }
    });

    final fullyCovered = remainingDeficits.values.every((v) => v <= 1e-6);

    return BoxCoverageResult(
      recommendations: recommendations,
      initialDeficits: deficits,
      producedByResource: produced,
      remainingDeficits: remainingDeficits,
      surplusByResource: surplus,
      remainingBoxesByCategory: remainingCounts,
      isFullyCovered: fullyCovered,
      algorithmNote:
          'خوارزمية تقريبية بمخزون مشترك (تفضل تقليل الهدر مع أولوية الأمان المختارة، وليست بحثاً شاملاً لجميع التباديل).',
    );
  }

  /// حساب أقصى عدد جنود يمكن تدريبه باستخدام الموارد المباشرة + الصناديق الاختيارية عبر Binary Search
  static int maxTroopsWithBoxCoverage({
    required Map<String, double> costPerTroop,
    required Map<String, double> availableDirectAndBag,
    required List<AvailableBoxPoolItem> boxPool,
    bool preferUnsafeFirst = true,
    int maxUpperBound = 100000000,
  }) {
    if (costPerTroop.values.every((v) => v <= 0)) return 0;

    var low = 0;
    var high = maxUpperBound;
    var best = 0;

    while (low <= high) {
      final mid = low + ((high - low) ~/ 2);
      final req = <String, double>{};
      costPerTroop.forEach((k, perTroop) {
        if (perTroop > 0) req[k] = perTroop * mid;
      });
      final cov = coverDeficits(
        requiredAmounts: req,
        availableDirectAndBag: availableDirectAndBag,
        boxPool: boxPool,
        preferUnsafeFirst: preferUnsafeFirst,
      );
      if (cov.isFullyCovered) {
        best = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return best;
  }

  /// تغطية عجز مواد التطوير من صناديق التطوير الاختيارية (Choice Boxes)
  /// - كل صندوق يمنح بديلاً واحداً فقط من البدائل المعرفة من Owner (لا تُمنح البدائل معاً)
  /// - لا تُفرض نسب الموارد على صناديق التطوير، ولا تُعدّل الحقيبة تلقائياً
  static BoxCoverageResult coverEvolutionMaterialDeficits({
    required Map<String, double> requiredMaterials,
    required Map<String, double> availableMaterials,
    required List<AvailableBoxPoolItem> evolutionChoiceBoxPool,
  }) {
    final deficits = <String, double>{};
    requiredMaterials.forEach((mat, req) {
      if (req <= 0) return;
      final avail = availableMaterials[mat] ?? 0.0;
      final def = math.max(0.0, req - avail);
      if (def > 0) deficits[mat] = def;
    });

    final remainingCounts = <String, int>{
      for (final item in evolutionChoiceBoxPool)
        item.categoryId: item.availableCount,
    };
    final produced = <String, double>{};
    final recommendations = <BoxOpenRecommendation>[];

    for (final entry in deficits.entries) {
      var need = entry.value;
      final mat = entry.key;
      final candidates = evolutionChoiceBoxPool
          .where((b) => (remainingCounts[b.categoryId] ?? 0) > 0 && b.amountFor(mat) > 0)
          .toList()
        ..sort((a, b) => b.amountFor(mat).compareTo(a.amountFor(mat)));

      for (final box in candidates) {
        if (need <= 0) break;
        final avail = remainingCounts[box.categoryId] ?? 0;
        if (avail <= 0) continue;
        final perBox = box.amountFor(mat);
        final take = math.min(avail, (need / perBox).ceil());
        if (take > 0) {
          remainingCounts[box.categoryId] = avail - take;
          final gained = take * perBox;
          produced[mat] = (produced[mat] ?? 0.0) + gained;
          need = math.max(0.0, need - gained);
          recommendations.add(
            BoxOpenRecommendation(
              categoryId: box.categoryId,
              labelArabic: box.labelArabic,
              isSafe: box.isSafe,
              targetResource: mat,
              boxesOpened: take,
              producedAmount: gained,
            ),
          );
        }
      }
    }

    final remainingDeficits = <String, double>{};
    final surplus = <String, double>{};
    deficits.forEach((mat, def) {
      final prod = produced[mat] ?? 0.0;
      if (prod >= def) {
        remainingDeficits[mat] = 0.0;
        if (prod > def) surplus[mat] = prod - def;
      } else {
        remainingDeficits[mat] = def - prod;
      }
    });

    return BoxCoverageResult(
      recommendations: recommendations,
      initialDeficits: deficits,
      producedByResource: produced,
      remainingDeficits: remainingDeficits,
      surplusByResource: surplus,
      remainingBoxesByCategory: remainingCounts,
      isFullyCovered: remainingDeficits.values.every((v) => v <= 1e-6),
      algorithmNote: 'تغطية مواد التطوير من صناديق الاختيار (بديل واحد لكل صندوق دون خصم تلقائي).',
    );
  }
}
