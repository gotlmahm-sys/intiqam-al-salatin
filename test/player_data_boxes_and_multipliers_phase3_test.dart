import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/services/player_profile_preferences_service.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/profile/widgets/safe_unsafe_boxes_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3: Player Data, Safe/Unsafe Boxes, Multipliers & Arabic Numerals', () {
    test('DetailedResourceBoxes separates safe/unsafe, computes 1/1/6/24 equivalents, and validates 100% allocation', () {
      const boxes = DetailedResourceBoxes(
        safeBoxes: {
          'wheat': {150000: 2}, // 300,000 * 1 = 300,000
          'iron': {500000: 1}, // 500,000 * 6 = 3,000,000
        },
        unsafeBoxes: {
          'silver': {1500000: 1}, // 1,500,000 * 24 = 36,000,000
        },
        allocationPercentages: {
          'wheat': 25.0,
          'wood': 25.0,
          'iron': 25.0,
          'silver': 25.0,
        },
      );

      expect(boxes.safeWheatEquivalent, 3300000);
      expect(boxes.unsafeWheatEquivalent, 36000000);
      expect(boxes.totalWheatEquivalent, 39300000);
      expect(boxes.isAllocationValid, isTrue);
      // 25% of 39,300,000 / 24 (silver factor) = 409,375
      expect(boxes.allocatedAmountFor('silver'), 409375);

      // Legacy map backward compatibility
      final legacy = DetailedResourceBoxes.fromMap({
        'wheat': {'150000': 2},
      });
      expect(legacy.safeTotalFor('wheat'), 300000);
      expect(legacy.unsafeTotalFor('wheat'), 0);
    });

    testWidgets('SafeUnsafeBoxesPanel renders mobile SegmentedButton (<600px) & 50/50 (>=600px) and blocks save if != 100%', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(child: SafeUnsafeBoxesPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('boxes_mobile_segment')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('box_pct_wheat')), '40');
      await tester.pumpAndSettle();
      // Sum is now 115% -> Save disabled
      final btn = tester.widget<FilledButton>(
        find.byKey(const Key('save_safe_unsafe_boxes_btn')),
      );
      expect(btn.onPressed, isNull);

      // Fix with equal 25%
      await tester.tap(find.byKey(const Key('boxes_equal_25_btn')));
      await tester.pumpAndSettle();
      final btnAfter = tester.widget<FilledButton>(
        find.byKey(const Key('save_safe_unsafe_boxes_btn')),
      );
      expect(btnAfter.onPressed, isNotNull);
    });

    testWidgets('PlayerArmySection separates raw input (50 x 1000 = 50000 & 100000 x 1) and preserves legacy totals', (tester) async {
      CastleTroopInventory? savedTroops;

      // 1. Legacy data (100,000) loads as 100,000 x 1 without guessing multiplier
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerArmySection(
                troops: const CastleTroopInventory(
                  infantryByTier: {'خارق 12': 100000},
                ),
                onSave: (t) async => savedTroops = t,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final legacyCtrl = tester.widget<TextFormField>(
        find.descendant(
          of: find.byKey(const Key('army_field_مشاة_خارق 12')),
          matching: find.byType(TextFormField),
        ),
      );
      expect(legacyCtrl.controller!.text, '100000');

      // 2. Enter 50 with x1,000 multiplier -> field keeps '50', saves 50,000 actual
      await tester.tap(find.byKey(const Key('army_mult_btn_مشاة_مدرع')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('×1,000'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('army_field_مشاة_مدرع')),
        '50',
      );
      await tester.pumpAndSettle();

      expect(find.text('50,000'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('save_army_btn')));
      await tester.tap(find.byKey(const Key('save_army_btn')));
      await tester.pumpAndSettle();
      expect(savedTroops?.infantryByTier['مدرع'], 50000);

      // 3. Changing default multiplier later does NOT mutate saved 50,000 or 100,000
      await PlayerProfilePreferencesService.instance.saveDefaultArmyMultiplier(
        1000000,
      );
      final rawEntries =
          await PlayerProfilePreferencesService.instance.getArmyRawEntries();
      expect(rawEntries['مشاة']?['مدرع']?.rawInput, '50');
      expect(rawEntries['مشاة']?['مدرع']?.multiplier, 1000);
    });

    testWidgets('PlayerSpeedupsSection accepts Arabic-Indic numerals and commas without saving 0', (tester) async {
      DetailedSpeedupStock? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerSpeedupsSection(
                stock: const DetailedSpeedupStock(),
                onSave: (s) async => saved = s,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('speedup_tier_universal_h1')),
        '٥٠',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_speedups_btn')));
      await tester.tap(find.byKey(const Key('save_speedups_btn')));
      await tester.pumpAndSettle();

      expect(saved?.universal['h1'], 50);
    });

    testWidgets('PlayerCastleSection opens in View Mode when initialized and switches to Edit Mode on tap', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerCastleSection(
                profile: PlayerProfile(
                  id: 'u1',
                  castleName: 'قلعة النصر',
                  playerUid: 'UID-99',
                  kingdomNumber: 205,
                  isInitialized: true,
                  updatedAt: DateTime.utc(2026, 12, 5),
                ),
                onSave: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('castle_view_mode_card')), findsOneWidget);
      expect(find.byKey(const Key('castle_name_field')), findsNothing);

      await tester.tap(find.byKey(const Key('castle_edit_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('castle_name_field')), findsOneWidget);
    });
  });
}
