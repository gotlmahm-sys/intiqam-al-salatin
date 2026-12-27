import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/network_connectivity_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/speedup_consumption_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/war_stats_engine.dart';
import 'package:intiqam_flutter/war/widgets/coordinator_review_queue_panel.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const testKingdom = 1205;
  const coordUserId = 'coord_p2_e2e';
  const playerUserId = 'player_p2_e2e';

  late StorageScopeResolver scopeResolver;
  late LocalPlayerProfileRepository profileRepo;
  late LocalWarRepository localRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ActiveKingdomService.resetForTesting();
    SupabaseAuthService.resetForTesting();

    scopeResolver = StorageScopeResolver(fixedUserId: coordUserId);
    final speedupRepo = LocalSpeedupConsumptionRepository(
      scopeResolver: scopeResolver,
      scopedUserId: coordUserId,
    );
    profileRepo = LocalPlayerProfileRepository(
      scopeResolver: scopeResolver,
      scopedUserId: coordUserId,
      speedupConsumptionRepo: speedupRepo,
    );
    localRepo = LocalWarRepository(
      scopeResolver: scopeResolver,
      speedupRepo: speedupRepo,
      profileRepo: profileRepo,
    );

    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: coordUserId,
        email: 'coord@kingdom1205.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    await ActiveKingdomService.instance.setActiveKingdomForTesting(
      testKingdom,
      role: AppRole.coordinator,
    );
  });

  tearDown(() {
    ActiveKingdomService.resetForTesting();
    SupabaseAuthService.resetForTesting();
  });

  group('Phase 2: دورة الحروب الكاملة ومساحة عمل المنسق وتجربة اللاعب', () {
    test('1. Full War Lifecycle: Create -> Participants -> Intervals -> Submit -> Request Correction -> Resubmit -> Approve -> Close Interval -> Settle -> Archive', () async {
      final now = DateTime.now().toUtc();

      // تجهيز مخزون اللاعب للتسوية النهائية
      await profileRepo.saveProfile(
        PlayerProfile(
          id: 'prof_p2',
          playerUid: playerUserId,
          playerName: 'فارس النخبة',
          kingdomNumber: testKingdom,
          updatedAt: now,
          speedups: const CastleSpeedupInventory(h1: 120),
          resources: const CastleResourceInventory(
            wheat: ResourceBalance(direct: 100),
          ),
        ),
        userId: playerUserId,
        kingdomNumber: testKingdom,
      );

      // 1. إنشاء الحرب + مشارك + فترات
      final war = WarEntity(
        id: 'war_full_lifecycle_01',
        title: 'حرب المملكة الشاملة #1205',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        kingdomNumber: testKingdom,
        opponentKingdomNumber: 888,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 15,
      );
      await localRepo.saveWar(war, kingdomNumber: testKingdom);

      final interval = WarInterval(
        id: 'itv_full_1',
        warId: war.id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 25)),
        closeTime: now.add(const Duration(minutes: 35)),
        graceCloseTime: now.add(const Duration(minutes: 50)),
      );
      await localRepo.saveInterval(interval, kingdomNumber: testKingdom);

      const participant = WarParticipant(
        id: 'part_full_1',
        warId: 'war_full_lifecycle_01',
        playerId: playerUserId,
        playerName: 'فارس النخبة',
        baselineArmy: 1000000,
        lockedBaselineSpeedups: 120,
      );
      await localRepo.saveParticipant(participant, kingdomNumber: testKingdom);

      // 2. اللاعب يرسل إدخالاً أولياً
      final firstEntry = WarEntry(
        id: 'entry_full_1',
        warId: war.id,
        intervalId: interval.id,
        playerId: playerUserId,
        intervalNumber: 1,
        recordedAt: now,
        armyLost: 150000,
        armyHealed: 50000,
        armyAdded: 20000,
        speedupsUsed: 30.0,
        kingdomNumber: testKingdom,
        reviewStatus: EntryReviewStatus.submitted,
        idempotencyKey: 'idem_${war.id}_${interval.id}_${playerUserId}_1',
      );
      await localRepo.saveEntry(
        firstEntry,
        interval: interval,
        serverTimeUtc: now,
        kingdomNumber: testKingdom,
      );

      // التحقق من المعادلة المعتمدة: max(0, 1,000,000 - 150,000 + 50,000 + 20,000) = 920,000
      expect(
        WarStatsEngine.computeArmyStats(
          baselineArmy: participant.baselineArmy,
          armyLost: firstEntry.armyLost,
          armyHealed: firstEntry.armyHealed,
          armyAdded: firstEntry.armyAdded,
        ).currentArmy,
        equals(920000),
      );

      // 3. المنسق يطلب تصحيح الإدخال مع سبب موثق
      await localRepo.rejectEntry(
        firstEntry.id,
        coordinatorId: coordUserId,
        reason: 'يرجى مطابقة ساعات التسريع مع تقرير المستشفى',
        requestCorrection: true,
        warId: war.id,
        kingdomNumber: testKingdom,
      );

      var entries = await localRepo.getEntries(
        war.id,
        kingdomNumber: testKingdom,
      );
      expect(entries.length, 1);
      expect(entries.first.reviewStatus, EntryReviewStatus.needsCorrection);
      expect(
        entries.first.rejectionReason,
        'يرجى مطابقة ساعات التسريع مع تقرير المستشفى',
      );

      // 4. اللاعب يعيد إرسال نسخة مصححة مع بقاء السجل السابق دون حذف
      final revisedEntry = WarEntry(
        id: 'entry_full_2',
        warId: war.id,
        intervalId: interval.id,
        playerId: playerUserId,
        intervalNumber: 1,
        recordedAt: now.add(const Duration(minutes: 2)),
        armyLost: 150000,
        armyHealed: 50000,
        armyAdded: 20000,
        speedupsUsed: 25.0,
        kingdomNumber: testKingdom,
        revisionVersion: 2,
        reviewStatus: EntryReviewStatus.submitted,
        idempotencyKey: 'idem_${war.id}_${interval.id}_${playerUserId}_2',
      );
      await localRepo.saveEntry(
        revisedEntry,
        interval: interval,
        serverTimeUtc: now.add(const Duration(minutes: 2)),
        kingdomNumber: testKingdom,
      );

      // 5. المنسق يعتمد النسخة المصححة رسمياً
      await localRepo.approveEntry(
        revisedEntry.id,
        coordinatorId: coordUserId,
        warId: war.id,
        kingdomNumber: testKingdom,
      );

      final authoritative = await localRepo.getAuthoritativeEntries(
        war.id,
        kingdomNumber: testKingdom,
      );
      expect(authoritative.length, 1);
      expect(authoritative.first.id, revisedEntry.id);
      expect(authoritative.first.reviewStatus, EntryReviewStatus.approved);

      // 6. إغلاق الفترة يدوياً
      await localRepo.closeInterval(
        war.id,
        interval.id,
        closedBy: coordUserId,
        kingdomNumber: testKingdom,
      );
      final updatedIntervals = await localRepo.getIntervals(
        war.id,
        kingdomNumber: testKingdom,
      );
      expect(
        updatedIntervals.first.getStatus(currentTime: now),
        IntervalStatus.closed,
      );

      // 7. تسوية الحرب الذرية + الأرشفة
      final settlement = await localRepo.settleWarConsumption(
        war.id,
        settledBy: coordUserId,
        userId: playerUserId,
        kingdomNumber: testKingdom,
      );
      expect(settlement.totalSpeedupHours, 25.0);

      await localRepo.archiveWar(
        war.id,
        archivedBy: coordUserId,
        kingdomNumber: testKingdom,
      );
      final archivedWar = await localRepo.getWarById(
        war.id,
        kingdomNumber: testKingdom,
      );
      expect(archivedWar?.status, WarStatus.archived);
      expect(archivedWar?.isSettled, isTrue);

      // سجل التدقيق يوثق طلب التصحيح + الاعتماد + إغلاق الفترة + التسوية + الأرشفة
      final logs = await localRepo.getAuditLogs(
        war.id,
        kingdomNumber: testKingdom,
      );
      expect(logs.any((l) => l.action == 'request_entry_correction'), isTrue);
      expect(
        logs.any((l) => l.action == 'approve_entry_authoritative'),
        isTrue,
      );
      expect(logs.any((l) => l.action == 'close_interval_manual'), isTrue);
      expect(logs.any((l) => l.action == 'archive_war'), isTrue);
    });

    testWidgets(
      '2. CoordinatorReviewQueuePanel filters & searches player entries cleanly',
      (tester) async {
        final now = DateTime.now().toUtc();
        final war = WarEntity(
          id: 'war_queue_ui_1',
          title: 'حرب مراجعة المنسق',
          status: WarStatus.active,
          kingdomNumber: testKingdom,
          opponentKingdomNumber: 777,
          startTime: now.subtract(const Duration(minutes: 20)),
        );
        final interval = WarInterval(
          id: 'itv_q_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 20)),
          closeTime: now.add(const Duration(minutes: 40)),
          graceCloseTime: now.add(const Duration(minutes: 55)),
        );
        const p1 = WarParticipant(
          id: 'pq_1',
          warId: 'war_queue_ui_1',
          playerId: 'p_alpha',
          playerName: 'صقر الشمال',
          baselineArmy: 500000,
        );
        const p2 = WarParticipant(
          id: 'pq_2',
          warId: 'war_queue_ui_1',
          playerId: 'p_beta',
          playerName: 'نمر الصحراء',
          baselineArmy: 600000,
        );
        final e1 = WarEntry(
          id: 'eq_1',
          warId: war.id,
          intervalId: interval.id,
          playerId: p1.playerId,
          intervalNumber: 1,
          recordedAt: now,
          armyLost: 10000,
          reviewStatus: EntryReviewStatus.needsCorrection,
          rejectionReason: 'نقص بيانات التسريعات',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: CoordinatorReviewQueuePanel(
                  war: war,
                  intervals: [interval],
                  participants: const [p1, p2],
                  entries: [e1],
                  currentRole: AppRole.coordinator,
                  canManageParticipants: true,
                  canReviewAndApprove: true,
                  canInputOnBehalf: true,
                  canManageIntervals: true,
                  kpiBar: const SizedBox.shrink(),
                  formatTime: (t) => t.toIso8601String().substring(11, 16),
                  onApproveEntry: (_) async {},
                  onRejectEntry: (_, _) {},
                  onEditOrInputEntry: (_, _) {},
                  onShowHistory: (_, _, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('صقر الشمال'), findsOneWidget);
        expect(find.text('نمر الصحراء'), findsOneWidget);
        expect(find.textContaining('نقص بيانات التسريعات'), findsOneWidget);

        // تصفية على "لم يُرسل"
        final notSubmittedChip = find.byKey(
          const Key('review_filter_notSubmitted'),
        );
        await tester.ensureVisible(notSubmittedChip);
        await tester.tap(notSubmittedChip);
        await tester.pumpAndSettle();

        expect(find.text('نمر الصحراء'), findsOneWidget);
        expect(find.text('صقر الشمال'), findsNothing);
      },
    );

    testWidgets(
      '3. PlayerWarView keeps continuous entry open after approval and displays rejection feedback for needsCorrection',
      (tester) async {
        final now = DateTime.now().toUtc();
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: playerUserId,
            email: 'player@kingdom1205.com',
            primaryRole: AppRole.player,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
          ),
        );

        final war = WarEntity(
          id: 'war_player_ui_lock',
          title: 'حرب حالة الإدخال',
          status: WarStatus.active,
          kingdomNumber: testKingdom,
          startTime: now.subtract(const Duration(minutes: 10)),
        );
        final interval = WarInterval(
          id: 'itv_p_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 10)),
          closeTime: now.add(const Duration(minutes: 30)),
          graceCloseTime: now.add(const Duration(minutes: 45)),
        );
        const participant = WarParticipant(
          id: 'pp_1',
          warId: 'war_player_ui_lock',
          playerId: playerUserId,
          playerName: 'فارس النخبة',
          baselineArmy: 800000,
        );

        // حالة يحتاج تصحيح: النموذج مفتوح ويظهر سبب الملاحظة
        final needsFixEntry = WarEntry(
          id: 'ep_fix',
          warId: war.id,
          intervalId: interval.id,
          playerId: playerUserId,
          intervalNumber: 1,
          recordedAt: now,
          armyLost: 12000,
          reviewStatus: EntryReviewStatus.needsCorrection,
          rejectionReason: 'الرقم أقل من التقرير المرفق',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerWarView(
                wars: [war],
                selectedWar: war,
                intervals: [interval],
                participants: const [participant],
                entries: [needsFixEntry],
                onSelectWar: (_) {},
                onSaveEntry: (_) async {},
                onRefresh: () async {},
                onBackToWarsList: () {},
                isDarkMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('player_entry_feedback_banner')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('player_save_entry_btn')), findsOneWidget);

        // حالة معتمد: النموذج مقفل مع بانر الاعتماد
        final approvedEntry = needsFixEntry.copyWith(
          id: 'ep_approved',
          isApproved: true,
          reviewStatus: EntryReviewStatus.approved,
          syncStatus: EntrySyncStatus.authoritativeApproved,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerWarView(
                wars: [war],
                selectedWar: war,
                intervals: [interval],
                participants: const [participant],
                entries: [approvedEntry],
                onSelectWar: (_) {},
                onSaveEntry: (e) => localRepo.saveEntry(e),
                onRefresh: () async {},
                onBackToWarsList: () {},
                isDarkMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('player_entry_approved_lock_banner')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('player_save_entry_btn')), findsOneWidget);
        final save = find.byKey(const Key('player_save_entry_btn'));
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        final saved = await localRepo.getEntries(war.id);
        expect(saved.single.revisionVersion, 2);
        expect(saved.single.id, isNot(approvedEntry.id));
        expect(find.textContaining('تم حفظ إدخالك'), findsOneWidget);
      },
    );

    test('4. Offline retry idempotency: OfflineFirstWarRepository preserves pending entry offline', () async {
      final now = DateTime.now().toUtc();
      final monitor = SimpleNetworkConnectivityMonitor(initialConnected: false);
      final offlineRepo = OfflineFirstWarRepository(
        localRepo: localRepo,
        remote: null,
        connectivityMonitor: monitor,
      );
      addTearDown(offlineRepo.dispose);

      final war = WarEntity(
        id: 'war_offline_idem',
        title: 'حرب أوفلاين',
        status: WarStatus.active,
        kingdomNumber: testKingdom,
        startTime: now.subtract(const Duration(minutes: 10)),
      );
      await offlineRepo.saveWar(war, kingdomNumber: testKingdom);
      final interval = WarInterval(
        id: 'itv_off_1',
        warId: war.id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 10)),
        closeTime: now.add(const Duration(minutes: 30)),
        graceCloseTime: now.add(const Duration(minutes: 45)),
      );

      final entry = WarEntry(
        id: 'entry_off_1',
        warId: war.id,
        intervalId: interval.id,
        playerId: playerUserId,
        intervalNumber: 1,
        recordedAt: now,
        armyLost: 5000,
        kingdomNumber: testKingdom,
        idempotencyKey: 'idem_off_key_1',
      );

      await offlineRepo.saveEntry(
        entry,
        interval: interval,
        serverTimeUtc: now,
        kingdomNumber: testKingdom,
      );
      final saved = await offlineRepo.getEntries(
        war.id,
        kingdomNumber: testKingdom,
      );
      expect(saved.any((e) => e.idempotencyKey == 'idem_off_key_1'), isTrue);
    });

    test('4. Phase 5: War of Kingdoms draft -> setup -> preview -> approved -> published + dynamic fields validation', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: coordUserId,
          email: 'coord@war.test',
          primaryRole: AppRole.coordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );

      final now = DateTime.now().toUtc();
      const customField = TableFieldDefinition(
        id: 'rally_hits',
        label: 'عدد ضربات الرالي',
        dataType: FieldDataType.integer,
        isRequired: true,
        minValue: 1,
        maxValue: 50,
      );

      final draftWar = WarEntity(
        id: 'war_lifecycle_5',
        title: 'حرب الممالك — دورة كاملة',
        category: WarCategory.kingdomWar,
        status: WarStatus.upcoming,
        lifecycleStage: WarLifecycleStage.draft,
        kingdomNumber: testKingdom,
        opponentKingdomNumber: 901,
        startTime: now.subtract(const Duration(minutes: 10)),
        entryFieldDefinitions: const [customField],
      );

      expect(draftWar.isVisibleToPlayers, isFalse);
      await localRepo.saveWar(draftWar, kingdomNumber: testKingdom);

      // Setup -> Preview -> Approved -> Published
      final previewed = await localRepo.previewWar(
        draftWar.id,
        kingdomNumber: testKingdom,
      );
      expect(previewed.lifecycleStage, WarLifecycleStage.preview);
      expect(previewed.isVisibleToPlayers, isFalse);

      final approved = await localRepo.approveWar(
        draftWar.id,
        approvedBy: coordUserId,
        kingdomNumber: testKingdom,
      );
      expect(approved.lifecycleStage, WarLifecycleStage.approved);
      expect(approved.approvedBy, coordUserId);
      expect(approved.isVisibleToPlayers, isFalse);

      final published = await localRepo.publishWar(
        draftWar.id,
        kingdomNumber: testKingdom,
      );
      expect(published.lifecycleStage, WarLifecycleStage.published);
      expect(published.isVisibleToPlayers, isTrue);

      final interval = WarInterval(
        id: 'itv_dyn_1',
        warId: draftWar.id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 10)),
        closeTime: now.add(const Duration(minutes: 40)),
        graceCloseTime: now.add(const Duration(minutes: 50)),
      );
      await localRepo.saveInterval(interval, kingdomNumber: testKingdom);

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: playerUserId,
          email: 'player@war.test',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );

      // Missing required dynamic field throws ArgumentError
      final invalidEntry = WarEntry(
        id: 'entry_dyn_bad',
        warId: draftWar.id,
        intervalId: interval.id,
        playerId: playerUserId,
        intervalNumber: 1,
        recordedAt: now,
        kingdomNumber: testKingdom,
      );
      expect(
        () => localRepo.saveEntry(
          invalidEntry,
          interval: interval,
          serverTimeUtc: now,
          kingdomNumber: testKingdom,
        ),
        throwsArgumentError,
      );

      // Valid dynamic field saves cleanly
      final validEntry = invalidEntry.copyWith(
        id: 'entry_dyn_ok',
        customFieldValues: const {'rally_hits': 12},
      );
      await localRepo.saveEntry(
        validEntry,
        interval: interval,
        serverTimeUtc: now,
        kingdomNumber: testKingdom,
      );
      final entries = await localRepo.getEntries(
        draftWar.id,
        kingdomNumber: testKingdom,
      );
      final stored = entries.firstWhere((e) => e.id == 'entry_dyn_ok');
      expect(stored.customFieldValues['rally_hits'], 12);
    });
  });
}
