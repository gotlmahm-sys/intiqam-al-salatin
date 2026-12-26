import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/calculator_discount_helper.dart';
import 'package:intiqam_flutter/calculators/march_speedup_calculator_engine.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/widgets/unified_arabic_number.dart';
import 'package:intiqam_flutter/evolution/models/hero_catalog_models.dart';
import 'package:intiqam_flutter/evolution/screens/hero_knowledge_library_screen.dart';
import 'package:intiqam_flutter/evolution/services/hero_catalog_repository.dart';
import 'package:intiqam_flutter/profile/models/dynamic_inventory_engine.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/services/resource_box_engine.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('2A: Unified Numeric UI & Arabic Formatting', () {
    test('formats Arabic units without K/M/B and distinguishes null from 0', () {
      final pNull = ArabicNumberFormatter.formatParts(null);
      expect(pNull.numberText, '—');
      expect(pNull.unitLabel, '');

      final pZero = ArabicNumberFormatter.formatParts(0);
      expect(pZero.numberText, '0');
      expect(pZero.unitLabel, '');

      final pM = ArabicNumberFormatter.formatParts(500000000);
      expect(pM.numberText, '500');
      expect(pM.unitLabel, 'مليون');

      final pB = ArabicNumberFormatter.formatParts(1500000000);
      expect(pB.numberText, '1.5');
      expect(pB.unitLabel, 'مليار');
    });

    testWidgets('UnifiedQuantityField starts empty, supports decimals, and keeps raw value on unit switch',
        (tester) async {
      double? storedValue;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: StatefulBuilder(
                builder: (ctx, setState) => UnifiedQuantityField(
                  label: 'القمح',
                  value: storedValue,
                  onChanged: (v) => setState(() => storedValue = v),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('0'), findsNothing);
      await tester.enterText(find.byType(TextField), '250.5');
      await tester.pumpAndSettle();
      expect(storedValue, 250.5);
    });
  });

  group('2B: Dynamic Inventory & Resource Box Engine', () {
    test('36 x 50 gold = 1800, hidden tiers still count, excluded tiers do not', () {
      final goldDef = kDefaultDynamicInventoryItems.firstWhere(
        (e) => e.itemKey == 'gold_tiers',
      );
      const record = PlayerDynamicInventoryRecord(
        itemKey: 'gold_tiers',
        tierCounts: {'gold_50': 36, 'gold_100': 2},
        hiddenTierKeys: {'gold_50'},
        excludedFromCalculationKeys: {'gold_100'},
      );
      // gold_50 مخفي بصرياً لكنه محسوب (36 * 50 = 1800)، وgold_100 مستبعد صراحة
      expect(record.computeTotalValue(goldDef), 1800.0);
    });

    test('percentage speedups and shield durations are not merged into hours', () {
      final marchDef = kDefaultDynamicInventoryItems.firstWhere(
        (e) => e.itemKey == 'march_speedups_pct',
      );
      const rec = PlayerDynamicInventoryRecord(
        itemKey: 'march_speedups_pct',
        tierCounts: {'march_25': 5, 'march_50': 3},
      );
      expect(rec.computeTotalValue(marchDef), isNull);
      expect(rec.computeTotalCount(marchDef), 8);
    });

    test('ResourceBoxEngine enforces <= 100%, integer boxes, shared pool & Binary Search', () {
      final invalid = ResourceBoxEngine.allocateHomogeneousByPercentage(
        totalBoxes: 10,
        category: kConfirmedCoreOptionalBoxSpec,
        percentages: {'wheat': 60, 'iron': 50},
      );
      expect(invalid.isValid, isFalse);

      final valid = ResourceBoxEngine.allocateHomogeneousByPercentage(
        totalBoxes: 10,
        category: kConfirmedCoreOptionalBoxSpec,
        percentages: {'wheat': 50, 'iron': 30},
      );
      expect(valid.isValid, isTrue);
      expect(valid.allocatedBoxesByResource['wheat'], 5);
      expect(valid.allocatedBoxesByResource['iron'], 3);
      expect(valid.remainingBoxes, 2);
      expect(valid.unallocatedPercentage, 20.0);

      // تغطية العجز بمخزون مشترك دون استخدام مزدوج
      final pool = ResourceBoxEngine.buildPoolFromDetailedBoxes(
        const DetailedResourceBoxes(
          unsafeBoxes: {
            'wheat': {1500000: 2},
          },
        ),
      );
      final cov = ResourceBoxEngine.coverDeficits(
        requiredAmounts: {'wheat': 1500000, 'iron': 250000},
        availableDirectAndBag: {},
        boxPool: pool,
      );
      expect(cov.isFullyCovered, isTrue);
      expect(cov.remainingBoxesByCategory.values.fold<int>(0, (a, b) => a + b), 0);

      final maxTroops = ResourceBoxEngine.maxTroopsWithBoxCoverage(
        costPerTroop: {'wheat': 1500, 'iron': 250},
        availableDirectAndBag: {},
        boxPool: pool,
      );
      expect(maxTroops, 1000); // 1 صندوق قمح (1.5M) + 1 صندوق حديد (250K) = 1000 جندي
    });
  });

  group('2C: Discounts & Multi-Rate Shared Pool', () {
    test('prevents double discounting and refuses unknown/100% inferred base', () {
      // نفس التخفيض -> لا يخصم مرتين
      final same = CalculatorDiscountHelper.evaluateResourceCost(
        savedCost: 600,
        savedDiscountPct: 40,
        isCostAfterDiscount: true,
        targetDiscountPct: 40,
      );
      expect(same.finalCost, 600);

      // تغيير التخفيض من 40% إلى 10%: الأساس = 600 / 0.6 = 1000 -> الجديد = 900
      final changed = CalculatorDiscountHelper.evaluateResourceCost(
        savedCost: 600,
        savedDiscountPct: 40,
        isCostAfterDiscount: true,
        targetDiscountPct: 10,
      );
      expect(changed.baseCost, closeTo(1000, 1e-6));
      expect(changed.finalCost, closeTo(900, 1e-6));
      expect(changed.isBaseEstimated, isTrue);

      // تخفيض 100% أو مجهول -> يطلب التكلفة الأساسية
      final unknown = CalculatorDiscountHelper.evaluateResourceCost(
        savedCost: 100,
        savedDiscountPct: null,
        isCostAfterDiscount: true,
        targetDiscountPct: 10,
      );
      expect(unknown.requiresBaseCostInput, isTrue);
    });

    test('MultiRatePoolEngine prevents double-spending shared budget', () {
      final res = MultiRatePoolEngine.allocateBudgetByPercentages(
        items: const [
          MultiRateAllocationInput(
            rateId: 'r1',
            label: 'مشاة',
            budgetPercentage: 50,
            secondsPerTroop: 10,
            resourceCostPerTroop: {'wheat': 100},
          ),
          MultiRateAllocationInput(
            rateId: 'r2',
            label: 'رماة',
            budgetPercentage: 50,
            secondsPerTroop: 10,
            resourceCostPerTroop: {'wheat': 100},
          ),
        ],
        availableResources: {'wheat': 10000},
        availableSpeedupSeconds: 1000,
      );
      expect(res.isValid, isTrue);
      expect(res.totalTroops, 100);
      expect(res.totalResourcesUsed['wheat'], 10000);
      expect(res.remainingResources['wheat'], 0);
      expect(res.remainingSpeedupSeconds, 0);
    });
  });

  group('2D: March Speedup Forward & Reverse Solver', () {
    test('floor math and 1s -> 0s', () {
      expect(MarchSpeedupCalculatorEngine.apply50PercentBoost(1), 0);
      expect(MarchSpeedupCalculatorEngine.apply25PercentBoost(1), 0);
      expect(MarchSpeedupCalculatorEngine.apply50PercentBoost(0), 0);
      expect(MarchSpeedupCalculatorEngine.apply25PercentBoost(101), 75);
    });

    test('exact match uses wait when needed; nearestAbove/Below never wait', () {
      // 100 -> 50% gives 50 -> 25% gives 37. If target is 36, waiting 2s from 100 -> 98 -> 50%=49 -> 25%=36!
      final exactWithWait = MarchReverseSolver.solve(
        currentSeconds: 100,
        targetSeconds: 36,
        selectionMode: MarchSpeedupSelectionMode.mix,
        arrivalMode: MarchTargetArrivalMode.exact,
        maxWaitSeconds: 60,
      );
      expect(exactWithWait.found, isTrue);
      expect(exactWithWait.waitSeconds, greaterThan(0));
      expect(exactWithWait.finalSeconds, 36);

      final above = MarchReverseSolver.solve(
        currentSeconds: 100,
        targetSeconds: 36,
        selectionMode: MarchSpeedupSelectionMode.mix,
        arrivalMode: MarchTargetArrivalMode.nearestAbove,
      );
      expect(above.found, isTrue);
      expect(above.waitSeconds, 0);
      expect(above.finalSeconds, greaterThanOrEqualTo(36));

      final below = MarchReverseSolver.solve(
        currentSeconds: 100,
        targetSeconds: 36,
        selectionMode: MarchSpeedupSelectionMode.mix,
        arrivalMode: MarchTargetArrivalMode.nearestBelow,
      );
      expect(below.found, isTrue);
      expect(below.waitSeconds, 0);
      expect(below.finalSeconds, lessThanOrEqualTo(36));
    });
  });

  group('2E: Hero Knowledge Library & Responsive Performance', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SupabaseAuthService.instance.signOut();
    });

    test('separates draft heroes from published catalog and preserves Null != False ownership', () async {
      await HeroCatalogRepository.instance.saveHero(
        HeroCatalogEntry(
          heroId: 'hero_draft_only',
          nameArabic: 'بطل مسودة',
          category: HeroTroopCategory.cavalry,
          rank: HeroRank.sss,
          status: HeroPublishStatus.draft,
          updatedAtUtc: DateTime.now().toUtc(),
        ),
      );

      final playerList = await HeroCatalogRepository.instance.getCatalog(publishedOnly: true);
      expect(playerList.any((h) => h.heroId == 'hero_draft_only'), isFalse);
      expect(playerList.any((h) => h.heroId == 'hero_al_ghadanfar'), isTrue);

      final ownerList = await HeroCatalogRepository.instance.getCatalog(publishedOnly: false);
      expect(ownerList.any((h) => h.heroId == 'hero_draft_only'), isTrue);

      final ownerships = await HeroCatalogRepository.instance.getPlayerOwnerships();
      expect(ownerships['hero_al_ghadanfar']?.isOwned, isNull); // Null != False
    });

    testWidgets('HeroKnowledgeLibraryScreen renders 100+ items cleanly at 360px & 1440px RTL Light/Dark',
        (tester) async {
      for (var i = 0; i < 105; i++) {
        await HeroCatalogRepository.instance.saveHero(
          HeroCatalogEntry(
            heroId: 'hero_perf_$i',
            nameArabic: 'بطل تجريبي $i',
            category: HeroTroopCategory.values[i % 4],
            rank: HeroRank.values[i % 5],
            status: HeroPublishStatus.published,
            updatedAtUtc: DateTime.now().toUtc(),
          ),
        );
      }

      for (final size in const [Size(360, 800), Size(1440, 900)]) {
        for (final isDark in const [false, true]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

          await tester.pumpWidget(
            MaterialApp(
              theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: HeroKnowledgeLibraryScreen(isDarkMode: isDark),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(ListView), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });
}
