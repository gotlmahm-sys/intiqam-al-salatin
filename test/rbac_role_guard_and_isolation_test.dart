import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/network_connectivity_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(home: child, theme: ThemeData.light());
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ActiveKingdomService.resetForTesting();
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  tearDown(() async {
    ActiveKingdomService.resetForTesting();
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  group('RBAC Role Guard & Data Isolation Tests', () {
    // 1. المستخدم غير المسجل لا يرى محتوى لوحة المالك
    testWidgets(
      '1. Unauthenticated user cannot see OwnerDashboardScreen content and sees access denied screen',
      (tester) async {
        await SupabaseAuthService.instance.setSessionForTesting(
          UserSessionState.empty(),
        );

        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('owner_access_denied_scaffold')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'الوصول محجوب: هذه اللوحة مخصصة لمالك النظام فقط',
          ),
          findsOneWidget,
        );
        expect(find.text('الممالك المرخصة'), findsNothing);
        expect(find.text('مملكة المجد الأولى'), findsNothing);
      },
    );

    // 2. اللاعب لا يستطيع الوصول إلى لوحة المالك حتى عند محاولة فتحها مباشرة
    testWidgets(
      '2. Player cannot access OwnerDashboardScreen even when invoked directly or via overrideRole',
      (tester) async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'player-123',
            email: 'player@example.com',
            primaryRole: AppRole.player,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: [],
          ),
        );

        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.player,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('owner_access_denied_scaffold')),
          findsOneWidget,
        );
        expect(find.textContaining('الوصول محجوب'), findsOneWidget);
        expect(find.text('الممالك والمرخصة'), findsNothing);
      },
    );

    // 3. المالك المصرح له يستطيع الوصول إلى لوحته
    testWidgets(
      '3. Authorized owner can access OwnerDashboardScreen and loads protected data',
      (tester) async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'owner-admin-1',
            email: 'owner@system.com',
            primaryRole: AppRole.owner,
            isOwner: true,
            accountStatus: AccountStatus.active,
            rawRoles: [],
          ),
        );

        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('owner_access_denied_scaffold')),
          findsNothing,
        );
        expect(find.text('لوحة المالك'), findsOneWidget);
        expect(find.text('الممالك المرخصة'), findsOneWidget);
        expect(find.text('مملكة المجد الأولى'), findsOneWidget);
      },
    );

    // 4. المساعد لا يستطيع تنفيذ عملية مخصصة للمنسق دون صلاحية صريحة
    test('4. Assistant cannot execute coordinator operation and requires explicit permission for assistant tasks', () {
      // أ) إنشاء وتجميد الحروب محصور بالمنسق وصاحب المملكة ويُحظر على المساعد
      expect(
        RBACAuthorityManager.canCreateWar(AppRole.assistantCoordinator),
        isFalse,
      );
      expect(
        RBACAuthorityManager.canFreezeWar(AppRole.assistantCoordinator),
        isFalse,
      );

      // ب) فحص تفويض المهام: المساعد دون الصلاحية الصريحة لا يستطيع إدارة المشاركين
      expect(
        RBACAuthorityManager.canManageParticipants(
          role: AppRole.assistantCoordinator,
          assistantPermissions: const {},
        ),
        isFalse,
      );

      // ج) منح الصلاحية صراحة يسمح للمساعد بتنفيذ المهمة المفوضة فقط
      expect(
        RBACAuthorityManager.canManageParticipants(
          role: AppRole.assistantCoordinator,
          assistantPermissions: const {AssistantPermission.editWarMatrix},
        ),
        isTrue,
      );
    });

    // 5. اللاعب والمساعد لا يستطيعان إنشاء حرب، والمنسق المعتمد فقط ينجح
    test('5. Player and assistant cannot create war via repository (authoritative session + kingdom)', () async {
      final repo = LocalWarRepository();
      final war = WarEntity(
        id: 'unauthorized-war-01',
        title: 'محاولة اختراق إنشاء حرب من لاعب',
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 999,
        startTime: DateTime.now(),
        durationHours: 2,
        updateCount: 2,
        kingdomNumber: 1205,
      );

      // أ) جلسة لاعب معتمد يجب أن تُرفض
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'player-rbac-01',
          email: 'player@kingdom1205.com',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
        ),
      );
      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        1205,
        role: AppRole.player,
      );
      await expectLater(
        repo.saveWar(war, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // ب) جلسة مساعد منسق يجب أن تُرفض أيضاً (إنشاء الحروب للمنسق وصاحب المملكة فقط)
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'assistant-rbac-01',
          email: 'assistant@kingdom1205.com',
          primaryRole: AppRole.assistantCoordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['assistant_coordinator'],
        ),
      );
      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        1205,
        role: AppRole.assistantCoordinator,
      );
      await expectLater(
        repo.saveWar(war, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // ج) جلسة منسق معتمد في المملكة المستهدفة تنجح دون استثناء
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'coord-rbac-01',
          email: 'coord@kingdom1205.com',
          primaryRole: AppRole.coordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
        ),
      );
      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        1205,
        role: AppRole.coordinator,
      );
      await expectLater(repo.saveWar(war, kingdomNumber: 1205), completes);

      final retrieved = await repo.getWarById(
        'unauthorized-war-01',
        kingdomNumber: 1205,
      );
      expect(retrieved, isNotNull);
      expect(retrieved!.id, equals('unauthorized-war-01'));
    });

    // 6. تسجيل الخروج أو تبديل الحساب يمنع تسرب بيانات الحساب السابق أو مزامنته
    test('6. Sign out or account switch prevents data leakage and clears pending sync tasks', () async {
      final monitor = SimpleNetworkConnectivityMonitor(initialConnected: false);
      final syncService = CloudDataSyncService(connectivityMonitor: monitor);

      // أ) تسجيل دخول مستخدم أول وإضافة مهمة معلقة
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'user-alpha',
          email: 'alpha@example.com',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );

      syncService.enqueuePendingTask(
        PendingSyncTask(
          id: 'task-alpha-1',
          type: PendingSyncType.playerProfile,
          userId: 'user-alpha',
          createdAtUtc: DateTime.now().toUtc(),
        ),
      );
      expect(syncService.pendingTasks.length, equals(1));

      // ب) تسجيل الخروج (Sign Out)
      await SupabaseAuthService.instance.signOut();

      // التحقق من تفريغ طابور المهام لمنع تسريبها
      expect(syncService.pendingTasks.isEmpty, isTrue);

      // ج) محاولة استدعاء المزامنة بعد تسجيل الخروج ترجع null وترفض التنفيذ
      final result = await syncService.triggerAutoSyncOnReconnect();
      expect(result, isNull);

      syncService.dispose();
      monitor.dispose();
    });

    // 7. حالات غياب الدور أو فشل تحميل الجلسة لا تؤدي إلى إظهار واجهة محمية افتراضيًا
    testWidgets(
      '7. Unknown account status or role absence safely defaults to access denied (Fail-safe)',
      (tester) async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'unknown-usr',
            email: 'unknown@example.com',
            primaryRole: AppRole.player,
            isOwner: false,
            accountStatus: AccountStatus.unknown,
            rawRoles: [],
          ),
        );

        // أ) لوحة المالك ترفض العرض فورياً
        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('owner_access_denied_scaffold')),
          findsOneWidget,
        );

        // ب) لوحة المساعد ترفض العرض للاعب فورياً
        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(onToggleTheme: () {}, isDarkMode: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('assistant_access_denied_scaffold')),
          findsOneWidget,
        );
      },
    );

    // 8. إخفاء الأزرار في الواجهة الرئيسية (HomeScreen) لغير المخولين
    testWidgets(
      '8. HomeScreen hides Owner and Assistant navigation cards for unauthenticated or unauthorized users',
      (tester) async {
        // حالة زائر / غير مسجل
        await SupabaseAuthService.instance.setSessionForTesting(
          UserSessionState.empty(),
        );

        await tester.pumpWidget(
          buildTestableWidget(
            HomeScreen(onToggleTheme: () {}, isDarkMode: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('open_owner_dashboard_btn')), findsNothing);
        expect(
          find.byKey(const Key('open_assistant_matrix_btn')),
          findsNothing,
        );

        // تسجيل دخول مالك -> يظهر زر المالك فقط
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'owner-test',
            email: 'owner@system.com',
            primaryRole: AppRole.owner,
            isOwner: true,
            accountStatus: AccountStatus.active,
            rawRoles: [],
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('open_owner_dashboard_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('open_assistant_matrix_btn')),
          findsNothing,
        );

        // تسجيل دخول مساعد -> يظهر زر المساعد فقط
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'assistant-test',
            email: 'assistant@system.com',
            primaryRole: AppRole.assistantCoordinator,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: [],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('open_owner_dashboard_btn')), findsNothing);
        expect(
          find.byKey(const Key('open_assistant_matrix_btn')),
          findsOneWidget,
        );
      },
    );

    // 8. Default Deny: رفض حفظ الحرب عند غياب الجلسة المصادق عليها
    test('8. Default Deny: saveWar rejects unauthenticated call', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        UserSessionState.empty(),
      );
      final localRepo = LocalWarRepository();
      final offlineRepo = OfflineFirstWarRepository();
      addTearDown(offlineRepo.dispose);

      final war = WarEntity(
        id: 'default-deny-war-01',
        title: 'محاولة حفظ بدون هوية أو دور',
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 555,
        startTime: DateTime.now(),
        durationHours: 2,
        updateCount: 2,
        kingdomNumber: 1205,
      );

      await expectLater(
        localRepo.saveWar(war),
        throwsA(isA<UnauthorizedOperationException>()),
      );
      await expectLater(
        offlineRepo.saveWar(war),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    // 9. حماية سجلات جيش المملكة: منع غير المصادق واللاعب والمالك من التعديل المباشر عبر CoordinatorArmyRepository
    test('9. CoordinatorArmyRepository.saveNewRecord blocks unauthenticated, player, and owner roles', () async {
      final armyRepo = LocalCoordinatorArmyRepository();
      final record = CoordinatorArmyRecord(
        id: 'rec_unauth_01',
        playerUid: 'UID_100',
        castleName: 'قلعة',
        kingdomNumber: 1205,
        allianceTag: 'TAG',
        combatPower: 1000000,
        troops: const CastleTroopInventory(),
        recordedAt: DateTime.now().toUtc(),
      );

      await SupabaseAuthService.instance.setSessionForTesting(
        UserSessionState.empty(),
      );
      await expectLater(
        armyRepo.saveNewRecord(record, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'player-army-guard',
          email: 'player@kingdom1205.com',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
        ),
      );
      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        1205,
        role: AppRole.player,
      );
      await expectLater(
        armyRepo.saveNewRecord(record, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'owner-army-guard',
          email: 'owner@intiqam.app',
          primaryRole: AppRole.owner,
          isOwner: true,
          accountStatus: AccountStatus.active,
          rawRoles: ['owner'],
        ),
      );
      ActiveKingdomService.resetForTesting();
      await expectLater(
        armyRepo.saveNewRecord(record, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'coord-army-guard',
          email: 'coord@kingdom1205.com',
          primaryRole: AppRole.coordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
        ),
      );
      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        1205,
        role: AppRole.coordinator,
      );
      await expectLater(
        armyRepo.saveNewRecord(record, kingdomNumber: 1205),
        completes,
      );
    });

    // 10. مالك النظام (Owner) لا يستطيع إنشاء حرب (Default Deny + Owner Isolation)
    test('10. System Owner cannot create war via LocalWarRepository or OfflineFirstWarRepository', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'owner-rbac-01',
          email: 'owner@intiqam.app',
          primaryRole: AppRole.owner,
          isOwner: true,
          accountStatus: AccountStatus.active,
          rawRoles: ['owner'],
        ),
      );

      final localRepo = LocalWarRepository();
      final offlineRepo = OfflineFirstWarRepository();
      addTearDown(offlineRepo.dispose);

      final war = WarEntity(
        id: 'owner-denied-war-01',
        title: 'محاولة مالك النظام إنشاء حرب',
        warType: WarType.speedupsOnly,
        status: WarStatus.active,
        opponentKingdomNumber: 777,
        startTime: DateTime.now(),
        durationHours: 2,
        updateCount: 2,
        kingdomNumber: 1205,
      );

      await expectLater(
        localRepo.saveWar(war, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );
      await expectLater(
        offlineRepo.saveWar(war, kingdomNumber: 1205),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    // 11. منسق المملكة أ لا يستطيع إنشاء حرب في المملكة ب (عزل عضوية الممالك)
    test(
      '11. Coordinator of Kingdom 101 cannot save war in Kingdom 202',
      () async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'coord-k101',
            email: 'coord101@intiqam.app',
            primaryRole: AppRole.coordinator,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
          ),
        );
        await ActiveKingdomService.instance.setActiveKingdomForTesting(
          101,
          role: AppRole.coordinator,
        );

        final offlineRepo = OfflineFirstWarRepository();
        addTearDown(offlineRepo.dispose);

        final foreignWar = WarEntity(
          id: 'cross-kingdom-war-01',
          title: 'حرب مملكة أخرى',
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 999,
          startTime: DateTime.now(),
          durationHours: 2,
          updateCount: 2,
          kingdomNumber: 202,
        );

        await expectLater(
          offlineRepo.saveWar(foreignWar, kingdomNumber: 202),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      },
    );

    // 12. عزل cacheRemoteWar: منع الاستدعاء غير المصرح به لتخزين الحروب السحابية
    test(
      '12. LocalWarRepository.cacheRemoteWar rejects untrusted syncAuthority',
      () async {
        final localRepo = LocalWarRepository();
        final war = WarEntity(
          id: 'bypass-cache-war-01',
          title: 'محاولة تجاوز عبر cacheRemoteWar',
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 888,
          startTime: DateTime.now(),
          durationHours: 2,
          updateCount: 2,
          kingdomNumber: 1205,
        );

        await expectLater(
          localRepo.cacheRemoteWar(
            war,
            syncAuthority: Object(),
            kingdomNumber: 1205,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      },
    );

    // 13. DEC-2: UnifiedFeatureService يمنع الكتابة عبر لاعب آخر أو مملكة أخرى ويسمح بمشاركة اللاعب لنفسه
    test('13. UnifiedFeatureService enforces self-ownership and active kingdom membership', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'player-self-01',
          email: 'player01@kingdom1205.com',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
        ),
      );
      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        1205,
        role: AppRole.player,
      );

      final svc = UnifiedFeatureService.instance..clearForTesting();

      // نجاح إدخال اللاعب لنفسه في مملكته النشطة
      final ok = await svc.upsertFeatureValue(
        actorUserId: 'player-self-01',
        actorName: 'قلعة اللاعب الأول',
        actorRole: AppRole.player,
        actorKingdomNumber: 1205,
        ownerUserId: 'player-self-01',
        ownerName: 'قلعة اللاعب الأول',
        ownerKingdomNumber: 1205,
        featureKey: 'player_troops',
        rawInputValue: 2500000,
      );
      expect(ok.canonicalValue, 2500000);

      // رفض تعديل سجل باسم مستخدم آخر دون صلاحية
      await expectLater(
        () => svc.upsertFeatureValue(
          actorUserId: 'other-player-99',
          actorName: 'دخيل',
          actorRole: AppRole.player,
          actorKingdomNumber: 1205,
          ownerUserId: 'player-self-01',
          ownerName: 'قلعة اللاعب الأول',
          ownerKingdomNumber: 1205,
          featureKey: 'player_troops',
          rawInputValue: 1,
        ),
        throwsException,
      );

      // رفض الوصول عبر مملكة أخرى
      final crossKingdom = svc.resolveAccess(
        viewerUserId: 'coord-9999',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: 9999,
        ownerUserId: 'player-self-01',
        ownerKingdomNumber: 1205,
        featureKey: 'player_troops',
      );
      expect(crossKingdom.canView, isFalse);
    });
  });
}
