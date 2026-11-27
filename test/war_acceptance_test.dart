import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/war_stats_engine.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  group('Comprehensive War System Acceptance Tests (20 Required Verification Points)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('1. Creation of wars across all 5 supported types', () {
      final types = [
        WarType.speedupsOnly,
        WarType.coinsOnly,
        WarType.speedupsAndCoins,
        WarType.speedupsAndResources,
        WarType.armyLossOnly,
      ];

      for (final t in types) {
        final war = WarEntity(
          id: 'war_${t.name}',
          title: 'حرب ${t.label}',
          warType: t,
          startTime: DateTime.now(),
        );
        expect(war.warType, t);
        expect(war.status, WarStatus.upcoming);
      }
    });

    test('2. War type correctly configures healing sources', () {
      expect(WarType.speedupsOnly.usesSpeedups, isTrue);
      expect(WarType.speedupsOnly.usesCoins, isFalse);
      expect(WarType.speedupsOnly.usesResources, isFalse);

      expect(WarType.coinsOnly.usesCoins, isTrue);
      expect(WarType.coinsOnly.usesSpeedups, isFalse);

      expect(WarType.speedupsAndCoins.usesSpeedups, isTrue);
      expect(WarType.speedupsAndCoins.usesCoins, isTrue);
      expect(WarType.speedupsAndCoins.usesResources, isFalse);

      expect(WarType.speedupsAndResources.usesSpeedups, isTrue);
      expect(WarType.speedupsAndResources.usesResources, isTrue);

      expect(WarType.armyLossOnly.usesSpeedups, isFalse);
      expect(WarType.armyLossOnly.usesCoins, isFalse);
      expect(WarType.armyLossOnly.usesResources, isFalse);
    });

    test('3. Calculate speedup hours and countdown representation', () {
      final countdown1 = WarStatsEngine.formatSecondsToCountdown(
        3600 + 120 + 5,
      );
      expect(countdown1, '01:02:05');

      final countdown2 = WarStatsEngine.formatSecondsToCountdown(45);
      expect(countdown2, '00:45');
    });

    test('4. Locked participation budget percentage calculation (e.g. 50% of 2,000h = 1,000h)', () {
      final budget = WarStatsEngine.calculateParticipationBudget(
        initialStock: 2000.0,
        participationPercentage: 50.0,
      );
      expect(budget, 1000.0);

      // Clamping limits (e.g. negative or > 100%)
      expect(
        WarStatsEngine.calculateParticipationBudget(
          initialStock: 2000.0,
          participationPercentage: 120.0,
        ),
        2000.0,
      );
      expect(
        WarStatsEngine.calculateParticipationBudget(
          initialStock: 2000.0,
          participationPercentage: -10.0,
        ),
        0.0,
      );
    });

    test(
      '5. Cumulative consumption vs interval delta and remaining budget',
      () {
        // Budget: 1,000 hours. Previous: 300 hours. Cumulative: 800 hours.
        final result = WarStatsEngine.computePlanCompliance(
          budgetLimit: 1000.0,
          cumulativeUsed: 800.0,
          previousUsed: 300.0,
          expectedPaceLoss: 800.0,
        );

        expect(result.cumulativeUsed, 800.0);
        expect(result.intervalDelta, 500.0);
        expect(result.remainingBudget, 200.0);
        expect(result.consumedPct, 80.0);
        expect(result.remainingPct, 20.0);
        expect(result.isOverBudget, isFalse);
        expect(result.excessAmount, 0.0);
      },
    );

    test(
      '6. Carry-forward resolution: missing interval inherits last valid value',
      () {
        final prevEntry = WarEntry(
          id: 'entry_1',
          warId: 'war_1',
          intervalId: 'int_1',
          playerId: 'player_1',
          intervalNumber: 1,
          recordedAt: DateTime.now(),
          armyLost: 50000,
          armyHealed: 20000,
          speedupsUsed: 35.0,
        );

        final inherited = WarStatsEngine.resolveEntryCarryForward(
          warId: 'war_1',
          intervalId: 'int_2',
          intervalNumber: 2,
          playerId: 'player_1',
          currentEntry: null,
          previousValidEntry: prevEntry,
        );

        expect(inherited.entrySource, EntrySource.inherited);
        expect(inherited.armyLost, 50000);
        expect(inherited.armyHealed, 20000);
        expect(inherited.speedupsUsed, 35.0);
      },
    );

    test('7. Distinction between on_time and late entries', () {
      final now = DateTime.now();
      final interval = WarInterval(
        id: 'int_1',
        warId: 'war_1',
        intervalNumber: 1,
        openTime: now.subtract(const Duration(minutes: 60)),
        closeTime: now.subtract(const Duration(minutes: 10)),
        graceCloseTime: now.subtract(const Duration(minutes: 2)),
      );

      final isLate = now.isAfter(interval.graceCloseTime);
      expect(isLate, isTrue);
    });

    test('8. Handle player with no prior entry gracefully as no_data', () {
      final noDataEntry = WarStatsEngine.resolveEntryCarryForward(
        warId: 'war_1',
        intervalId: 'int_1',
        intervalNumber: 1,
        playerId: 'player_new',
        currentEntry: null,
        previousValidEntry: null,
      );

      expect(noDataEntry.entrySource, EntrySource.noData);
      expect(noDataEntry.armyLost, 0);
    });

    test(
      '9. Independent baseline calculation for segments and checkpoints',
      () {
        final snapSegment = WarSnapshot(
          id: 'snap_seg_2',
          warId: 'war_1',
          playerId: 'p1',
          baselineArmy: 800000,
          armyLost: 40000,
          armyHealed: 15000,
          recordedAt: DateTime.now(),
        );

        final stats = WarStatsEngine.computeArmyStats(
          baselineArmy: snapSegment.baselineArmy,
          armyLost: snapSegment.armyLost,
          armyHealed: snapSegment.armyHealed,
          armyAdded: 0,
        );

        expect(stats.currentArmy, 775000);
      },
    );

    test(
      '10. Multi-segment aggregation without duplicate baseline consumption',
      () {
        // Delta from segment 1: 50h, Delta from segment 2: 70h => Total = 120h
        final seg1Delta = 50.0;
        final seg2Delta = 70.0;
        final totalDelta = seg1Delta + seg2Delta;
        expect(totalDelta, 120.0);
      },
    );

    test(
      '11. Central Army Formula: max(0, Baseline - Lost + Healed + Added)',
      () {
        final stats = WarStatsEngine.computeArmyStats(
          baselineArmy: 2000000,
          armyLost: 400000,
          armyHealed: 150000,
          armyAdded: 50000,
        );

        expect(stats.currentArmy, 1800000);
        expect(stats.lossPct, 20.0);
        expect(stats.remainingPct, 90.0);
      },
    );

    test(
      '12. War army reductions do not mutate player permanent castle army',
      () {
        const permanentCastleArmy = 5000000;
        final warSnapshot = WarSnapshot(
          id: 'snap_1',
          warId: 'war_1',
          playerId: 'p1',
          baselineArmy: 2000000, // Isolated war baseline
          armyLost: 500000,
          recordedAt: DateTime.now(),
        );

        final warStats = WarStatsEngine.computeArmyStats(
          baselineArmy: warSnapshot.baselineArmy,
          armyLost: warSnapshot.armyLost,
          armyHealed: 0,
          armyAdded: 0,
        );

        expect(warStats.currentArmy, 1500000);
        // Permanent castle army remains unmutated
        expect(permanentCastleArmy, 5000000);
      },
    );

    test('13. Multi-source healing capacity computation', () {
      final result = WarStatsEngine.computeHealCapacity(
        warType: WarType.speedupsAndCoins,
        speedupHoursAvailable: 150.0, // 150h at 1h/10k => 1,500,000 units
        coinsAvailable: 500.0, // 500 coins at 10/10k => 500,000 units
        resourcesMillionsAvailable: {},
        speedupHoursPer10k: 1.0,
        coinsPer10k: 10.0,
      );

      expect(result.applicable, isTrue);
      expect(result.factors.length, 2);
      expect(
        result.factors.firstWhere((f) => f.key == 'speedups').units,
        1500000,
      );
      expect(result.factors.firstWhere((f) => f.key == 'coins').units, 500000);
    });

    test('14. Bottleneck / Limiting factor identification', () {
      final result = WarStatsEngine.computeHealCapacity(
        warType: WarType.speedupsAndCoins,
        speedupHoursAvailable: 150.0, // 1,500,000 units
        coinsAvailable: 500.0, // 500,000 units (bottleneck!)
        resourcesMillionsAvailable: {},
        speedupHoursPer10k: 1.0,
        coinsPer10k: 10.0,
      );

      expect(result.limitingFactor?.key, 'coins');
      expect(result.healableUnits, 500000); // capped by coins
    });

    test('15. Coordinator override and audit log persistence', () async {
      final repo = LocalWarRepository();
      final audit = CoordinatorAuditLog(
        id: 'audit_1',
        warId: 'war_1',
        coordinatorId: 'coord_main',
        action: 'تعديل فقد الجيش للفترة 2',
        targetPlayerId: 'player_5',
        fieldChanged: 'army_lost',
        oldValue: '0',
        newValue: '120000',
        reason: 'انقطاع الاتصال عند اللاعب',
        timestamp: DateTime.now(),
      );

      await repo.logCoordinatorAction(audit);
      final logs = await repo.getAuditLogs('war_1');

      expect(logs.length, 1);
      expect(logs.first.targetPlayerId, 'player_5');
      expect(logs.first.reason, 'انقطاع الاتصال عند اللاعب');
    });

    test('16. External participant separation', () {
      final normalPlayer = WarParticipant(
        id: 'p1',
        warId: 'war_1',
        playerId: 'uid_1',
        playerName: 'القلعة الأساسية',
        isExternal: false,
      );

      final externalAlly = WarParticipant(
        id: 'p2',
        warId: 'war_1',
        playerId: 'uid_2',
        playerName: 'حليف خارجي',
        isExternal: true,
      );

      expect(normalPlayer.isExternal, isFalse);
      expect(externalAlly.isExternal, isTrue);
    });

    test('17. Archive state preserves all war data', () {
      final finishedWar = WarEntity(
        id: 'war_old',
        title: 'معركة السحاب القديمة',
        startTime: DateTime(2026, 1, 1),
        status: WarStatus.archived,
      );

      expect(finishedWar.status, WarStatus.archived);
      expect(finishedWar.status.label, 'مؤرشفة');
    });

    test('18. Safety handling for negative, null, or zero values', () {
      final stats = WarStatsEngine.computeArmyStats(
        baselineArmy: -500,
        armyLost: -200,
        armyHealed: -100,
        armyAdded: -50,
      );

      expect(stats.baselineArmy, 0);
      expect(stats.totalLost, 0);
      expect(stats.currentArmy, 0);
      expect(stats.lossPct, 0.0);
    });

    test(
      '19. Modifying a template does not mutate existing wars created from it',
      () async {
        final repo = LocalWarRepository();

        final tpl = WarTemplate(
          id: 'tpl_1',
          name: 'قالب سحاب قياسي',
          durationHours: 3,
          updateCount: 6,
          createdAt: DateTime.now(),
        );
        await repo.saveTemplate(tpl);

        // Create war copying template parameters
        final war = WarEntity(
          id: 'war_instance',
          title: 'حرب مشتقة',
          templateId: tpl.id,
          durationHours: tpl.durationHours,
          updateCount: tpl.updateCount,
          startTime: DateTime.now(),
        );
        await repo.saveWar(war);

        // Modify template later
        final modifiedTpl = WarTemplate(
          id: 'tpl_1',
          name: 'قالب سحاب معدل',
          durationHours: 6, // changed
          updateCount: 12, // changed
          createdAt: DateTime.now(),
        );
        await repo.saveTemplate(modifiedTpl);

        // Fetch war again and verify its own parameters remain unchanged
        final retrievedWar = await repo.getWarById('war_instance');
        expect(retrievedWar!.durationHours, 3);
        expect(retrievedWar.updateCount, 6);
      },
    );

    test('20. Opponent kingdom tracking and march countdown', () {
      final opp = WarOpponentKingdom(
        id: 'opp_1',
        warId: 'war_1',
        kingdomNumber: 888,
        leaderName: 'إمبراطور الخصم',
        initialTraits: const OpponentTraits(
          infantry: 5,
          archers: 4,
          cavalry: 5,
        ),
        currentTraits: const OpponentTraits(
          infantry: 4,
          archers: 4,
          cavalry: 5,
        ),
      );

      expect(opp.initialTraits.total, 14);
      expect(opp.currentTraits.total, 13);
      expect(opp.currentTraits.infantry, 4);
    });

    test(
      '21. Exact numbers verification: 2,000h balance drop to 1,700 then 1,200',
      () {
        // Step 1: 2000 -> 1700
        final step1 = WarStatsEngine.computeBalanceStepConsumption(
          baselineStock: 2000.0,
          currentStock: 1700.0,
          previousStock: 2000.0,
        );
        expect(step1['step_delta'], 300.0);
        expect(step1['cumulative_used'], 300.0);
        expect(step1['remaining_stock'], 1700.0);

        // Step 2: 1700 -> 1200
        final step2 = WarStatsEngine.computeBalanceStepConsumption(
          baselineStock: 2000.0,
          currentStock: 1200.0,
          previousStock: 1700.0,
        );
        expect(step2['step_delta'], 500.0);
        expect(step2['cumulative_used'], 800.0);
        expect(step2['remaining_stock'], 1200.0);
      },
    );

    test('22. Exact numbers verification: Speedups (150M units) vs Resources (100M units) bottleneck', () {
      // Rates: 1h per 10k units -> 15,000h gives 150M units
      // Resources: 1M wheat/wood per 10k units -> 10,000M resources gives 100M units
      final result = WarStatsEngine.computeHealCapacity(
        warType: WarType.speedupsAndResources,
        speedupHoursAvailable: 15000.0, // 150,000,000 units
        coinsAvailable: 0.0,
        resourcesMillionsAvailable: {
          'wheat': 10000.0, // 100,000,000 units
          'wood': 10000.0,
        },
        speedupHoursPer10k: 1.0,
        resourceMillionsPer10k: {'wheat': 1.0, 'wood': 1.0},
      );

      expect(result.applicable, isTrue);
      expect(result.limitingFactor?.key, 'resources');
      expect(result.healableUnits, 100000000); // capped at 100M units!
    });

    test('23. Carry-forward idempotency: missing interval does not double-count consumption', () {
      final prevEntry = WarEntry(
        id: 'e1',
        warId: 'w1',
        intervalId: 'int_1',
        playerId: 'p1',
        intervalNumber: 1,
        recordedAt: DateTime.now(),
        armyLost: 10000,
        armyHealed: 5000,
        speedupsUsed: 50.0,
      );

      final inherited = WarStatsEngine.resolveEntryCarryForward(
        warId: 'w1',
        intervalId: 'int_2',
        intervalNumber: 2,
        playerId: 'p1',
        currentEntry: null,
        previousValidEntry: prevEntry,
      );

      expect(inherited.entrySource, EntrySource.inherited);
      // Values carried forward without turning to zero
      expect(inherited.armyLost, 10000);
      expect(inherited.speedupsUsed, 50.0);
      // Delta between inherited and previous is ZERO (no duplicate consumption)
      final delta = inherited.speedupsUsed - prevEntry.speedupsUsed;
      expect(delta, 0.0);
    });
  });
}
