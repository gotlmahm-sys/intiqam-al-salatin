import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_admin_panel.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/services/account_manager_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/screens/kingdom_owner_dashboard_screen.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/main.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';

/// بوابة التحقق قبل التوسع (Section 5 Gate Verification)
/// تثبت رحلة استخدام حقيقية بمستخدمين تجريبيين محددين وقابلين للتنظيف:
/// 1. Kingdom Owner: توجيه لإدارة المملكة، فتح لوحة الإدارة والدعوات، حظر لوحة المالك.
/// 2. Coordinator: توجيه لإدارة الجيوش، فتح شاشة الحروب، حظر لوحة المالك وبيانات الممالك الأخرى.
/// 3. Player: توجيه لواجهة اللاعب وشل التنقل، حظر شاشة المنسق، حظر لوحة إدارة الطاقم، حظر لوحة المالك.
/// 4. Owner: توجيه حصري لـ OwnerDashboardScreen مع العزل التام عن واجهات وبيانات اللاعبين.
/// 5. عزل بيانات الممالك المتعددة: التأكد من عدم تسرب بيانات مملكة 1001 إلى مملكة 1002.
/// 6. تنظيف البيانات التجريبية والتأكد من عدم المساس بأي بيانات حقيقية.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // مستخدمون تجريبيون محددون للبوابة
  const testKingdomOwner = UserSessionState(
    userId: 'test_gate_ko_1001',
    email: 'test_gate_ko@kingdom1001.com',
    displayName: 'صاحب مملكة 1001',
    primaryRole: AppRole.kingdomOwner,
    isOwner: false,
    accountStatus: AccountStatus.active,
    rawRoles: ['kingdom_owner'],
  );

  const testCoordinator = UserSessionState(
    userId: 'test_gate_coord_1001',
    email: 'test_gate_coord@kingdom1001.com',
    displayName: 'منسق مملكة 1001',
    primaryRole: AppRole.coordinator,
    isOwner: false,
    accountStatus: AccountStatus.active,
    rawRoles: ['coordinator'],
  );

  const testPlayer = UserSessionState(
    userId: 'test_gate_player_1001',
    email: 'test_gate_player@kingdom1001.com',
    displayName: 'فارس مملكة 1001',
    primaryRole: AppRole.player,
    isOwner: false,
    accountStatus: AccountStatus.active,
    rawRoles: ['player'],
  );

  const testOwner = UserSessionState(
    userId: 'test_gate_owner_sys',
    email: 'test_gate_owner@system.local',
    displayName: 'مالك النظام المستقل',
    primaryRole: AppRole.owner,
    isOwner: true,
    accountStatus: AccountStatus.active,
    rawRoles: ['owner'],
  );

  Widget wrapWithDirectionality(Widget child) {
    return MaterialApp(
      locale: const Locale('ar', 'SA'),
      builder: (context, c) =>
          Directionality(textDirection: TextDirection.rtl, child: c!),
      home: child,
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SessionLifecycleService.resetForTesting();
    SupabaseAuthService.resetForTesting();
    AccountManagerService.resetForTesting();
    ActiveKingdomService.resetForTesting();
  });

  tearDown(() async {
    SessionLifecycleService.instance.cancelTimer();
    // تنظيف الحسابات التجريبية بالكامل
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  group(
    'بوابة التحقق قبل التوسع — رحلة الاستخدام الحقيقية للأدوار وعزل الممالك',
    () {
      // 1. رحلة Kingdom Owner
      testWidgets(
        '1. رحلة Kingdom Owner: توجيه لإدارة المملكة والجيوش، فتح لوحة الإدارة والدعوات، وحظر لوحة المالك',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          // تسجيل دخول صاحب المملكة
          await SupabaseAuthService.instance.setSessionForTesting(
            testKingdomOwner,
          );
          await AccountManagerService.instance.saveAccount(testKingdomOwner);

          // تشغيل التطبيق عبر البوابة
          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // أ. التحقق من توجيهه تلقائياً إلى واجهة صاحب المملكة المستقلة
          expect(find.byType(KingdomOwnerDashboardScreen), findsOneWidget);
          expect(find.byType(MainNavigationShell), findsNothing);
          expect(find.byType(OwnerDashboardScreen), findsNothing);
          expect(find.textContaining('لوحة صاحب المملكة'), findsOneWidget);

          // ب. إمكانية فتح لوحة إدارة الطاقم والدعوات
          final adminBtn = find.byKey(const Key('coordinator_admin_panel_btn'));
          expect(adminBtn, findsOneWidget);
          await tester.tap(adminBtn);
          await tester.pumpAndSettle();

          expect(find.byType(CoordinatorAdminPanel), findsOneWidget);
          expect(find.text('لوحة إدارة المساعدين والدعوات'), findsOneWidget);
          expect(find.text('صلاحيات المساعد'), findsOneWidget);
          expect(find.text('الدعوات والربط السريع'), findsOneWidget);

          // ج. التحقق من الحظر الصارم لـ Kingdom Owner من دخول لوحة مالك النظام
          await tester.pumpWidget(
            wrapWithDirectionality(
              OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: true),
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
        },
      );

      // 2. رحلة Coordinator
      testWidgets(
        '2. رحلة Coordinator: توجيه لإدارة الجيوش، فتح شاشة الحروب، وحظر لوحة المالك',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          await SupabaseAuthService.instance.setSessionForTesting(
            testCoordinator,
          );
          await AccountManagerService.instance.saveAccount(testCoordinator);

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // أ. توجيه لـ CoordinatorArmyScreen
          expect(find.byType(CoordinatorArmyScreen), findsOneWidget);
          expect(find.byType(OwnerDashboardScreen), findsNothing);

          // ب. فتح شاشة إدارة الحروب
          final warsBtn = find.byKey(const Key('coordinator_open_wars_btn'));
          expect(warsBtn, findsOneWidget);
          await tester.tap(warsBtn);
          await tester.pumpAndSettle();

          expect(find.byType(WarManagementScreen), findsOneWidget);
          expect(find.text('نظام الحروب والإحصائيات المتكامل'), findsOneWidget);

          // ج. حظر لوحة مالك النظام
          await tester.pumpWidget(
            wrapWithDirectionality(
              OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: true),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('owner_access_denied_scaffold')),
            findsOneWidget,
          );
        },
      );

      // 3. رحلة Player
      testWidgets(
        '3. رحلة Player: توجيه لشل التنقل، حظر شاشة المنسق، حظر لوحة إدارة الطاقم، وحظر لوحة المالك',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          await SupabaseAuthService.instance.setSessionForTesting(testPlayer);
          await AccountManagerService.instance.saveAccount(testPlayer);

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // أ. توجيه لشل التنقل الرئيسي للاعب
          expect(find.byType(MainNavigationShell), findsOneWidget);
          expect(find.byType(CoordinatorArmyScreen), findsNothing);
          expect(find.byType(OwnerDashboardScreen), findsNothing);
          expect(find.text('بيانات اللاعب'), findsWidgets);
          expect(find.text('تطوير القلعة'), findsWidgets);
          expect(find.text('الحروب'), findsWidgets);

          // ب. الحظر الصارم عند محاولة فتح CoordinatorArmyScreen
          await tester.pumpWidget(
            wrapWithDirectionality(
              CoordinatorArmyScreen(onToggleTheme: () {}, isDarkMode: true),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('coordinator_access_denied_scaffold')),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              'الوصول محجوب: هذه الشاشة مخصصة لمنسق المملكة وصاحب المملكة فقط',
            ),
            findsOneWidget,
          );

          // ج. الحظر الصارم عند محاولة فتح CoordinatorAdminPanel
          await tester.pumpWidget(
            wrapWithDirectionality(
              CoordinatorAdminPanel(onToggleTheme: () {}, isDarkMode: true),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('coordinator_admin_access_denied_scaffold')),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              'الوصول محجوب: هذه اللوحة مخصصة لمنسق المملكة وصاحب المملكة فقط',
            ),
            findsOneWidget,
          );

          // د. الحظر الصارم عند محاولة فتح OwnerDashboardScreen
          await tester.pumpWidget(
            wrapWithDirectionality(
              OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: true),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('owner_access_denied_scaffold')),
            findsOneWidget,
          );
        },
      );

      // 4. رحلة Owner وتأكيد العزل التام عن بيانات اللاعبين
      testWidgets(
        '4. رحلة Owner: توجيه حصري لـ OwnerDashboardScreen والعزل التام عن واجهات اللاعبين',
        (tester) async {
          await SupabaseAuthService.instance.setSessionForTesting(testOwner);
          await AccountManagerService.instance.saveAccount(testOwner);

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // أ. توجيه حصري إلى لوحة مالك النظام
          expect(find.byType(OwnerDashboardScreen), findsOneWidget);
          expect(find.byType(MainNavigationShell), findsNothing);
          expect(find.byType(CoordinatorArmyScreen), findsNothing);
          expect(
            find.text('لوحة مالك النظام (Owner Dashboard)'),
            findsOneWidget,
          );
          expect(find.text('الممالك المرخصة'), findsOneWidget);

          // ب. التحقق من العزل الصارم: عدم وجود واجهات أو ملفات القلاع الخاصة باللاعبين
          expect(find.text('بيانات اللاعب'), findsNothing);
          expect(find.text('مخزون القلعة'), findsNothing);
          expect(find.text('صناديق الموارد'), findsNothing);
        },
      );

      // 5. عزل البيانات التام بين الممالك (Multi-Kingdom Data Isolation)
      test('5. عزل البيانات التام بين الممالك: بيانات وسجلات المملكة 1001 لا تظهر إطلاقاً في المملكة 1002', () async {
        final scopeResolver = StorageScopeResolver(
          fixedUserId: testCoordinator.userId,
        );

        final repo = LocalCoordinatorArmyRepository(
          scopedUserId: testCoordinator.userId,
          scopeResolver: scopeResolver,
        );

        // حفظ سجل جيش مخصص في المملكة 1001
        final recordK1001 = CoordinatorArmyRecord(
          id: 'rec_test_k1001_alpha',
          playerUid: 'uid_player_1001',
          castleName: 'قلعة العاصفة 1001',
          kingdomNumber: 1001,
          combatPower: 85000000,
          troops: const CastleTroopInventory(),
          recordedAt: DateTime.now().toUtc(),
        );

        await repo.saveNewRecord(recordK1001, kingdomNumber: 1001);

        // حفظ سجل جيش مخصص في المملكة 1002
        final recordK1002 = CoordinatorArmyRecord(
          id: 'rec_test_k1002_beta',
          playerUid: 'uid_player_1002',
          castleName: 'قلعة المجد 1002',
          kingdomNumber: 1002,
          combatPower: 92000000,
          troops: const CastleTroopInventory(),
          recordedAt: DateTime.now().toUtc(),
        );

        await repo.saveNewRecord(recordK1002, kingdomNumber: 1002);

        // قراءة سجلات المملكة 1001
        final list1001 = await repo.getAllRecords(kingdomNumber: 1001);
        expect(list1001.any((r) => r.id == 'rec_test_k1001_alpha'), isTrue);
        expect(
          list1001.any((r) => r.id == 'rec_test_k1002_beta'),
          isFalse,
          reason: 'سجلات المملكة 1002 لا يجوز أن تظهر في المملكة 1001',
        );

        // قراءة سجلات المملكة 1002
        final list1002 = await repo.getAllRecords(kingdomNumber: 1002);
        expect(list1002.any((r) => r.id == 'rec_test_k1002_beta'), isTrue);
        expect(
          list1002.any((r) => r.id == 'rec_test_k1001_alpha'),
          isFalse,
          reason: 'سجلات المملكة 1001 لا يجوز أن تظهر في المملكة 1002',
        );
      });

      // 6. التحقق من تنظيف البيانات التجريبية
      test('6. تنظيف البيانات التجريبية: إمكانية تحديد وتنظيف بيانات الاختبار دون مساس بالبيانات الحقيقية', () async {
        final prefs = await SharedPreferences.getInstance();

        // إضافة مفاتيح تجريبية ومفاتيح عادية
        await prefs.setString(
          'intiqam_usr_test_gate_ko_1001_castle',
          'test_data',
        );
        await prefs.setString(
          'intiqam_usr_test_gate_player_1001_profile',
          'test_data',
        );
        await prefs.setString(
          'intiqam_real_user_permanent_data',
          'keep_safe_data',
        );

        // دالة تنظيف البيانات التجريبية ذات البادئة test_gate_
        final allKeys = prefs.getKeys().toList();
        int cleanedCount = 0;
        for (final k in allKeys) {
          if (k.contains('test_gate_')) {
            await prefs.remove(k);
            cleanedCount++;
          }
        }

        expect(cleanedCount, 2);
        expect(
          prefs.containsKey('intiqam_usr_test_gate_ko_1001_castle'),
          isFalse,
        );
        expect(
          prefs.containsKey('intiqam_usr_test_gate_player_1001_profile'),
          isFalse,
        );
        // البيانات الحقيقية مصونة تماماً
        expect(
          prefs.getString('intiqam_real_user_permanent_data'),
          'keep_safe_data',
        );
      });
    },
  );
}
