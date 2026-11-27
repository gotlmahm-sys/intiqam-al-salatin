import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/screens/coordinator_admin_panel.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('REQ-38: Permission Unification & Resolution Tests', () {
    test('1. All 7 assistant permissions map to canonical snake_case API keys matching DB constraint', () {
      final expectedKeys = {
        AssistantPermission.viewPlayerProfiles: 'view_player_profiles',
        AssistantPermission.editWarMatrix: 'edit_war_matrix',
        AssistantPermission.inputOnBehalf: 'input_on_behalf',
        AssistantPermission.reviewAndApprove: 'review_and_approve',
        AssistantPermission.manageOpponentData: 'manage_opponent_data',
        AssistantPermission.openCloseIntervals: 'open_close_intervals',
        AssistantPermission.exportWarReports: 'export_war_reports',
      };

      for (final entry in expectedKeys.entries) {
        expect(
          entry.key.apiKey,
          entry.value,
          reason:
              'API key for ${entry.key} must be canonical snake_case ${entry.value}',
        );
      }
    });

    test('2. fromKey parses both canonical snake_case and legacy camelCase without privilege escalation', () {
      expect(
        AssistantPermissionExtension.fromKey('view_player_profiles'),
        AssistantPermission.viewPlayerProfiles,
      );
      expect(
        AssistantPermissionExtension.fromKey('viewPlayerProfiles'),
        AssistantPermission.viewPlayerProfiles,
      );
      expect(
        AssistantPermissionExtension.fromKey('edit_war_matrix'),
        AssistantPermission.editWarMatrix,
      );
      expect(
        AssistantPermissionExtension.fromKey('editWarMatrix'),
        AssistantPermission.editWarMatrix,
      );
      expect(
        AssistantPermissionExtension.fromKey('unknown_permission'),
        isNull,
      );
      expect(AssistantPermissionExtension.fromKey(null), isNull);
    });

    test('3. GrantedAssistantPermission correctly calculates expiration status (REQ-41)', () {
      // Permanent permission (expiresAt == null)
      const permPermanent = GrantedAssistantPermission(
        permission: AssistantPermission.viewPlayerProfiles,
        expiresAt: null,
      );
      expect(permPermanent.isExpired, isFalse);

      // Active future permission
      final permFuture = GrantedAssistantPermission(
        permission: AssistantPermission.inputOnBehalf,
        expiresAt: DateTime.now().add(const Duration(hours: 2)),
      );
      expect(permFuture.isExpired, isFalse);

      // Expired permission in the past
      final permPast = GrantedAssistantPermission(
        permission: AssistantPermission.editWarMatrix,
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      expect(permPast.isExpired, isTrue);

      // Revoked permission (isGranted == false)
      const permRevoked = GrantedAssistantPermission(
        permission: AssistantPermission.reviewAndApprove,
        isGranted: false,
      );
      expect(permRevoked.isExpired, isTrue);
    });
  });

  group('REQ-26: War Management Authority & Role Protection Tests', () {
    test('1. RBACAuthorityManager enforces strict war creation & freezing boundaries', () {
      // Player: No creation, no freezing
      expect(RBACAuthorityManager.canCreateWar(AppRole.player), isFalse);
      expect(RBACAuthorityManager.canFreezeWar(AppRole.player), isFalse);

      // Assistant without explicit permissions: No creation, no freezing
      expect(
        RBACAuthorityManager.canCreateWar(AppRole.assistantCoordinator),
        isFalse,
      );
      expect(
        RBACAuthorityManager.canFreezeWar(AppRole.assistantCoordinator),
        isFalse,
      );

      // Coordinator: Can create, can freeze
      expect(RBACAuthorityManager.canCreateWar(AppRole.coordinator), isTrue);
      expect(RBACAuthorityManager.canFreezeWar(AppRole.coordinator), isTrue);

      // Kingdom Owner: Can create, can freeze
      expect(RBACAuthorityManager.canCreateWar(AppRole.kingdomOwner), isTrue);
      expect(RBACAuthorityManager.canFreezeWar(AppRole.kingdomOwner), isTrue);

      // Owner (Isolated System Owner): Does NOT manage day-to-day war lifecycles
      expect(RBACAuthorityManager.canCreateWar(AppRole.owner), isFalse);
      expect(RBACAuthorityManager.canFreezeWar(AppRole.owner), isFalse);
    });

    test('2. Assistant granular delegations for opponents and participants', () {
      // Assistant without manageOpponentData permission cannot manage opponents
      expect(
        RBACAuthorityManager.canManageOpponents(
          role: AppRole.assistantCoordinator,
          assistantPermissions: {AssistantPermission.viewPlayerProfiles},
        ),
        isFalse,
      );

      // Assistant with manageOpponentData permission CAN manage opponents
      expect(
        RBACAuthorityManager.canManageOpponents(
          role: AppRole.assistantCoordinator,
          assistantPermissions: {AssistantPermission.manageOpponentData},
        ),
        isTrue,
      );

      // Assistant with inputOnBehalf permission can input on behalf of players
      expect(
        RBACAuthorityManager.canInputOnBehalf(
          role: AppRole.assistantCoordinator,
          assistantPermissions: {AssistantPermission.inputOnBehalf},
        ),
        isTrue,
      );
    });
  });

  group(
    'REQ-34 & REQ-35: Invitations & 1-Minute TTL Fast Linking Code Tests',
    () {
      test(
        '1. Standard invitation generation with 7-day TTL and SHA-256 hash',
        () async {
          final service = SupabaseAuthService();
          final invite = await service.createInvitation(
            targetRole: 'player',
            kingdomId: 'k-1001',
          );

          expect(invite.rawCode, isNotNull);
          expect(invite.rawCode!.length, 8);
          expect(invite.codeHash.length, 64); // SHA-256 hex string length
          expect(invite.isInstantToken, isFalse);
          expect(invite.isExpired, isFalse);
          expect(
            invite.expiresAt.isAfter(
              DateTime.now().add(const Duration(days: 6)),
            ),
            isTrue,
          );

          // Redeem invitation
          final redeemRes = await service.redeemInvitationCode(invite.rawCode!);
          expect(redeemRes.success, isTrue);
          expect(redeemRes.role, 'player');

          // Cannot redeem twice
          final doubleRedeem = await service.redeemInvitationCode(
            invite.rawCode!,
          );
          expect(doubleRedeem.success, isFalse);
          expect(doubleRedeem.errorMessage, contains('مسبقاً'));
        },
      );

      test('2. Fast Linking Code (REQ-35) generates 6-digit numeric token with 1-Minute TTL', () async {
        final service = SupabaseAuthService();
        final fastCode = await service.createFastLinkingCode(
          kingdomId: 'k-1001',
          targetRole: 'player',
        );

        expect(fastCode.rawCode, isNotNull);
        expect(fastCode.rawCode!.length, 6);
        expect(int.tryParse(fastCode.rawCode!), isNotNull);
        expect(fastCode.isInstantToken, isTrue);
        expect(fastCode.isExpired, isFalse);

        // Expiry is approximately 1 minute from now
        final diffSeconds = fastCode.expiresAt
            .difference(DateTime.now())
            .inSeconds;
        expect(diffSeconds, inInclusiveRange(55, 61));

        // Redeem before expiration succeeds
        final res = await service.redeemInvitationCode(fastCode.rawCode!);
        expect(res.success, isTrue);
      });
    },
  );

  group('REQ-37: Account Approval Flow Tests', () {
    test(
      '1. Pending users can be listed and approved with role assignment',
      () async {
        final service = SupabaseAuthService();
        service.addLocalPendingUser(
          PendingApprovalUser(
            id: 'user-pending-99',
            email: 'pending_warrior@intiqam.com',
            displayName: 'فارس قيد الاعتماد',
            createdAt: DateTime.now(),
          ),
        );

        final pendingList = await service.fetchPendingUsers(
          kingdomId: 'k-1001',
        );
        expect(pendingList.any((u) => u.id == 'user-pending-99'), isTrue);

        final approved = await service.approveUserAccount(
          userId: 'user-pending-99',
          role: AppRole.player,
          kingdomId: 'k-1001',
        );
        expect(approved, isTrue);

        final afterList = await service.fetchPendingUsers(kingdomId: 'k-1001');
        expect(afterList.any((u) => u.id == 'user-pending-99'), isFalse);
      },
    );
  });

  group('CoordinatorAdminPanel Widget Tests (REQ-40, REQ-41, REQ-34, REQ-35, REQ-37)', () {
    testWidgets(
      '1. CoordinatorAdminPanel renders 3 tabs and manages assistant switches',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final service = SupabaseAuthService();

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: CoordinatorAdminPanel(
                onToggleTheme: () {},
                isDarkMode: true,
                authService: service,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify Tab Headers
        expect(find.text('صلاحيات المساعد'), findsOneWidget);
        expect(find.text('الدعوات والربط السريع'), findsOneWidget);
        expect(find.text('طلبات الاعتماد'), findsOneWidget);

        // Check Granular Switches in Tab 1
        expect(
          find.byKey(const Key('perm_switch_view_player_profiles')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('perm_switch_input_on_behalf')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('perm_switch_manage_opponent_data')),
          findsOneWidget,
        );

        // Toggle a switch
        await tester.tap(find.byKey(const Key('perm_switch_input_on_behalf')));
        await tester.pumpAndSettle();

        // Save permissions
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('save_assistant_perms_btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('تم حفظ وتحديث صلاحيات المساعد بنجاح!'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '2. Fast Linking Code generation displays 6-digit code and ticker timer (REQ-35)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final service = SupabaseAuthService();

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: CoordinatorAdminPanel(
                onToggleTheme: () {},
                isDarkMode: true,
                authService: service,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Tab 2 (الدعوات والربط السريع)
        await tester.tap(find.text('الدعوات والربط السريع'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('generate_fast_code_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('generate_fast_code_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Displays code and countdown ticker
        expect(
          find.byKey(const Key('fast_linking_code_display')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('fast_code_timer_text')), findsOneWidget);
        expect(find.byKey(const Key('copy_fast_code_btn')), findsOneWidget);
      },
    );

    testWidgets(
      '3. CoordinatorArmyScreen includes admin panel button in AppBar',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: CoordinatorArmyScreen(
                onToggleTheme: () {},
                isDarkMode: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('coordinator_admin_panel_btn')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('coordinator_admin_panel_btn')));
        await tester.pumpAndSettle();

        // Opened admin panel
        expect(find.text('لوحة إدارة المساعدين والدعوات'), findsOneWidget);
      },
    );
  });
}
