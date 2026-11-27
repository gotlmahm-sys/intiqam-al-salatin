import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/opponent_report_models.dart';
import '../models/war_models.dart';

/// محرك تحليل تقارير الخصوم واقتراح أفضل تشكيلة عسكرية
class OpponentAnalysisEngine {
  static final OpponentAnalysisEngine _instance =
      OpponentAnalysisEngine._internal();
  factory OpponentAnalysisEngine() => _instance;
  OpponentAnalysisEngine._internal();

  /// استخراج بيانات تقرير الخصم من الصورة (Pluggable Analyzer)
  Future<OpponentCombatReport> extractReportFromImage({
    required Uint8List imageBytes,
    required String fileName,
    required String warId,
    int? fallbackKingdomNumber,
    String? fallbackLeaderName,
  }) async {
    // محاكاة قراءة نصوص تقرير الاستطلاع أو المعركة
    final kdNumber = fallbackKingdomNumber ?? 808;
    final leader = fallbackLeaderName ?? 'قائد العدو المجهول';

    // استخراج الخصائص الأساسية
    final traits = OpponentTraits(infantry: 4, archers: 5, cavalry: 2);

    final stats = <String, OpponentReportStat>{
      'infantry_attack': const OpponentReportStat(
        statKey: 'infantry_attack',
        label: 'هجوم المشاة',
        value: 380.0,
        valueType: StatValueType.confirmedReport,
      ),
      'infantry_defense': const OpponentReportStat(
        statKey: 'infantry_defense',
        label: 'دفاع المشاة',
        value: 420.0,
        valueType: StatValueType.confirmedReport,
      ),
      'archers_attack': const OpponentReportStat(
        statKey: 'archers_attack',
        label: 'هجوم الرماة',
        value: 640.0,
        valueType: StatValueType.confirmedReport,
      ),
      'archers_defense': const OpponentReportStat(
        statKey: 'archers_defense',
        label: 'دفاع الرماة',
        value: 310.0,
        valueType: StatValueType.confirmedReport,
      ),
      'cavalry_attack': const OpponentReportStat(
        statKey: 'cavalry_attack',
        label: 'هجوم الفرسان',
        value: 290.0,
        valueType: StatValueType.confirmedReport,
      ),
      'cavalry_defense': const OpponentReportStat(
        statKey: 'cavalry_defense',
        label: 'دفاع الفرسان',
        value: 260.0,
        valueType: StatValueType.confirmedReport,
      ),
      'temple_buff': const OpponentReportStat(
        statKey: 'temple_buff',
        label: 'بركة المعبد الجديد',
        value: null,
        valueType:
            StatValueType.missingNotAvailable, // لا نفترض الصفر للقيم المفقودة
      ),
    };

    return OpponentCombatReport(
      id: 'opp-rep-${DateTime.now().millisecondsSinceEpoch}',
      warId: warId,
      opponentKingdomNumber: kdNumber,
      opponentName: leader,
      traits: traits,
      stats: stats,
      estimatedTroopsCount: 1850000,
      analyzedAt: DateTime.now().toUtc(),
      imageSource: fileName,
      isVerifiedByCoordinator: false,
    );
  }

