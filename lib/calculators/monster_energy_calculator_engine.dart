/// نموذج نتيجة حساب الطاقة والوحوش
class MonsterEnergyResult {
  final int monsterLevel;
  final int baseStaminaPerMonster;
  final int effectiveStaminaPerMonster;
  final int currentStamina;
  final int potionsStamina;
  final int totalStaminaAvailable;
  final int possibleAttacks;
  final int remainingStaminaAfterAttacks;
  final int targetXp;
  final int xpPerMonster;
  final int attacksNeededForTargetXp;
  final int staminaNeededForTargetXp;
  final int additionalStaminaDeficit;
  final int potionsNeeded;
  final Duration timeToFullRecovery;

  const MonsterEnergyResult({
    required this.monsterLevel,
    required this.baseStaminaPerMonster,
    required this.effectiveStaminaPerMonster,
    required this.currentStamina,
    required this.potionsStamina,
    required this.totalStaminaAvailable,
    required this.possibleAttacks,
    required this.remainingStaminaAfterAttacks,
    required this.targetXp,
    required this.xpPerMonster,
    required this.attacksNeededForTargetXp,
    required this.staminaNeededForTargetXp,
    required this.additionalStaminaDeficit,
    required this.potionsNeeded,
    required this.timeToFullRecovery,
  });
}

/// محرك حساب طاقة الوحوش والخبرة والاستهلاك
class MonsterEnergyCalculatorEngine {
  /// الطاقة القصوى الافتراضية للورد
  static const int maxStaminaDefault = 120;

  /// ثواني استعادة نقطة طاقة واحدة (افتراضياً 5 دقائق = 300 ثانية)
  static const int secondsPerStaminaRecovery = 300;

  /// قاعدة بيانات تقديرية لخبرة وطاقة الوحش حسب مستواه (1 إلى 35)
  static int estimateBaseXpForMonster(int level) {
    if (level <= 0) return 0;
    // خبرة تصاعدية مع المستوى
    return 100 + (level * 85) + (level > 20 ? (level - 20) * 120 : 0);
  }

  /// الطاقة الأساسية الافتراضية للهجوم على وحش
  static int getBaseStaminaCost(int monsterLevel) {
    if (monsterLevel >= 30) return 20;
    if (monsterLevel >= 15) return 15;
    return 10;
  }

  /// حساب تكلفة الطاقة الفعلية بعد الخصم (مهارات أو VIP أو أبحاث)
  static int calculateEffectiveStaminaCost({
    required int baseCost,
    double staminaReductionPercent = 0.0,
  }) {
    final discountMultiplier =
        1.0 - (staminaReductionPercent / 100.0).clamp(0.0, 0.5);
    final cost = (baseCost * discountMultiplier).round();
    return cost < 5 ? 5 : cost;
  }

  /// حساب كامل لاستهلاك الطاقة والخبرة والجرعات
  static MonsterEnergyResult calculate({
    required int monsterLevel,
    int currentStamina = 120,
    int staminaReductionPercent = 0,
    int potion10Count = 0,
    int potion50Count = 0,
    int potion100Count = 0,
    int targetXp = 0,
    int maxStamina = maxStaminaDefault,
  }) {
    final baseCost = getBaseStaminaCost(monsterLevel);
    final effectiveCost = calculateEffectiveStaminaCost(
      baseCost: baseCost,
      staminaReductionPercent: staminaReductionPercent.toDouble(),
    );

    final potionsStamina =
        (potion10Count * 10) + (potion50Count * 50) + (potion100Count * 100);
    final totalStaminaAvailable = currentStamina + potionsStamina;

    final possibleAttacks = effectiveCost > 0
        ? (totalStaminaAvailable ~/ effectiveCost)
        : 0;
    final remainingStamina =
        totalStaminaAvailable - (possibleAttacks * effectiveCost);

    final xpPerMonster = estimateBaseXpForMonster(monsterLevel);

    int attacksNeeded = 0;
    int staminaNeeded = 0;
    int deficit = 0;
    int potionsNeeded = 0;

    if (targetXp > 0 && xpPerMonster > 0) {
      attacksNeeded = (targetXp / xpPerMonster).ceil();
      staminaNeeded = attacksNeeded * effectiveCost;
      if (staminaNeeded > totalStaminaAvailable) {
        deficit = staminaNeeded - totalStaminaAvailable;
        potionsNeeded = (deficit / 50.0).ceil(); // بالجرعات المتوسطة 50 نقطة
      }
    }

    // حساب زمن الاستعادة حتى الامتلاء
    final missingToFull = (maxStamina - currentStamina).clamp(0, maxStamina);
    final recoverySeconds = missingToFull * secondsPerStaminaRecovery;

    return MonsterEnergyResult(
      monsterLevel: monsterLevel,
      baseStaminaPerMonster: baseCost,
      effectiveStaminaPerMonster: effectiveCost,
      currentStamina: currentStamina,
      potionsStamina: potionsStamina,
      totalStaminaAvailable: totalStaminaAvailable,
      possibleAttacks: possibleAttacks,
      remainingStaminaAfterAttacks: remainingStamina,
      targetXp: targetXp,
      xpPerMonster: xpPerMonster,
      attacksNeededForTargetXp: attacksNeeded,
      staminaNeededForTargetXp: staminaNeeded,
      additionalStaminaDeficit: deficit,
      potionsNeeded: potionsNeeded,
      timeToFullRecovery: Duration(seconds: recoverySeconds),
    );
  }
}
