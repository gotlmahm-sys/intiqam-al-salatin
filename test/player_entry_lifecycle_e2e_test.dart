import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/war_stats_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalWarRepository repository;

  setUp(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord_test_user',
        email: 'coord@kingdom.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    SharedPreferences.setMockInitialValues({});
    repository = LocalWarRepository();
  });

  group('دورة إدخال اللاعب الشاملة من البداية للنهاية (End-to-End Player Input Cycle)', () {
    test('1. المنسق يحدد الحقول الإلزامية والاختيارية وتوقيت الطلب', () async {
      const category = WarCategory.palaceWar;
      final config = WarCategoryRules.getConfig(category);

      expect(config.requiredFields, isNot(contains('army_lost')));
      expect(config.requiredFields, contains('army_healed'));
      expect(config.requiredFields, contains('speedups'));
      expect(config.requiredFields, contains('resources'));

      final war = WarEntity(
        id: 'war_palace_test_01',
        title: 'معركة قصر المجد الملحمية',
        category: category,
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        startTime: DateTime.now().toUtc(),
        opponentKingdomNumber: 888,
        requiredFields: const ['army_lost', 'army_healed', 'speedups'],
        optionalFields: const ['resources'],
        submissionFrequency: WarSubmissionFrequency.perInterval,
      );

      await repository.saveWar(war);
      final savedWar = await repository.getWarById('war_palace_test_01');

      expect(savedWar, isNotNull);
      expect(savedWar!.category, WarCategory.palaceWar);
      expect(
        savedWar.requiredFields,
        equals(['army_lost', 'army_healed', 'speedups']),
      );
      expect(savedWar.optionalFields, equals(['resources']));
      expect(savedWar.submissionFrequency, WarSubmissionFrequency.perInterval);

      // التحقق من أن الحقول غير المحددة لا تطلب من اللاعب
      expect(savedWar.requiredFields.contains('coins'), isFalse);
      expect(savedWar.optionalFields.contains('coins'), isFalse);
    });

    test('2. اللاعب يملأ الحقول المطلوبة ويحفظ الإدخال', () async {
      final now = DateTime.now().toUtc();
      final war = WarEntity(
        id: 'war_cycle_02',
        title: 'معركة السحاب',
        category: WarCategory.cloudWar,
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        startTime: now,
        opponentKingdomNumber: 777,
        requiredFields: const ['army_lost', 'army_healed', 'speedups'],
        optionalFields: const ['resources'],
        submissionFrequency: WarSubmissionFrequency.perInterval,
      );
      await repository.saveWar(war);

      final interval = WarInterval(
        id: 'interval_cycle_01',
        warId: war.id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 30)),
        closeTime: now.add(const Duration(minutes: 30)),
        graceCloseTime: now.add(const Duration(minutes: 40)),
      );
      await repository.saveInterval(interval);

      // إدخال اللاعب في الفترة
      final playerEntry = WarEntry(
        id: 'entry_player_101',
        warId: war.id,
        intervalId: interval.id,
        playerId: 'player_user_101',
        intervalNumber: 1,
        recordedAt: now,
        entrySource: EntrySource.onTime,
        armyLost: 120000,
        armyHealed: 50000,
        armyAdded: 0,
        speedupsUsed: 35.5,
        resourcesUsed: 8.0,
        syncStatus: EntrySyncStatus.synced,
        isApproved: false,
      );

      await repository.saveEntry(playerEntry, interval: interval);

      final entries = await repository.getEntries(war.id);
      expect(entries.length, 1);
      final saved = entries.first;
      expect(saved.id, 'entry_player_101');
      expect(saved.armyLost, 120000);
      expect(saved.speedupsUsed, 35.5);
      expect(saved.isApproved, isFalse);
      expect(saved.syncStatus, EntrySyncStatus.synced);
    });

    test(
      '3. منع اللاعب العادي من الاعتماد وسماح المنسق والمساعد المصرح لهما',
      () async {
        final now = DateTime.now().toUtc();
        final war = WarEntity(
          id: 'war_rbac_cycle_03',
          title: 'معركة التحقق من الصلاحيات',
          status: WarStatus.active,
          startTime: now,
        );
        await repository.saveWar(war);

        final entry = WarEntry(
          id: 'entry_pending_03',
          warId: war.id,
          intervalId: 'int_03',
          playerId: 'player_55',
          intervalNumber: 1,
          recordedAt: now,
          armyLost: 90000,
          armyHealed: 40000,
          speedupsUsed: 20.0,
          isApproved: false,
          syncStatus: EntrySyncStatus.synced,
        );
        await repository.saveEntry(entry);

        // محاولة لاعب عادي اعتماد السجل -> رفض برمي UnauthorizedOperationException
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'regular_player',
            email: 'player@kingdom.com',
            primaryRole: AppRole.player,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
          ),
        );
        await expectLater(
          () async => await repository.approveEntry(
            entry.id,
            coordinatorId: 'regular_player',
            warId: war.id,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );

        // اعتماد المنسق المصرح له -> ينجح
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'coord_test_user',
            email: 'coord@kingdom.com',
            primaryRole: AppRole.coordinator,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
          ),
        );
        await repository.approveEntry(
          entry.id,
          coordinatorId: 'coord_master_01',
          warId: war.id,
        );

        final approvedList = await repository.getAuthoritativeEntries(war.id);
        expect(approvedList.length, 1);
        final approved = approvedList.first;
        expect(approved.isApproved, isTrue);
        expect(approved.syncStatus, EntrySyncStatus.authoritativeApproved);
        expect(approved.approvedBy, 'coord_master_01');
        expect(approved.approvedAt, isNotNull);
      },
    );

    test(
      '4. الإحصائيات تستخدم الإدخالات المعتمدة الرسمية بدقة متناهية',
      () async {
        final now = DateTime.now().toUtc();
        final war = WarEntity(
          id: 'war_stats_cycle_04',
          title: 'معركة الحسابات الرسمية',
          status: WarStatus.active,
          startTime: now,
        );
        await repository.saveWar(war);

        final p1 = WarParticipant(
          id: 'p_1',
          warId: war.id,
          playerId: 'p1_id',
          playerName: 'فارس الميدان',
          baselineArmy: 500000,
          lockedBaselineSpeedups: 100.0,
          lockedBaselineResources: 50.0,
        );
        await repository.saveParticipant(p1);

        // إدخال معتمد
        final e1 = WarEntry(
          id: 'e_approved_1',
          warId: war.id,
          intervalId: 'int_1',
          playerId: 'p1_id',
          intervalNumber: 1,
          recordedAt: now,
          armyLost: 80000,
          armyHealed: 30000,
          speedupsUsed: 25.0,
          resourcesUsed: 10.0,
          isApproved: true,
          syncStatus: EntrySyncStatus.authoritativeApproved,
        );
        await repository.saveEntry(e1);

        // إدخال آخر غير معتمد (مسودة)
        final e2 = WarEntry(
          id: 'e_draft_2',
          warId: war.id,
          intervalId: 'int_2',
          playerId: 'p1_id',
          intervalNumber: 2,
          recordedAt: now.add(const Duration(hours: 1)),
          armyLost: 50000,
          armyHealed: 20000,
          speedupsUsed: 15.0,
          resourcesUsed: 5.0,
          isApproved: false,
          syncStatus: EntrySyncStatus.synced,
        );
        await repository.saveEntry(e2);

        // جلب السجلات الرسمية فقط
        final authEntries = await repository.getAuthoritativeEntries(war.id);
        expect(authEntries.length, 1);
        expect(authEntries.first.id, 'e_approved_1');

        final authEntry = authEntries.first;

        // حساب الجيش وفق السجلات الرسمية
        final armyStats = WarStatsEngine.computeArmyStats(
          baselineArmy: p1.baselineArmy,
          armyLost: authEntry.armyLost,
          armyHealed: authEntry.armyHealed,
          armyAdded: authEntry.armyAdded,
        );
        expect(armyStats.totalLost, 80000);
        expect(armyStats.totalHealed, 30000);
        expect(armyStats.currentArmy, 450000); // 500,000 - 80,000 + 30,000

        // حساب المخزون وفق السجلات الرسمية
        final allocation = WarStatsEngine.computeDetailedInventoryAllocation(
          totalStock: p1.lockedBaselineSpeedups,
          allocationPercentage: p1.participationBudgetPct,
          inWarConsumption: authEntry.speedupsUsed,
        );
        expect(allocation.inWarConsumption, 25.0);
        expect(allocation.remainingAllocated, 75.0); // 100 - 25
        expect(allocation.isExceeded, isFalse);
      },
    );
  });
}
