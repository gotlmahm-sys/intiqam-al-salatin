import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/training_calculator_engine.dart';

void main() {
  group('TrainingCalculatorEngine - اختبارات محرك التدريب المطور', () {
    test('1. حساب مدة الدورة بالثواني بدقة موحدة وتأثير الثواني في الحساب', () {
      // دورة بدون ثواني: 1 ساعة = 3600 ثانية
      const cycleWithoutSec = TrainingCycleTime(hours: 1, seconds: 0);
      expect(cycleWithoutSec.totalSeconds, equals(3600));
      expect(cycleWithoutSec.totalHours, equals(1.0));

      // دورة مع 30 ثانية إضافية: 1 ساعة و 30 ثانية = 3630 ثانية
      const cycleWithSec = TrainingCycleTime(hours: 1, seconds: 30);
      expect(cycleWithSec.totalSeconds, equals(3630));
      // 3630 / 3600 = 1.0083333333333333
      expect(cycleWithSec.totalHours, closeTo(1.00833, 0.0001));

      // 10 ساعات تسريع، وسعة 1000 جندي
      final soldiersNoSec =
          TrainingCalculatorEngine.calculateEquivalentSoldiers(
            trainingHours: 10.0,
            cycleHours: cycleWithoutSec.totalHours,
            trainingUnits: 1000,
          );
      // (10 / 1.0) * 1000 = 10000
      expect(soldiersNoSec, equals(10000));

      final soldiersWithSec =
          TrainingCalculatorEngine.calculateEquivalentSoldiers(
            trainingHours: 10.0,
            cycleHours: cycleWithSec.totalHours,
            trainingUnits: 1000,
          );
      // (10 / 1.008333) * 1000 = 9917.35 -> floor = 9917
      expect(soldiersWithSec, equals(9917));

      // التأكد أن الثواني أثرت حسابياً في النتيجة ومنعت التضخيم غير الدقيق
      expect(soldiersWithSec, isNot(equals(soldiersNoSec)));
    });

    test('2. اختبار معادلة الثواني الكاملة: days * 86400 + hours * 3600 + minutes * 60 + seconds', () {
      const cycle = TrainingCycleTime(
        days: 2,
        hours: 3,
        minutes: 15,
        seconds: 45,
      );
      // (2 * 86400) + (3 * 3600) + (15 * 60) + 45 = 172800 + 10800 + 900 + 45 = 184545
      expect(cycle.totalSeconds, equals(184545));
      expect(cycle.totalHours, equals(184545 / 3600.0));
    });

    test('3. اختبار مضاعفات الموارد السبعة والتكاليف الفعلية (بما فيها بلور، نيزك، ترياق)', () {
      // إدخال:
      // قمح: 25 بمضاعف 1000 = 25,000
      // خشب: 25 بمضاعف 1,000,000 = 25,000,000
      // حديد: 50 بمضاعف 10,000 = 500,000
      // فضة: 10 بمضاعف 100,000 = 1,000,000
      // بلور: 500 بمضاعف 1 = 500
      // نيزك: 100 بمضاعف 1 = 100
      // ترياق: 50 بمضاعف 1 = 50
      const costs = TrainingResourceCosts(
        wheat: 25000,
        wood: 25000000,
        iron: 500000,
        silver: 1000000,
        crystal: 500,
        meteor: 100,
        antidote: 50,
      );

      // تدريب 5,000 جندي وسعة الدورة 2,500 جندي (يعني دورتان بالضبط: 2x)
      final reqResources = TrainingCalculatorEngine.calculateRequiredResources(
        totalSoldiers: 5000,
        trainingUnits: 2500,
        costs: costs,
        discountPct: 0.0,
      );

      expect(reqResources['wheat'], equals(50000));
      expect(reqResources['wood'], equals(50000000));
      expect(reqResources['iron'], equals(1000000));
      expect(reqResources['silver'], equals(2000000));
      expect(reqResources['crystal'], equals(1000));
      expect(reqResources['meteor'], equals(200));
      expect(reqResources['antidote'], equals(100));
    });

    test('4. اختبار تطبيق نسبة الخصم على الموارد مع الأرقام الكبيرة', () {
      const costs = TrainingResourceCosts(
        wood: 10000000, // 10 مليون
      );

      // خصم 20%
      final reqResources = TrainingCalculatorEngine.calculateRequiredResources(
        totalSoldiers: 1000,
        trainingUnits: 1000,
        costs: costs,
        discountPct: 20.0,
      );

      // 10 مليون * 0.8 = 8 مليون
      expect(reqResources['wood'], equals(8000000));
    });

    test('5. مدخلات صفرية وسالبة ومنع القسمة على صفر في زمن الدورة', () {
      const zeroCycle = TrainingCycleTime(
        days: 0,
        hours: 0,
        minutes: 0,
        seconds: 0,
      );
      expect(zeroCycle.totalSeconds, equals(0));
      expect(zeroCycle.totalHours, equals(0.0));

      // حساب الجنود بزمن صفر يرجع 0 بأمان
      final soldiers = TrainingCalculatorEngine.calculateEquivalentSoldiers(
        trainingHours: 50.0,
        cycleHours: zeroCycle.totalHours,
        trainingUnits: 1000,
      );
      expect(soldiers, equals(0));

      // دورة بمدخلات سالبة
      const invalidCycle = TrainingCycleTime(hours: -5, seconds: -10);
      expect(invalidCycle.isValid, isFalse);
      expect(invalidCycle.totalSeconds, equals(0));
    });

    test('6. الحساب العكسي بالثواني (Reverse Mode: Target Soldiers -> Required Hours)', () {
      // هدف 5,000 جندي، سعة 2,500 جندي (دورتان).
      // زمن الدورة: 1 ساعة و 30 دقيقة و 0 ثانية = 1.5 ساعة
      // الساعات المطلوبة = 2 * 1.5 = 3.0 ساعات
      const cycle = TrainingCycleTime(hours: 1, minutes: 30, seconds: 0);
      final reqHours =
          TrainingCalculatorEngine.calculateRequiredHoursForSoldiers(
            targetSoldiers: 5000,
            trainingUnits: 2500,
            cycleHours: cycle.totalHours,
          );
      expect(reqHours, closeTo(3.0, 0.0001));
    });

    test('7. تفكيك قطع التسريع والصناديق بدقة', () {
      final breakdown = TrainingCalculatorEngine.calculateSpeedupHours(
        universalPieces: {'m1': 60, 'h1': 2}, // 1 ساعة + 2 ساعة = 3 ساعات
        trainingPieces: {'h24': 1}, // 24 ساعة
        boxCount: 3, // 3 * 2 = 6 ساعات
      );

      expect(breakdown.universalHours, closeTo(3.0, 0.0001));
      expect(breakdown.trainingHours, closeTo(24.0, 0.0001));
      expect(breakdown.boxesHours, closeTo(6.0, 0.0001));
      expect(breakdown.totalHours, closeTo(33.0, 0.0001));
    });
  });
}
