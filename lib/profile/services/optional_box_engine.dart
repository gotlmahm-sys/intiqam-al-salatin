/// محرك حاسبة الصناديق الاختيارية العام (Pure Dart — محاكاة لحظية في الفرونت إند فقط)
///
/// - لا يخصم من الرصيد المحفوظ ولا يتصل بالخادم.
/// - يقبل إضافة تعريفات صناديق جديدة دون أي تعديل في منطق المحرك.
/// - يمنع استخدام نفس الصندوق مرتين، ويمنع فتح جزء من صندوق (أعداد صحيحة فقط).
library;

/// تعريف ناتج متاح داخل نظام الصناديق الاختيارية
class OptionalBoxOutputDef {
  final String id;
  final String name;

  const OptionalBoxOutputDef({
    required this.id,
    required this.name,
  });
}

/// تعريف صندوق اختياري واحد (قابل للإضافة والتوسعة دون تعديل المحرك)
class OptionalBoxDefinition {
  final String id;
  final String name;
  final String description;

  /// outputId -> الكمية الناتجة من فتح صندوق واحد
  final Map<String, int> quantityPerBox;
  final bool isActive;
  final int displayOrder;

  const OptionalBoxDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.quantityPerBox,
    this.isActive = true,
    this.displayOrder = 0,
  });

  bool supportsOutput(String outputId) =>
      isActive && (quantityPerBox[outputId] ?? 0) > 0;

  int yieldFor(String outputId, int boxCount) =>
      supportsOutput(outputId) ? boxCount * quantityPerBox[outputId]! : 0;
}

/// سطر تفصيل نتيجة توزيع
class OptionalBoxAllocationRow {
  final String boxId;
  final String boxName;
  final int usedBoxes;
  final String outputId;
  final int outputQuantity;

  const OptionalBoxAllocationRow({
    required this.boxId,
    required this.boxName,
    required this.usedBoxes,
    required this.outputId,
    required this.outputQuantity,
  });
}

/// نتيجة حساب وضع الناتج الواحد أو التوزيع المختلط
class OptionalBoxCalculationResult {
  final List<OptionalBoxAllocationRow> rows;
  final Map<String, int> totalsByOutput;
  final Map<String, int> remainingBoxesById;
  final int totalUsedBoxes;
  final int totalRemainingBoxes;
  final int? targetShortfall;
  final int? targetSurplus;

  const OptionalBoxCalculationResult({
    required this.rows,
    required this.totalsByOutput,
    required this.remainingBoxesById,
    required this.totalUsedBoxes,
    required this.totalRemainingBoxes,
    this.targetShortfall,
    this.targetSurplus,
  });
}

/// النواتج المعتمدة (مع فصل صريح بين جمرة اللهب وجوهر اللهب)
const List<OptionalBoxOutputDef> kDefaultOptionalBoxOutputs = [
  OptionalBoxOutputDef(id: 'war_medals_regular', name: 'أوسمة الحرب العادية'),
  OptionalBoxOutputDef(id: 'war_medals_advanced', name: 'أوسمة الحرب المتقدمة'),
  OptionalBoxOutputDef(id: 'amber', name: 'الكهرمان'),
  OptionalBoxOutputDef(id: 'star_stone', name: 'أحجار النجم'),
  OptionalBoxOutputDef(id: 'flame_ember', name: 'جمرة اللهب'),
  OptionalBoxOutputDef(id: 'flame_essence', name: 'جوهر اللهب'),
  OptionalBoxOutputDef(id: 'crescent_stone', name: 'أحجار الهلال'),
];

/// التعريفات المؤكدة افتراضياً فقط؛
/// أي صندوق بدون معامل تحويل مؤكد يُحفظ رصيده فقط ولا يدخل في حساب غير موثوق.
const List<OptionalBoxDefinition> kConfirmedOptionalBoxDefinitions = [
  OptionalBoxDefinition(
    id: 'lamp_upgrade_box',
    name: 'صندوق تطوير المصباح',
    description: '1 جمرة لهب أو 10 أحجار نجم',
    quantityPerBox: {
      'flame_ember': 1,
      'star_stone': 10,
    },
    isActive: true,
    displayOrder: 1,
  ),
];

/// محرك الحساب النقي للصناديق الاختيارية
class OptionalBoxEngine {
  const OptionalBoxEngine._();

  /// الوضع الأول: تحويل جميع الصناديق المؤهلة إلى ناتج واحد
  static OptionalBoxCalculationResult calculateSingleOutput({
    required List<OptionalBoxDefinition> definitions,
    required Map<String, int> ownedBoxes,
    required String targetOutputId,
  }) {
    final sortedDefs = definitions.where((d) => d.isActive).toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

    final rows = <OptionalBoxAllocationRow>[];
    final remaining = <String, int>{};
    int totalOutput = 0;
    int totalUsed = 0;
    int totalRemaining = 0;

    for (final def in sortedDefs) {
      final count = (ownedBoxes[def.id] ?? 0).clamp(0, 1 << 30);
      if (count == 0) continue;

      if (def.supportsOutput(targetOutputId)) {
        final yieldQty = def.yieldFor(targetOutputId, count);
        rows.add(
          OptionalBoxAllocationRow(
            boxId: def.id,
            boxName: def.name,
            usedBoxes: count,
            outputId: targetOutputId,
            outputQuantity: yieldQty,
          ),
        );
        totalOutput += yieldQty;
        totalUsed += count;
        remaining[def.id] = 0;
      } else {
        remaining[def.id] = count;
        totalRemaining += count;
      }
    }

    return OptionalBoxCalculationResult(
      rows: rows,
      totalsByOutput: {targetOutputId: totalOutput},
      remainingBoxesById: remaining,
      totalUsedBoxes: totalUsed,
      totalRemainingBoxes: totalRemaining,
    );
  }

