import '../../rbac/models/rbac_models.dart';

/// استثناء رفض العملية لعدم امتلاك الدور أو الصلاحية المعتمدة (RBAC Security Guard)
class UnauthorizedOperationException implements Exception {
  final String message;
  final String operation;
  final AppRole? role;

  const UnauthorizedOperationException({
    required this.message,
    required this.operation,
    this.role,
  });

  @override
  String toString() =>
      'UnauthorizedOperationException: $message [العملية: $operation, الدور: ${role?.name ?? "غير محدد"}]';
}
