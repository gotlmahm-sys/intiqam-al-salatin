import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  late SupabaseAuthService auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
    auth = SupabaseAuthService.instance;
  });

  Future<ManagedKingdomRecord> seedKingdom({
    int number = 1001,
    String name = 'مملكة الاختبار',
    int maxUsers = 200,
    int maxCoordinators = 10,
    int maxAssistants = 5,
    int maxPlayers = 190,
    int maxActiveInvitations = 50,
  }) async {
    await auth.setSessionForTesting(
      const UserSessionState(
        userId: 'owner-test',
        email: 'owner@test.local',
        accountStatus: AccountStatus.active,
        rawRoles: ['owner'],
        primaryRole: AppRole.owner,
        isOwner: true,
      ),
    );
    return auth.ownerUpsertKingdom(
      kingdomNumber: number,
      name: name,
      maxUsers: maxUsers,
      maxCoordinators: maxCoordinators,
      maxAssistants: maxAssistants,
      maxPlayers: maxPlayers,
      maxActiveInvitations: maxActiveInvitations,
    );
  }

  Future<void> seedKingdomOwner({String kingdomId = 'kd_1001'}) async {
    await auth.setSessionForTesting(
      const UserSessionState(
        userId: 'ko-test',
        email: 'ko@test.local',
        accountStatus: AccountStatus.active,
        rawRoles: ['kingdom_owner'],
        primaryRole: AppRole.kingdomOwner,
        isOwner: false,
      ),
    );
    expect(kingdomId, isNotEmpty);
  }

  group('Phase 1 accounts, invitations, quotas, roles, and Game UID', () {
    test('1. authoritative session establishment succeeds', () async {
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'player-phase1-test',
          email: 'player.phase1@kingdom.test',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );
      expect(auth.currentSession.accountStatus, AccountStatus.active);
      expect(auth.currentSession.primaryRole, AppRole.player);
      expect(auth.isAuthenticated, isTrue);
    });

    test('2. offline signInWithPassword without Supabase client is rejected safely', () async {
      expect(
        () => auth.signInWithPassword(
          email: 'player.phase1@kingdom.test',
          password: 'wrong-password',
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('3. sign-up without invitation code is rejected', () async {
      expect(
        () => auth.signUp(
          email: 'new@test.local',
          password: 'secret123',
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('كود دعوة'),
          ),
        ),
      );
    });

    test('4. registration with invalid code fails safely', () async {
      final result = await auth.registerWithInvitationCode(
        rawCode: 'INVALID',
        email: 'new@test.local',
        password: 'secret123',
      );
      expect(result.success, isFalse);
      expect(result.errorMessage, contains('غير صحيح'));
    });

    test('5. owner creates kingdom leader invite with metadata', () async {
      final kingdom = await seedKingdom();
      final invite = await auth.createInvitation(
        targetRole: 'kingdom_owner',
        kingdomId: kingdom.id,
        inviteeName: 'قائد المملكة',
        inviteeGameUid: 'UID-LEADER-1',
        kingdomName: kingdom.name,
        kingdomNumber: kingdom.kingdomNumber,
        leaderLineId: 'line-leader',
        leaderWhatsapp: '+966500000000',
        leaderQrCodeUrl: 'https://example.test/qr.png',
        leaderNotes: 'دعوة قائد',
      );
      expect(invite.targetRole, 'kingdom_owner');
      expect(invite.inviteeName, 'قائد المملكة');
      expect(invite.inviteeGameUid, 'UID-LEADER-1');
      expect(invite.leaderLineId, 'line-leader');
      expect(invite.maxAssistants, isNull);
    });

    test('6. kingdom owner cannot issue kingdom leader invite', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      expect(
        () => auth.createInvitation(
          targetRole: 'kingdom_owner',
          kingdomId: kingdom.id,
        ),
        throwsStateError,
      );
    });

    test('7. kingdom owner can issue coordinator invite', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'coordinator',
        kingdomId: kingdom.id,
        inviteeName: 'منسق',
      );
      expect(invite.targetRole, 'coordinator');
      expect(invite.inviteeName, 'منسق');
    });

    test('8. assistant_kingdom is deferred post-MVP while assistant_coordinator invite works and blocks invites', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      await expectLater(
        () => auth.createInvitation(
          targetRole: 'assistant_kingdom',
          kingdomId: kingdom.id,
          inviteeName: 'مساعد المملكة',
        ),
        throwsArgumentError,
      );

      final invite = await auth.createInvitation(
        targetRole: 'assistant_coordinator',
        kingdomId: kingdom.id,
        inviteeName: 'مساعد المنسق',
      );
      expect(invite.targetRole, 'assistant_coordinator');

      final reg = await auth.registerWithInvitationCode(
        rawCode: invite.rawCode!,
        email: 'assistant@test.local',
        password: 'secret123',
        displayName: 'مساعد المنسق',
      );
      expect(reg.success, isTrue);
      expect(reg.role, 'assistant_coordinator');
      expect(auth.currentSession.primaryRole, AppRole.assistantCoordinator);
      expect(
        () => auth.createInvitation(
          targetRole: 'player',
          kingdomId: kingdom.id,
        ),
        throwsStateError,
      );
    });

    test('9. kingdom owner can issue player invite', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: kingdom.id,
      );
      expect(invite.targetRole, 'player');
      expect(invite.rawCode, isNotNull);
      expect(invite.rawCode!.length, 8);
    });

    test('10. valid code validates with role and kingdom', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: kingdom.id,
      );
      final validation = await auth.validateInvitationCode(invite.rawCode!);
      expect(validation.valid, isTrue);
      expect(validation.targetRole, 'player');
      expect(validation.kingdomId, kingdom.id);
      expect(validation.kingdomNumber, kingdom.kingdomNumber);
    });

    test('11. invalid code validation returns error', () async {
      final validation = await auth.validateInvitationCode('NOPE');
      expect(validation.valid, isFalse);
      expect(validation.error, contains('غير صحيح'));
    });

    test('12. used code cannot validate again', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: kingdom.id,
      );
      final redeem = await auth.redeemInvitationCode(invite.rawCode!);
      expect(redeem.success, isTrue);
      final validation = await auth.validateInvitationCode(invite.rawCode!);
      expect(validation.valid, isFalse);
      expect(validation.error, contains('مسبقاً'));
    });

    test('13. revoked code cannot validate', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: kingdom.id,
      );
      expect(await auth.revokeInvitation(invite.id), isTrue);
      final validation = await auth.validateInvitationCode(invite.rawCode!);
      expect(validation.valid, isFalse);
      expect(validation.error, contains('إلغاء'));
    });

    test('14. expired code cannot validate', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: kingdom.id,
        duration: const Duration(seconds: -1),
      );
      final validation = await auth.validateInvitationCode(invite.rawCode!);
      expect(validation.valid, isFalse);
      expect(validation.error, contains('انتهت'));
    });

    test('15. code is single-use and redeems once', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: kingdom.id,
      );
      final first = await auth.redeemInvitationCode(invite.rawCode!);
      final second = await auth.redeemInvitationCode(invite.rawCode!);
      expect(first.success, isTrue);
      expect(second.success, isFalse);
      expect(second.errorMessage, contains('مسبقاً'));
    });

    test('16. concurrent redemption attempt is rejected', () async {
      final kingdom = await seedKingdom();
      await seedKingdomOwner(kingdomId: kingdom.id);
      final invite = await auth.createInvitation(
        targetRole: 'coordinator',
        kingdomId: kingdom.id,
      );
      final results = await Future.wait([
        auth.redeemInvitationCode(invite.rawCode!),
        auth.redeemInvitationCode(invite.rawCode!),
      ]);
      expect(results.where((r) => r.success).length, 1);
      expect(results.where((r) => !r.success).length, 1);
    });

    test('17. active invitation quota is enforced', () async {
      final kingdom = await seedKingdom(maxActiveInvitations: 1);
      await seedKingdomOwner(kingdomId: kingdom.id);
      await auth.createInvitation(targetRole: 'player', kingdomId: kingdom.id);
      expect(
        () => auth.createInvitation(targetRole: 'player', kingdomId: kingdom.id),
        throwsStateError,
      );
    });

    test('18. player quota is enforced', () async {
      final kingdom = await seedKingdom(maxPlayers: 1);
      await seedKingdomOwner(kingdomId: kingdom.id);
      await auth.createInvitation(targetRole: 'player', kingdomId: kingdom.id);
      expect(
        () => auth.createInvitation(targetRole: 'player', kingdomId: kingdom.id),
        throwsStateError,
      );
    });

    test('19. assistant_coordinator quota is enforced and assistant_kingdom stays deferred', () async {
      final kingdom = await seedKingdom(maxAssistants: 1);
      await seedKingdomOwner(kingdomId: kingdom.id);
      await auth.createInvitation(
        targetRole: 'assistant_coordinator',
        kingdomId: kingdom.id,
      );
      expect(
        () => auth.createInvitation(
          targetRole: 'assistant_coordinator',
          kingdomId: kingdom.id,
        ),
        throwsStateError,
      );
    });

    test('20. coordinator quota is enforced', () async {
      final kingdom = await seedKingdom(maxCoordinators: 1);
      await seedKingdomOwner(kingdomId: kingdom.id);
      await auth.createInvitation(
        targetRole: 'coordinator',
        kingdomId: kingdom.id,
      );
      expect(
        () => auth.createInvitation(
          targetRole: 'coordinator',
          kingdomId: kingdom.id,
        ),
        throwsStateError,
      );
    });

    test('21. duplicate Game UID is suspended for review', () async {
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'user-1',
          email: 'one@test.local',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );
      final first = await auth.claimGameUid('UID-SHARED');
      expect(first.success, isTrue);

      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'user-2',
          email: 'two@test.local',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );
      final second = await auth.claimGameUid('UID-SHARED');
      expect(second.success, isFalse);
      expect(second.requiresReview, isTrue);
      expect(second.errorMessage, contains('تعليق'));
    });

    test('22. kingdoms remain isolated in quota accounting', () async {
      final k1 = await seedKingdom(number: 1001, name: 'مملكة 1001');
      final k2 = await seedKingdom(number: 1002, name: 'مملكة 1002');
      await seedKingdomOwner(kingdomId: k1.id);
      final invite1 = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: k1.id,
      );
      await auth.registerWithInvitationCode(
        rawCode: invite1.rawCode!,
        email: 'p1@test.local',
        password: 'secret123',
      );

      await seedKingdomOwner(kingdomId: k2.id);
      final invite2 = await auth.createInvitation(
        targetRole: 'player',
        kingdomId: k2.id,
      );
      await auth.registerWithInvitationCode(
        rawCode: invite2.rawCode!,
        email: 'p2@test.local',
        password: 'secret123',
      );

      final q1 = await auth.fetchKingdomQuotaUsage(k1.id);
      final q2 = await auth.fetchKingdomQuotaUsage(k2.id);
      expect(q1.registeredPlayers, 1);
      expect(q2.registeredPlayers, 1);
      expect(q1.kingdomNumber, 1001);
      expect(q2.kingdomNumber, 1002);
      expect(q1.registeredUsers, 1);
      expect(q2.registeredUsers, 1);
    });
  });
}