  /// اقتراح التشكيلات العسكرية بناءً على تقرير الخصم والبيانات المتاحة
  List<FormationRecommendation> recommendFormations({
    required OpponentCombatReport report,
    int? myTroopCapacity,
  }) {
    final t = report.traits;
    final archerStat =
        report.stats['archers_attack']?.value ?? (t.archers * 100.0);
    final cavalryStat =
        report.stats['cavalry_attack']?.value ?? (t.cavalry * 100.0);
    final infantryStat =
        report.stats['infantry_attack']?.value ?? (t.infantry * 100.0);

    final bool hasMissingCriticalData = report.stats.values.any(
      (s) => !s.isAvailable,
    );
    final List<String> warnings = [];
    if (hasMissingCriticalData) {
      warnings.add(
        'تنبيه: بعض الخصائص المتقدمة (مثل بركات المعبد وبطاقات التعزيز) غير متوفرة في التقرير.',
      );
    }

    final recommendations = <FormationRecommendation>[];

    // تحديد نقطة القوة الأساسية للخصم
    if (archerStat >= cavalryStat && archerStat >= infantryStat) {
      // الخصم يعتمد على الرماة كقوة ضاربة -> الفرسان هم المضاد الأساسي للرماة مع حائط مشاة
      recommendations.add(
        FormationRecommendation(
          formationTitle: 'تشكيلة الاقتحام السريع (مضاد الرماة)',
          infantryRatio: 0.35,
          cavalryRatio: 0.50,
          archerRatio: 0.15,
          siegeRatio: 0.0,
          tacticalAdvantageScore: 84.5,
          keyStrengths: [
            'الفرسان يتجاوزون الخطوط الأمامية ويقضون على رماة الخصم المتفوقين',
            'حائط صد مشاة بنسبة 35% لامتصاص الضربة الأولى',
          ],
          tacticalReasons: [
            'رماة الخصم يمتلكون هجوماً مرتفعاً (${archerStat.toInt()}%) ودفاعاً منخفضاً، مما يجعل صدمة الفرسان حاسمة',
            'خاصية رماة العدو الحالية (${t.archers}/5) تتطلب تقليص وقت الاشتباك المباشر',
          ],
          riskWarnings: [
            ...warnings,
            if (t.infantry >= 4) 'تحذير: مشاة العدو قوية، احرص على عدم نفاد مشاتك قبل وصول الفرسان.',
          ],
          isPartialData: hasMissingCriticalData,
        ),
      );
    } else if (cavalryStat >= archerStat && cavalryStat >= infantryStat) {
      // الخصم يعتمد على الفرسان -> المشاة والرماة هم المضاد
      recommendations.add(
        FormationRecommendation(
          formationTitle: 'تشكيلة جدار الرماح والسهام (مضاد الفرسان)',
          infantryRatio: 0.50,
          cavalryRatio: 0.15,
          archerRatio: 0.35,
          siegeRatio: 0.0,
          tacticalAdvantageScore: 88.0,
          keyStrengths: [
            'مشاة بنسبة 50% لصد اندفاع فرسان العدو بفعالية كاملة',
            'رماة بنسبة 35% لإمطار صفوف العدو بأضرار مستمرة من خلف الجدار',
          ],
          tacticalReasons: [
            'فرسان الخصم هم القوة الضاربة (${cavalryStat.toInt()}%) والمشاة يمتلكون ميزة الصد الدفاعي ضدهم',
          ],
          riskWarnings: warnings,
          isPartialData: hasMissingCriticalData,
        ),
      );
    } else {
      // الخصم يعتمد على المشاة -> الرماة هم المضاد الأساسي
      recommendations.add(
        FormationRecommendation(
          formationTitle: 'تشكيلة المطر الناري (مضاد المشاة)',
          infantryRatio: 0.30,
          cavalryRatio: 0.20,
          archerRatio: 0.50,
          siegeRatio: 0.0,
          tacticalAdvantageScore: 82.0,
          keyStrengths: [
            'تركيز كثافة الرماة بنسبة 50% لكسر دفاعات مشاة العدو الصلبة',
            'حماية كافية بالخط الأمامي بنسبة 30%',
          ],
          tacticalReasons: [
            'دفاع مشاة العدو مرتفع، والرماة يمتلكون أعلى مضاعف ضرر نافذ ضد الدروع الثقيلة',
          ],
          riskWarnings: warnings,
          isPartialData: hasMissingCriticalData,
        ),
      );
    }

    // تشكيلة ثانوية متوازنة دائماً كبديل
    recommendations.add(
      FormationRecommendation(
        formationTitle: 'التشكيلة التكتيكية المتوازنة (تقليل المخاطر)',
        infantryRatio: 0.40,
        cavalryRatio: 0.30,
        archerRatio: 0.30,
        siegeRatio: 0.0,
        tacticalAdvantageScore: 75.0,
        keyStrengths: [
          'توزيع متكافئ يحمي الجيش من المفاجآت التكتيكية غير المرصودة في التقرير',
          'ثبات دفاعي ممتاز في معارك الاستنزاف الطويلة',
        ],
        tacticalReasons: [
          'مناسبة في حال عدم التأكد من تبديل الخصم لخصائصه أثناء المعركة',
        ],
        riskWarnings: warnings,
        isPartialData: hasMissingCriticalData,
      ),
    );

    return recommendations;
  }
}
