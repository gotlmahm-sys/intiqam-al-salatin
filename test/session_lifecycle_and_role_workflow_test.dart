import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_admin_panel.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/core/services/account_manager_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/widgets/app_logout_dialog.dart';
import 'package:intiqam_flutter/core/widgets/workflow_back_button.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/main.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/screens/resource_boxes_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('جلسات المصادقة، التنقل، وفصل واجهات الأدوار', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SessionLifecycleService.resetForTesting();
      SupabaseAuthService.resetForTesting();
      AccountManagerService.resetForTesting();
      ActiveKingdomService.resetForTesting();
    });

    tearDown(() {
      SessionLifecycleService.instance.cancelTimer();
    });

    Widget wrapWithDirectionality(Widget child) {
      return MaterialApp(
        locale: const Locale('ar', 'SA'),
        builder: (context, c) =>
            Directionality(textDirection: TextDirection.rtl, child: c!),
        home: child,
      );
    }

    testWidgets(
      '1. فصل الأدوار: Owner يوجه حصراً إلى OwnerDashboardScreen ولا يرى واجهة اللاعب',
      (tester) async {
        const ownerSession = UserSessionState(
          userId: 'usr_owner_main',
          email: 'abdallahadid2001@icloud.com',
          displayName: 'مالك النظام',
          accountStatus: AccountStatus.active,
          rawRoles: ['owner'],
          primaryRole: AppRole.owner,
          isOwner: true,
        );

        await SupabaseAuthService.instance.setSessionForTesting(ownerSession);
        await AccountManagerService.instance.saveAccount(ownerSession);

        await tester.pumpWidget(const IntiqamApp());
        await tester.pumpAndSettle();

        // التحقق من ظهور لوحة المالك فقط وغياب واجهة اللاعب
        expect(find.byType(OwnerDashboardScreen), findsOneWidget);
        expect(find.byType(MainNavigationShell), findsNothing);
        expect(find.text('لوحة مالك النظام (Owner Dashboard)'), findsOneWidget);
        expect(find.text('بيانات اللاعب'), findsNothing);
        expect(find.byKey(const Key('owner_logout_btn')), findsOneWidget);
      },
    );

    testWidgets(
      '2. فصل الأدوار: Player يوجه إلى MainNavigationShell ولا يدخل لوحة المالك',
      (tester) async {
        const playerSession = UserSessionState(
          userId: 'usr_player_99',
          email: 'player@kingdom.com',
          displayName: 'فارس المملكة',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );

        await SupabaseAuthService.instance.setSessionForTesting(playerSession);
        await AccountManagerService.instance.saveAccount(playerSession);

        await tester.pumpWidget(const IntiqamApp());
        await tester.pumpAndSettle();

        // التحقق من ظهور واجهة اللاعب وغياب لوحة المالك
        expect(find.byType(MainNavigationShell), findsOneWidget);
        expect(find.byType(OwnerDashboardScreen), findsNothing);
        expect(find.text('بيانات اللاعب'), findsWidgets);
        expect(find.text('حاسبات التطوير'), findsWidgets);
      },
    );

    testWidgets(
      '3. فصل الأدوار: Coordinator يوجه إلى CoordinatorArmyScreen ومتابعة الجيوش',
      (tester) async {
        const coordSession = UserSessionState(
          userId: 'usr_coord_55',
          email: 'coord@kingdom.com',
          displayName: 'منسق الحرب',
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          primaryRole: AppRole.coordinator,
          isOwner: false,
        );

        await SupabaseAuthService.instance.setSessionForTesting(coordSession);
        await AccountManagerService.instance.saveAccount(coordSession);

        await tester.pumpWidget(const IntiqamApp());
        await tester.pumpAndSettle();

        expect(find.byType(CoordinatorArmyScreen), findsOneWidget);
        expect(find.byType(MainNavigationShell), findsNothing);
        expect(find.byKey(const Key('coordinator_logout_btn')), findsOneWidget);
        expect(
          find.byKey(const Key('coordinator_open_wars_btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '4. فصل الأدوار: Assistant Coordinator يوجه إلى AssistantWarMatrixScreen',
      (tester) async {
        const assistantSession = UserSessionState(
          userId: 'usr_asst_12',
          email: 'assistant@kingdom.com',
          displayName: 'مساعد المنسق',
          accountStatus: AccountStatus.active,
          rawRoles: ['assistant_coordinator'],
          primaryRole: AppRole.assistantCoordinator,
          isOwner: false,
        );

        await SupabaseAuthService.instance.setSessionForTesting(
          assistantSession,
        );
        await AccountManagerService.instance.saveAccount(assistantSession);

        await tester.pumpWidget(const IntiqamApp());
        await tester.pumpAndSettle();

        expect(find.byType(AssistantWarMatrixScreen), findsOneWidget);
        expect(find.byType(MainNavigationShell), findsNothing);
        expect(find.byKey(const Key('assistant_logout_btn')), findsOneWidget);
      },
    );

    testWidgets(
      '5. حماية الصلاحيات: منع اللاعب من فتح لوحة المالك وظهور شاشة الوصول المحجوب',
      (tester) async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'usr_normal_player',
            email: 'player@kingdom.com',
            primaryRole: AppRole.player,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
          ),
        );

        await tester.pumpWidget(
          wrapWithDirectionality(
            OwnerDashboardScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        // تظهر شاشة الوصول المحجوب
        expect(
          find.byKey(const Key('owner_access_denied_scaffold')),
          findsOneWidget,
        );
        expect(find.textContaining('الوصول محجوب'), findsOneWidget);
      },
    );

    testWidgets(
      '6. دورة تسجيل الخروج: إنهاء الجلسة عبر حوار التأكيد والعودة الفورية لـ SupabaseAuthScreen مع الحفاظ على الحسابات المحفوظة',
      (tester) async {
        const session1 = UserSessionState(
          userId: 'usr_active_to_logout',
          email: 'user1@test.com',
          displayName: 'مستخدم 1',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );
        const session2 = UserSessionState(
          userId: 'usr_saved_remain',
          email: 'user2@test.com',
          displayName: 'مستخدم 2',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );

        await AccountManagerService.instance.saveAccount(session1);
        await AccountManagerService.instance.saveAccount(session2);
        await SupabaseAuthService.instance.setSessionForTesting(session1);

        await tester.pumpWidget(const IntiqamApp());
        await tester.pumpAndSettle();

        // فتح تبويب الإعدادات حيث يوجد زر تسجيل الخروج
        await tester.tap(find.text('الإعدادات').first);
        await tester.pumpAndSettle();

        // الضغط على زر تسجيل الخروج
        final logoutBtn = find.byType(AppLogoutButton);
        expect(logoutBtn, findsWidgets);
        await tester.tap(logoutBtn.first);
        await tester.pumpAndSettle();

        // التحقق من ظهور حوار التأكيد
        expect(find.text('تأكيد تسجيل الخروج'), findsOneWidget);

        // تأكيد الخروج
        await tester.tap(find.byKey(const Key('confirm_logout_action_btn')));
        await tester.pumpAndSettle();

        // التحقق من العودة لشاشة تسجيل الدخول
        expect(find.byType(SupabaseAuthScreen), findsOneWidget);
        expect(find.byType(MainNavigationShell), findsNothing);

        // التحقق من أن الحسابات المحفوظة لم تُحذف
        final saved = AccountManagerService.instance.savedAccounts;
        expect(saved.length, 2);
      },
    );

    testWidgets(
      '7. التنقل: حماية المدخلات غير المحفوظة في ResourceBoxesScreen عبر WorkflowPopScope',
      (tester) async {
        await tester.pumpWidget(
          wrapWithDirectionality(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('open_boxes_btn'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ResourceBoxesScreen(),
                        ),
                      );
                    },
                    child: const Text('فتح الصناديق'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open_boxes_btn')));
        await tester.pumpAndSettle();

        // تعديل أحد الصناديق لتصبح هناك بيانات غير محفوظة
        final input = find.byKey(const Key('box_wheat_1000'));
        expect(input, findsOneWidget);
        await tester.enterText(input, '15');
        await tester.pumpAndSettle();

        // الضغط على زر الرجوع في الشريط العلوي
        final backBtn = find.byType(WorkflowBackButton);
        expect(backBtn, findsOneWidget);
        await tester.tap(backBtn);
        await tester.pumpAndSettle();

        // يجب أن يظهر حوار التنبيه لبيانات غير محفوظة
        expect(find.text('تنبيه: مدخلات غير محفوظة'), findsOneWidget);

        // الضغط على "البقاء في الصفحة"
        await tester.tap(find.byKey(const Key('stay_on_page_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(ResourceBoxesScreen), findsOneWidget);
      },
    );

    testWidgets(
      '8. التنقل: زر الرجوع يظهر ويعود للصفحة السابقة عند دفع شاشة فرعية',
      (tester) async {
        await tester.pumpWidget(
          wrapWithDirectionality(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('open_admin_panel'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CoordinatorAdminPanel(
                            onToggleTheme: () {},
                            isDarkMode: true,
                          ),
                        ),
                      );
                    },
                    child: const Text('فتح اللوحة'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // فتح الشاشة الفرعية
        await tester.tap(find.byKey(const Key('open_admin_panel')));
        await tester.pumpAndSettle();

        expect(find.byType(CoordinatorAdminPanel), findsOneWidget);

        // العثور على زر الرجوع
        final backBtn = find.byType(BackButton);
        expect(backBtn, findsOneWidget);

        // الضغط عليه للرجوع
        await tester.tap(backBtn);
        await tester.pumpAndSettle();

        // العودة للشاشة السابقة
        expect(find.byType(CoordinatorAdminPanel), findsNothing);
        expect(find.byKey(const Key('open_admin_panel')), findsOneWidget);
      },
    );
  });
}
