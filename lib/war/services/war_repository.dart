import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/optimistic_lock_exception.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/war_models.dart';

/// واجهة تجريد لمستودع إدارة الحروب واللقطات والقوالب والخصوم (Repository Pattern) مع دعم التقسيم بهوية المستخدم وسياق المملكة
abstract class WarRepository {
  // الحروب
  Future<List<WarEntity>> getWars({String? userId, int? kingdomNumber});
  Future<WarEntity?> getWarById(String id, {String? userId, int? kingdomNumber});
  Future<void> saveWar(WarEntity war, {AppRole? callerRole, String? userId, int? kingdomNumber});
  Future<void> deleteWar(String id, {String? userId, int? kingdomNumber});

  // اللقطات
  Future<List<WarSnapshot>> getSnapshots(String warId, {String? userId});
  Future<void> saveSnapshot(WarSnapshot snapshot, {String? userId});

  // القوالب
  Future<List<WarTemplate>> getTemplates({String? userId});
  Future<void> saveTemplate(WarTemplate template, {String? userId});
  Future<void> deleteTemplate(String id, {String? userId});

  // المشاركون
  Future<List<WarParticipant>> getParticipants(String warId, {String? userId});
  Future<void> saveParticipant(WarParticipant participant, {String? userId});

  // الفترات والإدخالات
  Future<List<WarInterval>> getIntervals(String warId, {String? userId});
  Future<void> saveInterval(WarInterval interval, {String? userId});
  Future<void> generateDefaultIntervals(WarEntity war, {String? userId});
  Future<List<WarEntry>> getEntries(String warId, {String? userId});
  Future<void> saveEntry(
    WarEntry entry, {
    WarInterval? interval,
    DateTime? serverTimeUtc,
    bool isCoordinatorAction = false,
    String? userId,
  });

  // الخصوم ومسيراتهم
  Future<List<WarOpponentKingdom>> getOpponents(String warId, {String? userId});
  Future<void> saveOpponent(WarOpponentKingdom opponent, {String? userId});

  // سجل تدقيق المنسق
  Future<List<CoordinatorAuditLog>> getAuditLogs(String warId, {String? userId});
  Future<void> logCoordinatorAction(CoordinatorAuditLog log, {String? userId});

  // مرفقات المعارك (REQ-47)
  Future<List<WarAttachment>> getAttachments(String warId, {String? userId});
  Future<void> saveAttachment(WarAttachment attachment, {String? userId});
}

/// التنفيذ المحلي لمستودع الحروب الشامل عبر SharedPreferences المقسم بالمستخدم وسياق المملكة
class LocalWarRepository implements WarRepository {
  static const String _warsBaseKey = 'wars_list_v1';
  static const String _snapshotsBasePrefix = 'war_snapshots_';
  static const String _templatesBaseKey = 'war_templates_v1';
  static const String _participantsBasePrefix = 'war_participants_';
  static const String _intervalsBasePrefix = 'war_intervals_';
  static const String _entriesBasePrefix = 'war_entries_';
  static const String _opponentsBasePrefix = 'war_opponents_';
  static const String _auditLogsBasePrefix = 'war_audit_';
  static const String _attachmentsBasePrefix = 'war_attachments_';

  static const String _legacyWarsKey = 'intiqam_wars_list_v1';
  static const String _legacySnapshotsPrefix = 'intiqam_war_snapshots_';
  static const String _legacyTemplatesKey = 'intiqam_war_templates_v1';
  static const String _legacyParticipantsPrefix = 'intiqam_war_participants_';
  static const String _legacyIntervalsPrefix = 'intiqam_war_intervals_';
  static const String _legacyEntriesPrefix = 'intiqam_war_entries_';
  static const String _legacyOpponentsPrefix = 'intiqam_war_opponents_';
  static const String _legacyAuditLogsPrefix = 'intiqam_war_audit_';
  static const String _legacyAttachmentsPrefix = 'intiqam_war_attachments_';

