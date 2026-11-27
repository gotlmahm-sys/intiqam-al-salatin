import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/services/kingdom_approval_service.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/widgets/platform_top_header.dart';
import 'package:intiqam_flutter/kingdom/screens/kingdom_owner_dashboard_screen.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SessionLifecycleService.instance.cancelTimer();
  });

  Widget buildTestableWidget(Widget child, {Size size = const Size(390, 844)}) {
    return MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQueryData(size: size),
          child: child,
        ),
      ),
    );
  }

  group('المرحلة الثانية: تجربة الأدوار ومسارات الاستخدام المعتمدة', () {
    // -------------------------------------------------------------
    // 1. تجربة Owner (مالك المنصة)
    // -------------------------------------------------------------
    testWidgets('1. Owner: لوحة قيادة مالك النظام مع عزل المالك وحظر واجهات اللاعب', (tester) async {
      await tester.pumpWidget(
        buildTestableWidget(
          OwnerDashboardScreen(
            key: const Key('owner_authorized_test'),
            onToggleTheme: () {},
            isDarkMode: true,
            overrideRole: AppRole.owner,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. التحقق من وجود PlatformTopHeader مع عزل محدد الممالك
      expect(find.byType(PlatformTopHeader), findsOneWidget);
      expect(find.byKey(const Key('owner_logout_btn')), findsOneWidget);
      expect(find.textContaining('لوحة مالك النظام'), findsWidgets);

      // 2. التحقق من وجود قاعدة عزل المالك الصارم
      expect(find.textContaining('قاعدة عزل المالك'), findsOneWidget);

      // 3. التحقق من التبويبات الخمسة
      expect(find.textContaining('الممالك والتراخيص'), findsOneWidget);
      expect(find.textContaining('الاعتمادات المعلقة'), findsOneWidget);
      expect(find.textContaining('سجل التدقيق'), findsOneWidget);
      expect(find.byKey(const Key('owner_evolution_tables_tab')), findsOneWidget);
      expect(find.byKey(const Key('owner_knowledge_library_tab')), findsOneWidget);

      // 4. التأكد من حظر وصول غير المصرح (اللاعب العادي) للوحة المالك
      await tester.pumpWidget(
        buildTestableWidget(
          OwnerDashboardScreen(
            key: const Key('owner_denied_scaffold_test'),
            onToggleTheme: () {},
            isDarkMode: true,
            overrideRole: AppRole.player,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner_access_denied_scaffold')), findsOneWidget);
      expect(find.textContaining('هذه اللوحة مخصصة لمالك النظام فقط'), findsOneWidget);
    });

    // -------------------------------------------------------------
    // 2. تجربة Kingdom Owner (صاحب المملكة)
    // -------------------------------------------------------------
    testWidgets('2. Kingdom Owner: إدارة المملكة حصراً، طلبات الانضمام، الحروب والمنسقين', (tester) async {
      final approvalService = KingdomApprovalService.instance;
      await approvalService.init();

      // تسجيل طلب انضمام تجريبي للمملكة 1205
      await approvalService.submitJoinRequest(
        userId: 'applicant_p1',
        userEmail: 'applicant1@test.com',
        displayName: 'فارس المملكة 1',
        kingdomNumber: 1205,
        notes: 'مستعد للمشاركة بالحروب',
      );

      await tester.pumpWidget(
        buildTestableWidget(
          KingdomOwnerDashboardScreen(
            onToggleTheme: () {},
            isDarkMode: false,
            overrideKingdomNumber: 1205,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. التحقق من العنوان وسياق مملكته حصراً
      expect(find.textContaining('مملكة 1205'), findsWidgets);
      expect(find.byType(PlatformTopHeader), findsOneWidget);
      expect(find.byKey(const Key('kingdom_owner_logout_btn')), findsOneWidget);

      // 2. التحقق من زر الانتقال لحروب المملكة وإدارة الطاقم
      expect(find.byKey(const Key('kingdom_owner_wars_btn')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_admin_panel_btn')), findsOneWidget);

      // 3. التحقق من التبويبات الأربعة
      expect(find.text('المنسقون والمساعدون'), findsOneWidget);
      final joinTab = find.byKey(const Key('kingdom_owner_join_requests_tab'));
      expect(joinTab, findsOneWidget);

      // 4. فتح تبويب طلبات الانضمام واعتماد اللاعب
      await tester.tap(joinTab);
      await tester.pumpAndSettle();

      expect(find.textContaining('فارس المملكة 1'), findsOneWidget);
      final approveBtn = find.text('اعتماد الحساب كلاعب');
      expect(approveBtn, findsOneWidget);
      await tester.tap(approveBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('تم اعتماد انضمام'), findsOneWidget);
    });

    // -------------------------------------------------------------
    // 3. تجربة Coordinator (المنسق)
    // -------------------------------------------------------------
    testWidgets('3. Coordinator: لوحة المهام اليومية، متابعة الجيوش المشتركة، والروابط السريعة', (tester) async {
      await tester.pumpWidget(
        buildTestableWidget(
          CoordinatorArmyScreen(
            key: const Key('coord_authorized_test'),
            onToggleTheme: () {},
            isDarkMode: true,
            overrideRole: AppRole.coordinator,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. التحقق من PlatformTopHeader مع شارة المزامنة ومحدد الممالك
      expect(find.byType(PlatformTopHeader), findsOneWidget);
      expect(find.byKey(const Key('coordinator_logout_btn')), findsOneWidget);
      expect(find.textContaining('متابعة جيوش المملكة'), findsWidgets);

      // 2. التحقق من لوحة الاختصارات والمهام اليومية السريعة
      expect(find.textContaining('المهام والاختصارات اليومية للمنسق'), findsOneWidget);
      expect(find.byKey(const Key('coordinator_workflow_wars_btn')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_workflow_requests_btn')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_workflow_admin_btn')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_workflow_calc_btn')), findsOneWidget);

      // 3. التحقق من إحصائيات جيش المملكة والفلاتر
      expect(find.textContaining('إحصائيات جيش المملكة الإجمالية'), findsOneWidget);
      expect(find.textContaining('بيانات المشتركين (محمية)'), findsOneWidget);

      // 4. حظر اللاعب العادي من شاشة المنسق
      await tester.pumpWidget(
        buildTestableWidget(
          CoordinatorArmyScreen(
            key: const Key('coord_denied_test'),
            onToggleTheme: () {},
            isDarkMode: true,
            overrideRole: AppRole.player,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('coordinator_access_denied_scaffold')), findsOneWidget);
      expect(find.textContaining('هذه الشاشة مخصصة لمنسق المملكة'), findsOneWidget);
    });

    // -------------------------------------------------------------
    // 4. تجربة Assistant Coordinator (مساعد المنسق)
    // -------------------------------------------------------------
    testWidgets('4. Assistant Coordinator: مصفوفة الحرب مع تقييد الصلاحيات وحظر إنشاء وتجميد الحروب', (tester) async {
      final grantedPerms = [
        GrantedAssistantPermission(
          permission: AssistantPermission.editWarMatrix,
          isGranted: true,
          grantedAt: DateTime.now(),
        ),
        GrantedAssistantPermission(
          permission: AssistantPermission.reviewAndApprove,
          isGranted: false, // غير ممنوحة
          grantedAt: DateTime.now(),
        ),
      ];

      await tester.pumpWidget(
        buildTestableWidget(
          AssistantWarMatrixScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            overrideRole: AppRole.assistantCoordinator,
            overrideGrantedPermissions: grantedPerms,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. التحقق من PlatformTopHeader وزر الحاسبات المساعد
      expect(find.byType(PlatformTopHeader), findsOneWidget);
      expect(find.byKey(const Key('assistant_logout_btn')), findsOneWidget);
      expect(find.byKey(const Key('assistant_open_calculators_btn')), findsOneWidget);

      // 2. التحقق من حظر إنشاء الحروب (أزرار الإنشاء والتجميد غير موجودة للمساعد)
      expect(find.byKey(const Key('create_war_button')), findsNothing);
      expect(find.byKey(const Key('freeze_war_button')), findsNothing);

      // 3. التحقق من التبويبات الثلاثة لمصفوفة الحرب
      expect(find.textContaining('مصفوفة المشاركين'), findsWidgets);
      expect(find.textContaining('تدقيق الإدخالات'), findsOneWidget);
      expect(find.textContaining('الخصوم والمسيرات'), findsOneWidget);
    });

    // -------------------------------------------------------------
    // 5. تجربة Player (اللاعب) وتكامل الواجهة المتجاوبة
    // -------------------------------------------------------------
    testWidgets('5. Player: التنقل الأساسي الكامل، ملف القلعة، الحاسبات، والاستجابة على الهاتف والكمبيوتر', (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'phase2_test_player_uid',
          email: 'player@intiqam.com',
          displayName: 'البطل الصنديد',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      // تجربة على الهاتف (Mobile: 390x844)
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildTestableWidget(
          MainNavigationShell(
            onToggleTheme: () {},
            isDarkMode: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من التنقل السفلي للهاتف بـ 5 وجهات
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('الرئيسية'), findsWidgets);
      expect(find.text('الحروب'), findsWidgets);
      expect(find.text('تطوير القلعة'), findsWidgets);
      expect(find.text('بيانات اللاعب'), findsWidgets);
      expect(find.text('الإعدادات'), findsWidgets);

      // تجربة على الكمبيوتر (Desktop: 1200x900)
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        buildTestableWidget(
          MainNavigationShell(
            onToggleTheme: () {},
            isDarkMode: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من NavigationRail للكمبيوتر دون أي خطأ في البناء
      expect(find.byType(NavigationRail), findsOneWidget);
    });
  });
}
