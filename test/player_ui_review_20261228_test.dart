import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/widgets/keyboard_accessory_bar.dart';
import 'package:intiqam_flutter/core/widgets/unified_arabic_number.dart';
import 'package:intiqam_flutter/core/widgets/unified_form_fields.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('تنسيق الأرقام والوحدات العربية (RTL)', () {
    test('formatParts يدعم ألف ومليون ومليار بدون تقريب مخل', () {
      final p450k = ArabicNumberFormatter.formatParts(450000);
      expect(p450k.numberText, '450');
      expect(p450k.unitLabel, 'ألف');

      final p15m = ArabicNumberFormatter.formatParts(1500000);
      expect(p15m.numberText, '1.5');
      expect(p15m.unitLabel, 'مليون');

      final p24b = ArabicNumberFormatter.formatParts(2400000000);
      expect(p24b.numberText, '2.4');
      expect(p24b.unitLabel, 'مليار');
    });

    test('formatFullNumber يعرض الرقم الكامل دون اختصار للقوة القتالية', () {
      expect(ArabicNumberFormatter.formatFullNumber(123456789), '123,456,789');
      expect(ArabicNumberFormatter.formatFullNumber(null), '—');
    });

    test('formatHoursParts يعرض 150 ساعة مع الوحدة الصحيحة', () {
      final h150 = ArabicNumberFormatter.formatHoursParts(150);
      expect(h150.numberText, '150');
      expect(h150.unitLabel, 'ساعة');
    });
  });

  group('نسب تحويل الصناديق والتوزيع التتابعي', () {
    test('النسب الموحدة: قمح=1، خشب=1، حديد=6، فضة=24، فضة=4 حديد', () {
      expect(ResourceConversionRates.wheatToWheat, 1.0);
      expect(ResourceConversionRates.woodToWheat, 1.0);
      expect(ResourceConversionRates.ironToWheat, 6.0);
      expect(ResourceConversionRates.silverToWheat, 24.0);
      expect(ResourceConversionRates.silverToIron, 4.0);
    });

    test('مثال التوزيع التتابعي الإلزامي: 240M -> 10M حديد -> 5M فضة -> 60M متبقي', () {
      const initialPoolWheatEq = 240000000.0;
      const ironSelected = 10000000.0;
      final afterIron = initialPoolWheatEq -
          (ironSelected * ResourceConversionRates.getFactor('iron'));
      expect(afterIron, 180000000.0);

      const silverSelected = 5000000.0;
      final afterSilver = afterIron -
          (silverSelected * ResourceConversionRates.getFactor('silver'));
      expect(afterSilver, 60000000.0);
    });
  });

  group('قواعد حساب العلاج والفئات الإضافية الخاصة', () {
    test('استبعاد الفئات الخاصة افتراضياً وطلبها بالاسم أو شامل المختارة', () {
      const stock = DetailedSpeedupStock(
        healing: {'h1': 100}, // 100 ساعة علاج عادي
        customHealingCategories: [
          CustomHealingSpeedupCategory(
            id: 'cloud_1',
            name: 'سحاب',
            minutesPerUnit: 120,
            count: 20, // 40 ساعة
          ),
          CustomHealingSpeedupCategory(
            id: 'pyramid_1',
            name: 'هرم',
            minutesPerUnit: 60,
            count: 10, // 10 ساعات
          ),
        ],
      );

      expect(stock.healingHours, 100.0);
      expect(stock.customHealingCategoryHours('سحاب'), 40.0);
      expect(stock.customHealingCategoryHours('هرم'), 10.0);
      expect(stock.healingHoursIncluding(['سحاب']), 140.0);
      expect(stock.healingHoursIncluding(['هرم']), 110.0);
      expect(stock.healingHoursIncluding(['سحاب', 'هرم']), 150.0);

      // التحقق من التسلسل والاستعادة (serialization)
      final restored = DetailedSpeedupStock.fromMap(stock.toMap());
      expect(restored.healingHours, 100.0);
      expect(restored.customHealingCategories.length, 2);
      expect(restored.customHealingCategoryHours('سحاب'), 40.0);
    });
  });

  group('اختبارات الواجهات الموحدة والاستجابة للهاتف', () {
    testWidgets('UnifiedSaveConfirmButton يستخدم اللون الأزرق الملكي المعتمد', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: UnifiedSaveConfirmButton(
              label: 'حفظ',
              onPressed: () {},
            ),
          ),
        ),
      );
      final btn = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      final bg = btn.style?.backgroundColor?.resolve({});
      expect(bg, AppColors.lightPrimary);
    });

    testWidgets('UnifiedDecimalField يعيد null عند الفراغ وليس 0', (tester) async {
      final ctrl = TextEditingController(text: '5');
      double? lastVal = 999;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: UnifiedDecimalField(
              controller: ctrl,
              onValidChanged: (v) => lastVal = v,
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), '');
      await tester.pump();
      expect(lastVal, isNull);
    });

    testWidgets('UnifiedQuantityDisplay يعرض الوحدة يسار الرقم في RTL', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: UnifiedQuantityDisplay(value: 1500000),
              ),
            ),
          ),
        ),
      );

      final numDx = tester.getCenter(find.text('1.5')).dx;
      final unitDx = tester.getCenter(find.text('مليون')).dx;
      // في العربية RTL: الوحدة تكون على يسار الرقم (dx أصغر)
      expect(unitDx, lessThan(numDx));
    });

    for (final width in [320.0, 375.0, 390.0, 430.0]) {
      testWidgets(
        'UnifiedSectionActionsBar بدون overflow على عرض ${width.toInt()}px',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: UnifiedSectionActionsBar(
                    onRanking: () {},
                    onStats: () {},
                    onSharing: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('ترتيب المملكة'), findsOneWidget);
          expect(find.text('الإحصائيات'), findsOneWidget);
          expect(find.text('المشاركة والصلاحيات'), findsOneWidget);
        },
      );

      testWidgets(
        'PlayerSpeedupsSection يعرض التبويبات الخمسة بدون overflow على ${width.toInt()}px',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: PlayerSpeedupsSection(
                    stock: const DetailedSpeedupStock(
                      healing: {'h1': 100},
                      boxes2h: 10,
                    ),
                    onSave: (_) async {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('speedup_type_universal')), findsOneWidget);
          expect(find.byKey(const Key('speedup_type_training')), findsOneWidget);
          expect(find.byKey(const Key('speedup_type_healing')), findsOneWidget);
          expect(find.byKey(const Key('speedup_type_boxes2h')), findsOneWidget);
          expect(find.byKey(const Key('speedup_type_march_glory')), findsOneWidget);
        },
      );
    }
  });
}
