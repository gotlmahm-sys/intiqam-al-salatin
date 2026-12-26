import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/auth/services/hierarchical_invite_service.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  final service = HierarchicalInviteService.instance;

  setUp(() {
    service.clearLocalStateForTesting();
  });

  test('1. Concurrency: 5 simultaneous member invites for 1 seat -> only 1 succeeds', () async {
    service.seedLocalQuotaForTesting(
      const KingdomQuotaRecord(
        kingdomId: 'k-1001',
        kingdomNumber: 1001,
        maxTotalAccounts: 5,
        activeAccounts: 4,
      ),
    );

    final results = await Future.wait(
      List.generate(5, (i) async {
        try {
          await service.kingdomOwnerCreateMemberInvitation(
            kingdomId: 'k-1001',
            kingdomNumber: 1001,
            targetEmail: 'player$i@test.com',
            targetRole: AppRole.player,
            callerRoleOverride: AppRole.kingdomOwner,
            callerIdOverride: 'ko_1',
          );
          return true;
        } catch (_) {
          return false;
        }
      }),
    );

    final successes = results.where((r) => r).length;
    final failures = results.where((r) => !r).length;
    expect(successes, equals(1));
    expect(failures, equals(4));
  });

  test('2. Coordinator and Player are rejected from issuing any invitation', () async {
    await expectLater(
      service.kingdomOwnerCreateMemberInvitation(
        kingdomId: 'k-1001',
        kingdomNumber: 1001,
        targetEmail: 'p@test.com',
        callerRoleOverride: AppRole.coordinator,
      ),
      throwsA(isA<UnauthorizedOperationException>()),
    );

    await expectLater(
      service.ownerCreateKingdomInvitation(
        kingdomId: 'k-1001',
        kingdomNumber: 1001,
        targetEmail: 'ko@test.com',
        callerRoleOverride: AppRole.coordinator,
      ),
      throwsA(isA<UnauthorizedOperationException>()),
    );
  });

  test('3. Token verification works with SHA-256 hash and revoke frees quota', () async {
    service.seedLocalQuotaForTesting(
      const KingdomQuotaRecord(
        kingdomId: 'k-1002',
        kingdomNumber: 1002,
        maxTotalAccounts: 2,
        activeAccounts: 1,
      ),
    );

    final created = await service.kingdomOwnerCreateMemberInvitation(
      kingdomId: 'k-1002',
      kingdomNumber: 1002,
      targetEmail: 'bound@test.com',
      callerRoleOverride: AppRole.kingdomOwner,
      callerIdOverride: 'ko_2',
    );

    expect(created.rawToken.length, equals(64)); // 32 bytes hex
    final verified = await service.verifyInvitationToken(created.rawToken);
    expect(verified.valid, isTrue);
    expect(verified.targetEmail, equals('bound@test.com'));

    // الحصة ممتلئة الآن (1 نشط + 1 دعوة معلقة = 2)
    await expectLater(
      service.kingdomOwnerCreateMemberInvitation(
        kingdomId: 'k-1002',
        kingdomNumber: 1002,
        targetEmail: 'second@test.com',
        callerRoleOverride: AppRole.kingdomOwner,
      ),
      throwsA(isA<StateError>()),
    );

    // إلغاء الدعوة يحرر المقعد
    final revoked = await service.revokeInvitation(
      created.invitation.id,
      callerRoleOverride: AppRole.kingdomOwner,
    );
    expect(revoked, isTrue);

    final afterRevoke = await service.verifyInvitationToken(created.rawToken);
    expect(afterRevoke.valid, isFalse);

    final created2 = await service.kingdomOwnerCreateMemberInvitation(
      kingdomId: 'k-1002',
      kingdomNumber: 1002,
      targetEmail: 'second@test.com',
      callerRoleOverride: AppRole.kingdomOwner,
    );
    expect(created2.invitation.targetEmail, equals('second@test.com'));
  });

  test('4. Owner quota reduction warns if active accounts exceed new limit without disabling them', () async {
    service.seedLocalQuotaForTesting(
      const KingdomQuotaRecord(
        kingdomId: 'k-1003',
        kingdomNumber: 1003,
        maxTotalAccounts: 50,
        activeAccounts: 30,
      ),
    );

    final updated = await service.ownerUpdateKingdomQuotas(
      kingdomId: 'k-1003',
      kingdomNumber: 1003,
      maxTotalAccounts: 20,
      callerRoleOverride: AppRole.owner,
    );

    expect(updated.overQuotaWarning, isTrue);
    expect(updated.quota.maxTotalAccounts, equals(20));

    // يمنع الدعوات الجديدة فوق السقف
    await expectLater(
      service.kingdomOwnerCreateMemberInvitation(
        kingdomId: 'k-1003',
        kingdomNumber: 1003,
        targetEmail: 'extra@test.com',
        callerRoleOverride: AppRole.kingdomOwner,
      ),
      throwsA(isA<StateError>()),
    );
  });
}