  final StorageScopeResolver _scopeResolver;
  final SupabaseAuthService _authService;
  final ActiveKingdomService _kingdomService;

  LocalWarRepository({
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
  })  : _authService = authService ?? SupabaseAuthService.instance,
        _kingdomService = kingdomService ?? ActiveKingdomService.instance,
        _scopeResolver = scopeResolver ??
            StorageScopeResolver(
              fixedUserId: scopedUserId,
              authService: authService ?? SupabaseAuthService.instance,
            );

  int? _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber;
  }

  // ------------------------- الحروب -------------------------
  @override
  Future<List<WarEntity>> getWars({String? userId, int? kingdomNumber}) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final rawList = await _scopeResolver.readScopedKingdomStringList(
      prefs,
      _warsBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyWarsKey,
    ) ?? [];

    final list = <WarEntity>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarEntity.fromMap(map));
      } catch (_) {}
    }
    list.sort((a, b) => b.startTime.compareTo(a.startTime));
    return list;
  }

  @override
  Future<WarEntity?> getWarById(String id, {String? userId, int? kingdomNumber}) async {
    final wars = await getWars(userId: userId, kingdomNumber: kingdomNumber);
    try {
      return wars.firstWhere((w) => w.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveWar(
    WarEntity war, {
    AppRole? callerRole,
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    // التحقق الصارم من الدور المصرّح له بإنشاء أو حفظ المعارك في المملكة النشطة (RBAC Operation Guard)
    final kingdomRole = (_kingdomService.hasActiveKingdom &&
            (_kingdomService.activeKingdomNumber == effectiveKingdom ||
                effectiveKingdom == null))
        ? _kingdomService.activeRole
        : null;

    final effectiveRole = callerRole ??
        kingdomRole ??
        (_authService.isAuthenticated
            ? _authService.currentSession.primaryRole
            : null);

    if (effectiveRole != null && !RBACAuthorityManager.canCreateWar(effectiveRole)) {
      throw UnauthorizedOperationException(
        message: 'غير مصرح: لا يملك هذا الدور (${effectiveRole.name}) صلاحية إنشاء أو حفظ المعارك.',
        operation: 'saveWar',
        role: effectiveRole,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final existing = await getWars(userId: userId, kingdomNumber: effectiveKingdom);
    final filtered = existing.where((w) => w.id != war.id).toList();
    filtered.insert(0, war);
    final encoded = filtered.map((w) => jsonEncode(w.toMap())).toList();
    await _scopeResolver.writeScopedKingdomStringList(
      prefs,
      _warsBaseKey,
      encoded,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> deleteWar(String id, {String? userId, int? kingdomNumber}) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final existing = await getWars(userId: userId, kingdomNumber: effectiveKingdom);
    final filtered = existing.where((w) => w.id != id).toList();
    final encoded = filtered.map((w) => jsonEncode(w.toMap())).toList();
    await _scopeResolver.writeScopedKingdomStringList(
      prefs,
      _warsBaseKey,
      encoded,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  // ------------------------- اللقطات -------------------------
  @override
  Future<List<WarSnapshot>> getSnapshots(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_snapshotsBasePrefix$warId';
    final legacyKey = '$_legacySnapshotsPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <WarSnapshot>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarSnapshot.fromMap(map));
      } catch (_) {}
    }
    list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    return list;
  }

  @override
  Future<void> saveSnapshot(WarSnapshot snapshot, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_snapshotsBasePrefix${snapshot.warId}';
    final existing = await getSnapshots(snapshot.warId, userId: userId);
    final filtered = existing.where((s) => s.id != snapshot.id).toList();
    filtered.add(snapshot);
    final encoded = filtered.map((s) => jsonEncode(s.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- القوالب -------------------------
  @override
  Future<List<WarTemplate>> getTemplates({String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      _templatesBaseKey,
      overrideUserId: userId,
      legacyKey: _legacyTemplatesKey,
    ) ?? [];

    final list = <WarTemplate>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarTemplate.fromMap(map));
      } catch (_) {}
    }
    return list;
  }

  @override
  Future<void> saveTemplate(WarTemplate template, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await getTemplates(userId: userId);
    final filtered = existing.where((t) => t.id != template.id).toList();
    filtered.insert(0, template);
    final encoded = filtered.map((t) => jsonEncode(t.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      _templatesBaseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> deleteTemplate(String id, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await getTemplates(userId: userId);
    final filtered = existing.where((t) => t.id != id).toList();
    final encoded = filtered.map((t) => jsonEncode(t.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      _templatesBaseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- المشاركون -------------------------
  @override
  Future<List<WarParticipant>> getParticipants(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_participantsBasePrefix$warId';
    final legacyKey = '$_legacyParticipantsPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <WarParticipant>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarParticipant.fromMap(map));
      } catch (_) {}
    }
    return list;
  }

  @override
  Future<void> saveParticipant(WarParticipant participant, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_participantsBasePrefix${participant.warId}';
    final existing = await getParticipants(participant.warId, userId: userId);
    final filtered = existing.where((p) => p.id != participant.id).toList();
    filtered.add(participant);
    final encoded = filtered.map((p) => jsonEncode(p.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- الفترات والإدخالات -------------------------
  @override
  Future<List<WarInterval>> getIntervals(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_intervalsBasePrefix$warId';
    final legacyKey = '$_legacyIntervalsPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <WarInterval>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarInterval.fromMap(map));
      } catch (_) {}
    }
    list.sort((a, b) => a.intervalNumber.compareTo(b.intervalNumber));
    return list;
  }

  @override
  Future<void> saveInterval(WarInterval interval, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_intervalsBasePrefix${interval.warId}';
    final existing = await getIntervals(interval.warId, userId: userId);
    final filtered = existing.where((i) => i.id != interval.id).toList();
    filtered.add(interval);
    final encoded = filtered.map((i) => jsonEncode(i.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> generateDefaultIntervals(WarEntity war, {String? userId}) async {
    final updateCount = war.updateCount > 0 ? war.updateCount : 4;
    final totalDurationMinutes = war.durationHours * 60;
    final intervalMinutes = (totalDurationMinutes / updateCount).round();
    final graceMinutes = war.graceMinutes;

    final intervals = <WarInterval>[];
    var currentStart = war.startTime;

    for (int i = 1; i <= updateCount; i++) {
      final currentEnd = currentStart.add(Duration(minutes: intervalMinutes));
      final graceEnd = currentEnd.add(Duration(minutes: graceMinutes));
      intervals.add(WarInterval(
        id: '${war.id}_int_$i',
        warId: war.id,
        intervalNumber: i,
        openTime: currentStart,
        closeTime: currentEnd,
        graceCloseTime: graceEnd,
      ));
      currentStart = currentEnd;
    }

    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_intervalsBasePrefix${war.id}';
    final encoded = intervals.map((i) => jsonEncode(i.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<List<WarEntry>> getEntries(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_entriesBasePrefix$warId';
    final legacyKey = '$_legacyEntriesPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <WarEntry>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarEntry.fromMap(map));
      } catch (_) {}
    }
    list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    return list;
  }

  @override
  Future<void> saveEntry(
    WarEntry entry, {
    WarInterval? interval,
    DateTime? serverTimeUtc,
    bool isCoordinatorAction = false,
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_entriesBasePrefix${entry.warId}';
    final existingList = await getEntries(entry.warId, userId: userId);

    // توحيد الوقت الفعلي وفق توقيت الخادم الموحد UTC (REQ-46 / §3.1)
    final effectiveServerTimeUtc = (serverTimeUtc ?? DateTime.now()).toUtc();
    final normalizedEntry = entry.copyWith(
      recordedAt: entry.recordedAt.toUtc(),
    );

    // 1. فحص إغلاق الفترة بتوقيت الخادم UTC (Untrusted Client Clock Guard / REQ-46 §3.1)
    if (interval != null) {
      final isClosed = effectiveServerTimeUtc.isAfter(interval.graceCloseTime.toUtc());
      if (isClosed && !isCoordinatorAction && entry.entrySource != EntrySource.coordinatorOverride) {
        // إرسال متأخر بعد إغلاق الفترة: يُرفض ويعزل محلياً دون دمجه في النتائج المعتمدة
        final rejectedEntry = normalizedEntry.copyWith(
          syncStatus: EntrySyncStatus.rejectedIntervalClosed,
        );

        final filtered = existingList.where((e) => e.id != rejectedEntry.id).toList();
        filtered.add(rejectedEntry);
        final encoded = filtered.map((e) => jsonEncode(e.toMap())).toList();
        await _scopeResolver.writeScopedStringList(
          prefs,
          baseKey,
          encoded,
          overrideUserId: userId,
        );

        // توثيق الرفض في سجل التدقيق
        await logCoordinatorAction(
          CoordinatorAuditLog(
            id: 'audit_reject_${DateTime.now().millisecondsSinceEpoch}',
            warId: entry.warId,
            coordinatorId: entry.coordinatorId ?? 'system_utc_guard',
            action: 'reject_late_entry',
            targetPlayerId: entry.playerId,
            fieldChanged: 'sync_status',
            oldValue: entry.syncStatus.name,
            newValue: EntrySyncStatus.rejectedIntervalClosed.name,
            reason: 'رفض إدخال بعد إغلاق فترة الحرب بتوقيت الخادم UTC ($effectiveServerTimeUtc)',
            timestamp: effectiveServerTimeUtc,
          ),
          userId: userId,
        );
        return;
      }
    }

    // 2. فحص القفل التفاؤلي ومنع الكتابة فوق نسخة أحدث بصمت (Optimistic Locking / REQ-46 §3.1)
    final existingIndex = existingList.indexWhere((e) => e.id == entry.id);
    WarEntry toSave = normalizedEntry;

    if (existingIndex != -1) {
      final existing = existingList[existingIndex];

      // أ) وصول نسخة قديمة: رقم مراجعتها أقل من النسخة الحالية
      if (entry.revisionVersion < existing.revisionVersion) {
        await logCoordinatorAction(
          CoordinatorAuditLog(
            id: 'audit_conflict_${DateTime.now().millisecondsSinceEpoch}',
            warId: entry.warId,
            coordinatorId: entry.coordinatorId ?? 'optimistic_lock_guard',
            action: 'optimistic_lock_conflict',
            targetPlayerId: entry.playerId,
            fieldChanged: 'revision_version',
            oldValue: 'v${existing.revisionVersion}',
            newValue: 'v${entry.revisionVersion}',
            reason: 'تعارض قفل تفاؤلي: محاولة استبدال نسخة أحدث بأخرى قديمة',
            timestamp: effectiveServerTimeUtc,
          ),
          userId: userId,
        );

        throw OptimisticLockConflictException(
          message: 'تعارض في المزامنة والقفل التفاؤلي: السجل الموجود يحمل مراجعة أحدث ولا يمكن الكتابة فوقه.',
          recordId: entry.id,
          entityType: 'WarEntry',
          currentRevision: existing.revisionVersion,
          attemptedRevision: entry.revisionVersion,
          attemptedAtUtc: effectiveServerTimeUtc,
        );
      }

      // ب) تعديل متزامن يحمل نفس رقم المراجعة
      if (entry.revisionVersion == existing.revisionVersion) {
        final isExistingByCoordinator = existing.entrySource == EntrySource.coordinatorOverride ||
            (existing.coordinatorId != null && existing.coordinatorId!.isNotEmpty);
        final isIncomingByPlayer = !isCoordinatorAction && entry.entrySource != EntrySource.coordinatorOverride;

        if (isExistingByCoordinator && isIncomingByPlayer) {
          // أولوية اعتماد المنسق الصارمة مع حفظ المحاولة في التدقيق (§3.1)
          await logCoordinatorAction(
            CoordinatorAuditLog(
              id: 'audit_override_conflict_${DateTime.now().millisecondsSinceEpoch}',
              warId: entry.warId,
              coordinatorId: existing.coordinatorId ?? 'coordinator',
              action: 'coordinator_priority_enforced',
              targetPlayerId: entry.playerId,
              fieldChanged: 'army_lost',
              oldValue: 'v${existing.revisionVersion} (منسق)',
              newValue: 'v${entry.revisionVersion} (لاعب)',
              reason: 'رفض تعديل اللاعب: الأولوية لاعتماد المنسق الموثق في الحرب',
              timestamp: effectiveServerTimeUtc,
            ),
            userId: userId,
          );

          throw OptimisticLockConflictException(
            message: 'تم رفض التعديل: السجل معتمد رسمياً من المنسق ولا يمكن تعديله بالنسخة المتزامنة.',
            recordId: entry.id,
            entityType: 'WarEntry',
            currentRevision: existing.revisionVersion,
            attemptedRevision: entry.revisionVersion,
            attemptedAtUtc: effectiveServerTimeUtc,
          );
        }

        // ترقية المراجعة تلقائياً في التعديل المتسلسل المشروع
        toSave = normalizedEntry.copyWith(
          revisionVersion: existing.revisionVersion + 1,
        );
      }
    }

    final filtered = existingList.where((e) => e.id != toSave.id).toList();
    filtered.add(toSave);
    final encoded = filtered.map((e) => jsonEncode(e.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- الخصوم -------------------------
  @override
  Future<List<WarOpponentKingdom>> getOpponents(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_opponentsBasePrefix$warId';
    final legacyKey = '$_legacyOpponentsPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <WarOpponentKingdom>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarOpponentKingdom.fromMap(map));
      } catch (_) {}
    }
    return list;
  }

  @override
  Future<void> saveOpponent(WarOpponentKingdom opponent, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_opponentsBasePrefix${opponent.warId}';
    final existing = await getOpponents(opponent.warId, userId: userId);
    final filtered = existing.where((o) => o.id != opponent.id).toList();
    filtered.add(opponent);
    final encoded = filtered.map((o) => jsonEncode(o.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- سجل تدقيق المنسق -------------------------
  @override
  Future<List<CoordinatorAuditLog>> getAuditLogs(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_auditLogsBasePrefix$warId';
    final legacyKey = '$_legacyAuditLogsPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <CoordinatorAuditLog>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(CoordinatorAuditLog.fromMap(map));
      } catch (_) {}
    }
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<void> logCoordinatorAction(CoordinatorAuditLog log, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_auditLogsBasePrefix${log.warId}';
    final existing = await getAuditLogs(log.warId, userId: userId);
    existing.insert(0, log);
    final encoded = existing.map((l) => jsonEncode(l.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- مرفقات المعارك (REQ-47) -------------------------
  @override
  Future<List<WarAttachment>> getAttachments(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_attachmentsBasePrefix$warId';
    final legacyKey = '$_legacyAttachmentsPrefix$warId';

    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
      legacyKey: legacyKey,
    ) ?? [];

    final list = <WarAttachment>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarAttachment.fromMap(map));
      } catch (_) {}
    }
    list.sort((a, b) => b.uploadedAt.compareTo(a.uploadedAt));
    return list;
  }

  @override
  Future<void> saveAttachment(WarAttachment attachment, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_attachmentsBasePrefix${attachment.warId}';
    final existing = await getAttachments(attachment.warId, userId: userId);
    final filtered = existing.where((a) => a.id != attachment.id).toList();
    filtered.insert(0, attachment);
    final encoded = filtered.map((a) => jsonEncode(a.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }
}
