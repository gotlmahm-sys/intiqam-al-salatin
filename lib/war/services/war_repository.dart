import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../calculators/speedup_converter_engine.dart';
import '../../core/errors/optimistic_lock_exception.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/errors/war_settlement_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../profile/services/speedup_consumption_repository.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/war_building_objective.dart';
import '../models/war_models.dart';
import '../models/war_schedule_model.dart';
import 'war_conflict_resolution_policy.dart';
import 'war_data_migration_service.dart';

export '../models/war_building_objective.dart';

/// استثناء فشل المزامنة السحابية الصارمة (Online-First Sync Exception - REQ §2.1)
class OnlineFirstSyncException implements Exception {
  final String message;
  final dynamic cause;

  const OnlineFirstSyncException(this.message, [this.cause]);

  @override
  String toString() => message;
}

/// واجهة تجريد لمستودع إدارة الحروب واللقطات والقوالب والخصوم (Repository Pattern) مع دعم التقسيم بهوية المستخدم وسياق المملكة
abstract class WarRepository {
  // الحروب
  Future<List<WarEntity>> getWars({String? userId, int? kingdomNumber});
  Future<WarEntity?> getWarById(String id, {String? userId, int? kingdomNumber});
  Future<void> saveWar(WarEntity war, {AppRole? callerRole, String? userId, int? kingdomNumber, bool requireOnlineConfirmation = false});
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

  // المباني والأهداف التكتيكية وهجوم/دفاع القصر (REQ §5)
  Future<List<WarBuildingObjective>> getObjectives(String warId, {String? userId});
  Future<void> saveObjective(WarBuildingObjective objective, {String? userId});
  Future<void> deleteObjective(String id, {String? userId});
  Future<List<PlayerObjectiveAssignment>> getObjectiveAssignments(String warId, {String? objectiveId, String? userId});
  Future<void> assignPlayerToObjective(PlayerObjectiveAssignment assignment, {String? userId});
  Future<void> reassignPlayerObjective({
    required String assignmentId,
    required String newObjectiveId,
    ObjectiveRole? newRole,
    required String reason,
    required String reassignedBy,
    String? userId,
  });

  // الفترات والإدخالات
  Future<List<WarInterval>> getIntervals(String warId, {String? userId});
  Future<void> saveInterval(WarInterval interval, {String? userId});
  Future<void> generateDefaultIntervals(WarEntity war, {String? userId});
  Future<List<WarEntry>> getEntries(String warId, {String? userId});
  Future<List<WarEntry>> getAuthoritativeEntries(String warId, {String? userId});
  Future<void> saveEntry(
    WarEntry entry, {
    WarInterval? interval,
    DateTime? serverTimeUtc,
    bool isCoordinatorAction = false,
    String? userId,
    bool requireOnlineConfirmation = false,
  });

