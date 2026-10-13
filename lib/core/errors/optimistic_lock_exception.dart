/// استثناء القفل التفاؤلي عند حدوث تعارض في أرقام المراجعة أو محاولة الكتابة فوق بيانات أحدث (REQ-46)
class OptimisticLockConflictException implements Exception {
  final String message;
  final String recordId;
  final String entityType;
  final int currentRevision;
  final int attemptedRevision;
  final DateTime attemptedAtUtc;

  const OptimisticLockConflictException({
    required this.message,
    required this.recordId,
    required this.entityType,
    required this.currentRevision,
    required this.attemptedRevision,
    required this.attemptedAtUtc,
  });

  @override
  String toString() =>
      'OptimisticLockConflictException: $message [الكيان: $entityType, المعرف: $recordId, المراجعة الحالية: v$currentRevision, المراجعة المحاولة: v$attemptedRevision, التوقيت UTC: $attemptedAtUtc]';
}
