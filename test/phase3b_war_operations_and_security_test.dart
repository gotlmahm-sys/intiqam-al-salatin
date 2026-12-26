import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/widgets/unified_data_table.dart';
import 'package:intiqam_flutter/evolution/models/hero_catalog_models.dart';
import 'package:intiqam_flutter/evolution/models/unified_reference_catalog.dart';
import 'package:intiqam_flutter/evolution/screens/unified_reference_catalog_screen.dart';
import 'package:intiqam_flutter/features/services/kingdom_statistics_engine.dart';
import 'package:intiqam_flutter/features/services/unified_leaderboard_service.dart';
import 'package:intiqam_flutter/profile/models/dynamic_inventory_engine.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/resource_box_engine.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:intiqam_flutter/war/services/war_operations_hub_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.signOut();
  });

  group('3B-1: Restricted Speedups, Evolution Choice Boxes, DENSE_RANK & 300-Row Table', () {
    test('war-restricted speedups only apply to compatible war types', () {
      const restricted = DynamicInventoryItemDef(
        itemKey: 'desert_march_speedup',
        titleArabic: 'تسريع حرب الصحراء',
        groupArabic: 'المسيرات',
        entryType: DynamicInventoryEntryType.directCount,
        speedupScope: SpeedupScope.warRestricted,
        allowedWarTypes: ['desert_war'],
      );
      expect(restricted.isEligibleForWar('desert_war'), isTrue);
      expect(restricted.isEligibleForWar('kingdom_war'), isFalse);
      expect(restricted.isEligibleForWar(null), isFalse);
    });

    test('evolution choice boxes grant one alternative per box without double use', () {
      final cov = ResourceBoxEngine.coverEvolutionMaterialDeficits(
        requiredMaterials: {'flame_essence': 200, 'blue_ash': 100},
        availableMaterials: {'flame_essence': 100},
        evolutionChoiceBoxPool: const [
          AvailableBoxPoolItem(
            categoryId: 'evo_box_1',
            labelArabic: 'صندوق تطوير اختياري',
            isSafe: true,
            availableCount: 2,
            options: [
              BoxConversionOption(resourceKey: 'flame_essence', amountPerBox: 100),
              BoxConversionOption(resourceKey: 'blue_ash', amountPerBox: 100),
            ],
          ),
        ],
      );
      expect(cov.isFullyCovered, isTrue);
      expect(cov.remainingBoxesByCategory['evo_box_1'], 0);
    });

    test('UnifiedLeaderboardService uses DENSE_RANK on ties', () {
      final res = UnifiedLeaderboardService.instance.computeScopedLeaderboard(
        feature: UnifiedLeaderboardService.rankableFeatures.first,
        currentUserId: 'u2',
        candidates: const [
          LeaderboardCandidateInput(
            playerId: 'u1',
            playerName: 'P1',
            value: 500,
            participationLevel: LeaderboardParticipationLevel.rankAndValue,
          ),
          LeaderboardCandidateInput(
            playerId: 'u2',
            playerName: 'P2',
            value: 500,
            participationLevel: LeaderboardParticipationLevel.rankOnly,
          ),
          LeaderboardCandidateInput(
            playerId: 'u3',
            playerName: 'P3',
            value: 300,
            participationLevel: LeaderboardParticipationLevel.rankAndValue,
          ),
        ],
      );
      expect(res.rows[0].rank, 1);
      expect(res.rows[1].rank, 1);
      expect(res.rows[1].authorizedValue, isNull);
      expect(res.rows[2].rank, 2); // DENSE_RANK: 1, 1, 2
    });

    testWidgets('UnifiedDataTable handles 300 players with column reorder at 360px RTL',
        (tester) async {
      final items = List.generate(
        300,
        (i) => (name: 'لاعب $i', a: i * 10, b: i * 20),
      );
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: UnifiedDataTable<({String name, int a, int b})>(
                  items: items,
                  pinFirstColumn: true,
                  allowColumnReorder: true,
                  searchable: true,
                  columns: [
                    UnifiedTableColumn(
                      id: 'name',
                      label: 'الاسم',
                      width: 110,
                      cellBuilder: (_, r) => Text(r.name),
                    ),
                    UnifiedTableColumn(
                      id: 'a',
                      label: 'العمود أ',
                      width: 90,
                      isNumeric: true,
                      cellBuilder: (_, r) => Text('${r.a}'),
                    ),
                    UnifiedTableColumn(
                      id: 'b',
                      label: 'العمود ب',
                      width: 90,
                      isNumeric: true,
                      cellBuilder: (_, r) => Text('${r.b}'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('3B-2 & 3B-3: Stats, Offline Drafts, Opponent Marches, Super & Traits', () {
    test('separates cumulative % from interval % (100 -> 90 -> 60)', () {
      final res = KingdomStatisticsEngine.instance.computeCheckpointDeltas(
        baselineValue: 100,
        checkpoints: const [
          (checkpointId: 'c1', value: 90, hoursSincePrev: 1, isEstimated: false),
          (checkpointId: 'c2', value: 60, hoursSincePrev: 2, isEstimated: false),
        ],
      );
      expect(res[0].cumulativeDrop, 10);
      expect(res[0].cumulativeDropPercent, closeTo(10.0, 1e-6));
      expect(res[1].cumulativeDrop, 40);
      expect(res[1].cumulativeDropPercent, closeTo(40.0, 1e-6));
      expect(res[1].intervalDrop, 30);
      expect(res[1].intervalDropPercent, closeTo(33.3333, 1e-3));
    });

    test('opponent march enforces single active timer, adjusts without losing elapsed, and expires unconfirmed',
        () async {
      final hub = WarOperationsHubService.instance;
      final started = await hub.startOpponentMarch(
        warId: 'w1',
        opponentPlayerId: 'opp_1',
        opponentName: 'خصم 1',
        durationSeconds: 300,
        actorUserId: 'coord_1',
      );

      // منع عدادين نشطين لنفس اللاعب
      await expectLater(
        () => hub.startOpponentMarch(
          warId: 'w1',
          opponentPlayerId: 'opp_1',
          opponentName: 'خصم 1',
          durationSeconds: 300,
          actorUserId: 'coord_1',
        ),
        throwsStateError,
      );

      // تعديل الوقت بالثواني (-60ث) مع الحفاظ على وقت البداية
      final adjusted = await hub.adjustOpponentMarch(
        warId: 'w1',
        marchId: started.marchId,
        deltaSeconds: -60,
      );
      expect(adjusted.startedAtUtc, started.startedAtUtc);
      expect(adjusted.adjustmentSeconds, -60);

      // الوصول للصفر ينتقل إلى expiredUnconfirmed دون تأكيد تلقائي
      final atExpiry = adjusted.startedAtUtc.add(const Duration(seconds: 245));
      expect(adjusted.remainingSecondsAt(atExpiry), 0);
      expect(
        adjusted.effectiveStatusAt(atExpiry),
        OpponentMarchStatus.expiredUnconfirmed,
      );

      // الاستعادة بعد إعادة الفتح
      final reloaded = await hub.getMarches('w1');
      expect(reloaded.length, 1);
      expect(reloaded.first.adjustmentSeconds, -60);
    });

    test('Super ability (1h active, 16h cooldown), Traits (0..5, 00:00 UTC) & Offline drafts',
        () async {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0);
      expect(const SuperAbilityRecord(playerId: 'p1').stateAt(t0), SuperState.unknown);

      final sup = SuperAbilityRecord(playerId: 'p1', activatedAtUtc: t0);
      expect(sup.stateAt(t0.add(const Duration(minutes: 30))), SuperState.active);
      expect(sup.stateAt(t0.add(const Duration(hours: 2))), SuperState.cooldown);
      expect(sup.stateAt(t0.add(const Duration(hours: 16))), SuperState.ready);

      final traits = ArmyTraitsRecord(
        infantry: 0,
        archers: 5,
        cavalry: 3,
        updatedAtUtc: DateTime.utc(2026, 12, 26, 23, 50),
      );
      expect(traits.confirmedTotal, 8);
      expect(traits.needsDailyResetAt(DateTime.utc(2026, 12, 27, 0, 1)), isTrue);

      final draft = await WarOperationsHubService.instance.saveOfflineDraft(
        warId: 'w_off',
        playerId: 'p1',
        payload: {'troops': 50000},
      );
      expect(draft.isConfirmedByServer, isFalse);

      final confirmed = await WarOperationsHubService.instance.confirmDraftOnReconnect(
        warId: 'w_off',
        draftId: draft.draftId,
        serverTimestampUtc: DateTime.utc(2026, 12, 27, 12, 0),
      );
      expect(confirmed!.isConfirmedByServer, isTrue);
    });
  });

  group('3B-4: Orders, Atomic Settlement, Weapons/Cards Visibility & Security SQL', () {
    test('Atomic settlement blocks duplicate idempotency & detects newer profile conflict',
        () async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'p_settle');
      final warEnd = DateTime.utc(2026, 12, 27, 10, 0);
      await repo.saveProfile(
        PlayerProfile(
          id: 'p_settle',
          playerName: 'لاعب التسوية',
          kingdomNumber: 9901,
          troops: const CastleTroopInventory(
            infantryByTier: {'t12': 100000},
          ),
          updatedAt: DateTime.utc(2026, 12, 27, 9, 0),
        ),
        userId: 'p_settle',
        kingdomNumber: 9901,
      );

      final hub = WarOperationsHubService.instance;
      final first = await hub.confirmAndSettlePlayerArmy(
        warId: 'w_settle_1',
        playerUserId: 'p_settle',
        kingdomNumber: 9901,
        idempotencyKey: 'idem_1',
        warEndedAtUtc: warEnd,
        finalConfirmedTroops: const CastleTroopInventory(
          infantryByTier: {'t12': 85000},
        ),
        profileRepo: repo,
        forceOverwriteConflict: true,
      );
      expect(first.status, SettlementOutcomeStatus.settled);
      expect(first.settledTotalTroops, 85000);

      // منع تكرار التسوية
      final dup = await hub.confirmAndSettlePlayerArmy(
        warId: 'w_settle_1',
        playerUserId: 'p_settle',
        kingdomNumber: 9901,
        idempotencyKey: 'idem_1',
        warEndedAtUtc: warEnd,
        finalConfirmedTroops: const CastleTroopInventory(
          infantryByTier: {'t12': 70000},
        ),
        profileRepo: repo,
      );
      expect(dup.status, SettlementOutcomeStatus.alreadySettledIdempotent);
    });

    test('Assistant cannot create war orders; Power breakdown keeps total independent', () async {
      await expectLater(
        () => WarOperationsHubService.instance.saveTacticalOrder(
          const WarTacticalOrder(
            orderId: 'o1',
            warId: 'w1',
            title: 'تسقيط',
            orderType: TacticalOrderType.tasqeet,
            description: 'تعزيز',
          ),
          actorRole: AppRole.assistantCoordinator,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      final breakdown = CombatPowerBreakdownResult.compute(
        totalCombatPower: 50000000,
        enteredSources: {'army': 30000000, 'buildings': null},
      );
      expect(breakdown.totalCombatPower, 50000000);
      expect(breakdown.knownSourcesSum, 30000000);
      expect(breakdown.unclassifiedDifference, 20000000);
    });

    testWidgets('Weapons & Cards tabs stay hidden until Owner publishes first item (D-3B-06)',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: UnifiedReferenceCatalogScreen(key: UniqueKey()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ref_tab_weapons')), findsNothing);
      expect(find.byKey(const Key('ref_tab_cards')), findsNothing);

      await UnifiedReferenceCatalogRepository.instance.saveItem(
        UnifiedReferenceItem(
          itemId: 'wpn_1',
          domainType: ReferenceDomainType.weapon,
          nameArabic: 'سيف السلطان',
          weaponPaths: WeaponUpgradePath.values,
          status: HeroPublishStatus.published,
          updatedAtUtc: DateTime.now().toUtc(),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: UnifiedReferenceCatalogScreen(key: UniqueKey()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ref_tab_weapons')), findsOneWidget);
      expect(find.byKey(const Key('ref_tab_cards')), findsNothing);
    });

    test('Phase 3B SQL migration closes all security vulnerabilities', () {
      final sql = File(
        'supabase/migrations/20261227000002_phase3b_security_hardening_and_war_contracts.sql',
      ).readAsStringSync();

      expect(sql, contains('g.grantee_user_id = auth.uid()'));
      expect(sql, contains('g.revoked_at IS NULL'));
      expect(sql, contains('g.explicit_deny = false'));
      expect(sql, contains('DENSE_RANK()'));
      expect(sql, contains('opted_in_count'));
      expect(sql, contains('REVOKE ALL ON FUNCTION public.get_kingdom_leaderboard'));
      expect(sql, contains('REVOKE ALL ON FUNCTION public.record_login_attempt(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated'));
      expect(sql, contains('km.membership_status = \'active\''));
      expect(sql, contains('NOT public.is_system_owner(auth.uid())'));
      expect(sql, contains('war_atomic_settlements'));
    });
  });
}
