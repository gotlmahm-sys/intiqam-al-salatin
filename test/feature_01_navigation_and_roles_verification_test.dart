import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/widgets/auth_gate.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrapWithRtl(Widget child) {
    return Directionality(textDirection: TextDirection.rtl, child: child);
  }

  group('Feature 01: Universal Navigation, Role Shells, and Back Navigation UX', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SessionLifecycleService.instance.cancelTimer();
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'test_player_uid_feat1',
          email: 'player@example.com',
          displayName: 'لاعب تجريبي',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );
    });

    tearDown(() {
      SessionLifecycleService.instance.cancelTimer();
    });

    testWidgets(
      '1. MainNavigationShell renders 5 approved tabs and starts at HomeScreen (Index 2 in Center)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(
              MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور التسميات الخمس المعتمدة
        expect(find.text('الرئيسية'), findsWidgets);
        expect(find.text('الحروب'), findsWidgets);
        expect(find.text('بيانات اللاعب'), findsWidgets);
        expect(find.text('تطوير القلعة'), findsWidgets);
        expect(find.text('الإعدادات'), findsWidgets);

        // التحقق من بدء الواجهة على قسم الرئيسية والبحث (Index 0)
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(
          find.byKey(const Key('home_quick_search_input')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('home_notifications_btn')), findsOneWidget);

        // التحقق من ظهور بطاقات القفز السريع الأربعة
        expect(find.byKey(const Key('home_war_jump_card')), findsOneWidget);
        expect(find.byKey(const Key('home_profile_jump_card')), findsOneWidget);
        expect(
          find.byKey(const Key('home_calculators_jump_card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('home_settings_jump_card')),
          findsOneWidget,
        );
      },
    );

    testWidgets('2. Quick jump cards on HomeScreen switch to correct tabs', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: wrapWithRtl(
            MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // الضغط على بطاقة الحرب في الرئيسية -> التبديل لقسم الحرب
      await tester.tap(find.byKey(const Key('home_war_jump_card')));
      await tester.pumpAndSettle();
      expect(find.byType(WarManagementScreen), findsOneWidget);

      // الرجوع إلى الرئيسية
      await tester.tap(find.text('الرئيسية').first);
      await tester.pumpAndSettle();

      // الضغط على بطاقة بيانات اللاعب -> التبديل لبيانات اللاعب
      await tester.tap(find.byKey(const Key('home_profile_jump_card')));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProfileScreen), findsOneWidget);

      // الرجوع إلى الرئيسية
      await tester.tap(find.text('الرئيسية').first);
      await tester.pumpAndSettle();

      // الضغط على بطاقة حاسبات التطوير -> التبديل لقسم الحاسبات
      await tester.tap(find.byKey(const Key('home_calculators_jump_card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('training_calculator_card')), findsOneWidget);

      // الرجوع إلى الرئيسية
      await tester.tap(find.text('الرئيسية').first);
      await tester.pumpAndSettle();

      // الضغط على بطاقة الإعدادات -> التبديل لقسم الإعدادات
      await tester.tap(find.byKey(const Key('home_settings_jump_card')));
      await tester.pumpAndSettle();
      expect(find.text('الإعدادات والمنظومة'), findsOneWidget);
    });

    testWidgets(
      '3. PopScope tab history back navigation navigates sequentially before exiting',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(
              MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // نبدأ في الرئيسية (0)
        expect(find.byType(HomeScreen), findsOneWidget);

        // ننتقل إلى الحرب (1)
        await tester.tap(find.text('الحروب').first);
        await tester.pumpAndSettle();

        // ننتقل إلى حاسبات التطوير (3)
        await tester.tap(find.text('تطوير القلعة').first);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('training_calculator_card')),
          findsOneWidget,
        );

        // محاكاة زر الرجوع (Back event): يجب أن يعود إلى الحرب (1)
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        // التحقق من الرجوع للحرب
        expect(find.byType(WarManagementScreen), findsOneWidget);

        // محاكاة زر الرجوع مرة أخرى: يجب أن يعود إلى الرئيسية (0)
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);

        // محاكاة زر الرجوع في الرئيسية: يظهر حوار تأكيد الخروج بدلاً من الخروج الفوري
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('الخروج من المنصة'), findsOneWidget);
        expect(find.text('هل ترغب في إغلاق المنصة والخروج؟'), findsOneWidget);

        // الضغط على إلغاء يبقى في التطبيق
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      '4. Settings Tab contains session info, active kingdom, toggles, AES backup, and RBAC',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const activeSession = UserSessionState(
          userId: 'usr_verified_coordinator',
          email: 'coord@kingdom.com',
          displayName: 'منسق المملكة',
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          primaryRole: AppRole.coordinator,
          isOwner: false,
        );
        await SupabaseAuthService.instance.setSessionForTesting(activeSession);

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(
              MainNavigationShell(
                onToggleTheme: () {},
                isDarkMode: true,
                initialIndex: 4, // البدء في قسم الإعدادات مباشرة
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور عنوان الإعدادات
        expect(find.text('الإعدادات والمنظومة'), findsOneWidget);

        // التحقق من بطاقة الجلسة
        expect(find.text('coord@kingdom.com'), findsOneWidget);
        expect(find.text('الدور: coordinator'), findsOneWidget);
        expect(find.text('نشط'), findsOneWidget);

        // التحقق من محدد المملكة الفعالة
        expect(find.text('المملكة الفعالة الحالية:'), findsOneWidget);

        // التحقق من زري تبديل الحساب وإدارة الحسابات
        expect(
          find.byKey(const Key('settings_account_switcher_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('settings_auth_management_btn')),
          findsOneWidget,
        );

        // التحقق من مفتاح استعادة آخر قسم
        expect(
          find.byKey(const Key('settings_restore_on_login_switch')),
          findsOneWidget,
        );

        // التحقق من بطاقتي النسخ الاحتياطي و RBAC
        expect(
          find.byKey(const Key('settings_backup_restore_tile')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('settings_rbac_tile')), findsOneWidget);

        // التحقق من ظهور روابط الإدارة المناسبة لدور المنسق
        expect(
          find.byKey(const Key('settings_portal_coordinator_army_tile')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('settings_portal_coordinator_panel_tile')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('settings_portal_assistant_matrix_tile')),
          findsOneWidget,
        );
        // المنسق لا يملك صلاحية لوحة المالك
        expect(
          find.byKey(const Key('settings_portal_owner_tile')),
          findsNothing,
        );
      },
    );

    testWidgets(
      '5. Coordinator Army Screen has calculator button and PopScope protection',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(
              CoordinatorArmyScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور زر فتح حاسبة التدريب والتطوير في شريط المنسق
        expect(
          find.byKey(const Key('coordinator_open_calculators_btn')),
          findsOneWidget,
        );

        // عند الضغط على زر الحاسبة تفتح حاسبة التدريب
        await tester.tap(
          find.byKey(const Key('coordinator_open_calculators_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('cycle_seconds_input')), findsOneWidget);

        // الرجوع من الحاسبة لشاشة المنسق
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('متابعة جيوش المملكة (المنسق)'), findsOneWidget);

        // عند محاكاة الرجوع من شاشة المنسق الجذرية -> حوار تأكيد الخروج
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('الخروج من المنصة'), findsOneWidget);
      },
    );

    testWidgets(
      '6. Owner Dashboard Screen has PopScope protection and strict isolation',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(
              OwnerDashboardScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.owner,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور لوحة المالك
        expect(find.text('لوحة مالك النظام (Owner Dashboard)'), findsOneWidget);
        expect(find.text('الممالك المرخصة'), findsOneWidget);

        // التحقق من العزل الصارم: لا توجد واجهات قلاع لاعبين
        expect(find.text('بيانات اللاعب'), findsNothing);
        expect(find.text('مخزون القلعة'), findsNothing);

        // محاكاة زر الرجوع في الجذر -> تأكيد الخروج
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('الخروج من المنصة'), findsOneWidget);
      },
    );

    testWidgets('7. Assistant War Matrix Screen has PopScope protection', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: wrapWithRtl(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              overrideRole: AppRole.assistantCoordinator,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من ظهور لوحة مصفوفة الحرب للمساعد
      expect(find.text('لوحة مصفوفة الحرب للمساعد'), findsOneWidget);

      // محاكاة زر الرجوع في الجذر -> تأكيد الخروج
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('الخروج من المنصة'), findsOneWidget);
    });

    testWidgets(
      '8. AuthGate role routing directs each role to its designated shell',
      (tester) async {
        // 1. Player Session -> MainNavigationShell
        const playerSession = UserSessionState(
          userId: 'p_user_1',
          email: 'p@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );
        await SupabaseAuthService.instance.setSessionForTesting(playerSession);

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(AuthGate(onToggleTheme: () {}, isDarkMode: true)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MainNavigationShell), findsOneWidget);

        // 2. Coordinator Session -> CoordinatorArmyScreen
        const coordSession = UserSessionState(
          userId: 'c_user_1',
          email: 'c@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          primaryRole: AppRole.coordinator,
          isOwner: false,
        );
        await SupabaseAuthService.instance.setSessionForTesting(coordSession);

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(AuthGate(onToggleTheme: () {}, isDarkMode: true)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CoordinatorArmyScreen), findsOneWidget);

        // 3. Owner Session -> OwnerDashboardScreen
        const ownerSession = UserSessionState(
          userId: 'o_user_1',
          email: 'o@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['owner'],
          primaryRole: AppRole.owner,
          isOwner: true,
        );
        await SupabaseAuthService.instance.setSessionForTesting(ownerSession);

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(AuthGate(onToggleTheme: () {}, isDarkMode: true)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(OwnerDashboardScreen), findsOneWidget);

        // 4. Assistant Coordinator Session -> AssistantWarMatrixScreen
        const asstSession = UserSessionState(
          userId: 'a_user_1',
          email: 'a@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['assistant_coordinator'],
          primaryRole: AppRole.assistantCoordinator,
          isOwner: false,
        );
        await SupabaseAuthService.instance.setSessionForTesting(asstSession);

        await tester.pumpWidget(
          MaterialApp(
            home: wrapWithRtl(AuthGate(onToggleTheme: () {}, isDarkMode: true)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AssistantWarMatrixScreen), findsOneWidget);
      },
    );
  });
}
