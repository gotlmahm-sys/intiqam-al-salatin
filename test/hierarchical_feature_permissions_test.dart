import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final svc = UnifiedFeatureService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    svc.clearForTesting();
  });

  test('1. Owner cannot inspect private player data even with grants', () async {
    await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'أحمد',
      granteeUserId: 'owner1',
      granteeName: 'الأونر',
      kingdomNumber: 1205,
      featureKey: 'gold_count',
      canView: true,
    );
    final access = svc.resolveAccess(
      viewerUserId: 'owner1',
      viewerRole: AppRole.owner,
      viewerKingdomNumber: 1205,
      ownerUserId: 'p1',
      ownerKingdomNumber: 1205,
      featureKey: 'gold_count',
    );
    expect(access.canView, isFalse);
    expect(access.canEdit, isFalse);
  });

  test('2. Parent feature grant inherits to child (infantry -> super_12_infantry) and explicit deny overrides', () async {
    await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'أحمد',
      granteeUserId: 'coord1',
      granteeName: 'منسق',
      kingdomNumber: 1205,
      featureKey: 'player_troops',
      canView: true,
    );

    final childAccess = svc.resolveAccess(
      viewerUserId: 'coord1',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1205,
      ownerUserId: 'p1',
      ownerKingdomNumber: 1205,
      featureKey: 'super_12_infantry',
    );
    expect(childAccess.canView, isTrue);

    await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'أحمد',
      granteeUserId: 'coord1',
      granteeName: 'منسق',
      kingdomNumber: 1205,
      featureKey: 'super_12_infantry',
      explicitDeny: true,
    );

    final deniedAccess = svc.resolveAccess(
      viewerUserId: 'coord1',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1205,
      ownerUserId: 'p1',
      ownerKingdomNumber: 1205,
      featureKey: 'super_12_infantry',
    );
    expect(deniedAccess.canView, isFalse);
  });

  test('3. Revoking grant immediately blocks access and non-owner cannot revoke', () async {
    final grant = await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'أحمد',
      granteeUserId: 'coord1',
      granteeName: 'منسق',
      kingdomNumber: 1205,
      featureKey: 'gold_count',
      canView: true,
    );

    expect(
      () => svc.revokeGrant(grantId: grant.id, actorUserId: 'coord1'),
      throwsA(isA<UnauthorizedOperationException>()),
    );

    await svc.revokeGrant(grantId: grant.id, actorUserId: 'p1');
    final afterRevoke = svc.resolveAccess(
      viewerUserId: 'coord1',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1205,
      ownerUserId: 'p1',
      ownerKingdomNumber: 1205,
      featureKey: 'gold_count',
    );
    expect(afterRevoke.canView, isFalse);
  });

  test('4. Expired grant blocks access automatically at expiration timestamp', () async {
    final now = DateTime.utc(2026, 12, 6, 12, 0);
    await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'أحمد',
      granteeUserId: 'coord1',
      granteeName: 'منسق',
      kingdomNumber: 1205,
      featureKey: 'gold_count',
      canView: true,
      expiresAtUtc: now.add(const Duration(hours: 2)),
    );

    expect(
      svc.resolveAccess(
        viewerUserId: 'coord1',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        nowUtc: now.add(const Duration(hours: 1)),
      ).canView,
      isTrue,
    );

    expect(
      svc.resolveAccess(
        viewerUserId: 'coord1',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        nowUtc: now.add(const Duration(hours: 3)),
      ).canView,
      isFalse,
    );
  });

  test('5. Cross-kingdom access is blocked even with a matching grant', () async {
    await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'أحمد',
      granteeUserId: 'coord_other',
      granteeName: 'منسق مملكة أخرى',
      kingdomNumber: 1205,
      featureKey: 'gold_count',
      canView: true,
    );

    final cross = svc.resolveAccess(
      viewerUserId: 'coord_other',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1206,
      ownerUserId: 'p1',
      ownerKingdomNumber: 1205,
      featureKey: 'gold_count',
    );
    expect(cross.canView, isFalse);
    expect(cross.canEdit, isFalse);
  });
}
