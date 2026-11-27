import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart'
    hide SyncStatus;
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/models/kingdom_models.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/kingdom/widgets/kingdom_selector_widget.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-50: Multi-Kingdom Architecture & Active Kingdom Context Tests', () {
    late SupabaseAuthService authService;
    late ActiveKingdomService kingdomService;
    final now = DateTime(2026, 1, 1);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SupabaseAuthService.resetForTesting();
      ActiveKingdomService.resetForTesting();
      authService = SupabaseAuthService.instance;
      kingdomService = ActiveKingdomService.instance;
    });

    tearDown(() {
      ActiveKingdomService.resetForTesting();
      SupabaseAuthService.resetForTesting();
    });

    // 1. المستخدم الذي ينتمي إلى مملكة واحدة: اختيار تلقائي وسياق نشط
    test(
      '1. User belonging to 1 kingdom auto-selects and loads context properly',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_single_kd',
            email: 'single@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_1',
            kingdomId: 'kd_700',
            userId: 'usr_single_kd',
            kingdomNumber: 700,
            kingdomName: 'مملكة النصر',
            roleInKingdom: AppRole.player,
            joinedAt: now,
          ),
        );

        expect(kingdomService.hasActiveKingdom, isTrue);
        expect(kingdomService.activeKingdomNumber, 700);
        expect(kingdomService.activeRole, AppRole.player);
        expect(kingdomService.availableMemberships.length, 1);
      },
    );

    // 2. المستخدم الذي ينتمي إلى مملكتين أو أكثر
    test('2. User belonging to 2 or more kingdoms has all available memberships listed', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_multi_kd',
          email: 'multi@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_multi_1',
          kingdomId: 'kd_700',
          userId: 'usr_multi_kd',
          kingdomNumber: 700,
          kingdomName: 'مملكة 700',
          roleInKingdom: AppRole.player,
          joinedAt: now,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_multi_2',
          kingdomId: 'kd_800',
          userId: 'usr_multi_kd',
          kingdomNumber: 800,
          kingdomName: 'مملكة 800',
          roleInKingdom: AppRole.coordinator,
          joinedAt: now,
        ),
      );

      expect(kingdomService.availableMemberships.length, 2);
      expect(kingdomService.activeKingdomNumber, 700);
      expect(kingdomService.isMultiKingdomUser, isTrue);
    });

    // 3. اختلاف دور المستخدم بين مملكتين (لاعب في 700، منسق في 800)
    test(
      '3. User role differs between kingdoms without authority bleeding',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_role_diff',
            email: 'diff@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_700',
            kingdomId: 'kd_700',
            userId: 'usr_role_diff',
            kingdomNumber: 700,
            kingdomName: 'مملكة 700',
            roleInKingdom: AppRole.player,
            joinedAt: now,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_800',
            kingdomId: 'kd_800',
            userId: 'usr_role_diff',
            kingdomNumber: 800,
            kingdomName: 'مملكة 800',
            roleInKingdom: AppRole.coordinator,
            joinedAt: now,
          ),
        );

        // في مملكة 700: لاعب فقط
        expect(kingdomService.activeKingdomNumber, 700);
        expect(kingdomService.activeRole, AppRole.player);
        expect(kingdomService.canCoordinateInActiveKingdom, isFalse);
        expect(
          () => kingdomService.ensureCoordinatorAuthority('إنشاء حرب'),
          throwsA(isA<UnauthorizedOperationException>()),
        );

        // التبديل إلى مملكة 800: منسق كامل الصلاحيات
        await kingdomService.switchActiveKingdom(800);
        expect(kingdomService.activeKingdomNumber, 800);
        expect(kingdomService.activeRole, AppRole.coordinator);
        expect(kingdomService.canCoordinateInActiveKingdom, isTrue);
        expect(
          () => kingdomService.ensureCoordinatorAuthority('إنشاء حرب'),
          returnsNormally,
        );
      },
    );

    // 4. منع الوصول إلى مملكة ليست ضمن عضوياته
    test(
      '4. Access is strictly denied to a kingdom not in user memberships',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_locked',
            email: 'locked@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_my_kd',
            kingdomId: 'kd_700',
            userId: 'usr_locked',
            kingdomNumber: 700,
            kingdomName: 'مملكتي الوحيدة',
            roleInKingdom: AppRole.player,
            joinedAt: now,
          ),
        );

        // محاولة التبديل إلى مملكة 999 غير مسجلة له
        expect(
          () => kingdomService.switchActiveKingdom(999),
          throwsA(isA<UnauthorizedOperationException>()),
        );
        // التأكد من بقاء المملكة الحالية دون تغيير
        expect(kingdomService.activeKingdomNumber, 700);
      },
    );

    // 5. تغيير المملكة النشطة وتحديث البيانات المعروضة
    test(
      '5. Switching active kingdom updates active context, profile, and wars',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_data_switch',
            email: 'data@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_s1',
            kingdomId: 'kd_700',
            userId: 'usr_data_switch',
            kingdomNumber: 700,
            kingdomName: 'مملكة 700',
            roleInKingdom: AppRole.player,
            joinedAt: now,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_s2',
            kingdomId: 'kd_800',
            userId: 'usr_data_switch',
            kingdomNumber: 800,
            kingdomName: 'مملكة 800',
            roleInKingdom: AppRole.coordinator,
            joinedAt: now,
          ),
        );

        final profileRepo = LocalPlayerProfileRepository();
        final warRepo = LocalWarRepository();

        // حفظ بروفايل في مملكة 700
        final p700 = await profileRepo.getProfile(kingdomNumber: 700);
        await profileRepo.saveProfile(
          p700.copyWith(playerName: 'فارس مملكة 700', combatPower: 50000000),
          kingdomNumber: 700,
        );

        // حفظ بروفايل وحرب في مملكة 800
        final p800 = await profileRepo.getProfile(kingdomNumber: 800);
        await profileRepo.saveProfile(
          p800.copyWith(playerName: 'قائد مملكة 800', combatPower: 95000000),
          kingdomNumber: 800,
        );

        await warRepo.saveWar(
          WarEntity(
            id: 'war_800_1',
            title: 'معركة فتح 800',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 12,
            updateCount: 4,
            graceMinutes: 10,
            entryMode: EntryMode.afterInterval,
            coordinatorInstructions: 'تعليمات 800',
          ),
          callerRole: AppRole.coordinator,
          kingdomNumber: 800,
        );

        // الفحص في سياق مملكة 700
        expect(kingdomService.activeKingdomNumber, 700);
        final currentP700 = await profileRepo.getProfile();
        expect(currentP700.playerName, 'فارس مملكة 700');
        final wars700 = await warRepo.getWars();
        expect(wars700.any((w) => w.id == 'war_800_1'), isFalse);

        // التبديل إلى مملكة 800
        await kingdomService.switchActiveKingdom(800);
        expect(kingdomService.activeKingdomNumber, 800);
        final currentP800 = await profileRepo.getProfile();
        expect(currentP800.playerName, 'قائد مملكة 800');
        final wars800 = await warRepo.getWars();
        expect(wars800.any((w) => w.id == 'war_800_1'), isTrue);
      },
    );

    // 6. منع ظهور بيانات المملكة السابقة بعد التبديل
    test(
      '6. Data of Kingdom A does NOT leak or remain visible in Kingdom B',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_leak_prevent',
            email: 'leak@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_a',
            kingdomId: 'kd_100',
            userId: 'usr_leak_prevent',
            kingdomNumber: 100,
            kingdomName: 'مملكة 100',
            roleInKingdom: AppRole.coordinator,
            joinedAt: now,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_b',
            kingdomId: 'kd_200',
            userId: 'usr_leak_prevent',
            kingdomNumber: 200,
            kingdomName: 'مملكة 200',
            roleInKingdom: AppRole.coordinator,
            joinedAt: now,
          ),
        );

        final armyRepo = LocalCoordinatorArmyRepository();
        final dt = DateTime.now();

        await armyRepo.saveNewRecord(
          CoordinatorArmyRecord(
            id: 'rec_k100',
            playerUid: 'uid_k100',
            castleName: 'قلعة مملكة 100 السرية',
            troops: const CastleTroopInventory(),
            recordedAt: dt,
          ),
          kingdomNumber: 100,
        );

        // في مملكة 100: السجل موجود
        final recs100 = await armyRepo.getAllRecords(kingdomNumber: 100);
        expect(recs100.any((r) => r.id == 'rec_k100'), isTrue);

        // في مملكة 200: السجل غير موجود إطلاقاً
        await kingdomService.switchActiveKingdom(200);
        final recs200 = await armyRepo.getAllRecords();
        expect(recs200.any((r) => r.id == 'rec_k100'), isFalse);
      },
    );

    // 7. عزل بيانات المستخدم والمملكة في التخزين المحلي (Scoped Keys)
    test(
      '7. Local storage keys are partitioned by user AND active kingdom',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_scope_test',
            email: 'scope@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        final resolver = StorageScopeResolver();
        final key700 = resolver.buildKingdomKey(
          'profile_v1',
          kingdomNumber: 700,
        );
        final key800 = resolver.buildKingdomKey(
          'profile_v1',
          kingdomNumber: 800,
        );
        final keyGeneral = resolver.buildKingdomKey('profile_v1');

        expect(key700, 'intiqam_usr_usr_scope_test_k700_profile_v1');
        expect(key800, 'intiqam_usr_usr_scope_test_k800_profile_v1');
        expect(keyGeneral, 'intiqam_usr_usr_scope_test_profile_v1');
        expect(key700, isNot(equals(key800)));
      },
    );

    // 8. الحفاظ على بيانات المستخدم عند تسجيل الخروج ثم تسجيل الدخول مجددًا
    test(
      '8. Persisting active kingdom choice survives sign-out and sign-in cycle',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_relogin',
            email: 'relogin@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_r1',
            kingdomId: 'kd_555',
            userId: 'usr_relogin',
            kingdomNumber: 555,
            kingdomName: 'مملكة 555',
            roleInKingdom: AppRole.player,
            joinedAt: now,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_r2',
            kingdomId: 'kd_777',
            userId: 'usr_relogin',
            kingdomNumber: 777,
            kingdomName: 'مملكة 777',
            roleInKingdom: AppRole.coordinator,
            joinedAt: now,
          ),
        );

        // التبديل إلى 777
        await kingdomService.switchActiveKingdom(777);
        expect(kingdomService.activeKingdomNumber, 777);

        // تسجيل الخروج
        await authService.signOut();
        expect(kingdomService.hasActiveKingdom, isFalse);
        expect(kingdomService.availableMemberships.isEmpty, isTrue);

        // تسجيل الدخول مرة ثانية بنفس المستخدم
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_relogin',
            email: 'relogin@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        // إعادة تحميل العضويات
        await kingdomService.loadMemberships();
        expect(kingdomService.activeKingdomNumber, 777);
        expect(kingdomService.activeRole, AppRole.coordinator);
      },
    );

    // 9. تبديل الحساب أثناء تحميل بيانات المملكة
    test('9. Account switch clears active kingdom context and memberships completely', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_account_1',
          email: 'acc1@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_acc1',
          kingdomId: 'kd_300',
          userId: 'usr_account_1',
          kingdomNumber: 300,
          kingdomName: 'مملكة 300',
          roleInKingdom: AppRole.coordinator,
          joinedAt: now,
        ),
      );

      expect(kingdomService.activeKingdomNumber, 300);

      // تبديل الحساب إلى مستخدم آخر
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_account_2',
          email: 'acc2@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      // التأكد أن سياق المستخدم الأول تم مسحه بالكامل ولا يتسرب للثاني
      expect(
        kingdomService.availableMemberships.any(
          (m) => m.userId == 'usr_account_1',
        ),
        isFalse,
      );
      expect(kingdomService.activeKingdomNumber, isNull);
    });

    // 10. تبديل المملكة أثناء وجود عمليات غير متزامنة قيد التنفيذ (activeEpoch cancellation)
    test('10. Switching active kingdom increments epoch and discards stale async results', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_async_epoch',
          email: 'epoch@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_ep1',
          kingdomId: 'kd_700',
          userId: 'usr_async_epoch',
          kingdomNumber: 700,
          kingdomName: 'مملكة 700',
          roleInKingdom: AppRole.player,
          joinedAt: now,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_ep2',
          kingdomId: 'kd_800',
          userId: 'usr_async_epoch',
          kingdomNumber: 800,
          kingdomName: 'مملكة 800',
          roleInKingdom: AppRole.player,
          joinedAt: now,
        ),
      );

      final initialEpoch = kingdomService.activeEpoch;
      expect(kingdomService.isEpochStale(initialEpoch), isFalse);

      // تبديل المملكة
      await kingdomService.switchActiveKingdom(800);
      // الـ epoch القديم أصبح غير صالح
      expect(kingdomService.isEpochStale(initialEpoch), isTrue);
      expect(kingdomService.activeEpoch > initialEpoch, isTrue);
    });

    // 11. رفض عمليات الحفظ عند غياب عضوية أو سياق صالح
    test('11. Saving protected coordinator records without authority or valid kingdom throws', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_guard_test',
          email: 'guard@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_g1',
          kingdomId: 'kd_700',
          userId: 'usr_guard_test',
          kingdomNumber: 700,
          kingdomName: 'مملكة 700',
          roleInKingdom: AppRole.player, // لاعب فقط
          joinedAt: now,
        ),
      );

      final warRepo = LocalWarRepository();

      // محاولة حفظ حرب جديدة بدون دور منسق
      expect(
        () => warRepo.saveWar(
          WarEntity(
            id: 'war_unauth',
            title: 'حرب غير مصرح بها',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 6,
            updateCount: 4,
            graceMinutes: 10,
            entryMode: EntryMode.afterInterval,
            coordinatorInstructions: 'تعليمات',
          ),
          callerRole: AppRole.player,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    // 12. عدم رفع بيانات مملكة أو حساب إلى سياق مختلف أثناء المزامنة
    test('12. CloudDataSyncService rejects tasks with mismatched active kingdom context', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_sync_kd',
          email: 'synckd@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      await kingdomService.registerMembership(
        KingdomMembership(
          id: 'mem_sync_1',
          kingdomId: 'kd_700',
          userId: 'usr_sync_kd',
          kingdomNumber: 700,
          kingdomName: 'مملكة 700',
          roleInKingdom: AppRole.player,
          joinedAt: now,
        ),
      );

      final syncService = CloudDataSyncService();

      // إضافة مهمة معلقة تخص مملكة 800 بينما المملكة النشطة 700
      syncService.enqueuePendingTask(
        PendingSyncTask(
          id: 'task_wrong_kd',
          type: PendingSyncType.playerProfile,
          userId: 'usr_sync_kd',
          kingdomNumber: 800, // لا يطابق 700
          createdAtUtc: DateTime.now().toUtc(),
        ),
      );

      // التأكد أن المهمة رُفضت ولم تُدرج في قائمة الانتظار
      expect(
        syncService.pendingTasks.any((t) => t.id == 'task_wrong_kd'),
        isFalse,
      );
    });

    // 13. معالجة عدم وجود ممالك أو فشل تحميل العضويات
    test('13. Empty states and no-memberships are handled safely without random fallback', () async {
      await authService.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_no_kingdoms',
          email: 'none@intiqam.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      await kingdomService.loadMemberships();

      expect(kingdomService.hasActiveKingdom, isFalse);
      expect(kingdomService.activeKingdomNumber, isNull);
      expect(kingdomService.activeRole, isNull);
      expect(kingdomService.availableMemberships.isEmpty, isTrue);

      // طلب عملية تتطلب مملكة نشطة
      expect(
        () => kingdomService.ensureActiveKingdomSelected('عرض الحروب'),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    // 14. اختبار تفاعل ودجة محدد المملكة (KingdomSelectorWidget) في الواجهة
    testWidgets(
      '14. KingdomSelectorWidget renders active kingdom, role badge, and dialog options',
      (tester) async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_ui_kd',
            email: 'uikd@intiqam.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_ui_1',
            kingdomId: 'kd_700',
            userId: 'usr_ui_kd',
            kingdomNumber: 700,
            kingdomName: 'مملكة المجد',
            roleInKingdom: AppRole.player,
            joinedAt: now,
          ),
        );

        await kingdomService.registerMembership(
          KingdomMembership(
            id: 'mem_ui_2',
            kingdomId: 'kd_800',
            userId: 'usr_ui_kd',
            kingdomNumber: 800,
            kingdomName: 'مملكة النصر',
            roleInKingdom: AppRole.coordinator,
            joinedAt: now,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(actions: const [KingdomSelectorWidget()]),
            ),
          ),
        );

        // التحقق من ظهور زر المملكة النشطة (#700) وشارة الدور لاعب
        expect(find.byKey(const Key('kingdom_selector_btn')), findsOneWidget);
        expect(find.text('#700'), findsOneWidget);
        expect(find.text('لاعب'), findsOneWidget);

        // النقر على الزر لفتح نافذة التبديل بين الممالك
        await tester.tap(find.byKey(const Key('kingdom_selector_btn')));
        await tester.pumpAndSettle();

        // التحقق من ظهور خيارات الممالك المصرح له بها فقط
        expect(find.byKey(const Key('kingdom_option_700')), findsOneWidget);
        expect(find.byKey(const Key('kingdom_option_800')), findsOneWidget);

        // اختيار مملكة 800
        await tester.tap(find.byKey(const Key('kingdom_option_800')));
        await tester.pumpAndSettle();

        // التحقق من تحديث الزر ليصبح #800 وبشارة المنسق
        expect(kingdomService.activeKingdomNumber, 800);
        expect(find.text('#800'), findsOneWidget);
        expect(find.text('المنسق'), findsOneWidget);
      },
    );
  });
}
