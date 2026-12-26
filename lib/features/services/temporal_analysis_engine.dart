import '../models/unified_feature_models.dart';

/// مخرجات التحليل الزمني الخمسة المنفصلة (القسم الرابع عشر):
/// 1. القيمة الفعلية المسجلة (recordedValue)
/// 2. التغير الفعلي (actualDelta)
/// 3. الزيادة أو الاستهلاك المؤكد (confirmedConsumptionOrGain — فقط عند توفر دليل سياقي)
/// 4. متوسط معدل التغير الحسابي بالساعة (avgChangeRatePerHour)
/// 5. التقدير المتوقع (projectedValue — يحمل علامة تقديري دائماً، ويكون null عند عدم كفاية البيانات)
class TemporalAnalysisResult {
  final String featureKey;
  final String timeAnalysisProfile;
  final double? recordedValue;
  final DateTime? recordedAtUtc;
  final double? actualDelta;
  final double? deltaDurationHours;
  final double? confirmedChange;
  final bool isConfirmedEvidence;
  final double? avgChangeRatePerHour;
  final double? projectedValue;
  final bool isEstimated;
  final int sampleCount;
  final int? lastEntryAgeMinutes;
  final String intervalRegularity; // regular | irregular | insufficient
  final String contextCompleteness; // complete | partial | missing
  final String? unavailableReason;
  final int? remainingToMax; // للخصائص من 0 إلى 5 (rate_level)

  const TemporalAnalysisResult({
    required this.featureKey,
    required this.timeAnalysisProfile,
    required this.recordedValue,
    required this.recordedAtUtc,
    this.actualDelta,
    this.deltaDurationHours,
    this.confirmedChange,
    this.isConfirmedEvidence = false,
    this.avgChangeRatePerHour,
    this.projectedValue,
    this.isEstimated = true,
    required this.sampleCount,
    this.lastEntryAgeMinutes,
    required this.intervalRegularity,
    required this.contextCompleteness,
    this.unavailableReason,
    this.remainingToMax,
  });
}

/// محرك التحليل الزمني والتقديرات الموحد حسب time_analysis_profile
class TemporalAnalysisEngine {
  static const Set<String> _evidenceChangeTypes = {
    'approved_deduction',
    'consumption',
    'training_added',
    'healing_added',
    'chest_open',
    'stock_increase',
  };

  /// تحليل سلسلة سجلات تاريخية (مرتبة زمنياً أو غير مرتبة) لميزة محددة
  static TemporalAnalysisResult analyze({
    required UnifiedFeatureSpec spec,
    required List<FeatureAuditRecord> records,
    DateTime? nowUtc,
    Duration projectionHorizon = const Duration(hours: 4),
    int minIntervalMinutesForProjection = 15,
    int maxLastAgeMinutesForProjection = 120,
  }) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    if (records.isEmpty) {
      return TemporalAnalysisResult(
        featureKey: spec.featureKey,
        timeAnalysisProfile: spec.timeAnalysisProfile,
        recordedValue: null,
        recordedAtUtc: null,
        sampleCount: 0,
        intervalRegularity: 'insufficient',
        contextCompleteness: 'missing',
        unavailableReason: 'التقدير غير متاح (لا توجد قراءات مسجلة)',
      );
    }

    final sorted = List<FeatureAuditRecord>.from(records)
      ..sort((a, b) => a.recordedAtUtc.compareTo(b.recordedAtUtc));
    final latest = sorted.last;
    final ageMin = now.difference(latest.recordedAtUtc).inMinutes.clamp(0, 999999);

