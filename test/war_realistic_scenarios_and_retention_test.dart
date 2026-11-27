import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_conflict_resolution_policy.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalWarRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repository = LocalWarRepository();
  });

  group('اختبارات واقعية شاملة لدورة حياة الحرب وحفظ السجلات ومنع التكرار (Realistic War Scenarios)', () {
    // =========================================================================
    // السيناريو A: المنسق (Coordinator Lifecycle)
    // =========================================================================
    test('السيناريو A: المنسق ينشئ الحرب، يحدد الحقول والفترات، يراجع الإدخالات ويعتمدها، وينهي الحرب', () async {
      final nowUtc = DateTime.now().toUtc();
      const warCategory = WarCategory.palaceWar;

      // 1. إنشاء الحرب بإعدادات كاملة
      final war = WarEntity(
        id: 'war_coordinator_scenario_01',
        title: 'معركة قصر المجد الملكية #1',
        category: warCategory,
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        startTime: nowUtc,
        endTime: nowUtc.add(const Duration(hours: 4)),
        durationHours: 4,
        opponentKingdomNumber: 550,
        kingdomNumber: 305,
        coordinatorId: 'coord_alpha',
        requiredFields: const ['army_lost', 'army_healed', 'speedups'],
        optionalFields: const ['resources'],
        submissionFrequency: WarSubmissionFrequency.perInterval,
        coordinatorInstructions:
            'الالتزام بتسجيل كل فترة خلال 15 دقيقة من نهايتها',
      );

      await repository.saveWar(war, callerRole: AppRole.coordinator);
      final savedWar = await repository.getWarById(war.id);
      expect(savedWar, isNotNull);
      expect(savedWar!.title, 'معركة قصر المجد الملكية #1');
      expect(savedWar.category, WarCategory.palaceWar);
      expect(savedWar.requiredFields, contains('speedups'));

      // 2. تجهيز المشاركين
      final p1 = WarParticipant(
        id: 'part_p1',
        warId: war.id,
        playerId: 'player_hero_01',
        playerName: 'سيف النصر',
        baselineArmy: 1000000,
        lockedBaselineSpeedups: 200.0,
        lockedBaselineResources: 100.0,
      );
      final p2 = WarParticipant(
        id: 'part_p2',
        warId: war.id,
        playerId: 'player_hero_02',
        playerName: 'درع المملكة',
        baselineArmy: 800000,
        lockedBaselineSpeedups: 150.0,
        lockedBaselineResources: 80.0,
      );
      await repository.saveParticipant(p1);
      await repository.saveParticipant(p2);

      final participants = await repository.getParticipants(war.id);
      expect(participants.length, 2);

      // 3. نشر الفترات الزمنية
      final interval1 = WarInterval(
        id: 'interval_coord_01',
        warId: war.id,
        intervalNumber: 1,
        openTime: nowUtc,
        closeTime: nowUtc.add(const Duration(hours: 1)),
        graceCloseTime: nowUtc.add(const Duration(hours: 1, minutes: 15)),
      );
      await repository.saveInterval(interval1);

      // 4. استلام إدخال من لاعب ومراجعته واعتماده رسمياً
      final playerEntry = WarEntry(
        id: 'entry_p1_int1',
        warId: war.id,
        intervalId: interval1.id,
        playerId: p1.playerId,
        intervalNumber: 1,
        recordedAt: nowUtc.add(const Duration(minutes: 45)),
        entrySource: EntrySource.onTime,
        armyLost: 150000,
        armyHealed: 80000,
        speedupsUsed: 40.0,
        resourcesUsed: 15.0,
        syncStatus: EntrySyncStatus.synced,
        isApproved: false,
      );
      await repository.saveEntry(playerEntry, interval: interval1);

      // مراجعة واعتماد السجل بواسطة المنسق
      await repository.approveEntry(
        playerEntry.id,
        coordinatorId: 'coord_alpha',
        warId: war.id,
        callerRole: AppRole.coordinator,
      );

      final authoritativeList = await repository.getAuthoritativeEntries(
        war.id,
      );
      expect(authoritativeList.length, 1);
      final approvedEntry = authoritativeList.first;
      expect(approvedEntry.isApproved, isTrue);
      expect(approvedEntry.approvedBy, 'coord_alpha');

      // 5. إنهاء الحرب وإغلاقها
      final finishedWar = savedWar.copyWith(status: WarStatus.finished);
      await repository.saveWar(finishedWar, callerRole: AppRole.coordinator);
      final settledWar = await repository.getWarById(war.id);
      expect(settledWar!.status, WarStatus.finished);
    });

    // =========================================================================
    // السيناريو B: اللاعب والاحتفاظ الصارم بالسجلات ومنع التكرار (Data Retention)
    // =========================================================================
    test('السيناريو B: اللاعب يدخل بياناته، يعدلها، وتُحفظ جميع النسخ دون حذف ودون احتساب الاستهلاك مرتين', () async {
      final nowUtc = DateTime.now().toUtc();
      final war = WarEntity(
        id: 'war_player_scenario_02',
        title: 'معركة السحاب التكتيكية',
        category: WarCategory.cloudWar,
        status: WarStatus.active,
        startTime: nowUtc,
        kingdomNumber: 305,
      );
      await repository.saveWar(war, callerRole: AppRole.coordinator);

      final interval = WarInterval(
        id: 'int_p_01',
        warId: war.id,
        intervalNumber: 1,
        openTime: nowUtc,
        closeTime: nowUtc.add(const Duration(hours: 1)),
        graceCloseTime: nowUtc.add(const Duration(hours: 1, minutes: 30)),
      );
      await repository.saveInterval(interval);

      final p = WarParticipant(
        id: 'part_p_single',
        warId: war.id,
        playerId: 'player_active_44',
        playerName: 'النسر الذهبي',
        baselineArmy: 600000,
        lockedBaselineSpeedups: 100.0,
      );
      await repository.saveParticipant(p);

      // أ) الإدخال الأولي للاعب
      final entryRev1 = WarEntry(
        id: 'entry_44_rev1',
        warId: war.id,
        intervalId: interval.id,
        playerId: p.playerId,
        intervalNumber: 1,
        recordedAt: nowUtc.add(const Duration(minutes: 10)),
        armyLost: 50000,
        armyHealed: 20000,
        speedupsUsed: 10.0,
        revisionVersion: 1,
        syncStatus: EntrySyncStatus.synced,
      );
      await repository.saveEntry(entryRev1, interval: interval);

      // ب) إرسال تصحيح/تعديل لاحق في نفس الفترة
      final entryRev2 = WarEntry(
        id: 'entry_44_rev2',
        warId: war.id,
        intervalId: interval.id,
        playerId: p.playerId,
        intervalNumber: 1,
        recordedAt: nowUtc.add(const Duration(minutes: 25)),
        armyLost: 60000,
        armyHealed: 25000,
        speedupsUsed: 14.0,
        revisionVersion: 2,
        syncStatus: EntrySyncStatus.synced,
      );
      await repository.saveEntry(entryRev2, interval: interval);

      // ج) التحقق الحاسم: كلا السجلين محفوظان بالكامل في قاعدة البيانات ولم يُحذف السجل الأول
      final allEntries = await repository.getEntries(war.id);
      expect(
        allEntries.length,
        2,
        reason: 'يجب الاحتفاظ بجميع السجلات التاريخية طوال مدة الحرب',
      );
      expect(allEntries.any((e) => e.id == 'entry_44_rev1'), isTrue);
      expect(allEntries.any((e) => e.id == 'entry_44_rev2'), isTrue);

      // د) التحقق من عدم احتساب الاستهلاك مرتين في الإحصائيات الرسمية
      final authoritative = await repository.getAuthoritativeEntries(war.id);
      expect(
        authoritative.length,
        1,
        reason: 'يجب تجميع النسخة الرسمية لكل لاعب وفترة دون تكرار',
      );
      expect(authoritative.first.id, 'entry_44_rev2');
      expect(authoritative.first.armyLost, 60000);
      expect(authoritative.first.speedupsUsed, 14.0);

      // هـ) التحقق من رفض القيم السالبة
      final negativeEntry = WarEntry(
        id: 'entry_invalid_neg',
        warId: war.id,
        intervalId: interval.id,
        playerId: p.playerId,
        intervalNumber: 1,
        recordedAt: nowUtc,
        armyLost: -500,
      );
      expect(
        () async =>
            await repository.saveEntry(negativeEntry, interval: interval),
        throwsA(isA<ArgumentError>()),
      );

      // و) التحقق من منع اللاعب العادي من اعتماد السجل لنفسه
      expect(
        () async => await repository.approveEntry(
          entryRev2.id,
          coordinatorId: p.playerId,
          warId: war.id,
          callerRole: AppRole.player,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // ز) التحقق من بقاء السجلات بعد إعادة التحميل الافتراضية للمستودع
      final reloadedRepo = LocalWarRepository();
      final persistedEntries = await reloadedRepo.getEntries(war.id);
      expect(persistedEntries.length, 2);
    });

    // =========================================================================
    // السيناريو C: التعارضات والصلاحيات وعزل الممالك (Concurrency & RBAC)
    // =========================================================================
    test('السيناريو C: منع إدخالات الممالك الأخرى، حراسة انتهاء المهلة، وأولوية اعتماد المنسق', () async {
      final nowUtc = DateTime.now().toUtc();
      final war = WarEntity(
        id: 'war_security_scenario_03',
        title: 'معركة حماية المملكة 305',
        status: WarStatus.active,
        startTime: nowUtc,
        kingdomNumber: 305,
      );
      await repository.saveWar(war, callerRole: AppRole.coordinator);

      // 1. عزل الممالك: رفض حفظ إدخال ينتمي للمملكة 999 في حرب المملكة 305
      final crossKingdomEntry = WarEntry(
        id: 'entry_cross_kingdom',
        warId: war.id,
        intervalId: 'int_01',
        playerId: 'intruder_player',
        intervalNumber: 1,
        recordedAt: nowUtc,
        kingdomNumber: 999, // مملكة مختلفة
      );

      expect(
        () async => await repository.saveEntry(crossKingdomEntry),
        throwsA(isA<KingdomMismatchException>()),
      );

      // 2. حراسة انتهاء المهلة: إدخال بعد إغلاق فترة السماح (Grace Close Time)
      final closedInterval = WarInterval(
        id: 'int_closed_test',
        warId: war.id,
        intervalNumber: 1,
        openTime: nowUtc.subtract(const Duration(hours: 3)),
        closeTime: nowUtc.subtract(const Duration(hours: 2)),
        graceCloseTime: nowUtc.subtract(
          const Duration(hours: 1),
        ), // منتهية قبل ساعة
      );

      final lateEntry = WarEntry(
        id: 'entry_very_late',
        warId: war.id,
        intervalId: closedInterval.id,
        playerId: 'lazy_player',
        intervalNumber: 1,
        recordedAt: nowUtc,
        armyLost: 30000,
        syncStatus: EntrySyncStatus.synced,
      );

      // إدخال اللاعب العادي بعد انتهاء المهلة يُرفض ويعزل بصفة rejectedIntervalClosed
      await repository.saveEntry(
        lateEntry,
        interval: closedInterval,
        isCoordinatorAction: false,
      );

      final entriesAfterLate = await repository.getEntries(war.id);
      final storedLate = entriesAfterLate.firstWhere(
        (e) => e.id == 'entry_very_late',
      );
      expect(storedLate.syncStatus, EntrySyncStatus.rejectedIntervalClosed);

      // 3. أولوية المنسق وحفظ سجل التعارض الحبيبي
      final existingEntry = WarEntry(
        id: 'entry_override_target',
        warId: war.id,
        intervalId: 'int_open',
        playerId: 'player_contested',
        intervalNumber: 2,
        recordedAt: nowUtc,
        armyLost: 40000,
        speedupsUsed: 5.0,
        resourcesUsed: 10.0,
        revisionVersion: 1,
      );
      await repository.saveEntry(existingEntry);

      final incomingEntry = WarEntry(
        id: 'entry_override_target',
        warId: war.id,
        intervalId: 'int_open',
        playerId: 'player_contested',
        intervalNumber: 2,
        recordedAt: nowUtc.add(const Duration(minutes: 5)),
        armyLost: 55000,
        speedupsUsed: 8.0,
        resourcesUsed: 10.0,
        revisionVersion: 2,
      );
      await repository.saveEntry(incomingEntry);

      final allContested = await repository.getEntries(war.id);
      final currentContested = allContested.firstWhere(
        (e) => e.id == 'entry_override_target',
      );
      expect(currentContested.armyLost, 55000);
      expect(currentContested.revisionVersion, 2);
    });
  });
}
