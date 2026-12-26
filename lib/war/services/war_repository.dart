import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../calculators/speedup_converter_engine.dart';
import '../../core/errors/optimistic_lock_exception.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/errors/war_settlement_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../evolution/models/evolution_table_models.dart';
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
import 'offline_first_war_repository.dart';

export '../models/war_building_objective.dart';
export '../../core/errors/optimistic_lock_exception.dart';
export '../../core/errors/unauthorized_operation_exception.dart';
export '../../core/errors/war_settlement_exception.dart';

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
  Future<WarEntity?> getWarById(
    String id, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveWar(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
  });
  Future<void> deleteWar(String id, {String? userId, int? kingdomNumber});

  // اللقطات
  Future<List<WarSnapshot>> getSnapshots(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveSnapshot(
    WarSnapshot snapshot, {
    String? userId,
    int? kingdomNumber,
  });

  // القوالب
  Future<List<WarTemplate>> getTemplates({String? userId});
  Future<void> saveTemplate(WarTemplate template, {String? userId});
  Future<void> deleteTemplate(String id, {String? userId});

  // المشاركون
  Future<List<WarParticipant>> getParticipants(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveParticipant(
    WarParticipant participant, {
    String? userId,
    int? kingdomNumber,
  });

  // المباني والأهداف التكتيكية وهجوم/دفاع القصر (REQ §5)
  Future<List<WarBuildingObjective>> getObjectives(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveObjective(
    WarBuildingObjective objective, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> deleteObjective(String id, {String? userId, int? kingdomNumber});
  Future<List<PlayerObjectiveAssignment>> getObjectiveAssignments(
    String warId, {
    String? objectiveId,
    String? userId,
    int? kingdomNumber,
  });
  Future<void> assignPlayerToObjective(
    PlayerObjectiveAssignment assignment, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> reassignPlayerObjective({
    required String assignmentId,
    required String newObjectiveId,
    ObjectiveRole? newRole,
    required String reason,
    required String reassignedBy,
    String? userId,
    int? kingdomNumber,
  });

  // الفترات والإدخالات
  Future<List<WarInterval>> getIntervals(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveInterval(
    WarInterval interval, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> generateDefaultIntervals(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
  });
  Future<List<WarEntry>> getEntries(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<List<WarEntry>> getAuthoritativeEntries(
    String warId, {
    String? userId,
    int? kingdomNumber,
    bool approvedOnly = false,
  });
  Future<void> saveEntry(
    WarEntry entry, {
    WarInterval? interval,
    DateTime? serverTimeUtc,
    bool isCoordinatorAction = false,
    String? userId,
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
    Set<AssistantPermission>? callerPermissions,
    bool isAssistantExpired = false,
  });

  Future<void> approveEntry(
    String entryId, {
    required String coordinatorId,
    String? warId,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  });

  Future<void> rejectEntry(
    String entryId, {
    required String coordinatorId,
    required String reason,
    bool requestCorrection = false,
    String? warId,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  });

  Future<void> closeInterval(
    String warId,
    String intervalId, {
    required String closedBy,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  });

  Future<void> archiveWar(
    String warId, {
    required String archivedBy,
    String? userId,
    int? kingdomNumber,
  });

  // الخصوم ومسيراتهم
  Future<List<WarOpponentKingdom>> getOpponents(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveOpponent(
    WarOpponentKingdom opponent, {
    String? userId,
    int? kingdomNumber,
  });

  // سجل تدقيق المنسق
  Future<List<CoordinatorAuditLog>> getAuditLogs(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> logCoordinatorAction(
    CoordinatorAuditLog log, {
    String? userId,
    int? kingdomNumber,
  });

  // مرفقات المعارك (REQ-47)
  Future<List<WarAttachment>> getAttachments(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveAttachment(
    WarAttachment attachment, {
    String? userId,
    int? kingdomNumber,
  });

  // مراجعة واعتماد استهلاك الحرب (Settlement Lifecycle)
  Future<WarSettlementPreview> previewWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  Future<WarSettlementRecord> settleWarConsumption(
    String warId, {
    required String settledBy,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  });

  Future<WarSettlementRecord?> getWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  // تصحيح تسوية الحرب والعمليات المستقلة (Post-Settlement Correction & Transactions)
  Future<WarCorrectionRecord> correctWarSettlement({
    required String warId,
    required String settlementId,
    required String operatorId,
    required String reason,
    required String affectedPlayerId,
    Map<String, dynamic> correctionDetails = const {},
    String? userId,
    int? kingdomNumber,
  });

  Future<List<WarCorrectionRecord>> getWarCorrections(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  Future<List<ConsumptionTransaction>> getWarConsumptionTransactions(
    String warId, {
    String? userId,
    int? kingdomNumber,
  });

  // جدول مواعيد حروب الممالك (Kingdom War Schedules)
  Future<List<KingdomWarSchedule>> getWarSchedules({
    String? kingdomId,
    String? userId,
  });
  Future<void> saveWarSchedule(KingdomWarSchedule schedule, {String? userId});
  Future<void> deleteWarSchedule(String id, {String? userId});
}

/// امتداد دورة حياة حرب الممالك (Draft -> Setup -> Preview -> Approved -> Published -> Entry -> Review -> Close -> Finish -> Settlement -> Archived)
extension WarRepositoryLifecycleExt on WarRepository {
  Future<WarEntity> previewWar(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) => advanceLifecycleStage(
    warId,
    WarLifecycleStage.preview,
    userId: userId,
    kingdomNumber: kingdomNumber,
  );

  Future<WarEntity> approveWar(
    String warId, {
    required String approvedBy,
    String? userId,
    int? kingdomNumber,
  }) => advanceLifecycleStage(
    warId,
    WarLifecycleStage.approved,
    approvedBy: approvedBy,
    userId: userId,
    kingdomNumber: kingdomNumber,
  );

  Future<WarEntity> publishWar(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) => advanceLifecycleStage(
    warId,
    WarLifecycleStage.published,
    userId: userId,
    kingdomNumber: kingdomNumber,
  );

  Future<WarEntity> advanceLifecycleStage(
    String warId,
    WarLifecycleStage targetStage, {
    String? approvedBy,
    String? userId,
    int? kingdomNumber,
  }) async {
    final war = await getWarById(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war == null) {
      throw StateError('الحرب غير موجودة: $warId');
    }
    final now = DateTime.now().toUtc();
    WarStatus nextStatus = war.status;
    if (targetStage == WarLifecycleStage.entry ||
        targetStage == WarLifecycleStage.review ||
        targetStage == WarLifecycleStage.closeIntervals) {
      nextStatus = WarStatus.active;
    } else if (targetStage == WarLifecycleStage.finish ||
        targetStage == WarLifecycleStage.settlement) {
      nextStatus = WarStatus.finished;
    } else if (targetStage == WarLifecycleStage.archived) {
      nextStatus = WarStatus.archived;
    }
    final updated = war.copyWith(
      lifecycleStage: targetStage,
      status: nextStatus,
      approvedBy: targetStage == WarLifecycleStage.approved
          ? (approvedBy ?? war.approvedBy)
          : war.approvedBy,
      approvedAt: targetStage == WarLifecycleStage.approved
          ? now
          : war.approvedAt,
      publishedAt: targetStage == WarLifecycleStage.published
          ? now
          : war.publishedAt,
      updatedAt: now,
    );
    await saveWar(updated, userId: userId, kingdomNumber: kingdomNumber);
    return updated;
  }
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
  }) : _authService = authService ?? SupabaseAuthService.instance,
       _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService ?? SupabaseAuthService.instance,
           ),
       _profileRepo =
           profileRepo ??
           LocalPlayerProfileRepository(
             scopeResolver: scopeResolver,
             scopedUserId: scopedUserId,
             authService: authService,
             kingdomService: kingdomService,
           ),
       _speedupRepo =
           speedupRepo ??
           LocalSpeedupConsumptionRepository(
             scopeResolver: scopeResolver,
             scopedUserId: scopedUserId,
             authService: authService,
             kingdomService: kingdomService,
           );

  static const String _warKingdomIndexKey = 'intiqam_war_kingdom_index_v1';
  final Map<String, int> _warKingdomCache = {};

  int? _lookupWarKingdom(String warId, SharedPreferences prefs) {
    final cached = _warKingdomCache[warId];
    if (cached != null) return cached;
    final raw = prefs.getString(_warKingdomIndexKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final val = map[warId];
        if (val is int) {
          _warKingdomCache[warId] = val;
          return val;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<void> _recordWarKingdom(
    String warId,
    int kingdomNumber,
    SharedPreferences prefs,
  ) async {
    _warKingdomCache[warId] = kingdomNumber;
    final raw = prefs.getString(_warKingdomIndexKey);
    Map<String, dynamic> map = {};
    if (raw != null && raw.isNotEmpty) {
      try {
        map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    map[warId] = kingdomNumber;
    await prefs.setString(_warKingdomIndexKey, jsonEncode(map));
  }

  Future<void> _removeWarKingdom(String warId, SharedPreferences prefs) async {
    _warKingdomCache.remove(warId);
    final raw = prefs.getString(_warKingdomIndexKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        if (map.containsKey(warId)) {
          map.remove(warId);
          await prefs.setString(_warKingdomIndexKey, jsonEncode(map));
        }
      } catch (_) {}
    }
  }

  int? _resolveKingdom(
    int? kingdomNumber, {
    String? warId,
    SharedPreferences? prefs,
    bool allowActiveKingdomFallback = true,
  }) {
    if (kingdomNumber != null) return kingdomNumber;
    if (warId != null && prefs != null) {
      final indexed = _lookupWarKingdom(warId, prefs);
      if (indexed != null) return indexed;
    }
    if (allowActiveKingdomFallback) {
      return _kingdomService.activeKingdomNumber;
    }
    return null;
  }

  // ------------------------- الحروب -------------------------
  @override
  Future<List<WarEntity>> getWars({String? userId, int? kingdomNumber}) async {
    final prefs = await SharedPreferences.getInstance();
    final effectiveKingdom = _resolveKingdom(kingdomNumber, prefs: prefs);

    if (_authService.isAuthenticated) {
      if (_authService.currentSession.primaryRole == AppRole.owner) {
        return [];
      }
      if (effectiveKingdom != null &&
          (_kingdomService.hasActiveKingdom ||
              _kingdomService.availableMemberships.isNotEmpty)) {
        final role = resolveAuthoritativeWarRole(
          effectiveKingdom,
          authService: _authService,
          kingdomService: _kingdomService,
        );
        if (role == null) return [];
      }
    }

    final Map<String, WarEntity> warMap = {};

    // 1. قراءة الحروب المشتركة للمملكة إذا وُجد سياق مملكة
    if (effectiveKingdom != null) {
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        _warsBaseKey,
        effectiveKingdom,
      );
      final rawShared = prefs.getStringList(sharedKey);
      if (rawShared != null) {
        final sharedWars = WarDataMigrationService.migrateWarJsonList(
          rawShared,
          fallbackKingdomNumber: effectiveKingdom,
        );
        for (final w in sharedWars) {
          warMap[w.id] = w;
          if (w.kingdomNumber != null) {
            _warKingdomCache[w.id] = w.kingdomNumber!;
          }
        }
      }
    } else {
      // إذا لم يتم تمرير رقم مملكة محدد (استعراض عام بدون سياق مملكة أو مزامنة شاملة):
      // قراءة الحروب من جميع مفاتيح الممالك المسجلة في الفهرس المحلي
      final rawIndex = prefs.getString(_warKingdomIndexKey);
      if (rawIndex != null && rawIndex.isNotEmpty) {
        try {
          final indexMap = jsonDecode(rawIndex) as Map<String, dynamic>;
          final kingdoms = indexMap.values.whereType<int>().toSet();
          for (final kNum in kingdoms) {
            final sharedKey = _scopeResolver.buildSharedKingdomKey(
              _warsBaseKey,
              kNum,
            );
            final rawShared = prefs.getStringList(sharedKey);
            if (rawShared != null) {
              final sharedWars = WarDataMigrationService.migrateWarJsonList(
                rawShared,
                fallbackKingdomNumber: kNum,
              );
              for (final w in sharedWars) {
                warMap[w.id] = w;
                if (w.kingdomNumber != null) {
                  _warKingdomCache[w.id] = w.kingdomNumber!;
                }
              }
            }
          }
        } catch (_) {}
      }
    }

    // 2. قراءة الحروب من المفتاح المقسم بالمستخدم (للتوافق ولضمان عدم فقدان أي معركة مسجلة محلياً)
    final rawScoped =
        await _scopeResolver.readScopedKingdomStringList(
          prefs,
          _warsBaseKey,
          kingdomNumber: effectiveKingdom,
          overrideUserId: userId,
          legacyKey: _legacyWarsKey,
        ) ??
        [];

    final scopedWars = WarDataMigrationService.migrateWarJsonList(
      rawScoped,
      fallbackKingdomNumber: effectiveKingdom,
    );

    bool shouldSyncShared = false;
    for (final w in scopedWars) {
      if (w.kingdomNumber != null) {
        _warKingdomCache[w.id] = w.kingdomNumber!;
      }
      final existing = warMap[w.id];
      if (existing == null) {
        warMap[w.id] = w;
        shouldSyncShared = true;
      } else {
        if ((w.updatedAt ?? DateTime(2000)).isAfter(
              existing.updatedAt ?? DateTime(2000),
            ) ||
            w.version > existing.version) {
          warMap[w.id] = w;
          shouldSyncShared = true;
        }
      }
    }

    // مزامنة الحروب إلى المفتاح المشترك للمملكة إن استدعى الأمر
    if (effectiveKingdom != null && shouldSyncShared && warMap.isNotEmpty) {
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        _warsBaseKey,
        effectiveKingdom,
      );
      final sortedWars = warMap.values.toList()
        ..sort((a, b) => b.startTime.compareTo(a.startTime));
      final encoded = sortedWars.map((w) => jsonEncode(w.toMap())).toList();
      await prefs.setStringList(sharedKey, encoded);
    }

    // التصفية الصارمة لعزل الممالك (Strict Kingdom Isolation)
    final list = warMap.values.where((w) {
      if (effectiveKingdom != null) {
        return w.kingdomNumber == null || w.kingdomNumber == effectiveKingdom;
      }
      return true;
    }).toList();

    list.sort((a, b) => b.startTime.compareTo(a.startTime));
    return list;
  }

  Future<bool> _hasAccessToWar(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final effectiveKingdom =
        kingdomNumber ??
        _lookupWarKingdom(warId, prefs) ??
        _kingdomService.activeKingdomNumber;

    if (_authService.isAuthenticated) {
      if (_authService.currentSession.primaryRole == AppRole.owner) {
        return false;
      }
      if (effectiveKingdom != null &&
          (_kingdomService.hasActiveKingdom ||
              _kingdomService.availableMemberships.isNotEmpty)) {
        final role = resolveAuthoritativeWarRole(
          effectiveKingdom,
          authService: _authService,
          kingdomService: _kingdomService,
        );
        if (role == null) return false;
      }
    }
    final war = await getWarById(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    if (war != null) return true;

    // في حال عدم وجود كائن معركة أصل (كالبيانات التجريبية المعزولة أو الحفظ المستقل للإدخالات والسجلات)، التحقق من وجود المفاتيح محلياً
    if (kingdomNumber == null) {
      final baseEntriesKey = '$_entriesBasePrefix$warId';
      final scopedEntries = await _scopeResolver.readScopedStringList(
        prefs,
        baseEntriesKey,
        overrideUserId: userId,
      );
      if (scopedEntries != null && scopedEntries.isNotEmpty) return true;

      final baseAuditKey = '$_auditLogsBasePrefix$warId';
      final scopedAudit = await _scopeResolver.readScopedStringList(
        prefs,
        baseAuditKey,
        overrideUserId: userId,
      );
      if (scopedAudit != null && scopedAudit.isNotEmpty) return true;

      final baseSnapKey = '$_snapshotsBasePrefix$warId';
      final scopedSnap = await _scopeResolver.readScopedStringList(
        prefs,
        baseSnapKey,
        overrideUserId: userId,
      );
      if (scopedSnap != null && scopedSnap.isNotEmpty) return true;

      final basePartKey = '$_participantsBasePrefix$warId';
      final scopedPart = await _scopeResolver.readScopedStringList(
        prefs,
        basePartKey,
        overrideUserId: userId,
      );
      if (scopedPart != null && scopedPart.isNotEmpty) return true;

      final baseObjKey = '$_objectivesBasePrefix$warId';
      final scopedObj = await _scopeResolver.readScopedStringList(
        prefs,
        baseObjKey,
        overrideUserId: userId,
      );
      if (scopedObj != null && scopedObj.isNotEmpty) return true;

      final baseIntKey = '$_intervalsBasePrefix$warId';
      final scopedInt = await _scopeResolver.readScopedStringList(
        prefs,
        baseIntKey,
        overrideUserId: userId,
      );
      if (scopedInt != null && scopedInt.isNotEmpty) return true;

      final baseOppKey = '$_opponentsBasePrefix$warId';
      final scopedOpp = await _scopeResolver.readScopedStringList(
        prefs,
        baseOppKey,
        overrideUserId: userId,
      );
      if (scopedOpp != null && scopedOpp.isNotEmpty) return true;

      final baseAssignKey = '$_assignmentsBasePrefix$warId';
      final scopedAssign = await _scopeResolver.readScopedStringList(
        prefs,
        baseAssignKey,
        overrideUserId: userId,
      );
      if (scopedAssign != null && scopedAssign.isNotEmpty) return true;

      final baseAttachKey = '$_attachmentsBasePrefix$warId';
      final scopedAttach = await _scopeResolver.readScopedStringList(
        prefs,
        baseAttachKey,
        overrideUserId: userId,
      );
      if (scopedAttach != null && scopedAttach.isNotEmpty) return true;
    }
    return false;
  }

  @override
  Future<WarEntity?> getWarById(
    String id, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (kingdomNumber != null) {
      final indexedKingdom = _lookupWarKingdom(id, prefs);
      if (indexedKingdom != null && indexedKingdom != kingdomNumber) {
        // عزل الممالك الصارم: الحرب مسجلة في مملكة أخرى تختلف عن المملكة المطلوبة
        return null;
      }
    }
    final effectiveKingdom =
        kingdomNumber ??
        _lookupWarKingdom(id, prefs) ??
        _kingdomService.activeKingdomNumber;
    final wars = await getWars(userId: userId, kingdomNumber: effectiveKingdom);
    try {
      return wars.firstWhere((w) => w.id == id);
    } catch (_) {
      return null;
    }
  }

  /// تخزين حرب مجلوبة من السحابة في الكاش المحلي (محصور بمسار المزامنة المعتمد في OfflineFirstWarRepository فقط)
  Future<void> cacheRemoteWar(
    WarEntity war, {
    required Object syncAuthority,
    String? userId,
    int? kingdomNumber,
  }) async {
    if (syncAuthority is! OfflineFirstWarRepository) {
      throw const UnauthorizedOperationException(
        message:
            'غير مصرح: تخزين الحروب السحابية محصور بمسار المزامنة المعتمد فقط.',
        operation: 'cacheRemoteWar',
        role: AppRole.player,
      );
    }

    final effectiveKingdom =
        _resolveKingdom(kingdomNumber) ?? war.kingdomNumber;
    if (war.kingdomNumber != null &&
        effectiveKingdom != null &&
        war.kingdomNumber != effectiveKingdom) {
      throw KingdomMismatchException(
        message:
            'رفض العملية: لا يمكن تخزين حرب للمملكة ${war.kingdomNumber} في مساحة تخزين المملكة $effectiveKingdom.',
        existingKingdomNumber: effectiveKingdom,
        incomingKingdomNumber: war.kingdomNumber,
      );
    }

    return _persistWarInternal(
      war,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  /// استخلاص الدور المعتمد لإنشاء/حفظ المعارك من الجلسة المصادق عليها وعضوية المملكة المستهدفة
  static AppRole? resolveAuthoritativeWarRole(
    int? effectiveKingdom, {
    required SupabaseAuthService authService,
    required ActiveKingdomService kingdomService,
  }) {
    if (!authService.isAuthenticated) {
      return null;
    }

    final hasMemberships =
        kingdomService.hasActiveKingdom ||
        kingdomService.availableMemberships.isNotEmpty;

    if (hasMemberships) {
      if (effectiveKingdom != null) {
        if (kingdomService.hasActiveKingdom &&
            kingdomService.activeKingdomNumber == effectiveKingdom) {
          return kingdomService.activeRole;
        }
        final currentUserId = authService.currentSession.userId;
        for (final m in kingdomService.availableMemberships) {
          if (m.isActive &&
              m.kingdomNumber == effectiveKingdom &&
              (m.userId.isEmpty || m.userId == currentUserId)) {
            return m.roleInKingdom;
          }
        }
        // المستخدم لا يملك عضوية نشطة في المملكة المستهدفة (منع تسرب الممالك)
        return null;
      }
      return kingdomService.activeRole;
    }

    return authService.currentSession.primaryRole;
  }

  @override
  Future<void> saveWar(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
  }) async {
    if (!_authService.isAuthenticated) {
      throw const UnauthorizedOperationException(
        message: 'غير مصرح: يجب تسجيل الدخول لإنشاء أو حفظ المعارك.',
        operation: 'saveWar',
        role: AppRole.player,
      );
    }

    final effectiveKingdom =
        _resolveKingdom(kingdomNumber) ?? war.kingdomNumber;

    // 1. التحقق الصارم من سياق المملكة وعدم خلط الممالك (Kingdom Isolation Guard)
    if (war.kingdomNumber != null &&
        effectiveKingdom != null &&
        war.kingdomNumber != effectiveKingdom) {
      throw KingdomMismatchException(
        message:
            'رفض العملية: لا يمكن حفظ حرب للمملكة ${war.kingdomNumber} في مساحة تخزين المملكة $effectiveKingdom.',
        existingKingdomNumber: effectiveKingdom,
        incomingKingdomNumber: war.kingdomNumber,
      );
    }

    // 2. التحقق الصارم من الدور المصرّح له بإنشاء أو حفظ المعارك في المملكة المستهدفة (RBAC Operation Guard - Default Deny)
    final effectiveRole = resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );

    if (effectiveRole == null ||
        !RBACAuthorityManager.canCreateWar(effectiveRole)) {
      throw UnauthorizedOperationException(
        message: effectiveRole == null
            ? 'غير مصرح: يجب توفر جلسة موثوقة وعضوية مخولة في المملكة المستهدفة لإنشاء أو حفظ المعارك.'
            : 'غير مصرح: لا يملك هذا الدور (${effectiveRole.name}) صلاحية إنشاء أو حفظ المعارك.',
        operation: 'saveWar',
        role: effectiveRole ?? AppRole.player,
      );
    }

    return _persistWarInternal(
      war,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  Future<void> _persistWarInternal(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom =
        _resolveKingdom(kingdomNumber) ?? war.kingdomNumber;

    final prefs = await SharedPreferences.getInstance();
    final existing = await getWars(
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    // 2.5 التحقق الصارم من مدة السماح الإضافية (REQ §2.3)
    if (war.graceMinutes < 0) {
      throw ArgumentError(
        'مدة السماح لا يمكن أن تكون سالبة (${war.graceMinutes} دقيقة).',
      );
    }
    if (war.updateCount > 1 && war.durationHours > 0) {
      final intervalDurationMinutes =
          (war.durationHours * 60) ~/ war.updateCount;
      if (war.graceMinutes > intervalDurationMinutes) {
        throw ArgumentError(
          'مدة السماح (${war.graceMinutes} دقيقة) لا يجوز أن تتجاوز المسافة الزمنية بين الفترات ($intervalDurationMinutes دقيقة).',
        );
      }
    }

    // 2.6 التحقق الصارم من عدم تشغيل أكثر من حرب نشطة في نفس الوقت ضمن نفس المملكة (REQ §5.1)
    if (war.status == WarStatus.active) {
      final existingActive = existing
          .where((w) => w.id != war.id && w.status == WarStatus.active)
          .toList();

      if (existingActive.isNotEmpty) {
        throw SingleActiveWarException(
          message:
              'لا يُسمح بوجود أكثر من حرب نشطة في نفس الوقت داخل النطاق الإداري للمملكة ${effectiveKingdom ?? "الحالية"}. الحرب النشطة: "${existingActive.first.title}" [${existingActive.first.id}].',
          activeWarId: existingActive.first.id,
          attemptedWarId: war.id,
          kingdomNumber: effectiveKingdom,
        );
      }
    }

    // 3. فض التعارض غير الإتلافي مع حماية الاعتماد وترقية الإصدار
    final existingIndex = existing.indexWhere((w) => w.id == war.id);
    WarEntity warToSave = war;
    if (existingIndex != -1) {
      final existingWar = existing[existingIndex];
      // قفل التسوية الصارم: إذا كانت الحرب قد سويت واعتمدت، لا يمكن تعديلها إلا للترقية الأحادية إلى الأرشيف
      final isOneWayArchiveSeal =
          existingWar.isSettled &&
          existingWar.status != WarStatus.archived &&
          war.status == WarStatus.archived &&
          war.isSettled;
      if (existingWar.isSettled && !isOneWayArchiveSeal) {
        throw WarSettlementException(
          message:
              'لا يمكن تعديل الحرب [${war.id}] لأنها سُوّيت ومقفلة نهائياً (Settlement Locked). لا يُسمح بإعادة فتحها أو تعديل بياناتها.',
          warId: war.id,
        );
      }
      if (isOneWayArchiveSeal) {
        warToSave = existingWar.copyWith(
          status: WarStatus.archived,
          updatedAt: war.updatedAt ?? DateTime.now().toUtc(),
          version: existingWar.version + 1,
        );
      } else {
        final conflictRes = WarConflictResolutionPolicy.resolveWarConflict(
          existing: existingWar,
          incoming: war,
          activeKingdomContext: effectiveKingdom,
        );
        warToSave = conflictRes.resolved;
      }
    } else {
      warToSave = war.copyWith(
        kingdomNumber: war.kingdomNumber ?? effectiveKingdom,
        createdAt: war.createdAt ?? DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        version: war.version > 0 ? war.version : 1,
      );
    }

    final savedKingdom = warToSave.kingdomNumber ?? effectiveKingdom;
    if (savedKingdom != null) {
      await _recordWarKingdom(warToSave.id, savedKingdom, prefs);
    }

    final filtered = existing.where((w) => w.id != warToSave.id).toList();
    filtered.insert(0, warToSave);
    final encoded = filtered.map((w) => jsonEncode(w.toMap())).toList();

    // 4. حفظ الحرب في المفتاح المشترك للمملكة ليراها كافة أعضاء المملكة فوراً
    if (effectiveKingdom != null) {
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        _warsBaseKey,
        effectiveKingdom,
      );
      await prefs.setStringList(sharedKey, encoded);
    }

    // 5. حفظ الحرب أيضاً في النطاق المقسم بالمستخدم للتوافق
    await _scopeResolver.writeScopedKingdomStringList(
      prefs,
      _warsBaseKey,
      encoded,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> deleteWar(
    String id, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final existing = await getWars(
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    final target = existing.where((w) => w.id == id).firstOrNull;
    if (target != null && target.isSettled) {
      throw WarSettlementException(
        message:
            'لا يمكن حذف الحرب [$id] بعد تسويتها وقفلها نهائياً (Settlement Locked).',
        warId: id,
      );
    }
    await _removeWarKingdom(id, prefs);

    final filtered = existing.where((w) => w.id != id).toList();
    final encoded = filtered.map((w) => jsonEncode(w.toMap())).toList();

    if (effectiveKingdom != null) {
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        _warsBaseKey,
        effectiveKingdom,
      );
      await prefs.setStringList(sharedKey, encoded);
    }

    await _scopeResolver.writeScopedKingdomStringList(
      prefs,
      _warsBaseKey,
      encoded,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );

    // تنظيف المفاتيح المشتركة التابعة للمعركة
    await prefs.remove(_scopeResolver.buildSharedWarKey('intervals', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('participants', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('entries', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('opponents', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('snapshots', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('objectives', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('assignments', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('settlement', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('audit', id));
    await prefs.remove(_scopeResolver.buildSharedWarKey('attachments', id));
  }

  // ------------------------- اللقطات -------------------------
  @override
  Future<List<WarSnapshot>> getSnapshots(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedWarKey('snapshots', warId);
    final rawShared = prefs.getStringList(sharedKey);

    if (rawShared != null && rawShared.isNotEmpty) {
      final list = <WarSnapshot>[];
      for (final raw in rawShared) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          list.add(WarSnapshot.fromMap(map));
        } catch (_) {}
      }
      list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      return list;
    }

    final baseKey = '$_snapshotsBasePrefix$warId';
    final legacyKey = '$_legacySnapshotsPrefix$warId';

    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

    final list = <WarSnapshot>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarSnapshot.fromMap(map));
      } catch (_) {}
    }

    if (list.isNotEmpty) {
      await prefs.setStringList(sharedKey, rawList);
    }

    list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    return list;
  }

  @override
  Future<void> saveSnapshot(
    WarSnapshot snapshot, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      snapshot.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن إضافة أو تعديل لقطات لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final sharedKey = _scopeResolver.buildSharedWarKey(
      'snapshots',
      snapshot.warId,
    );
    final existing = await getSnapshots(
      snapshot.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final filtered = existing.where((s) => s.id != snapshot.id).toList();
    filtered.add(snapshot);
    final encoded = filtered.map((s) => jsonEncode(s.toMap())).toList();
    await prefs.setStringList(sharedKey, encoded);

    final baseKey = '$_snapshotsBasePrefix${snapshot.warId}';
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
    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          _templatesBaseKey,
          overrideUserId: userId,
          legacyKey: _legacyTemplatesKey,
        ) ??
        [];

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
  Future<List<WarParticipant>> getParticipants(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedWarKey('participants', warId);
    final rawShared = prefs.getStringList(sharedKey);

    if (rawShared != null && rawShared.isNotEmpty) {
      final list = <WarParticipant>[];
      for (final raw in rawShared) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          list.add(WarParticipant.fromMap(map));
        } catch (_) {}
      }
      return list;
    }

    final baseKey = '$_participantsBasePrefix$warId';
    final legacyKey = '$_legacyParticipantsPrefix$warId';

    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

    final list = <WarParticipant>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarParticipant.fromMap(map));
      } catch (_) {}
    }

    if (list.isNotEmpty) {
      await prefs.setStringList(sharedKey, rawList);
    }

    return list;
  }

  @override
  Future<void> saveParticipant(
    WarParticipant participant, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      participant.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن إضافة أو تعديل مشارك لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final sharedKey = _scopeResolver.buildSharedWarKey(
      'participants',
      participant.warId,
    );
    final existing = await getParticipants(
      participant.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final filtered = existing.where((p) => p.id != participant.id).toList();
    filtered.add(participant);
    final encoded = filtered.map((p) => jsonEncode(p.toMap())).toList();
    await prefs.setStringList(sharedKey, encoded);

    final baseKey = '$_participantsBasePrefix${participant.warId}';
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- المباني والأهداف التكتيكية (REQ §5) -------------------------
  @override
  Future<List<WarBuildingObjective>> getObjectives(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_objectivesBasePrefix$warId';
    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
        ) ??
        [];

    return rawList.map((str) {
      final map = jsonDecode(str) as Map<String, dynamic>;
      return WarBuildingObjective.fromMap(map);
    }).toList();
  }

  @override
  Future<void> saveObjective(
    WarBuildingObjective objective, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      objective.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message:
            'لا يمكن تعديل أو إضافة هدف تكتيكي لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final baseKey = '$_objectivesBasePrefix${objective.warId}';
    final list = await getObjectives(
      objective.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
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
  Future<void> deleteObjective(
    String id, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where(
      (k) => k.contains(_objectivesBasePrefix),
    );
    for (final k in keys) {
      final rawList = prefs.getStringList(k) ?? [];
      final filtered = <String>[];
      bool changed = false;
      for (final raw in rawList) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          if (map['id'] == id) {
            final warId = map['warId'] as String?;
            if (warId != null) {
              final war = await getWarById(
                warId,
                userId: userId,
                kingdomNumber: kingdomNumber,
              );
              if (war != null && war.isSettled) {
                throw WarSettlementException(
                  message:
                      'لا يمكن حذف هدف تكتيكي لمعركة مسوّاة ومقفلة نهائياً.',
                  warId: war.id,
                );
              }
            }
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
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_assignmentsBasePrefix$warId';
    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
        ) ??
        [];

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
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      assignment.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن تعيين لاعب لهدف في معركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final baseKey = '$_assignmentsBasePrefix${assignment.warId}';
    final list = await getObjectiveAssignments(
      assignment.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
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
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where(
      (k) => k.contains(_assignmentsBasePrefix),
    );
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
            final war = await getWarById(
              old.warId,
              userId: userId,
              kingdomNumber: kingdomNumber,
            );
            if (war != null && war.isSettled) {
              throw WarSettlementException(
                message: 'لا يمكن إعادة تعيين هدف للاعب في معركة مسوّاة ومقفلة نهائياً.',
                warId: war.id,
              );
            }
            final closed = old.closeAssignment(
              at: DateTime.now().toUtc(),
              reason: reason,
            );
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
  Future<List<WarInterval>> getIntervals(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedWarKey('intervals', warId);
    final rawShared = prefs.getStringList(sharedKey);

    if (rawShared != null && rawShared.isNotEmpty) {
      final list = <WarInterval>[];
      for (final raw in rawShared) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          list.add(WarInterval.fromMap(map));
        } catch (_) {}
      }
      list.sort((a, b) => a.intervalNumber.compareTo(b.intervalNumber));
      return list;
    }

    final baseKey = '$_intervalsBasePrefix$warId';
    final legacyKey = '$_legacyIntervalsPrefix$warId';

    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

    final list = <WarInterval>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarInterval.fromMap(map));
      } catch (_) {}
    }

    if (list.isNotEmpty) {
      await prefs.setStringList(sharedKey, rawList);
    }

    list.sort((a, b) => a.intervalNumber.compareTo(b.intervalNumber));
    return list;
  }

  @override
  Future<void> saveInterval(
    WarInterval interval, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      interval.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن تعديل أو إضافة فترة لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final sharedKey = _scopeResolver.buildSharedWarKey(
      'intervals',
      interval.warId,
    );
    final existing = await getIntervals(
      interval.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final filtered = existing.where((i) => i.id != interval.id).toList();
    filtered.add(interval);
    final encoded = filtered.map((i) => jsonEncode(i.toMap())).toList();
    await prefs.setStringList(sharedKey, encoded);

    final baseKey = '$_intervalsBasePrefix${interval.warId}';
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> generateDefaultIntervals(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن توليد فترات لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final updateCount = war.updateCount > 0 ? war.updateCount : 4;
    final totalDurationMinutes = war.durationHours * 60;
    final intervalMinutes = (totalDurationMinutes / updateCount).round();
    final graceMinutes = war.graceMinutes;

    final intervals = <WarInterval>[];
    var currentStart = war.startTime;

    for (int i = 1; i <= updateCount; i++) {
      final currentEnd = currentStart.add(Duration(minutes: intervalMinutes));
      final graceEnd = currentEnd.add(Duration(minutes: graceMinutes));
      intervals.add(
        WarInterval(
          id: '${war.id}_int_$i',
          warId: war.id,
          intervalNumber: i,
          openTime: currentStart,
          closeTime: currentEnd,
          graceCloseTime: graceEnd,
        ),
      );
      currentStart = currentEnd;
    }

    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedWarKey('intervals', war.id);
    final encoded = intervals.map((i) => jsonEncode(i.toMap())).toList();
    await prefs.setStringList(sharedKey, encoded);

    final baseKey = '$_intervalsBasePrefix${war.id}';
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  @override
  Future<List<WarEntry>> getEntries(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final effectiveKingdom = _resolveKingdom(
      kingdomNumber,
      warId: warId,
      prefs: prefs,
    );
    final sharedKey = _scopeResolver.buildSharedWarKey('entries', warId);
    final rawShared = prefs.getStringList(sharedKey);

    final Map<String, WarEntry> entryMap = {};

    if (rawShared != null && rawShared.isNotEmpty) {
      final sharedEntries = WarDataMigrationService.migrateEntryJsonList(
        rawShared,
        fallbackKingdomNumber: effectiveKingdom,
      );
      for (final e in sharedEntries) {
        entryMap[e.id] = e;
      }
    }

    final baseKey = '$_entriesBasePrefix$warId';
    final legacyKey = '$_legacyEntriesPrefix$warId';

    final rawScoped =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

    final scopedEntries = WarDataMigrationService.migrateEntryJsonList(
      rawScoped,
      fallbackKingdomNumber: effectiveKingdom,
    );

    bool shouldUpdateShared = false;
    for (final e in scopedEntries) {
      final existing = entryMap[e.id];
      if (existing == null) {
        entryMap[e.id] = e;
        shouldUpdateShared = true;
      } else {
        if (e.revisionVersion > existing.revisionVersion ||
            (e.revisionVersion == existing.revisionVersion &&
                e.recordedAt.isAfter(existing.recordedAt))) {
          entryMap[e.id] = e;
          shouldUpdateShared = true;
        }
      }
    }

    if (shouldUpdateShared && entryMap.isNotEmpty) {
      final encoded = entryMap.values
          .map((e) => jsonEncode(e.toMap()))
          .toList();
      await prefs.setStringList(sharedKey, encoded);
    }

    final list = entryMap.values.toList();
    list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    return list;
  }

  @override
  Future<List<WarEntry>> getAuthoritativeEntries(
    String warId, {
    String? userId,
    int? kingdomNumber,
    bool approvedOnly = false,
  }) async {
    final all = await getEntries(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );

    final valid = all
        .where(
          (e) =>
              e.syncStatus != EntrySyncStatus.rejectedIntervalClosed &&
              e.syncStatus != EntrySyncStatus.conflictStale,
        )
        .toList();

    final hasAnyApproved = valid.any(
      (e) =>
          e.isApproved || e.syncStatus == EntrySyncStatus.authoritativeApproved,
    );
    final hasAnySynced = valid.any(
      (e) => e.syncStatus == EntrySyncStatus.synced,
    );
    final mustBeApproved = approvedOnly || hasAnyApproved;

    final filtered = valid.where((e) {
      if (mustBeApproved) {
        return e.isApproved ||
            e.syncStatus == EntrySyncStatus.authoritativeApproved;
      }
      if (hasAnySynced) {
        return e.syncStatus != EntrySyncStatus.localOnly;
      }
      return true;
    }).toList();

    final Map<String, WarEntry> authoritativeMap = {};
    for (final e in filtered) {
      final key = '${e.playerId}_${e.intervalNumber}';
      final existing = authoritativeMap[key];
      if (existing == null) {
        authoritativeMap[key] = e;
      } else {
        final isExistingApproved =
            existing.isApproved ||
            existing.syncStatus == EntrySyncStatus.authoritativeApproved;
        final isIncomingApproved =
            e.isApproved ||
            e.syncStatus == EntrySyncStatus.authoritativeApproved;
        if (isIncomingApproved && !isExistingApproved) {
          authoritativeMap[key] = e;
        } else if (isIncomingApproved == isExistingApproved) {
          if (e.revisionVersion > existing.revisionVersion ||
              (e.revisionVersion == existing.revisionVersion &&
                  e.recordedAt.isAfter(existing.recordedAt))) {
            authoritativeMap[key] = e;
          }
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
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
    Set<AssistantPermission>? callerPermissions,
    bool isAssistantExpired = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final effectiveKingdom =
        _resolveKingdom(kingdomNumber, warId: entry.warId, prefs: prefs) ??
        entry.kingdomNumber;
    final baseKey = '$_entriesBasePrefix${entry.warId}';
    final existingList = await getEntries(
      entry.warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    // التحقق من صحة الكميات ومنع القيم السالبة
    if (entry.armyLost < 0 ||
        entry.armyHealed < 0 ||
        entry.armyAdded < 0 ||
        entry.speedupsUsed < 0 ||
        entry.coinsUsed < 0 ||
        entry.resourcesUsed < 0) {
      throw ArgumentError('قيم إحصائيات واستهلاك الحرب لا يمكن أن تكون سالبة.');
    }

    // التحقق الصارم من سياق المملكة المسجل للحرب (Kingdom Isolation Guard)
    final indexedKingdom = _lookupWarKingdom(entry.warId, prefs);
    if (indexedKingdom != null &&
        entry.kingdomNumber != null &&
        entry.kingdomNumber != indexedKingdom) {
      throw KingdomMismatchException(
        message:
            'تعارض سياق المملكة: لا يمكن حفظ إدخال يحمل المملكة ${entry.kingdomNumber} في حرب تنتمي للمملكة $indexedKingdom.',
        existingKingdomNumber: indexedKingdom,
        incomingKingdomNumber: entry.kingdomNumber,
      );
    }

    // التحقق من عدم إضافة استهلاك جديد لمعركة معتمدة ومقفلة نهائياً (Settlement Lock)
    final war = await getWarById(
      entry.warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    if (war != null) {
      if (war.isSettled) {
        throw WarSettlementException(
          message: 'لا يمكن إضافة إدخال أو تعديل استهلاك معركة تم اعتماد نتائجها وخصم استهلاكها نهائياً (Settlement Locked).',
          warId: entry.warId,
        );
      }

      // التحقق الصارم من سياق المملكة
      if (entry.kingdomNumber != null &&
          war.kingdomNumber != null &&
          entry.kingdomNumber != war.kingdomNumber) {
        throw KingdomMismatchException(
          message:
              'تعارض سياق المملكة: لا يمكن حفظ إدخال يحمل المملكة ${entry.kingdomNumber} في حرب تنتمي للمملكة ${war.kingdomNumber}.',
          existingKingdomNumber: war.kingdomNumber,
          incomingKingdomNumber: entry.kingdomNumber,
        );
      }

      // التحقق من الحقول الديناميكية المعرّفة من المنسق (entryFieldDefinitions)
      if (war.entryFieldDefinitions.isNotEmpty) {
        for (final field in war.entryFieldDefinitions) {
          if (!field.isVisible) continue;
          final rawVal = entry.customFieldValues[field.id];
          final isEmpty =
              rawVal == null || rawVal.toString().trim().isEmpty;
          if (field.isRequired && isEmpty) {
            throw ArgumentError(
              'الحقل الإلزامي "${field.label}" مطلوب لإتمام إدخال الحرب.',
            );
          }
          if (!isEmpty &&
              (field.dataType == FieldDataType.integer ||
                  field.dataType == FieldDataType.decimal ||
                  field.dataType == FieldDataType.percentage ||
                  field.dataType == FieldDataType.durationMinutes)) {
            final parsedNum = rawVal is num
                ? rawVal
                : num.tryParse(rawVal.toString());
            if (parsedNum == null) {
              throw ArgumentError(
                'قيمة الحقل "${field.label}" يجب أن تكون رقمية صالحة.',
              );
            }
            if (field.minValue != null && parsedNum < field.minValue!) {
              throw ArgumentError(
                'قيمة الحقل "${field.label}" أقل من الحد الأدنى (${field.minValue}).',
              );
            }
            if (field.maxValue != null && parsedNum > field.maxValue!) {
              throw ArgumentError(
                'قيمة الحقل "${field.label}" تتجاوز الحد الأقصى (${field.maxValue}).',
              );
            }
          }
        }
      }
    }

    // التحقق من صلاحيات الإدخال بالنيابة (input_on_behalf)
    final isExplicitOnBehalf =
        entry.enteredOnBehalf ||
        (isCoordinatorAction &&
            entry.playerId.isNotEmpty &&
            entry.playerId != userId &&
            entry.playerId != entry.coordinatorId);

    if (isExplicitOnBehalf) {
      final effectiveRole = resolveAuthoritativeWarRole(
        effectiveKingdom,
        authService: _authService,
        kingdomService: _kingdomService,
      );

      if (effectiveRole == null ||
          effectiveRole == AppRole.player ||
          effectiveRole == AppRole.owner) {
        throw UnauthorizedOperationException(
          message: 'غير مصرح: لا يملك هذا الدور صلاحية الإدخال بالنيابة عن لاعبين آخرين.',
          operation: 'input_on_behalf',
          role: effectiveRole ?? AppRole.player,
        );
      }

      if (effectiveRole == AppRole.assistantCoordinator) {
        if (isAssistantExpired) {
          throw UnauthorizedOperationException(
            message: 'غير مصرح: انتهت فترة تفويض المساعد التلقائية ولا يمكنه الإدخال.',
            operation: 'input_on_behalf',
            role: effectiveRole,
          );
        }
        final effectivePermissions = _kingdomService.hasActiveKingdom
            ? _kingdomService.activePermissions
            : (callerPermissions ?? const <AssistantPermission>{});
        final hasPerm =
            effectivePermissions.contains(AssistantPermission.inputOnBehalf) ||
            (callerPermissions?.contains(AssistantPermission.inputOnBehalf) ??
                false);
        if (!hasPerm) {
          throw UnauthorizedOperationException(
            message: 'غير مصرح: لا يملك المساعد صلاحية الإدخال بالنيابة (غير مفوضة).',
            operation: 'input_on_behalf',
            role: effectiveRole,
          );
        }
      }
    }

    // توحيد الوقت الفعلي وفق توقيت الخادم الموحد UTC (REQ-46 / §3.1)
    final effectiveServerTimeUtc = (serverTimeUtc ?? DateTime.now()).toUtc();
    final normalizedEntry = entry.copyWith(
      recordedAt: entry.recordedAt.toUtc(),
      createdAt: entry.createdAt?.toUtc() ?? entry.recordedAt.toUtc(),
      updatedAt: entry.updatedAt?.toUtc() ?? entry.recordedAt.toUtc(),
      kingdomNumber:
          entry.kingdomNumber ?? war?.kingdomNumber ?? indexedKingdom,
      kingdomId: entry.kingdomId ?? war?.kingdomId,
    );

    // 1. فحص بداية وإغلاق الفترة بتوقيت الخادم UTC (Untrusted Client Clock Guard / REQ-46 §3.1)
    if (interval != null) {
      final isBeforeOpen = effectiveServerTimeUtc.isBefore(
        interval.openTime.toUtc(),
      );
      if (isBeforeOpen &&
          !isCoordinatorAction &&
          entry.entrySource != EntrySource.coordinatorOverride) {
        throw ArgumentError(
          'لا يمكن إرسال بيانات لفترة لم تبدأ بعد (مجدولة لتبدأ في ${interval.openTime.toUtc()}).',
        );
      }

      final isClosed = effectiveServerTimeUtc.isAfter(
        interval.graceCloseTime.toUtc(),
      );
      if (isClosed &&
          !isCoordinatorAction &&
          entry.entrySource != EntrySource.coordinatorOverride) {
        // إرسال متأخر بعد إغلاق الفترة: يُرفض ويعزل محلياً دون دمجه في النتائج المعتمدة
        final rejectedEntry = normalizedEntry.copyWith(
          syncStatus: EntrySyncStatus.rejectedIntervalClosed,
        );

        final filtered = existingList
            .where((e) => e.id != rejectedEntry.id)
            .toList();
        filtered.add(rejectedEntry);
        final encoded = filtered.map((e) => jsonEncode(e.toMap())).toList();

        final sharedKey = _scopeResolver.buildSharedWarKey(
          'entries',
          entry.warId,
        );
        await prefs.setStringList(sharedKey, encoded);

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
            reason:
                'رفض إدخال بعد إغلاق فترة الحرب بتوقيت الخادم UTC ($effectiveServerTimeUtc)',
            timestamp: effectiveServerTimeUtc,
          ),
          userId: userId,
          kingdomNumber: effectiveKingdom,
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
          kingdomNumber: effectiveKingdom,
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
        final isExistingByCoordinator =
            existing.entrySource == EntrySource.coordinatorOverride ||
            (existing.coordinatorId != null &&
                existing.coordinatorId!.isNotEmpty);
        final isIncomingByPlayer =
            !isCoordinatorAction &&
            entry.entrySource != EntrySource.coordinatorOverride;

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
              reason:
                  'رفض تعديل اللاعب: الأولوية لاعتماد المنسق الموثق في الحرب',
              timestamp: effectiveServerTimeUtc,
            ),
            userId: userId,
            kingdomNumber: effectiveKingdom,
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
        activeKingdomContext: war?.kingdomNumber ?? indexedKingdom,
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
            kingdomNumber: effectiveKingdom,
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

    final sharedKey = _scopeResolver.buildSharedWarKey('entries', entry.warId);
    await prefs.setStringList(sharedKey, encoded);

    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );

    // توثيق عملية الإدخال بالنيابة في سجل التدقيق الميداني
    if (isExplicitOnBehalf) {
      final operatorId =
          entry.enteredByUserId ??
          userId ??
          entry.coordinatorId ??
          'coordinator';
      await logCoordinatorAction(
        CoordinatorAuditLog(
          id: 'audit_behalf_${DateTime.now().millisecondsSinceEpoch}',
          warId: entry.warId,
          coordinatorId: operatorId,
          action: 'input_on_behalf',
          targetPlayerId: entry.playerId,
          fieldChanged: 'all_entries',
          oldValue: '',
          newValue: 'entered_on_behalf',
          reason: 'تسجيل إدخال استهلاك بالنيابة عن اللاعب',
          timestamp: effectiveServerTimeUtc,
        ),
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
    }
  }

  @override
  Future<void> approveEntry(
    String entryId, {
    required String coordinatorId,
    String? warId,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final effectiveKingdom =
        kingdomNumber ??
        (warId != null ? _lookupWarKingdom(warId, prefs) : null) ??
        _kingdomService.activeKingdomNumber;

    final effectiveRole = resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );
    final effectivePermissions =
        _kingdomService.hasActiveKingdom &&
            _kingdomService.activePermissions.isNotEmpty
        ? _kingdomService.activePermissions
        : (callerPermissions ?? const <AssistantPermission>{});

    final canApprove =
        effectiveRole == AppRole.kingdomOwner ||
        effectiveRole == AppRole.coordinator ||
        (effectiveRole == AppRole.assistantCoordinator &&
            effectivePermissions.contains(
              AssistantPermission.reviewAndApprove,
            ));
    if (!canApprove) {
      throw UnauthorizedOperationException(
        message: 'ليس لديك صلاحية اعتماد إدخالات الحرب رسمياً.',
        operation: 'approveEntry',
        role: effectiveRole ?? AppRole.player,
      );
    }
    final List<WarEntity> wars;
    if (warId != null) {
      final w = await getWarById(
        warId,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
      wars = w != null ? [w] : [];
    } else {
      wars = await getWars(userId: userId, kingdomNumber: effectiveKingdom);
    }
    for (final war in wars) {
      if (warId != null && war.id != warId) continue;
      if (war.isSettled) {
        throw WarSettlementException(
          message: 'لا يمكن اعتماد إدخالات حرب مسوّاة ومقفلة نهائياً (Settlement Locked).',
          warId: war.id,
        );
      }
      final entries = await getEntries(
        war.id,
        userId: userId,
        kingdomNumber: effectiveKingdom ?? war.kingdomNumber,
      );
      final idx = entries.indexWhere((e) => e.id == entryId);
      if (idx != -1) {
        final target = entries[idx];
        final approved = target.copyWith(
          isApproved: true,
          reviewStatus: EntryReviewStatus.approved,
          approvedBy: coordinatorId,
          approvedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.authoritativeApproved,
          revisionVersion: target.revisionVersion + 1,
        );
        entries[idx] = approved;
        final baseKey = '$_entriesBasePrefix${war.id}';
        final encoded = entries.map((e) => jsonEncode(e.toMap())).toList();

        final sharedKey = _scopeResolver.buildSharedWarKey('entries', war.id);
        await prefs.setStringList(sharedKey, encoded);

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
          kingdomNumber: kingdomNumber,
        );
        return;
      }
    }
  }

  @override
  Future<void> rejectEntry(
    String entryId, {
    required String coordinatorId,
    required String reason,
    bool requestCorrection = false,
    String? warId,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw ArgumentError('يجب توثيق سبب الرفض أو طلب التصحيح.');
    }

    final prefs = await SharedPreferences.getInstance();
    final effectiveKingdom =
        kingdomNumber ??
        (warId != null ? _lookupWarKingdom(warId, prefs) : null) ??
        _kingdomService.activeKingdomNumber;

    final effectiveRole = resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );
    final effectivePermissions =
        _kingdomService.hasActiveKingdom &&
            _kingdomService.activePermissions.isNotEmpty
        ? _kingdomService.activePermissions
        : (callerPermissions ?? const <AssistantPermission>{});

    final canReview =
        effectiveRole == AppRole.kingdomOwner ||
        effectiveRole == AppRole.coordinator ||
        (effectiveRole == AppRole.assistantCoordinator &&
            effectivePermissions.contains(
              AssistantPermission.reviewAndApprove,
            ));
    if (!canReview) {
      throw UnauthorizedOperationException(
        message: 'ليس لديك صلاحية رفض أو طلب تصحيح إدخالات الحرب.',
        operation: 'rejectEntry',
        role: effectiveRole ?? AppRole.player,
      );
    }

    final wars = warId != null
        ? [
            await getWarById(
              warId,
              userId: userId,
              kingdomNumber: effectiveKingdom,
            ),
          ].whereType<WarEntity>().toList()
        : await getWars(userId: userId, kingdomNumber: effectiveKingdom);

    for (final war in wars) {
      if (warId != null && war.id != warId) continue;
      if (war.isSettled) {
        throw WarSettlementException(
          message: 'لا يمكن رفض أو تعديل إدخالات حرب مسوّاة ومقفلة نهائياً (Settlement Locked).',
          warId: war.id,
        );
      }
      final entries = await getEntries(
        war.id,
        userId: userId,
        kingdomNumber: effectiveKingdom ?? war.kingdomNumber,
      );
      final idx = entries.indexWhere((e) => e.id == entryId);
      if (idx != -1) {
        final target = entries[idx];
        final now = DateTime.now().toUtc();
        final newStatus = requestCorrection
            ? EntryReviewStatus.needsCorrection
            : EntryReviewStatus.rejected;
        final updated = target.copyWith(
          isApproved: false,
          reviewStatus: newStatus,
          rejectionReason: cleanReason,
          rejectedBy: coordinatorId,
          rejectedAt: now,
          overrideReason: cleanReason,
          syncStatus: target.syncStatus == EntrySyncStatus.authoritativeApproved
              ? EntrySyncStatus.synced
              : target.syncStatus,
          updatedAt: now,
          revisionVersion: target.revisionVersion + 1,
        );
        entries[idx] = updated;
        final baseKey = '$_entriesBasePrefix${war.id}';
        final encoded = entries.map((e) => jsonEncode(e.toMap())).toList();

        final sharedKey = _scopeResolver.buildSharedWarKey('entries', war.id);
        await prefs.setStringList(sharedKey, encoded);
        await _scopeResolver.writeScopedStringList(
          prefs,
          baseKey,
          encoded,
          overrideUserId: userId,
        );

        await logCoordinatorAction(
          CoordinatorAuditLog(
            id: 'audit_reject_${now.millisecondsSinceEpoch}',
            warId: war.id,
            coordinatorId: coordinatorId,
            action: requestCorrection
                ? 'request_entry_correction'
                : 'reject_entry_with_reason',
            targetPlayerId: target.playerId,
            fieldChanged: 'review_status',
            oldValue: target.reviewStatus.name,
            newValue: newStatus.name,
            reason: cleanReason,
            timestamp: now,
          ),
          userId: userId,
          kingdomNumber: effectiveKingdom ?? war.kingdomNumber,
        );
        return;
      }
    }
  }

  @override
  Future<void> closeInterval(
    String warId,
    String intervalId, {
    required String closedBy,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber, warId: warId);
    final effectiveRole = resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );
    final effectivePermissions =
        _kingdomService.hasActiveKingdom &&
            _kingdomService.activePermissions.isNotEmpty
        ? _kingdomService.activePermissions
        : (callerPermissions ?? const <AssistantPermission>{});

    final canClose =
        effectiveRole == AppRole.kingdomOwner ||
        effectiveRole == AppRole.coordinator ||
        (effectiveRole == AppRole.assistantCoordinator &&
            effectivePermissions.contains(
              AssistantPermission.openCloseIntervals,
            ));
    if (!canClose) {
      throw UnauthorizedOperationException(
        message: 'ليس لديك صلاحية إغلاق فترات الحرب.',
        operation: 'closeInterval',
        role: effectiveRole ?? AppRole.player,
      );
    }

    final war = await getWarById(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن تعديل فترات حرب مسوّاة ومقفلة نهائياً.',
        warId: warId,
      );
    }

    final intervals = await getIntervals(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    final idx = intervals.indexWhere((i) => i.id == intervalId);
    if (idx == -1) return;

    final now = DateTime.now().toUtc();
    final updated = intervals[idx].copyWith(
      manualStatus: 'closed',
      closedBy: closedBy,
      closedAt: now,
      updatedAt: now,
    );
    await saveInterval(
      updated,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    await logCoordinatorAction(
      CoordinatorAuditLog(
        id: 'audit_close_itv_${now.millisecondsSinceEpoch}',
        warId: warId,
        coordinatorId: closedBy,
        action: 'close_interval_manual',
        targetPlayerId: 'ALL',
        fieldChanged: 'manual_status',
        oldValue: intervals[idx].manualStatus ?? 'auto',
        newValue: 'closed',
        reason: 'إغلاق الفترة #${updated.intervalNumber} يدوياً',
        timestamp: now,
      ),
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
  }

  @override
  Future<void> archiveWar(
    String warId, {
    required String archivedBy,
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber, warId: warId);
    final effectiveRole = resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );
    if (effectiveRole == null ||
        !RBACAuthorityManager.canCreateWar(effectiveRole)) {
      throw UnauthorizedOperationException(
        message: 'غير مصرح: أرشفة الحرب مخصصة للمنسق أو مالك المملكة فقط.',
        operation: 'archiveWar',
        role: effectiveRole ?? AppRole.player,
      );
    }

    final war = await getWarById(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    if (war == null) return;
    if (war.status == WarStatus.archived) return;

    final now = DateTime.now().toUtc();
    final archived = war.copyWith(
      status: WarStatus.archived,
      updatedAt: now,
      version: war.version + 1,
    );
    await _persistWarInternal(
      archived,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    await logCoordinatorAction(
      CoordinatorAuditLog(
        id: 'audit_archive_${now.millisecondsSinceEpoch}',
        warId: warId,
        coordinatorId: archivedBy,
        action: 'archive_war',
        targetPlayerId: 'ALL',
        fieldChanged: 'status',
        oldValue: war.status.name,
        newValue: WarStatus.archived.name,
        reason: 'أرشفة وإغلاق الحرب نهائياً',
        timestamp: now,
      ),
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
  }

  // ------------------------- الخصوم -------------------------
  @override
  Future<List<WarOpponentKingdom>> getOpponents(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedWarKey('opponents', warId);
    final rawShared = prefs.getStringList(sharedKey);

    if (rawShared != null && rawShared.isNotEmpty) {
      final list = <WarOpponentKingdom>[];
      for (final raw in rawShared) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          list.add(WarOpponentKingdom.fromMap(map));
        } catch (_) {}
      }
      return list;
    }

    final baseKey = '$_opponentsBasePrefix$warId';
    final legacyKey = '$_legacyOpponentsPrefix$warId';

    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

    final list = <WarOpponentKingdom>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(WarOpponentKingdom.fromMap(map));
      } catch (_) {}
    }

    if (list.isNotEmpty) {
      await prefs.setStringList(sharedKey, rawList);
    }
    return list;
  }

  @override
  Future<void> saveOpponent(
    WarOpponentKingdom opponent, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      opponent.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن إضافة أو تعديل خصوم لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final sharedKey = _scopeResolver.buildSharedWarKey(
      'opponents',
      opponent.warId,
    );
    final existing = await getOpponents(
      opponent.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final filtered = existing.where((o) => o.id != opponent.id).toList();
    filtered.add(opponent);
    final encoded = filtered.map((o) => jsonEncode(o.toMap())).toList();
    await prefs.setStringList(sharedKey, encoded);

    final baseKey = '$_opponentsBasePrefix${opponent.warId}';
    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- سجل تدقيق المنسق -------------------------
  @override
  Future<List<CoordinatorAuditLog>> getAuditLogs(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_auditLogsBasePrefix$warId';
    final legacyKey = '$_legacyAuditLogsPrefix$warId';
    final sharedKey = _scopeResolver.buildSharedWarKey('audit', warId);
    final rawShared = prefs.getStringList(sharedKey);
    final rawList = (rawShared != null && rawShared.isNotEmpty)
        ? rawShared
        : (await _scopeResolver.readScopedStringList(
                prefs,
                baseKey,
                overrideUserId: userId,
                legacyKey: legacyKey,
              ) ??
              []);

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
  Future<void> logCoordinatorAction(
    CoordinatorAuditLog log, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_auditLogsBasePrefix${log.warId}';
    final existing = await getAuditLogs(
      log.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    existing.insert(0, log);
    final encoded = existing.map((l) => jsonEncode(l.toMap())).toList();

    final sharedKey = _scopeResolver.buildSharedWarKey('audit', log.warId);
    await prefs.setStringList(sharedKey, encoded);

    await _scopeResolver.writeScopedStringList(
      prefs,
      baseKey,
      encoded,
      overrideUserId: userId,
    );
  }

  // ------------------------- مرفقات المعارك (REQ-47) -------------------------
  @override
  Future<List<WarAttachment>> getAttachments(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return [];
    }
    final prefs = await SharedPreferences.getInstance();
    final baseKey = '$_attachmentsBasePrefix$warId';
    final legacyKey = '$_legacyAttachmentsPrefix$warId';

    final rawList =
        await _scopeResolver.readScopedStringList(
          prefs,
          baseKey,
          overrideUserId: userId,
          legacyKey: legacyKey,
        ) ??
        [];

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
  Future<void> saveAttachment(
    WarAttachment attachment, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final war = await getWarById(
      attachment.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (war != null && war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن إضافة أو تعديل مرفقات لمعركة مسوّاة ومقفلة نهائياً.',
        warId: war.id,
      );
    }
    final baseKey = '$_attachmentsBasePrefix${attachment.warId}';
    final existing = await getAttachments(
      attachment.warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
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
    final effectiveKingdom = _resolveKingdom(kingdomNumber, warId: warId);
    final war = await getWarById(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    if (war == null) {
      throw WarSettlementException(
        message: 'المعركة غير موجودة.',
        warId: warId,
      );
    }

    final participants = await getParticipants(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    final entries = await getAuthoritativeEntries(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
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
      final pSpeedupRecords = speedupRecords
          .where((r) => r.userId == p.playerId)
          .toList();

      final speedupsFromRecords = pSpeedupRecords.fold<double>(
        0.0,
        (sum, r) => sum + r.totalHours,
      );
      final speedupsFromEntries = pEntries.fold<double>(
        0.0,
        (sum, e) => sum + e.speedupsUsed,
      );
      final pSpeedupHours = speedupsFromRecords > 0
          ? speedupsFromRecords
          : speedupsFromEntries;
      final pResourcesMillions = pEntries.fold<double>(
        0.0,
        (sum, e) => sum + e.resourcesUsed,
      );

      totalSpeedupHours += pSpeedupHours;
      totalResourcesMillions += pResourcesMillions;

      final profile = await _profileRepo.getProfile(
        userId: p.playerId,
        kingdomNumber: effectiveKingdom,
      );

      final preSpeedupHours = profile.speedups.totalHours;
      final preResourcesDirect =
          profile.resources.wheat.direct + profile.resources.wood.direct;
      final preResourcesTotal =
          profile.resources.wheat.availableTotal +
          profile.resources.wood.availableTotal;

      bool hasShortage = false;
      final shortageList = <String>[];

      // فحص كفاية التسريعات
      if (war.warType.usesSpeedups && pSpeedupHours > 0) {
        if (preSpeedupHours < pSpeedupHours) {
          hasShortage = true;
          shortageList.add(
            'عجز تسريع: مطلوب ${pSpeedupHours.toStringAsFixed(1)}س والمتاح ${preSpeedupHours.toStringAsFixed(1)}س',
          );
        }
      }

      // فحص كفاية الموارد
      if (war.warType.usesResources && pResourcesMillions > 0) {
        final reqTotal = pResourcesMillions * 1000000.0;
        if (preResourcesTotal < reqTotal) {
          hasShortage = true;
          shortageList.add(
            'عجز موارد: مطلوب ${pResourcesMillions.toStringAsFixed(1)}M والمتاح ${(preResourcesTotal / 1000000.0).toStringAsFixed(1)}M',
          );
        }
      }

      final postSpeedupHours = (preSpeedupHours - pSpeedupHours).clamp(
        0.0,
        double.infinity,
      );
      final postResourcesDirect =
          (preResourcesDirect - (pResourcesMillions * 1000000.0)).clamp(
            0.0,
            double.infinity,
          );

      if (hasShortage) {
        canSettle = false;
        warning = 'يوجد نقص في رصيد بعض المشاركين، لا يمكن إتمام الخصم بالحالة الحالية.';
      }

      details.add(
        ParticipantSettlementDetail(
          playerId: p.playerId,
          playerName: p.playerName,
          speedupHoursConsumed: pSpeedupHours,
          resourcesConsumedMillions: pResourcesMillions,
          preSpeedupHours: preSpeedupHours,
          postSpeedupHours: postSpeedupHours,
          preResourcesDirect: preResourcesDirect,
          postResourcesDirect: postResourcesDirect,
          hasShortage: hasShortage,
          shortageDetails: shortageList.isNotEmpty
              ? shortageList.join('، ')
              : null,
        ),
      );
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
      final war = await getWarById(
        warId,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
      if (war == null) {
        throw WarSettlementException(
          message: 'المعركة غير موجودة.',
          warId: warId,
        );
      }

      final deterministicSettlementId = 'settle_${war.id}';

      // 3. التحقق من عدم تكرار الاعتماد (Idempotency Protection)
      if (war.isSettled) {
        final existingSettlement = await getWarSettlement(
          warId,
          userId: userId,
          kingdomNumber: effectiveKingdom,
        );
        if (existingSettlement != null) {
          return existingSettlement;
        }
      }

      final existingRecord = await getWarSettlement(
        warId,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
      if (existingRecord != null) {
        return existingRecord;
      }

      // 4. التحقق الصارم من الصلاحيات (RBAC Check)
      final effectiveRole = resolveAuthoritativeWarRole(
        effectiveKingdom,
        authService: _authService,
        kingdomService: _kingdomService,
      );
      final effectivePermissions =
          _kingdomService.hasActiveKingdom &&
              _kingdomService.activePermissions.isNotEmpty
          ? _kingdomService.activePermissions
          : (callerPermissions ?? const <AssistantPermission>{});

      final hasPermission =
          effectiveRole == AppRole.kingdomOwner ||
          effectiveRole == AppRole.coordinator ||
          (effectiveRole == AppRole.assistantCoordinator &&
              effectivePermissions.contains(
                AssistantPermission.reviewAndApprove,
              ));

      if (!hasPermission) {
        throw UnauthorizedOperationException(
          message:
              'غير مصرح: لا يملك هذا الدور (${effectiveRole?.name ?? 'unauthenticated'}) صلاحية اعتماد نتائج الحرب وخصم الاستهلاك.',
          operation: 'settleWarConsumption',
          role: effectiveRole ?? AppRole.player,
        );
      }

      // 5. حساب المعاينة والتأكد من عدم وجود عجز غير مسموح به
      final preview = await previewWarSettlement(
        warId,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
      if (!preview.canSettle &&
          preview.participantDetails.any((p) => p.hasShortage)) {
        final shortageDetail = preview.participantDetails.firstWhere(
          (p) => p.hasShortage,
        );
        throw InsufficientInventoryException(
          message:
              'تعذر الاعتماد: رصيد المشارك (${shortageDetail.playerName}) غير كافٍ لخصم الاستهلاك الفعلي.',
          warId: warId,
          playerId: shortageDetail.playerId,
          resourceType: 'resources_or_speedups',
          requiredAmount: shortageDetail.speedupHoursConsumed,
          availableAmount: shortageDetail.preSpeedupHours,
          details: shortageDetail.shortageDetails,
        );
      }

      final settledAt = DateTime.now().toUtc();
      final transactions = <ConsumptionTransaction>[];

      // 6. تطبيق الخصم الفعلي على المخزون الأساسي لكل مشارك بمعاملات موثقة (مع الحفاظ الصارم على أعداد الجيش)
      for (final detail in preview.participantDetails) {
        final profile = await _profileRepo.getProfile(
          userId: detail.playerId,
          kingdomNumber: effectiveKingdom,
        );

        var updatedSpeedups = profile.speedups;

        // خصم التسريعات إذا كان نوع الحرب يستهلكها (وفق التوزيع الأمثل الفعلي)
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
            m1: (updatedSpeedups.m1 - (allocation.piecesUsed['m1'] ?? 0)).clamp(
              0,
              999999999,
            ),
            m5: (updatedSpeedups.m5 - (allocation.piecesUsed['m5'] ?? 0)).clamp(
              0,
              999999999,
            ),
            m15: (updatedSpeedups.m15 - (allocation.piecesUsed['m15'] ?? 0))
                .clamp(0, 999999999),
            m30: (updatedSpeedups.m30 - (allocation.piecesUsed['m30'] ?? 0))
                .clamp(0, 999999999),
            h1: (updatedSpeedups.h1 - (allocation.piecesUsed['h1'] ?? 0)).clamp(
              0,
              999999999,
            ),
            h2: (updatedSpeedups.h2 - (allocation.piecesUsed['h2'] ?? 0)).clamp(
              0,
              999999999,
            ),
            h8: (updatedSpeedups.h8 - (allocation.piecesUsed['h8'] ?? 0)).clamp(
              0,
              999999999,
            ),
            h12: (updatedSpeedups.h12 - (allocation.piecesUsed['h12'] ?? 0))
                .clamp(0, 999999999),
            h24: (updatedSpeedups.h24 - (allocation.piecesUsed['h24'] ?? 0))
                .clamp(0, 999999999),
            boxes2h:
                (updatedSpeedups.boxes2h -
                        (allocation.piecesUsed['boxes2h'] ?? 0))
                    .clamp(0, 999999999),
          );

          // توثيق معاملة استهلاك التسريعات الصريحة
          transactions.add(
            ConsumptionTransaction(
              id: 'tx_spd_${war.id}_${detail.playerId}_${settledAt.millisecondsSinceEpoch}',
              warId: war.id,
              settlementId: deterministicSettlementId,
              playerId: detail.playerId,
              itemType: 'speedupHours',
              previousValue: detail.preSpeedupHours,
              newValue: detail.postSpeedupHours,
              delta: detail.speedupHoursConsumed,
              reason: 'war_settlement_speedup_consumption',
              operatorId: settledBy,
              timestamp: settledAt,
              status: 'completed',
            ),
          );
        }

        // توثيق معاملة استهلاك الموارد الصريحة دون فرض قسمة 50/50 غير مثبتة
        if (war.warType.usesResources && detail.resourcesConsumedMillions > 0) {
          transactions.add(
            ConsumptionTransaction(
              id: 'tx_res_${war.id}_${detail.playerId}_${settledAt.millisecondsSinceEpoch}',
              warId: war.id,
              settlementId: deterministicSettlementId,
              playerId: detail.playerId,
              itemType: 'resourcesConsumedMillions',
              previousValue: detail.preResourcesDirect,
              newValue: detail.postResourcesDirect,
              delta: detail.resourcesConsumedMillions,
              reason: 'war_settlement_resource_record',
              operatorId: settledBy,
              timestamp: settledAt,
              status: 'completed',
            ),
          );
        }

        var updatedResources = profile.resources;
        if (war.warType.usesResources && detail.resourcesConsumedMillions > 0) {
          final halfDeduction =
              (detail.resourcesConsumedMillions * 1000000.0) / 2.0;
          final updatedWheatDirect =
              (profile.resources.wheat.direct - halfDeduction).clamp(
                0.0,
                double.infinity,
              );
          final updatedWoodDirect =
              (profile.resources.wood.direct - halfDeduction).clamp(
                0.0,
                double.infinity,
              );

          updatedResources = CastleResourceInventory(
            wheat: ResourceBalance(
              direct: updatedWheatDirect,
              bag: profile.resources.wheat.bag,
              boxes: profile.resources.wheat.boxes,
            ),
            wood: ResourceBalance(
              direct: updatedWoodDirect,
              bag: profile.resources.wood.bag,
              boxes: profile.resources.wood.boxes,
            ),
            iron: profile.resources.iron,
            silver: profile.resources.silver,
            crystal: profile.resources.crystal,
            meteor: profile.resources.meteor,
            antidote: profile.resources.antidote,
          );
        }

        // حفظ الرصيد المعدل للتسريعات والموارد مع الحفاظ التام والصارم على أعداد الجيش
        if ((war.warType.usesSpeedups && detail.speedupHoursConsumed > 0) ||
            (war.warType.usesResources &&
                detail.resourcesConsumedMillions > 0)) {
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
      final settlementJson = jsonEncode(settlementRecord.toMap());

      final sharedSettleKey = _scopeResolver.buildSharedWarKey(
        'settlement',
        warId,
      );
      await prefs.setString(sharedSettleKey, settlementJson);

      await _scopeResolver.writeScopedKingdomString(
        prefs,
        settlementKey,
        settlementJson,
        kingdomNumber: effectiveKingdom,
        overrideUserId: userId,
      );

      // حفظ معاملات الاستهلاك المستقلة لمنع التكرار وتمكين التدقيق
      final txKey = 'war_transactions_${war.id}';
      await prefs.setStringList(
        txKey,
        transactions.map((t) => t.toJson()).toList(),
      );

      // 9. تحديث حالة الحرب إلى معتمدة ومجمدة
      final updatedWar = war.copyWith(
        status: WarStatus.finished,
        isSettled: true,
        settlementId: deterministicSettlementId,
        settledAt: settledAt,
        settledBy: settledBy,
      );
      await saveWar(
        updatedWar,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );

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
          reason:
              'اعتماد نتائج الحرب وخصم الاستهلاك الفعلي وتوثيق ${transactions.length} معاملة استهلاك صريحة',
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
  Future<WarCorrectionRecord> correctWarSettlement({
    required String warId,
    required String settlementId,
    required String operatorId,
    required String reason,
    required String affectedPlayerId,
    Map<String, dynamic> correctionDetails = const {},
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final war = await getWarById(
      warId,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    if (war == null) {
      throw WarSettlementException(
        message: 'المعركة غير موجودة.',
        warId: warId,
      );
    }
    if (!war.isSettled) {
      throw WarSettlementException(
        message: 'لا يمكن تصحيح معركة لم يتم تسويتها واعتمادها بعد.',
        warId: warId,
      );
    }

    final role = resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );
    if (role != AppRole.coordinator && role != AppRole.kingdomOwner) {
      throw UnauthorizedOperationException(
        message:
            'غير مصرح: لا يملك هذا الدور (${role?.name ?? 'unauthenticated'}) صلاحية تصحيح تسوية الحرب.',
        operation: 'correctWarSettlement',
        role: role ?? AppRole.player,
      );
    }

    final now = DateTime.now().toUtc();
    final correction = WarCorrectionRecord(
      id: 'corr_${warId}_${now.millisecondsSinceEpoch}',
      warId: warId,
      settlementId: settlementId,
      correctionType: 'entry_adjustment',
      reason: reason,
      operatorId: operatorId,
      affectedPlayerId: affectedPlayerId,
      correctionDetails: correctionDetails,
      timestamp: now,
    );

    final prefs = await SharedPreferences.getInstance();
    final corrKey = 'war_corrections_$warId';
    final existingRaw = prefs.getStringList(corrKey) ?? [];
    final updatedList = List<String>.from(existingRaw);
    updatedList.add(correction.toJson());
    await prefs.setStringList(corrKey, updatedList);

    // توثيق التصحيح في سجل التدقيق كإجراء مستقل
    await logCoordinatorAction(
      CoordinatorAuditLog(
        id: 'audit_corr_${now.millisecondsSinceEpoch}',
        warId: warId,
        coordinatorId: operatorId,
        action: 'settlement_correction',
        targetPlayerId: affectedPlayerId,
        fieldChanged: 'settlement_correction',
        oldValue: 'original_settlement_$settlementId',
        newValue: jsonEncode(correctionDetails),
        reason: reason,
        timestamp: now,
      ),
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    return correction;
  }

  @override
  Future<List<WarCorrectionRecord>> getWarCorrections(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final corrKey = 'war_corrections_$warId';
    final rawList = prefs.getStringList(corrKey) ?? [];
    final list = <WarCorrectionRecord>[];
    for (final raw in rawList) {
      try {
        list.add(WarCorrectionRecord.fromJson(raw));
      } catch (_) {}
    }
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<List<ConsumptionTransaction>> getWarConsumptionTransactions(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final txKey = 'war_transactions_$warId';
    final rawList = prefs.getStringList(txKey) ?? [];
    final list = <ConsumptionTransaction>[];
    for (final raw in rawList) {
      try {
        list.add(ConsumptionTransaction.fromJson(raw));
      } catch (_) {}
    }
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  @override
  Future<WarSettlementRecord?> getWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) async {
    if (!await _hasAccessToWar(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    )) {
      return null;
    }
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();

    final sharedSettleKey = _scopeResolver.buildSharedWarKey(
      'settlement',
      warId,
    );
    final sharedRaw = prefs.getString(sharedSettleKey);
    if (sharedRaw != null && sharedRaw.trim().isNotEmpty) {
      try {
        final map = jsonDecode(sharedRaw) as Map<String, dynamic>;
        return WarSettlementRecord.fromMap(map);
      } catch (_) {}
    }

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
      final record = WarSettlementRecord.fromMap(map);
      // ترحيل تلقائي إلى المفتاح المشترك
      await prefs.setString(sharedSettleKey, raw);
      return record;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<KingdomWarSchedule>> getWarSchedules({
    String? kingdomId,
    String? userId,
  }) async {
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
          .map(
            (item) => KingdomWarSchedule.fromMap(item as Map<String, dynamic>),
          )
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
  Future<void> saveWarSchedule(
    KingdomWarSchedule schedule, {
    String? userId,
  }) async {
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
