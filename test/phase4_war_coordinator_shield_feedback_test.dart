import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/kingdom_protection_ranking_service.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/war/services/post_war_feedback_service.dart';
import 'package:intiqam_flutter/war/services/unified_war_service.dart';
import 'package:intiqam_flutter/war/war_stats_engine.dart';
import 'package:intiqam_flutter/war/widgets/super_ability_timer_widget.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    UnifiedWarService.instance.clearForTesting();
    UnifiedFeatureService.instance.clearForTesting();
    PostWarFeedbackService.instance.clearForTesting();
  });

  group('Phase 4: Consumption Modes & Snapshot Integrity', () {
    test('1. Cumulative & interval modes distinguish actual consumption vs stock change vs unentered vs zero', () {
      // Unentered (null)
      final unentered = WarStatsEngine.evaluateConsumptionMode(
        mode: WarConsumptionMode.cumulativeFromStart,
        baselineStock: 1000,
        previousStock: 1000,
        currentStock: null,
      );
      expect(unentered.classification, WarConsumptionClassification.unentered);
      expect(unentered.actualConsumption, isNull);

      // Snapshot diff WITHOUT addition/movement info must NOT be treated as pure consumption
      final stockOnly = WarStatsEngine.evaluateConsumptionMode(
        mode: WarConsumptionMode.betweenLastTwoEntries,
        baselineStock: 1000,
        previousStock: 900,
        currentStock: 750,
        hasAdditionMovementInfo: false,
      );
      expect(stockOnly.classification, WarConsumptionClassification.stockChange);
      expect(stockOnly.isPureConsumptionKnown, isFalse);
      expect(stockOnly.actualConsumption, isNull);
      expect(stockOnly.stockChange, -150);

      // With addition/movement info: 900 + 100 added - 750 = 250 actual consumption
      final pure = WarStatsEngine.evaluateConsumptionMode(
        mode: WarConsumptionMode.betweenLastTwoEntries,
        baselineStock: 1000,
        previousStock: 900,
        currentStock: 750,
        explicitAddedDuringWindow: 100,
        hasAdditionMovementInfo: true,
      );
      expect(pure.classification, WarConsumptionClassification.actualConsumption);
      expect(pure.isPureConsumptionKnown, isTrue);
      expect(pure.actualConsumption, 250);

      // Actual zero
      final zero = WarStatsEngine.evaluateConsumptionMode(
        mode: WarConsumptionMode.cumulativeFromStart,
        baselineStock: 1000,
        previousStock: 1000,
        currentStock: 1000,
        explicitAddedDuringWindow: 0,
        hasAdditionMovementInfo: true,
      );
      expect(zero.classification, WarConsumptionClassification.actualZero);
      expect(zero.actualConsumption, 0);

      // Hybrid/fallback does NOT invent formula
      final hybrid = WarStatsEngine.evaluateConsumptionMode(
        mode: WarConsumptionMode.hybridOrFallback,
        baselineStock: 1000,
        previousStock: 900,
        currentStock: 750,
      );
      expect(hybrid.isPendingProductDecision, isTrue);
      expect(hybrid.actualConsumption, isNull);
    });
  });

  group('Phase 4: Player Profile <-> War Integration & Privacy', () {
    test('2. Baseline snapshot reads Phase 3 profile & respects privacy', () async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'p1');
      final profile = PlayerProfile(
        id: 'prof_p1',
        playerName: 'سلطان',
        playerUid: 'p1',
        kingdomNumber: 1205,
        troops: const CastleTroopInventory(
          infantryByTier: {'مدرع': 50000},
        ),
        speedups: const CastleSpeedupInventory(h1: 120),
        isPrivacyEnabled: true,
        updatedAt: DateTime.now().toUtc(),
      );
      await repo.saveProfile(profile, userId: 'p1', kingdomNumber: 1205);

      // Coordinator without consent sees hidden
      final hiddenSnap = await UnifiedWarService.instance
          .captureBaselineFromProfileRepository(
            warId: 'w1',
            userId: 'p1',
            kingdomNumber: 1205,
            actorUserId: 'coord1',
            actorRole: AppRole.coordinator,
            profileRepository: repo,
          );
      expect(hiddenSnap.dataStatus, 'hidden');
      expect(hiddenSnap.castleTroopsTotal, isNull);

      // Player themselves gets full profile without re-entering
      final ownSnap = await UnifiedWarService.instance
          .captureBaselineFromProfileRepository(
            warId: 'w1',
            userId: 'p1',
            kingdomNumber: 1205,
            actorUserId: 'p1',
            actorRole: AppRole.player,
            profileRepository: repo,
          );
      expect(ownSnap.castleTroopsTotal, 50000);
      expect(ownSnap.speedupsHours, 120);
      expect(ownSnap.source, 'player_profile_v3');
    });
  });

  group('Phase 4: Live Shield & Anti-Spy Ranking', () {
    test('3. Sorts by nearest expiry, separates notEntered, isolates Owner, respects privacy', () async {
      final now = DateTime.utc(2026, 12, 25, 12, 0);
      final svc = KingdomProtectionRankingService();
      final profiles = <PlayerProfile>[
        PlayerProfile(
          id: 'prof_u2',
          playerName: 'قلعة ب',
          playerUid: 'u2',
          kingdomNumber: 1205,
          peaceShieldExpiresAt: now.add(const Duration(hours: 5)),
          isPrivacyEnabled: false,
          updatedAt: now,
        ),
        PlayerProfile(
          id: 'prof_u1',
          playerName: 'قلعة أ',
          playerUid: 'u1',
          kingdomNumber: 1205,
          peaceShieldExpiresAt: now.add(const Duration(hours: 2)),
          isPrivacyEnabled: false,
          updatedAt: now,
        ),
        PlayerProfile(
          id: 'prof_u3',
          playerName: 'قلعة ج (غير مدخل)',
          playerUid: 'u3',
          kingdomNumber: 1205,
          peaceShieldExpiresAt: null,
          isPrivacyEnabled: false,
          updatedAt: now,
        ),
        PlayerProfile(
          id: 'prof_u4',
          playerName: 'قلعة د (خاصة)',
          playerUid: 'u4',
          kingdomNumber: 1205,
          peaceShieldExpiresAt: now.add(const Duration(hours: 1)),
          isPrivacyEnabled: true,
          updatedAt: now,
        ),
      ];

      // Owner must be blocked
      expect(
        () => svc.fetchRanking(
          viewerUserId: 'owner1',
          viewerRole: AppRole.owner,
          kingdomNumber: 1205,
          itemType: ProtectionItemType.peaceShield,
          nowUtc: now,
          offlineProfilesOverride: profiles,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      final ranked = await svc.fetchRanking(
        viewerUserId: 'coord1',
        viewerRole: AppRole.coordinator,
        kingdomNumber: 1205,
        itemType: ProtectionItemType.peaceShield,
        nowUtc: now,
        offlineProfilesOverride: profiles,
      );

      expect(ranked.length, 4);
      expect(ranked[0].userId, 'u1'); // 2h (nearest)
      expect(ranked[1].userId, 'u2'); // 5h
      expect(ranked[2].userId, 'u3');
      expect(ranked[2].status, ProtectionStatus.notEntered);
      expect(ranked[3].userId, 'u4');
      expect(ranked[3].status, ProtectionStatus.hidden);
      expect(ranked[3].expiresAtUtc, isNull);
      expect(ranked.every((e) => e.isLiveBackend == false), isTrue);
    });
  });

  group('Phase 4: Super (1h/16h), 15 Daily Traits (00:00 GMT), & Enemy Marches', () {
    test('4. Super 1h + 16h cycle, 5/5/5 traits, idempotency, and 00:00 GMT reset', () {
      final start = DateTime.utc(2026, 12, 25, 22, 0);
      final entry = SuperAbilityEntry(
        playerId: 'p1',
        playerName: 'قائد',
        nowUtc: start,
      );

      expect(entry.infantryRemaining, 5);
      expect(entry.archersRemaining, 5);
      expect(entry.cavalryRemaining, 5);
      expect(entry.remainingAttributes, 15);

      entry.activate(nowUtc: start);
      expect(entry.state, SuperAbilityState.active);
      expect(entry.endedAt, start.add(const Duration(hours: 1)));
      expect(entry.nextRegenerationAtUtc, start.add(const Duration(hours: 16)));

      // Idempotent trait usage
      final ok1 = entry.useTrait(
        category: TraitCategory.infantry,
        count: 2,
        idempotencyKey: 'req_1',
        nowUtc: start,
      );
      final okDup = entry.useTrait(
        category: TraitCategory.infantry,
        count: 2,
        idempotencyKey: 'req_1',
        nowUtc: start,
      );
      expect(ok1, isTrue);
      expect(okDup, isFalse);
      expect(entry.infantryRemaining, 3);

      // 00:00 GMT reset
      final afterMidnight = DateTime.utc(2026, 12, 26, 0, 5);
      entry.syncState(nowUtc: afterMidnight);
      expect(entry.infantryRemaining, 5);
      expect(entry.archersRemaining, 5);
      expect(entry.cavalryRemaining, 5);
      expect(entry.state, SuperAbilityState.cooldown); // still in 16h cycle

      // After 16h cycle
      entry.syncState(nowUtc: start.add(const Duration(hours: 16)));
      expect(entry.state, SuperAbilityState.inactive);
    });

    test('5. Enemy marches prevent 2 active timers per player & log duration edits', () async {
      final warSvc = UnifiedWarService.instance;
      final m1 = await warSvc.launchMarch(
        warId: 'w1',
        kingdomNumber: 1205,
        senderUserId: 'opp_p1',
        senderName: 'خصم 1',
        targetName: 'العرش',
        marchType: WarMarchType.rally,
        duration: const Duration(minutes: 3),
        isOpponentRally: true,
      );

      // Second active opponent march for same player in same war must fail
      await expectLater(
        () => warSvc.launchMarch(
          warId: 'w1',
          kingdomNumber: 1205,
          senderUserId: 'opp_p1',
          senderName: 'خصم 1',
          targetName: 'المنارة',
          marchType: WarMarchType.rally,
          duration: const Duration(minutes: 2),
          isOpponentRally: true,
        ),
        throwsStateError,
      );

      // Adjust duration -> audit log recorded
      warSvc.adjustMarchSeconds(
        marchId: m1.id,
        deltaSeconds: 30,
        actorUserId: 'coord1',
        isManager: true,
      );
      expect(warSvc.marchAuditLogs.length, 1);
      expect(warSvc.marchAuditLogs.first.actorUserId, 'coord1');
      expect(warSvc.marchAuditLogs.first.previousDurationSeconds, 180);
      expect(warSvc.marchAuditLogs.first.newDurationSeconds, 210);
    });
  });

  group('Phase 4: Post-War Notes & Objections', () {
    test('6. Anonymous feedback hides author from coordinator & enforces review permissions', () async {
      final svc = PostWarFeedbackService.instance;
      final created = await svc.submitFeedback(
        warId: 'w1',
        kingdomNumber: 1205,
        category: PostWarFeedbackCategory.objection,
        content: 'اعتراض على احتساب فترة 2',
        isAnonymous: true,
        authorUserId: 'player_99',
        authorDisplayName: 'لاعب سري',
        authorRole: AppRole.player,
      );
      expect(created.authorUserId, 'player_99'); // author sees own

      final coordView = svc.getFeedbackForWar(
        warId: 'w1',
        viewerUserId: 'coord1',
        viewerRole: AppRole.coordinator,
      );
      expect(coordView.length, 1);
      expect(coordView.first.authorUserId, isNull);
      expect(coordView.first.authorDisplayName, 'مجهول الهوية');

      // Player cannot review
      await expectLater(
        () => svc.reviewFeedback(
          feedbackId: created.id,
          nextStatus: PostWarFeedbackStatus.reviewed,
          reviewerUserId: 'player_2',
          reviewerRole: AppRole.player,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // Coordinator can review
      final reviewed = await svc.reviewFeedback(
        feedbackId: created.id,
        nextStatus: PostWarFeedbackStatus.reviewed,
        reviewerUserId: 'coord1',
        reviewerRole: AppRole.coordinator,
      );
      expect(reviewed.reviewStatus, PostWarFeedbackStatus.reviewed);
    });
  });

  group('Phase 4: Responsive Coordinator Desktop vs Mobile', () {
    testWidgets('7. WarManagementScreen renders Desktop DataTable >=768px and Mobile Priority Cards <768px', (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'coord_resp_test',
          email: 'coord@kingdom1205.com',
          primaryRole: AppRole.coordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
        ),
      );
      final repo = OfflineFirstWarRepository();
      final war = WarEntity(
        id: 'war_resp_1',
        title: 'حرب المملكة اختبار',
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        startTime: DateTime.now().toUtc(),
        kingdomNumber: 1205,
      );
      await repo.saveWar(war, kingdomNumber: 1205);
      await repo.generateDefaultIntervals(war);
      await repo.saveParticipant(
        const WarParticipant(
          id: 'part_1',
          warId: 'war_resp_1',
          playerId: 'u1',
          playerName: 'فارس المملكة',
          baselineArmy: 100000,
        ),
        kingdomNumber: 1205,
      );

      // Desktop 1280x800
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WarManagementScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.coordinator,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to Kingdom sub-view -> Entries grid
      await tester.tap(find.byKey(const Key('war_hub_kingdom_icon')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kingdom_sub_entries_grid_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('coordinator_desktop_entries_grid_1')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_mobile_priority_cards_1')), findsNothing);

      // Mobile 360x800
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('coordinator_mobile_priority_cards_1')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_desktop_entries_grid_1')), findsNothing);
    });
  });
}
