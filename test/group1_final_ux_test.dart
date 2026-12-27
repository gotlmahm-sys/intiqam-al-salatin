import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/widgets/app_state_view.dart';
import 'package:intiqam_flutter/core/widgets/keyboard_accessory_bar.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_resources_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Group 1: Design System & Unified Numeric Formatting', () {
    test('DecimalInputParser handles thousand separators, Arabic digits, and decimals', () {
      expect(DecimalInputParser.parse('1,000'), 1000.0);
      expect(DecimalInputParser.parse('1,250,000.50'), 1250000.5);
      expect(DecimalInputParser.parse('١٢٣٤٫٥'), 1234.5);
      expect(DecimalInputParser.parse(''), isNull);
      expect(DecimalInputParser.formatWithSeparators(1250000.5), '1,250,000.5');
      expect(DecimalInputParser.formatWithSeparators(1000000), '1,000,000');
    });

    test('SingleDecimalTextInputFormatter formats thousands while preserving cursor and blocking invalid decimals', () {
      final formatter = SingleDecimalTextInputFormatter(allowDecimal: true, formatThousands: true);
      final res = formatter.formatEditUpdate(
        const TextEditingValue(text: '123456'),
        const TextEditingValue(
          text: '1234567',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      expect(res.text, '1,234,567');
      expect(res.selection.baseOffset, 9);

      final intOnly = SingleDecimalTextInputFormatter(allowDecimal: false, formatThousands: true);
      final blocked = intOnly.formatEditUpdate(
        const TextEditingValue(text: '100'),
        const TextEditingValue(
          text: '100.5',
          selection: TextSelection.collapsed(offset: 5),
        ),
      );
      expect(blocked.text, '100');
    });

    test('CoordinatorLevelBounds defaults maxGloryLevel to 70 and DarkTheme iconTheme has high contrast', () {
      const bounds = CoordinatorLevelBounds();
      expect(bounds.maxGloryLevel, 70);
      expect(AppTheme.darkTheme.iconTheme.color, AppColors.darkTextPrimary);
      expect(AppColors.lightNumericText, const Color(0xFF111827));
    });

    testWidgets('UnifiedDecimalField never renders hintText 0 when empty', (tester) async {
      final ctrl = TextEditingController();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: UnifiedDecimalField(
              controller: ctrl,
              hintText: '0',
            ),
          ),
        ),
      );
      final tf = tester.widget<TextField>(find.byType(TextField));
      expect(tf.decoration?.hintText, isNull);
    });
  });

  group('Group 1: Live Summaries, Compact Tables, and Display Modes', () {
    testWidgets('PlayerResourcesSection displays live summary table separating direct+bag from chests total', (tester) async {
      final profile = PlayerProfile.empty().copyWith(isInitialized: true);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerResourcesSection(
                profile: profile,
                onSave: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ملخص وإجماليات الموارد'), findsOneWidget);
      expect(find.text('مباشر + حقيبة'), findsOneWidget);
      expect(find.text('الشامل للصناديق'), findsOneWidget);
      expect(find.byKey(const Key('resources_input_settings_btn')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('res_direct_wheat')), '1000');
      await tester.pump();
      expect(find.byType(CompactSummaryTable), findsOneWidget);
    });

    testWidgets('PlayerSpeedupsSection shows live summary table and updates immediately', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerSpeedupsSection(
                stock: const DetailedSpeedupStock(),
                onSave: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ملخص التسريعات اللحظي'), findsOneWidget);
      expect(find.byKey(const Key('speedups_summary_boxes')), findsOneWidget);
    });

    testWidgets('PlayerArmySection toggles between detailed and tabular views using same data source', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerArmySection(
                troops: const CastleTroopInventory(),
                onSave: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ملخص وإجمالي الجيش الفعلي'), findsOneWidget);
      await tester.tap(find.byKey(const Key('army_mode_table_chip')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('army_tabular_view')), findsOneWidget);
    });
  });
}
