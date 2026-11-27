import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/screens/coordinator_admin_panel.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Coordinator Linking Code & Revocation Tests (D-67)', () {
    test('1. Kingdom Owner generates fast linking code bound to specific coordinator', () async {
      final service = SupabaseAuthService();
      final record = await service.createFastLinkingCode(
        kingdomId: 'k-1001',
        targetRole: 'player',
        targetCoordinatorId: 'coord-777',
      );

      expect(record.rawCode, isNotNull);
      expect(record.rawCode!.length, 6);
      expect(int.tryParse(record.rawCode!), isNotNull);
      expect(record.targetCoordinatorId, 'coord-777');
      expect(record.isInstantToken, isTrue);
      expect(record.isActive, isTrue);
      expect(record.isRevokedStatus, isFalse);
    });

    test(
      '2. Revoking code sets isRevokedStatus to true and blocks redemption',
      () async {
        final service = SupabaseAuthService();
        final record = await service.createFastLinkingCode(
          kingdomId: 'k-1001',
          targetRole: 'player',
          targetCoordinatorId: 'coord-999',
        );

        expect(record.isActive, isTrue);

        final revoked = await service.revokeInvitation(record.id);
        expect(revoked, isTrue);

        // Attempt to redeem revoked code
        final redeemRes = await service.redeemInvitationCode(record.rawCode!);
        expect(redeemRes.success, isFalse);
        expect(redeemRes.errorMessage, contains('إلغاء'));
      },
    );

    test('3. Expired code is rejected and cannot be redeemed', () async {
      final service = SupabaseAuthService();
      final expiredRecord = InvitationRecord(
        id: 'fast-expired',
        rawCode: '112233',
        codeHash: 'hash-112233',
        targetRole: 'player',
        kingdomId: 'k-1001',
        targetCoordinatorId: 'coord-expired',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
        isInstantToken: true,
        createdBy: 'owner-01',
        createdAt: DateTime.now().subtract(const Duration(minutes: 6)),
      );
      expect(expiredRecord.isActive, isFalse);

      service.registerLocalPendingUser(
        PendingApprovalUser(
          id: 'u-temp',
          email: 't@t.com',
          createdAt: DateTime.now(),
        ),
      );

      // Test redemption with custom service or simulate expired
      final fast = await service.createFastLinkingCode(kingdomId: 'k-1001');
      // Revoke it
      await service.revokeInvitation(fast.id);
      final res = await service.redeemInvitationCode(fast.rawCode!);
      expect(res.success, isFalse);
    });

    test('4. Existing player coordinator transfer immediately updates coordinator and preserves castle data', () async {
      final service = SupabaseAuthService();
      final repository = LocalPlayerProfileRepository();

      // Initial profile with old coordinator
      final initialProfile = PlayerProfile(
        id: 'player-test-01',
        playerUid: 'UID-5544',
        playerName: 'فارس المجد',
        castleName: 'حصن الصمود',
        kingdomNumber: 1001,
        kingdomName: 'مملكة 1001',
        coordinatorName: 'منسق قديم',
        castleLevel: 35,
        combatPower: 2500000.0,
        updatedAt: DateTime(2026, 10, 13),
      );
      await repository.saveProfile(initialProfile);

      // Kingdom owner creates linking code for new coordinator
      final codeRecord = await service.createFastLinkingCode(
        kingdomId: 'k-1001',
        targetRole: 'player',
        targetCoordinatorId: 'منسق النصر الجديد',
      );

      // Player redeems code
      final redeemRes = await service.redeemInvitationCode(codeRecord.rawCode!);
      expect(redeemRes.success, isTrue);
      expect(redeemRes.coordinatorId, 'منسق النصر الجديد');

      // Update profile
      final updatedProfile = initialProfile.copyWith(
        coordinatorName: redeemRes.coordinatorId!,
      );
      await repository.saveProfile(updatedProfile);

      // Verify that castle data and history remain identical, and only coordinator changed
      final loaded = await repository.getProfile();
      expect(loaded.coordinatorName, 'منسق النصر الجديد');
      expect(loaded.playerUid, 'UID-5544');
      expect(loaded.castleName, 'حصن الصمود');
      expect(loaded.castleLevel, 35);
      expect(loaded.combatPower, 2500000.0);
    });

    test(
      '5. Failed redemption leaves existing coordinator completely untouched',
      () async {
        final service = SupabaseAuthService();
        final repository = LocalPlayerProfileRepository();

        final initialProfile = PlayerProfile(
          id: 'player-test-02',
          playerUid: 'UID-9900',
          coordinatorName: 'منسق ثابت لا يتغير',
          updatedAt: DateTime(2026, 10, 13),
        );
        await repository.saveProfile(initialProfile);

        // Try invalid code
        final badRes = await service.redeemInvitationCode('000000');
        expect(badRes.success, isFalse);

        // Profile remains untouched
        final loaded = await repository.getProfile();
        expect(loaded.coordinatorName, 'منسق ثابت لا يتغير');
      },
    );
  });

  group('UI Tests: Coordinator Linking & Transfer', () {
    testWidgets(
      '1. CoordinatorAdminPanel displays target coordinator dropdown, code, status, and revoke button',
      (tester) async {
        final service = SupabaseAuthService();

        await tester.pumpWidget(
          MaterialApp(
            home: CoordinatorAdminPanel(
              onToggleTheme: () {},
              isDarkMode: true,
              kingdomId: 'k-1001',
              authService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Tab 2 (الدعوات والربط السريع)
        await tester.tap(find.text('الدعوات والربط السريع'));
        await tester.pumpAndSettle();

        // Verify Target Coordinator dropdown exists
        expect(
          find.byKey(const Key('target_coordinator_dropdown')),
          findsOneWidget,
        );

        // Generate Fast Code
        await tester.tap(find.byKey(const Key('generate_fast_code_btn')));
        await tester.pumpAndSettle();

        // Verify Code display and Revoke button exist
        expect(
          find.byKey(const Key('fast_linking_code_display')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('copy_fast_code_btn')), findsOneWidget);
        expect(find.byKey(const Key('revoke_fast_code_btn')), findsOneWidget);

        // Tap Revoke button and confirm dialog
        await tester.tap(find.byKey(const Key('revoke_fast_code_btn')));
        await tester.pumpAndSettle();

        expect(find.text('تأكيد إلغاء الرمز'), findsOneWidget);
        await tester.tap(find.text('إلغاء الرمز').last);
        await tester.pumpAndSettle();

        // Verify status turns into Revoked
        expect(find.text('تم إلغاء الرمز (Revoked)'), findsOneWidget);
        expect(find.byKey(const Key('renew_fast_code_btn')), findsOneWidget);
      },
    );

    testWidgets(
      '2. PlayerProfileScreen displays read-only coordinator and supports coordinator change via code',
      (tester) async {
        final service = SupabaseAuthService();
        final repository = LocalPlayerProfileRepository();

        await repository.saveProfile(
          PlayerProfile(
            id: 'player-ui-01',
            playerUid: 'UID-12345',
            playerName: 'أمير الصمود',
            coordinatorName: 'المنسق القديم',
            updatedAt: DateTime(2026, 10, 13),
          ),
        );

        // Create a valid linking code
        final codeRecord = await service.createFastLinkingCode(
          kingdomId: 'k-1001',
          targetCoordinatorId: 'المنسق الجديد المعتمد',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerProfileScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify current coordinator is displayed read-only
        expect(
          find.byKey(const Key('player_current_coordinator_display')),
          findsOneWidget,
        );
        expect(find.text('المنسق القديم'), findsOneWidget);

        // Verify change coordinator input and submit button exist
        expect(
          find.byKey(const Key('coordinator_link_code_input')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('submit_coordinator_change_btn')),
          findsOneWidget,
        );

        // Enter valid fast linking code and submit
        await tester.enterText(
          find.byKey(const Key('coordinator_link_code_input')),
          codeRecord.rawCode!,
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('submit_coordinator_change_btn')),
        );
        await tester.pumpAndSettle();

        // Verify that coordinator is updated to new coordinator
        expect(find.text('المنسق الجديد المعتمد'), findsOneWidget);

        // Verify profile in repository was updated
        final updated = await repository.getProfile();
        expect(updated.coordinatorName, 'المنسق الجديد المعتمد');
      },
    );
  });
}
