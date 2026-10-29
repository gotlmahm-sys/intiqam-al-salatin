/// استثناءات دورة حياة استهلاك موارد الحرب واعتمادها
class WarSettlementException implements Exception {
  final String message;
  final String warId;
  final String? details;

  const WarSettlementException({
    required this.message,
    required this.warId,
    this.details,
  });

  @override
  String toString() =>
      'WarSettlementException: $message [warId: $warId${details != null ? ", $details" : ""}]';
}

/// استثناء محاولة اعتماد حرب تم اعتمادها وخصم استهلاكها مسبقاً
class AlreadySettledException extends WarSettlementException {
  final String settlementId;
  final DateTime? settledAt;

  const AlreadySettledException({
    required super.message,
    required super.warId,
    required this.settlementId,
    this.settledAt,
    super.details,
  });

  @override
  String toString() =>
      'AlreadySettledException: $message [warId: $warId, settlementId: $settlementId, settledAt: $settledAt]';
}

/// استثناء عدم كفاية رصيد المخزون الأساسي للاعب عند محاولة الخصم
class InsufficientInventoryException extends WarSettlementException {
  final String playerId;
  final String resourceType;
  final double requiredAmount;
  final double availableAmount;

  const InsufficientInventoryException({
    required super.message,
    required super.warId,
    required this.playerId,
    required this.resourceType,
    required this.requiredAmount,
    required this.availableAmount,
    super.details,
  });

  @override
  String toString() =>
      'InsufficientInventoryException: $message [player: $playerId, resource: $resourceType, required: $requiredAmount, available: $availableAmount]';
}

/// استثناء عدم جاهزية الحرب للاعتماد
class WarNotReadyForSettlementException extends WarSettlementException {
  final String currentStatus;

  const WarNotReadyForSettlementException({
    required super.message,
    required super.warId,
    required this.currentStatus,
    super.details,
  });

  @override
  String toString() =>
      'WarNotReadyForSettlementException: $message [warId: $warId, status: $currentStatus]';
}

/// استثناء تضارب عمليات الاعتماد المتزامنة للحرب
class ConcurrentSettlementException extends WarSettlementException {
  const ConcurrentSettlementException({
    required super.message,
    required super.warId,
    super.details,
  });

  @override
  String toString() =>
      'ConcurrentSettlementException: $message [warId: $warId]';
}
