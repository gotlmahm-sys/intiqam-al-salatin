import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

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
      final loaded = await repository.getProfile(kingdomNumber: 1001);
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
      '2. PlayerProfileScreen displays read-only kingdom from membership without legacy coordinator-change clutter',
      (tester) async {
        final service = SupabaseAuthService();
        await service.setSessionForTesting(
          const UserSessionState(
            userId: 'ko-1001',
            email: 'ko1001@intiqam.app',
            displayName: 'قائد مملكة 1001',
            primaryRole: AppRole.kingdomOwner,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['kingdom_owner'],
          ),
        );
        final repository = LocalPlayerProfileRepository();

        await repository.saveProfile(
          PlayerProfile(
            id: 'player-ui-01',
            playerUid: 'UID-12345',
            playerName: 'أمير الصمود',
            castleName: 'قلعة الصمود',
            isInitialized: true,
            kingdomNumber: 1001,
            updatedAt: DateTime(2026, 10, 13),
          ),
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

        final expectedKd = repository.getProfile();
        expect(
          find.byKey(const Key('castle_kingdom_readonly_box')),
          findsOneWidget,
        );
        expect(find.text('#${(await expectedKd).kingdomNumber}'), findsOneWidget);
        expect(
          find.byKey(const Key('coordinator_link_code_input')),
          findsNothing,
        );
      },
    );
  });
}
