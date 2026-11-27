import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/network_connectivity_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(home: child, theme: ThemeData.light());
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  tearDown(() async {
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
        expect(find.text('لوحة مالك النظام (Owner Dashboard)'), findsOneWidget);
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

    // 5. اللاعب لا يستطيع إنشاء حرب عبر استدعاء العملية أو المستودع مباشرة
    test('5. Player cannot create war via direct repository operation call (throws UnauthorizedOperationException)', () async {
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
      );

      // أ) استدعاء صريح بدور اللاعب يجب أن يرمي استثناء UnauthorizedOperationException
      expect(
        () => repo.saveWar(war, callerRole: AppRole.player),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // ب) استدعاء صريح بدور المساعد يجب أن يرمي استثناء أيضاً (الحروب للمنسق فقط)
      expect(
        () => repo.saveWar(war, callerRole: AppRole.assistantCoordinator),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // ج) استدعاء بدور المنسق ينجح دون استثناء
      await expectLater(
        repo.saveWar(war, callerRole: AppRole.coordinator),
        completes,
      );

      final retrieved = await repo.getWarById('unauthorized-war-01');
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
  });
}
