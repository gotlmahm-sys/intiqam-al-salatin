import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/features/screens/permission_center_screen.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  final service = UnifiedFeatureService.instance;

  setUp(() {
    service.clearForTesting();
  });

  test('1. Default Deny: Coordinator cannot read or edit without explicit grant', () {
    final access = service.resolveAccess(
      viewerUserId: 'coord_1',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1001,
      ownerUserId: 'player_1',
      ownerKingdomNumber: 1001,
      featureKey: 'player_troops',
    );
    expect(access.canView, isFalse);
    expect(access.canEdit, isFalse);
  });

  test('2. Request -> Notification -> Approve -> Revoke lifecycle updates access immediately', () async {
    final req = await service.sendShareRequest(
      requesterUserId: 'coord_1',
      requesterName: 'المنسق أحمد',
      targetUserId: 'player_1',
      targetName: 'لاعب 1',
      kingdomNumber: 1001,
      featureKey: 'player_troops',
      requestedLevel: 'view',
    );

    expect(service.notifications.length, equals(1));

    await service.respondToShareRequest(
      requestId: req.id,
      responderUserId: 'player_1',
      approve: true,
    );

    final afterApprove = service.resolveAccess(
      viewerUserId: 'coord_1',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1001,
      ownerUserId: 'player_1',
      ownerKingdomNumber: 1001,
      featureKey: 'player_troops',
    );
    expect(afterApprove.canView, isTrue);
    expect(afterApprove.canEdit, isFalse);

    final grantId = service.grants.first.id;
    await service.revokeGrant(grantId: grantId, actorUserId: 'player_1');

    final afterRevoke = service.resolveAccess(
      viewerUserId: 'coord_1',
      viewerRole: AppRole.coordinator,
      viewerKingdomNumber: 1001,
      ownerUserId: 'player_1',
      ownerKingdomNumber: 1001,
      featureKey: 'player_troops',
    );
    expect(afterRevoke.canView, isFalse);
  });

  test('3. 3-state ranking privacy respects hidden & rankOnly without leaking values', () async {
    await service.upsertFeatureValue(
      actorUserId: 'player_1',
      actorName: 'لاعب 1',
      actorRole: AppRole.player,
      actorKingdomNumber: 1001,
      ownerUserId: 'player_1',
      ownerName: 'لاعب 1',
      ownerKingdomNumber: 1001,
      featureKey: 'gold_count',
      rawInputValue: 5000000,
    );
    await service.upsertFeatureValue(
      actorUserId: 'player_2',
      actorName: 'لاعب 2',
      actorRole: AppRole.player,
      actorKingdomNumber: 1001,
      ownerUserId: 'player_2',
      ownerName: 'لاعب 2',
      ownerKingdomNumber: 1001,
      featureKey: 'gold_count',
      rawInputValue: 7000000,
    );

    await service.setRankingVisibility(
      userId: 'player_1',
      kingdomNumber: 1001,
      featureKey: 'gold_count',
      visibility: FeatureRankingVisibility.hidden,
    );
    await service.setRankingVisibility(
      userId: 'player_2',
      kingdomNumber: 1001,
      featureKey: 'gold_count',
      visibility: FeatureRankingVisibility.rankOnly,
    );

    final board = service.getRanking(
      viewerUserId: 'coord_1',
      viewerRole: AppRole.coordinator,
      kingdomNumber: 1001,
      featureKey: 'gold_count',
    );

    expect(board.length, equals(1));
    expect(board.first.ownerUserId, equals('player_2'));
    expect(board.first.currentValue, isNull);
  });

  testWidgets('4. PermissionCenterScreen renders unified features & ranking visibility controls', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PermissionCenterScreen(
            currentUserId: 'player_ui_1',
            currentUserName: 'لاعب 1',
            kingdomNumber: 1001,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الصلاحيات ومشاركة البيانات'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(find.text('عدد الذهب'), findsOneWidget);
  });
}
