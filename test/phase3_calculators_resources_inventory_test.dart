import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/march_speedup_calculator_engine.dart';
import 'package:intiqam_flutter/evolution/models/expert_evolution_models.dart';
import 'package:intiqam_flutter/profile/models/player_inventory_catalog.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/widgets/player_resources_section.dart';
import 'package:intiqam_flutter/profile/widgets/safe_unsafe_boxes_panel.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3 Verification', () {
    test('CF-02 March floor rounding in direct and reverse calculators', () {
      expect(MarchSpeedupCalculatorEngine.apply50PercentBoost(33), equals(16));
      expect(MarchSpeedupCalculatorEngine.apply25PercentBoost(33), equals(24));
      expect(MarchSpeedupCalculatorEngine.apply50PercentBoost(1), equals(0));
      expect(MarchSpeedupCalculatorEngine.apply25PercentBoost(1), equals(0));

      final plan = MarchSpeedupCalculatorEngine.calculateOptimalPlan(
        currentSeconds: 33,
        targetSeconds: 16,
      );
      expect(plan.clicks50Only, equals(1));
      expect(plan.finalSeconds50Only, equals(16));
    });

    test('Resources total = top + bag and snapshot comparison calculates true net change', () {
      const s1 = ResourceBalance(direct: 1000000000, bag: 20000000000);
      const s2 = ResourceBalance(direct: 500000000, bag: 18000000000);
      expect(s1.availableTotal, equals(21000000000));
      expect(s2.availableTotal, equals(18500000000));
      expect(s2.availableTotal - s1.availableTotal, equals(-2500000000));

      const s3 = ResourceBalance(direct: 1500000000, bag: 19500000000);
      expect(s3.availableTotal - s1.availableTotal, equals(0));
    });

    test('Resource boxes: no hardcoded 25%, 100% validation, and approved conversion rates', () {
      const emptyBoxes = DetailedResourceBoxes();
      expect(emptyBoxes.allocationPercentages, isEmpty);
      expect(emptyBoxes.isAllocationValid, isFalse);

      expect(ResourceConversionRates.ironToWheat, equals(6.0));
      expect(ResourceConversionRates.silverToWheat, equals(24.0));
      expect(
        ResourceConversionRates.silverToWheat / ResourceConversionRates.ironToWheat,
        equals(4.0),
      );
      expect(ResourceConversionRates.wheatToWheat, equals(ResourceConversionRates.woodToWheat));
    });

    test('Inventory catalog: 22 categories, null != 0, hero tears & Super VIP conversions', () {
      expect(kApprovedInventoryCategories.length, equals(22));
      const cat = PlayerInventoryCatalog(
        heroTearsCount: 125,
        superVipCount: 4,
        regularVipCount: 2,
      );
      expect(cat.convertedKingdomDropsFromTears, equals(2));
      expect(cat.totalEffectiveRegularVip, equals(14));
      expect(cat.palaceDropsCount, isNull);
    });

    test('EvolutionInventoryReachabilityEngine preserves tableVersion and does not mutate input', () {
      final inv = {'ember_of_flame': 10, 'blue_ash': 5};
      final specs = const [
        DevelopmentLevelCostSpec(
          level: 2,
          requiredMaterials: {'ember_of_flame': 4, 'blue_ash': 2},
        ),
        DevelopmentLevelCostSpec(
          level: 3,
          requiredMaterials: {'ember_of_flame': 8, 'blue_ash': 4},
        ),
      ];
      final res = EvolutionInventoryReachabilityEngine.calculateReachable(
        tableVersion: 7,
        currentLevel: 1,
        targetLevel: 3,
        publishedLevelSpecs: specs,
        playerInventory: inv,
      );
      expect(res.tableVersion, equals(7));
      expect(res.reachableLevel, equals(2));
      expect(res.missingForNextLevel['ember_of_flame'], equals(2));
      expect(inv['ember_of_flame'], equals(10));
    });

    testWidgets('SafeUnsafeBoxesPanel starts with empty allocation inputs (no 25% default)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: SafeUnsafeBoxesPanel(
                  initialBoxes: DetailedResourceBoxes(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = tester.widgetList<TextFormField>(find.byType(TextFormField));
      for (final f in fields) {
        expect(f.controller?.text ?? '', isEmpty);
      }
    });

    testWidgets('PlayerResourcesSection enforces 2B top-bar cap and has unify-unit + clear buttons', (tester) async {
      bool saved = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerResourcesSection(
                profile: PlayerProfile.empty(),
                onSave: (_) async {
                  saved = true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resources_input_settings_btn')), findsOneWidget);
      expect(find.byKey(const Key('resources_reset_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('resources_input_settings_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resources_unify_unit_btn')), findsOneWidget);
      expect(find.byKey(const Key('resources_compare_btn')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('res_direct_wheat')), '2500000000');
      await tester.ensureVisible(find.byKey(const Key('save_resources_btn')));
      await tester.tap(find.byKey(const Key('save_resources_btn')));
      await tester.pumpAndSettle();
      expect(saved, isFalse);
      expect(find.textContaining('2 مليار'), findsOneWidget);
    });
  });
}
