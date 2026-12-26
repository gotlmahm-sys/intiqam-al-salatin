/// محرك حسابات التدريب المستقل لمشروع «انتقام السلاطين»
/// منطق رياضي صرف منفصل تماماً عن الواجهات وخالٍ من أي اعتمادية خارجية.
library;

/// خيارات مضاعف وحدات الإدخال المرنة للموارد
class ResourceMultiplierOption {
  final String key;
  final String label;
  final int multiplier;

  const ResourceMultiplierOption({
    required this.key,
    required this.label,
    required this.multiplier,
  });
}

const List<ResourceMultiplierOption> kResourceMultipliers = [
  ResourceMultiplierOption(key: '1', label: 'كامل (×1)', multiplier: 1),
  ResourceMultiplierOption(
    key: '1000',
    label: '×1,000 (ألف)',
    multiplier: 1000,
  ),
  ResourceMultiplierOption(
    key: '10000',
    label: '×10,000 (10 آلاف)',
    multiplier: 10000,
  ),
  ResourceMultiplierOption(
    key: '100000',
    label: '×100,000 (100 ألف)',
    multiplier: 100000,
  ),
  ResourceMultiplierOption(
    key: '1000000',
    label: '×1,000,000 (مليون)',
    multiplier: 1000000,
  ),
];

/// فئات قطع التسريع القياسية (بالدقائق للقطعة الواحدة)
class SpeedupTier {
  final String key;
  final String label;
  final int minutes;

  const SpeedupTier({
    required this.key,
    required this.label,
    required this.minutes,
  });
}

const List<SpeedupTier> kSpeedupTiers = [
  SpeedupTier(key: 'm1', label: '1 دقيقة', minutes: 1),
  SpeedupTier(key: 'm5', label: '5 دقائق', minutes: 5),
  SpeedupTier(key: 'm15', label: '15 دقيقة', minutes: 15),
  SpeedupTier(key: 'm30', label: '30 دقيقة', minutes: 30),
  SpeedupTier(key: 'h1', label: '1 ساعة', minutes: 60),
  SpeedupTier(key: 'h2', label: '2 ساعة', minutes: 120),
  SpeedupTier(key: 'h8', label: '8 ساعات', minutes: 480),
  SpeedupTier(key: 'h12', label: '12 ساعة', minutes: 720),
  SpeedupTier(key: 'h24', label: '24 ساعة', minutes: 1440),
];

/// كل صندوق تسريع تدريب يعادل ساعتين (2 ساعة)
const double kBoxHours = 2.0;

/// كائن مدخلات زمن دورة التدريب بالثواني الموحدة
class TrainingCycleTime {
  final int days;
  final int hours;
  final int minutes;
  final int seconds;

  const TrainingCycleTime({
    this.days = 0,
    this.hours = 0,
    this.minutes = 0,
    this.seconds = 0,
  });

  /// التحقق من صحة المدخلات (يجب ألا تكون سالبة)
  bool get isValid => days >= 0 && hours >= 0 && minutes >= 0 && seconds >= 0;

  /// إجمالي مدة الدورة بالثواني بدقة: days * 86400 + hours * 3600 + minutes * 60 + seconds
  int get totalSeconds {
    if (!isValid) return 0;
    return (days * 86400) + (hours * 3600) + (minutes * 60) + seconds;
  }

  /// حساب إجمالي زمن الدورة بالساعات بدقة مستمدة من الثواني الموحدة
  double get totalHours {
    final sec = totalSeconds;
    if (sec <= 0) return 0.0;
    return sec / 3600.0;
  }
}

/// كائن تكاليف الموارد المرجعية للدورة الواحدة
/// يشمل الموارد الأساسية (قمح، خشب، حديد، فضة) والمتقدمة (بلور، نيزك، ترياق)
class TrainingResourceCosts {
  final double wheat;
  final double wood;
  final double iron;
  final double silver;
  final double crystal;
  final double meteor;
  final double antidote;

  const TrainingResourceCosts({
    this.wheat = 0,
    this.wood = 0,
    this.iron = 0,
    this.silver = 0,
    this.crystal = 0,
    this.meteor = 0,
    this.antidote = 0,
  });

