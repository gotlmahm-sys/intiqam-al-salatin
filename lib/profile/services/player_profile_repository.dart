import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/player_profile.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../models/speedup_consumption_record.dart';
import 'player_data_audit_service.dart';
import 'speedup_consumption_repository.dart';

/// واجهة تجريد لمستودع ملف ومخزون اللاعب (Repository Pattern) مع دعم التقسيم بهوية المستخدم والمملكة النشطة
abstract class PlayerProfileRepository {
  Future<PlayerProfile> getProfile({String? userId, int? kingdomNumber});
  Future<bool> hasProfile({String? userId, int? kingdomNumber});
  Future<void> deleteProfile({String? userId, int? kingdomNumber});
  Future<void> saveProfile(
    PlayerProfile profile, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> updateResources(
    CastleResourceInventory resources, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> updateSpeedups(
    CastleSpeedupInventory speedups, {
    String? userId,
    int? kingdomNumber,
  });
  Future<void> updateTroops(
    CastleTroopInventory troops, {
    String? userId,
    int? kingdomNumber,
  });
  Future<CoordinatorLevelBounds> getLevelBounds({
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveLevelBounds(
    CoordinatorLevelBounds bounds, {
    String? userId,
    int? kingdomNumber,
  });
  Future<DetailedResourceBoxes> getDetailedBoxes({
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveDetailedBoxes(
    DetailedResourceBoxes boxes, {
    String? userId,
    int? kingdomNumber,
  });
  Future<DetailedSpeedupStock> getDetailedSpeedupStock({
    String? userId,
    int? kingdomNumber,
  });
  Future<void> saveDetailedSpeedupStock(
    DetailedSpeedupStock stock, {
    String? userId,
    int? kingdomNumber,
  });

  // سجل استهلاك التسريعات لآخر 90 يوماً (REQ-17)
  Future<List<SpeedupConsumptionRecord>> getSpeedupConsumptionRecords({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  });
  Future<void> addSpeedupConsumptionRecord(
    SpeedupConsumptionRecord record, {
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  });
  Future<double> getTotalSpeedupHoursConsumed({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
    String? speedupType,
  });
}

/// التنفيذ المحلي الدائم لمستودع ملف اللاعب عبر SharedPreferences المقسم بالمستخدم وسياق المملكة
class LocalPlayerProfileRepository implements PlayerProfileRepository {
  static final ValueNotifier<int> profileVersion = ValueNotifier<int>(0);
  static const String _profileBaseKey = 'player_profile_v1';
  static const String _boundsBaseKey = 'coordinator_bounds_v1';
  static const String _boxesBaseKey = 'detailed_boxes_v1';
  static const String _speedupsStockBaseKey = 'detailed_speedups_v1';

  static const String _legacyProfileKey = 'intiqam_player_profile_v1';
  static const String _legacyBoundsKey = 'intiqam_coordinator_bounds_v1';
  static const String _legacyBoxesKey = 'intiqam_detailed_boxes_v1';
  static const String _legacySpeedupsKey = 'intiqam_detailed_speedups_v1';

  final StorageScopeResolver _scopeResolver;
  final ActiveKingdomService _kingdomService;
  final SpeedupConsumptionRepository _speedupConsumptionRepo;

  LocalPlayerProfileRepository({
    StorageScopeResolver? scopeResolver,
    String? scopedUserId,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
    SpeedupConsumptionRepository? speedupConsumptionRepo,
  }) : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService,
           ),
       _speedupConsumptionRepo =
           speedupConsumptionRepo ??
           LocalSpeedupConsumptionRepository(
             scopeResolver: scopeResolver,
             scopedUserId: scopedUserId,
             authService: authService,
             kingdomService: kingdomService,
           );

  int _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber ?? 1205;
  }

  @override
  Future<bool> hasProfile({String? userId, int? kingdomNumber}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _profileBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
      legacyKey: _legacyProfileKey,
    );
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        // Sanitize old legacy dummy data
        if (map['player_name'] == 'سلطان المجد' &&
            map['player_uid'] == '77889900' &&
            !map.containsKey('is_initialized')) {
          return false;
        }
        return map['is_initialized'] as bool? ?? true;
      } catch (_) {
        return false;
      }
    }

    // إذا لم تُحدد المملكة صراحة، نبحث عن أي ملف مهيأ للمستخدم في أي مملكة
    if (kingdomNumber == null) {
      final scope = _scopeResolver.resolveScope(userId);
      final prefix = 'intiqam_${scope}_';
      final suffix = '_$_profileBaseKey';
      for (final key in prefs.getKeys()) {
        if (key.startsWith(prefix) && key.endsWith(suffix)) {
          final val = prefs.getString(key);
          if (val != null && val.trim().isNotEmpty) {
            try {
              final map = jsonDecode(val) as Map<String, dynamic>;
              if (map['player_name'] == 'سلطان المجد' &&
                  map['player_uid'] == '77889900' &&
                  !map.containsKey('is_initialized')) {
                continue;
              }
              if (map['is_initialized'] as bool? ?? true) return true;
            } catch (_) {}
          }
        }
      }
    }

    return false;
  }

  @override
  Future<void> deleteProfile({String? userId, int? kingdomNumber}) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.removeScopedKingdomKey(
      prefs,
      _profileBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
    profileVersion.value++;
  }

  @override
  Future<PlayerProfile> getProfile({String? userId, int? kingdomNumber}) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    String? raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _profileBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyProfileKey,
    );

