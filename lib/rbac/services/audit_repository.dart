import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../models/rbac_models.dart';

/// واجهة مستودع سجل تدقيق العمليات (Append-Only Audit Repository) مع دعم التقسيم بهوية المستخدم
abstract class AuditRepository {
  Future<List<AuditLogEntry>> getAuditLogs({String? userId});
  Future<void> appendLog(AuditLogEntry entry, {String? userId});
}

/// التنفيذ المحلي لمستودع سجل التدقيق عبر SharedPreferences المقسم بالمستخدم
class LocalAuditRepository implements AuditRepository {
  static const String _auditBaseKey = 'audit_trail_v1';
  static const String _legacyAuditKey = 'intiqam_audit_trail_v1';

  final StorageScopeResolver _scopeResolver;

  LocalAuditRepository({
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
  }) : _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService ?? SupabaseAuthService.instance,
           );

  @override
  Future<List<AuditLogEntry>> getAuditLogs({String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          _auditBaseKey,
          overrideUserId: userId,
          legacyKey: _legacyAuditKey,
        ) ??
        [];

    final list = <AuditLogEntry>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(AuditLogEntry.fromMap(map));
      } catch (_) {}
    }
    // ترتيب تنازلي حسب الوقت
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<void> appendLog(AuditLogEntry entry, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getAuditLogs(userId: userId);
    // الإضافة بنمط Append-Only دون محو السجلات السابقة
    current.insert(0, entry);
    // حفظ حتى 100 عملية تدقيق محلياً
    final encoded = current
        .take(100)
        .map((e) => jsonEncode(e.toMap()))
        .toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      _auditBaseKey,
      encoded,
      overrideUserId: userId,
    );
  }
}
