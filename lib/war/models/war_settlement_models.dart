import 'dart:convert';

/// معاملة استهلاك صريحة لمورد أو تسريع داخل تسوية الحرب (Consumption Transaction)
/// تطبق بدقة:
/// 1. عدم الاعتماد على افتراض 50/50 أو أي قسمة غير مثبتة.
/// 2. توثيق كل حركة خصم بمعاملة مستقلة غير قابلة للتكرار (Idempotent).
/// 3. تسجيل الحالة والقيم السابقة واللاحقة وهوية المنفذ.
class ConsumptionTransaction {
  final String id;
  final String warId;
  final String settlementId;
  final String playerId;
  final String
  itemType; // 'speedupHours', 'coins', 'wheat', 'wood', 'iron', 'silver', etc.
  final double previousValue;
  final double newValue;
  final double delta;
  final String reason;
  final String operatorId;
  final DateTime timestamp;
  final String status; // 'completed', 'reversed', 'corrected'

  const ConsumptionTransaction({
    required this.id,
    required this.warId,
    required this.settlementId,
    required this.playerId,
    required this.itemType,
    required this.previousValue,
    required this.newValue,
    required this.delta,
    required this.reason,
    required this.operatorId,
    required this.timestamp,
    this.status = 'completed',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'settlement_id': settlementId,
    'player_id': playerId,
    'item_type': itemType,
    'previous_value': previousValue,
    'new_value': newValue,
    'delta': delta,
    'reason': reason,
    'operator_id': operatorId,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'status': status,
  };

  factory ConsumptionTransaction.fromMap(Map<String, dynamic> map) {
    return ConsumptionTransaction(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      settlementId: map['settlement_id']?.toString() ?? '',
      playerId: map['player_id']?.toString() ?? '',
      itemType: map['item_type']?.toString() ?? 'unknown',
      previousValue: (map['previous_value'] as num?)?.toDouble() ?? 0.0,
      newValue: (map['new_value'] as num?)?.toDouble() ?? 0.0,
      delta: (map['delta'] as num?)?.toDouble() ?? 0.0,
      reason: map['reason']?.toString() ?? '',
      operatorId: map['operator_id']?.toString() ?? 'system',
      timestamp: map['timestamp'] != null
          ? (DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now())
                .toUtc()
          : DateTime.now().toUtc(),
      status: map['status']?.toString() ?? 'completed',
    );
  }

  String toJson() => jsonEncode(toMap());
  factory ConsumptionTransaction.fromJson(String source) =>
      ConsumptionTransaction.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );
}

/// سجل تصحيح مستقل وموثق لما بعد تسوية الحرب (War Settlement Correction Record)
/// يضمن عدم حذف سجل التسوية الأصلي، ويوثق سبب التعديل وهوية المنفذ
class WarCorrectionRecord {
  final String id;
  final String warId;
  final String settlementId;
  final String correctionType; // 'entry_adjustment', 'participant_refund', 'manual_reconciliation'
  final String reason;
  final String operatorId;
  final String affectedPlayerId;
  final Map<String, dynamic> correctionDetails;
  final DateTime timestamp;
  final List<ConsumptionTransaction> adjustmentTransactions;

  const WarCorrectionRecord({
    required this.id,
    required this.warId,
    required this.settlementId,
    required this.correctionType,
    required this.reason,
    required this.operatorId,
    required this.affectedPlayerId,
    this.correctionDetails = const {},
    required this.timestamp,
    this.adjustmentTransactions = const [],
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'settlement_id': settlementId,
    'correction_type': correctionType,
    'reason': reason,
    'operator_id': operatorId,
    'affected_player_id': affectedPlayerId,
    'correction_details': correctionDetails,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'adjustment_transactions': adjustmentTransactions
        .map((t) => t.toMap())
        .toList(),
  };

  factory WarCorrectionRecord.fromMap(Map<String, dynamic> map) {
    final rawTxs = map['adjustment_transactions'] as List<dynamic>? ?? [];
    return WarCorrectionRecord(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      settlementId: map['settlement_id']?.toString() ?? '',
      correctionType:
          map['correction_type']?.toString() ?? 'manual_reconciliation',
      reason: map['reason']?.toString() ?? '',
      operatorId: map['operator_id']?.toString() ?? 'coordinator',
      affectedPlayerId: map['affected_player_id']?.toString() ?? '',
      correctionDetails: map['correction_details'] is Map
          ? Map<String, dynamic>.from(map['correction_details'] as Map)
          : {},
      timestamp: map['timestamp'] != null
          ? (DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now())
                .toUtc()
          : DateTime.now().toUtc(),
      adjustmentTransactions: rawTxs
          .map((t) => ConsumptionTransaction.fromMap(t as Map<String, dynamic>))
          .toList(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory WarCorrectionRecord.fromJson(String source) =>
      WarCorrectionRecord.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