  /// الوضع الثاني: توزيع مختلط — تحقيق كمية مطلوبة من الناتج الأول أولاً،
  /// ثم تحويل الصناديق المتبقية إلى الناتج الثاني بأعلى عائد ممكن دون تكرار أي صندوق.
  static OptionalBoxCalculationResult calculateMixedDistribution({
    required List<OptionalBoxDefinition> definitions,
    required Map<String, int> ownedBoxes,
    required String primaryOutputId,
    required int primaryTargetQty,
    String? secondaryOutputId,
  }) {
    final safeTarget = primaryTargetQty < 0 ? 0 : primaryTargetQty;
    final sortedDefs = definitions.where((d) => d.isActive).toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

    final remaining = <String, int>{
      for (final d in sortedDefs)
        d.id: (ownedBoxes[d.id] ?? 0).clamp(0, 1 << 30),
    };

    // ترتيب الصناديق المؤهلة للناتج الأول بحيث نفضل التي لا تدعم الثاني أو ذات تكلفة الفرصة الأقل
    final eligibleForPrimary = sortedDefs
        .where((d) => d.supportsOutput(primaryOutputId) && (remaining[d.id] ?? 0) > 0)
        .toList()
      ..sort((a, b) {
        final aPrimary = a.quantityPerBox[primaryOutputId]!;
        final bPrimary = b.quantityPerBox[primaryOutputId]!;
        final aSecondary = secondaryOutputId != null
            ? (a.quantityPerBox[secondaryOutputId] ?? 0)
            : 0;
        final bSecondary = secondaryOutputId != null
            ? (b.quantityPerBox[secondaryOutputId] ?? 0)
            : 0;
        // أولوية للصندوق الذي لا يضحي بالناتج الثاني
        if (aSecondary == 0 && bSecondary > 0) return -1;
        if (bSecondary == 0 && aSecondary > 0) return 1;
        // ثم نسبة (العائد الثاني / العائد الأول) الأقل للحفاظ على أكبر ناتج ثانوي
        final aCost = aSecondary / aPrimary;
        final bCost = bSecondary / bPrimary;
        final cmp = aCost.compareTo(bCost);
        if (cmp != 0) return cmp;
        return a.displayOrder.compareTo(b.displayOrder);
      });

    final rows = <OptionalBoxAllocationRow>[];
    final totals = <String, int>{primaryOutputId: 0};
    if (secondaryOutputId != null && secondaryOutputId != primaryOutputId) {
      totals[secondaryOutputId] = 0;
    }

    int needed = safeTarget;
    int totalUsed = 0;

    for (final def in eligibleForPrimary) {
      if (needed <= 0) break;
      final available = remaining[def.id] ?? 0;
      if (available <= 0) continue;
      final perBox = def.quantityPerBox[primaryOutputId]!;
      final requiredBoxes = (needed + perBox - 1) ~/ perBox;
      final used = requiredBoxes <= available ? requiredBoxes : available;
      if (used <= 0) continue;

      final produced = used * perBox;
      remaining[def.id] = available - used;
      needed -= produced;
      totalUsed += used;
      totals[primaryOutputId] = (totals[primaryOutputId] ?? 0) + produced;

      rows.add(
        OptionalBoxAllocationRow(
          boxId: def.id,
          boxName: def.name,
          usedBoxes: used,
          outputId: primaryOutputId,
          outputQuantity: produced,
        ),
      );
    }

    if (secondaryOutputId != null && secondaryOutputId != primaryOutputId) {
      for (final def in sortedDefs) {
        final left = remaining[def.id] ?? 0;
        if (left <= 0 || !def.supportsOutput(secondaryOutputId)) continue;
        final produced = def.yieldFor(secondaryOutputId, left);
        remaining[def.id] = 0;
        totalUsed += left;
        totals[secondaryOutputId] =
            (totals[secondaryOutputId] ?? 0) + produced;
        rows.add(
          OptionalBoxAllocationRow(
            boxId: def.id,
            boxName: def.name,
            usedBoxes: left,
            outputId: secondaryOutputId,
            outputQuantity: produced,
          ),
        );
      }
    }

    final producedPrimary = totals[primaryOutputId] ?? 0;
    final shortfall = producedPrimary < safeTarget ? safeTarget - producedPrimary : 0;
    final surplus = producedPrimary > safeTarget ? producedPrimary - safeTarget : 0;
    final totalRemaining = remaining.values.fold<int>(0, (sum, v) => sum + v);

    return OptionalBoxCalculationResult(
      rows: rows,
      totalsByOutput: totals,
      remainingBoxesById: remaining,
      totalUsedBoxes: totalUsed,
      totalRemainingBoxes: totalRemaining,
      targetShortfall: shortfall,
      targetSurplus: surplus,
    );
  }
}
