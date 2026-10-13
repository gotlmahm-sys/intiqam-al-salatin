import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/models/calculator_display_settings.dart';
import 'package:intiqam_flutter/calculators/models/troop_training_rate.dart';
import 'package:intiqam_flutter/calculators/training_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/calculators/models/calculation_record.dart';
import 'package:intiqam_flutter/calculators/services/calculation_record_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UI-02 Verification Tests (الميزات العشر المعتمدة)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('UI-02.1: Army tiers order and top-4 default list', () {
      expect(kArmyTiers.length, 14);
      expect(kArmyTiers[0].key, 'gilded');
      expect(kArmyTiers[0].label, 'مذهب');
      expect(kArmyTiers[1].key, 'armored');
      expect(kArmyTiers[1].label, 'مدرع');
      expect(kArmyTiers[2].key, 'super12');
      expect(kArmyTiers[2].label, 'خارق 12');
      expect(kArmyTiers[3].key, 'super11');
      expect(kArmyTiers[3].label, 'خارق 11');

      // المستويات من 10 إلى 1
      expect(kArmyTiers[4].key, 'tier10');
      expect(kArmyTiers.last.key, 'tier1');
    });

    test('UI-02.7: Strict Arabic Number Formatting Rules', () {
      // 500,000 -> "500 ألف" أو "0.5 مليون"
      expect(
        CalculatorSettingsRepository.formatNumberWithUnit(
          500000,
          NumberDisplayUnit.compactThousands,
        ),
        '500 ألف',
      );
      expect(
        CalculatorSettingsRepository.formatNumberWithUnit(
          500000,
          NumberDisplayUnit.compactMillions,
        ),
        '0.5 مليون',
      );

      // 10,000 -> "10 آلاف" عند وحدة الآلاف وليس "0.01 مليون"
      expect(
        CalculatorSettingsRepository.formatNumberWithUnit(
          10000,
          NumberDisplayUnit.compactThousands,
        ),
        '10 آلاف',
      );

      // 105,000 -> "105 آلاف" أو "105 ألف"
      expect(
        CalculatorSettingsRepository.formatNumberWithUnit(
          105000,
          NumberDisplayUnit.compactThousands,
        ),
        '105 ألف',
      );

      // 3,000 -> "3 آلاف"
      expect(
        CalculatorSettingsRepository.formatNumberWithUnit(
          3000,
          NumberDisplayUnit.compactThousands,
        ),
        '3 آلاف',
      );

      // Exact formatting
      expect(
        CalculatorSettingsRepository.formatNumberWithUnit(
          1250000,
          NumberDisplayUnit.exact,
        ),
        '1,250,000',
      );
    });

    test('UI-02.2: SavedTrainingRate preserves accurate resource multipliers without forced division', () {
      final rate = SavedTrainingRate(
        id: 'test_rate_1',
        name: 'معدل تجريبي',
        troopType: 'infantry',
        armyTier: 'gilded',
        referenceSoldiers: 2500,
        cycleTime: const TrainingCycleTime(days: 1, hours: 2, minutes: 30),
        powerPerSoldier: 45.0,
        resourceCosts: const TrainingResourceCosts(
          wheat: 500000, // 500 * 1000
          wood: 450000,
          iron: 120000,
          silver: 30000,
          crystal: 50,
          meteor: 10,
          antidote: 5,
        ),
        resourceMultipliers: {
          'wheat': 1000,
          'wood': 1000,
          'iron': 1000,
          'silver': 1000,
          'crystal': 1,
          'meteor': 1,
          'antidote': 1,
        },
      );

      final map = rate.toMap();
      final restored = SavedTrainingRate.fromMap(map);

      expect(restored.resourceMultipliers['wheat'], 1000);
      expect(restored.resourceCosts.wheat, 500000);
      expect(restored.resourceCosts.crystal, 50);
      expect(restored.resourceMultipliers['crystal'], 1);
    });

    test(
      'UI-02.4: Proportional combat power calculation engine compatibility',
      () {
        // إذا كانت قوة 2500 جندي تساوي 112500 قوة قتال
        final power = TrainingCalculatorEngine.calculateCombatPower(
          totalSoldiers: 10000,
          powerSoldierUnit: 2500,
          powerValue: 112500,
        );
        // قوة الجندي الواحد = 112500 / 2500 = 45 -> 10000 * 45 = 450000
        expect(power, 450000);
      },
    );

    test('UI-02.9: Reverse calculation mode engine compatibility', () {
      final hours = TrainingCalculatorEngine.calculateRequiredHoursForSoldiers(
        targetSoldiers: 10000,
        trainingUnits: 2500,
        cycleHours: 26.5,
      );
      // 10000 / 2500 = 4 دورات -> 4 * 26.5 = 106.0 ساعة
      expect(hours, 106.0);
    });

    testWidgets(
      'UI-02.1 & UI-02.9: TrainingCalculatorScreen dual-mode switch and tier expansion toggle',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: TrainingCalculatorScreen()),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود زري النمط المزدوج
        expect(find.byKey(const Key('mode_direct_hours_tab')), findsOneWidget);
        expect(
          find.byKey(const Key('mode_reverse_target_tab')),
          findsOneWidget,
        );

        // التحقق من وجود زر "عرض المزيد من الرتب"
        final toggleTiersBtn = find.byKey(const Key('toggle_all_tiers_btn'));
        expect(toggleTiersBtn, findsOneWidget);
        expect(find.text('عرض المزيد من الرتب (رتبة 1 - 10)'), findsOneWidget);

        // الضغط لكشف الرتب كاملة
        await tester.tap(toggleTiersBtn);
        await tester.pumpAndSettle();
        expect(find.text('إخفاء الرتب الإضافية'), findsOneWidget);

        // التحول إلى نمط حساب الهدف المطلوب (Reverse Mode)
        await tester.tap(find.byKey(const Key('mode_reverse_target_tab')));
        await tester.pumpAndSettle();

        expect(
          find.text('2. الهدف المطلوب تحقيقه (عدد الجنود)'),
          findsOneWidget,
        );

        // التمرير لأسفل لعرض بطاقة نتائج الهدف المطلوب
        await tester.drag(find.byType(ListView).first, const Offset(0, -950));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('إجمالي ساعات التسريع المطلوبة للهدف:'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'UI-02.3: Reset inputs does NOT touch local records repository',
      (tester) async {
        final recordRepo = LocalCalculationRecordRepository();
        await recordRepo.saveRecord(
          CalculationRecord(
            id: 'rec_safe_test',
            calculatorType: 'training_calculator',
            engineVersion: 'v1.2.0',
            calculatedAt: DateTime.now(),
            syncStatus: SyncStatus.localOnly,
            inputs: {'hours': 50},
            outputs: {'soldiers': 1000},
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(home: TrainingCalculatorScreen()),
        );
        await tester.pumpAndSettle();

        // الضغط على زر مسح إدخالات الصفحة
        final resetBtn = find.byTooltip('مسح إدخالات الصفحة');
        expect(resetBtn, findsOneWidget);
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();

        // تأكيد الحوار
        final confirmBtn = find.text('تأكيد المسح');
        expect(confirmBtn, findsOneWidget);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        // التأكد من ظهور رسالة الأمان
        expect(
          find.textContaining('سجلاتك وقوالبك آمنة تماماً'),
          findsOneWidget,
        );

        // التحقق من بقاء السجل المحفوظ في المستودع دون أي حذف
        final records = await recordRepo.getRecords(
          calculatorType: 'training_calculator',
        );
        expect(records.length, 1);
        expect(records.first.id, 'rec_safe_test');
      },
    );
  });
}
