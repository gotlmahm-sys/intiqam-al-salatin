/// فئة تفصيل كميات التسريعات
class SpeedupBreakdown {
  final int days;
  final int hours;
  final int minutes;
  final int totalMinutes;
  final double totalHours;

  const SpeedupBreakdown({
    required this.days,
    required this.hours,
    required this.minutes,
    required this.totalMinutes,
    required this.totalHours,
  });
}

/// نتيجة التوزيع الأمثل لقطع التسريع تنازلياً لتغطية وقت مستهدف
class SpeedupDistributionResult {
  final Map<String, int> piecesUsed; // القطع المستهلكة من كل فئة
  final int totalMinutesProvided; // إجمالي الدقائق المغطاة
  final int excessMinutes; // الدقائق الزائدة عن الهدف
  final bool isTargetFullyMet; // هل تم تحقيق الهدف بالكامل

  const SpeedupDistributionResult({
    required this.piecesUsed,
    required this.totalMinutesProvided,
    required this.excessMinutes,
    required this.isTargetFullyMet,
  });
}

/// محرك تحويل وتفكيك وتوزيع التسريعات التكتيكي (المرحلة C)
class SpeedupConverterEngine {
  /// قيم كل فئة تسريع بالدقائق
  static const Map<String, int> tierMinutes = {
    'm1': 1,
    'm5': 5,
    'm15': 15,
    'm30': 30,
    'h1': 60,
    'h2': 120,
    'h8': 480,
    'h12': 720,
    'h24': 1440,
    'boxes2h': 120,
  };

  /// حساب إجمالي الدقائق والساعات والأيام من قائمة القطع
  static SpeedupBreakdown computeTotalBreakdown(Map<String, int> inventory) {
    var totalMin = 0;
    for (final entry in inventory.entries) {
      final perPiece = tierMinutes[entry.key] ?? 0;
      if (entry.value > 0) {
        totalMin += entry.value * perPiece;
      }
    }

    final d = totalMin ~/ 1440;
    final remainingAfterDays = totalMin % 1440;
    final h = remainingAfterDays ~/ 60;
    final m = remainingAfterDays % 60;

    return SpeedupBreakdown(
      days: d,
      hours: h,
      minutes: m,
      totalMinutes: totalMin,
      totalHours: totalMin / 60.0,
    );
  }

  /// التوزيع التنازلي الذكي (Greedy Allocation) لتغطية دقائق مستهدفة بأقل فاقد
  static SpeedupDistributionResult allocateOptimalSpeedups({
    required int targetMinutes,
    required Map<String, int> availablePieces,
  }) {
    if (targetMinutes <= 0) {
      return const SpeedupDistributionResult(
        piecesUsed: {},
        totalMinutesProvided: 0,
        excessMinutes: 0,
        isTargetFullyMet: true,
      );
    }

    // ترتيب الفئات تنازلياً من الأكبر للأصغر
    final sortedTiers = [
      'h24',
      'h12',
      'h8',
      'h2',
      'boxes2h',
      'h1',
      'm30',
      'm15',
      'm5',
      'm1',
    ];

    var remaining = targetMinutes;
    final used = <String, int>{};
    var provided = 0;

    for (final tier in sortedTiers) {
      final value = tierMinutes[tier]!;
      final available = availablePieces[tier] ?? 0;
      if (available <= 0 || remaining <= 0) continue;

      // كم نحتاج من هذه الفئة دون تجاوز كبير
      final needed = remaining ~/ value;
      final toTake = needed.clamp(0, available);

      if (toTake > 0) {
        used[tier] = toTake;
        provided += toTake * value;
        remaining -= toTake * value;
      }
    }

    // إذا تبقى دقائق قليلة وما زال هناك قطع متاحة من أصغر فئة مناسبة لتغطية الباقي
    if (remaining > 0) {
      for (final tier in sortedTiers.reversed) {
        final value = tierMinutes[tier]!;
        final available = (availablePieces[tier] ?? 0) - (used[tier] ?? 0);
        if (available > 0) {
          used[tier] = (used[tier] ?? 0) + 1;
          provided += value;
          remaining -= value;
          break;
        }
      }
    }

    final excess = provided > targetMinutes ? (provided - targetMinutes) : 0;
    final isMet = provided >= targetMinutes;

    return SpeedupDistributionResult(
      piecesUsed: used,
      totalMinutesProvided: provided,
      excessMinutes: excess,
      isTargetFullyMet: isMet,
    );
  }

  /// توزيع استخدام المخزون المتاح حسب كمية دقائق محددة أو نسبة مئوية من إجمالي المخزون
  /// التوزيع يوضح ما سيتم استهلاكه وما المخزون المتبقي دون تعديل المخزون الفعلي
  static SpeedupDistributionResult allocateByStockBudget({
    required Map<String, int> availablePieces,
    double? percentage, // مثلاً 20% أو 30%
    int? fixedMinutesBudget, // كمية محددة بالدقائق مثلاً 10,000 دقيقة
  }) {
    final breakdown = computeTotalBreakdown(availablePieces);
    final totalAvail = breakdown.totalMinutes;

    int targetMinutes = 0;
    if (percentage != null && percentage > 0) {
      final safePct = percentage.clamp(0.0, 100.0);
      targetMinutes = (totalAvail * (safePct / 100.0)).round();
    } else if (fixedMinutesBudget != null && fixedMinutesBudget > 0) {
      targetMinutes = fixedMinutesBudget.clamp(0, totalAvail);
    }

    return allocateOptimalSpeedups(
      targetMinutes: targetMinutes,
      availablePieces: availablePieces,
    );
  }
}
