import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/widgets/unified_arabic_number.dart';
import 'package:intiqam_flutter/core/widgets/unified_form_fields.dart';
import 'package:intiqam_flutter/profile/models/player_profile_preferences.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  group('Session 1: Design System & Shared Numeric Components', () {
    testWidgets(
      'UnifiedQuantityField distinguishes null vs 0, places number left and unit right in RTL, and supports Next/Done',
      (tester) async {
        double? val;
        bool nextCalled = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => Center(
                    child: SizedBox(
                      width: 240,
                      child: UnifiedQuantityField(
                        value: val,
                        enableUnitSelector: false,
                        onNext: () => nextCalled = true,
                        onChanged: (v) => setState(() => val = v),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Null state: empty TextField, no '0' text
        expect(find.text('0'), findsNothing);
        expect(find.byType(TextField), findsOneWidget);

        // Verify TextInputAction.next when onNext is provided
        final tf = tester.widget<TextField>(find.byType(TextField));
        expect(tf.textInputAction, TextInputAction.next);

        // Enter 125500000 and unfocus -> displays 125.5 on LEFT and مليون on RIGHT
        await tester.enterText(find.byType(TextField), '125500000');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        expect(nextCalled, isTrue);

        // Rebuild with non-null value and unfocused state
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 240,
                    child: UnifiedQuantityField(
                      value: 125500000,
                      enableUnitSelector: false,
                      onChanged: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final numFinder = find.text('125.5');
        final unitFinder = find.text('مليون');
        expect(numFinder, findsOneWidget);
        expect(unitFinder, findsOneWidget);

        final numRect = tester.getRect(numFinder);
        final unitRect = tester.getRect(unitFinder);
        expect(numRect.left, lessThan(unitRect.left));

        // Verify unit color #476DA8 and number color #111827
        final numText = tester.widget<Text>(numFinder);
        final unitText = tester.widget<Text>(unitFinder);
        expect(numText.style?.color, AppColors.lightNumericText);
        expect(unitText.style?.color, ArabicNumberFormatter.unitColorLight);
      },
    );

    testWidgets(
      'UnifiedNumericField supports compact mode, inline unit, Null vs Zero, and TextInputAction.next',
      (tester) async {
        final ctrl = TextEditingController();
        final values = <double?>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 220,
                    child: UnifiedNumericField(
                      controller: ctrl,
                      label: '',
                      unitLabel: 'مليون',
                      compact: true,
                      onNext: () {},
                      onChanged: values.add,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration?.hintText, isNull);
        expect(field.textInputAction, TextInputAction.next);
        expect(find.text('مليون'), findsOneWidget);

        await tester.enterText(find.byType(TextFormField), '0');
        await tester.pump();
        expect(values.last, 0.0);

        await tester.enterText(find.byType(TextFormField), '');
        await tester.pump();
        expect(values.last, isNull);
      },
    );

    test('ResourceMultiplierOption factors match approved constants', () {
      expect(ResourceMultiplierPreset.factorForMode('1'), 1);
      expect(ResourceMultiplierPreset.factorForMode('10000'), 10000);
      expect(ResourceMultiplierPreset.factorForMode('100000'), 100000);
      expect(ResourceMultiplierPreset.factorForMode('1000000'), 1000000);
      expect(ResourceMultiplierPreset.factorForMode('1000000000'), 1000000000);
    });
  });
}
