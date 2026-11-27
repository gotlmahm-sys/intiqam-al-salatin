import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/errors/war_settlement_exception.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/speedup_consumption_record.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/speedup_consumption_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageScopeResolver scopeResolver;
  late LocalPlayerProfileRepository profileRepo;
  late LocalSpeedupConsumptionRepository speedupRepo;
  late LocalWarRepository warRepo;

  final testUserId = 'usr_settlement_tester_1';
  final testKingdom = 888;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    scopeResolver = StorageScopeResolver(fixedUserId: testUserId);

    speedupRepo = LocalSpeedupConsumptionRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
    );

    profileRepo = LocalPlayerProfileRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
      speedupConsumptionRepo: speedupRepo,
    );

    warRepo = LocalWarRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
      profileRepo: profileRepo,
      speedupRepo: speedupRepo,
    );

    // تجهيز بروفايل اللاعب الأساسي برصيد محدد
    final initialProfile = PlayerProfile(
      id: 'profile_$testUserId',
      playerUid: '888001',
      playerName: 'فارس المجد',
      kingdomNumber: testKingdom,
      updatedAt: DateTime.now(),
      speedups: const CastleSpeedupInventory(
        m5: 100,
        m15: 50,
        h1: 20, // 20 ساعة
        h2: 10, // 20 ساعة
        h8: 5, // 40 ساعة
      ), // إجمالي الساعات: (100*5 + 50*15 + 20*60 + 10*120 + 5*480) / 60 = 5050 / 60 = 84.16 ساعة
      resources: const CastleResourceInventory(
        wheat: ResourceBalance(direct: 5000000, bag: 10000000), // 15 مليون قمح
        wood: ResourceBalance(direct: 5000000, bag: 10000000), // 15 مليون خشب
      ),
      troops: const CastleTroopInventory(
        infantryByTier: {'T10': 500000},
        archersByTier: {'T10': 400000},
        cavalryByTier: {'T10': 300000},
        chariotsByTier: {'T10': 200000},
      ), // إجمالي 1,400,000 جندي
    );

    await profileRepo.saveProfile(
      initialProfile,
      userId: testUserId,
      kingdomNumber: testKingdom,
    );
  });

  group('دورة استهلاك الموارد واعتماد نتائج الحرب (Section 10)', () {
    // ------------------------- 1. تسجيل الاستهلاك أثناء الحرب -------------------------
    test('1. إضافة سجل استهلاك أثناء الحرب يوثق ارتباطه بالحرب', () async {
      final record = SpeedupConsumptionRecord(
        id: 'rec_war_1',
        userId: testUserId,
        kingdomNumber: testKingdom,
        speedupType: 'healing',
        tierKey: 'h1',
        quantity: 5,
        battleTitle: 'معركة الأبطال',
        warId: 'war_alpha',
      );

      await speedupRepo.addConsumptionRecord(
        record,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final warRecords = await speedupRepo.getWarConsumptionRecords(
        'war_alpha',
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      expect(warRecords.length, 1);
      expect(warRecords.first.quantity, 5);
      expect(warRecords.first.warId, 'war_alpha');
      expect(warRecords.first.isSettled, isFalse);
    });

    test('2. تحديث إجمالي الساعات المستهلكة عند إضافة سجلات متعددة', () async {
      final r1 = SpeedupConsumptionRecord(
        id: 'rec_war_1',
        userId: testUserId,
        kingdomNumber: testKingdom,
        speedupType: 'healing',
        tierKey: 'h1',
        quantity: 3,
        warId: 'war_alpha',
      );
      final r2 = SpeedupConsumptionRecord(
        id: 'rec_war_2',
        userId: testUserId,
        kingdomNumber: testKingdom,
        speedupType: 'universal',
        tierKey: 'h2',
        quantity: 2,
        warId: 'war_alpha',
      );

      await speedupRepo.addConsumptionRecord(
        r1,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      await speedupRepo.addConsumptionRecord(
        r2,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final warRecords = await speedupRepo.getWarConsumptionRecords(
        'war_alpha',
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      final totalWarHours = warRecords.fold<double>(
        0.0,
        (s, r) => s + r.totalHours,
      );

      // 3 ساعات + (2 * 2 = 4 ساعات) = 7 ساعات
      expect(totalWarHours, 7.0);
    });

    test(
      '3. بقاء المخزون الأساسي للاعب دون تغيير أثناء تسجيل الاستهلاك في الحرب',
      () async {
        final profileBefore = await profileRepo.getProfile(
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        final speedupHoursBefore = profileBefore.speedups.totalHours;

        // تسجيل استهلاك 10 ساعات في الحرب
        final record = SpeedupConsumptionRecord(
          id: 'rec_during_war',
          userId: testUserId,
          kingdomNumber: testKingdom,
          speedupType: 'healing',
          tierKey: 'h1',
          quantity: 10,
          warId: 'war_alpha',
        );
        await speedupRepo.addConsumptionRecord(
          record,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        final profileAfter = await profileRepo.getProfile(
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        expect(profileAfter.speedups.totalHours, equals(speedupHoursBefore));
      },
    );

    test(
      '4. ارتباط سجلات الاستهلاك بالحرب والحساب والمملكة الصحيحة وتطبيق العزل',
      () async {
        final rAlpha = SpeedupConsumptionRecord(
          id: 'rec_alpha',
          userId: testUserId,
          kingdomNumber: testKingdom,
          speedupType: 'healing',
          tierKey: 'h1',
          quantity: 4,
          warId: 'war_alpha',
        );
        final rBeta = SpeedupConsumptionRecord(
          id: 'rec_beta',
          userId: testUserId,
          kingdomNumber: testKingdom,
          speedupType: 'healing',
          tierKey: 'h1',
          quantity: 8,
          warId: 'war_beta',
        );

        await speedupRepo.addConsumptionRecord(
          rAlpha,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        await speedupRepo.addConsumptionRecord(
          rBeta,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        final alphaRecords = await speedupRepo.getWarConsumptionRecords(
          'war_alpha',
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        final betaRecords = await speedupRepo.getWarConsumptionRecords(
          'war_beta',
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        expect(alphaRecords.length, 1);
        expect(alphaRecords.first.quantity, 4);
        expect(betaRecords.length, 1);
        expect(betaRecords.first.quantity, 8);
      },
    );

    test('5. التعامل مع الكميات غير الصحيحة أو السالبة برفضها فوراً', () {
      expect(
        () => SpeedupConsumptionRecord(
          id: 'invalid_rec',
          speedupType: 'healing',
          tierKey: 'h1',
          quantity: 0,
        ),
        throwsArgumentError,
      );

      expect(
        () => SpeedupConsumptionRecord(
          id: 'negative_rec',
          speedupType: 'healing',
          tierKey: 'h1',
          quantity: -5,
        ),
        throwsArgumentError,
      );
    });

    // ------------------------- 2. المراجعة والاعتماد -------------------------
    test('6 & 7 & 8. ظهور ملخص الاستهلاك الصحيح قبل الاعتماد وبقاء المخزون دون تغيير أثناء المعاينة', () async {
      final war = WarEntity(
        id: 'war_preview_test',
        title: 'معركة الاستطلاع',
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        startTime: DateTime.now().subtract(const Duration(hours: 2)),
      );
      await warRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final participant = WarParticipant(
        id: 'part_preview_1',
        warId: war.id,
        playerId: testUserId,
        playerName: 'فارس المجد',
      );
      await warRepo.saveParticipant(participant, userId: testUserId);

      // تسجيل استهلاك 6 ساعات تسريع و 2 مليون موارد
      final entry = WarEntry(
        id: 'entry_p1',
        warId: war.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now(),
        speedupsUsed: 6.0,
        resourcesUsed: 2.0,
        armyLost: 50000,
        armyHealed: 20000,
      );
      await warRepo.saveEntry(entry, userId: testUserId);

      final profileBeforePreview = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      // طلب المعاينة
      final preview = await warRepo.previewWarSettlement(
        war.id,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      expect(preview.warId, war.id);
      expect(preview.isSettled, isFalse);
      expect(preview.totalSpeedupHours, 6.0);
      expect(preview.totalResourcesMillions, 2.0);
      expect(preview.canSettle, isTrue);
      expect(preview.participantDetails.length, 1);
      expect(preview.participantDetails.first.playerName, 'فارس المجد');

      // 7 & 8: المخزون الأساسي لم يتغير إطلاقاً بمجرد فتح المعاينة وقبل التأكيد النهائي
      final profileAfterPreview = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(
        profileAfterPreview.speedups.totalHours,
        equals(profileBeforePreview.speedups.totalHours),
      );
      expect(
        profileAfterPreview.resources.wheat.direct,
        equals(profileBeforePreview.resources.wheat.direct),
      );
    });

    test('9 & 10. خصم الكميات الصحيحة عند الاعتماد الناجح وحفظ سجل الاعتماد وسجل العملية', () async {
      final war = WarEntity(
        id: 'war_settle_success',
        title: 'معركة النصر',
        warType: WarType.speedupsAndResources,
        status: WarStatus.active,
        startTime: DateTime.now().subtract(const Duration(hours: 3)),
      );
      await warRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final participant = WarParticipant(
        id: 'part_success_1',
        warId: war.id,
        playerId: testUserId,
        playerName: 'فارس المجد',
      );
      await warRepo.saveParticipant(participant, userId: testUserId);

      final entry = WarEntry(
        id: 'entry_success_1',
        warId: war.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now(),
        speedupsUsed: 4.0, // 4 ساعات تسريع
        resourcesUsed: 2.0, // 2 مليون موارد (1 مليون قمح + 1 مليون خشب)
      );
      await warRepo.saveEntry(entry, userId: testUserId);

      final profileBefore = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      final speedupHoursBefore = profileBefore.speedups.totalHours;
      final wheatDirectBefore = profileBefore.resources.wheat.direct;
      final woodDirectBefore = profileBefore.resources.wood.direct;

      // تنفيذ الاعتماد بواسطة منسق معتمد
      final settlement = await warRepo.settleWarConsumption(
        war.id,
        settledBy: 'coord_tester',
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      expect(settlement.warId, war.id);
      expect(settlement.settledBy, 'coord_tester');
      expect(settlement.totalSpeedupHours, 4.0);
      expect(settlement.totalResourcesMillions, 2.0);

      // 9: التحقق من خصم الكميات الصحيحة بدقة من المخزون الأساسي
      final profileAfter = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(
        profileAfter.speedups.totalHours,
        closeTo(speedupHoursBefore - 4.0, 0.01),
      );
      expect(
        profileAfter.resources.wheat.direct,
        equals(wheatDirectBefore - 1000000.0),
      );
      expect(
        profileAfter.resources.wood.direct,
        equals(woodDirectBefore - 1000000.0),
      );

      // 10: التحقق من حفظ حالة الاعتماد وسجل العملية في SharedPreferences
      final savedWar = await warRepo.getWarById(
        war.id,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(savedWar?.isSettled, isTrue);
      expect(savedWar?.settlementId, settlement.id);
      expect(savedWar?.status, WarStatus.finished);

      final savedSettlement = await warRepo.getWarSettlement(
        war.id,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(savedSettlement, isNotNull);
      expect(savedSettlement?.id, settlement.id);
    });

    test('11. بقاء إحصائيات الحرب والسجلات متاحة للعرض بعد الاعتماد', () async {
      final war = WarEntity(
        id: 'war_preserve_test',
        title: 'معركة الحفاظ على السجلات',
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        startTime: DateTime.now().subtract(const Duration(hours: 1)),
      );
      await warRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final participant = WarParticipant(
        id: 'part_p_1',
        warId: war.id,
        playerId: testUserId,
        playerName: 'فارس المجد',
      );
      await warRepo.saveParticipant(participant, userId: testUserId);

      final entry = WarEntry(
        id: 'entry_p_1',
        warId: war.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now(),
        armyLost: 25000,
        armyHealed: 15000,
        speedupsUsed: 2.0,
      );
      await warRepo.saveEntry(entry, userId: testUserId);

      // الاعتماد
      await warRepo.settleWarConsumption(
        war.id,
        settledBy: 'coord_tester',
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      // السجلات والإحصائيات لا تزال متاحة وقابلة للقراءة
      final entriesAfter = await warRepo.getEntries(war.id, userId: testUserId);
      expect(entriesAfter.length, 1);
      expect(entriesAfter.first.armyLost, 25000);
      expect(entriesAfter.first.armyHealed, 15000);
      expect(entriesAfter.first.speedupsUsed, 2.0);

      final participantsAfter = await warRepo.getParticipants(
        war.id,
        userId: testUserId,
      );
      expect(participantsAfter.length, 1);
    });

    test(
      '12. منع إضافة استهلاك جديد إلى حرب معتمدة عبر التدفق المعتاد',
      () async {
        final war = WarEntity(
          id: 'war_closed_settled',
          title: 'معركة مقفلة ومعتمدة',
          warType: WarType.speedupsOnly,
          status: WarStatus.finished,
          isSettled: true,
          settlementId: 'settle_war_closed_settled',
          startTime: DateTime.now().subtract(const Duration(hours: 5)),
        );
        await warRepo.saveWar(
          war,
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        final newEntry = WarEntry(
          id: 'illegal_entry',
          warId: war.id,
          intervalId: 'int_1',
          playerId: testUserId,
          intervalNumber: 1,
          recordedAt: DateTime.now(),
          speedupsUsed: 5.0,
        );

        expect(
          () => warRepo.saveEntry(newEntry, userId: testUserId),
          throwsA(isA<WarSettlementException>()),
        );
      },
    );

    // ------------------------- 3. منع التكرار والأخطاء (Idempotency) -------------------------
    test(
      '13. منع تكرار الخصم عند استدعاء الاعتماد أكثر من مرة (Idempotency)',
      () async {
        final war = WarEntity(
          id: 'war_double_tap',
          title: 'معركة الضغط المزدوج',
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          startTime: DateTime.now().subtract(const Duration(hours: 1)),
        );
        await warRepo.saveWar(
          war,
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        final participant = WarParticipant(
          id: 'part_dt_1',
          warId: war.id,
          playerId: testUserId,
          playerName: 'فارس المجد',
        );
        await warRepo.saveParticipant(participant, userId: testUserId);

        final entry = WarEntry(
          id: 'entry_dt_1',
          warId: war.id,
          intervalId: 'int_1',
          playerId: testUserId,
          intervalNumber: 1,
          recordedAt: DateTime.now(),
          speedupsUsed: 3.0,
        );
        await warRepo.saveEntry(entry, userId: testUserId);

        // الاستدعاء الأول
        final settlement1 = await warRepo.settleWarConsumption(
          war.id,
          settledBy: 'coord_tester',
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        final profileAfterFirst = await profileRepo.getProfile(
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        // الاستدعاء الثاني مباشرة على نفس الحرب
        final settlement2 = await warRepo.settleWarConsumption(
          war.id,
          settledBy: 'coord_tester',
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        // يجب أن يرجع نفس السجل الثابت دون أي خصم إضافي
        expect(settlement2.id, equals(settlement1.id));

        final profileAfterSecond = await profileRepo.getProfile(
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        expect(
          profileAfterSecond.speedups.totalHours,
          equals(profileAfterFirst.speedups.totalHours),
        );
      },
    );

    test('14. عدم تكرار الخصم بعد إعادة تحميل المستودع والتطبيق', () async {
      final war = WarEntity(
        id: 'war_reload_test',
        title: 'معركة إعادة التحميل',
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        startTime: DateTime.now().subtract(const Duration(hours: 2)),
      );
      await warRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      await warRepo.saveParticipant(
        WarParticipant(
          id: 'p_rel_1',
          warId: war.id,
          playerId: testUserId,
          playerName: 'فارس المجد',
        ),
        userId: testUserId,
      );
      await warRepo.saveEntry(
        WarEntry(
          id: 'e_rel_1',
          warId: war.id,
          intervalId: 'int_1',
          playerId: testUserId,
          intervalNumber: 1,
          recordedAt: DateTime.now(),
          speedupsUsed: 5.0,
        ),
        userId: testUserId,
      );

      // الاعتماد
      await warRepo.settleWarConsumption(
        war.id,
        settledBy: 'coord_tester',
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      final profileAfterSettle = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      // محاكاة إعادة فتح التطبيق بإنشاء مستودع جديد تماماً لنفس التخزين
      final reloadedWarRepo = LocalWarRepository(
        scopeResolver: scopeResolver,
        scopedUserId: testUserId,
        profileRepo: profileRepo,
        speedupRepo: speedupRepo,
      );

      // محاولة الاعتماد مرة أخرى
      final reloadedSettlement = await reloadedWarRepo.settleWarConsumption(
        war.id,
        settledBy: 'coord_tester',
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      expect(reloadedSettlement.id, 'settle_${war.id}');
      final profileAfterReload = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(
        profileAfterReload.speedups.totalHours,
        equals(profileAfterSettle.speedups.totalHours),
      );
    });

    test(
      '16. التعامل مع نقص الرصيد برفض الاعتماد وحماية المخزون من الرصيد السالب',
      () async {
        // إعداد بروفايل برصيد ضعيف (ساعة تسريع واحدة فقط)
        final poorUserId = 'usr_poor_player';
        final poorProfile = PlayerProfile(
          id: 'profile_$poorUserId',
          playerName: 'لاعب محدود',
          updatedAt: DateTime.now(),
          speedups: const CastleSpeedupInventory(h1: 1), // ساعة واحدة فقط
          resources: const CastleResourceInventory(),
        );
        await profileRepo.saveProfile(
          poorProfile,
          userId: poorUserId,
          kingdomNumber: testKingdom,
        );

        final war = WarEntity(
          id: 'war_shortage_test',
          title: 'معركة العجز',
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          startTime: DateTime.now().subtract(const Duration(hours: 1)),
        );
        await warRepo.saveWar(
          war,
          callerRole: AppRole.coordinator,
          userId: poorUserId,
          kingdomNumber: testKingdom,
        );

        await warRepo.saveParticipant(
          WarParticipant(
            id: 'part_poor_1',
            warId: war.id,
            playerId: poorUserId,
            playerName: 'لاعب محدود',
          ),
          userId: poorUserId,
        );

        // تسجيل استهلاك 50 ساعة تسريع (بينما المتاح ساعة واحدة)
        await warRepo.saveEntry(
          WarEntry(
            id: 'e_poor_1',
            warId: war.id,
            intervalId: 'int_1',
            playerId: poorUserId,
            intervalNumber: 1,
            recordedAt: DateTime.now(),
            speedupsUsed: 50.0,
          ),
          userId: poorUserId,
        );

        // فحص المعاينة: توضح وجود عجز
        final preview = await warRepo.previewWarSettlement(
          war.id,
          userId: poorUserId,
          kingdomNumber: testKingdom,
        );
        expect(preview.canSettle, isFalse);
        expect(preview.participantDetails.first.hasShortage, isTrue);

        // محاولة الاعتماد يجب أن ترمي InsufficientInventoryException
        expect(
          () => warRepo.settleWarConsumption(
            war.id,
            settledBy: 'coord_tester',
            callerRole: AppRole.coordinator,
            userId: poorUserId,
            kingdomNumber: testKingdom,
          ),
          throwsA(isA<InsufficientInventoryException>()),
        );

        // المخزون لم يتغير ولم يصبح سالباً
        final checkProfile = await profileRepo.getProfile(
          userId: poorUserId,
          kingdomNumber: testKingdom,
        );
        expect(checkProfile.speedups.h1, equals(1));
      },
    );

    // ------------------------- 4. الجيش والصلاحيات وعزل الممالك -------------------------
    test('19. عدم تعديل الجيش الأساسي عند إدخال خسائر الحرب', () async {
      final profileBefore = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      final initialTroops = profileBefore.troops.totalTroops;

      final war = WarEntity(
        id: 'war_army_loss_test',
        title: 'معركة الخسائر الميدانية',
        warType: WarType.armyLossOnly,
        status: WarStatus.active,
        startTime: DateTime.now(),
      );
      await warRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      await warRepo.saveParticipant(
        WarParticipant(
          id: 'p_loss_1',
          warId: war.id,
          playerId: testUserId,
          playerName: 'فارس المجد',
        ),
        userId: testUserId,
      );

      // إدخال خسائر 200,000 جندي
      await warRepo.saveEntry(
        WarEntry(
          id: 'e_loss_1',
          warId: war.id,
          intervalId: 'int_1',
          playerId: testUserId,
          intervalNumber: 1,
          recordedAt: DateTime.now(),
          armyLost: 200000,
        ),
        userId: testUserId,
      );

      // فحص جيش القلعة الأساسي: يجب أن يظل 1,400,000 دون أي خصم!
      final profileAfter = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(profileAfter.troops.totalTroops, equals(initialTroops));
    });

    test(
      '20. عدم تعديل الجيش الأساسي عند اعتماد استهلاك الموارد والتسريعات',
      () async {
        final profileBefore = await profileRepo.getProfile(
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        final initialTroops = profileBefore.troops.totalTroops;

        final war = WarEntity(
          id: 'war_army_untouched_on_settle',
          title: 'معركة حماية الجيش عند الاعتماد',
          warType: WarType.speedupsAndResources,
          status: WarStatus.active,
          startTime: DateTime.now().subtract(const Duration(hours: 2)),
        );
        await warRepo.saveWar(
          war,
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        await warRepo.saveParticipant(
          WarParticipant(
            id: 'p_untouched_1',
            warId: war.id,
            playerId: testUserId,
            playerName: 'فارس المجد',
          ),
          userId: testUserId,
        );

        await warRepo.saveEntry(
          WarEntry(
            id: 'e_untouched_1',
            warId: war.id,
            intervalId: 'int_1',
            playerId: testUserId,
            intervalNumber: 1,
            recordedAt: DateTime.now(),
            armyLost: 100000,
            armyHealed: 50000,
            speedupsUsed: 2.0,
            resourcesUsed: 1.0,
          ),
          userId: testUserId,
        );

        // اعتماد الحرب
        await warRepo.settleWarConsumption(
          war.id,
          settledBy: 'coord_tester',
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        // التأكد الصارم من أن أعداد الجيش الأساسية في القلعة لم تنقص جندياً واحداً!
        final profileAfter = await profileRepo.getProfile(
          userId: testUserId,
          kingdomNumber: testKingdom,
        );
        expect(profileAfter.troops.totalTroops, equals(initialTroops));
        expect(profileAfter.troops.infantryByTier['T10'], equals(500000));
        expect(profileAfter.troops.archersByTier['T10'], equals(400000));
      },
    );

    test(
      '21. عدم السماح للمستخدم غير المخول (لاعب عادي) باعتماد الحرب',
      () async {
        final war = WarEntity(
          id: 'war_unauth_test',
          title: 'معركة محاولة لاعب الاعتماد',
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          startTime: DateTime.now(),
        );
        await warRepo.saveWar(
          war,
          callerRole: AppRole.coordinator,
          userId: testUserId,
          kingdomNumber: testKingdom,
        );

        expect(
          () => warRepo.settleWarConsumption(
            war.id,
            settledBy: 'player_intruder',
            callerRole: AppRole.player,
            userId: testUserId,
            kingdomNumber: testKingdom,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      },
    );

    test('22. عزل بيانات الحرب وسجلاتها بين الممالك المختلفة', () async {
      final warKingdom888 = WarEntity(
        id: 'war_kd_888',
        title: 'معركة المملكة 888',
        startTime: DateTime.now(),
      );
      final warKingdom999 = WarEntity(
        id: 'war_kd_999',
        title: 'معركة المملكة 999',
        startTime: DateTime.now(),
      );

      await warRepo.saveWar(
        warKingdom888,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: 888,
      );
      await warRepo.saveWar(
        warKingdom999,
        callerRole: AppRole.coordinator,
        userId: testUserId,
        kingdomNumber: 999,
      );

      final wars888 = await warRepo.getWars(
        userId: testUserId,
        kingdomNumber: 888,
      );
      final wars999 = await warRepo.getWars(
        userId: testUserId,
        kingdomNumber: 999,
      );

      expect(wars888.any((w) => w.id == 'war_kd_888'), isTrue);
      expect(wars888.any((w) => w.id == 'war_kd_999'), isFalse);

      expect(wars999.any((w) => w.id == 'war_kd_999'), isTrue);
      expect(wars999.any((w) => w.id == 'war_kd_888'), isFalse);
    });
  });
}
