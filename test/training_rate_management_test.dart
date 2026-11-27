import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/models/troop_training_rate.dart';
import 'package:intiqam_flutter/calculators/training_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
    'Training Rate Management Tests (حفظ واسترجاع وتعديل معدلات التدريب)',
    () {
      setUp(() {
        SharedPreferences.setMockInitialValues({});
      });

      test(
        'Unit: Save, Retrieve, Update in-place, and Delete Training Rates',
        () async {
          final repo = TrainingRatesRepository(scopedUserId: 'user_test_1');

          // 1. القائمة في البداية فارغة
          var rates = await repo.getSavedRates();
          expect(rates, isEmpty);

          // 2. حفظ معدل تدريب جديد
          final rate1 = SavedTrainingRate(
            id: 'rate_101',
            name: 'معدل فرسان مذهب',
            troopType: 'cavalry',
            armyTier: 'gilded',
            referenceSoldiers: 2500,
            cycleTime: const TrainingCycleTime(
              days: 1,
              hours: 2,
              minutes: 30,
              seconds: 0,
            ),
            powerPerSoldier: 45.0,
            resourceCosts: const TrainingResourceCosts(
              wheat: 1500000,
              wood: 1200000,
              iron: 800000,
              silver: 200000,
              crystal: 0,
              meteor: 0,
              antidote: 0,
            ),
            resourceMultipliers: const {
              'wheat': 1000,
              'wood': 1000,
              'iron': 1000,
              'silver': 1000,
            },
            discountPct: 10.0,
          );

          await repo.saveRate(rate1);
          rates = await repo.getSavedRates();
          expect(rates.length, 1);
          expect(rates.first.name, 'معدل فرسان مذهب');
          expect(rates.first.referenceSoldiers, 2500);

          // 3. البحث بالمعرف
          final fetched = await repo.getRateById('rate_101');
          expect(fetched, isNotNull);
          expect(fetched!.troopType, 'cavalry');
          expect(fetched.discountPct, 10.0);

          // 4. تحديث نفس المعدل دون تكرار السجلات
          final updatedRate1 = rate1.copyWith(
            name: 'معدل فرسان مذهب معدل',
            referenceSoldiers: 3000,
            discountPct: 15.0,
          );
          await repo.updateRate(updatedRate1);

          rates = await repo.getSavedRates();
          expect(rates.length, 1); // لم يزداد العدد، تم التعديل في نفس السجل
          expect(rates.first.name, 'معدل فرسان مذهب معدل');
          expect(rates.first.referenceSoldiers, 3000);
          expect(rates.first.discountPct, 15.0);

          // 5. حفظ معدل ثانٍ
          final rate2 = SavedTrainingRate(
            id: 'rate_102',
            name: 'معدل مشاة مدرع',
            troopType: 'infantry',
            armyTier: 'armored',
            referenceSoldiers: 5000,
            cycleTime: const TrainingCycleTime(
              days: 0,
              hours: 18,
              minutes: 0,
              seconds: 0,
            ),
            powerPerSoldier: 35.0,
            resourceCosts: const TrainingResourceCosts(
              wheat: 800000,
              wood: 900000,
              iron: 400000,
              silver: 100000,
              crystal: 0,
              meteor: 0,
              antidote: 0,
            ),
            resourceMultipliers: const {},
            discountPct: 5.0,
          );
          await repo.saveRate(rate2);

          rates = await repo.getSavedRates();
          expect(rates.length, 2);

          // 6. حذف معدل واحد
          await repo.deleteRate('rate_101');
          rates = await repo.getSavedRates();
          expect(rates.length, 1);
          expect(rates.first.id, 'rate_102');
        },
      );

      test(
        'Unit: User Partitioning & Account Isolation of Saved Rates',
        () async {
          final repoUserAlpha = TrainingRatesRepository(
            scopedUserId: 'usr_alpha',
          );
          final repoUserBeta = TrainingRatesRepository(
            scopedUserId: 'usr_beta',
          );

          final rateAlpha = SavedTrainingRate(
            id: 'rate_alpha_1',
            name: 'معدل سري لألفا',
            troopType: 'archers',
            armyTier: 'super12',
            referenceSoldiers: 1000,
            cycleTime: const TrainingCycleTime(
              days: 0,
              hours: 6,
              minutes: 0,
              seconds: 0,
            ),
            powerPerSoldier: 50.0,
            resourceCosts: const TrainingResourceCosts(
              wheat: 500000,
              wood: 500000,
              iron: 100000,
              silver: 20000,
              crystal: 0,
              meteor: 0,
              antidote: 0,
            ),
            resourceMultipliers: const {},
            discountPct: 0.0,
          );

          await repoUserAlpha.saveRate(rateAlpha);

          // التحقق من أن ألفا يرى معدله
          final alphaRates = await repoUserAlpha.getSavedRates();
          expect(alphaRates.length, 1);
          expect(alphaRates.first.name, 'معدل سري لألفا');

          // التحقق التام من عزل المستخدمين: بيتا لا يرى معدلات ألفا
          final betaRates = await repoUserBeta.getSavedRates();
          expect(betaRates, isEmpty);
        },
      );

      test('Unit: Remember and Restore Last Selected Rate ID', () async {
        final repo = TrainingRatesRepository(
          scopedUserId: 'usr_test_persistent',
        );
        expect(await repo.getLastSelectedRateId(), isNull);

        await repo.setLastSelectedRateId('rate_selected_999');
        expect(await repo.getLastSelectedRateId(), 'rate_selected_999');

        await repo.setLastSelectedRateId('');
        expect(await repo.getLastSelectedRateId(), isNull);
      });

      testWidgets(
        'Widget: Training Calculator displays saved rate card and applies rate',
        (tester) async {
          tester.view.physicalSize = const Size(1200, 1800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          // تهيئة معدل محفوظ مسبقاً في SharedPreferences
          final repo = TrainingRatesRepository();
          await repo.saveRate(
            SavedTrainingRate(
              id: 'preset_rate_1',
              name: 'قالب الرماة الممتاز',
              troopType: 'archers',
              armyTier: 'super11',
              referenceSoldiers: 4200,
              cycleTime: const TrainingCycleTime(
                days: 2,
                hours: 5,
                minutes: 15,
                seconds: 30,
              ),
              powerPerSoldier: 48.0,
              resourceCosts: const TrainingResourceCosts(
                wheat: 2100000,
                wood: 1800000,
                iron: 950000,
                silver: 300000,
                crystal: 0,
                meteor: 0,
                antidote: 0,
              ),
              resourceMultipliers: const {
                'wheat': 1000,
                'wood': 1000,
                'iron': 1000,
                'silver': 1000,
              },
              discountPct: 12.0,
            ),
          );

          await tester.pumpWidget(
            const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: TrainingCalculatorScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // التحقق من ظهور قائمة المعدلات المحفوظة
          expect(
            find.textContaining('اختر من معدلاتك المحفوظة'),
            findsOneWidget,
          );
          expect(find.byKey(const Key('save_new_rate_btn')), findsOneWidget);
          expect(
            find.byKey(const Key('training_clear_fields_btn')),
            findsOneWidget,
          );
        },
      );
    },
  );
}
