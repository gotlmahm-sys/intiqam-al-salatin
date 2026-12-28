import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/widgets/compact_popup_menu.dart';
import 'package:intiqam_flutter/core/widgets/unified_form_fields.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/profile/services/optional_box_engine.dart';
import 'package:intiqam_flutter/profile/widgets/optional_boxes_calculator_view.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OptionalBoxEngine', () {
    test('single output mode matches confirmed lamp upgrade box rates', () {
      final emberRes = OptionalBoxEngine.calculateSingleOutput(
        definitions: kConfirmedOptionalBoxDefinitions,
        ownedBoxes: const {'lamp_upgrade_box': 500},
        targetOutputId: 'flame_ember',
      );
      expect(emberRes.totalsByOutput['flame_ember'], 500);
      expect(emberRes.totalUsedBoxes, 500);
      expect(emberRes.totalRemainingBoxes, 0);

      final starRes = OptionalBoxEngine.calculateSingleOutput(
        definitions: kConfirmedOptionalBoxDefinitions,
        ownedBoxes: const {'lamp_upgrade_box': 500},
        targetOutputId: 'star_stone',
      );
      expect(starRes.totalsByOutput['star_stone'], 5000);
      expect(starRes.totalUsedBoxes, 500);
      expect(starRes.totalRemainingBoxes, 0);
    });

    test('mixed distribution never double-uses boxes and stays integer-only', () {
      const customBox = OptionalBoxDefinition(
        id: 'ember_only_box',
        name: 'صندوق جمرة فقط',
        description: '2 جمرة لهب',
        quantityPerBox: {'flame_ember': 2},
        displayOrder: 2,
      );

      final res = OptionalBoxEngine.calculateMixedDistribution(
        definitions: [
          ...kConfirmedOptionalBoxDefinitions,
          customBox,
        ],
        ownedBoxes: const {
          'lamp_upgrade_box': 100,
          'ember_only_box': 20,
        },
        primaryOutputId: 'flame_ember',
        primaryTargetQty: 50,
        secondaryOutputId: 'star_stone',
      );

      // Should exhaust ember_only_box first (20 * 2 = 40 embers),
      // then use 10 lamp_upgrade_box for remaining 10 embers,
      // leaving 90 lamp_upgrade_box -> 900 star stones!
      expect(res.totalsByOutput['flame_ember'], 50);
      expect(res.totalsByOutput['star_stone'], 900);
      expect(res.totalUsedBoxes, 120);
      expect(res.totalRemainingBoxes, 0);
      expect(res.targetShortfall, 0);
      expect(res.targetSurplus, 0);
    });

    test('reports shortfall accurately when owned boxes are insufficient', () {
      final res = OptionalBoxEngine.calculateMixedDistribution(
        definitions: kConfirmedOptionalBoxDefinitions,
        ownedBoxes: const {'lamp_upgrade_box': 50},
        primaryOutputId: 'flame_ember',
        primaryTargetQty: 80,
        secondaryOutputId: 'star_stone',
      );

      expect(res.totalsByOutput['flame_ember'], 50);
      expect(res.totalsByOutput['star_stone'], 0);
      expect(res.targetShortfall, 30);
    });
  });

  group('HomeScreen header & active search buttons', () {
    testWidgets('hides account switcher and shows theme + notifications', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('account_switcher_btn')), findsNothing);
      expect(find.byKey(const Key('home_theme_toggle_btn')), findsOneWidget);
      expect(find.byKey(const Key('home_notifications_btn')), findsOneWidget);

      // Tap recent searches button and verify it turns primary blue
      final recentBtnFinder = find.byKey(const Key('home_recent_searches_btn'));
      await tester.tap(recentBtnFinder);
      await tester.pumpAndSettle();

      final btn = tester.widget<OutlinedButton>(recentBtnFinder);
      final bg = btn.style?.backgroundColor?.resolve({});
      expect(bg, AppColors.lightPrimary);
      final fg = btn.style?.foregroundColor?.resolve({});
      expect(fg, Colors.white);
    });
  });

  group('CompactPopupMenu', () {
    testWidgets('single select returns chosen value and stays compact', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    picked = await showCompactSingleSelectDialog<String>(
                      context: ctx,
                      title: 'اختر المستوى',
                      selectedValue: '2',
                      options: const [
                        CompactPopupOption(value: '1', label: 'مستوى 1'),
                        CompactPopupOption(value: '2', label: 'مستوى 2'),
                        CompactPopupOption(value: '3', label: 'مستوى 3'),
                      ],
                    );
                  },
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      expect(find.text('اختر المستوى'), findsOneWidget);

      await tester.tap(find.text('مستوى 3'));
      await tester.pumpAndSettle();
      expect(picked, '3');
    });
  });

  group('Kingdom drops formula check', () {
    test('uses floor division by 500 without rounding up', () {
      int calc(int water, int tears) => water + (tears / 500.0).floor();
      expect(calc(50, 250), 50); // 50.5 -> 50 (not 51)
      expect(calc(50, 499), 50);
      expect(calc(50, 500), 51);
      expect(calc(0, 1000), 2);
    });
  });

  group('UnifiedSaveConfirmButton & OptionalBoxesCalculatorView', () {
    testWidgets('save button is green and centered compactly by default', (
      tester,
    ) async {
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
      expect(
        find.descendant(
          of: find.byType(UnifiedSaveConfirmButton),
          matching: find.byType(Center),
        ),
        findsWidgets,
      );
      final btn = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(
        btn.style?.backgroundColor?.resolve({}),
        AppColors.confirmGreen,
      );
    });

    testWidgets('OptionalBoxesCalculatorView computes live single output', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(12),
                child: OptionalBoxesCalculatorView(),
              ),
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('opt_box_count_lamp_upgrade_box')),
        '500',
      );
      await tester.pumpAndSettle();

      expect(find.text('500'), findsWidgets);
      expect(find.text('الصناديق المستخدمة: 500'), findsOneWidget);
    });
  });
}
