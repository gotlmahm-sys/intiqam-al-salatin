import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../rbac/models/rbac_models.dart';

/// سجل تغيير موحّد لبيانات اللاعب (يُحفظ بنطاق المستخدم والمملكة مع عزل Owner)
class PlayerDataChangeAuditEntry {
  final String id;
  final String enteredByUserId;
  final String editedByUserId;
  final DateTime editedAtUtc;
  final String fieldKey;
  final String? previousValue;
  final String? newValue;
  final String changeSource; // player_ui | coordinator_review | cloud_sync
  final String context; // general | war
  final String? reason;
  final int dataVersion;

  const PlayerDataChangeAuditEntry({
    required this.id,
    required this.enteredByUserId,
    required this.editedByUserId,
    required this.editedAtUtc,
    required this.fieldKey,
    this.previousValue,
    this.newValue,
    required this.changeSource,
    this.context = 'general',
    this.reason,
    required this.dataVersion,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'entered_by_user_id': enteredByUserId,
    'edited_by_user_id': editedByUserId,
    'edited_at_utc': editedAtUtc.toIso8601String(),
    'field_key': fieldKey,
    'previous_value': previousValue,
    'new_value': newValue,
    'change_source': changeSource,
    'context': context,
    'reason': reason,
    'data_version': dataVersion,
  };

  factory PlayerDataChangeAuditEntry.fromMap(Map<String, dynamic> map) {
    return PlayerDataChangeAuditEntry(
      id: map['id']?.toString() ?? '',
      enteredByUserId: map['entered_by_user_id']?.toString() ?? '',
      editedByUserId: map['edited_by_user_id']?.toString() ?? '',
      editedAtUtc:
          DateTime.tryParse(map['edited_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      fieldKey: map['field_key']?.toString() ?? '',
      previousValue: map['previous_value']?.toString(),
      newValue: map['new_value']?.toString(),
      changeSource: map['change_source']?.toString() ?? 'player_ui',
      context: map['context']?.toString() ?? 'general',
      reason: map['reason']?.toString(),
      dataVersion: (map['data_version'] as num?)?.toInt() ?? 1,
    );
  }
}

/// خدمة سجل التغييرات الفعلية على بيانات اللاعب (تحفظ null مقابل 0 وتعزل Owner)
class PlayerDataAuditService {
  static const String _baseKey = 'player_data_change_audit_v1';

  final StorageScopeResolver _scopeResolver;

  PlayerDataAuditService({StorageScopeResolver? scopeResolver})
    : _scopeResolver = scopeResolver ?? StorageScopeResolver();

  Future<void> recordChange(
    PlayerDataChangeAuditEntry entry, {
    String? userId,
    int? kingdomNumber,
  }) async {
    // لا تسجل تغييراً إذا لم تتغير القيمة فعلياً
    if (entry.previousValue == entry.newValue) return;
    final prefs = await SharedPreferences.getInstance();
    final existing = await _readRaw(
      prefs,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    existing.insert(0, entry);
    if (existing.length > 1000) {
      existing.removeRange(1000, existing.length);
    }
    final key = _scopeResolver.buildKingdomKey(
      _baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    await prefs.setString(
      key,
      jsonEncode(existing.map((e) => e.toMap()).toList()),
    );
  }

  /// استرجاع سجل التغييرات مع منع Owner من الاطلاع على بيانات القلاع الخاصة
  Future<List<PlayerDataChangeAuditEntry>> getChanges({
    required AppRole callerRole,
    String? userId,
    int? kingdomNumber,
  }) async {
    if (callerRole == AppRole.owner) {
      throw const UnauthorizedOperationException(
        operation: 'read_player_data_audit',
        role: AppRole.owner,
        message:
            'محظور: مالك النظام (Owner) معزول عن سجل تغييرات مخزون القلاع الخاص باللاعبين.',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    return _readRaw(prefs, userId: userId, kingdomNumber: kingdomNumber);
  }

  Future<List<PlayerDataChangeAuditEntry>> _readRaw(
    SharedPreferences prefs, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final key = _scopeResolver.buildKingdomKey(
      _baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map(
            (e) => PlayerDataChangeAuditEntry.fromMap(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }
}
