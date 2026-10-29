import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/player_profile.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../models/speedup_consumption_record.dart';
import 'speedup_consumption_repository.dart';

/// واجهة تجريد لمستودع ملف ومخزون اللاعب (Repository Pattern) مع دعم التقسيم بهوية المستخدم والمملكة النشطة
abstract class PlayerProfileRepository {
  Future<PlayerProfile> getProfile({String? userId, int? kingdomNumber});
  Future<void> saveProfile(PlayerProfile profile, {String? userId, int? kingdomNumber});
  Future<void> updateResources(CastleResourceInventory resources, {String? userId, int? kingdomNumber});
  Future<void> updateSpeedups(CastleSpeedupInventory speedups, {String? userId, int? kingdomNumber});
  Future<void> updateTroops(CastleTroopInventory troops, {String? userId, int? kingdomNumber});
  Future<CoordinatorLevelBounds> getLevelBounds({String? userId, int? kingdomNumber});
  Future<void> saveLevelBounds(CoordinatorLevelBounds bounds, {String? userId, int? kingdomNumber});
  Future<DetailedResourceBoxes> getDetailedBoxes({String? userId, int? kingdomNumber});
  Future<void> saveDetailedBoxes(DetailedResourceBoxes boxes, {String? userId, int? kingdomNumber});
  Future<DetailedSpeedupStock> getDetailedSpeedupStock({String? userId, int? kingdomNumber});
  Future<void> saveDetailedSpeedupStock(DetailedSpeedupStock stock, {String? userId, int? kingdomNumber});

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
  })  : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
        _scopeResolver = scopeResolver ??
            StorageScopeResolver(
              fixedUserId: scopedUserId,
              authService: authService,
            ),
        _speedupConsumptionRepo = speedupConsumptionRepo ??
            LocalSpeedupConsumptionRepository(
              scopeResolver: scopeResolver,
              scopedUserId: scopedUserId,
              authService: authService,
              kingdomService: kingdomService,
            );

  int? _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber;
  }

  @override
  Future<PlayerProfile> getProfile({String? userId, int? kingdomNumber}) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      _profileBaseKey,
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
      legacyKey: _legacyProfileKey,
    );

    if (raw == null || raw.isEmpty) {
      final kdNum = effectiveKingdom ?? 700;
      return PlayerProfile(
        id: 'player_local_${DateTime.now().millisecondsSinceEpoch}',
        playerUid: '77889900',
        playerName: 'سلطان المجد',
        castleName: 'قلعة الأمير',
        kingdomNumber: kdNum,
        kingdomName: 'مملكة #$kdNum',
        coordinatorName: 'صقر القادسية',
        allianceTag: 'VIP',
        castleLevel: 30,
        princeLevel: 45,
        gloryLevel: 1,
        combatPower: 50000000,
        oldTitanLevel: 25,
        newTitanLevel: 20,
        glandLevel: 10,
        starLevel: 3,
        eagleLevel: 15,
        eagleRank: 4,
        cardsCount: const {'ذهبية': 12, 'حمراء': 8, 'أرجوانية': 25},
        redMarchSpeed: 15.5,
        blueMarchSpeed: 10.0,
        superEnergy: 4500.0,
        updatedAt: DateTime.now(),
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 1000000, bag: 5000000, boxes: 2000000),
          wood: ResourceBalance(direct: 800000, bag: 4000000, boxes: 1500000),
          iron: ResourceBalance(direct: 300000, bag: 1500000, boxes: 500000),
          silver: ResourceBalance(direct: 80000, bag: 400000, boxes: 100000),
        ),
        speedups: const CastleSpeedupInventory(
          m5: 100,
          m15: 50,
          h1: 40,
          h2: 25,
          h8: 10,
          boxes2h: 50,
        ),
      );
    }

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final profile = PlayerProfile.fromMap(map);
      if (effectiveKingdom != null && profile.kingdomNumber != effectiveKingdom) {
        return profile.copyWith(kingdomNumber: effectiveKingdom);
      }
      return profile;
    } catch (_) {
      return PlayerProfile(
        id: 'player_fallback',
        kingdomNumber: effectiveKingdom ?? 700,
        updatedAt: DateTime.now(),
      );
    }
  }

  @override
  Future<void> saveProfile(PlayerProfile profile, {String? userId, int? kingdomNumber}) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final toSave = profile.copyWith(
      kingdomNumber: effectiveKingdom ?? profile.kingdomNumber,
      updatedAt: DateTime.now(),
    );
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      _profileBaseKey,
      toSave.toJson(),
      kingdomNumber: effectiveKingdom,
      overrideUserId: userId,
    );
  }

  @override
  Future<void> updateResources(CastleResourceInventory resources, {String? userId, int? kingdomNumber}) async {
    final current = await getProfile(userId: userId, kingdomNumber: kingdomNumber);
    final updated = current.copyWith(
      resources: resources,
      updatedAt: DateTime.now(),
    );
    await saveProfile(updated, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<void> updateSpeedups(CastleSpeedupInventory speedups, {String? userId, int? kingdomNumber}) async {
    final current = await getProfile(userId: userId, kingdomNumber: kingdomNumber);
    final updated = current.copyWith(
      speedups: speedups,
      updatedAt: DateTime.now(),
    );
    await saveProfile(updated, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<void> updateTroops(CastleTroopInventory troops, {String? userId, int? kingdomNumber}) async {
    final current = await getProfile(userId: userId, kingdomNumber: kingdomNumber);
    final updated = current.copyWith(troops: troops, updatedAt: DateTime.now());
    await saveProfile(updated, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<CoordinatorLevelBounds> getLevelBounds({String? userId, int? kingdomNumber}) async {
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
  Future<void> saveLevelBounds(CoordinatorLevelBounds bounds, {String? userId, int? kingdomNumber}) async {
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
  Future<DetailedResourceBoxes> getDetailedBoxes({String? userId, int? kingdomNumber}) async {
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
      // افتراضي أولي متوافق
      return const DetailedResourceBoxes(
        boxesByType: {
          'wheat': {10000: 50, 50000: 20, 1000000: 5},
          'wood': {10000: 40, 50000: 15, 1000000: 3},
          'iron': {10000: 20, 50000: 10},
          'silver': {10000: 10, 50000: 5},
        },
      );
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DetailedResourceBoxes.fromMap(map);
    } catch (_) {
      return const DetailedResourceBoxes();
    }
  }

  @override
  Future<void> saveDetailedBoxes(DetailedResourceBoxes boxes, {String? userId, int? kingdomNumber}) async {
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
  Future<DetailedSpeedupStock> getDetailedSpeedupStock({String? userId, int? kingdomNumber}) async {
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
      return const DetailedSpeedupStock(
        universal: {'h1': 50, 'h2': 20, 'h8': 5},
        training: {'h1': 40, 'h2': 30, 'm15': 100},
        healing: {'h1': 60, 'h2': 25, 'm5': 200},
        boxes2h: 50,
      );
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return DetailedSpeedupStock.fromMap(map);
    } catch (_) {
      return const DetailedSpeedupStock();
    }
  }

  @override
  Future<void> saveDetailedSpeedupStock(DetailedSpeedupStock stock, {String? userId, int? kingdomNumber}) async {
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
