import 'dart:math';

/// تكلفة علاج الجندي الواحد من الموارد والزمن وعملات المجد
class HealingCostPerSoldier {
  final double wheat;
  final double wood;
  final double iron;
  final double silver;
  final double seconds; // زمن علاج الجندي الواحد بالثواني
  final double gloryCoins; // عملات المجد للجندي في وضع حرب المجد

  const HealingCostPerSoldier({
    this.wheat = 0.0,
    this.wood = 0.0,
    this.iron = 0.0,
    this.silver = 0.0,
    this.seconds = 0.0,
    this.gloryCoins = 0.0,
  });

  bool get isValid =>
      wheat >= 0 &&
      wood >= 0 &&
      iron >= 0 &&
      silver >= 0 &&
      seconds >= 0 &&
      gloryCoins >= 0;
}

/// الأرصدة المتاحة للعلاج
class AvailableHealingStock {
  final double wheat;
  final double wood;
  final double iron;
  final double silver;
  final double speedupSeconds; // إجمالي ثواني التسريع المتاحة
  final double gloryCoins; // إجمالي عملات علاج المجد المتاحة

  const AvailableHealingStock({
    this.wheat = 0.0,
    this.wood = 0.0,
    this.iron = 0.0,
    this.silver = 0.0,
    this.speedupSeconds = 0.0,
    this.gloryCoins = 0.0,
  });
}

/// نتيجة تحليل القيد الحاكم وسقف المعالجة
class HealingCalculationResult {
  final int requestedWounded; // إجمالي المصابين المطلوب علاجهم
  final int maxHealableSoldiers; // أقصى عدد جنود يمكن علاجهم فعلياً
  final int remainingWounded; // المصابون المتبقون الذين لم يشملهم السقف
  final String bottleneckKey; // مفتاح المورد/العنصر الحاكم (wheat, wood, iron, silver, speedups, coins)
  final String bottleneckLabel; // الاسم العربي للمورد الحاكم
  final Map<String, double> consumed; // الموارد والتسريعات المستهلكة
  final Map<String, double>
  deficit; // النقص المطلوب لاستكمال علاج كافة المصابين
  final bool isFullyHealable; // هل الرصيد يكفي لعلاج الجميع بالكامل

  const HealingCalculationResult({
    required this.requestedWounded,
    required this.maxHealableSoldiers,
    required this.remainingWounded,
    required this.bottleneckKey,
    required this.bottleneckLabel,
    required this.consumed,
    required this.deficit,
    required this.isFullyHealable,
  });
}

/// محرك حسابات العلاج النقي وخوارزمية المورد الحاكم (المرحلة C)
/// مستمد بدقة من المواصفات وكود healing-engine.ts المرجعي
class HealingCalculatorEngine {
  /// الاسم العربي لكل مفتاح قيد
  static String getBottleneckLabel(String key) {
    switch (key) {
      case 'wheat':
        return 'القمح';
      case 'wood':
        return 'الخشب';
      case 'iron':
        return 'الحديد';
      case 'silver':
        return 'الفضة';
      case 'speedups':
        return 'تسريعات العلاج';
      case 'coins':
        return 'عملات علاج المجد';
      case 'none':
        return 'لا يوجد قيد (الرصيد كافٍ بالكامل)';
      default:
        return key;
    }
  }

