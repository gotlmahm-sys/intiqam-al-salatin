import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import 'storage_scope_resolver.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../coordinator/models/coordinator_army_models.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/models/resource_boxes_and_speedups.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';
import '../../war/models/war_models.dart';
import '../../war/services/war_repository.dart';
import '../config/demo_mode_config.dart';
import 'supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';

/// خدمة تهيئة وإعادة ضبط بيانات المعاينة المحلية المترابطة (Demo Mode فقط)
/// - تستخدم النماذج والمستودعات الحالية دون أي اتصال بـ Supabase Live.
/// - تعزل جميع المفاتيح بنطاق `demo_*` و`k9901` و`war_demo_*` دون المساس بالبيانات الحقيقية.
class DemoDataSeedService {
  DemoDataSeedService._();

  static const String _seedDoneKey = 'intiqam_demo_seed_v1_done';
  static const String demoWarId = 'war_demo_9901_1';
  static const int demoKingdomNumber = DemoModeConfig.demoKingdomNumber;

  /// تهيئة البيانات التجريبية مرة واحدة إذا لم تكن مهيأة مسبقاً
  static final _countKey = StorageScopeResolver().buildSharedKingdomKey(
    'demo_count_v1',
    demoKingdomNumber,
  );
  static Future<int> count() async =>
      (await SharedPreferences.getInstance()).getInt(_countKey) ?? 3;
  static Future<void> setCount(int n) async {
    RangeError.checkValueInInterval(n, 1, 300);
    if (!await (await SharedPreferences.getInstance()).setInt(_countKey, n)) {
      throw StateError('تعذر حفظ العدد');
    }
  }

  static String idFor(int n) => n == 1 ? 'demo_player' : uidFor(n);
  static String uidFor(int n) => 'DEMO-${1000 + n}';
  static String nameFor(int n) => switch (n) {
    1 => 'سلطان المعاينة',
    2 => 'فارس الصحراء',
    3 => 'صقر المملكة',
    _ => 'لاعب تجريبي $n',
  };
  static Future<List<({String userId, String name})>> roster() async {
    final members = <({String userId, String name})>[];
    final size = await count();
    for (int i = 1; i <= size; i++) {
      final id = idFor(i);
      final repo = LocalPlayerProfileRepository(scopedUserId: id);
      var name = nameFor(i);
      if (await repo.hasProfile(userId: id, kingdomNumber: demoKingdomNumber)) {
        final p = await repo.getProfile(
          userId: id,
          kingdomNumber: demoKingdomNumber,
        );
        if (p.playerName.trim().isNotEmpty) name = p.playerName;
      }
      members.add((userId: id, name: name));
    }
    return members;
  }

  static Future<PlayerProfile> openPlayer(int n) async {
    RangeError.checkValueInInterval(n, 1, await count());
    final id = idFor(n);
    final repo = LocalPlayerProfileRepository(scopedUserId: id);
    if (!await repo.hasProfile(userId: id, kingdomNumber: demoKingdomNumber)) {
      final prefs = await SharedPreferences.getInstance();
      final records =
          prefs.getStringList(
            'intiqam_shared_k${demoKingdomNumber}_coordinator_army_records_v1',
          ) ??
          [];
      final rec = records
          .map(CoordinatorArmyRecord.fromJson)
          .where((r) => r.id == 'army_demo_$n' && r.playerUid == uidFor(n))
          .firstOrNull;
      final p = PlayerProfile(
        id: id,
        internalPlayerId: 'internal_$id',
        playerUid: uidFor(n),
        playerName: nameFor(n),
        castleName: rec?.castleName ?? 'قلعة تجريبية $n',
        kingdomNumber: demoKingdomNumber,
        updatedAt: DateTime.now().toUtc(),
        isInitialized: true,
      ).copyWith(troops: rec?.troops, combatPower: rec?.combatPower);
      await repo.saveProfile(p, userId: id, kingdomNumber: demoKingdomNumber);
    }
    return repo.getProfile(userId: id, kingdomNumber: demoKingdomNumber);
  }

