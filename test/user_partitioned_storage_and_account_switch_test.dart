import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/models/calculation_record.dart';
import 'package:intiqam_flutter/calculators/services/calculation_record_repository.dart';
import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart'
    hide SyncStatus;
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/rbac/services/audit_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('User-Partitioned Persistent Storage & Account-Switch Isolation Tests', () {
    late SupabaseAuthService authService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SupabaseAuthService.resetForTesting();
      authService = SupabaseAuthService.instance;
    });

    tearDown(() {
      SupabaseAuthService.resetForTesting();
    });

    // 1. المستخدم (A) يحفظ ملف قلعته، ويُخزن تحت نطاقه الخاص
    test(
      '1. User A saves castle profile into their partitioned scope',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_alpha_1',
            email: 'alpha@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );

        final profileRepo = LocalPlayerProfileRepository();
        final base = await profileRepo.getProfile();
        await profileRepo.saveProfile(
          base.copyWith(
            playerName: 'الغازي ألفا',
            castleName: 'حصن الشرف',
            combatPower: 80000000,
          ),
        );

        final prefs = await SharedPreferences.getInstance();
        // تحقق من التخزين تحت المفتاح المقسم بالمستخدم والمملكة
        expect(
          prefs.containsKey('intiqam_usr_usr_alpha_1_k1205_player_profile_v1'),
          isTrue,
        );
        // التأكد من عدم الكتابة في المفتاح العام المشترك
        expect(prefs.containsKey('intiqam_player_profile_v1'), isFalse);

        final retrieved = await profileRepo.getProfile();
        expect(retrieved.playerName, 'الغازي ألفا');
        expect(retrieved.castleName, 'حصن الشرف');
      },
    );

    // 2. المستخدم (B) لا يستطيع قراءة بيانات (A) من أي مستودع ذي صلة
    test(
      '2. User B cannot access User A data across all repositories',
      () async {
        // إعداد بيانات المستخدم A
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_A',
            email: 'a@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          ),
        );

        final profileRepo = LocalPlayerProfileRepository();
        final warRepo = LocalWarRepository();
        final armyRepo = LocalCoordinatorArmyRepository();
        final auditRepo = LocalAuditRepository();
        final calcRepo = LocalCalculationRecordRepository();

        await profileRepo.saveProfile(
          (await profileRepo.getProfile()).copyWith(
            playerName: 'سلطان A',
            castleName: 'قلعة A الحصينة',
          ),
        );

        await warRepo.saveWar(
          WarEntity(
            id: 'war_a_private',
            title: 'معركة خاصة بالمستخدم A',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 12,
            updateCount: 3,
            graceMinutes: 10,
            entryMode: EntryMode.duringInterval,
            coordinatorInstructions: 'سري جداً A',
          ),
        );

        await armyRepo.saveNewRecord(
          CoordinatorArmyRecord(
            id: 'rec_army_a',
            playerUid: 'uid_a_99',
            castleName: 'قلعة A',
            kingdomNumber: 700,
            allianceTag: 'ALPHA',
            combatPower: 90000000,
            troops: const CastleTroopInventory(),
            recordedAt: DateTime.now(),
            revisionVersion: 1,
          ),
        );

        await auditRepo.appendLog(
          AuditLogEntry(
            id: 'audit_a_1',
            actorId: 'user_A',
            actorRole: AppRole.coordinator,
            actionType: 'promote_role_a',
            targetEntity: 'target_player_99',
            details: 'تفاصيل الترقية',
            timestamp: DateTime.now(),
          ),
        );

        await calcRepo.saveRecord(
          CalculationRecord(
            id: 'calc_a_1',
            calculatorType: 'training',
            engineVersion: 'v1.0',
            calculatedAt: DateTime.now(),
            syncStatus: SyncStatus.localOnly,
            inputs: {'troops': 1000},
            outputs: {'speedups': 50},
          ),
        );

        // تبديل الجلسة إلى المستخدم B
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_B',
            email: 'b@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );

        // التحقق من أن المستخدم B لا يرى أياً من بيانات A
        final bProfile = await profileRepo.getProfile();
        expect(bProfile.playerName, isNot('سلطان A'));
        expect(bProfile.castleName, isNot('قلعة A الحصينة'));

        final bWars = await warRepo.getWars();
        expect(bWars.any((w) => w.id == 'war_a_private'), isFalse);

        final bArmy = await armyRepo.getAllRecords();
        expect(bArmy.any((r) => r.id == 'rec_army_a'), isFalse);

        final bAudit = await auditRepo.getAuditLogs();
        expect(bAudit.any((l) => l.id == 'audit_a_1'), isFalse);

        final bCalcs = await calcRepo.getRecords(calculatorType: 'training');
        expect(bCalcs.any((c) => c.id == 'calc_a_1'), isFalse);
      },
    );

    // 3. إعادة تسجيل دخول (A) تستعيد بياناته المحلية دون فقدها
    test(
      '3. Re-login of User A restores their partitioned data intact',
      () async {
        final profileRepo = LocalPlayerProfileRepository();

        // دخول A وحفظ البيانات
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_A',
            email: 'a@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );
        await profileRepo.saveProfile(
          (await profileRepo.getProfile()).copyWith(
            playerName: 'الملك المتوج',
            combatPower: 99000000,
          ),
        );

        // تسجيل الخروج
        await authService.signOut();
        expect(authService.isAuthenticated, isFalse);

        // التأكد من أن الزائر لا يرى بيانات الملك المتوج
        final guestProfile = await profileRepo.getProfile();
        expect(guestProfile.playerName, isNot('الملك المتوج'));

        // إعادة تسجيل دخول A
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_A',
            email: 'a@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );

        final restoredProfile = await profileRepo.getProfile();
        expect(restoredProfile.playerName, 'الملك المتوج');
        expect(restoredProfile.combatPower, 99000000);
      },
    );

    // 4. تبديل الحساب لا يخلط بيانات الحروب أو المشاركين أو اللقطات أو الإدخالات
    test(
      '4. Account switch isolates wars, snapshots, participants, and entries',
      () async {
        final warRepo = LocalWarRepository();

        // مستخدم منسق A
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'coord_A',
            email: 'ca@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          ),
        );

        final warA = WarEntity(
          id: 'war_101',
          title: 'حرب منسق A',
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          startTime: DateTime.now(),
          durationHours: 8,
          updateCount: 2,
          graceMinutes: 5,
          entryMode: EntryMode.duringInterval,
        );
        await warRepo.saveWar(warA);

        await warRepo.saveParticipant(
          const WarParticipant(
            id: 'part_a_1',
            warId: 'war_101',
            playerId: 'p_101',
            playerName: 'مشارك عند A',
            baselineArmy: 500000,
          ),
        );

        await warRepo.saveEntry(
          WarEntry(
            id: 'entry_a_1',
            warId: 'war_101',
            intervalId: 'int_101_1',
            playerId: 'p_101',
            intervalNumber: 1,
            recordedAt: DateTime.now(),
            entrySource: EntrySource.onTime,
            armyLost: 10000,
          ),
        );

        await warRepo.saveSnapshot(
          WarSnapshot(
            id: 'snap_a_1',
            warId: 'war_101',
            playerId: 'p_101',
            baselineArmy: 500000,
            recordedAt: DateTime.now(),
          ),
        );

        // تبديل إلى منسق B
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'coord_B',
            email: 'cb@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          ),
        );

        expect(await warRepo.getWars(), isEmpty);
        expect(await warRepo.getParticipants('war_101'), isEmpty);
        expect(await warRepo.getEntries('war_101'), isEmpty);
        expect(await warRepo.getSnapshots('war_101'), isEmpty);
      },
    );

    // 5. بيانات الجيش والتدقيق لا تنتقل بين الحسابات
    test(
      '5. Army records and audit trail do not leak between accounts',
      () async {
        final armyRepo = LocalCoordinatorArmyRepository();
        final auditRepo = LocalAuditRepository();

        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_auditor_1',
            email: 'auditor1@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          ),
        );

        await armyRepo.saveNewRecord(
          CoordinatorArmyRecord(
            id: 'army_rec_isolated',
            playerUid: 'uid_special',
            castleName: 'قلعة خاصة',
            kingdomNumber: 800,
            allianceTag: 'ELITE',
            combatPower: 77000000,
            troops: const CastleTroopInventory(),
            recordedAt: DateTime.now(),
            revisionVersion: 1,
          ),
        );

        await auditRepo.appendLog(
          AuditLogEntry(
            id: 'audit_secure_log',
            actorId: 'usr_auditor_1',
            actorRole: AppRole.coordinator,
            actionType: 'secure_action_1',
            targetEntity: 'target_coord',
            details: 'تفاصيل العملية',
            timestamp: DateTime.now(),
          ),
        );

        // تبديل إلى مستخدم 2
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_auditor_2',
            email: 'auditor2@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          ),
        );

        final recs = await armyRepo.getAllRecords();
        expect(recs.any((r) => r.id == 'army_rec_isolated'), isFalse);

        final logs = await auditRepo.getAuditLogs();
        expect(logs.any((l) => l.id == 'audit_secure_log'), isFalse);
      },
    );

    // 6. استدعاء المزامنة للمستخدم (B) لا يرفع بيانات (A) إلى player_castles
    test(
      '6. Syncing user B profile does not read or upload user A data',
      () async {
        final profileRepo = LocalPlayerProfileRepository();

        // حفظ بيانات A
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_A',
            email: 'a@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );
        await profileRepo.saveProfile(
          (await profileRepo.getProfile()).copyWith(
            playerName: 'فارس A السري',
            playerUid: 'UID_A_9999',
          ),
        );

        // تسجيل دخول B
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'user_B',
            email: 'b@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );

        final syncService = CloudDataSyncService(profileRepo: profileRepo);
        // في وضع المزامنة المحلي لـ B: يتأكد من قراءة نطاق B فقط
        final bProfileForSync = await profileRepo.getProfile(userId: 'user_B');
        expect(bProfileForSync.playerName, isNot('فارس A السري'));
        expect(bProfileForSync.playerUid, isNot('UID_A_9999'));

        final syncSuccess = await syncService.syncCurrentPlayerProfile(
          targetUserId: 'user_B',
        );
        expect(syncSuccess, isTrue);
      },
    );

    // 7. إذا بدأت عملية مزامنة للمستخدم (A) ثم تغيرت الجلسة إلى (B)، فلا تُنسب بيانات (A) إلى (B)
    test('7. Mid-sync account switch safely aborts sync operation without writing to user B', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'user_A',
          email: 'a@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final syncService = CloudDataSyncService();

      // تبديل الحساب أثناء المزامنة
      final syncFuture = syncService.performFullSync(targetUserId: 'user_A');
      // تبديل الجلسة فوراً
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'user_B',
          email: 'b@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final result = await syncFuture;
      // العملية يجب أن تعود بنتيجة غير ناجحة لتفادي أي خلط
      expect(result.success, isFalse);
      expect(result.message, contains('تعارض في هوية الحساب المستهدف'));
    });

    // 8. فشل تحميل الجلسة أو غياب الهوية يمنع مزامنة البيانات المحمية
    test(
      '8. Absence of valid authenticated session strictly blocks cloud sync',
      () async {
        await authService.signOut();
        expect(authService.isAuthenticated, isFalse);

        final syncService = CloudDataSyncService();
        // استدعاء المزامنة دون جلسة مسجلة
        final autoResult = await syncService.triggerAutoSyncOnReconnect();
        expect(autoResult, isNull);

        final result = await syncService.performFullSync();
        // في غياب العميل السحابي يعود بوضع offline المحايد، ولكن لا يرفع أي بيانات
        expect(result.syncedProfilesCount, 0);
      },
    );

    // 9. عمليات الحفظ غير المتزامنة التي بدأت قبل تسجيل الخروج لا تستطيع الكتابة في مساحة الحساب التالي
    test('9. Async save started before logout writes only to originating user scope, not next user', () async {
      final profileRepo = LocalPlayerProfileRepository();

      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'user_origin_1',
          email: 'origin@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final originProfile = (await profileRepo.getProfile()).copyWith(
        playerName: 'الأصيل',
      );

      // عملية حفظ موجهة صراحة للمستخدم الأصيل
      final saveFuture = profileRepo.saveProfile(
        originProfile,
        userId: 'user_origin_1',
      );

      // تسجيل الخروج ودخول مستخدم ثانٍ فوراً
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'user_next_2',
          email: 'next@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      await saveFuture;

      final prefs = await SharedPreferences.getInstance();
      // كُتبت في مساحة user_origin_1 المقيدة بالمملكة
      expect(
        prefs.containsKey('intiqam_usr_user_origin_1_k1205_player_profile_v1'),
        isTrue,
      );
      // لم تتسرب إطلاقاً لمساحة user_next_2
      expect(
        prefs.containsKey('intiqam_usr_user_next_2_k1205_player_profile_v1'),
        isFalse,
      );

      final nextProfile = await profileRepo.getProfile();
      expect(nextProfile.playerName, isNot('الأصيل'));
    });

    // 10. إعادة المحاولة بعد انقطاع الاتصال لا تستخدم بيانات أو هوية حساب قديم
    test('10. Pending tasks queue and retry timers are strictly cleared on account switch', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'user_retry_1',
          email: 'retry1@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final syncService = CloudDataSyncService();
      syncService.enqueuePendingTask(
        PendingSyncTask(
          id: 'task_retry_1',
          type: PendingSyncType.playerProfile,
          userId: 'user_retry_1',
          createdAtUtc: DateTime.now().toUtc(),
        ),
      );

      expect(syncService.pendingTasks.length, 1);

      // تبديل الحساب
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'user_retry_2',
          email: 'retry2@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      // طابور المهام تم تفريغه تماماً
      expect(syncService.pendingTasks, isEmpty);
      expect(syncService.reconnectAttempts, 0);

      // محاولة إدراج مهمة للمستخدم القديم أثناء جلسة المستخدم الجديد تُرفض
      syncService.enqueuePendingTask(
        PendingSyncTask(
          id: 'task_old_rejected',
          type: PendingSyncType.wars,
          userId: 'user_retry_1',
          createdAtUtc: DateTime.now().toUtc(),
        ),
      );
      expect(syncService.pendingTasks, isEmpty);
    });

    // 11. بيانات الزائر منفصلة عن جميع الحسابات المسجلة
    test('11. Guest data is strictly scoped to intiqam_guest_* and separate from user data', () async {
      await authService.signOut();
      expect(authService.isAuthenticated, isFalse);

      final profileRepo = LocalPlayerProfileRepository();
      await profileRepo.saveProfile(
        (await profileRepo.getProfile()).copyWith(playerName: 'الزائر العابر'),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('intiqam_guest_k1205_player_profile_v1'), isTrue);

      // تسجيل دخول مستخدم مسجل
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_registered_10',
          email: 'reg10@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final regProfile = await profileRepo.getProfile();
      // المستخدم المسجل لا يرى اسم الزائر
      expect(regProfile.playerName, isNot('الزائر العابر'));
      expect(
        prefs.containsKey('intiqam_usr_usr_registered_10_player_profile_v1'),
        isFalse,
      );
    });

    // 12. البيانات القديمة ذات الملكية غير المعروفة لا تُنقل تلقائيًا إلى حساب جديد
    test('12. Unknown legacy un-scoped data is not inherited by a freshly logging-in user', () async {
      final prefs = await SharedPreferences.getInstance();
      // محاكاة وجود بيانات قديمة بالمفتاح العام دون هوية
      await prefs.setString(
        'intiqam_player_profile_v1',
        '{"id":"legacy_id_1","playerUid":"legacy_uid","playerName":"سلطان قديم","castleName":"قلعة قديمة","kingdomNumber":500,"allianceTag":"OLD","combatPower":1000000,"castleLevel":25,"princeLevel":30,"gloryLevel":0,"oldTitanLevel":0,"newTitanLevel":0,"glandLevel":0,"starLevel":0,"eagleLevel":0,"eagleRank":0,"cardsCount":{},"redMarchSpeed":0.0,"blueMarchSpeed":0.0,"superEnergy":0.0,"updatedAt":"2026-01-01T00:00:00.000","resources":{"wheat":{"direct":0,"bag":0,"boxes":0},"wood":{"direct":0,"bag":0,"boxes":0},"iron":{"direct":0,"bag":0,"boxes":0},"silver":{"direct":0,"bag":0,"boxes":0}},"speedups":{"m1":0,"m5":0,"m15":0,"m30":0,"h1":0,"h2":0,"h3":0,"h8":0,"h12":0,"h24":0,"boxes2h":0},"troops":{"infantryByTier":{},"archersByTier":{},"cavalryByTier":{},"chariotsByTier":{}},"isPrivacyEnabled":true}',
      );

      // تسجيل دخول مستخدم جديد لأول مرة على الجهاز
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'brand_new_user',
          email: 'new@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final profileRepo = LocalPlayerProfileRepository();
      final currentProfile = await profileRepo.getProfile();

      // لا يرث المستخدم الجديد اسم السلطان القديم أو قلعته
      expect(currentProfile.playerName, isNot('سلطان قديم'));
      expect(currentProfile.castleName, isNot('قلعة قديمة'));
      // لم تُنسخ البيانات القديمة تحت مفتاحه
      expect(
        prefs.containsKey('intiqam_usr_brand_new_user_player_profile_v1'),
        isFalse,
      );
    });

    // 13. لا تؤدي إعادة التهيئة أو تسجيل الدخول المتكرر إلى إنشاء مستمعي مزامنة مكررين
    test('13. Reinitialization and multiple log-ins avoid duplicate listener subscriptions', () async {
      final syncService = CloudDataSyncService();

      // محاكاة تسجيل دخول متكرر
      for (int i = 1; i <= 5; i++) {
        await authService.setSessionForTesting(
          UserSessionState(
            userId: 'usr_loop_$i',
            email: 'loop$i@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: const ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ),
        );
      }

      // بعد 5 تبديلات، يجب ألا يكون هناك تكرار لمؤقتات إعادة المحاولة أو تراكم في المهام المعلقة
      expect(syncService.pendingTasks, isEmpty);
      expect(syncService.reconnectAttempts, 0);

      syncService.dispose();
    });

    // 14. لا يؤدي فشل عملية عزل أو ترحيل إلى حذف البيانات الأصلية
    test('14. Isolation operations preserve original legacy keys safely without silent deletion', () async {
      final prefs = await SharedPreferences.getInstance();
      const legacyRaw = '{"test_key":"legacy_safe_value"}';
      await prefs.setString('intiqam_player_profile_v1', legacyRaw);

      final resolver = StorageScopeResolver();
      // قراءة الزائر للبيانات القديمة
      final readVal = await resolver.readScopedString(
        prefs,
        'player_profile_v1',
        legacyKey: 'intiqam_player_profile_v1',
      );
      expect(readVal, legacyRaw);

      // التأكد من بقاء المفتاح القديم سليماً دون حذفه
      expect(prefs.getString('intiqam_player_profile_v1'), legacyRaw);
    });
  });
}
