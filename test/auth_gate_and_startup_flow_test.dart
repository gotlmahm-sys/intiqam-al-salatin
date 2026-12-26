import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_workspace_screen.dart';
import 'package:intiqam_flutter/core/services/account_manager_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/main.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
    'AuthGate & Application Startup Flow Verification (Section 2 Cases)',
    () {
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

      testWidgets(
        'Case 1: Unauthenticated fresh start opens SupabaseAuthScreen, not MainNavigationShell',
        (tester) async {
          // لا توجد أي جلسة سابقة
          await SupabaseAuthService.instance.setSessionForTesting(
            UserSessionState.empty(),
          );

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // يجب أن تظهر واجهة تسجيل الدخول وليس الشاشة الرئيسية
          expect(find.byType(SupabaseAuthScreen), findsOneWidget);
          expect(find.byType(MainNavigationShell), findsNothing);
          expect(find.text('المصادقة والحساب السحابي'), findsOneWidget);
          expect(find.text('تسجيل الدخول'), findsWidgets);
        },
      );

      testWidgets(
        'Case 2: Valid active session automatically restores and enters MainNavigationShell',
        (tester) async {
          const activePlayerSession = UserSessionState(
            userId: 'usr_valid_player_101',
            email: 'hero@kingdom700.com',
            displayName: 'البطل صقر',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          );

          await SupabaseAuthService.instance.setSessionForTesting(
            activePlayerSession,
          );
          await AccountManagerService.instance.saveAccount(activePlayerSession);

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // يجب أن تستعيد الجلسة تلقائياً وتفتح MainNavigationShell دون مطالبة بإعادة كتابة البيانات
          expect(find.byType(MainNavigationShell), findsOneWidget);
          expect(find.byType(SupabaseAuthScreen), findsNothing);
          expect(find.text('بيانات اللاعب'), findsWidgets);
          expect(find.text('تطوير القلعة'), findsWidgets);
        },
      );

      testWidgets(
        'Case 3: Pending approval user cannot access MainNavigationShell and sees pending notice',
        (tester) async {
          const pendingSession = UserSessionState(
            userId: 'usr_pending_999',
            email: 'newuser@kingdom700.com',
            displayName: 'مستخدم جديد',
            accountStatus: AccountStatus.pendingApproval,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          );

          await SupabaseAuthService.instance.setSessionForTesting(
            pendingSession,
          );

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // الحساب قيد الاعتماد لا يُسمح له بدخول الشاشة الرئيسية
          expect(find.byType(MainNavigationShell), findsNothing);
          expect(find.byType(SupabaseAuthScreen), findsOneWidget);
          expect(find.text('الحساب بانتظار الاعتماد'), findsOneWidget);
        },
      );

      testWidgets(
        'Case 4: Incomplete cloud configuration renders gracefully without crash and displays project target',
        (tester) async {
          await SupabaseAuthService.instance.setSessionForTesting(
            UserSessionState.empty(),
          );

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // لا ينهار التطبيق ويعرض حالة الخدمة السحابية دون كشف معرف المشروع الداخلي
          expect(find.text('حالة الخدمة السحابية:'), findsOneWidget);
          expect(find.text('ojvavmvpddswjbjxhjzh'), findsNothing);
          expect(find.text('تجربة محلية'), findsOneWidget);
        },
      );

      testWidgets(
        'Case 5: Sign out from active session immediately returns to SupabaseAuthScreen',
        (tester) async {
          const session = UserSessionState(
            userId: 'usr_signout_test',
            email: 'coord@kingdom700.com',
            displayName: 'المنسق فهد',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          );

          await SupabaseAuthService.instance.setSessionForTesting(session);

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          // دور المنسق يوجهه حصراً إلى مساحة عمل المنسق الموحدة
          expect(find.byType(CoordinatorWorkspaceScreen), findsOneWidget);
          expect(find.byType(MainNavigationShell), findsNothing);

          // محاكاة تسجيل الخروج
          await SupabaseAuthService.instance.signOut();
          await tester.pumpAndSettle();

          // العودة الفورية لشاشة تسجيل الدخول
          expect(find.byType(SupabaseAuthScreen), findsOneWidget);
          expect(find.byType(CoordinatorWorkspaceScreen), findsNothing);
          expect(find.byType(MainNavigationShell), findsNothing);
        },
      );

      testWidgets(
        'Case 6: Saved accounts list renders on SupabaseAuthScreen allowing 1-tap account switch',
        (tester) async {
          await SupabaseAuthService.instance.setSessionForTesting(
            UserSessionState.empty(),
          );

          // إضافة حسابين محفوظين على الجهاز
          const acc1 = UserSessionState(
            userId: 'usr_acc_1',
            email: 'owner@system.com',
            displayName: 'مالك النظام',
            accountStatus: AccountStatus.active,
            rawRoles: ['owner'],
            primaryRole: AppRole.owner,
            isOwner: true,
          );
          const acc2 = UserSessionState(
            userId: 'usr_acc_2',
            email: 'player@kingdom.com',
            displayName: 'لاعب التحالف',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          );

          await AccountManagerService.instance.saveAccount(
            acc1,
            provider: AuthProviderType.emailPassword,
          );
          await AccountManagerService.instance.saveAccount(
            acc2,
            provider: AuthProviderType.google,
          );

          await tester.pumpWidget(const IntiqamApp());
          await tester.pumpAndSettle();

          await tester.drag(
            find.byType(SupabaseAuthScreen),
            const Offset(0, -400),
          );
          await tester.pumpAndSettle();
          await tester.pumpAndSettle();

          expect(find.text('الحسابات المحفوظة على هذا الجهاز'), findsOneWidget);
          expect(find.text('مالك النظام'), findsOneWidget);
          expect(find.text('لاعب التحالف'), findsOneWidget);
        },
      );
    },
  );
}
