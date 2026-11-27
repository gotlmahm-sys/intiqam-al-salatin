import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/screens/healing_calculator_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Stage 1 Healing Calculator UI renders and calculates correctly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HealingCalculatorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify title and main elements
      expect(find.text('حاسبة العلاج والمورد الحاكم'), findsOneWidget);
      expect(find.byKey(const Key('healing_wounded_input')), findsOneWidget);
      expect(find.byKey(const Key('glory_war_switch')), findsOneWidget);
      expect(find.text('نتائج تحليل العلاج وسقف المعالجة'), findsOneWidget);

      // Verify default calculation (5000 wounded with initial stock and costs)
      expect(find.textContaining('إجمالي المطلوب علاجهم:'), findsOneWidget);
      expect(
        find.textContaining('أقصى عدد يمكن علاجه فعلياً:'),
        findsOneWidget,
      );

      // Test saving record
      final saveBtn = find.byKey(const Key('save_healing_record_btn'));
      await tester.dragUntilVisible(
        saveBtn,
        find.byType(ListView),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(saveBtn, findsOneWidget);

      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('تم حفظ نتيجة العلاج في السجل المحلي بنجاح.'),
        findsOneWidget,
      );

      // Test Glory War toggle
      final glorySwitch = find.byKey(const Key('glory_war_switch'));
      await tester.dragUntilVisible(
        glorySwitch,
        find.byType(ListView),
        const Offset(0, 200),
      );
      await tester.pumpAndSettle();
      await tester.tap(glorySwitch);
      await tester.pumpAndSettle();

      expect(find.text('عملات مجد/جندي'), findsOneWidget);
      expect(find.text('عملات المجد المتاحة'), findsOneWidget);
    },
  );
}
