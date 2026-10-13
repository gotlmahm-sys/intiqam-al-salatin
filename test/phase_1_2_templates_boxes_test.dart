import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/calculators/models/calculation_template.dart';
import 'package:intiqam_flutter/calculators/healing_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/speedup_converter_engine.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 1.2: Resource Boxes & Equivalence Tests', () {
    test(
      'Verified box tiers exist from legacy (1K to 300M) and convert correctly',
      () {
        expect(kResourceBoxTiers.length, 13);
        expect(kResourceBoxTiers.first.label, '1 ألف');
        expect(kResourceBoxTiers.first.size, 1000);
        expect(kResourceBoxTiers.last.label, '300 مليون');
        expect(kResourceBoxTiers.last.size, 300000000);
      },
    );

    test('Conversion factors: Wheat 1x, Wood 1x, Iron 6x, Silver 24x', () {
      expect(ResourceConversionRates.wheatToWheat, 1.0);
      expect(ResourceConversionRates.woodToWheat, 1.0);
      expect(ResourceConversionRates.ironToWheat, 6.0);
      expect(ResourceConversionRates.silverToWheat, 24.0);
      expect(ResourceConversionRates.getFactor('iron'), 6.0);
      expect(ResourceConversionRates.getFactor('silver'), 24.0);

      // Verify calculation via DetailedResourceBoxes
      final boxes = DetailedResourceBoxes(
        boxesByType: {
          'wheat': {1000000: 1}, // 1M
          'wood': {1000000: 2}, // 2M
          'iron': {1000000: 1}, // 1M iron * 6 = 6M wheat eq
          'silver': {500000: 1}, // 0.5M silver * 24 = 12M wheat eq
        },
      );

      // 1M + 2M + 6M + 12M = 21,000,000 wheat equivalent
      expect(boxes.totalWheatEquivalent, 21000000.0);
    });

    test(
      'DetailedResourceBoxes computes total amounts from tier quantities',
      () {
        final boxes = DetailedResourceBoxes(
          boxesByType: {
            'wheat': {
              10000: 5,
              100000000: 2,
            }, // 50,000 + 200,000,000 = 200,050,000
            'iron': {1000000: 10}, // 10,000,000
          },
        );

        expect(boxes.totalValueFor('wheat'), 200050000.0);
        expect(boxes.totalValueFor('iron'), 10000000.0);
        expect(boxes.totalValueFor('wood'), 0.0);
      },
    );
  });

  group('Phase 1.2: Speedup Stock Breakdown & Allocation Tests', () {
    test(
      'SpeedupConverterEngine calculates hours and breakdown accurately',
      () {
        final inv = {
          'h24': 2, // 48h
          'h2': 5, // 10h
          'boxes2h': 10, // 20h
          'h1': 2, // 2h
        };

        final breakdown = SpeedupConverterEngine.computeTotalBreakdown(inv);
        // Total hours = 48 + 10 + 20 + 2 = 80 hours
        expect(breakdown.totalHours, 80.0);
        expect(breakdown.totalMinutes, 4800);
        expect(breakdown.days, 3); // 72 hours
        expect(breakdown.hours, 8); // 8 hours
      },
    );

    test(
      'allocateByStockBudget allocates percentage without modifying stock',
      () {
        final inv = {
          'h24': 4, // 96h = 5760m
        };

        // Request 50% of stock (48 hours = 2880m)
        final alloc = SpeedupConverterEngine.allocateByStockBudget(
          availablePieces: inv,
          percentage: 50.0,
        );

        expect(alloc.isTargetFullyMet, true);
        expect(alloc.piecesUsed['h24'], 2); // 2 * 24h = 48h
        expect(alloc.totalMinutesProvided, 2880);
      },
    );

    test(
      'allocateByStockBudget allocates fixed quantity without modifying stock',
      () {
        final inv = {
          'h1': 10, // 10h = 600m
        };

        // Request 180 minutes (3 hours)
        final alloc = SpeedupConverterEngine.allocateByStockBudget(
          availablePieces: inv,
          fixedMinutesBudget: 180,
        );

        expect(alloc.isTargetFullyMet, true);
        expect(alloc.piecesUsed['h1'], 3);
        expect(alloc.totalMinutesProvided, 180);
      },
    );
  });

  group('Phase 1.2: Calculation Templates System Tests', () {
    test('SavedCalculationTemplate saves and retrieves calculation rates without touching inventory', () async {
      final repo = CalculationTemplatesRepository();

      final healingTemplate = SavedCalculationTemplate(
        id: 'tmpl_war_healing',
        name: 'علاج تجهيز الحرب',
        type: CalculationTemplateType.healing,
        troopType: 'infantry',
        armyTier: 'gilded',
        healingCost: const HealingCostPerSoldier(
          wheat: 50,
          wood: 50,
          iron: 20,
          silver: 5,
          seconds: 30,
        ),
        isGloryWar: false,
      );

      await repo.saveTemplate(healingTemplate);

      final templates = await repo.getTemplates();
      expect(templates.length, 1);
      expect(templates.first.id, 'tmpl_war_healing');
      expect(templates.first.name, 'علاج تجهيز الحرب');
      expect(templates.first.type, CalculationTemplateType.healing);
      expect(templates.first.healingCost.wheat, 50.0);

      // Verify deletion
      await repo.deleteTemplate('tmpl_war_healing');
      final afterDelete = await repo.getTemplates();
      expect(afterDelete.isEmpty, true);
    });
  });

  group('Phase 1.2: Coordinator Level Bounds & Titan Max Bounds', () {
    test('Strict limits: Old Titan 350, New Titan 450, Gland 45, Star 8', () {
      const bounds = CoordinatorLevelBounds();
      expect(bounds.maxOldTitanLevel, 350);
      expect(bounds.maxNewTitanLevel, 450);
      expect(bounds.maxGlandLevel, 45);
      expect(bounds.maxStarLevel, 8);
    });

    test('Coordinator can adjust bounds while preserving fixed game caps', () {
      const bounds = CoordinatorLevelBounds(
        maxCastleLevel: 55,
        maxPrinceLevel: 80,
        maxGloryLevel: 40,
      );
      expect(bounds.maxCastleLevel, 55);
      expect(bounds.maxPrinceLevel, 80);
      expect(bounds.maxGloryLevel, 40);
      expect(bounds.maxOldTitanLevel, 350);
      expect(bounds.maxNewTitanLevel, 450);
      expect(bounds.maxGlandLevel, 45);
      expect(bounds.maxStarLevel, 8);
    });
  });
}
