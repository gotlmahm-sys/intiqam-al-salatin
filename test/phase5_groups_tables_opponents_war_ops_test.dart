import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/services/inventory_snapshot_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  test('1. DynamicWarTablesService & UnifiedFeatureService enforce coordinator permissions without zeroing blocked data', () async {
    final svc = UnifiedFeatureService.instance..clearForTesting();
    final dyn = DynamicWarTablesService.instance..clearForTesting();

    await svc.upsertFeatureValue(
      actorUserId: 'p1',
      actorName: 'قلعة 1',
      actorRole: AppRole.player,
      actorKingdomNumber: 1001,
      ownerUserId: 'p1',
      ownerName: 'قلعة 1',
      ownerKingdomNumber: 1001,
      featureKey: 'player_castle',
      rawInputValue: 35,
    );
    await svc.grantAccess(
      ownerUserId: 'p1',
      ownerName: 'قلعة 1',
      granteeUserId: 'coord_1',
      granteeName: 'منسق',
      kingdomNumber: 1001,
      featureKey: 'player_castle',
      canView: true,
    );

    final castleOverview = svc.getCoordinatorOverviewForFeature(
      coordinatorUserId: 'coord_1',
      coordinatorRole: AppRole.coordinator,
      kingdomNumber: 1001,
      featureKey: 'player_castle',
      kingdomPlayers: const [
        (userId: 'p1', name: 'قلعة 1'),
        (userId: 'p2', name: 'قلعة 2'),
      ],
    );
    final byId = {for (final s in castleOverview) s.playerUserId: s};
    expect(byId['p1']!.state, CoordinatorAccessState.allowed);
    expect(byId['p1']!.canonicalValue, 35);
    expect(byId['p2']!.state, CoordinatorAccessState.notAllowed);
    expect(byId['p2']!.canonicalValue, isNull);

    final tbl = await dyn.createTable(
      warId: 'war_1',
      kingdomNumber: 1001,
      name: 'جدول الجاهزية',
      tableType: DynamicTableType.kingdom,
      columns: const [
        DynamicTableColumnDef(
          id: 'c1',
          featureKey: 'player_troops',
          columnLabel: 'الجيش',
          displayOrder: 0,
        ),
      ],
    );
    expect(dyn.visibleColumnsForActor(table: tbl, actorUserId: 'asst_1'), isEmpty);

    // Out-of-war snapshot service remains isolated
    final snaps = InventorySnapshotService.instance..clearForTesting();
    expect(snaps.getSnapshotsForUser('p1'), isEmpty);
  });
}
