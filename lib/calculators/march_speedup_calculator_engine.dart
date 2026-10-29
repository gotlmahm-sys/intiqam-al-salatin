import 'dart:math' as math;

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

/// محرك حساب تسريعات المسيرة والمسافات
class MarchSpeedupCalculatorEngine {
  /// تطبيق ضغطة تسريع 25% على الثواني المتبقية (تقريب إلى أقرب ثانية كاملة)
  static int apply25PercentBoost(int currentSeconds) {
    if (currentSeconds <= 0) return 0;
    // إنقاص 25% يعني بقاء 75%
    return (currentSeconds * 0.75).round();
  }

  /// تطبيق ضغطة تسريع 50% على الثواني المتبقية (تقريب إلى أقرب ثانية كاملة)
  static int apply50PercentBoost(int currentSeconds) {
    if (currentSeconds <= 0) return 0;
    // إنقاص 50% يعني بقاء 50%
    return (currentSeconds * 0.50).round();
  }

  /// حساب وقت الوصول المتوقع بدقة بالثواني
  static DateTime calculateArrivalTime({
    required int secondsRemaining,
    DateTime? fromTimeUtc,
  }) {
    final baseTime = fromTimeUtc ?? DateTime.now().toUtc();
    return baseTime.add(Duration(seconds: secondsRemaining));
  }

  /// حساب المسافة والزمن التقديري بين نقطتين إحداثيتين
  /// [secondsPerTile]: الثواني المستغرقة لقطع بلاطة واحدة بالسرعة الافتراضية
  /// [speedBonusPercent]: نسبة زيادة سرعة المسيرة (مثلاً 50% = 0.50)
  static ({double distance, int marchDurationSeconds}) calculateCoordinateMarch({
    required int x1,
    required int y1,
    required int x2,
    required int y2,
    double secondsPerTile = 3.0,
    double speedBonusPercent = 0.0,
  }) {
    final dx = (x2 - x1).toDouble();
    final dy = (y2 - y1).toDouble();
    final distance = math.sqrt(dx * dx + dy * dy);

    final effectiveSpeedMultiplier = 1.0 + (speedBonusPercent / 100.0).clamp(0.0, 10.0);
    final totalSeconds = (distance * secondsPerTile / effectiveSpeedMultiplier).round();

    return (
      distance: double.parse(distance.toStringAsFixed(2)),
      marchDurationSeconds: totalSeconds,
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
}
