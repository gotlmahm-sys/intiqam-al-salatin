import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/screens/speedup_converter_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Stage 2 Speedup Converter UI renders, computes allocation and saves record',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SpeedupConverterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify main sections
      expect(find.text('محول وموزع التسريعات'), findsOneWidget);
      expect(find.text('إجمالي رصيد التسريع المتاح'), findsOneWidget);
      expect(
        find.textContaining('1. إدخال المخزون الفعلي للتسريعات'),
        findsOneWidget,
      );

      final mainList = find.byKey(const Key('speedup_converter_main_list'));

      // Drag down to reveal section 2 and allocation result card
      await tester.drag(mainList, const Offset(0, -350));
      await tester.pumpAndSettle();

      final section2Text = find.textContaining(
        '2. موزع التسريعات وتحديد الاستهلاك',
      );
      expect(section2Text, findsOneWidget);

      await tester.drag(mainList, const Offset(0, -350));
      await tester.pumpAndSettle();

      final allocCardText = find.text('نتيجة التوزيع الأمثل (أقل هدر وفائض)');
      expect(allocCardText, findsOneWidget);

      // Verify target allocation result
      expect(find.textContaining('الكمية المطلوبة (الهدف):'), findsOneWidget);
      expect(find.textContaining('المدة الناتجة والمغطاة:'), findsOneWidget);

      // Save record
      final saveBtn = find.byKey(const Key('save_speedup_record_btn'));
      await tester.drag(mainList, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(saveBtn, findsOneWidget);

      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('تم حفظ توزيع التسريعات في السجل المحلي بنجاح.'),
        findsOneWidget,
      );
    },
  );
}
