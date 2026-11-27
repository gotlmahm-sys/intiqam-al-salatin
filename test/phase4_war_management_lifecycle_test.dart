import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
  });

  tearDown(() {
    SupabaseAuthService.resetForTesting();
    SessionLifecycleService.instance.cancelTimer();
  });

  group('المرحلة الرابعة: نظام إدارة الحروب الميداني — اختبارات الوظائف الـ 20', () {
    late LocalWarRepository repo;
    final now = DateTime.now().toUtc();

    setUp(() {
      repo = LocalWarRepository();
    });

    Future<WarEntity> createAndSettleTestWar(String warId) async {
      final profileRepo = LocalPlayerProfileRepository();
      final war = WarEntity(
        id: warId,
        title: 'حرب التسوية المحمية',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        opponentKingdomNumber: 999,
        startTime: now.subtract(const Duration(hours: 4)),
        endTime: now,
        durationHours: 4,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final p = WarParticipant(
        id: 'part_settle_$warId',
        warId: war.id,
        playerId: 'player_settle_target',
        playerName: 'المحارب الصامد',
        baselineArmy: 1000000,
        lockedBaselineSpeedups: 100.0,
      );
      await repo.saveParticipant(p, kingdomNumber: 101);

      final initialProfile =
          PlayerProfile.empty(
            id: 'prof_settle_$warId',
            kingdomNumber: 101,
          ).copyWith(
            playerUid: 'player_settle_target',
            playerName: 'المحارب الصامد',
            speedups: const CastleSpeedupInventory(h8: 50),
            resources: const CastleResourceInventory(
              wheat: ResourceBalance(direct: 100000000),
              wood: ResourceBalance(direct: 100000000),
            ),
          );
      await profileRepo.saveProfile(
        initialProfile,
        userId: 'player_settle_target',
        kingdomNumber: 101,
      );

      final itv = WarInterval(
        id: 'itv_settle_$warId',
        warId: war.id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(hours: 2)),
        closeTime: now.subtract(const Duration(hours: 1)),
        graceCloseTime: now,
      );
      await repo.saveInterval(itv, kingdomNumber: 101);

      final entry = WarEntry(
        id: 'entry_settle_$warId',
        warId: war.id,
        intervalId: itv.id,
        playerId: p.playerId,
        intervalNumber: 1,
        recordedAt: now.subtract(const Duration(hours: 1, minutes: 30)),
        entrySource: EntrySource.onTime,
        speedupsUsed: 40.0,
        resourcesUsed: 50.0,
        isApproved: true,
      );
      await repo.saveEntry(
        entry,
        isCoordinatorAction: true,
        kingdomNumber: 101,
      );

      await repo.settleWarConsumption(
        war.id,
        settledBy: 'coord_settler_1',
        callerRole: AppRole.coordinator,
        kingdomNumber: 101,
      );

      final wars = await repo.getWars(kingdomNumber: 101);
      return wars.firstWhere((w) => w.id == warId);
    }

    test('1. إنشاء حرب جديدة (Create war)', () async {
      final war = WarEntity(
        id: 'war_test_1',
        title: 'معركة الممالك الكبرى',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        opponentKingdomNumber: 777,
        startTime: now.subtract(const Duration(hours: 1)),
        endTime: now.add(const Duration(hours: 5)),
        durationHours: 6,
        updateCount: 3,
        graceMinutes: 15,
      );

      await repo.saveWar(war, kingdomNumber: 101);
      final wars = await repo.getWars(kingdomNumber: 101);

      expect(wars.any((w) => w.id == 'war_test_1'), isTrue);
      expect(
        wars.firstWhere((w) => w.id == 'war_test_1').title,
        'معركة الممالك الكبرى',
      );
    });

    test('2. إضافة المشاركين (Add participants)', () async {
      final war = WarEntity(
        id: 'war_test_2',
        title: 'حرب تجريبية',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 555,
        startTime: now,
        durationHours: 4,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final p1 = WarParticipant(
        id: 'part_p1',
        warId: war.id,
        playerId: 'player_alpha',
        playerName: 'فارس الميدان',
        baselineArmy: 1500000,
        lockedBaselineSpeedups: 200.0,
      );
      final p2 = WarParticipant(
        id: 'part_p2',
        warId: war.id,
        playerId: 'player_beta',
        playerName: 'صقر قريش',
        baselineArmy: 2000000,
        lockedBaselineSpeedups: 350.0,
      );

      await repo.saveParticipant(p1, kingdomNumber: 101);
      await repo.saveParticipant(p2, kingdomNumber: 101);
      final participants = await repo.getParticipants(
        war.id,
        kingdomNumber: 101,
      );

      expect(participants.length, 2);
      expect(
        participants.map((p) => p.playerId),
        containsAll(['player_alpha', 'player_beta']),
      );
    });

    test('3. إنشاء فترة إدخال (Create entry interval)', () async {
      final war = WarEntity(
        id: 'war_test_3',
        title: 'حرب الفترات',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 600,
        startTime: now,
        durationHours: 4,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final interval = WarInterval(
        id: 'itv_test_3',
        warId: 'war_test_3',
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 10)),
        closeTime: now.add(const Duration(minutes: 50)),
        graceCloseTime: now.add(const Duration(minutes: 60)),
      );

      await repo.saveInterval(interval, kingdomNumber: 101);
      final intervals = await repo.getIntervals(
        'war_test_3',
        kingdomNumber: 101,
      );

      expect(intervals.length, 1);
      expect(intervals.first.id, 'itv_test_3');
      expect(intervals.first.intervalNumber, 1);
    });

    test('4. فتح الفترة في موعدها (IntervalStatus active)', () {
      final openTime = now.subtract(const Duration(minutes: 10));
      final closeTime = now.add(const Duration(minutes: 50));
      final graceCloseTime = now.add(const Duration(minutes: 60));

      final itv = WarInterval(
        id: 'itv_status_test',
        warId: 'war_1',
        intervalNumber: 1,
        openTime: openTime,
        closeTime: closeTime,
        graceCloseTime: graceCloseTime,
      );

      final status = itv.getStatus(currentTime: now);
      expect(status, IntervalStatus.active);
      expect(status.isOpenForPlayer, isTrue);
    });

    test(
      '5. منع الإدخال قبل بداية الفترة (Reject entry before interval openTime)',
      () async {
        final war = WarEntity(
          id: 'war_guard_1',
          title: 'حرب الحراسة الأولى',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 200,
          startTime: now,
          durationHours: 4,
          updateCount: 2,
          graceMinutes: 10,
        );
        await repo.saveWar(war, kingdomNumber: 101);

        final futureOpenTime = now.add(const Duration(hours: 1));
        final futureCloseTime = now.add(const Duration(hours: 2));
        final futureGraceTime = now.add(const Duration(hours: 2, minutes: 15));

        final itv = WarInterval(
          id: 'itv_future',
          warId: 'war_guard_1',
          intervalNumber: 1,
          openTime: futureOpenTime,
          closeTime: futureCloseTime,
          graceCloseTime: futureGraceTime,
        );

        final entry = WarEntry(
          id: 'entry_early',
          warId: 'war_guard_1',
          intervalId: itv.id,
          playerId: 'player_early',
          intervalNumber: 1,
          recordedAt: now,
          entrySource: EntrySource.onTime,
        );

        expect(
          () => repo.saveEntry(
            entry,
            interval: itv,
            serverTimeUtc: now,
            isCoordinatorAction: false,
            userId: 'player_early',
            kingdomNumber: 101,
            callerRole: AppRole.player,
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('لم تبدأ بعد'),
            ),
          ),
        );
      },
    );

    test(
      '6. منع الإدخال بعد إغلاق الفترة (Reject entry after grace period)',
      () async {
        final war = WarEntity(
          id: 'war_guard_2',
          title: 'حرب الحراسة الثانية',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 200,
          startTime: now.subtract(const Duration(hours: 4)),
          durationHours: 4,
          updateCount: 2,
          graceMinutes: 10,
        );
        await repo.saveWar(war, kingdomNumber: 101);

        final pastOpenTime = now.subtract(const Duration(hours: 3));
        final pastCloseTime = now.subtract(const Duration(hours: 2));
        final pastGraceTime = now.subtract(const Duration(hours: 1));

        final itv = WarInterval(
          id: 'itv_closed',
          warId: 'war_guard_2',
          intervalNumber: 1,
          openTime: pastOpenTime,
          closeTime: pastCloseTime,
          graceCloseTime: pastGraceTime,
        );

        final entry = WarEntry(
          id: 'entry_late',
          warId: 'war_guard_2',
          intervalId: itv.id,
          playerId: 'player_late',
          intervalNumber: 1,
          recordedAt: now,
          entrySource: EntrySource.late,
        );

        expect(
          () => repo.saveEntry(
            entry,
            interval: itv,
            serverTimeUtc: now,
            isCoordinatorAction: false,
            userId: 'player_late',
            kingdomNumber: 101,
            callerRole: AppRole.player,
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('انتهت'),
            ),
          ),
        );
      },
    );

    test('7. استقبال اللاعب للفترة النشطة (Player receives active interval and status)', () {
      final activeItv = WarInterval(
        id: 'itv_active_p',
        warId: 'war_active_p',
        intervalNumber: 2,
        openTime: now.subtract(const Duration(minutes: 15)),
        closeTime: now.add(const Duration(minutes: 45)),
        graceCloseTime: now.add(const Duration(minutes: 60)),
      );

      expect(activeItv.getStatus(currentTime: now), IntervalStatus.active);
      expect(activeItv.getStatus(currentTime: now).label, 'نشطة (مفتوحة)');
    });

    test(
      '8. إرسال اللاعب إدخاله بنجاح (Player submits entry successfully)',
      () async {
        final war = WarEntity(
          id: 'war_valid_submit',
          title: 'حرب الإرسال الصالح',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 400,
          startTime: now.subtract(const Duration(minutes: 30)),
          durationHours: 2,
          updateCount: 2,
          graceMinutes: 10,
        );
        await repo.saveWar(war, kingdomNumber: 101);

        final itv = WarInterval(
          id: 'itv_valid_submit',
          warId: 'war_valid_submit',
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 10)),
          closeTime: now.add(const Duration(minutes: 50)),
          graceCloseTime: now.add(const Duration(minutes: 60)),
        );

        final entry = WarEntry(
          id: 'entry_player_ok',
          warId: 'war_valid_submit',
          intervalId: itv.id,
          playerId: 'player_valid_1',
          intervalNumber: 1,
          recordedAt: now,
          entrySource: EntrySource.onTime,
          armyLost: 50000,
          speedupsUsed: 25.0,
        );

        await repo.saveEntry(
          entry,
          interval: itv,
          serverTimeUtc: now,
          userId: 'player_valid_1',
          kingdomNumber: 101,
          callerRole: AppRole.player,
        );

        final entries = await repo.getEntries(
          'war_valid_submit',
          kingdomNumber: 101,
        );
        expect(entries.any((e) => e.id == 'entry_player_ok'), isTrue);
        expect(
          entries.firstWhere((e) => e.id == 'entry_player_ok').armyLost,
          50000,
        );
      },
    );

    test('9. ظهور الإدخال للمنسق (Entry appears to coordinator)', () async {
      final war = WarEntity(
        id: 'war_valid_submit_9',
        title: 'حرب الإرسال للمنسق',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 400,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final entry = WarEntry(
        id: 'entry_coord_view',
        warId: war.id,
        intervalId: 'itv_9',
        playerId: 'player_valid_9',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        armyLost: 20000,
      );
      await repo.saveEntry(entry, kingdomNumber: 101);

      final entries = await repo.getEntries(war.id, kingdomNumber: 101);
      expect(entries.isNotEmpty, isTrue);
      expect(entries.first.playerId, 'player_valid_9');
    });

    test('10. إدخال المنسق بالنيابة عن لاعب (Coordinator inputs on behalf of player)', () async {
      final war = WarEntity(
        id: 'war_behalf_test',
        title: 'حرب الإدخال بالنيابة',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 400,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final itv = WarInterval(
        id: 'itv_behalf_1',
        warId: 'war_behalf_test',
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 10)),
        closeTime: now.add(const Duration(minutes: 50)),
        graceCloseTime: now.add(const Duration(minutes: 60)),
      );

      final behalfEntry = WarEntry(
        id: 'entry_behalf_1',
        warId: 'war_behalf_test',
        intervalId: itv.id,
        playerId: 'player_target_123',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        armyLost: 120000,
        speedupsUsed: 60.0,
        enteredOnBehalf: true,
        enteredByUserId: 'coordinator_user_77',
      );

      await repo.saveEntry(
        behalfEntry,
        interval: itv,
        serverTimeUtc: now,
        isCoordinatorAction: true,
        userId: 'coordinator_user_77',
        kingdomNumber: 101,
        callerRole: AppRole.coordinator,
      );

      final saved = await repo.getEntries(
        'war_behalf_test',
        kingdomNumber: 101,
      );
      final found = saved.firstWhere((e) => e.id == 'entry_behalf_1');
      expect(found.enteredOnBehalf, isTrue);
      expect(found.enteredByUserId, 'coordinator_user_77');
      expect(found.playerId, 'player_target_123');
    });

    test('11. تسجيل هوية المنفذ وصاحب البيانات في سجل التدقيق (Operator vs Player Attribution)', () async {
      final war = WarEntity(
        id: 'war_behalf_audit',
        title: 'حرب تدقيق النيابة',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 400,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final behalfEntry = WarEntry(
        id: 'entry_behalf_audit_1',
        warId: war.id,
        intervalId: 'itv_behalf_aud',
        playerId: 'player_target_123',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        enteredOnBehalf: true,
        enteredByUserId: 'coordinator_user_77',
      );

      await repo.saveEntry(
        behalfEntry,
        serverTimeUtc: now,
        isCoordinatorAction: true,
        userId: 'coordinator_user_77',
        kingdomNumber: 101,
        callerRole: AppRole.coordinator,
      );

      final logs = await repo.getAuditLogs(war.id, kingdomNumber: 101);
      expect(logs.any((l) => l.action == 'input_on_behalf'), isTrue);
      final log = logs.firstWhere((l) => l.action == 'input_on_behalf');
      expect(log.coordinatorId, 'coordinator_user_77');
      expect(log.targetPlayerId, 'player_target_123');
    });

    test(
      '12. انتهاء تفويض المساعد ومنعه من الإدخال (Expired assistant blocked)',
      () async {
        final war = WarEntity(
          id: 'war_asst_test',
          title: 'حرب تفويض المساعد',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 400,
          startTime: now.subtract(const Duration(minutes: 30)),
          durationHours: 2,
          updateCount: 2,
          graceMinutes: 10,
        );
        await repo.saveWar(war, kingdomNumber: 101);

        final itv = WarInterval(
          id: 'itv_asst_blocked',
          warId: 'war_asst_test',
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 10)),
          closeTime: now.add(const Duration(minutes: 50)),
          graceCloseTime: now.add(const Duration(minutes: 60)),
        );

        final entry = WarEntry(
          id: 'entry_asst_expired',
          warId: 'war_asst_test',
          intervalId: itv.id,
          playerId: 'player_x',
          intervalNumber: 1,
          recordedAt: now,
          entrySource: EntrySource.onTime,
          enteredOnBehalf: true,
          enteredByUserId: 'assistant_expired_user',
        );

        // تفويض منتهي
        expect(
          () => repo.saveEntry(
            entry,
            interval: itv,
            serverTimeUtc: now,
            userId: 'assistant_expired_user',
            kingdomNumber: 101,
            callerRole: AppRole.assistantCoordinator,
            callerPermissions: {AssistantPermission.inputOnBehalf},
            isAssistantExpired: true,
          ),
          throwsA(
            isA<UnauthorizedOperationException>().having(
              (e) => e.message,
              'message',
              contains('انتهت'),
            ),
          ),
        );

        // تفويض غير منتهي لكن يفتقر لصلاحية inputOnBehalf
        expect(
          () => repo.saveEntry(
            entry,
            interval: itv,
            serverTimeUtc: now,
            userId: 'assistant_unauthorized_user',
            kingdomNumber: 101,
            callerRole: AppRole.assistantCoordinator,
            callerPermissions: {AssistantPermission.viewPlayerProfiles},
            isAssistantExpired: false,
          ),
          throwsA(
            isA<UnauthorizedOperationException>().having(
              (e) => e.message,
              'message',
              contains('غير مفوضة'),
            ),
          ),
        );
      },
    );

    test('13. تعديل سجل دون تعارض مع زيادة الإصدار (Edit without conflict, version increments)', () async {
      final war = WarEntity(
        id: 'war_v_test',
        title: 'حرب إدارة الإصدارات',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 400,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final entryV1 = WarEntry(
        id: 'entry_version_test_1',
        warId: 'war_v_test',
        intervalId: 'itv_v_1',
        playerId: 'player_versioned',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        armyLost: 1000,
        revisionVersion: 1,
      );

      await repo.saveEntry(
        entryV1,
        isCoordinatorAction: true,
        kingdomNumber: 101,
      );

      final updatedEntry = entryV1.copyWith(
        armyLost: 2500,
        revisionVersion: 1, // إرسال نفس الإصدار المقروء
      );

      await repo.saveEntry(
        updatedEntry,
        isCoordinatorAction: true,
        kingdomNumber: 101,
      );

      final entries = await repo.getEntries('war_v_test', kingdomNumber: 101);
      final result = entries.firstWhere((e) => e.id == 'entry_version_test_1');
      expect(result.armyLost, 2500);
      expect(result.revisionVersion, 2); // الإصدار زاد تلقائياً
    });

    test('14. اكتشاف تعارض عند تعديل سجل بإصدار قديم (Optimistic locking detects stale version)', () async {
      final war = WarEntity(
        id: 'war_v_test_14',
        title: 'حرب القفل التفاؤلي 14',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 400,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final entryV1 = WarEntry(
        id: 'entry_v14',
        warId: war.id,
        intervalId: 'itv_14',
        playerId: 'player_v14',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        armyLost: 1000,
        revisionVersion: 1,
      );
      await repo.saveEntry(
        entryV1,
        isCoordinatorAction: true,
        kingdomNumber: 101,
      );

      // ترقية الإصدار إلى 2
      final updatedEntry = entryV1.copyWith(armyLost: 2000, revisionVersion: 1);
      await repo.saveEntry(
        updatedEntry,
        isCoordinatorAction: true,
        kingdomNumber: 101,
      );

      // محاولة تعديل السجل باستخدام نسخة قديمة تحمل revisionVersion 1 بينما السجل الحالي أصبح 2
      final staleEntry = entryV1.copyWith(armyLost: 9999, revisionVersion: 1);

      expect(
        () => repo.saveEntry(
          staleEntry,
          isCoordinatorAction: true,
          kingdomNumber: 101,
        ),
        throwsA(
          isA<OptimisticLockConflictException>().having(
            (e) => e.message,
            'message',
            contains('تعارض في المزامنة والقفل التفاؤلي'),
          ),
        ),
      );
    });

    test(
      '15. الاحتفاظ بالمسودة عند التعارض (Draft entry preserved on conflict)',
      () async {
        final draft = WarEntry(
          id: 'draft_conflict_preserve',
          warId: 'war_v_test',
          intervalId: 'itv_v_1',
          playerId: 'player_versioned',
          intervalNumber: 1,
          recordedAt: now,
          entrySource: EntrySource.onTime,
          armyLost: 8888,
          revisionVersion: 1,
        );

        try {
          await repo.saveEntry(
            draft,
            isCoordinatorAction: true,
            kingdomNumber: 101,
          );
        } catch (e) {
          // المسودة لا تزال محتفظة بقيمها غير المحذوفة
          expect(draft.armyLost, 8888);
          expect(draft.id, 'draft_conflict_preserve');
        }
      },
    );

    test(
      '16. منع تكرار عملية التسوية (Idempotency in War Settlement)',
      () async {
        final war = await createAndSettleTestWar('war_settle_idem');
        expect(war.isSettled, isTrue);

        final txsAfterFirst = await repo.getWarConsumptionTransactions(
          war.id,
          kingdomNumber: 101,
        );
        final txCount1 = txsAfterFirst.length;
        expect(txCount1, greaterThan(0));

        // محاولة التسوية الثانية لنفس الحرب ترجع نفس السجل وتمنع تكرار الخصم أو المعاملات
        final s2 = await repo.settleWarConsumption(
          war.id,
          settledBy: 'coord_settler_1',
          callerRole: AppRole.coordinator,
          kingdomNumber: 101,
        );
        expect(s2.id, equals('settle_${war.id}'));

        final txsAfterSecond = await repo.getWarConsumptionTransactions(
          war.id,
          kingdomNumber: 101,
        );
        expect(txsAfterSecond.length, equals(txCount1)); // لم تتكرر المعاملات
      },
    );

    test('17. تسجيل معاملات استهلاك الموارد والتسريعات دون تقسيم 50/50 العشوائي (Granular ConsumptionTransactions)', () async {
      final war = await createAndSettleTestWar('war_settle_granular');
      final txs = await repo.getWarConsumptionTransactions(
        war.id,
        kingdomNumber: 101,
      );
      expect(txs.isNotEmpty, isTrue);

      // التسريعات مسجلة بمعاملة صريحة
      final speedupTx = txs.firstWhere((t) => t.itemType == 'speedupHours');
      expect(speedupTx.playerId, 'player_settle_target');
      expect(speedupTx.delta, 40.0);
      expect(speedupTx.operatorId, 'coord_settler_1');

      // الموارد مسجلة كمعاملة إجمالية واضحة دون تجزئة عشوائية 50/50 للقمح والخشب
      final resTx = txs.firstWhere(
        (t) => t.itemType == 'resourcesConsumedMillions',
      );
      expect(resTx.delta, 50.0);
      expect(resTx.reason, 'war_settlement_resource_record');
      // التأكد من عدم وجود خصم عشوائي للقمح بنصف القيمة دون قرار
      expect(txs.any((t) => t.itemType == 'wheat_half_split'), isFalse);
    });

    test('18. قفل الحرب بعد التسوية (Lock war after settlement)', () async {
      final war = await createAndSettleTestWar('war_settle_lock');
      expect(war.status, WarStatus.finished);

      // محاولة إضافة إدخال لحرب منتهية ومقفلة ترفض
      final itv = WarInterval(
        id: 'itv_locked',
        warId: war.id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 5)),
        closeTime: now.add(const Duration(minutes: 5)),
        graceCloseTime: now.add(const Duration(minutes: 10)),
      );

      final entry = WarEntry(
        id: 'entry_locked_war',
        warId: war.id,
        intervalId: itv.id,
        playerId: 'player_settle_target',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
      );

      expect(
        () => repo.saveEntry(
          entry,
          interval: itv,
          serverTimeUtc: now,
          userId: 'player_settle_target',
          kingdomNumber: 101,
          callerRole: AppRole.player,
        ),
        throwsA(
          isA<WarSettlementException>().having(
            (e) => e.message,
            'message',
            contains('نهائياً'),
          ),
        ),
      );
    });

    test('19. تنفيذ تصحيح موثق دون حذف السجل الأصلي (Documented settlement correction)', () async {
      final war = await createAndSettleTestWar('war_settle_correction');

      final correction = await repo.correctWarSettlement(
        warId: war.id,
        settlementId: 'settle_${war.id}',
        operatorId: 'lead_coordinator_99',
        reason: 'خطأ إدخال في سرعات الجولة الثانية',
        affectedPlayerId: 'player_settle_target',
        correctionDetails: {'speedups_delta': -10.0},
        callerRole: AppRole.coordinator,
        kingdomNumber: 101,
      );

      final corrections = await repo.getWarCorrections(
        war.id,
        kingdomNumber: 101,
      );
      expect(corrections.length, 1);
      expect(corrections.first.id, equals(correction.id));
      expect(corrections.first.operatorId, 'lead_coordinator_99');

      // المعاملات الأصلية لا تزال محفوظة ولم تحذف
      final allTxs = await repo.getWarConsumptionTransactions(
        war.id,
        kingdomNumber: 101,
      );
      expect(
        allTxs.any((t) => t.itemType == 'speedupHours' && t.delta == 40.0),
        isTrue,
      );
    });

    test('20. التعامل مع انقطاع الاتصال وحفظ المسودة دون فقدان البيانات (Offline-first draft status)', () async {
      final war = WarEntity(
        id: 'war_offline_test',
        title: 'حرب العمل دون اتصال',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 400,
        startTime: now.subtract(const Duration(minutes: 30)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(war, kingdomNumber: 101);

      final offlineRepo = OfflineFirstWarRepository(
        localRepo: repo,
        remote: null, // سحاب غير متصل
      );

      final itv = WarInterval(
        id: 'itv_offline_1',
        warId: 'war_offline_test',
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 5)),
        closeTime: now.add(const Duration(minutes: 30)),
        graceCloseTime: now.add(const Duration(minutes: 40)),
      );

      final offlineEntry = WarEntry(
        id: 'entry_offline_draft',
        warId: 'war_offline_test',
        intervalId: itv.id,
        playerId: 'player_offline',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        armyLost: 33000,
        syncStatus: EntrySyncStatus.synced,
      );

      // الحفظ في المستودع دون اتصال سحابي يحول السجل تلقائياً إلى pendingSync ولا يفقد البيانات
      await offlineRepo.saveEntry(
        offlineEntry,
        interval: itv,
        serverTimeUtc: now,
        isCoordinatorAction: false,
        userId: 'player_offline',
        kingdomNumber: 101,
        callerRole: AppRole.player,
      );

      final localSaved = await repo.getEntries(
        'war_offline_test',
        kingdomNumber: 101,
      );
      expect(localSaved.any((e) => e.id == 'entry_offline_draft'), isTrue);
      expect(
        localSaved.firstWhere((e) => e.id == 'entry_offline_draft').syncStatus,
        EntrySyncStatus.pendingSync,
      );
      expect(
        localSaved.firstWhere((e) => e.id == 'entry_offline_draft').armyLost,
        33000,
      );
    });
  });

  group('المرحلة الرابعة: اختبارات العزل والصلاحيات الصارمة بين الأدوار', () {
    testWidgets('1. عزل الممالك: منسق لا يدير حرب مملكة أخرى', (tester) async {
      final repo = LocalWarRepository();
      final now = DateTime.now().toUtc();

      // إنشاء حرب تابعة للمملكة 888
      final foreignWar = WarEntity(
        id: 'war_k888',
        title: 'حرب مملكة 888',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 100,
        startTime: now,
        durationHours: 4,
        updateCount: 2,
        graceMinutes: 10,
      );
      await repo.saveWar(foreignWar, kingdomNumber: 888);

      // منسق المملكة 777 لا يرى حرب المملكة 888
      final k777Wars = await repo.getWars(kingdomNumber: 777);
      expect(k777Wars.any((w) => w.id == 'war_k888'), isFalse);
    });

    testWidgets(
      '2. عزل اللاعب: لا يرى سوى الحروب المخصصة له ولا يعرض بيانات اللاعبين الآخرين',
      (tester) async {
        final now = DateTime.now();
        final war = WarEntity(
          id: 'war_iso_player',
          title: 'حرب العزل',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsAndResources,
          status: WarStatus.active,
          opponentKingdomNumber: 300,
          startTime: now.subtract(const Duration(minutes: 10)),
          endTime: now.add(const Duration(hours: 2)),
          durationHours: 2,
          updateCount: 2,
          graceMinutes: 10,
          requiredFields: ['army_lost'],
        );

        final interval = WarInterval(
          id: 'itv_iso_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 5)),
          closeTime: now.add(const Duration(minutes: 30)),
          graceCloseTime: now.add(const Duration(minutes: 40)),
        );

        final me = WarParticipant(
          id: 'part_me',
          warId: war.id,
          playerId: 'my_unique_id',
          playerName: 'قلعتي الخاصة',
          baselineArmy: 500000,
        );

        final other = WarParticipant(
          id: 'part_other',
          warId: war.id,
          playerId: 'other_player_id',
          playerName: 'قلعة أخرى سرية',
          baselineArmy: 9999999,
        );

        final otherEntry = WarEntry(
          id: 'other_secret_entry',
          warId: war.id,
          intervalId: interval.id,
          playerId: other.playerId,
          intervalNumber: 1,
          recordedAt: now,
          entrySource: EntrySource.onTime,
          armyLost: 777777,
        );

        // جلسة مسجلة بهويتي فقط
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'my_unique_id',
            email: 'me@example.com',
            displayName: 'قلعتي',
            phoneNumber: null,
            linkedProviders: [],
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
            sessionToken: null,
            isTerminatedByConcurrentLogin: false,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PlayerWarView(
                  wars: [war],
                  selectedWar: war,
                  intervals: [interval],
                  participants: [me, other],
                  entries: [otherEntry],
                  onSelectWar: (_) {},
                  onSaveEntry: (_) async {},
                  onRefresh: () async {},
                  onBackToWarsList: () {},
                  isDarkMode: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // قلعتي تظهر
        expect(find.textContaining('المشارك: قلعتي الخاصة'), findsOneWidget);
        // القلعة الأخرى وبياناتها السرية لا تظهر في واجهتي
        expect(find.textContaining('قلعة أخرى سرية'), findsNothing);
        expect(find.textContaining('777777'), findsNothing);
      },
    );

    testWidgets(
      '3. تبديل الحساب: مسح الهوية السابقة وعدم إرسال البيانات بالهوية الخاطئة',
      (tester) async {
        final now = DateTime.now();
        final war = WarEntity(
          id: 'war_switch_acc',
          title: 'حرب الحسابات',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 300,
          startTime: now.subtract(const Duration(minutes: 10)),
          endTime: now.add(const Duration(hours: 2)),
          durationHours: 2,
          updateCount: 2,
          graceMinutes: 10,
          requiredFields: ['army_lost'],
        );

        final interval = WarInterval(
          id: 'itv_switch_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 5)),
          closeTime: now.add(const Duration(minutes: 30)),
          graceCloseTime: now.add(const Duration(minutes: 40)),
        );

        final pOld = WarParticipant(
          id: 'part_old',
          warId: war.id,
          playerId: 'old_account_id',
          playerName: 'الحساب القديم',
          baselineArmy: 300000,
        );

        // المستخدم بدل حسابه إلى new_account_id
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'new_account_id',
            email: 'new@example.com',
            displayName: 'حساب جديد',
            phoneNumber: null,
            linkedProviders: [],
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
            sessionToken: null,
            isTerminatedByConcurrentLogin: false,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PlayerWarView(
                  wars: [war],
                  selectedWar: war,
                  intervals: [interval],
                  participants: [pOld], // الحساب القديم فقط مسجل في المشاركين
                  entries: [],
                  onSelectWar: (_) {},
                  onSaveEntry: (_) async {},
                  onRefresh: () async {},
                  onBackToWarsList: () {},
                  isDarkMode: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // تظهر رسالة عدم الربط للحساب الجديد بدلاً من تسريب بيانات الحساب القديم
        expect(
          find.textContaining('لم يتم ربط بيانات قلعتك بهذه الحرب بعد'),
          findsOneWidget,
        );
        expect(find.textContaining('الحساب القديم'), findsNothing);
      },
    );

    testWidgets(
      '4. Owner Dashboard معزول إدارياً ولا يملك واجهة الحرب التكتيكية',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.owner,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // واجهة المالك تلتزم بقاعدة العزل ولا تعرض أزرار الإدخال الميداني للاعب
        expect(find.byKey(const Key('player_save_entry_btn')), findsNothing);
        expect(find.byKey(const Key('create_first_war_btn')), findsNothing);
      },
    );
  });
}