    // ملف rate_level (المستويات والخصائص 0..5): لا يطبق معدل استهلاك بالساعة
    if (spec.timeAnalysisProfile == 'rate_level') {
      final delta = sorted.length >= 2
          ? latest.newValue - sorted[sorted.length - 2].newValue
          : null;
      final remaining = spec.maxValue != null
          ? (spec.maxValue!.toInt() - latest.newValue.round()).clamp(0, 999)
          : null;
      return TemporalAnalysisResult(
        featureKey: spec.featureKey,
        timeAnalysisProfile: spec.timeAnalysisProfile,
        recordedValue: latest.newValue,
        recordedAtUtc: latest.recordedAtUtc,
        actualDelta: delta,
        sampleCount: sorted.length,
        lastEntryAgeMinutes: ageMin,
        intervalRegularity: sorted.length >= 2 ? 'regular' : 'insufficient',
        contextCompleteness: 'complete',
        remainingToMax: remaining,
        unavailableReason: 'المستويات والخصائص لا يُحسب لها معدل استهلاك بالساعة',
      );
    }

    if (sorted.length < 2) {
      return TemporalAnalysisResult(
        featureKey: spec.featureKey,
        timeAnalysisProfile: spec.timeAnalysisProfile,
        recordedValue: latest.newValue,
        recordedAtUtc: latest.recordedAtUtc,
        sampleCount: sorted.length,
        lastEntryAgeMinutes: ageMin,
        intervalRegularity: 'insufficient',
        contextCompleteness: _evidenceChangeTypes.contains(latest.changeType)
            ? 'complete'
            : 'partial',
        unavailableReason: 'التقدير غير متاح (نقطة رصد واحدة فقط)',
      );
    }

    final prev = sorted[sorted.length - 2];
    final actualDelta = latest.newValue - prev.newValue;
    final deltaMinutes = latest.recordedAtUtc
        .difference(prev.recordedAtUtc)
        .inMinutes;
    final deltaHours = deltaMinutes / 60.0;

    // فحص الأدلة السياقية: لا يُسمى الانخفاض استهلاكاً مؤكداً بدون دليل سياقي
    final hasEvidence = _evidenceChangeTypes.contains(latest.changeType);
    final confirmedChange = hasEvidence ? actualDelta : null;

    double? ratePerHour;
    if (deltaMinutes >= minIntervalMinutesForProjection && deltaHours > 0) {
      ratePerHour = actualDelta / deltaHours;
    }

    // فحص كفاية البيانات وانتظامها للتقدير
    String regularity = 'regular';
    if (deltaMinutes < minIntervalMinutesForProjection) {
      regularity = 'insufficient';
    } else if (sorted.length >= 3) {
      final prevGap = prev.recordedAtUtc
          .difference(sorted[sorted.length - 3].recordedAtUtc)
          .inMinutes;
      if (prevGap > 0 &&
          (deltaMinutes > prevGap * 3 || prevGap > deltaMinutes * 3)) {
        regularity = 'irregular';
      }
    }

    double? projected;
    String? unavailableReason;
    if (ratePerHour == null || ageMin > maxLastAgeMinutesForProjection) {
      unavailableReason = 'التقدير غير متاح (البيانات قديمة أو الفاصل الزمني غير كافٍ)';
    } else {
      final rawProj =
          latest.newValue + (ratePerHour * (projectionHorizon.inMinutes / 60.0));
      projected = spec.minValue != null && rawProj < spec.minValue!
          ? spec.minValue!.toDouble()
          : rawProj;
    }

    return TemporalAnalysisResult(
      featureKey: spec.featureKey,
      timeAnalysisProfile: spec.timeAnalysisProfile,
      recordedValue: latest.newValue,
      recordedAtUtc: latest.recordedAtUtc,
      actualDelta: actualDelta,
      deltaDurationHours: deltaHours > 0 ? deltaHours : null,
      confirmedChange: confirmedChange,
      isConfirmedEvidence: hasEvidence,
      avgChangeRatePerHour: ratePerHour,
      projectedValue: projected,
      isEstimated: true,
      sampleCount: sorted.length,
      lastEntryAgeMinutes: ageMin,
      intervalRegularity: regularity,
      contextCompleteness: hasEvidence ? 'complete' : 'partial',
      unavailableReason: unavailableReason,
    );
  }
}