  static const shareLabels = <String, String>{
    "combat_power": "القوة القتالية",
    "player_castle": "مستوى القلعة",
    "wheat_direct": "القمح • مباشر",
    "wheat_bag": "القمح • الحقيبة",
    "wood_direct": "الخشب • مباشر",
    "wood_bag": "الخشب • الحقيبة",
    "iron_direct": "الحديد • مباشر",
    "iron_bag": "الحديد • الحقيبة",
    "silver_direct": "الفضة • مباشر",
    "silver_bag": "الفضة • الحقيبة",
    "crystal_direct": "البلور • مباشر",
    "crystal_bag": "البلور • الحقيبة",
    "meteor_direct": "النيزك • مباشر",
    "meteor_bag": "النيزك • الحقيبة",
    "antidote_direct": "الترياق • مباشر",
    "antidote_bag": "الترياق • الحقيبة",
  };
  static double? readField(PlayerProfile p, String field) {
    if (field == 'combat_power') {
      return p.combatPower != 0 || p.customFields['power_entered'] == true
          ? p.combatPower
          : null;
    }
    if (field == 'player_castle') {
      return p.castleLevel > 0 ? p.castleLevel.toDouble() : null;
    }
    final parts = field.split('_');
    final balance = switch (parts.first) {
      'wheat' => p.resources.wheat,
      'wood' => p.resources.wood,
      'iron' => p.resources.iron,
      'silver' => p.resources.silver,
      'crystal' => p.resources.crystal,
      'meteor' => p.resources.meteor,
      'antidote' => p.resources.antidote,
      _ => null,
    };
    if (balance == null) return null;
    return parts.last == 'bag'
        ? (balance.bagSet || balance.bag != 0 ? balance.bag : null)
        : (balance.directSet || balance.direct != 0 ? balance.direct : null);
  }

