import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/healing_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/speedup_converter_engine.dart';

void main() {
  group('Phase C: HealingCalculatorEngine & SpeedupConverterEngine Tests', () {
    test(
      '1. Full healing capacity when resources and speedups are sufficient',
      () {
        const costPerSoldier = HealingCostPerSoldier(
          wheat: 10,
          wood: 8,
          iron: 2,
          silver: 1,
          seconds: 5,
        );

        const stock = AvailableHealingStock(
          wheat: 50000,
          wood: 50000,
          iron: 20000,
          silver: 10000,
          speedupSeconds: 30000,
        );

        final result = HealingCalculatorEngine.computeHealing(
          requestedWounded: 1000,
          costPerSoldier: costPerSoldier,
          stock: stock,
        );

        expect(result.isFullyHealable, isTrue);
        expect(result.maxHealableSoldiers, 1000);
        expect(result.remainingWounded, 0);
        expect(result.bottleneckKey, 'none');
        expect(result.consumed['wheat'], 10000.0);
        expect(result.consumed['speedupSeconds'], 5000.0);
        expect(result.deficit['wheat'], 0.0);
      },
    );

    test('2. Bottleneck Detection: Wheat is the limiting resource', () {
      const costPerSoldier = HealingCostPerSoldier(
        wheat: 20, // 2000 / 20 = 100 جنود فقط
        wood: 5,
        iron: 1,
        silver: 1,
        seconds: 2,
      );

      const stock = AvailableHealingStock(
        wheat: 2000, // سقف القمح = 100 جندي
        wood: 10000, // سقف الخشب = 2000 جندي
        iron: 1000, // سقف الحديد = 1000 جندي
        silver: 1000,
        speedupSeconds: 10000,
      );

      final result = HealingCalculatorEngine.computeHealing(
        requestedWounded: 500,
        costPerSoldier: costPerSoldier,
        stock: stock,
      );

      expect(result.isFullyHealable, isFalse);
      expect(result.maxHealableSoldiers, 100);
      expect(result.remainingWounded, 400);
      expect(result.bottleneckKey, 'wheat');
      expect(result.bottleneckLabel, 'القمح');
      expect(result.consumed['wheat'], 2000.0);
      // النقص المطلوب لعلاج 500 جندي: (500 * 20) - 2000 = 8000 قمح
      expect(result.deficit['wheat'], 8000.0);
    });

    test('3. Bottleneck Detection: Speedups are the limiting resource', () {
      const costPerSoldier = HealingCostPerSoldier(
        wheat: 10,
        wood: 10,
        seconds: 60, // دقيقة لكل جندي
      );

      const stock = AvailableHealingStock(
        wheat: 1000000,
        wood: 1000000,
        speedupSeconds: 3600, // 60 جندي فقط
      );

      final result = HealingCalculatorEngine.computeHealing(
        requestedWounded: 200,
        costPerSoldier: costPerSoldier,
        stock: stock,
      );

      expect(result.isFullyHealable, isFalse);
      expect(result.maxHealableSoldiers, 60);
      expect(result.remainingWounded, 140);
      expect(result.bottleneckKey, 'speedups');
      expect(result.bottleneckLabel, 'تسريعات العلاج');
    });

    test('4. Glory War Mode: Glory coins limiting constraint', () {
      const costPerSoldier = HealingCostPerSoldier(
        gloryCoins: 5, // 5 عملات لكل جندي
        seconds: 10,
      );

      const stock = AvailableHealingStock(
        gloryCoins: 250, // سقف العملات = 50 جندي
        speedupSeconds: 10000,
      );

      final result = HealingCalculatorEngine.computeHealing(
        requestedWounded: 100,
        costPerSoldier: costPerSoldier,
        stock: stock,
        isGloryWar: true,
      );

      expect(result.isFullyHealable, isFalse);
      expect(result.maxHealableSoldiers, 50);
      expect(result.bottleneckKey, 'coins');
      expect(result.bottleneckLabel, 'عملات علاج المجد');
    });

    test(
      '5. SpeedupConverterEngine breakdown and optimal greedy allocation',
      () {
        // تفصيل الساعات والأيام
        final breakdown = SpeedupConverterEngine.computeTotalBreakdown({
          'h24': 2, // 2880 min = 2 days
          'h12': 1, // 720 min = 12h
          'h1': 4, // 240 min = 4h
          'm30': 1, // 30 min
        });

        expect(breakdown.days, 2);
        expect(breakdown.hours, 16);
        expect(breakdown.minutes, 30);
        expect(breakdown.totalHours, 64.5);

        // التوزيع التنازلي لتغطية 145 دقيقة (2h = 120 + 15m + 10m)
        final alloc = SpeedupConverterEngine.allocateOptimalSpeedups(
          targetMinutes: 145,
          availablePieces: {'h2': 2, 'h1': 2, 'm30': 1, 'm15': 1, 'm5': 3},
        );

        expect(alloc.isTargetFullyMet, isTrue);
        // h1 (60) + h1 (60) = 120 أو h2 (120) -> h2 تستخدم أولاً
        expect(alloc.piecesUsed['h2'], 1); // 120 min
        expect(alloc.piecesUsed['m15'], 1); // 15 min -> 135
        expect(alloc.piecesUsed['m5'], 2); // 10 min -> 145 بالضبط
        expect(alloc.totalMinutesProvided, 145);
        expect(alloc.excessMinutes, 0);
      },
    );
  });
}
