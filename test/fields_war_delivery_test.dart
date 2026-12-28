import 'package:flutter/material.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/services/war_operations_hub_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/demo_data_seed_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Scoped grants, revocation and stale settlement review', () async {
    final p = await DemoDataSeedService.openPlayer(2);
    final repo = LocalPlayerProfileRepository(scopedUserId: p.id);
    await SupabaseAuthService.instance.applyDemoSession(
      UserSessionState(
        userId: p.id,
        email: 'player@example.invalid',
        primaryRole: AppRole.player,
        accountStatus: AccountStatus.active,
        isOwner: false,
        rawRoles: const ['player'],
      ),
    );
    await ActiveKingdomService.instance.setDemoKingdomContext(9901);
    await repo.saveProfile(
      p.copyWith(
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(directSet: true, bag: 12),
        ),
      ),
      userId: p.id,
      kingdomNumber: 9901,
    );
    await expectLater(
      DemoDataSeedService.saveFields('demo_player', {'wheat_bag'}),
      throwsStateError,
    );
    await DemoDataSeedService.saveFields(p.id, {'wheat_direct'});
    double? read(String field) => UnifiedFeatureService.instance
        .getCoordinatorOverviewForFeature(
          coordinatorUserId: 'demo_coordinator',
          coordinatorRole: AppRole.coordinator,
          kingdomNumber: 9901,
          featureKey: field,
          kingdomPlayers: [(userId: p.id, name: p.playerName)],
        )
        .single
        .canonicalValue;
    expect(read('wheat_direct'), 0);
    expect(read('wheat_bag'), isNull);
    await DemoDataSeedService.saveFields(p.id, {'wheat_bag'});
    expect(read('wheat_direct'), isNull);
    expect(read('wheat_bag'), 12);
    final hub = WarOperationsHubService.instance;
    await expectLater(
      hub.confirmAndSettlePlayerArmy(
        warId: 'review',
        playerUserId: p.id,
        kingdomNumber: 9901,
        idempotencyKey: 'review',
        warEndedAtUtc: DateTime.now(),
        reviewedAt: DateTime.utc(2001),
        forceOverwriteConflict: true,
        finalConfirmedTroops: const CastleTroopInventory(),
        profileRepo: repo,
      ),
      throwsStateError,
    );
    expect(await hub.settledPlayers('review'), isEmpty);
    await SupabaseAuthService.instance.signOut();
  });
  test(
    'Separate direct zero and missing bag, preserve roster schema after reload',
    () async {
      final p = PlayerProfile(
        id: 'p',
        updatedAt: DateTime.now(),
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(directSet: true),
        ),
      );
      expect(DemoDataSeedService.readField(p, 'wheat_direct'), 0);
      expect(DemoDataSeedService.readField(p, 'wheat_bag'), isNull);
      final tables = DynamicWarTablesService.instance;
      await tables.saveRosterTemplate(
        warId: 'w',
        kingdom: 9901,
        name: 'test',
        ids: ['p'],
        keys: ['wheat_direct', 'combat_power'],
      );
      final id = tables.tables.first.id;
      await tables.saveRosterTemplate(
        warId: 'w',
        kingdom: 9901,
        name: 'edit',
        ids: ['p', 'q'],
        keys: ['combat_power', 'wheat_direct'],
        editId: id,
      );
      await tables.hydrate(warId: 'w', kingdomNumber: 9901);
      final t = tables.tables.firstWhere((t) => t.id == id);
      expect(t.playerIds, ['p', 'q']);
      expect(t.columns.first.featureKey, 'combat_power');
      expect(t.schemaVersion, 2);
    },
  );
  test('March updates preserve estimate and group', () {
    final o = WarOpponentKingdom.fromMap(
      const WarOpponentKingdom(
        id: 'o',
        warId: 'w',
        leaderName: 'n',
        kingdomNumber: 1,
        estimates: [
          {'group': 'g', 'army': 0},
        ],
      ).toMap(),
    );
    final m = o.changeMarch(
      now: DateTime.now().toUtc(),
      actor: 'c',
      seconds: 40,
    );
    expect(m.opponentGroup, 'g');
    expect(m.estimates.single['army'], 0);
  });
  testWidgets('Army save keeps legacy tiers and stored units separate', (
    tester,
  ) async {
    CastleTroopInventory? saved;
    Map<String, dynamic>? stored;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerArmySection(
            troops: const CastleTroopInventory(
              infantryByTier: {'t10': 17, 't12': 40, 'super12': 0},
            ),
            stored: const {'مشاة/مدرع': 12},
            onSave: (v) async {},
            onSaveWithStored: (v, b) async {
              saved = v;
              stored = b;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final save = find.byKey(const Key('save_army_btn'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved?.infantryByTier, {'t10': 17, 't12': 40, 'super12': 0});
    expect(saved?.totalTroops, 57);
    expect(stored?['مشاة/مدرع'], 12);
  });
}
