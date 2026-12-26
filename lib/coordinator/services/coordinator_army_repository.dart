import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';
import '../../war/services/war_repository.dart';
import '../models/coordinator_army_models.dart';

/// واجهة مستودع متابعة جيش المنسق (Repository Pattern) مع دعم التقسيم بهوية المستخدم والمملكة النشطة
abstract class CoordinatorArmyRepository {
  Future<List<CoordinatorArmyRecord>> getAllRecords({
    String? userId,
    int? kingdomNumber,
  });
  Future<List<CoordinatorArmyRecord>> getFilteredRecords({
    required ArmyTimeFilterType filterType,
    DateTime? afterDt,
    DateTime? rangeStart,
    DateTime? rangeEnd,
    String? userId,
    int? kingdomNumber,
  });
  Future<List<CoordinatorArmyRecord>> getPlayerHistory(
    String playerUid, {
    String? userId,
    int? kingdomNumber,
  });
  Future<List<CoordinatorArmyRecord>> getPlayerLast5(
    String playerUid, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveNewRecord(
    CoordinatorArmyRecord record, {
    String? userId,
    int? kingdomNumber,
  });
  Future<CoordinatorArmyRecord> createCorrectionRecord({
    required CoordinatorArmyRecord originalRecord,
    required CastleTroopInventory newTroops,
    required double newCombatPower,
    required String correctedBy,
    required String reason,
    String? userId,
    int? kingdomNumber,
  });
  Future<CoordinatorColumnPreferences> getColumnPreferences({
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveColumnPreferences(
    CoordinatorColumnPreferences preferences, {
    String? userId,
    int? kingdomNumber,
  });
  Future<KingdomArmySummary> calculateSummary(
    List<CoordinatorArmyRecord> records,
  );
}

/// التنفيذ المحلي لمستودع متابعة جيش المنسق مع حفظ دائم في SharedPreferences المقسم بالمستخدم وسياق المملكة
class LocalCoordinatorArmyRepository implements CoordinatorArmyRepository {
  static const String _recordsBaseKey = 'coordinator_army_records_v1';
  static const String _columnsBaseKey = 'coordinator_army_columns_v1';

  static const String _legacyRecordsKey = 'intiqam_coordinator_army_records_v1';
  static const String _legacyColumnsKey = 'intiqam_coordinator_army_columns_v1';

  final PlayerProfileRepository _profileRepo;
  final StorageScopeResolver _scopeResolver;
  final ActiveKingdomService _kingdomService;
  final SupabaseAuthService _authService;
  final SupabaseClient? cloudClient;

  LocalCoordinatorArmyRepository({
    PlayerProfileRepository? profileRepo,
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
    this.cloudClient,
  }) : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _authService = authService ?? SupabaseAuthService.instance,
       _profileRepo =
           profileRepo ??
           LocalPlayerProfileRepository(
             scopeResolver: scopeResolver,
             scopedUserId: scopedUserId,
             authService: authService,
             kingdomService: kingdomService,
           ),
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService ?? SupabaseAuthService.instance,
           );

  SupabaseClient? get _activeClient {
    if (cloudClient != null) return cloudClient;
    if (!SupabaseService.isInitialized || !_authService.isAuthenticated) {
      return null;
    }
    return SupabaseService.client;
  }

  int? _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber;
  }

  @override
  Future<List<CoordinatorArmyRecord>> getAllRecords({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final rawList = await _scopeResolver.readScopedKingdomStringList(
      prefs,
      _recordsBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyRecordsKey,
    );

    List<CoordinatorArmyRecord> list;

    if (rawList == null || rawList.isEmpty) {
      final initialList = await _generateSeedRecords(
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
      await _persistRecords(
        initialList,
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
      list = List<CoordinatorArmyRecord>.from(initialList);
    } else {
      list = <CoordinatorArmyRecord>[];
      for (final raw in rawList) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          list.add(CoordinatorArmyRecord.fromMap(map));
        } catch (_) {}
      }
    }

    // دمج السجلات المشتركة صراحة من لاعبي المملكة
    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      _recordsBaseKey,
      effectiveKingdom ?? 1205,
    );
    final sharedRawList = prefs.getStringList(sharedKey);
    if (sharedRawList != null && sharedRawList.isNotEmpty) {
      for (final raw in sharedRawList) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          final sharedRecord = CoordinatorArmyRecord.fromMap(map);
          final existingIdx = list.indexWhere(
            (r) =>
                r.id == sharedRecord.id ||
                r.playerUid == sharedRecord.playerUid,
          );
          if (existingIdx != -1) {
            if (sharedRecord.recordedAt.isAfter(list[existingIdx].recordedAt)) {
              list[existingIdx] = sharedRecord;
            }
          } else {
            list.add(sharedRecord);
          }
        } catch (_) {}
      }
    }