  Future<void> approveEntry(
    String entryId, {
    required String coordinatorId,
    String? warId,
    AppRole? callerRole,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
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

  // مراجعة واعتماد استهلاك الحرب (Settlement Lifecycle)
  Future<WarSettlementPreview> previewWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  Future<WarSettlementRecord> settleWarConsumption(
    String warId, {
    required String settledBy,
    AppRole? callerRole,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  });

  Future<WarSettlementRecord?> getWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  // جدول مواعيد حروب الممالك (Kingdom War Schedules)
  Future<List<KingdomWarSchedule>> getWarSchedules({String? kingdomId, String? userId});
  Future<void> saveWarSchedule(KingdomWarSchedule schedule, {String? userId});
  Future<void> deleteWarSchedule(String id, {String? userId});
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
  static const String _schedulesBaseKey = 'war_schedules_v1';
  static const String _objectivesBasePrefix = 'war_objectives_';
  static const String _assignmentsBasePrefix = 'war_obj_assignments_';

  static const String _legacyWarsKey = 'intiqam_wars_list_v1';
  static const String _legacySnapshotsPrefix = 'intiqam_war_snapshots_';
  static const String _legacyTemplatesKey = 'intiqam_war_templates_v1';
  static const String _legacyParticipantsPrefix = 'intiqam_war_participants_';
  static const String _legacyIntervalsPrefix = 'intiqam_war_intervals_';
  static const String _legacyEntriesPrefix = 'intiqam_war_entries_';
  static const String _legacyOpponentsPrefix = 'intiqam_war_opponents_';
  static const String _legacyAuditLogsPrefix = 'intiqam_war_audit_';
  static const String _legacyAttachmentsPrefix = 'intiqam_war_attachments_';
  static const String _legacySchedulesKey = 'intiqam_war_schedules_v1';

  static const String _settlementBasePrefix = 'war_settlement_';
  static const String _legacySettlementPrefix = 'intiqam_war_settlement_';

  final StorageScopeResolver _scopeResolver;
  final SupabaseAuthService _authService;
  final ActiveKingdomService _kingdomService;
  final PlayerProfileRepository _profileRepo;
  final SpeedupConsumptionRepository _speedupRepo;

  // قفل التزامن البرمجي لمنع محاولات الاعتماد المتزامنة للحرب
  final Set<String> _settlingWarIds = {};

  LocalWarRepository({
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
    PlayerProfileRepository? profileRepo,
    SpeedupConsumptionRepository? speedupRepo,
  })  : _authService = authService ?? SupabaseAuthService.instance,
        _kingdomService = kingdomService ?? ActiveKingdomService.instance,
        _scopeResolver = scopeResolver ??
            StorageScopeResolver(
              fixedUserId: scopedUserId,
              authService: authService ?? SupabaseAuthService.instance,
            ),
        _profileRepo = profileRepo ??
            LocalPlayerProfileRepository(
              scopeResolver: scopeResolver,
              scopedUserId: scopedUserId,
              authService: authService,
              kingdomService: kingdomService,
            ),
        _speedupRepo = speedupRepo ??
            LocalSpeedupConsumptionRepository(
              scopeResolver: scopeResolver,
              scopedUserId: scopedUserId,
              authService: authService,
              kingdomService: kingdomService,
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

    final list = WarDataMigrationService.migrateWarJsonList(
      rawList,
      fallbackKingdomNumber: effectiveKingdom,
    );
    list.sort((a, b) => b.startTime.compareTo(a.startTime));
    return list;
  }

  @override
  Future<WarEntity?> getWarById(String id, {String? userId, int? kingdomNumber}) async {
    final wars = await getWars(userId: userId, kingdomNumber: kingdomNumber);
    try {
      return wars.firstWhere((w) => w.id == id);
    } catch (_) {
      if (kingdomNumber == null) {
        final prefs = await SharedPreferences.getInstance();
        final keys = prefs.getKeys().where((k) => k.contains(_warsBaseKey) || k.contains(_legacyWarsKey));
        for (final k in keys) {
          final rawList = prefs.getStringList(k) ?? [];
          for (final raw in rawList) {
            try {
              final map = jsonDecode(raw) as Map<String, dynamic>;
              if (map['id'] == id) {
                return WarDataMigrationService.migrateWarMap(map);
              }
            } catch (_) {}
          }
        }
      }
      return null;
    }
  }

  @override
  Future<void> saveWar(
    WarEntity war, {
    AppRole? callerRole,
    String? userId,
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);

    // 1. التحقق الصارم من سياق المملكة وعدم خلط الممالك (Kingdom Isolation Guard)
    if (war.kingdomNumber != null &&
        effectiveKingdom != null &&
        war.kingdomNumber != effectiveKingdom) {
      throw KingdomMismatchException(
        message: 'رفض العملية: لا يمكن حفظ حرب للمملكة ${war.kingdomNumber} في مساحة تخزين المملكة $effectiveKingdom.',
        existingKingdomNumber: effectiveKingdom,
        incomingKingdomNumber: war.kingdomNumber,
      );
    }

    // 2. التحقق الصارم من الدور المصرّح له بإنشاء أو حفظ المعارك في المملكة النشطة (RBAC Operation Guard)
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

    // 3. فض التعارض غير الإتلافي مع حماية الاعتماد وترقية الإصدار
    final existingIndex = existing.indexWhere((w) => w.id == war.id);
    WarEntity warToSave = war;
    if (existingIndex != -1) {
      final conflictRes = WarConflictResolutionPolicy.resolveWarConflict(
        existing: existing[existingIndex],
        incoming: war,
        activeKingdomContext: effectiveKingdom,
      );
      warToSave = conflictRes.resolved;
    } else {
      warToSave = war.copyWith(
        kingdomNumber: war.kingdomNumber ?? effectiveKingdom,
        createdAt: war.createdAt ?? DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        version: war.version > 0 ? war.version : 1,
      );
    }

    final filtered = existing.where((w) => w.id != warToSave.id).toList();
    filtered.insert(0, warToSave);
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

  // ------------------------- المباني والأهداف التكتيكية (REQ §5) -------------------------
  @override
  Future<List<WarBuildingObjective>> getObjectives(String warId, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_objectivesBasePrefix$warId';
    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
    ) ?? [];

    return rawList.map((str) {
      final map = jsonDecode(str) as Map<String, dynamic>;
      return WarBuildingObjective.fromMap(map);
    }).toList();
  }

  @override
  Future<void> saveObjective(WarBuildingObjective objective, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_objectivesBasePrefix${objective.warId}';
    final list = await getObjectives(objective.warId, userId: userId);
    final idx = list.indexWhere((o) => o.id == objective.id);
    if (idx >= 0) {
      list[idx] = objective;
    } else {
      list.add(objective);
    }

    final encoded = list.map((o) => jsonEncode(o.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> deleteObjective(String id, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.contains(_objectivesBasePrefix));
    for (final k in keys) {
      final rawList = prefs.getStringList(k) ?? [];
      final filtered = <String>[];
      bool changed = false;
      for (final raw in rawList) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          if (map['id'] == id) {
            changed = true;
          } else {
            filtered.add(raw);
          }
        } catch (_) {
          filtered.add(raw);
        }
      }
      if (changed) {
        await prefs.setStringList(k, filtered);
      }
    }
  }

  @override
  Future<List<PlayerObjectiveAssignment>> getObjectiveAssignments(
    String warId, {
    String? objectiveId,
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_assignmentsBasePrefix$warId';
    final rawList = await _scopeResolver.readScopedStringList(
      prefs,
      baseKey,
      overrideUserId: userId,
    ) ?? [];

    final list = rawList.map((str) {
      final map = jsonDecode(str) as Map<String, dynamic>;
      return PlayerObjectiveAssignment.fromMap(map);
    }).toList();

    if (objectiveId != null) {
      return list.where((a) => a.objectiveId == objectiveId).toList();
    }
    return list;
  }

  @override
  Future<void> assignPlayerToObjective(
    PlayerObjectiveAssignment assignment, {
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_assignmentsBasePrefix${assignment.warId}';
    final list = await getObjectiveAssignments(assignment.warId, userId: userId);
    final idx = list.indexWhere((a) => a.id == assignment.id);
    if (idx >= 0) {
      list[idx] = assignment;
    } else {
      list.add(assignment);
    }

    final encoded = list.map((a) => jsonEncode(a.toMap())).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> reassignPlayerObjective({
    required String assignmentId,
    required String newObjectiveId,
    ObjectiveRole? newRole,
    required String reason,
    required String reassignedBy,
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.contains(_assignmentsBasePrefix));
    for (final k in keys) {
      final rawList = prefs.getStringList(k) ?? [];
      final updatedList = <String>[];
      bool changed = false;
      PlayerObjectiveAssignment? closedAssignment;

      for (final raw in rawList) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          if (map['id'] == assignmentId) {
            final old = PlayerObjectiveAssignment.fromMap(map);
            final closed = old.closeAssignment(at: DateTime.now().toUtc(), reason: reason);
            closedAssignment = closed;
            updatedList.add(jsonEncode(closed.toMap()));
            changed = true;
          } else {
            updatedList.add(raw);
          }
        } catch (_) {
          updatedList.add(raw);
        }
      }

      if (changed && closedAssignment != null) {
        final newAssignment = PlayerObjectiveAssignment(
          id: 'assign_${DateTime.now().millisecondsSinceEpoch}',
          warId: closedAssignment.warId,
          objectiveId: newObjectiveId,
          playerId: closedAssignment.playerId,
          playerName: closedAssignment.playerName,
          playerGroup: closedAssignment.playerGroup,
          assignedRole: newRole ?? closedAssignment.assignedRole,
          assignedAt: DateTime.now().toUtc(),
          assignedBy: reassignedBy,
          isActive: true,
        );
        updatedList.add(jsonEncode(newAssignment.toMap()));
        await prefs.setStringList(k, updatedList);
      }
    }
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

    final list = WarDataMigrationService.migrateEntryJsonList(
      rawList,
      fallbackKingdomNumber: _resolveKingdom(null),
    );
    list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    return list;
  }

  @override
  Future<List<WarEntry>> getAuthoritativeEntries(String warId, {String? userId}) async {
    final all = await getEntries(warId, userId: userId);
    final approved = all.where((e) =>
      e.isApproved || e.syncStatus == EntrySyncStatus.authoritativeApproved
    ).toList();

    final sourceList = approved.isNotEmpty ? approved : all.where((e) =>
      e.syncStatus != EntrySyncStatus.rejectedIntervalClosed
    ).toList();

    final Map<String, WarEntry> authoritativeMap = {};
    for (final e in sourceList) {
      final key = '${e.playerId}_${e.intervalNumber}';
      final existing = authoritativeMap[key];
      if (existing == null) {
        authoritativeMap[key] = e;
      } else {
        if (e.revisionVersion > existing.revisionVersion ||
            (e.revisionVersion == existing.revisionVersion && e.recordedAt.isAfter(existing.recordedAt))) {
          authoritativeMap[key] = e;
        }
      }
    }

    final result = authoritativeMap.values.toList();
    result.sort((a, b) {
      final cmp = a.intervalNumber.compareTo(b.intervalNumber);
      if (cmp != 0) return cmp;
      return a.recordedAt.compareTo(b.recordedAt);
    });
    return result;
  }

  @override
  Future<void> saveEntry(
    WarEntry entry, {
    WarInterval? interval,
    DateTime? serverTimeUtc,
    bool isCoordinatorAction = false,
    String? userId,
    bool requireOnlineConfirmation = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_entriesBasePrefix${entry.warId}';
    final existingList = await getEntries(entry.warId, userId: userId);

    // التحقق من صحة الكميات ومنع القيم السالبة
    if (entry.armyLost < 0 ||
        entry.armyHealed < 0 ||
        entry.armyAdded < 0 ||
        entry.speedupsUsed < 0 ||
        entry.coinsUsed < 0 ||
        entry.resourcesUsed < 0) {
      throw ArgumentError('قيم إحصائيات واستهلاك الحرب لا يمكن أن تكون سالبة.');
    }

    // التحقق من عدم إضافة استهلاك جديد لمعركة معتمدة ومقفلة نهائياً دون صلاحية منسق معتمدة
    final war = await getWarById(entry.warId, userId: userId);
    if (war != null) {
      if (war.isSettled) {
        if (!isCoordinatorAction && entry.entrySource != EntrySource.coordinatorOverride) {
          throw WarSettlementException(
            message: 'لا يمكن إضافة إدخال أو استهلاك جديد إلى معركة تم اعتماد نتائجها وخصم استهلاكها نهائياً.',
            warId: entry.warId,
          );
        }
      }

      // التحقق الصارم من سياق المملكة
      if (entry.kingdomNumber != null &&
          war.kingdomNumber != null &&
          entry.kingdomNumber != war.kingdomNumber) {
        throw KingdomMismatchException(
          message: 'تعارض سياق المملكة: لا يمكن حفظ إدخال يحمل المملكة ${entry.kingdomNumber} في حرب تنتمي للمملكة ${war.kingdomNumber}.',
          existingKingdomNumber: war.kingdomNumber,
          incomingKingdomNumber: entry.kingdomNumber,
        );
      }
    }

    // توحيد الوقت الفعلي وفق توقيت الخادم الموحد UTC (REQ-46 / §3.1)
    final effectiveServerTimeUtc = (serverTimeUtc ?? DateTime.now()).toUtc();
    final normalizedEntry = entry.copyWith(
      recordedAt: entry.recordedAt.toUtc(),
      createdAt: entry.createdAt?.toUtc() ?? entry.recordedAt.toUtc(),
      updatedAt: entry.updatedAt?.toUtc() ?? entry.recordedAt.toUtc(),
      kingdomNumber: entry.kingdomNumber ?? war?.kingdomNumber,
      kingdomId: entry.kingdomId ?? war?.kingdomId,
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

    // 2. فحص القفل التفاؤلي وفض التعارض الحبيبي غير الإتلافي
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
      }

      // ج) تطبيق سياسة الدمج الحبيبي غير الإتلافي لحفظ أي تعديل صالح
      final conflictRes = WarConflictResolutionPolicy.resolveEntryConflict(
        existing: existing,
        incoming: normalizedEntry,
        activeKingdomContext: war?.kingdomNumber,
      );

      if (conflictRes.hasConflicts) {
        for (final audit in conflictRes.overriddenFields) {
          await logCoordinatorAction(
            CoordinatorAuditLog(
              id: 'audit_field_merge_${DateTime.now().millisecondsSinceEpoch}_${audit.fieldName}',
              warId: entry.warId,
              coordinatorId: entry.coordinatorId ?? 'conflict_policy',
              action: 'conflict_field_resolved',
              targetPlayerId: entry.playerId,
              fieldChanged: audit.fieldName,
              oldValue: '${audit.oldValue}',
              newValue: '${audit.newValue}',
              reason: audit.reason,
              timestamp: effectiveServerTimeUtc,
            ),
            userId: userId,
          );
        }
      }

      toSave = conflictRes.resolved;
    } else {
      toSave = normalizedEntry;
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

  @override
  Future<void> approveEntry(
    String entryId, {
    required String coordinatorId,
    String? warId,
    AppRole? callerRole,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    final canApprove = callerRole == AppRole.owner ||
        callerRole == AppRole.kingdomOwner ||
        callerRole == AppRole.coordinator ||
        (callerRole == AppRole.assistantCoordinator &&
            (callerPermissions?.contains(AssistantPermission.reviewAndApprove) ?? false));
    if (callerRole != null && !canApprove) {
      throw UnauthorizedOperationException(
        message: 'ليس لديك صلاحية اعتماد إدخالات الحرب رسمياً.',
        operation: 'approveEntry',
        role: callerRole,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final wars = await getWars(userId: userId, kingdomNumber: kingdomNumber);
    for (final war in wars) {
      if (warId != null && war.id != warId) continue;
      final entries = await getEntries(war.id, userId: userId);
      final idx = entries.indexWhere((e) => e.id == entryId);
      if (idx != -1) {
        final target = entries[idx];
        final approved = target.copyWith(
          isApproved: true,
          approvedBy: coordinatorId,
          approvedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.authoritativeApproved,
          revisionVersion: target.revisionVersion + 1,
        );
        entries[idx] = approved;
        final baseKey = '$_entriesBasePrefix${war.id}';
        final encoded = entries.map((e) => jsonEncode(e.toMap())).toList();
        await _scopeResolver.writeScopedStringList(
          prefs,
          baseKey,
          encoded,
          overrideUserId: userId,
        );

        await logCoordinatorAction(
          CoordinatorAuditLog(
            id: 'audit_approve_${DateTime.now().millisecondsSinceEpoch}',
            warId: war.id,
            coordinatorId: coordinatorId,
            action: 'approve_entry_authoritative',
            targetPlayerId: target.playerId,
            fieldChanged: 'is_approved',
            oldValue: 'false',
            newValue: 'true',
            reason: 'اعتماد رسمي لإدخال الفترة #${target.intervalNumber}',
            timestamp: DateTime.now().toUtc(),
          ),
          userId: userId,
        );
        return;
      }
    }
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

  // ------------------------- دورة اعتماد استهلاك الحرب -------------------------

  @override
  Future<WarSettlementPreview> previewWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final war = await getWarById(warId, userId: userId, kingdomNumber: effectiveKingdom);
    if (war == null) {
      throw WarSettlementException(
        message: 'المعركة غير موجودة.',
        warId: warId,
      );
    }

    final participants = await getParticipants(warId, userId: userId);
    final entries = await getEntries(warId, userId: userId);
    final speedupRecords = await _speedupRepo.getWarConsumptionRecords(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    double totalSpeedupHours = 0.0;
    double totalResourcesMillions = 0.0;
    bool canSettle = true;
    String? warning;
    final details = <ParticipantSettlementDetail>[];

    for (final p in participants) {
      final pEntries = entries.where((e) => e.playerId == p.playerId).toList();
      final pSpeedupRecords = speedupRecords.where((r) => r.userId == p.playerId).toList();

      final speedupsFromRecords = pSpeedupRecords.fold<double>(0.0, (sum, r) => sum + r.totalHours);
      final speedupsFromEntries = pEntries.fold<double>(0.0, (sum, e) => sum + e.speedupsUsed);
      final pSpeedupHours = speedupsFromRecords > 0 ? speedupsFromRecords : speedupsFromEntries;
      final pResourcesMillions = pEntries.fold<double>(0.0, (sum, e) => sum + e.resourcesUsed);

      totalSpeedupHours += pSpeedupHours;
      totalResourcesMillions += pResourcesMillions;

      final profile = await _profileRepo.getProfile(
        userId: p.playerId,
        kingdomNumber: effectiveKingdom,
      );

      final preSpeedupHours = profile.speedups.totalHours;
      final preResourcesDirect = profile.resources.wheat.direct + profile.resources.wood.direct;
      final preResourcesTotal = profile.resources.wheat.availableTotal + profile.resources.wood.availableTotal;

      bool hasShortage = false;
      final shortageList = <String>[];

      // فحص كفاية التسريعات
      if (war.warType.usesSpeedups && pSpeedupHours > 0) {
        if (preSpeedupHours < pSpeedupHours) {
          hasShortage = true;
          shortageList.add('عجز تسريع: مطلوب ${pSpeedupHours.toStringAsFixed(1)}س والمتاح ${preSpeedupHours.toStringAsFixed(1)}س');
        }
      }

      // فحص كفاية الموارد
      if (war.warType.usesResources && pResourcesMillions > 0) {
        final reqTotal = pResourcesMillions * 1000000.0;
        if (preResourcesTotal < reqTotal) {
          hasShortage = true;
          shortageList.add('عجز موارد: مطلوب ${pResourcesMillions.toStringAsFixed(1)}M والمتاح ${(preResourcesTotal / 1000000.0).toStringAsFixed(1)}M');
        }
      }

      final postSpeedupHours = (preSpeedupHours - pSpeedupHours).clamp(0.0, double.infinity);
      final postResourcesDirect = (preResourcesDirect - (pResourcesMillions * 1000000.0)).clamp(0.0, double.infinity);

      if (hasShortage) {
        canSettle = false;
        warning = 'يوجد نقص في رصيد بعض المشاركين، لا يمكن إتمام الخصم بالحالة الحالية.';
      }

      details.add(ParticipantSettlementDetail(
        playerId: p.playerId,
        playerName: p.playerName,
        speedupHoursConsumed: pSpeedupHours,
        resourcesConsumedMillions: pResourcesMillions,
        preSpeedupHours: preSpeedupHours,
        postSpeedupHours: postSpeedupHours,
        preResourcesDirect: preResourcesDirect,
        postResourcesDirect: postResourcesDirect,
        hasShortage: hasShortage,
        shortageDetails: shortageList.isNotEmpty ? shortageList.join('، ') : null,
      ));
    }

    return WarSettlementPreview(
      warId: war.id,
      warTitle: war.title,
      warType: war.warType,
      isSettled: war.isSettled,
      settlementId: war.settlementId,
      settledAt: war.settledAt,
      totalSpeedupHours: totalSpeedupHours,
      totalResourcesMillions: totalResourcesMillions,
      participantDetails: details,
      canSettle: canSettle && !war.isSettled,
      settlementWarning: warning,
    );
  }

  @override
  Future<WarSettlementRecord> settleWarConsumption(
    String warId, {
    required String settledBy,
    AppRole? callerRole,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);

    // 1. فحص قفل التزامن البرمجي لمنع التكرار المتزامن (Concurrency Mutex)
    if (_settlingWarIds.contains(warId)) {
      throw ConcurrentSettlementException(
        message: 'عملية الاعتماد قيد التنفيذ حالياً، يرجى الانتظار.',
        warId: warId,
      );
    }
    _settlingWarIds.add(warId);

    try {
      // 2. التحقق من وجود المعركة وحالتها
      final war = await getWarById(warId, userId: userId, kingdomNumber: effectiveKingdom);
      if (war == null) {
        throw WarSettlementException(message: 'المعركة غير موجودة.', warId: warId);
      }

      final deterministicSettlementId = 'settle_${war.id}';

      // 3. التحقق من عدم تكرار الاعتماد (Idempotency Protection)
      if (war.isSettled) {
        final existingSettlement = await getWarSettlement(warId, userId: userId, kingdomNumber: effectiveKingdom);
        if (existingSettlement != null) {
          return existingSettlement;
        }
      }

      final existingRecord = await getWarSettlement(warId, userId: userId, kingdomNumber: effectiveKingdom);
      if (existingRecord != null) {
        return existingRecord;
      }

      // 4. التحقق الصارم من الصلاحيات (RBAC Check)
      final kingdomRole = (_kingdomService.hasActiveKingdom &&
              (_kingdomService.activeKingdomNumber == effectiveKingdom ||
                  effectiveKingdom == null))
          ? _kingdomService.activeRole
          : null;

      final effectiveRole = callerRole ??
          kingdomRole ??
          (_authService.isAuthenticated
              ? _authService.currentSession.primaryRole
              : AppRole.player);

      final hasPermission = effectiveRole == AppRole.kingdomOwner ||
          effectiveRole == AppRole.coordinator ||
          (effectiveRole == AppRole.assistantCoordinator &&
              (callerPermissions?.contains(AssistantPermission.reviewAndApprove) ?? false));

      if (!hasPermission) {
        throw UnauthorizedOperationException(
          message: 'غير مصرح: لا يملك هذا الدور (${effectiveRole.name}) صلاحية اعتماد نتائج الحرب وخصم الاستهلاك.',
          operation: 'settleWarConsumption',
          role: effectiveRole,
        );
      }

      // 5. حساب المعاينة والتأكد من عدم وجود عجز غير مسموح به
      final preview = await previewWarSettlement(warId, userId: userId, kingdomNumber: effectiveKingdom);
      if (!preview.canSettle && preview.participantDetails.any((p) => p.hasShortage)) {
        final shortageDetail = preview.participantDetails.firstWhere((p) => p.hasShortage);
        throw InsufficientInventoryException(
          message: 'تعذر الاعتماد: رصيد المشارك (${shortageDetail.playerName}) غير كافٍ لخصم الاستهلاك الفعلي.',
          warId: warId,
          playerId: shortageDetail.playerId,
          resourceType: 'resources_or_speedups',
          requiredAmount: shortageDetail.speedupHoursConsumed,
          availableAmount: shortageDetail.preSpeedupHours,
          details: shortageDetail.shortageDetails,
        );
      }

      final settledAt = DateTime.now().toUtc();

      // 6. تطبيق الخصم الفعلي على المخزون الأساسي لكل مشارك (مع الحفاظ الصارم على أعداد الجيش دون أدنى تعديل)
      for (final detail in preview.participantDetails) {
        final profile = await _profileRepo.getProfile(
          userId: detail.playerId,
          kingdomNumber: effectiveKingdom,
        );

        var updatedSpeedups = profile.speedups;
        var updatedResources = profile.resources;

        // خصم التسريعات إذا كان نوع الحرب يستهلكها
        if (war.warType.usesSpeedups && detail.speedupHoursConsumed > 0) {
          final targetMinutes = (detail.speedupHoursConsumed * 60).round();
          final availableMap = {
            'm1': updatedSpeedups.m1,
            'm5': updatedSpeedups.m5,
            'm15': updatedSpeedups.m15,
            'm30': updatedSpeedups.m30,
            'h1': updatedSpeedups.h1,
            'h2': updatedSpeedups.h2,
            'h8': updatedSpeedups.h8,
            'h12': updatedSpeedups.h12,
            'h24': updatedSpeedups.h24,
            'boxes2h': updatedSpeedups.boxes2h,
          };

          final allocation = SpeedupConverterEngine.allocateOptimalSpeedups(
            targetMinutes: targetMinutes,
            availablePieces: availableMap,
          );

          updatedSpeedups = CastleSpeedupInventory(
            m1: (updatedSpeedups.m1 - (allocation.piecesUsed['m1'] ?? 0)).clamp(0, 999999999),
            m5: (updatedSpeedups.m5 - (allocation.piecesUsed['m5'] ?? 0)).clamp(0, 999999999),
            m15: (updatedSpeedups.m15 - (allocation.piecesUsed['m15'] ?? 0)).clamp(0, 999999999),
            m30: (updatedSpeedups.m30 - (allocation.piecesUsed['m30'] ?? 0)).clamp(0, 999999999),
            h1: (updatedSpeedups.h1 - (allocation.piecesUsed['h1'] ?? 0)).clamp(0, 999999999),
            h2: (updatedSpeedups.h2 - (allocation.piecesUsed['h2'] ?? 0)).clamp(0, 999999999),
            h8: (updatedSpeedups.h8 - (allocation.piecesUsed['h8'] ?? 0)).clamp(0, 999999999),
            h12: (updatedSpeedups.h12 - (allocation.piecesUsed['h12'] ?? 0)).clamp(0, 999999999),
            h24: (updatedSpeedups.h24 - (allocation.piecesUsed['h24'] ?? 0)).clamp(0, 999999999),
            boxes2h: (updatedSpeedups.boxes2h - (allocation.piecesUsed['boxes2h'] ?? 0)).clamp(0, 999999999),
          );
        }

        // خصم الموارد إذا كان نوع الحرب يستهلكها (مناصفة بين القمح والخشب كعلاج قياسي)
        if (war.warType.usesResources && detail.resourcesConsumedMillions > 0) {
          final halfTotal = (detail.resourcesConsumedMillions * 1000000.0) / 2.0;

          // خصم القمح
          var wheatDirect = profile.resources.wheat.direct;
          var wheatBag = profile.resources.wheat.bag;
          if (wheatDirect >= halfTotal) {
            wheatDirect -= halfTotal;
          } else {
            final remaining = halfTotal - wheatDirect;
            wheatDirect = 0.0;
            wheatBag = (wheatBag - remaining).clamp(0.0, double.infinity);
          }

          // خصم الخشب
          var woodDirect = profile.resources.wood.direct;
          var woodBag = profile.resources.wood.bag;
          if (woodDirect >= halfTotal) {
            woodDirect -= halfTotal;
          } else {
            final remaining = halfTotal - woodDirect;
            woodDirect = 0.0;
            woodBag = (woodBag - remaining).clamp(0.0, double.infinity);
          }

          updatedResources = CastleResourceInventory(
            wheat: ResourceBalance(direct: wheatDirect, bag: wheatBag, boxes: profile.resources.wheat.boxes),
            wood: ResourceBalance(direct: woodDirect, bag: woodBag, boxes: profile.resources.wood.boxes),
            iron: profile.resources.iron,
            silver: profile.resources.silver,
            crystal: profile.resources.crystal,
            meteor: profile.resources.meteor,
            antidote: profile.resources.antidote,
          );
        }

        // حفظ المخزون المعدل مع الحفاظ التام والصارم على أعداد الجيش (profile.troops دون أي تعديل)
        final updatedProfile = profile.copyWith(
          speedups: updatedSpeedups,
          resources: updatedResources,
          troops: profile.troops, // الجيش الأساسي غير معدل إطلاقاً!
          updatedAt: DateTime.now(),
        );

        await _profileRepo.saveProfile(
          updatedProfile,
          userId: detail.playerId,
          kingdomNumber: effectiveKingdom,
        );
      }

      // 7. اعتماد وتحديث سجلات استهلاك التسريعات المرتبطة بالحرب
      await _speedupRepo.markWarRecordsSettled(
        warId,
        settlementId: deterministicSettlementId,
        settledAt: settledAt,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );

      // 8. إنشاء وحفظ سجل الاعتماد والخصم الدائم (WarSettlementRecord)
      final settlementRecord = WarSettlementRecord(
        id: deterministicSettlementId,
        warId: war.id,
        kingdomNumber: effectiveKingdom,
        settledBy: settledBy,
        settledAt: settledAt,
        totalSpeedupHours: preview.totalSpeedupHours,
        totalResourcesMillions: preview.totalResourcesMillions,
        participantDetails: preview.participantDetails,
        notes: 'تم اعتماد نتائج الحرب وخصم الاستهلاك بنجاح بواسطة $settledBy',
      );

      final prefs = await SharedPreferences.getInstance();
      final settlementKey = '$_settlementBasePrefix$warId';
      await _scopeResolver.writeScopedKingdomString(
        prefs,
        settlementKey,
        jsonEncode(settlementRecord.toMap()),
        kingdomNumber: effectiveKingdom,
        overrideUserId: userId,
      );

      // 9. تحديث حالة الحرب إلى معتمدة ومجمدة
      final updatedWar = war.copyWith(
        status: WarStatus.finished,
        isSettled: true,
        settlementId: deterministicSettlementId,
        settledAt: settledAt,
        settledBy: settledBy,
      );
      await saveWar(updatedWar, callerRole: effectiveRole, userId: userId, kingdomNumber: effectiveKingdom);

      // 10. توثيق العملية في سجل التدقيق
      await logCoordinatorAction(
        CoordinatorAuditLog(
          id: 'log_settle_${settledAt.millisecondsSinceEpoch}',
          warId: war.id,
          coordinatorId: settledBy,
          action: 'settle_war_consumption',
          targetPlayerId: 'all_participants',
          fieldChanged: 'is_settled',
          oldValue: 'false',
          newValue: 'true [id: $deterministicSettlementId]',
          reason: 'اعتماد نتائج الحرب وخصم الاستهلاك الفعلي من المخزون الأساسي مرة واحدة فقط',
          timestamp: settledAt,
        ),
        userId: userId,
      );

      return settlementRecord;
    } finally {
      _settlingWarIds.remove(warId);
    }
  }

  @override
  Future<WarSettlementRecord?> getWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final settlementKey = '$_settlementBasePrefix$warId';
    final legacyKey = '$_legacySettlementPrefix$warId';

    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      settlementKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: legacyKey,
    );

    if (raw == null || raw.trim().isEmpty) return null;

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return WarSettlementRecord.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<KingdomWarSchedule>> getWarSchedules({String? kingdomId, String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedString(
      prefs,
      _schedulesBaseKey,
      overrideUserId: userId,
      legacyKey: _legacySchedulesKey,
    );
    if (raw == null || raw.trim().isEmpty) return [];

    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final schedules = list
          .map((item) => KingdomWarSchedule.fromMap(item as Map<String, dynamic>))
          .toList();
      if (kingdomId != null && kingdomId.isNotEmpty) {
        return schedules.where((s) => s.kingdomId == kingdomId).toList();
      }
      return schedules;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> saveWarSchedule(KingdomWarSchedule schedule, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getWarSchedules(userId: userId);
    final idx = all.indexWhere((s) => s.id == schedule.id);
    if (idx >= 0) {
      all[idx] = schedule;
    } else {
      all.add(schedule);
    }
    final jsonStr = jsonEncode(all.map((s) => s.toMap()).toList());
    await _scopeResolver.writeScopedString(
      prefs,
      _schedulesBaseKey,
      jsonStr,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> deleteWarSchedule(String id, {String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getWarSchedules(userId: userId);
    all.removeWhere((s) => s.id == id);
    final jsonStr = jsonEncode(all.map((s) => s.toMap()).toList());
    await _scopeResolver.writeScopedString(
      prefs,
      _schedulesBaseKey,
      jsonStr,
      overrideUserId: userId,
    );
  }
}


