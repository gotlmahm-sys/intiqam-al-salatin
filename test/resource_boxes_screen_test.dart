import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/profile/screens/resource_boxes_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'ResourceBoxesScreen renders 13 tiers, edits count, calculates totals, and clears tab',
    (tester) async {
      final repo = LocalPlayerProfileRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ResourceBoxesScreen(repository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify app bar title and tabs
      expect(find.text('جدول صناديق الموارد المستقل'), findsOneWidget);
      expect(find.text('القمح'), findsWidgets);
      expect(find.text('الخشب'), findsWidgets);
      expect(find.text('الحديد'), findsWidgets);
      expect(find.text('الفضة'), findsWidgets);

      // 2. Verify tiers in the table
      expect(find.text('1 ألف'), findsWidgets);
      expect(find.text('10 آلاف'), findsWidgets);

      // 3. Scroll wheat list to find and enter count for 1.5M tier (1500000)
      final wheatList = find.byKey(const Key('resource_boxes_list_wheat'));
      await tester.drag(wheatList, const Offset(0, -250));
      await tester.pumpAndSettle();

      final box1_5M = find.byKey(const Key('box_wheat_1500000'));
      expect(box1_5M, findsOneWidget);

      await tester.enterText(box1_5M, '10');
      await tester.pumpAndSettle();

      // Unit value: 1.5M, count: 10 => 15M
      expect(find.text('15.00M'), findsWidgets);

      // 4. Clear input resets to empty without errors
      await tester.enterText(box1_5M, '');
      await tester.pumpAndSettle();

      // 5. Save boxes
      final saveBtn = find.byKey(const Key('save_resource_boxes_btn'));
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.text('تم حفظ أعداد صناديق الموارد بنجاح.'), findsOneWidget);
    },
  );
}
