import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/war/services/coordinator_query_engine.dart';

void main() {
  group('Phase 4: CoordinatorQueryEngine (300 players, temporal, templates, compare)', () {
    test('B12/B13/B14: as-of query strictly ignores future snapshots and tracks missing', () {
      final t0 = DateTime.utc(2026, 12, 28, 12, 0);
      final t2 = DateTime.utc(2026, 12, 28, 14, 0);
      final t4 = DateTime.utc(2026, 12, 28, 16, 0);

      final snaps = [
        WarMetricSnapshot(
          playerId: 'p1',
          playerName: 'لاعب 1',
          recordedAtUtc: t0,
          metrics: {'inf_super12': 100000},
        ),
        WarMetricSnapshot(
          playerId: 'p1',
          playerName: 'لاعب 1',
          recordedAtUtc: t4, // مستقبلية بالنسبة لـ t2
          metrics: {'inf_super12': 50000},
        ),
        WarMetricSnapshot(
          playerId: 'p2',
          playerName: 'لاعب 2',
          recordedAtUtc: t2,
          metrics: {'inf_super12': null}, // مفقود وليس صفراً
        ),
      ];

      final res = CoordinatorQueryEngine.executeQuery(
        allAuthorizedPlayerIds: {'p1', 'p2', 'p3'},
        groupMembers: const {},
        allSnapshots: snaps,
        template: LinkedCoordinatorTemplate(
          id: 'tpl_1',
          name: 'فحص زمني',
          players: const PlayerSelectionTemplate(id: 'pl1', name: 'الكل'),
          data: const DataFieldsTemplate(
            id: 'd1',
            name: 'مشاة خارق 12',
            fieldKeys: ['inf_super12'],
          ),
          stats: StatsQueryTemplate(
            id: 's1',
            name: 'بعد ساعتين',
            asOfUtc: t2,
          ),
          display: const DisplayLayoutTemplate(id: 'l1', name: 'افتراضي'),
        ),
      );

      // p1 يأخذ 100000 (من t0) وليس 50000 (من t4 المستقبلية)
      final p1 = res.resolvedPlayers.firstWhere((e) => e.playerId == 'p1');
      expect(p1.metrics['inf_super12'], 100000);
      expect(res.playersWithMissingSnapshot, 1); // p3 بدون أي لقطة
      expect(res.aggregations['inf_super12']!.availableCount, 1);
      expect(res.aggregations['inf_super12']!.missingCount, 1);
      expect(res.aggregations['inf_super12']!.sum, 100000);
    });

    test('B15/B16-B21: overlapping groups never double-count a player & project only requested fields', () {
      final tNow = DateTime.utc(2026, 12, 28, 15, 0);
      final snaps = [
        WarMetricSnapshot(
          playerId: 'p1',
          playerName: 'أحمد',
          recordedAtUtc: tNow,
          metrics: {'inf_gilded': 50000, 'inf_super12': 100000, 'wheat_secret': 9999999},
          isSuperAvailable: true,
        ),
        WarMetricSnapshot(
          playerId: 'p2',
          playerName: 'خالد',
          recordedAtUtc: tNow,
          metrics: {'inf_gilded': 30000, 'inf_super12': 80000, 'wheat_secret': 8888888},
          isSuperAvailable: false,
        ),
      ];

      final res = CoordinatorQueryEngine.executeQuery(
        allAuthorizedPlayerIds: {'p1', 'p2'},
        groupMembers: {
          'g_attack': {'p1', 'p2'},
          'g_support': {'p1'}, // p1 متكرر في المجموعتين
        },
        allSnapshots: snaps,
        template: const LinkedCoordinatorTemplate(
          id: 'tpl_overlap',
          name: 'تداخل المجموعات',
          players: PlayerSelectionTemplate(
            id: 'pl_overlap',
            name: 'هجوم + دعم',
            includedGroupIds: {'g_attack', 'g_support'},
          ),
          data: DataFieldsTemplate(
            id: 'd_only_two',
            name: 'مذهب وخارق',
            fieldKeys: ['inf_gilded', 'inf_super12'],
          ),
          stats: StatsQueryTemplate(id: 's_sum', name: 'مجموع'),
          display: DisplayLayoutTemplate(id: 'l_default', name: 'افتراضي'),
        ),
      );

      expect(res.totalMatchedPlayers, 2); // لم يُحسب p1 مرتين
      expect(res.aggregations['inf_gilded']!.sum, 80000);
      expect(res.aggregations['inf_super12']!.sum, 180000);
      // لا يُحمل الحقل غير المطلوب inside projection
      expect(res.resolvedPlayers.first.metrics.containsKey('wheat_secret'), isFalse);
    });

    test('B24/B25: comparison engine keeps missing as null and distinguishes estimated values', () {
      final rows = CoordinatorQueryEngine.compareMetrics(
        fieldKeys: const ['inf_gilded', 'march', 'missing_field'],
        leftMetrics: const {'inf_gilded': 120000, 'march': 250000, 'missing_field': null},
        rightMetrics: const {'inf_gilded': 100000, 'march': 200000, 'missing_field': 50000},
        rightEstimated: true,
        includeOptionalPct: true,
      );

      expect(rows[0].numericDelta, 20000);
      expect(rows[0].optionalPctDelta, closeTo(20.0, 0.01));
      expect(rows[0].rightEstimated, isTrue);
      expect(rows[2].leftValue, isNull);
      expect(rows[2].numericDelta, isNull);
    });

    test('B06: 300-player multi-snapshot query executes in milliseconds', () {
      final authIds = <String>{};
      final snaps = <WarMetricSnapshot>[];
      final base = DateTime.utc(2026, 12, 28, 12, 0);

      for (var i = 0; i < 300; i++) {
        final pid = 'player_$i';
        authIds.add(pid);
        for (var h = 0; h < 4; h++) {
          snaps.add(
            WarMetricSnapshot(
              playerId: pid,
              playerName: 'لاعب $i',
              recordedAtUtc: base.add(Duration(hours: h)),
              metrics: {
                'inf_gilded': 10000.0 + i * 100 - h * 500,
                'inf_armored': 20000.0 + i * 50,
                'inf_super12': 100000.0 + i * 200 - h * 1000,
                'march': 150000.0 + i * 100,
              },
              isSuperAvailable: i % 3 == 0,
            ),
          );
        }
      }

      final res = CoordinatorQueryEngine.executeQuery(
        allAuthorizedPlayerIds: authIds,
        groupMembers: {'all_attack': authIds.take(150).toSet()},
        allSnapshots: snaps,
        template: LinkedCoordinatorTemplate(
          id: 'tpl_300',
          name: 'استعلام 300 لاعب',
          players: const PlayerSelectionTemplate(id: 'pl_300', name: 'الكل'),
          data: const DataFieldsTemplate(
            id: 'd_300',
            name: 'مشاة',
            fieldKeys: ['inf_gilded', 'inf_armored', 'inf_super12', 'march'],
          ),
          stats: StatsQueryTemplate(
            id: 's_300',
            name: 'بعد ساعتين',
            asOfUtc: base.add(const Duration(hours: 2)),
          ),
          display: const DisplayLayoutTemplate(
            id: 'l_300',
            name: 'فرز حسب خارق 12',
            sortByKey: 'inf_super12',
            sortDescending: true,
          ),
        ),
      );

      // ignore: avoid_print
      print('300_PLAYER_QUERY_MS: ${(res.elapsedMicroseconds / 1000).toStringAsFixed(2)} ms (1200 snapshots)');
      expect(res.totalMatchedPlayers, 300);
      expect(res.elapsedMicroseconds, lessThan(250000)); // < 250ms
    });
  });
}
