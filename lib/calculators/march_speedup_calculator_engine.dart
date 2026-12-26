/// نموذج خطوة تسريع مسيرة
class MarchSpeedupStep {
  final String label;
  final double reductionFactor; // 0.25 for 25%, 0.50 for 50%
  final int beforeSeconds;
  final int afterSeconds;
  final DateTime timestamp;

  const MarchSpeedupStep({
    required this.label,
    required this.reductionFactor,
    required this.beforeSeconds,
    required this.afterSeconds,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'label': label,
    'reductionFactor': reductionFactor,
    'beforeSeconds': beforeSeconds,
    'afterSeconds': afterSeconds,
    'timestamp': timestamp.toIso8601String(),
  };
}

/// نتيجة حساب المسيرة
class MarchCalculationResult {
  final int initialSeconds;
  final int currentSeconds;
  final List<MarchSpeedupStep> appliedSteps;
  final DateTime estimatedArrivalUtc;
  final double totalSavedPercent;

  const MarchCalculationResult({
    required this.initialSeconds,
    required this.currentSeconds,
    required this.appliedSteps,
    required this.estimatedArrivalUtc,
    required this.totalSavedPercent,
  });
}

/// نتيجة خطة تسريع المسيرة المثلى (50% فقط، 25% فقط، والمزيج الأفضل 50% ثم 25%)
class MarchSpeedupPlanResult {
  final int initialSeconds;
  final int targetSeconds;
  final int clicks50Only;
  final int finalSeconds50Only;
  final int clicks25Only;
  final int finalSeconds25Only;
  final int mixClicks50;
  final int mixClicks25;
  final int mixFinalSeconds;

  const MarchSpeedupPlanResult({
    required this.initialSeconds,
    required this.targetSeconds,
    required this.clicks50Only,
    required this.finalSeconds50Only,
    required this.clicks25Only,
    required this.finalSeconds25Only,
    required this.mixClicks50,
    required this.mixClicks25,
    required this.mixFinalSeconds,
  });

  int get mixWasteSeconds =>
      targetSeconds >= mixFinalSeconds ? (targetSeconds - mixFinalSeconds) : 0;

  int get mixTotalClicks => mixClicks50 + mixClicks25;
}

/// محرك حساب تسريعات المسيرة والوصول الدقيق
class MarchSpeedupCalculatorEngine {
  /// تطبيق ضغطة تسريع 25% على الثواني المتبقية (CF-02: تقريب لأسفل floor)
  static int apply25PercentBoost(int currentSeconds) {
    if (currentSeconds <= 0) return 0;
    return (currentSeconds * 0.75).floor();
  }

  /// تطبيق ضغطة تسريع 50% على الثواني المتبقية (CF-02: تقريب لأسفل floor)
  static int apply50PercentBoost(int currentSeconds) {
    if (currentSeconds <= 0) return 0;
    return (currentSeconds * 0.50).floor();
  }

  /// حساب وقت الوصول المتوقع بدقة بالثواني
  static DateTime calculateArrivalTime({
    required int secondsRemaining,
    DateTime? fromTimeUtc,
  }) {
    final baseTime = fromTimeUtc ?? DateTime.now().toUtc();
    return baseTime.add(Duration(seconds: secondsRemaining));
  }

  /// حساب خطة تسريع المسيرة للوصول إلى [targetSeconds] أو أقل:
  /// - عدد ضغطات 50% فقط
  /// - عدد ضغطات 25% فقط
  /// - المزيج الأفضل (50% أولاً ثم 25%) بأقل هدر زمني ثم أقل عدد ضغطات
  static MarchSpeedupPlanResult calculateOptimalPlan({
    required int currentSeconds,
    required int targetSeconds,
  }) {
    if (currentSeconds <= 0 || currentSeconds <= targetSeconds) {
      return MarchSpeedupPlanResult(
        initialSeconds: currentSeconds < 0 ? 0 : currentSeconds,
        targetSeconds: targetSeconds < 0 ? 0 : targetSeconds,
        clicks50Only: 0,
        finalSeconds50Only: currentSeconds < 0 ? 0 : currentSeconds,
        clicks25Only: 0,
        finalSeconds25Only: currentSeconds < 0 ? 0 : currentSeconds,
        mixClicks50: 0,
        mixClicks25: 0,
        mixFinalSeconds: currentSeconds < 0 ? 0 : currentSeconds,
      );
    }

    final safeTarget = targetSeconds < 0 ? 0 : targetSeconds;

    // 1) 50% فقط
    var t50 = currentSeconds;
    var c50 = 0;
    while (t50 > safeTarget && t50 > 0) {
      final next = apply50PercentBoost(t50);
      c50++;
      if (next == t50) break;
      t50 = next;
    }

    // 2) 25% فقط
    var t25 = currentSeconds;
    var c25 = 0;
    while (t25 > safeTarget && t25 > 0) {
      final next = apply25PercentBoost(t25);
      c25++;
      if (next == t25) break;
      t25 = next;
    }

    // 3) المزيج الأفضل: k50 من 50% أولاً ثم k25 من 25%
    var best50 = c50;
    var best25 = 0;
    var bestFinal = t50;
    var bestWaste = safeTarget >= bestFinal ? (safeTarget - bestFinal) : (1 << 30);

    var startAfter50 = currentSeconds;
    for (var k50 = 0; k50 <= c50; k50++) {
      var cur = startAfter50;
      var k25 = 0;
      while (cur > safeTarget && cur > 0) {
        final next = apply25PercentBoost(cur);
        k25++;
        if (next == cur) break;
        cur = next;
      }
      if (cur <= safeTarget) {
        final waste = safeTarget - cur;
        final totalClicks = k50 + k25;
        final bestTotal = best50 + best25;
        if (waste < bestWaste || (waste == bestWaste && totalClicks < bestTotal)) {
          bestWaste = waste;
          best50 = k50;
          best25 = k25;
          bestFinal = cur;
        }
      }
      final next50 = apply50PercentBoost(startAfter50);
      if (next50 == startAfter50) break;
      startAfter50 = next50;
    }

    return MarchSpeedupPlanResult(
      initialSeconds: currentSeconds,
      targetSeconds: safeTarget,
      clicks50Only: c50,
      finalSeconds50Only: t50,
      clicks25Only: c25,
      finalSeconds25Only: t25,
      mixClicks50: best50,
      mixClicks25: best25,
      mixFinalSeconds: bestFinal,
    );
  }

  /// تنسيق الثواني إلى صيغة وقت قياسية س:د:ث
  static String formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '00:00:00';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final hStr = hours.toString().padLeft(2, '0');
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');

    return '$hStr:$mStr:$sStr';
  }

  /// تنسيق عربي مختصر للعرض: إذا كانت الساعات = 0 لا نعرض "0 ساعة"، بل الدقائق والثواني فقط
  static String formatCompactArabic(int totalSeconds) {
    if (totalSeconds <= 0) return '00 د : 00 ث';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');
    if (hours == 0) {
      return '$mStr د : $sStr ث';
    }
    return '$hours س : $mStr د : $sStr ث';
  }
}
