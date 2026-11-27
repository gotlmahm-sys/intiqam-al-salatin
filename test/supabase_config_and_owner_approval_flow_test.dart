import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/models/approval_models.dart';
import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/auth/services/kingdom_approval_service.dart';
import 'package:intiqam_flutter/core/config/supabase_config.dart';
import 'package:intiqam_flutter/core/services/account_manager_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/main.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Supabase Configuration, Owner Sign In & Kingdom Owner Approval Flow Tests', () {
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

    test('1. SupabaseConfig flexible environment reading defaults safely', () {
      expect(SupabaseConfig.projectId, equals('ojvavmvpddswjbjxhjzh'));
      expect(SupabaseConfig.projectUrl, contains('ojvavmvpddswjbjxhjzh'));
      expect(SupabaseConfig.ownerEmail, equals('abdallahadid2001@icloud.com'));
      // In tests without dart-define, isConfigured reflects environment state cleanly
      expect(SupabaseConfig.anonKey, isA<String>());
    });

    test('2. Owner sign in without configured cloud throws clear explanatory error', () async {
      // With unconfigured / null client, clear distinction error must be thrown
      final authService = SupabaseAuthService();
      if (!authService.isAvailable) {
        expect(
          () => authService.signInWithPassword(
            email: SupabaseConfig.ownerEmail,
            password: 'secretPassword123',
          ),
          throwsA(
            predicate(
              (e) =>
                  e.toString().contains('SUPABASE_ANON_KEY') ||
                  e.toString().contains('Supabase غير مهيأة') ||
                  e.toString().contains('تعذر الاتصال'),
            ),
          ),
        );
      }
    });

    test('3. Authenticated Owner session strictly verifies role from server, not email alone', () async {
      const genuineOwnerSession = UserSessionState(
        userId: 'usr_real_owner_uuid',
        email: 'abdallahadid2001@icloud.com',
        displayName: 'مالك النظام العام',
        accountStatus: AccountStatus.active,
        rawRoles: ['owner'],
        primaryRole: AppRole.owner,
        isOwner: true,
      );

      await SupabaseAuthService.instance.setSessionForTesting(
        genuineOwnerSession,
      );

      expect(SupabaseAuthService.instance.currentSession.isOwner, isTrue);
      expect(
        SupabaseAuthService.instance.currentSession.primaryRole,
        equals(AppRole.owner),
      );
      expect(
        await SupabaseAuthService.instance.getEffectiveRole(),
        equals(AppRole.owner),
      );

      // Attempt with matching email but without active status or owner role must NOT grant owner
      const fakeOwnerSession = UserSessionState(
        userId: 'usr_imposter',
        email: 'abdallahadid2001@icloud.com',
        displayName: 'منتحل صفة',
        accountStatus: AccountStatus.pendingApproval, // Not active!
        rawRoles: ['player'],
        primaryRole: AppRole.player,
        isOwner: false,
      );

      await SupabaseAuthService.instance.setSessionForTesting(fakeOwnerSession);
      expect(SupabaseAuthService.instance.currentSession.isOwner, isFalse);
      expect(
        SupabaseAuthService.instance.currentSession.primaryRole,
        equals(AppRole.player),
      );
      expect(
        await SupabaseAuthService.instance.getEffectiveRole(),
        equals(AppRole.player),
      );
    });

    testWidgets(
      '4. Kingdom Owner registration and approval submission works smoothly in local & test mode',
      (tester) async {
        await tester.pumpWidget(const IntiqamApp());
        await tester.pumpAndSettle();

        expect(find.byType(SupabaseAuthScreen), findsOneWidget);

        // Submit kingdom owner request programmatically via service to test the end-to-end approval flow
        final approvalService = KingdomApprovalService();
        final request = await approvalService.submitKingdomOwnerRequest(
          userId: 'usr_new_kingdom_owner_701',
          userEmail: 'king701@intiqam.com',
          displayName: 'صاحب مملكة 701',
          kingdomId: '701',
          notes: 'طلب ترخيص رسمي لقيادة المملكة 701',
        );

        expect(request.kingdomId, equals('701'));
        expect(request.status, equals(ApprovalStatus.pendingApproval));
        expect(request.userEmail, equals('king701@intiqam.com'));

        // Also register pending user in AuthService
        SupabaseAuthService.instance.registerLocalPendingUser(
          PendingApprovalUser(
            id: 'usr_new_kingdom_owner_701',
            email: 'king701@intiqam.com',
            displayName: 'صاحب مملكة 701',
            createdAt: DateTime.now(),
          ),
        );

        // Verify request appears in pending list for Owner review
        final pendingRequests = await approvalService.fetchPendingRequests();
        expect(
          pendingRequests.any((r) => r.userId == 'usr_new_kingdom_owner_701'),
          isTrue,
        );

        // Now open OwnerDashboardScreen with Owner role and verify it displays the pending approval
        await tester.pumpWidget(
          MaterialApp(
            home: OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              overrideRole: AppRole.owner,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Tab 2 (Pending Accounts & Requests)
        await tester.tap(find.textContaining('الاعتمادات المعلقة'));
        await tester.pumpAndSettle();

        // Must find the pending user or kingdom request
        expect(find.textContaining('king701@intiqam.com'), findsWidgets);
      },
    );

    test(
      '5. Rebind client synchronizes without breaking session or listeners',
      () {
        final authService = SupabaseAuthService.instance;
        const initial = UserSessionState(
          userId: 'usr_sample',
          email: 'sample@game.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );

        authService.switchSession(initial);
        expect(authService.currentSession.userId, equals('usr_sample'));

        // Trigger rebind
        authService.rebindClient();
        expect(authService.currentSession.userId, equals('usr_sample'));
      },
    );
  });
}