  static String _shareKey(String id, [String key = 'demo_share_power']) =>
      StorageScopeResolver().buildKingdomKey(
        key,
        overrideUserId: id,
        kingdomNumber: demoKingdomNumber,
      );
  static Future<Set<String>> sharedFields(String id) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs
            .getStringList(_shareKey(id, 'demo_shared_fields_v2'))
            ?.toSet() ??
        {if (prefs.getBool(_shareKey(id)) == true) 'combat_power'};
  }

  static Future<bool> sharesPower(String id) async =>
      (await sharedFields(id)).contains('combat_power');
  static Future<void> setSharing(bool allow) async {
    final id = SupabaseAuthService.instance.currentSession.userId;
    final fields = await sharedFields(id);
    if (allow) {
      fields.add('combat_power');
    } else {
      fields.remove('combat_power');
    }
    await saveFields(id, fields);
  }

  static Future<void> saveFields(String id, Set<String> fields) async {
    final session = SupabaseAuthService.instance.currentSession;
    if (session.userId != id ||
        session.primaryRole != AppRole.player ||
        ActiveKingdomService.instance.activeKingdomNumber !=
            demoKingdomNumber ||
        !fields.every(shareLabels.containsKey) ||
        !(await roster()).any((p) => p.userId == id)) {
      throw StateError('تعذر تغيير الصلاحيات');
    }
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setStringList(
      _shareKey(id, 'demo_shared_fields_v2'),
      fields.toList(),
    )) {
      throw StateError('تعذر الحفظ');
    }
    await restoreSharing([(userId: id, name: session.displayName ?? id)]);
  }

  static Future<void> restoreSharing(
    List<({String userId, String name})> players,
  ) async {
    final service = UnifiedFeatureService.instance;
    const k = demoKingdomNumber;
    for (final member in players) {
      final id = member.userId;
      final enabled = await sharedFields(id);
      final p = await LocalPlayerProfileRepository(scopedUserId: id)
          .getProfile(userId: id, kingdomNumber: k);
      for (final field in shareLabels.keys) {
        final value = readField(p, field);
        final source = field == 'combat_power' ? 'demo_power' : 'demo_$field';
        final grants = service.grants
            .where(
              (g) =>
                  g.kingdomNumber == k &&
                  g.ownerUserId == id &&
                  g.sourceType == source &&
                  g.granteeUserId == 'demo_coordinator' &&
                  g.featureKey == field &&
                  g.revokedAtUtc == null,
            )
            .toList();
        if (!enabled.contains(field) || value == null) {
          for (final grant in grants) {
            await service.revokeGrant(grantId: grant.id, actorUserId: id);
          }
          continue;
        }

        if (grants.isEmpty) {
          await service.grantAccess(
            ownerUserId: id,
            ownerName: member.name,
            granteeUserId: 'demo_coordinator',
            granteeName: 'المنسق',
            kingdomNumber: k,
            featureKey: field,
            sourceType: source,
          );
        }

        final current = service.getCurrentValue(
          viewerUserId: id,
          viewerRole: AppRole.player,
          viewerKingdomNumber: k,
          ownerUserId: id,
          ownerKingdomNumber: k,
          featureKey: field,
        );
        if (current?.canonicalValue == value) continue;
        await service.upsertFeatureValue(
          actorUserId: id,
          actorName: member.name,
          actorRole: AppRole.player,
          actorKingdomNumber: k,
          ownerUserId: id,
          ownerName: member.name,
          ownerKingdomNumber: k,
          featureKey: field,
          rawInputValue: value,
          recordedAtUtc: p.updatedAt,
        );
      }
    }
  }

  static Future<void> ensureSeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seedDoneKey) == true) return;
    await _seedAll(prefs);
  }

  /// إعادة ضبط بيانات المعاينة فقط دون حذف أي بيانات حقيقية
  static Future<void> resetDemoData() async {
    final prefs = await SharedPreferences.getInstance();
    final keysToRemove = prefs.getKeys().where((k) {
      return k == _seedDoneKey ||
          k.startsWith('intiqam_usr_demo_') ||
          RegExp(r'^intiqam_usr_DEMO-1[0-3][0-9]{2}_k9901_').hasMatch(k) ||
          k.startsWith('intiqam_shared_k${demoKingdomNumber}_') ||
          (k.startsWith('intiqam_shared_war_') && k.endsWith('_$demoWarId'));
    }).toList();

    for (final k in keysToRemove) {
      await prefs.remove(k);
    }
    await _seedAll(prefs);
  }

  static Future<void> _seedAll(SharedPreferences prefs) async {
    final now = DateTime.now().toUtc();

    // 1. منسقو المملكة التجريبية #9901
    await prefs.setStringList(
      'intiqam_shared_k${demoKingdomNumber}_coordinators_v1',
      [
        jsonEncode({
          'uid': 'demo_coordinator',
          'name': 'معاينة: المنسق',
          'assigned_at': now.toIso8601String(),
        }),
      ],
    );

    // 2. ملف اللاعب التجريبي (demo_player) في المملكة 9901
    final profileRepo = LocalPlayerProfileRepository(
      scopedUserId: 'demo_player',
    );
    final demoPlayerProfile = PlayerProfile(
      id: 'demo_player',
      internalPlayerId: 'internal_demo_player',
      playerUid: 'DEMO-1001',
      playerName: 'سلطان المعاينة',
      castleName: 'قلعة المعاينة الرئيسية',
      castleLine: 'archers',
      kingdomNumber: demoKingdomNumber,
      kingdomName: 'مملكة المعاينة #$demoKingdomNumber',
      coordinatorName: 'معاينة: المنسق',
      allianceTag: '[DEMO]',
      castleLevel: 30,
      prestigeLevel: 5,
      princeLevel: 85,
      gloryLevel: 45,
      oldMonsterLevel: 210,
      newMonsterLevel: 120,
      combatPower: 48500000,
      oldTitanLevel: 280,
      newTitanLevel: 140,
      glandLevel: 24,
      starLevel: 5,
      eagleLevel: 18,
      eagleRank: 4,
      updatedAt: now,
      isInitialized: true,
      resources: const CastleResourceInventory(
        wheat: ResourceBalance(direct: 12000000, bag: 35000000),
        wood: ResourceBalance(direct: 10500000, bag: 28000000),
        iron: ResourceBalance(direct: 2100000, bag: 5400000),
        silver: ResourceBalance(direct: 450000, bag: 1200000),
        crystal: ResourceBalance(direct: 18000, bag: 42000),
      ),
      speedups: const CastleSpeedupInventory(
        m5: 120,
        m15: 60,
        h1: 48,
        h8: 12,
        boxes2h: 25,
      ),
      troops: const CastleTroopInventory(
        infantryByTier: {'t10': 140000, 't11': 180000, 't12': 120000},
        archersByTier: {
          't10': 140000,
          't11': 240000,
          't12': 190000,
          'super12': 95000,
          'armored': 25000,
        },
        cavalryByTier: {'t9': 150000, 't10': 110000},
      ),
    );
    await profileRepo.saveProfile(
      demoPlayerProfile,
      userId: 'demo_player',
      kingdomNumber: demoKingdomNumber,
    );
    await profileRepo.saveDetailedBoxes(
      const DetailedResourceBoxes(
        safeBoxes: {
          'wheat': {150000: 40, 500000: 25, 1500000: 10, 5000000: 2},
          'wood': {150000: 35, 500000: 20, 1500000: 8, 5000000: 2},
          'iron': {150000: 18, 500000: 10, 1500000: 4},
          'silver': {150000: 12, 500000: 6, 1500000: 2},
        },
      ),
      userId: 'demo_player',
      kingdomNumber: demoKingdomNumber,
    );
    await profileRepo.saveDetailedSpeedupStock(
      const DetailedSpeedupStock(
        universal: {'m5': 120, 'h1': 48, 'h8': 12},
        training: {'m5': 80, 'h1': 36},
        healing: {'m5': 100, 'h1': 40, 'h8': 6},
        boxes2h: 25,
        marchSpeedup25: 18,
        marchSpeedup50: 8,
        gloryCoins: 450,
      ),
      userId: 'demo_player',
      kingdomNumber: demoKingdomNumber,
    );

    // 3. سجلات الجيش المشتركة في المملكة (تظهر لقائد المملكة والمنسق)
    final demoRecords = [
      CoordinatorArmyRecord(
        id: 'army_demo_1',
        playerUid: 'DEMO-1001',
        castleName: 'قلعة المعاينة الرئيسية',
        kingdomNumber: demoKingdomNumber,
        allianceTag: '[DEMO]',
        combatPower: 48500000,
        troops: demoPlayerProfile.troops,
        recordedAt: now.subtract(const Duration(hours: 2)),
      ),
      CoordinatorArmyRecord(
        id: 'army_demo_2',
        playerUid: 'DEMO-1002',
        castleName: 'قلعة فارس الصحراء',
        kingdomNumber: demoKingdomNumber,
        allianceTag: '[DEMO]',
        combatPower: 52100000,
        troops: const CastleTroopInventory(
          infantryByTier: {'t11': 250000, 't12': 180000},
          archersByTier: {
            't11': 260000,
            't12': 180000,
            'super12': 110000,
            'armored': 30000,
          },
          cavalryByTier: {'t10': 200000},
        ),
        recordedAt: now.subtract(const Duration(hours: 1)),
      ),
      CoordinatorArmyRecord(
        id: 'army_demo_3',
        playerUid: 'DEMO-1003',
        castleName: 'قلعة صقر المملكة',
        kingdomNumber: demoKingdomNumber,
        allianceTag: '[DEMO]',
        combatPower: 39400000,
        troops: const CastleTroopInventory(
          infantryByTier: {'t10': 160000, 't11': 150000},
          archersByTier: {
            't10': 150000,
            't11': 140000,
            't12': 190000,
            'super12': 45000,
          },
          cavalryByTier: {'t9': 180000},
        ),
        recordedAt: now.subtract(const Duration(minutes: 40)),
      ),
    ];
    await prefs.setStringList(
      'intiqam_shared_k${demoKingdomNumber}_coordinator_army_records_v1',
      demoRecords.map((r) => r.toJson()).toList(),
    );

    // 4. حرب المعاينة المترابطة (تظهر للاعب والمنسق ومساعد المنسق وقائد المملكة)
    // نُنشئ جلسة منسق مؤقتة معزولة داخل المستودع فقط لتمرير فحص الصلاحية دون المساس بالجلسة العامة
    final prevSession = SupabaseAuthService.instance.currentSession;
    final prevMembership = ActiveKingdomService.instance.currentMembership;
    await SupabaseAuthService.instance.applyDemoSession(
      const UserSessionState(
        userId: 'demo_coordinator',
        email: 'coordinator@demo.local',
        displayName: 'معاينة: المنسق',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    await ActiveKingdomService.instance.setDemoKingdomContext(
      demoKingdomNumber,
      role: AppRole.coordinator,
    );
    try {
      final warRepo = LocalWarRepository(scopedUserId: 'demo_coordinator');
      // 4ب. حرب تجريبية مؤرشفة (تُحفظ وتُؤرشف قبل إنشاء الحرب النشطة لتجنب تعارض الحربين النشطتين)
      const archivedWarId = 'war_demo_9901_archived';
      final archivedWarDraft = WarEntity(
        id: archivedWarId,
        title: 'حرب الممالك السابقة (أرشيف) #$demoKingdomNumber',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        opponentKingdomNumber: 7701,
        startTime: now.subtract(const Duration(days: 7, hours: 12)),
        endTime: now.subtract(const Duration(days: 7)),
        coordinatorId: 'demo_coordinator',
        durationHours: 12,
        updateCount: 6,
        graceMinutes: 15,
        coordinatorInstructions: 'حرب مؤرشفة تجريبية للقراءة فقط.',
        kingdomId: 'kd_demo_$demoKingdomNumber',
        kingdomNumber: demoKingdomNumber,
        createdAt: now.subtract(const Duration(days: 8)),
        updatedAt: now.subtract(const Duration(days: 7)),
        lifecycleStage: WarLifecycleStage.entry,
        publishedAt: now.subtract(const Duration(days: 7, hours: 12)),
      );
      await warRepo.saveWar(
        archivedWarDraft,
        userId: 'demo_coordinator',
        kingdomNumber: demoKingdomNumber,
      );
      await warRepo.saveParticipant(
        const WarParticipant(
          id: 'part_demo_arch_1',
          warId: archivedWarId,
          playerId: 'demo_player',
          playerName: 'سلطان المعاينة',
          baselineArmy: 1100000,
          participationBudgetPct: 100,
          lockedBaselineSpeedups: 500,
          lockedBaselineResources: 60000000,
        ),
        kingdomNumber: demoKingdomNumber,
      );
      await warRepo.saveWar(
        archivedWarDraft.copyWith(
          status: WarStatus.archived,
          lifecycleStage: WarLifecycleStage.archived,
        ),
        userId: 'demo_coordinator',
        kingdomNumber: demoKingdomNumber,
      );

      final demoWar = WarEntity(
        id: demoWarId,
        title: 'حرب الممالك التجريبية #$demoKingdomNumber',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 8804,
        startTime: now.subtract(const Duration(hours: 2)),
        endTime: now.add(const Duration(hours: 10)),
        coordinatorId: 'demo_coordinator',
        durationHours: 12,
        updateCount: 6,
        graceMinutes: 15,
        coordinatorInstructions: 'حرب تجريبية مترابطة: أدخل بيانات الفترة النشطة كـ Player ثم راجعها كـ Coordinator أو Assistant.',
        kingdomId: 'kd_demo_$demoKingdomNumber',
        kingdomNumber: demoKingdomNumber,
        createdAt: now.subtract(const Duration(hours: 3)),
        updatedAt: now,
        lifecycleStage: WarLifecycleStage.entry,
        publishedAt: now.subtract(const Duration(hours: 2)),
      );
      await warRepo.saveWar(
        demoWar,
        userId: 'demo_coordinator',
        kingdomNumber: demoKingdomNumber,
      );

      final interval1 = WarInterval(
        id: '${demoWarId}_int_1',
        warId: demoWarId,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(hours: 2)),
        closeTime: now.subtract(const Duration(minutes: 45)),
        graceCloseTime: now.subtract(const Duration(minutes: 30)),
        manualStatus: 'closed',
        closedBy: 'demo_coordinator',
        closedAt: now.subtract(const Duration(minutes: 30)),
      );
      final interval2 = WarInterval(
        id: '${demoWarId}_int_2',
        warId: demoWarId,
        intervalNumber: 2,
        openTime: now.subtract(const Duration(minutes: 30)),
        closeTime: now.add(const Duration(minutes: 90)),
        graceCloseTime: now.add(const Duration(minutes: 105)),
      );
      await warRepo.saveInterval(interval1);
      await warRepo.saveInterval(interval2);

      final participants = [
        const WarParticipant(
          id: 'part_demo_1',
          warId: demoWarId,
          playerId: 'demo_player',
          playerName: 'سلطان المعاينة',
          baselineArmy: 1250000,
          participationBudgetPct: 100,
          lockedBaselineSpeedups: 701,
          lockedBaselineResources: 85000000,
          customAlias: 'النسر-1',
        ),
        const WarParticipant(
          id: 'part_demo_2',
          warId: demoWarId,
          playerId: 'DEMO-1002',
          playerName: 'فارس الصحراء',
          baselineArmy: 1200000,
          participationBudgetPct: 100,
          lockedBaselineSpeedups: 620,
          lockedBaselineResources: 72000000,
          customAlias: 'النسر-2',
        ),
        const WarParticipant(
          id: 'part_demo_3',
          warId: demoWarId,
          playerId: 'DEMO-1003',
          playerName: 'صقر المملكة',
          baselineArmy: 1015000,
          participationBudgetPct: 80,
          lockedBaselineSpeedups: 480,
          lockedBaselineResources: 55000000,
        ),
      ];
      for (final p in participants) {
        await warRepo.saveParticipant(p, kingdomNumber: demoKingdomNumber);
      }

      await warRepo.saveEntry(
        WarEntry(
          id: 'entry_demo_1',
          warId: demoWarId,
          intervalId: interval1.id,
          playerId: 'demo_player',
          intervalNumber: 1,
          recordedAt: now.subtract(const Duration(hours: 1)),
          armyLost: 18500,
          armyHealed: 14200,
          armyAdded: 5000,
          speedupsUsed: 24.5,
          resourcesUsed: 4200000,
          isApproved: true,
          approvedBy: 'demo_coordinator',
          approvedAt: now.subtract(const Duration(minutes: 40)),
          reviewStatus: EntryReviewStatus.approved,
          kingdomNumber: demoKingdomNumber,
        ),
      );
      await warRepo.saveEntry(
        WarEntry(
          id: 'entry_demo_2',
          warId: demoWarId,
          intervalId: interval2.id,
          playerId: 'DEMO-1002',
          intervalNumber: 2,
          recordedAt: now.subtract(const Duration(minutes: 10)),
          armyLost: 22000,
          armyHealed: 19500,
          armyAdded: 0,
          speedupsUsed: 31.0,
          resourcesUsed: 5800000,
          isApproved: false,
          reviewStatus: EntryReviewStatus.pendingReview,
          kingdomNumber: demoKingdomNumber,
        ),
      );

      await warRepo.saveOpponent(
        WarOpponentKingdom(
          id: 'opp_demo_8804',
          warId: demoWarId,
          kingdomNumber: 8804,
          leaderName: 'قائد الخصم 8804',
          allianceTag: '[OPP]',
          marchStatus: MarchStatus.idle,
          coordinatorNotes: 'خصم تجريبي لمتابعة التتبع والتنبيهات.',
        ),
      );
      await warRepo.saveOpponent(
        WarOpponentKingdom(
          id: 'opp_demo_8805',
          warId: demoWarId,
          kingdomNumber: 8805,
          leaderName: 'قائد الخصم 8805',
          allianceTag: '[OP2]',
          marchStatus: MarchStatus.marching,
          coordinatorNotes: 'خصم تجريبي ثانٍ لاختبار تعدد الخصوم والرادار.',
        ),
      );

      // 4ج. مجموعات تجريبية في المملكة 9901 ومملكة عزل ثانية 9902
      final dtService = DynamicWarTablesService.instance;
      if (dtService.groups.isEmpty) {
        dtService.createGroup(
          warId: 'kingdom_tables_$demoKingdomNumber',
          name: 'مجموعة الهجوم (تجريبي)',
          sideType: DynamicTableType.kingdom,
          memberNames: const ['سلطان المعاينة', 'فارس الصحراء'],
        );
        dtService.createGroup(
          warId: 'kingdom_tables_$demoKingdomNumber',
          name: 'مجموعة الدفاع (تجريبي)',
          sideType: DynamicTableType.kingdom,
          memberNames: const ['صقر المملكة'],
        );
      }

      const isolatedKingdom = 9902;
      final isolatedRepo = LocalPlayerProfileRepository(
        scopedUserId: 'demo_player_k9902',
      );
      if (!await isolatedRepo.hasProfile(
        userId: 'demo_player_k9902',
        kingdomNumber: isolatedKingdom,
      )) {
        await isolatedRepo.saveProfile(
          PlayerProfile(
            id: 'demo_player_k9902',
            internalPlayerId: 'internal_demo_player_k9902',
            playerUid: 'DEMO-9902',
            playerName: 'لاعب مملكة العزل 9902',
            castleName: 'قلعة العزل 9902',
            kingdomNumber: isolatedKingdom,
            combatPower: 420.5,
            castleLevel: 28,
            updatedAt: now,
            isInitialized: true,
          ),
          userId: 'demo_player_k9902',
          kingdomNumber: isolatedKingdom,
        );
      }
    } finally {
      if (prevSession.isAuthenticated) {
        await SupabaseAuthService.instance.applyDemoSession(prevSession);
      } else {
        await SupabaseAuthService.instance.signOut();
      }
      if (prevMembership != null) {
        await ActiveKingdomService.instance.setDemoKingdomContext(
          prevMembership.kingdomNumber,
          role: prevMembership.roleInKingdom,
        );
      } else {
        ActiveKingdomService.instance.clear();
      }
    }

    await prefs.setBool(_seedDoneKey, true);
  }
}
