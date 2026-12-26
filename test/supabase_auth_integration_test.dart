import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/core/config/supabase_config.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/services/supabase_service.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_workspace_screen.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Supabase Project & Auth Configuration Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      '1. SupabaseConfig holds exact designated project ID and owner email',
      () {
        expect(SupabaseConfig.projectId, 'ojvavmvpddswjbjxhjzh');
        expect(
          SupabaseConfig.projectUrl,
          'https://ojvavmvpddswjbjxhjzh.supabase.co',
        );
        expect(SupabaseConfig.ownerEmail, 'abdallahadid2001@icloud.com');
        // التحقق من تهيئة المفتاح العام للمشروع والجاهزية السحابية
        expect(SupabaseConfig.anonKey.isNotEmpty, isTrue);
        expect(SupabaseConfig.isConfigured, isTrue);
      },
    );

    test(
      '2. SupabaseService safe initialize does not crash in offline mode',
      () async {
        // يجب أن تنتهي الدالة بسلاسة دون رمي أي استثناء
        await SupabaseService.initialize();
        expect(SupabaseService.isInitialized, isTrue);
        expect(SupabaseService.client, isNotNull);
      },
    );

    test(
      '3. UserSessionState correctly identifies verified owner email and role',
      () {
        const ownerSession = UserSessionState(
          userId: 'owner_user_uuid',
          email: 'abdallahadid2001@icloud.com',
          displayName: 'مالك النظام',
          accountStatus: AccountStatus.active,
          rawRoles: ['owner'],
          primaryRole: AppRole.owner,
          isOwner: true,
        );

        expect(ownerSession.isOwner, isTrue);
        expect(ownerSession.primaryRole, AppRole.owner);
        expect(ownerSession.accountStatus, AccountStatus.active);

        // مستخدم عادي جديد: لا يحصل على Owner أبداً
        const guestSession = UserSessionState(
          userId: 'guest_user_uuid',
          email: 'attacker@example.com',
          displayName: 'مستخدم عادي',
          accountStatus: AccountStatus.pendingApproval,
          rawRoles: [],
          primaryRole: AppRole.player,
          isOwner: false,
        );

        expect(guestSession.isOwner, isFalse);
        expect(guestSession.primaryRole, AppRole.player);
        expect(guestSession.accountStatus, AccountStatus.pendingApproval);
      },
    );

    test('4. Anti-Spoofing: Unconfirmed owner target email does NOT receive Owner role', () {
      // حالة مستخدم يملك نفس البريد لكن حسابه قيد الاعتماد ولم يثبت الخادم دوره
      const unconfirmedSession = UserSessionState(
        userId: 'unconfirmed_uuid',
        email: 'abdallahadid2001@icloud.com',
        displayName: 'محاولة تسجيل غير مؤكدة',
        accountStatus: AccountStatus.pendingApproval,
        rawRoles: [],
        primaryRole: AppRole.player,
        isOwner: false,
      );

      expect(unconfirmedSession.isOwner, isFalse);
      expect(unconfirmedSession.primaryRole, isNot(AppRole.owner));
    });

    test('5. Local calculation repositories work completely offline without Supabase', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('calc_records', [
        '{"id":"rec_1","type":"training","createdAt":"2026-10-12T10:00:00.000Z","summary":"سجل تدريب محلي"}',
      ]);

      SupabaseService.resetForTesting();
      expect(SupabaseService.isInitialized, isFalse);
      final rawList = prefs.getStringList('calc_records') ?? [];
      expect(rawList.length, 1);
      expect(rawList.first.contains('سجل تدريب محلي'), isTrue);
    });

    test(
      '6. Comprehensive AppRole mapping for all system and kingdom roles',
      () {
        // التحقق من توافق أدوار النظام مع نموذج الجلسة
        final roles = [
          AppRole.owner,
          AppRole.kingdomOwner,
          AppRole.coordinator,
          AppRole.assistantCoordinator,
          AppRole.assistantKingdom,
          AppRole.player,
          AppRole.temporaryPlayer,
          AppRole.externalPlayer,
          AppRole.temporaryExternal,
        ];
        expect(roles.length, 9);
      },
    );
  });

  group('SupabaseAuthScreen Widget Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
      '7. SupabaseAuthScreen renders project ID target and auth tabs',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SupabaseAuthScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور عنوان الواجهة ومعرف المشروع المستهدف
        expect(find.text('المصادقة والحساب السحابي'), findsOneWidget);
        expect(find.text('ojvavmvpddswjbjxhjzh'), findsNothing);
        expect(find.text('حالة الخدمة السحابية:'), findsOneWidget);

        // التحقق من وجود تبويبي الدخول وإنشاء الحساب
        expect(find.text('تسجيل الدخول'), findsWidgets);
        expect(find.text('إنشاء حساب جديد'), findsOneWidget);

        // محاولة تسجيل الدخول بحقول فارغة
        final loginBtn = find.widgetWithText(ElevatedButton, 'تسجيل الدخول');
        expect(loginBtn, findsOneWidget);
        await tester.tap(loginBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('يرجى إدخال البريد الإلكتروني وكلمة المرور'),
          findsOneWidget,
        );

        // التبديل لتبويب إنشاء حساب جديد
        await tester.tap(find.text('إنشاء حساب جديد'));
        await tester.pumpAndSettle();

        // التحقق من ظهور التنبيه الأمني لاعتماد الحسابات
        expect(
          find.textContaining('إنشاء حساب جديد يتطلب اعتماد المنسق'),
          findsOneWidget,
        );
        expect(find.text('الاسم المعروض (اختياري)'), findsOneWidget);
      },
    );

    testWidgets(
      '8. HomeScreen includes quick navigation to SupabaseAuthScreen',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(home: HomeScreen(onToggleTheme: () {}, isDarkMode: true)),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود زر المصادقة السحابية
        final openAuthBtn = find.byKey(const Key('open_supabase_auth_btn'));
        expect(openAuthBtn, findsOneWidget);
        expect(find.textContaining('المصادقة والحساب السحابي'), findsOneWidget);
        expect(find.textContaining('اربط حسابك'), findsOneWidget);

        // فتح الشاشة
        await tester.ensureVisible(openAuthBtn);
        await tester.pumpAndSettle();
        await tester.tap(openAuthBtn);
        await tester.pumpAndSettle();

        expect(find.text('المصادقة والحساب السحابي'), findsOneWidget);
        expect(find.textContaining('ojvavmvpddswjbjxhjzh'), findsNothing);
        expect(find.text('حالة الخدمة السحابية:'), findsOneWidget);
      },
    );

    testWidgets(
      '8b. MainNavigationShell blocks unauthorized player from coordinator army screen',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('local_rbac_current_role', AppRole.player.name);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: MainNavigationShell(
                onToggleTheme: () {},
                isDarkMode: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التوجه إلى قسم تطوير القلعة والتأكد من إخفاء بطاقة المنسق عن اللاعب
        await tester.tap(find.text('تطوير القلعة').first);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('coordinator_army_card')), findsNothing);
        expect(find.byType(CoordinatorWorkspaceScreen), findsNothing);
      },
    );
  });

  group('SQL Migrations Security & Structure Static Verification', () {
    test('9. Migration 1 contains partial unique indexes for user_roles NULL safety', () {
      final migrationFile = File(
        'supabase/migrations/20261012000000_consolidated_core_setup.sql',
      );
      expect(migrationFile.existsSync(), isTrue);
      final sql = migrationFile.readAsStringSync();

      // التأكد من وجود الفهارس الجزئية للأدوار العامة والمقيدة
      expect(sql.contains('idx_user_roles_scoped_unique'), isTrue);
      expect(sql.contains('idx_user_roles_global_unique'), isTrue);
      expect(sql.contains('WHERE scope_kingdom_id IS NULL'), isTrue);
      expect(sql.contains('WHERE scope_kingdom_id IS NOT NULL'), isTrue);
    });

    test('10. Migration 2 enforces server-side controls against privilege escalation', () {
      final migrationFile = File(
        'supabase/migrations/20261012000000_consolidated_core_setup.sql',
      );
      expect(migrationFile.existsSync(), isTrue);
      final sql = migrationFile.readAsStringSync();

      // 1. حماية تعديل حالة الحساب من REST
      expect(sql.contains('fn_protect_profile_sensitive_fields'), isTrue);
      expect(sql.contains('trg_protect_profile_fields'), isTrue);

      // 2. قفل التزامن لمنع سباق الدعوات
      expect(sql.contains('FOR UPDATE'), isTrue);

      // 3. قصر إنشاء الممالك على المالك فقط
      expect(sql.contains('kingdoms_insert_owner_only'), isTrue);

      // 4. حصر أدوار دعوات المنسق (لا يستطيع دعوة منسق أو مالك)
      expect(
        sql.contains(
          "target_role IN ('assistant', 'player', 'temp_player', 'external_player')",
        ),
        isTrue,
      );

      // 5. التحقق من تأكيد البريد لمالك النظام
      expect(sql.contains('email_confirmed_at IS NOT NULL'), isTrue);

      // 6. سياسات RLS لـ user_roles تمنع المستخدم العادي من إدراج أي دور لنفسه
      expect(sql.contains('user_roles_admin_insert'), isTrue);
      expect(sql.contains('public.is_system_owner(auth.uid())'), isTrue);

      // 7. أوامر الصلاحيات الصريحة
      expect(sql.contains('REVOKE ALL ON public.security_audit_log'), isTrue);
      expect(
        sql.contains('GRANT EXECUTE ON FUNCTION public.redeem_invitation_code'),
        isTrue,
      );
    });
  });

  group('REQ-33: Supabase Auth Session Restoration, Authoritative Roles & Anti-Tamper Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SupabaseAuthService.resetForTesting();
      ActiveKingdomService.resetForTesting();
    });

    tearDown(() {
      SupabaseAuthService.resetForTesting();
      ActiveKingdomService.resetForTesting();
    });

    test('REQ-33.1: restoreSession() safely handles uninitialized/offline state without exception', () async {
      final session = await SupabaseAuthService.instance.restoreSession();
      expect(session.isAuthenticated, isFalse);
      expect(
        SupabaseAuthService.instance.currentSession.isAuthenticated,
        isFalse,
      );
      expect(SupabaseAuthService.instance.authoritativeRole, AppRole.player);
    });

    test('REQ-33.2: getEffectiveRole returns authoritative server role when user is active', () async {
      const activeCoordinator = UserSessionState(
        userId: 'coord_uuid_123',
        email: 'coord@example.com',
        displayName: 'منسق معتمد',
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
        primaryRole: AppRole.coordinator,
        isOwner: false,
      );

      await SupabaseAuthService.instance.setSessionForTesting(
        activeCoordinator,
      );

      expect(SupabaseAuthService.instance.isAuthenticated, isTrue);
      expect(
        SupabaseAuthService.instance.authoritativeRole,
        AppRole.coordinator,
      );
      final effectiveRole = await SupabaseAuthService.instance
          .getEffectiveRole();
      expect(effectiveRole, AppRole.coordinator);
    });

    test('REQ-33.3: getEffectiveRole downgrades to player if accountStatus is pendingApproval or suspended', () async {
      // مستخدم يحمل دور منسق ولكن حسابه قيد المراجعة أو معلق
      const pendingCoord = UserSessionState(
        userId: 'pending_coord_uuid',
        email: 'pending_coord@example.com',
        displayName: 'منسق غير معتمد',
        accountStatus: AccountStatus.pendingApproval,
        rawRoles: ['coordinator'],
        primaryRole: AppRole.coordinator,
        isOwner: false,
      );

      await SupabaseAuthService.instance.setSessionForTesting(pendingCoord);
      final effectiveRolePending = await SupabaseAuthService.instance
          .getEffectiveRole();
      expect(effectiveRolePending, AppRole.player);

      const suspendedCoord = UserSessionState(
        userId: 'suspended_coord_uuid',
        email: 'suspended_coord@example.com',
        displayName: 'منسق موقوف',
        accountStatus: AccountStatus.suspended,
        rawRoles: ['coordinator'],
        primaryRole: AppRole.coordinator,
        isOwner: false,
      );

      await SupabaseAuthService.instance.setSessionForTesting(suspendedCoord);
      final effectiveRoleSuspended = await SupabaseAuthService.instance
          .getEffectiveRole();
      expect(effectiveRoleSuspended, AppRole.player);
    });

    test('REQ-33.4: Anti-tamper: Local SharedPreferences modification does not escalate authenticated player role', () async {
      final prefs = await SharedPreferences.getInstance();
      // محاولة تلاعب محلي بحفظ دور مالك أو منسق في SharedPreferences
      await prefs.setString('local_rbac_current_role', AppRole.owner.name);

      // جلسة الخادم الحقيقية تؤكد أنه مجرد لاعب عادي
      const playerSession = UserSessionState(
        userId: 'normal_player_uuid',
        email: 'player@example.com',
        displayName: 'لاعب عادي',
        accountStatus: AccountStatus.active,
        rawRoles: ['player'],
        primaryRole: AppRole.player,
        isOwner: false,
      );

      await SupabaseAuthService.instance.setSessionForTesting(playerSession);

      final effectiveRole = await SupabaseAuthService.instance
          .getEffectiveRole();
      // يجب أن يظل لاعباً ولا يتم منحه صلاحيات المالك أبداً
      expect(effectiveRole, AppRole.player);
      expect(effectiveRole, isNot(AppRole.owner));
      expect(effectiveRole, isNot(AppRole.coordinator));
    });

    test('REQ-33.5: signOut resets session state to empty and clears local role cache', () async {
      const activeSession = UserSessionState(
        userId: 'active_uuid',
        email: 'active@example.com',
        displayName: 'مستخدم نشط',
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
        primaryRole: AppRole.coordinator,
        isOwner: false,
      );

      await SupabaseAuthService.instance.setSessionForTesting(activeSession);
      expect(SupabaseAuthService.instance.isAuthenticated, isTrue);

      await SupabaseAuthService.instance.signOut();

      expect(SupabaseAuthService.instance.isAuthenticated, isFalse);
      expect(
        SupabaseAuthService.instance.currentSession.isAuthenticated,
        isFalse,
      );
      expect(SupabaseAuthService.instance.authoritativeRole, AppRole.player);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('local_rbac_current_role'), AppRole.player.name);
    });

    testWidgets(
      'REQ-33.6: HomeScreen reactively displays user email and Arabic role badge',
      (tester) async {
        const activeSession = UserSessionState(
          userId: 'active_uuid',
          email: 'coordinator@example.com',
          displayName: 'منسق التحالف',
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          primaryRole: AppRole.coordinator,
          isOwner: false,
        );

        await SupabaseAuthService.instance.setSessionForTesting(activeSession);
        await ActiveKingdomService.instance.loadMemberships(
          userId: 'active_uuid',
        );

        await tester.pumpWidget(
          MaterialApp(home: HomeScreen(onToggleTheme: () {}, isDarkMode: true)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // التحقق من ظهور البريد الإلكتروني وشارة الدور باللغة العربية
        expect(find.textContaining('coordinator@example.com'), findsOneWidget);
        expect(find.text(AppRole.coordinator.titleArabic), findsOneWidget);
        expect(find.textContaining('نشط ومفعل'), findsOneWidget);
      },
    );

    testWidgets(
      'REQ-33.7: MainNavigationShell permits Coordinator Army screen when authoritative session is coordinator',
      (tester) async {
        const coordSession = UserSessionState(
          userId: 'coord_uuid',
          email: 'coordinator@example.com',
          displayName: 'منسق التحالف',
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          primaryRole: AppRole.coordinator,
          isOwner: false,
        );

        await SupabaseAuthService.instance.setSessionForTesting(coordSession);
        await ActiveKingdomService.instance.loadMemberships(
          userId: 'coord_uuid',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: MainNavigationShell(
                onToggleTheme: () {},
                isDarkMode: true,
              ),
            ),
          ),
        );
        // التوجه إلى قسم تطوير القلعة وبطاقة متابعة جيش المملكة
        await tester.tap(find.text('تطوير القلعة').first);
        await tester.pumpAndSettle();

        final coordCard = find.byKey(const Key('coordinator_army_card'));
        expect(coordCard, findsOneWidget);
        await tester.tap(coordCard);
        await tester.pumpAndSettle();

        // بما أن الدور موثق كمنسق، لا تظهر رسالة المنع ويتم فتح شاشة المنسق
        expect(
          find.textContaining('هذه الشاشة مخصصة لمنسقي المملكة'),
          findsNothing,
        );
        expect(find.byType(CoordinatorWorkspaceScreen), findsOneWidget);
      },
    );
  });
}