  bool get isValid =>
      wheat >= 0 &&
      wood >= 0 &&
      iron >= 0 &&
      silver >= 0 &&
      crystal >= 0 &&
      meteor >= 0 &&
      antidote >= 0;

  Map<String, double> toMap() => {
    'wheat': wheat,
    'wood': wood,
    'iron': iron,
    'silver': silver,
    'crystal': crystal,
    'meteor': meteor,
    'antidote': antidote,
  };

  factory TrainingResourceCosts.fromMap(Map<String, dynamic> map) {
    return TrainingResourceCosts(
      wheat: (map['wheat'] as num?)?.toDouble() ?? 0.0,
      wood: (map['wood'] as num?)?.toDouble() ?? 0.0,
      iron: (map['iron'] as num?)?.toDouble() ?? 0.0,
      silver: (map['silver'] as num?)?.toDouble() ?? 0.0,
      crystal: (map['crystal'] as num?)?.toDouble() ?? 0.0,
      meteor: (map['meteor'] as num?)?.toDouble() ?? 0.0,
      antidote: (map['antidote'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// نتيجة تفصيل ساعات التسريع
class SpeedupHoursBreakdown {
  final double universalHours;
  final double trainingHours;
  final double boxesHours;
  final double totalHours;

  const SpeedupHoursBreakdown({
    required this.universalHours,
    required this.trainingHours,
    required this.boxesHours,
    required this.totalHours,
  });
}

/// كائن نتيجة الحساب الشاملة
class TrainingCalculationResult {
  final double totalTrainingHours;
  final double cycleHours;
  final int cycleSeconds;
  final int trainingUnits;
  final double secondsPerSoldier;
  final int equivalentSoldiers;
  final int combatPowerGained;
  final Map<String, int> requiredResources;
  final double discountPct;

  const TrainingCalculationResult({
    required this.totalTrainingHours,
    required this.cycleHours,
    required this.cycleSeconds,
    required this.trainingUnits,
    required this.secondsPerSoldier,
    required this.equivalentSoldiers,
    required this.combatPowerGained,
    required this.requiredResources,
    required this.discountPct,
  });
}

/// المحرك الرياضي المركزي للتدريب
class TrainingCalculatorEngine {
  TrainingCalculatorEngine._();

  /// تحويل خريطة قطع التسريع إلى ساعات
  static double tiersToHours(Map<String, int> pieceCounts) {
    var totalMinutes = 0.0;
    for (final tier in kSpeedupTiers) {
      final count = pieceCounts[tier.key] ?? 0;
      if (count > 0) {
        totalMinutes += count * tier.minutes;
      }
    }
    return totalMinutes / 60.0;
  }

  /// حساب إجمالي ساعات التسريع المتاحة من التسريعات الحرة والتدريب والصناديق
  static SpeedupHoursBreakdown calculateSpeedupHours({
    required Map<String, int> universalPieces,
    required Map<String, int> trainingPieces,
    int boxCount = 0,
  }) {
    final universalHours = tiersToHours(universalPieces);
    final trainingHours = tiersToHours(trainingPieces);
    final boxesHours = boxCount > 0 ? boxCount * kBoxHours : 0.0;
    final totalHours = universalHours + trainingHours + boxesHours;

    return SpeedupHoursBreakdown(
      universalHours: universalHours,
      trainingHours: trainingHours,
      boxesHours: boxesHours,
      totalHours: totalHours,
    );
  }

  /// التحقق من أن الرتبة قابلة للتدريب المباشر (المدرع يُحوَّل بالنيزك ولا يُدرّب)
  static void assertTrainableTier(String armyTier) {
    if (armyTier == 'armored') {
      throw ArgumentError(
        'المدرع ليس نوع تدريب مستقلًا؛ يتم الحصول عليه بتحويل خارق 12 باستخدام النيزك.',
      );
    }
  }

  /// حساب عدد الجنود المكافئ لساعات تدريب محددة:
  /// الجنود = (إجمالي ساعات التدريب / زمن الدورة بالساعات) × سعة التدريب (trainingUnits)
  static int calculateEquivalentSoldiers({
    required double trainingHours,
    required double cycleHours,
    required int trainingUnits,
  }) {
    if (trainingHours <= 0 || cycleHours <= 0 || trainingUnits <= 0) {
      return 0;
    }
    final raw = (trainingHours / cycleHours) * trainingUnits;
    return raw.floor();
  }

  /// حساب القوة القتالية المكتسبة:
  /// القوة = (إجمالي الجنود / وحدة قوة الجندي) × قيمة القوة
  static int calculateCombatPower({
    required int totalSoldiers,
    required int powerSoldierUnit,
    required double powerValue,
  }) {
    if (totalSoldiers <= 0 || powerSoldierUnit <= 0 || powerValue <= 0) {
      return 0;
    }
    final raw = (totalSoldiers / powerSoldierUnit) * powerValue;
    return raw.floor();
  }

  /// حساب الموارد المطلوبة لتدريب الجنود مع مراعاة نسبة الخصم:
  /// المورد المطلوب = (تكلفة الدورة / سعة الدورة) × إجمالي الجنود × (1 - نسبة الخصم / 100)
  static Map<String, int> calculateRequiredResources({
    required int totalSoldiers,
    required int trainingUnits,
    required TrainingResourceCosts costs,
    double discountPct = 0.0,
  }) {
    final result = <String, int>{
      'wheat': 0,
      'wood': 0,
      'iron': 0,
      'silver': 0,
      'crystal': 0,
      'meteor': 0,
      'antidote': 0,
    };

    if (totalSoldiers <= 0 || trainingUnits <= 0 || !costs.isValid) {
      return result;
    }

    final safeDiscount = discountPct.clamp(0.0, 100.0);
    final discountFactor = (1.0 - (safeDiscount / 100.0)).clamp(0.0, 1.0);

    for (final entry in costs.toMap().entries) {
      final rawCost = entry.value;
      if (rawCost > 0) {
        final required =
            (rawCost / trainingUnits) * totalSoldiers * discountFactor;
        result[entry.key] = required.round();
      } else {
        result[entry.key] = 0;
      }
    }

    return result;
  }

  /// حساب الساعات المطلوبة لتحقيق هدف جنود محدد (الحساب العكسي - Reverse):
  /// الساعات المطلوبة = (هدف الجنود / سعة الدورة) × زمن الدورة بالساعات
  static double calculateRequiredHoursForSoldiers({
    required int targetSoldiers,
    required int trainingUnits,
    required double cycleHours,
  }) {
    if (targetSoldiers <= 0 || trainingUnits <= 0 || cycleHours <= 0) {
      return 0.0;
    }
    return (targetSoldiers / trainingUnits) * cycleHours;
  }

  /// تنفيذ المحاكاة المباشرة المتكاملة لدورة تدريبية واحدة
  static TrainingCalculationResult computeSimulation({
    required double totalTrainingHours,
    required TrainingCycleTime cycleTime,
    required int trainingUnits,
    required int powerSoldierUnit,
    required double powerValue,
    required TrainingResourceCosts resourceCosts,
    double discountPct = 0.0,
  }) {
    final cycleHours = cycleTime.totalHours;
    final cycleSeconds = cycleTime.totalSeconds;

    final soldiers = calculateEquivalentSoldiers(
      trainingHours: totalTrainingHours,
      cycleHours: cycleHours,
      trainingUnits: trainingUnits,
    );

    final power = calculateCombatPower(
      totalSoldiers: soldiers,
      powerSoldierUnit: powerSoldierUnit,
      powerValue: powerValue,
    );

    final resources = calculateRequiredResources(
      totalSoldiers: soldiers,
      trainingUnits: trainingUnits,
      costs: resourceCosts,
      discountPct: discountPct,
    );

    final secondsPerSoldier = trainingUnits > 0
        ? (cycleSeconds / trainingUnits)
        : 0.0;

    return TrainingCalculationResult(
      totalTrainingHours: totalTrainingHours,
      cycleHours: cycleHours,
      cycleSeconds: cycleSeconds,
      trainingUnits: trainingUnits,
      secondsPerSoldier: secondsPerSoldier,
      equivalentSoldiers: soldiers,
      combatPowerGained: power,
      requiredResources: resources,
      discountPct: discountPct,
    );
  }
}
