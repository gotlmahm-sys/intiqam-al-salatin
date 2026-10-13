import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/rbac/services/audit_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'owner-test-user-id',
        email: 'owner@system.com',
        primaryRole: AppRole.owner,
        isOwner: true,
        accountStatus: AccountStatus.active,
        rawRoles: [],
      ),
    );
  });

  tearDown(() async {
    await SupabaseAuthService.instance.setSessionForTesting(UserSessionState.empty());
  });

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
      home: child,
      theme: ThemeData.light(),
    );
  }

  group('OwnerDashboardScreen Tests (REQ-48)', () {
    testWidgets(
      '1. OwnerDashboardScreen renders with Owner Isolation banner, KPIs and tabs',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. تحقق من العنوان والشارة
        expect(find.text('لوحة مالك النظام (Owner Dashboard)'), findsOneWidget);

        // 2. تحقق من شريط عزل المالك الصارم (Owner Isolation)
        expect(
          find.textContaining('قاعدة عزل المالك (AI_RULES.md: §3)'),
          findsOneWidget,
        );
        expect(
          find.textContaining('يُحظر على المالك التدخل في قلاع وبيانات اللاعبين'),
          findsOneWidget,
        );

        // 3. تحقق من مؤشرات الأداء (KPIs)
        expect(find.text('الممالك المرخصة'), findsOneWidget);
        expect(find.text('طلبات التفعيل'), findsOneWidget);
        expect(find.text('عمليات التدقيق'), findsOneWidget);

        // 4. تحقق من التبويبات الثلاثة
        expect(find.textContaining('الممالك والتراخيص'), findsOneWidget);
        expect(find.textContaining('الاعتمادات المعلقة'), findsOneWidget);
        expect(find.textContaining('سجل التدقيق'), findsOneWidget);

        // 5. تحقق من عرض الممالك الافتراضية
        expect(find.text('مملكة المجد الأولى'), findsOneWidget);
        expect(find.text('#1001'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Owner Isolation: Private player castle inventory and tactical inputs are absent',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التأكد من الغياب التام لمكونات قلعة ومخزون اللاعب
        expect(find.text('الموارد المتاحة مباشرة'), findsNothing);
        expect(find.text('صناديق الموارد'), findsNothing);
        expect(find.text('تسريعات العلاج'), findsNothing);
        expect(find.text('حاسبة ساعات التدريب'), findsNothing);
        expect(find.text('فيالق الجيش'), findsNothing);
        expect(find.byKey(const Key('save_player_profile_btn')), findsNothing);
      },
    );

    testWidgets(
      '3. Issues new Kingdom License and records audit log entry',
      (tester) async {
        final auditRepo = LocalAuditRepository();

        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              auditRepository: auditRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // النقر على زر إصدار ترخيص جديد
        final addBtn = find.byKey(const Key('add_kingdom_license_button'));
        expect(addBtn, findsOneWidget);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        // إدخال بيانات المملكة الجديدة
        await tester.enterText(
          find.byKey(const Key('kingdom_number_input')),
          '777',
        );
        await tester.enterText(
          find.byKey(const Key('kingdom_name_input')),
          'مملكة الصقور',
        );
        await tester.enterText(
          find.byKey(const Key('kingdom_limit_input')),
          '200',
        );

        // تأكيد الإصدار
        await tester.tap(find.byKey(const Key('confirm_create_kingdom_button')));
        await tester.pumpAndSettle();

        // التحقق من ظهور المملكة الجديدة في القائمة
        expect(find.text('مملكة الصقور'), findsOneWidget);
        expect(find.text('#777'), findsOneWidget);
        expect(find.textContaining('سقف الأعضاء: 200'), findsOneWidget);

        // التحقق من تسجيل العملية في سجل التدقيق
        final logs = await auditRepo.getAuditLogs();
        expect(
          logs.any((l) =>
              l.actionType == 'create_kingdom_license' &&
              l.details.contains('777')),
          isTrue,
        );
      },
    );

    testWidgets(
      '4. Approves pending account, assigns role, and records audit trail',
      (tester) async {
        final authService = SupabaseAuthService();
        final auditRepo = LocalAuditRepository();

        // إضافة مستخدم معلق
        authService.addLocalPendingUser(
          PendingApprovalUser(
            id: 'pending-usr-99',
            email: 'commander@example.com',
            displayName: 'القائد صقر',
            inGameUid: 'UID-9988',
            createdAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          buildTestableWidget(
            OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              authService: authService,
              auditRepository: auditRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // الانتقال لتبويب الاعتمادات المعلقة
        await tester.tap(find.textContaining('الاعتمادات المعلقة'));
        await tester.pumpAndSettle();

        // التحقق من ظهور المستخدم المعلق
        expect(find.text('القائد صقر'), findsOneWidget);
        expect(find.textContaining('commander@example.com'), findsOneWidget);

        // الضغط على زر الاعتماد والتفعيل
        final approveBtn = find.byKey(const Key('approve_user_pending-usr-99'));
        expect(approveBtn, findsOneWidget);
        await tester.tap(approveBtn);
        await tester.pumpAndSettle();

        // التحقق من إشعار النجاح
        expect(find.textContaining('تم تفعيل حساب'), findsOneWidget);

        // التحقق من الانتقال لحالة لا توجد حسابات معلقة
        expect(
          find.text('لا توجد حسابات معلقة بانتظار الاعتماد'),
          findsOneWidget,
        );

        // التحقق من تدوين الاعتماد في سجل التدقيق
        final logs = await auditRepo.getAuditLogs();
        expect(
          logs.any((l) =>
              l.actionType == 'approve_user_by_owner' &&
              l.details.contains('commander@example.com')),
          isTrue,
        );
      },
    );

    testWidgets(
      '5. HomeScreen routes directly to OwnerDashboardScreen via dedicated card',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            HomeScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final ownerCard = find.byKey(const Key('open_owner_dashboard_btn'));
        expect(ownerCard, findsOneWidget);
        await tester.tap(ownerCard);
        await tester.pumpAndSettle();

        expect(find.byType(OwnerDashboardScreen), findsOneWidget);
        expect(find.text('لوحة مالك النظام (Owner Dashboard)'), findsOneWidget);
      },
    );
  });
}