    if ((raw == null || raw.isEmpty) &&
        kingdomNumber == null &&
        _kingdomService.activeKingdomNumber == null) {
      final scope = _scopeResolver.resolveScope(userId);
      final prefix = 'intiqam_${scope}_';
      final suffix = '_$_profileBaseKey';
      for (final key in prefs.getKeys()) {
        if (key.startsWith(prefix) && key.endsWith(suffix)) {
          final candidate = prefs.getString(key);
          if (candidate != null && candidate.trim().isNotEmpty) {
            try {
              final map = jsonDecode(candidate) as Map<String, dynamic>;
              if (map['player_name'] == 'سلطان المجد' &&
                  map['player_uid'] == '77889900' &&
                  !map.containsKey('is_initialized')) {
                continue;
              }
              if (map['is_initialized'] as bool? ?? true) {
                raw = candidate;
                break;
              }
            } catch (_) {}
          }
        }
      }
    }

    if (raw == null || raw.isEmpty) {
      return PlayerProfile.empty(
        id: 'player_${userId ?? "local"}_$effectiveKingdom',
        kingdomNumber: effectiveKingdom,
      );
    }

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final profile = PlayerProfile.fromMap(map);
      // Clean up old default dummy "سلطان المجد" if found without explicit initialization
      if (profile.playerName == 'سلطان المجد' &&
          profile.playerUid == '77889900' &&
          !map.containsKey('is_initialized')) {
        return PlayerProfile.empty(
          id: profile.id,
          kingdomNumber: effectiveKingdom,
        );
      }
      if (kingdomNumber != null && profile.kingdomNumber != kingdomNumber) {
        return profile.copyWith(kingdomNumber: kingdomNumber);
      }
      return profile;
    } catch (_) {
      return PlayerProfile.empty(
        id: 'player_fallback_$effectiveKingdom',
        kingdomNumber: effectiveKingdom,
      );
    }
  }

  @override
  Future<void> saveProfile(
    PlayerProfile profile, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom =
        kingdomNumber ??
        (profile.kingdomNumber > 0
            ? profile.kingdomNumber
            : _resolveKingdom(null));
    final prefs = await SharedPreferences.getInstance();
    final previous = await getProfile(
      userId: userId,
      kingdomNumber: effectiveKingdom,
    );
    final nowUtc = DateTime.now().toUtc();
    final inventoryChanged =
        jsonEncode(previous.resources.toMap()) !=
            jsonEncode(profile.resources.toMap()) ||
        jsonEncode(previous.speedups.toMap()) !=
            jsonEncode(profile.speedups.toMap()) ||
        jsonEncode(previous.troops.toMap()) !=
            jsonEncode(profile.troops.toMap()) ||
        previous.gloryCoins != profile.gloryCoins;
    final nextRevision = inventoryChanged
        ? previous.inventoryRevision + 1
        : profile.inventoryRevision;
    final toSave = profile.copyWith(
      isInitialized: true,
      kingdomNumber: effectiveKingdom,
      updatedAt: nowUtc,
      inventoryRevision: nextRevision,
    );
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _profileBaseKey,
      toSave.toJson(),
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
    profileVersion.value++;

    // تسجيل التغييرات الفعلية في سجل التدقيق الموحد (لا تُسجّل القيم غير المتغيرة)
    final actorId =
        userId ??
        (SupabaseAuthService.instance.currentSession.userId.isNotEmpty
            ? SupabaseAuthService.instance.currentSession.userId
            : 'local_player');
    final audit = PlayerDataAuditService(scopeResolver: _scopeResolver);

    Future<void> diffNum(String fieldKey, num? prevVal, num? nextVal) async {
      if (prevVal == nextVal) return;
      await audit.recordChange(
        PlayerDataChangeAuditEntry(
          id: 'aud_${fieldKey}_${nowUtc.microsecondsSinceEpoch}',
          enteredByUserId: actorId,
          editedByUserId: actorId,
          editedAtUtc: nowUtc,
          fieldKey: fieldKey,
          previousValue: prevVal?.toString(),
          newValue: nextVal?.toString(),
          changeSource: 'player_ui',
          context: 'general',
          dataVersion: 1,
        ),
        userId: userId,
        kingdomNumber: effectiveKingdom,
      );
    }

    if (previous.isInitialized) {
      await diffNum('combat_power', previous.combatPower, toSave.combatPower);
      await diffNum('castle_level', previous.castleLevel, toSave.castleLevel);
      await diffNum(
        'prestige_level',
        previous.prestigeLevel,
        toSave.prestigeLevel,
      );
      await diffNum('glory_level', previous.gloryLevel, toSave.gloryLevel);
      await diffNum('prince_level', previous.princeLevel, toSave.princeLevel);
      await diffNum(
        'wheat',
        previous.resources.wheat.total,
        toSave.resources.wheat.total,
      );
      await diffNum(
        'wood',
        previous.resources.wood.total,
        toSave.resources.wood.total,
      );
      await diffNum(
        'iron',
        previous.resources.iron.total,
        toSave.resources.iron.total,
      );
      await diffNum(
        'silver',
        previous.resources.silver.total,
        toSave.resources.silver.total,
      );
      await diffNum(
        'crystal',
        previous.resources.crystal.total,
        toSave.resources.crystal.total,
      );
      await diffNum(
        'meteor',
        previous.resources.meteor.total,
        toSave.resources.meteor.total,
      );
      await diffNum(
        'total_troops',
        previous.troops.totalTroops,
        toSave.troops.totalTroops,
      );
      await diffNum(
        'universal_speedup_hours',
        previous.speedups.totalHours,
        toSave.speedups.totalHours,
      );
    }
  }

  @override
  Future<void> updateResources(
    CastleResourceInventory resources, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final current = await getProfile(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final updated = current.copyWith(
      resources: resources,
      updatedAt: DateTime.now(),
    );
    await saveProfile(updated, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<void> updateSpeedups(
    CastleSpeedupInventory speedups, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final current = await getProfile(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final updated = current.copyWith(
      speedups: speedups,
      updatedAt: DateTime.now(),
    );
    await saveProfile(updated, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<void> updateTroops(
    CastleTroopInventory troops, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final current = await getProfile(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    final updated = current.copyWith(troops: troops, updatedAt: DateTime.now());
    await saveProfile(updated, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<CoordinatorLevelBounds> getLevelBounds({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _boundsBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyBoundsKey,
    );
    if (raw == null || raw.isEmpty) {
      return const CoordinatorLevelBounds();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return CoordinatorLevelBounds.fromMap(map);
    } catch (_) {
      return const CoordinatorLevelBounds();
    }
  }

  @override
  Future<void> saveLevelBounds(
    CoordinatorLevelBounds bounds, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _boundsBaseKey,
      bounds.toJson(),
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<DetailedResourceBoxes> getDetailedBoxes({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _boxesBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyBoxesKey,
    );
    if (raw == null || raw.isEmpty) {
      return const DetailedResourceBoxes();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DetailedResourceBoxes.fromMap(map);
    } catch (_) {
      return const DetailedResourceBoxes();
    }
  }

  @override
  Future<void> saveDetailedBoxes(
    DetailedResourceBoxes boxes, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _boxesBaseKey,
      jsonEncode(boxes.toMap()),
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<DetailedSpeedupStock> getDetailedSpeedupStock({
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _speedupsStockBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacySpeedupsKey,
    );
    if (raw == null || raw.isEmpty) {
      return const DetailedSpeedupStock();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DetailedSpeedupStock.fromMap(map);
    } catch (_) {
      return const DetailedSpeedupStock();
    }
  }

  @override
  Future<void> saveDetailedSpeedupStock(
    DetailedSpeedupStock stock, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _speedupsStockBaseKey,
      jsonEncode(stock.toMap()),
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<List<SpeedupConsumptionRecord>> getSpeedupConsumptionRecords({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  }) {
    return _speedupConsumptionRepo.getConsumptionRecords(
      userId: userId,
      kingdomNumber: _resolveKingdom(kingdomNumber),
      retentionPeriod: retentionPeriod,
    );
  }

  @override
  Future<void> addSpeedupConsumptionRecord(
    SpeedupConsumptionRecord record, {
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
  }) {
    return _speedupConsumptionRepo.addConsumptionRecord(
      record,
      userId: userId,
      kingdomNumber: _resolveKingdom(kingdomNumber),
      retentionPeriod: retentionPeriod,
    );
  }

  @override
  Future<double> getTotalSpeedupHoursConsumed({
    String? userId,
    int? kingdomNumber,
    Duration? retentionPeriod,
    String? speedupType,
  }) {
    return _speedupConsumptionRepo.getTotalHoursConsumed(
      userId: userId,
      kingdomNumber: _resolveKingdom(kingdomNumber),
      retentionPeriod: retentionPeriod,
      speedupType: speedupType,
    );
  }
}