    // جلب ودمج السجلات السحابية للمملكة عند توفر الاتصال
    if (effectiveKingdom != null) {
      await _pullArmyRecordsFromCloud(effectiveKingdom, list, prefs, sharedKey);
    }

    // فرز افتراضي تنازلي حسب وقت التسجيل
    list.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return list;
  }

  Future<void> _pullArmyRecordsFromCloud(
    int kingdomNumber,
    List<CoordinatorArmyRecord> targetList,
    SharedPreferences prefs,
    String sharedKey,
  ) async {
    try {
      final client = _activeClient;
      if (client == null) return;

      final rows = await client
          .from('coordinator_army_records')
          .select()
          .eq('kingdom_number', kingdomNumber)
          .order('recorded_at', ascending: false);

      final remoteList = (rows as List<dynamic>)
          .map((r) => CoordinatorArmyRecord.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();
      if (remoteList.isEmpty) return;

      for (final remote in remoteList) {
        final existingIdx = targetList.indexWhere(
          (r) => r.id == remote.id || r.playerUid == remote.playerUid,
        );
        if (existingIdx != -1) {
          if (remote.recordedAt.isAfter(targetList[existingIdx].recordedAt) ||
              remote.revisionVersion > targetList[existingIdx].revisionVersion) {
            targetList[existingIdx] = remote;
          }
        } else {
          targetList.add(remote);
        }
      }

      await prefs.setStringList(
        sharedKey,
        targetList.map((r) => r.toJson()).toList(),
      );
    } catch (e) {
      debugPrint('ℹ️ [CoordinatorArmyRepo] تعذر جلب سجلات الجيش من السحابة: $e');
    }
  }

  Future<void> _persistRecords(
    List<CoordinatorArmyRecord> records, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final rawList = records.map((r) => r.toJson()).toList();
    await _scopeResolver.writeScopedKingdomStringList(
      prefs,
      _recordsBaseKey,
      rawList,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  Future<List<CoordinatorArmyRecord>> _generateSeedRecords({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber) ?? 1205;
    final player = await _profileRepo.getProfile(
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    final now = DateTime.now();
    final list = <CoordinatorArmyRecord>[];

    // دعم سجلات الاختبار التوافقية للمملكة 700 فقط دون تلويث الممالك الحقيقية والجديدة
    if (effectiveKingdom == 700) {
      final falconRecord = CoordinatorArmyRecord(
        id: 'rec_seed_falcon_02',
        playerUid: '99223344',
        castleName: 'صقر الصحراء',
        kingdomNumber: 700,
        allianceTag: 'VIP',
        combatPower: 88000000,
        troops: const CastleTroopInventory(
          infantryByTier: {'مذهب': 210000, 'مدرع': 240000, 'خارق 12': 200000},
          archersByTier: {'مذهب': 190000, 'مدرع': 220000, 'خارق 12': 180000},
          cavalryByTier: {'مذهب': 170000, 'مدرع': 200000, 'خارق 12': 160000},
          chariotsByTier: {'مذهب': 90000, 'مدرع': 120000, 'خارق 12': 100000},
        ),
        recordedAt: now.subtract(const Duration(minutes: 30)),
        revisionVersion: 1,
      );

      final knightRecord = CoordinatorArmyRecord(
        id: 'rec_seed_knight_01',
        playerUid: '88991122',
        castleName: 'الفارس الصنديد',
        kingdomNumber: 700,
        allianceTag: 'VIP',
        combatPower: 62000000,
        troops: const CastleTroopInventory(
          infantryByTier: {'مذهب': 110000, 'مدرع': 160000, 'خارق 12': 140000},
          archersByTier: {'مذهب': 95000, 'مدرع': 130000, 'خارق 12': 120000},
          cavalryByTier: {'مذهب': 140000, 'مدرع': 180000, 'خارق 12': 150000},
          chariotsByTier: {'مذهب': 60000, 'مدرع': 90000, 'خارق 12': 70000},
        ),
        recordedAt: now.subtract(const Duration(hours: 5)),
        revisionVersion: 1,
      );

      final lionRecord = CoordinatorArmyRecord(
        id: 'rec_seed_lion_03',
        playerUid: '77112233',
        castleName: 'درع الجزيرة',
        kingdomNumber: 700,
        allianceTag: 'VIP',
        combatPower: 70000000,
        troops: const CastleTroopInventory(
          infantryByTier: {'مذهب': 130000, 'مدرع': 170000, 'خارق 12': 150000},
          archersByTier: {'مذهب': 110000, 'مدرع': 140000, 'خارق 12': 130000},
          cavalryByTier: {'مذهب': 120000, 'مدرع': 160000, 'خارق 12': 140000},
          chariotsByTier: {'مذهب': 70000, 'مدرع': 100000, 'خارق 12': 80000},
        ),
        recordedAt: now.subtract(const Duration(hours: 4)),
        revisionVersion: 1,
      );

      list.addAll([falconRecord, lionRecord, knightRecord]);
    }

    if (player.isInitialized && player.playerUid.trim().isNotEmpty) {
      final myRecord = CoordinatorArmyRecord(
        id: 'rec_${player.playerUid.trim()}',
        playerUid: player.playerUid.trim(),
        castleName: player.castleName,
        kingdomNumber: player.kingdomNumber,
        allianceTag: player.allianceTag.isNotEmpty ? player.allianceTag : 'VIP',
        combatPower: player.combatPower,
        troops: player.troops,
        recordedAt: now.subtract(const Duration(hours: 2)),
        revisionVersion: 1,
      );
      list.add(myRecord);
    }

    return list;
  }

  @override
  Future<List<CoordinatorArmyRecord>> getFilteredRecords({
    required ArmyTimeFilterType filterType,
    DateTime? afterDt,
    DateTime? rangeStart,
    DateTime? rangeEnd,
    String? userId,
    int? kingdomNumber,
  }) async {
    final all = await getAllRecords(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );

    switch (filterType) {
      case ArmyTimeFilterType.latest:
        final mapByUid = <String, CoordinatorArmyRecord>{};
        for (final r in all) {
          final existing = mapByUid[r.playerUid];
          if (existing == null || r.recordedAt.isAfter(existing.recordedAt)) {
            mapByUid[r.playerUid] = r;
          }
        }
        final result = mapByUid.values.toList();
        result.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
        return result;

      case ArmyTimeFilterType.last5:
        final sorted = List<CoordinatorArmyRecord>.from(all);
        sorted.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
        return sorted.take(5).toList();

      case ArmyTimeFilterType.afterDt:
        if (afterDt == null) return all;
        return all.where((r) => r.recordedAt.isAfter(afterDt)).toList();

      case ArmyTimeFilterType.range:
        if (rangeStart == null && rangeEnd == null) return all;
        return all.where((r) {
          final afterStart =
              rangeStart == null || !r.recordedAt.isBefore(rangeStart);
          final beforeEnd = rangeEnd == null || !r.recordedAt.isAfter(rangeEnd);
          return afterStart && beforeEnd;
        }).toList();
    }
  }

  @override
  Future<List<CoordinatorArmyRecord>> getPlayerHistory(
    String playerUid, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final all = await getAllRecords(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final list = all.where((r) => r.playerUid == playerUid).toList();
    list.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return list;
  }

  @override
  Future<List<CoordinatorArmyRecord>> getPlayerLast5(
    String playerUid, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final history = await getPlayerHistory(
      playerUid,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    return history.take(5).toList();
  }

  @override
  Future<void> saveNewRecord(
    CoordinatorArmyRecord record, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final effectiveRole = LocalWarRepository.resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: _authService,
      kingdomService: _kingdomService,
    );

    if (effectiveRole == null ||
        (effectiveRole != AppRole.coordinator &&
            effectiveRole != AppRole.kingdomOwner &&
            effectiveRole != AppRole.assistantCoordinator)) {
      throw UnauthorizedOperationException(
        message:
            'غير مصرح: لا يملك هذا الدور (${effectiveRole?.name ?? 'unauthenticated'}) صلاحية تعديل أو إضافة سجلات جيش المملكة.',
        operation: 'saveNewRecord',
        role: effectiveRole ?? AppRole.player,
      );
    }

    final all = await getAllRecords(
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );

    // فحص القفل التفاؤلي ومنع الكتابة فوق مراجعة أحدث بصمت (REQ-46)
    final existingIndex = all.indexWhere((r) => r.id == record.id);
    if (existingIndex != -1) {
      final existing = all[existingIndex];
      if (existing.revisionVersion > record.revisionVersion) {
        throw OptimisticLockConflictException(
          message: 'تعارض في سجلات جيش المنسق: السجل الحالي يحمل مراجعة أحدث ولا يمكن الكتابة فوقه بنسخة قديمة.',
          recordId: record.id,
          entityType: 'CoordinatorArmyRecord',
          currentRevision: existing.revisionVersion,
          attemptedRevision: record.revisionVersion,
          attemptedAtUtc: DateTime.now().toUtc(),
        );
      }
    }

    final toSave = record.copyWith(
      kingdomNumber: effectiveKingdom ?? record.kingdomNumber,
      recordedAt: record.recordedAt.toUtc(),
    );
    all.removeWhere((r) => r.id == record.id);
    all.insert(0, toSave);
    await _persistRecords(all, userId: userId, kingdomNumber: effectiveKingdom);
    await _uploadRecordToCloud(toSave);
  }

  Future<void> _uploadRecordToCloud(CoordinatorArmyRecord record) async {
    try {
      final client = _activeClient;
      if (client == null) return;
      await client.from('coordinator_army_records').upsert({
        'id': record.id,
        'player_uid': record.playerUid,
        'castle_name': record.castleName,
        'kingdom_number': record.kingdomNumber,
        'alliance_tag': record.allianceTag,
        'combat_power': record.combatPower,
        'troops': record.troops.toMap(),
        'recorded_at': record.recordedAt.toUtc().toIso8601String(),
        'revision_version': record.revisionVersion,
        'parent_record_id': record.parentRecordId,
        'corrected_by': record.correctedBy,
        'correction_reason': record.correctionReason,
      });
    } catch (e) {
      debugPrint('ℹ️ [CoordinatorArmyRepo] حفظ محلي ناجح، تعذر الرفع السحابي للسجل: $e');
    }
  }

  @override
  Future<CoordinatorArmyRecord> createCorrectionRecord({
    required CoordinatorArmyRecord originalRecord,
    required CastleTroopInventory newTroops,
    required double newCombatPower,
    required String correctedBy,
    required String reason,
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final now = DateTime.now();
    final correctionRecord = CoordinatorArmyRecord(
      id: 'rec_corr_${now.millisecondsSinceEpoch}',
      playerUid: originalRecord.playerUid,
      castleName: originalRecord.castleName,
      kingdomNumber: effectiveKingdom ?? originalRecord.kingdomNumber,
      allianceTag: originalRecord.allianceTag,
      combatPower: newCombatPower,
      troops: newTroops,
      recordedAt: now,
      revisionVersion: originalRecord.revisionVersion + 1,
      parentRecordId: originalRecord.id,
      correctedBy: correctedBy,
      correctionReason: reason,
    );

    await saveNewRecord(
      correctionRecord,
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    return correctionRecord;
  }

  @override
  Future<CoordinatorColumnPreferences> getColumnPreferences({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _columnsBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyColumnsKey,
    );
    if (raw == null || raw.isEmpty) {
      return const CoordinatorColumnPreferences();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return CoordinatorColumnPreferences.fromMap(map);
    } catch (_) {
      return const CoordinatorColumnPreferences();
    }
  }

  @override
  Future<void> saveColumnPreferences(
    CoordinatorColumnPreferences preferences, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _columnsBaseKey,
      jsonEncode(preferences.toMap()),
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<KingdomArmySummary> calculateSummary(
    List<CoordinatorArmyRecord> records,
  ) async {
    final latestPerCastle = <String, CoordinatorArmyRecord>{};
    for (final r in records) {
      final existing = latestPerCastle[r.playerUid];
      if (existing == null || r.recordedAt.isAfter(existing.recordedAt)) {
        latestPerCastle[r.playerUid] = r;
      }
    }

    int totalTroops = 0;
    int totalInfantry = 0;
    int totalArchers = 0;
    int totalCavalry = 0;
    int totalChariots = 0;
    double totalCombatPower = 0.0;

    for (final r in latestPerCastle.values) {
      totalTroops += r.troops.totalTroops;
      totalInfantry += r.troops.totalInfantry;
      totalArchers += r.troops.totalArchers;
      totalCavalry += r.troops.totalCavalry;
      totalChariots += r.troops.totalChariots;
      totalCombatPower += r.combatPower;
    }

    return KingdomArmySummary(
      totalTroops: totalTroops,
      totalInfantry: totalInfantry,
      totalArchers: totalArchers,
      totalCavalry: totalCavalry,
      totalChariots: totalChariots,
      totalCombatPower: totalCombatPower,
      castleCount: latestPerCastle.length,
      verifiedCount: latestPerCastle.values.where((r) => r.isCorrection).length,
    );
  }
}
