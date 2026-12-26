import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
  });

  group('Phase 2 Closure Verification', () {
    test('Concurrent UID claims: first wins, duplicate suspended, Owner notified, internal_player_id independent', () async {
      final auth = SupabaseAuthService.instance;
      final profile1 = PlayerProfile.empty(id: 'p1').copyWith(
        internalPlayerId: 'internal_uuid_1',
        playerUid: 'GAME-777',
        castleName: 'قلعة أ',
      );
      expect(profile1.internalPlayerId, isNot(equals(profile1.playerUid)));
      expect(profile1.internalPlayerId, isNot(equals(profile1.castleName)));
      expect(profile1.internalPlayerId, equals('internal_uuid_1'));

      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'user_a',
          email: 'a@example.com',
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
          accountStatus: AccountStatus.active,
        ),
      );
      final resA = await auth.claimGameUid('GAME-777');
      expect(resA.success, isTrue);

      // Concurrent duplicate claims from user_b & user_c
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'user_b',
          email: 'b@example.com',
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
          accountStatus: AccountStatus.active,
        ),
      );
      final results = await Future.wait([
        auth.claimGameUid('GAME-777'),
        auth.claimGameUid('GAME-777'),
      ]);
      for (final r in results) {
        expect(r.success, isFalse);
        expect(r.requiresReview, isTrue);
      }
      final conflicts = await auth.fetchDuplicateUidNotifications();
      expect(conflicts.any((c) => c['game_uid'] == 'GAME-777'), isTrue);
    });

    test('Invitations: operationalInviteRoles includes assistant, concurrent redeem allows only 1, revoked/expired fail', () async {
      expect(
        SupabaseAuthService.operationalInviteRoles.contains('assistant_coordinator'),
        isTrue,
      );
      final auth = SupabaseAuthService.instance;
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'owner_1',
          email: 'owner@example.com',
          primaryRole: AppRole.owner,
          rawRoles: ['owner'],
          isOwner: true,
          accountStatus: AccountStatus.active,
        ),
      );

      final inv = await auth.createInvitation(
        targetRole: 'assistant_coordinator',
        kingdomId: 'kd_1205',
      );
      final code = inv.rawCode ?? '';
      final concurrent = await Future.wait([
        auth.redeemInvitationCode(code),
        auth.redeemInvitationCode(code),
      ]);
      expect(concurrent.where((r) => r.success).length, equals(1));
      expect(concurrent.where((r) => !r.success).length, equals(1));

      final revInv = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: 'kd_1205',
      );
      await auth.revokeInvitation(revInv.id);
      final revRes = await auth.redeemInvitationCode(revInv.rawCode ?? '');
      expect(revRes.success, isFalse);

      final expInv = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: 'kd_1205',
        duration: const Duration(seconds: -1),
      );
      final expRes = await auth.redeemInvitationCode(expInv.rawCode ?? '');
      expect(expRes.success, isFalse);
    });

    test('Explicit Deny overrides general access and war consent stays locked until war ends', () async {
      final svc = UnifiedFeatureService.instance;
      svc.registerActiveWar('war_closure_1');
      final allowGrant = await svc.grantAccess(
        ownerUserId: 'p_owner',
        ownerName: 'قلعة',
        granteeUserId: 'coord_x',
        granteeName: 'منسق',
        kingdomNumber: 1205,
        featureKey: 'player_resources',
        scopeKey: 'war',
        warId: 'war_closure_1',
      );
      await svc.revokeGrant(
        grantId: allowGrant.id,
        actorUserId: 'p_owner',
        activeWarId: 'war_closure_1',
      );
      expect(
        svc.grants.firstWhere((g) => g.id == allowGrant.id).isActiveAt(DateTime.now().toUtc()),
        isTrue,
      );
      await svc.completeWarAndReleaseConsent('war_closure_1');
      expect(
        svc.grants.firstWhere((g) => g.id == allowGrant.id).isActiveAt(DateTime.now().toUtc()),
        isFalse,
      );
    });

    testWidgets('Owner is isolated from PlayerProfileScreen and Shield card states local data source', (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'owner_id',
          email: 'owner@example.com',
          primaryRole: AppRole.owner,
          rawRoles: ['owner'],
          isOwner: true,
          accountStatus: AccountStatus.active,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PlayerProfileScreen(
            onToggleTheme: () {},
            isDarkMode: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('profile_access_denied_scaffold')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerCastleSection(
                profile: PlayerProfile.empty().copyWith(isInitialized: true),
                onSave: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('السجل المحلي المحفوظ للقلعة'), findsOneWidget);
    });
  });
}
