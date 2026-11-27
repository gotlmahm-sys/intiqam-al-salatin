import 'package:flutter/foundation.dart';

/// أنواع الشروط التكتيكية المرتبطة بخصم الحرب
enum OpponentConditionType {
  armyThresholdExceeded('army_threshold', 'تجاوز حجم جيش الخصم حداً معيناً'),
  traitDroppedBelow(
    'trait_dropped',
    'انخفاض إحدى خاصيات الخصم (مشاة/رماة/فرسان)',
  ),
  marchLaunched('march_launched', 'إطلاق مسيرة هجومية أو حشد نحو المملكة'),
  customRule('custom_rule', 'شرط تكتيكي مخصص من المنسق');

  final String key;
  final String label;
  const OpponentConditionType(this.key, this.label);

  static OpponentConditionType fromKey(String? key) {
    return OpponentConditionType.values.firstWhere(
      (v) => v.key == key,
      orElse: () => OpponentConditionType.customRule,
    );
  }
}

/// نموذج شرط وتنبيه تكتيكي مرتبط بالخصم في الحرب
@immutable
class OpponentTacticalAlert {
  final String id;
  final String warId;
  final int opponentKingdomNumber;
  final String opponentLeaderName;
  final OpponentConditionType conditionType;
  final double thresholdValue;
  final String traitName; // 'infantry', 'archers', 'cavalry', 'total'
  final String alertMessage;
  final String suggestedAction;
  final bool isTriggered;
  final DateTime createdAt;
  final DateTime? triggeredAt;

  const OpponentTacticalAlert({
    required this.id,
    required this.warId,
    required this.opponentKingdomNumber,
    required this.opponentLeaderName,
    required this.conditionType,
    required this.thresholdValue,
    this.traitName = 'total',
    required this.alertMessage,
    required this.suggestedAction,
    this.isTriggered = false,
    required this.createdAt,
    this.triggeredAt,
  });

  OpponentTacticalAlert copyWith({
    String? id,
    String? warId,
    int? opponentKingdomNumber,
    String? opponentLeaderName,
    OpponentConditionType? conditionType,
    double? thresholdValue,
    String? traitName,
    String? alertMessage,
    String? suggestedAction,
    bool? isTriggered,
    DateTime? createdAt,
    DateTime? triggeredAt,
  }) {
    return OpponentTacticalAlert(
      id: id ?? this.id,
      warId: warId ?? this.warId,
      opponentKingdomNumber:
          opponentKingdomNumber ?? this.opponentKingdomNumber,
      opponentLeaderName: opponentLeaderName ?? this.opponentLeaderName,
      conditionType: conditionType ?? this.conditionType,
      thresholdValue: thresholdValue ?? this.thresholdValue,
      traitName: traitName ?? this.traitName,
      alertMessage: alertMessage ?? this.alertMessage,
      suggestedAction: suggestedAction ?? this.suggestedAction,
      isTriggered: isTriggered ?? this.isTriggered,
      createdAt: createdAt ?? this.createdAt,
      triggeredAt: triggeredAt ?? this.triggeredAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'opponent_kingdom_number': opponentKingdomNumber,
    'opponent_leader_name': opponentLeaderName,
    'condition_type': conditionType.key,
    'threshold_value': thresholdValue,
    'trait_name': traitName,
    'alert_message': alertMessage,
    'suggested_action': suggestedAction,
    'is_triggered': isTriggered,
    'created_at': createdAt.toUtc().toIso8601String(),
    'triggered_at': triggeredAt?.toUtc().toIso8601String(),
  };

  factory OpponentTacticalAlert.fromMap(Map<String, dynamic> map) {
    return OpponentTacticalAlert(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      opponentKingdomNumber:
          (map['opponent_kingdom_number'] as num?)?.toInt() ?? 0,
      opponentLeaderName: map['opponent_leader_name']?.toString() ?? '',
      conditionType: OpponentConditionType.fromKey(
        map['condition_type']?.toString(),
      ),
      thresholdValue: (map['threshold_value'] as num?)?.toDouble() ?? 0.0,
      traitName: map['trait_name']?.toString() ?? 'total',
      alertMessage: map['alert_message']?.toString() ?? '',
      suggestedAction: map['suggested_action']?.toString() ?? '',
      isTriggered: map['is_triggered'] as bool? ?? false,
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
                .toUtc()
          : DateTime.now().toUtc(),
      triggeredAt: map['triggered_at'] != null
          ? DateTime.tryParse(map['triggered_at'].toString())?.toUtc()
          : null,
    );
  }
}
