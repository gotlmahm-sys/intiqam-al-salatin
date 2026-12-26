import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/war_stats_engine.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  group('Phase D: WarStatsEngine & War Lifecycle Tests', () {
    setUp(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord_test_user',
        email: 'coord@kingdom.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
      SharedPreferences.setMockInitialValues({});
    });

    test('1. Central Army Formula: Current = max(0, Baseline - Lost + Healed + Added)', () {
      // Baseline 1,000,000, Lost 300,000, Healed 100,000, Added 50,000
      // Current = 1,000,000 - 300,000 + 100,000 + 50,000 = 850,000
      final stats = WarStatsEngine.computeArmyStats(
        baselineArmy: 1000000,
        armyLost: 300000,
        armyHealed: 100000,
        armyAdded: 50000,
      );

      expect(stats.currentArmy, 850000);
      expect(stats.lossPct, 30.0);
      expect(stats.remainingPct, 85.0);
    });

    test('2. Safety bounds: Clamping to 0 when losses exceed baseline and additions', () {
      final stats = WarStatsEngine.computeArmyStats(
        baselineArmy: 50000,
        armyLost: 80000,
        armyHealed: 0,
        armyAdded: 0,
      );

      expect(stats.currentArmy, 0);
      expect(stats.lossPct, 160.0);
      expect(stats.remainingPct, 0.0);
    });

    test('3. Pace evaluation: compareToPlan thresholds (95% - 105%)', () {
      // هدف الفقد: 10,000
      // 10,200 ضمن الخطة (102%)
      expect(
        WarStatsEngine.compareToPlan(actualLost: 10200, expectedLost: 10000),
        PaceEvaluation.onPlan,
      );

      // 11,000 تجاوز الخطة (110% > 105%)
      expect(
        WarStatsEngine.compareToPlan(actualLost: 11000, expectedLost: 10000),
        PaceEvaluation.above,
      );

      // 9,000 أقل من الخطة (90% < 95%)
      expect(
        WarStatsEngine.compareToPlan(actualLost: 9000, expectedLost: 10000),
        PaceEvaluation.below,
      );
    });

    test('4. Snapshot delta calculation', () {
      final snap1 = WarSnapshot(
        id: 's1',
        warId: 'war1',
        playerId: 'p1',
        baselineArmy: 500000,
        armyLost: 50000,
        armyHealed: 20000,
        armyAdded: 0,
        recordedAt: DateTime.now().subtract(const Duration(hours: 2)),
      );

      final snap2 = WarSnapshot(
        id: 's2',
        warId: 'war1',
        playerId: 'p1',
        baselineArmy: 500000,
        armyLost: 120000,
        armyHealed: 60000,
        armyAdded: 10000,
        recordedAt: DateTime.now(),
      );

      final delta = WarStatsEngine.computeSnapshotDelta(
        previous: snap1,
        current: snap2,
      );

      expect(delta['lost_delta'], 70000);
      expect(delta['healed_delta'], 40000);
      expect(delta['added_delta'], 10000);
    });

    test(
      '5. LocalWarRepository saves and retrieves wars and snapshots',
      () async {
        final repo = LocalWarRepository();

        final war = WarEntity(
          id: 'war_test_1',
          title: 'معركة الصحراء الكبرى',
          warType: WarType.speedupsAndCoins,
          status: WarStatus.active,
          opponentKingdomNumber: 1540,
          startTime: DateTime.now(),
          entryMode: EntryMode.duringInterval,
          baselineArmyTotal: 15000000,
        );

        await repo.saveWar(war);

        final list = await repo.getWars();
        expect(list.length, 1);
        expect(list.first.title, 'معركة الصحراء الكبرى');
        expect(list.first.status, WarStatus.active);
        expect(list.first.warType, WarType.speedupsAndCoins);

        final snapshot = WarSnapshot(
          id: 'snap_test_1',
          warId: 'war_test_1',
          playerId: 'player_1',
          baselineArmy: 1200000,
          armyLost: 150000,
          armyHealed: 50000,
          armyAdded: 0,
          recordedAt: DateTime.now(),
          isVerified: true,
        );

        await repo.saveSnapshot(snapshot);

        final snapshots = await repo.getSnapshots('war_test_1');
        expect(snapshots.length, 1);
        expect(snapshots.first.id, 'snap_test_1');
        expect(snapshots.first.armyLost, 150000);
      },
    );
  });
}
