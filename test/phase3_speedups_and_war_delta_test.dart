import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child, {double width = 390}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: MediaQuery(
        data: MediaQueryData(size: Size(width, 844)),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3: Unified Speedups UI (A01–A17, A33)', () {
    testWidgets(
      'shows 2 sections, unified table (الفئة | الحرة | التدريب | العلاج), correct combined totals without double counting free',
      (tester) async {
        // 100h free, 200h training, 300h healing => 300h, 400h, 600h
        const stock = DetailedSpeedupStock(
          universal: {'h1': 100},
          training: {'h1': 200},
          healing: {'h1': 300},
          boxes2h: 10,
          gloryCoins: 500,
        );
        await tester.pumpWidget(
          _wrap(
            PlayerSpeedupsSection(
              stock: stock,
              onSave: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Two main sections only
        expect(find.byKey(const Key('speedups_section_basic')), findsOneWidget);
        expect(find.byKey(const Key('speedups_section_boxes_glory')), findsOneWidget);
        expect(find.text('الفئة'), findsOneWidget);
        expect(find.text('الحرة'), findsOneWidget);
        expect(find.text('التدريب'), findsOneWidget);
        expect(find.text('العلاج'), findsOneWidget);

        // Combined totals without double counting free (100+200=300, 100+300=400, 100+200+300=600)
        expect(
          find.descendant(
            of: find.byKey(const Key('spd_total_free_train')),
            matching: find.text('300'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('spd_total_free_heal')),
            matching: find.text('400'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('spd_total_all_basic')),
            matching: find.text('600'),
          ),
          findsOneWidget,
        );

        // Switch to Section 2: boxes2h + glory stones + isolated custom healing
        await tester.tap(find.byKey(const Key('speedups_section_boxes_glory')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('speedups_boxes2h_card')), findsOneWidget);
        expect(find.byKey(const Key('speedups_glory_card')), findsOneWidget);
        expect(find.byKey(const Key('speedups_custom_healing_card')), findsOneWidget);
      },
    );

    testWidgets('hiding a column removes it without deleting stock', (tester) async {
      const stock = DetailedSpeedupStock(
        universal: {'h1': 10},
        training: {'h1': 20},
        healing: {'h1': 30},
      );
      await tester.pumpWidget(
        _wrap(
          PlayerSpeedupsSection(
            stock: stock,
            onSave: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('speedups_display_settings_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('spd_toggle_type_training')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إغلاق'));
      await tester.pumpAndSettle();

      // Column hidden, yet combined total still preserves training (10+20+30=60)
      expect(find.byKey(const Key('spd_col_total_training')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('spd_total_all_basic')),
          matching: find.text('60'),
        ),
        findsOneWidget,
      );
    });

    for (final w in [320.0, 375.0, 390.0, 430.0]) {
      testWidgets('renders without overflow at ${w.toInt()}px', (tester) async {
        tester.view.physicalSize = Size(w, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());
        await tester.pumpWidget(
          _wrap(
            PlayerSpeedupsSection(
              stock: const DetailedSpeedupStock(
                universal: {'h1': 100},
                training: {'h1': 200},
                healing: {'h1': 300},
              ),
              onSave: (_) async {},
            ),
            width: w,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
