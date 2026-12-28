import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/demo_data_seed_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Only the selected coordinator sees explicitly shared zero power',
    () async {
      SharedPreferences.setMockInitialValues({});
      final p = await DemoDataSeedService.openPlayer(2);
      await LocalPlayerProfileRepository(scopedUserId: p.id).saveProfile(
        p.copyWith(customFields: {'power_entered': true}, combatPower: 0),
        userId: p.id,
        kingdomNumber: 9901,
      );
      await SupabaseAuthService.instance.applyDemoSession(
        UserSessionState(
          userId: p.id,
          email: 'demo@example.invalid',
          accountStatus: AccountStatus.active,
          rawRoles: const ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );
      await ActiveKingdomService.instance.setDemoKingdomContext(9901);
      final service = UnifiedFeatureService.instance;
      final roster = await DemoDataSeedService.roster();
      double? power(String viewer) => service
          .getCoordinatorOverviewForFeature(
            coordinatorUserId: viewer,
            coordinatorRole: AppRole.coordinator,
            kingdomNumber: 9901,
            featureKey: 'combat_power',
            kingdomPlayers: roster,
          )[1]
          .canonicalValue;
      expect(power('demo_coordinator'), isNull);
      await DemoDataSeedService.setSharing(true);
      expect(power('demo_coordinator'), 0);
      expect(power('other'), isNull);
      service.clearForTesting();
      await DemoDataSeedService.restoreSharing(roster);
      expect(power('demo_coordinator'), 0);
      await DemoDataSeedService.setSharing(false);
      expect(power('demo_coordinator'), isNull);
      await SupabaseAuthService.instance.signOut();
    },
  );
  test('Demo identities survive resizing without copying profiles', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await DemoDataSeedService.openPlayer(2);
    expect(p.id, 'DEMO-1002');
    await LocalPlayerProfileRepository(scopedUserId: p.id).saveProfile(
      p.copyWith(playerName: 'الثاني'),
      userId: p.id,
      kingdomNumber: 9901,
    );
    await DemoDataSeedService.setCount(300);
    final roster = await DemoDataSeedService.roster();
    expect(roster.map((p) => p.userId).toSet(), hasLength(300));
    expect(roster[1].name, 'الثاني');
    expect(
      (await DemoDataSeedService.openPlayer(3)).playerName,
      isNot('الثاني'),
    );
    await DemoDataSeedService.setCount(3);
    expect((await DemoDataSeedService.openPlayer(2)).playerName, 'الثاني');
  });
  test('March survives round trip and changes preserve launch time', () {
    final now = DateTime.utc(2026, 12, 27);
    const opp = WarOpponentKingdom(
      id: 'a',
      warId: 'w',
      kingdomNumber: 1,
      leaderName: 'a',
    );
    final m = opp.changeMarch(now: now, actor: 'c', seconds: 100);
    final updated = WarOpponentKingdom.fromMap(m.toMap()).changeMarch(
      now: now.add(const Duration(seconds: 40)),
      actor: 'c',
      seconds: -10,
    );
    expect(updated.marchStartTime, now);
    expect(updated.marchArrivalTime, now.add(const Duration(seconds: 90)));
    expect(updated.marchHistory, hasLength(2));
    expect(updated.marchStatus, MarchStatus.marching);
    expect(
      () => updated.changeMarch(now: now, actor: 'c', seconds: -100),
      throwsArgumentError,
    );
  });
}