  /// تنفيذ خوارزمية تحديد المورد الحاكم وسقف المعالجة
  static HealingCalculationResult computeHealing({
    required int requestedWounded,
    required HealingCostPerSoldier costPerSoldier,
    required AvailableHealingStock stock,
    bool isGloryWar = false,
  }) {
    if (requestedWounded <= 0) {
      return const HealingCalculationResult(
        requestedWounded: 0,
        maxHealableSoldiers: 0,
        remainingWounded: 0,
        bottleneckKey: 'none',
        bottleneckLabel: 'لا يوجد قيد (الرصيد كافٍ بالكامل)',
        consumed: {
          'wheat': 0,
          'wood': 0,
          'iron': 0,
          'silver': 0,
          'speedupSeconds': 0,
          'coins': 0,
        },
        deficit: {
          'wheat': 0,
          'wood': 0,
          'iron': 0,
          'silver': 0,
          'speedupSeconds': 0,
          'coins': 0,
        },
        isFullyHealable: true,
      );
    }

    // حساب السقف الأقصى للجنود لكل مورد بناءً على رصيده المتاح
    final candidates = <String, int>{};

    void checkCandidate(String key, double available, double cost) {
      if (cost > 0) {
        if (available <= 0) {
          candidates[key] = 0;
        } else {
          candidates[key] = (available / cost).floor();
        }
      }
    }

    checkCandidate('wheat', stock.wheat, costPerSoldier.wheat);
    checkCandidate('wood', stock.wood, costPerSoldier.wood);
    checkCandidate('iron', stock.iron, costPerSoldier.iron);
    checkCandidate('silver', stock.silver, costPerSoldier.silver);
    checkCandidate('speedups', stock.speedupSeconds, costPerSoldier.seconds);

    if (isGloryWar) {
      checkCandidate('coins', stock.gloryCoins, costPerSoldier.gloryCoins);
    }

    // إذا لم تكن هناك تكاليف، يمكن علاج الجميع
    if (candidates.isEmpty) {
      return HealingCalculationResult(
        requestedWounded: requestedWounded,
        maxHealableSoldiers: requestedWounded,
        remainingWounded: 0,
        bottleneckKey: 'none',
        bottleneckLabel: getBottleneckLabel('none'),
        consumed: const {
          'wheat': 0,
          'wood': 0,
          'iron': 0,
          'silver': 0,
          'speedupSeconds': 0,
          'coins': 0,
        },
        deficit: const {
          'wheat': 0,
          'wood': 0,
          'iron': 0,
          'silver': 0,
          'speedupSeconds': 0,
          'coins': 0,
        },
        isFullyHealable: true,
      );
    }

    // البحث عن القيد الأصغر (Bottleneck)
    var minCapacity = requestedWounded;
    var bottleneckKey = 'none';

    for (final entry in candidates.entries) {
      if (entry.value < minCapacity) {
        minCapacity = entry.value;
        bottleneckKey = entry.key;
      }
    }

    final maxHealable = max(0, minCapacity);
    final remainingWounded = max(0, requestedWounded - maxHealable);
    final isFullyHealable = maxHealable >= requestedWounded;

    // حساب الموارد المستهلكة لعلاج maxHealable
    final consumed = <String, double>{
      'wheat': maxHealable * costPerSoldier.wheat,
      'wood': maxHealable * costPerSoldier.wood,
      'iron': maxHealable * costPerSoldier.iron,
      'silver': maxHealable * costPerSoldier.silver,
      'speedupSeconds': maxHealable * costPerSoldier.seconds,
      'coins': isGloryWar ? maxHealable * costPerSoldier.gloryCoins : 0.0,
    };

    // حساب النقص المتبقي لاستكمال علاج الباقين
    final totalNeededWheat = requestedWounded * costPerSoldier.wheat;
    final totalNeededWood = requestedWounded * costPerSoldier.wood;
    final totalNeededIron = requestedWounded * costPerSoldier.iron;
    final totalNeededSilver = requestedWounded * costPerSoldier.silver;
    final totalNeededSpeedup = requestedWounded * costPerSoldier.seconds;
    final totalNeededCoins = isGloryWar
        ? (requestedWounded * costPerSoldier.gloryCoins)
        : 0.0;

    final deficit = <String, double>{
      'wheat': max(0.0, totalNeededWheat - stock.wheat),
      'wood': max(0.0, totalNeededWood - stock.wood),
      'iron': max(0.0, totalNeededIron - stock.iron),
      'silver': max(0.0, totalNeededSilver - stock.silver),
      'speedupSeconds': max(0.0, totalNeededSpeedup - stock.speedupSeconds),
      'coins': isGloryWar ? max(0.0, totalNeededCoins - stock.gloryCoins) : 0.0,
    };

    return HealingCalculationResult(
      requestedWounded: requestedWounded,
      maxHealableSoldiers: maxHealable,
      remainingWounded: remainingWounded,
      bottleneckKey: isFullyHealable ? 'none' : bottleneckKey,
      bottleneckLabel: getBottleneckLabel(
        isFullyHealable ? 'none' : bottleneckKey,
      ),
      consumed: consumed,
      deficit: deficit,
      isFullyHealable: isFullyHealable,
    );
  }
}
