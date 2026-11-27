import 'package:flutter/foundation.dart';

import 'war_models.dart';

/// نوع ودقة قيمة الخاصية في تقرير الخصم
enum StatValueType {
  confirmedReport('confirmed_report', 'مؤكدة من التقرير'),
  userCorrected('user_corrected', 'معدلة يدوياً'),
  systemEstimated('system_estimated', 'تقديرية من النظام'),
  missingNotAvailable('missing', 'غير متوفرة في التقرير');

  final String key;
  final String label;
  const StatValueType(this.key, this.label);

  static StatValueType fromKey(String? key) {
    return StatValueType.values.firstWhere(
      (v) => v.key == key,
      orElse: () => StatValueType.missingNotAvailable,
    );
  }
}

/// خاصية مفردة في تقرير الخصم مع بيان نوع الدقة
@immutable
class OpponentReportStat {
  final String statKey;
  final String label;
  final double? value;
  final StatValueType valueType;

  const OpponentReportStat({
    required this.statKey,
    required this.label,
    this.value,
    this.valueType = StatValueType.missingNotAvailable,
  });

  bool get isConfirmed =>
      valueType == StatValueType.confirmedReport ||
      valueType == StatValueType.userCorrected;
  bool get isAvailable =>
      value != null && valueType != StatValueType.missingNotAvailable;

  OpponentReportStat copyWith({
    String? statKey,
    String? label,
    double? value,
    StatValueType? valueType,
  }) {
    return OpponentReportStat(
      statKey: statKey ?? this.statKey,
      label: label ?? this.label,
      value: value ?? this.value,
      valueType: valueType ?? this.valueType,
    );
  }

  Map<String, dynamic> toMap() => {
    'stat_key': statKey,
    'label': label,
    'value': value,
    'value_type': valueType.key,
  };

  factory OpponentReportStat.fromMap(Map<String, dynamic> map) {
    return OpponentReportStat(
      statKey: map['stat_key']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      value: (map['value'] as num?)?.toDouble(),
      valueType: StatValueType.fromKey(map['value_type']?.toString()),
    );
  }
}

/// التقرير الشامل لخصائص وإحصائيات الخصم المستخرج
@immutable
class OpponentCombatReport {
  final String id;
  final String warId;
  final int opponentKingdomNumber;
  final String opponentName;
  final OpponentTraits traits;
  final Map<String, OpponentReportStat> stats;
  final int? estimatedTroopsCount;
  final DateTime analyzedAt;
  final String? reviewedBy;
  final String? imageSource;
  final bool isVerifiedByCoordinator;

  const OpponentCombatReport({
    required this.id,
    required this.warId,
    required this.opponentKingdomNumber,
    required this.opponentName,
    this.traits = const OpponentTraits(),
    this.stats = const {},
    this.estimatedTroopsCount,
    required this.analyzedAt,
    this.reviewedBy,
    this.imageSource,
    this.isVerifiedByCoordinator = false,
  });

  OpponentCombatReport copyWith({
    String? id,
    String? warId,
    int? opponentKingdomNumber,
    String? opponentName,
    OpponentTraits? traits,
    Map<String, OpponentReportStat>? stats,
    int? estimatedTroopsCount,
    DateTime? analyzedAt,
    String? reviewedBy,
    String? imageSource,
    bool? isVerifiedByCoordinator,
  }) {
    return OpponentCombatReport(
      id: id ?? this.id,
      warId: warId ?? this.warId,
      opponentKingdomNumber:
          opponentKingdomNumber ?? this.opponentKingdomNumber,
      opponentName: opponentName ?? this.opponentName,
      traits: traits ?? this.traits,
      stats: stats ?? this.stats,
      estimatedTroopsCount: estimatedTroopsCount ?? this.estimatedTroopsCount,
      analyzedAt: analyzedAt ?? this.analyzedAt,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      imageSource: imageSource ?? this.imageSource,
      isVerifiedByCoordinator:
          isVerifiedByCoordinator ?? this.isVerifiedByCoordinator,
    );
  }
}

/// تشكيلة جيش مقترحة ضد الخصم
class FormationRecommendation {
  final String formationTitle;
  final double infantryRatio;
  final double cavalryRatio;
  final double archerRatio;
  final double siegeRatio;
  final double tacticalAdvantageScore; // 0.0 - 100.0
  final List<String> keyStrengths;
  final List<String> tacticalReasons;
  final List<String> riskWarnings;
  final bool isPartialData;

  const FormationRecommendation({
    required this.formationTitle,
    required this.infantryRatio,
    required this.cavalryRatio,
    required this.archerRatio,
    required this.siegeRatio,
    required this.tacticalAdvantageScore,
    this.keyStrengths = const [],
    this.tacticalReasons = const [],
    this.riskWarnings = const [],
    this.isPartialData = false,
  });

  String get infantryPercent => '${(infantryRatio * 100).toInt()}%';
  String get cavalryPercent => '${(cavalryRatio * 100).toInt()}%';
  String get archerPercent => '${(archerRatio * 100).toInt()}%';
  String get siegePercent => '${(siegeRatio * 100).toInt()}%';
}
