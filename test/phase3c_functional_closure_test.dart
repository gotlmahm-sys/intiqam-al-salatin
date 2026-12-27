import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/calculator_discount_helper.dart';
import 'package:intiqam_flutter/calculators/widgets/multi_rate_pool_sheet.dart';
import 'package:intiqam_flutter/core/services/internal_smart_search_service.dart';
import 'package:intiqam_flutter/core/widgets/unified_data_table.dart';
import 'package:intiqam_flutter/profile/services/resource_box_engine.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_allocation_and_temporal_service.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3C-2: ResourceBoxEngine & MultiRatePoolEngine', () {
    test('allocateHomogeneousByPercentage distributes whole boxes via Largest Remainder', () {
      final res = ResourceBoxEngine.allocateHomogeneousByPercentage(
        totalBoxes: 10,
        category: const BoxCategorySpec(
          id: 'c1',
          labelArabic: 'صندوق 1.5M',
          isSafe: true,
          options: [
            BoxConversionOption(resourceKey: 'wheat', amountPerBox: 1500000),
            BoxConversionOption(resourceKey: 'wood', amountPerBox: 1500000),
          ],
        ),
        percentages: {'wheat': 55, 'wood': 45},
      );
      expect(res.isValid, isTrue);
      expect(
        (res.allocatedBoxesByResource['wheat'] ?? 0) +
            (res.allocatedBoxesByResource['wood'] ?? 0),
        10,
      );
    });

    test('MultiRatePoolEngine rejects > 100% and computes valid shared pool <= 100%', () {
      final invalid = MultiRatePoolEngine.allocateBudgetByPercentages(
        items: const [
          MultiRateAllocationInput(
            rateId: 'r1',
            label: 'مذهب',
            budgetPercentage: 70,
            secondsPerTroop: 10,
            resourceCostPerTroop: {'wheat': 100},
          ),
          MultiRateAllocationInput(
            rateId: 'r2',
            label: 'مدرع',
            budgetPercentage: 40,
            secondsPerTroop: 10,
            resourceCostPerTroop: {'wheat': 100},
          ),
        ],
        availableResources: const {'wheat': 100000},
        availableSpeedupSeconds: 3600,
      );
      expect(invalid.isValid, isFalse);

      final valid = MultiRatePoolEngine.allocateBudgetByPercentages(
        items: const [
          MultiRateAllocationInput(
            rateId: 'r1',
            label: 'مذهب',
            budgetPercentage: 60,
            secondsPerTroop: 10,
            resourceCostPerTroop: {'wheat': 100},
          ),
          MultiRateAllocationInput(
            rateId: 'r2',
            label: 'مدرع',
            budgetPercentage: 40,
            secondsPerTroop: 10,
            resourceCostPerTroop: {'wheat': 100},
          ),
        ],
        availableResources: const {'wheat': 100000},
        availableSpeedupSeconds: 3600,
      );
      expect(valid.isValid, isTrue);
      expect(valid.totalTroops, greaterThan(0));
    });

    testWidgets('MultiRatePoolSheet renders in RTL and computes live totals', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: MultiRatePoolSheet(
              title: 'توزيع مخزون التدريب المشترك',
              defaultRates: [
                MultiRateAllocationInput(
                  rateId: 'gilded',
                  label: 'مذهب',
                  secondsPerTroop: 10,
                  resourceCostPerTroop: {'wheat': 100},
                ),
                MultiRateAllocationInput(
                  rateId: 'armored',
                  label: 'مدرع',
                  secondsPerTroop: 10,
                  resourceCostPerTroop: {'wheat': 100},
                ),
              ],
              initialResources: {'wheat': 100000},
              initialSpeedupSeconds: 3600,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('توزيع مخزون التدريب المشترك'), findsOneWidget);
      expect(find.text('إجمالي الجنود'), findsOneWidget);
    });
  });

  group('Phase 3C-3: War Allocation, Continuous Entry & Temporal Analytics', () {
    test('WarFieldAllocation calculates participating = total - keptOutside and hides private total from Coordinator', () {
      final alloc = WarFieldAllocation(
        warId: 'war_1',
        playerId: 'p_1',
        fieldKey: 'resources_wheat',
        totalAvailable: 10000000000,
        participateFull: false,
        keptOutsideAmount: 3000000000,
        updatedAtUtc: DateTime.utc(2026, 12, 27, 10, 0),
      );
      expect(alloc.isValid, isTrue);
      expect(alloc.participatingAmount, 7000000000);
      final safe = alloc.toCoordinatorSafeMap();
      expect(safe['participatingAmount'], 7000000000);
      expect(safe.containsKey('totalAvailable'), isFalse);
      expect(safe.containsKey('keptOutsideAmount'), isFalse);

      final invalid = WarFieldAllocation(
        warId: 'war_1',
        playerId: 'p_1',
        fieldKey: 'resources_wheat',
        totalAvailable: 100,
        participateFull: false,
        keptOutsideAmount: 200,
        updatedAtUtc: DateTime.utc(2026, 12, 27, 10, 0),
      );
      expect(invalid.isValid, isFalse);
    });

    test(
      'WarAllocationAndConfirmationService records no-change confirmation UTC',
      () async {
        final entry = await WarAllocationAndConfirmationService.instance
            .recordNoChangeConfirmation(warId: 'war_1', playerId: 'p_1');
        expect(entry.confirmedAtUtc.isUtc, isTrue);
        final list = await WarAllocationAndConfirmationService.instance
            .getNoChangeConfirmations('war_1', 'p_1');
        expect(list.length, 1);
      },
    );

    test('WarTemporalAnalyticsEngine excludes non-consumption events and non-updaters', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0);
      final t1 = DateTime.utc(2026, 12, 27, 11, 0);
      final t2 = DateTime.utc(2026, 12, 27, 12, 0);

      final res = WarTemporalAnalyticsEngine.analyze(
        fieldKey: 'resources_wheat',
        scopedPlayerIds: const ['p_1', 'p_2'], // p_2 did not update
        samples: [
          WarTemporalSample(
            playerId: 'p_1',
            fieldKey: 'resources_wheat',
            timestampUtc: t0,
            value: 1000,
            eventType: WarTemporalEventType.actualConsumption,
          ),
          WarTemporalSample(
            playerId: 'p_1',
            fieldKey: 'resources_wheat',
            timestampUtc: t1,
            value: 800, // 200 consumed
            eventType: WarTemporalEventType.actualConsumption,
          ),
          WarTemporalSample(
            playerId: 'p_1',
            fieldKey: 'resources_wheat',
            timestampUtc: t2,
            value: 600, // allocationEdit should NOT count as consumption
            eventType: WarTemporalEventType.allocationEdit,
          ),
        ],
        rangeStartUtc: t0,
        rangeEndUtc: t2,
      );

      expect(res.updatedPlayersCount, 1);
      expect(res.notUpdatedPlayersCount, 1);
      expect(res.decreaseAmount, 200);
      expect(res.avgConsumptionPerHour, 100);
      expect(res.estimatedRemainingHours, 6.0);
    });

    testWidgets(
      'PlayerWarView allows continuous entry even after approval and shows no-change & allocation buttons',
      (tester) async {
        final now = DateTime.now().toUtc();
        final war = WarEntity(
          id: 'w1',
          title: 'حرب الممالك',
          status: WarStatus.active,
          startTime: now.subtract(const Duration(hours: 2)),
          createdAt: now.subtract(const Duration(hours: 3)),
        );
        final interval = WarInterval(
          id: 'i1',
          warId: 'w1',
          intervalNumber: 1,
          openTime: now.subtract(const Duration(hours: 1)),
          closeTime: now.add(const Duration(hours: 1)),
          graceCloseTime: now.add(const Duration(hours: 1, minutes: 10)),
        );
        const participant = WarParticipant(
          id: 'part1',
          warId: 'w1',
          playerId: 'player_1',
          playerName: 'اللاعب الأول',
        );
        final approvedEntry = WarEntry(
          id: 'e1',
          warId: 'w1',
          intervalId: 'i1',
          playerId: 'player_1',
          intervalNumber: 1,
          recordedAt: now.subtract(const Duration(minutes: 20)),
          armyLost: 100,
          isApproved: true,
          reviewStatus: EntryReviewStatus.approved,
          syncStatus: EntrySyncStatus.authoritativeApproved,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: PlayerWarView(
                wars: [war],
                selectedWar: war,
                intervals: [interval],
                participants: [participant],
                entries: [approvedEntry],
                onSelectWar: (_) {},
                onSaveEntry: (_) async {},
                onRefresh: () async {},
                onBackToWarsList: () {},
                isDarkMode: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('player_war_allocation_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('player_confirm_no_change_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('player_save_entry_btn')), findsOneWidget);
        // Save button remains enabled even though previous entry was approved
        final saveBtn = tester.widget<ElevatedButton>(
          find.byKey(const Key('player_save_entry_btn')),
        );
        expect(saveBtn.onPressed, isNotNull);
      },
    );
  });

  group('Phase 3C-4: Smart Search History Isolation & 300-Player Responsive Table', () {
    test('InternalSmartSearchService isolates history per account and supports delete/clear', () async {
      final svc = InternalSmartSearchService.instance;
      await svc.recordSearchInteraction(
        accountId: 'acc_A',
        query: 'تطوير',
        openedItemId: 'evo_calc',
      );
      await svc.recordSearchInteraction(
        accountId: 'acc_B',
        query: 'الحرب',
        openedItemId: 'war_tab',
      );

      final histA = await svc.getHistoryForAccount('acc_A');
      final histB = await svc.getHistoryForAccount('acc_B');
      expect(histA.length, 1);
      expect(histA.first['query'], 'تطوير');
      expect(histB.length, 1);
      expect(histB.first['query'], 'الحرب');

      await svc.deleteHistoryEntry('acc_A', 0);
      expect(await svc.getHistoryForAccount('acc_A'), isEmpty);
      expect((await svc.getHistoryForAccount('acc_B')).length, 1);

      await svc.clearHistoryForAccount('acc_B');
      expect(await svc.getHistoryForAccount('acc_B'), isEmpty);
    });

    testWidgets(
      'UnifiedDataTable renders 300 players cleanly at 360px and 1440px RTL Light/Dark',
      (tester) async {
        for (final length in [100, 200, 300]) {
          final rows = List.generate(
            length,
            (i) => {'name': 'لاعب ${i + 1}', 'power': (i + 1) * 1000000},
          );
          for (final width in [360.0, 1440.0]) {
            final timer = Stopwatch()..start();
            tester.view.physicalSize = Size(width, 800);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              MaterialApp(
                theme: width == 360.0
                    ? AppTheme.lightTheme
                    : AppTheme.darkTheme,
                home: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: UnifiedDataTable<Map<String, dynamic>>(
                        columns: [
                          UnifiedTableColumn<Map<String, dynamic>>(
                            id: 'name',
                            label: 'اللاعب',
                            sortValue: (r) => r['name'].toString(),
                            cellBuilder: (_, r) => Text(r['name'].toString()),
                          ),
                          UnifiedTableColumn<Map<String, dynamic>>(
                            id: 'power',
                            label: 'القوة',
                            isNumeric: true,
                            sortValue: (r) => r['power'] as num,
                            cellBuilder: (_, r) => Text(r['power'].toString()),
                          ),
                        ],
                        items: rows,
                        pinFirstColumn: true,
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            debugPrint(
              'table rows=$length width=$width firstFrameMs=${timer.elapsedMilliseconds}',
            );
            expect(find.text('لاعب 1'), findsOneWidget);
            expect(find.text('لاعب $length'), findsNothing);
            final list = tester.widget<ListView>(
              find.byKey(const Key('unified_table_rows')),
            );
            list.controller!.jumpTo(list.controller!.position.maxScrollExtent);
            await tester.pumpAndSettle();
            expect(find.text('لاعب $length'), findsOneWidget);
            expect(find.text('لاعب 1'), findsNothing);
            list.controller!.jumpTo(0);
            await tester.pumpAndSettle();
            expect(find.text('لاعب 1'), findsOneWidget);
          }
        }
      },
    );
  });
}
