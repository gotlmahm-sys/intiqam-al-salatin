import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  group('Security Batch 1: Explicit Deny & Kingdom Isolation', () {
    final svc = UnifiedFeatureService.instance;
    final now = DateTime.utc(2026, 12, 6, 12, 0);

    setUp(() {
      svc.clearForTesting();
    });

    test('1. General allow without deny grants access', () async {
      await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_1',
        granteeName: 'مشاهد 1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'all',
        canView: true,
        canEditOthers: false,
      );

      final res = svc.resolveAccess(
        viewerUserId: 'viewer_1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        ownerUserId: 'owner_a',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_1',
        nowUtc: now,
      );
      expect(res.canView, isTrue);
      expect(res.canEdit, isFalse);
    });

    test('2. General allow + Specific Explicit Deny => DENIED', () async {
      await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_1',
        granteeName: 'مشاهد 1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'all',
        canView: true,
        canEditOthers: true,
      );
      await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_1',
        granteeName: 'مشاهد 1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_1',
        canView: false,
        explicitDeny: true,
      );

      final blocked = svc.resolveAccess(
        viewerUserId: 'viewer_1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        ownerUserId: 'owner_a',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_1',
        nowUtc: now,
      );
      expect(blocked.canView, isFalse);
      expect(blocked.canEdit, isFalse);

      // Other non-denied scopes remain accessible
      final otherScope = svc.resolveAccess(
        viewerUserId: 'viewer_1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        ownerUserId: 'owner_a',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_2',
        nowUtc: now,
      );
      expect(otherScope.canView, isTrue);
    });

    test('3. Specific allow + General Explicit Deny => DENIED & hidden in switcher', () async {
      await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_1',
        granteeName: 'مشاهد 1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_1',
        canView: true,
        canEditOthers: true,
      );
      await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_1',
        granteeName: 'مشاهد 1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'all',
        canView: false,
        explicitDeny: true,
      );

      final res = svc.resolveAccess(
        viewerUserId: 'viewer_1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        ownerUserId: 'owner_a',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_1',
        nowUtc: now,
      );
      expect(res.canView, isFalse);
      expect(res.canEdit, isFalse);

      final owners = svc.accessibleOwnersForFeature(
        viewerUserId: 'viewer_1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        featureKey: 'gold_count',
        scopeKey: 'war_1',
        nowUtc: now,
      );
      expect(owners, isEmpty);
    });

    test('4. Expired grant is denied; revoked grant is denied', () async {
      final grant = await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_1',
        granteeName: 'مشاهد 1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        canView: true,
        expiresAtUtc: now.subtract(const Duration(minutes: 1)),
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'viewer_1',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 1205,
          ownerUserId: 'owner_a',
          ownerKingdomNumber: 1205,
          featureKey: 'gold_count',
          nowUtc: now,
        ).canView,
        isFalse,
      );

      final activeGrant = await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_2',
        granteeName: 'مشاهد 2',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        canView: true,
      );
      await svc.revokeGrant(
        grantId: activeGrant.id,
        actorUserId: 'owner_a',
      );
      expect(grant.id, isNotEmpty);
      expect(
        svc.resolveAccess(
          viewerUserId: 'viewer_2',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 1205,
          ownerUserId: 'owner_a',
          ownerKingdomNumber: 1205,
          featureKey: 'gold_count',
          nowUtc: now,
        ).canView,
        isFalse,
      );
    });

    test('5. Cross-kingdom user and ungranted user are denied (Deny by Default)', () async {
      await svc.grantAccess(
        ownerUserId: 'owner_a',
        ownerName: 'صاحب البيانات',
        granteeUserId: 'viewer_other_kingdom',
        granteeName: 'مملكة أخرى',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        canView: true,
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'viewer_other_kingdom',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 1206,
          ownerUserId: 'owner_a',
          ownerKingdomNumber: 1205,
          featureKey: 'gold_count',
          nowUtc: now,
        ).canView,
        isFalse,
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'stranger',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 1205,
          ownerUserId: 'owner_a',
          ownerKingdomNumber: 1205,
          featureKey: 'gold_count',
          nowUtc: now,
        ).canView,
        isFalse,
      );
    });
  });

  group('Security Batch 1: Per-Column Opponent Permissions', () {
    final dynSvc = DynamicWarTablesService.instance;
    final now = DateTime.utc(2026, 12, 6, 12, 0);

    setUp(() {
      dynSvc.clearForTesting();
    });

    test('Enforces per-column insert, edit_own, edit_others, expiry, revocation, and deny-by-default', () async {
      final table = await dynSvc.createTable(
        warId: 'war_sec_1',
        kingdomNumber: 1205,
        name: 'جدول الخصم الأمني',
        tableType: DynamicTableType.opponent,
        columns: [
          DynamicTableColumnDef(
            id: 'col_gold',
            featureKey: 'gold_count',
            columnLabel: 'ذهب الخصم',
            displayOrder: 0,
            columnPermissions: {
              'users': {
                'player_auth': {
                  'can_view': true,
                  'can_insert': true,
                  'can_edit_own': true,
                  'can_edit_others': false,
                },
                'player_expired': {
                  'can_view': true,
                  'can_insert': true,
                  'expires_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
                },
                'player_revoked': {
                  'can_view': true,
                  'can_insert': true,
                  'revoked': true,
                },
                'player_denied': {
                  'can_view': true,
                  'can_insert': true,
                  'explicit_deny': true,
                },
              },
            },
          ),
          const DynamicTableColumnDef(
            id: 'col_march25',
            featureKey: 'march_speedup_25',
            columnLabel: 'تسريع 25%',
            displayOrder: 1,
          ),
        ],
      );

      // 1. Authorized coordinator inserts into any column
      final coordEntry = await dynSvc.submitOpponentCellEntry(
        warId: 'war_sec_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: table.id,
        columnId: 'col_march25',
        rawInputValue: 50,
        actorUserId: 'coord_1',
        actorName: 'المنسق',
        isCoordinatorOrManager: true,
        recordedAtUtc: now,
      );
      expect(coordEntry.canonicalValue, 50);

      // 2. Authorized player inserts into col_gold
      final pEntry = await dynSvc.submitOpponentCellEntry(
        warId: 'war_sec_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: table.id,
        columnId: 'col_gold',
        rawInputValue: 100,
        actorUserId: 'player_auth',
        actorName: 'لاعب مفوض',
        recordedAtUtc: now.add(const Duration(minutes: 2)),
      );
      expect(pEntry.canonicalValue, 100);

      // 3. Same player tries col_march25 (not authorized) => DENIED
      await expectLater(
        () => dynSvc.submitOpponentCellEntry(
          warId: 'war_sec_1',
          opponentId: 'opp_1',
          opponentName: 'خصم 1',
          tableId: table.id,
          columnId: 'col_march25',
          rawInputValue: 10,
          actorUserId: 'player_auth',
          actorName: 'لاعب مفوض',
          recordedAtUtc: now,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // 4. Unlisted player on col_march25 (empty editorUserIds => Deny by Default!) => DENIED
      await expectLater(
        () => dynSvc.submitOpponentCellEntry(
          warId: 'war_sec_1',
          opponentId: 'opp_1',
          opponentName: 'خصم 1',
          tableId: table.id,
          columnId: 'col_march25',
          rawInputValue: 10,
          actorUserId: 'ungranted_player',
          actorName: 'لاعب غير مفوض',
          recordedAtUtc: now,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // 5. Expired, revoked, and explicit_deny players => DENIED
      for (final badUid in ['player_expired', 'player_revoked', 'player_denied']) {
        await expectLater(
          () => dynSvc.submitOpponentCellEntry(
            warId: 'war_sec_1',
            opponentId: 'opp_1',
            opponentName: 'خصم 1',
            tableId: table.id,
            columnId: 'col_gold',
            rawInputValue: 20,
            actorUserId: badUid,
            actorName: badUid,
            recordedAtUtc: now,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      }

      // 6. player_auth can edit_own, but CANNOT edit_others (coordEntry)
      final ownFix = await dynSvc.submitOpponentCellEntry(
        warId: 'war_sec_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: table.id,
        columnId: 'col_gold',
        rawInputValue: 120,
        actorUserId: 'player_auth',
        actorName: 'لاعب مفوض',
        entryKind: 'correction',
        supersedesEntryId: pEntry.id,
        recordedAtUtc: now.add(const Duration(minutes: 3)),
      );
      expect(ownFix.canonicalValue, 120);

      await expectLater(
        () => dynSvc.submitOpponentCellEntry(
          warId: 'war_sec_1',
          opponentId: 'opp_1',
          opponentName: 'خصم 1',
          tableId: table.id,
          columnId: 'col_gold',
          rawInputValue: 999,
          actorUserId: 'player_auth',
          actorName: 'لاعب مفوض',
          entryKind: 'correction',
          supersedesEntryId: coordEntry.id,
          recordedAtUtc: now.add(const Duration(minutes: 4)),
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });
  });
}
