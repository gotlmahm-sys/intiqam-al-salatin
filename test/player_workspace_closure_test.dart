import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/models/troop_training_rate.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_resource_chests_view.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapRtl(Widget child, {Size size = const Size(390, 844)}) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  group('PW-EDIT-01 & PW-SHD-01: Castle Edit Mode & Shield UTC', () {
    testWidgets('Edit mode has Cancel/Back/Save and warns on unsaved changes',
        (tester) async {
      final profile = PlayerProfile(
        id: 'p1',
        castleName: 'قلعة المجد',
        playerUid: '123456',
        kingdomNumber: 9901,
        isInitialized: true,
        peaceShieldExpiresAt: DateTime.now().toUtc().add(const Duration(hours: 8)),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        wrapRtl(
          PlayerCastleSection(
            profile: profile,
            onSave: (_) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('castle_view_mode_card')), findsOneWidget);
      expect(find.byKey(const Key('shield_notification_status_text')), findsOneWidget);

      await tester.tap(find.byKey(const Key('castle_edit_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('castle_edit_mode_bar')), findsOneWidget);
      expect(find.byKey(const Key('castle_back_to_view_btn')), findsOneWidget);
      expect(find.byKey(const Key('castle_cancel_edit_btn')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('castle_name_field')), 'قلعة معدلة');
      await tester.pump();

      await tester.tap(find.byKey(const Key('castle_cancel_edit_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('discard_castle_changes_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('discard_castle_changes_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('castle_view_mode_card')), findsOneWidget);
    });
  });

  group('PW-SPD-01 & PW-MRC-01: Speedups Summary & No 99 Formula', () {
    testWidgets('Displays 6 summary boxes, removes 99999 helper, supports extra march types',
        (tester) async {
      await tester.pumpWidget(
        wrapRtl(
          PlayerSpeedupsSection(
            stock: const DetailedSpeedupStock(universal: {'h1': 5}, boxes2h: 3),
            onSave: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('speedups_summary_boxes')), findsOneWidget);
      expect(find.byKey(const Key('speedups_99999_helper_btn')), findsNothing);

      await tester.tap(find.byKey(const Key('speedup_type_march_glory')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add_extra_march_speedup_btn')), findsOneWidget);
    });
  });

  group('PW-ARM-01 & PW-TRN-02: Army Direct/Bag & Armored Conversion', () {
    testWidgets('Shows direct and bag fields side-by-side and converts X12 to Armored',
        (tester) async {
      const troops = CastleTroopInventory(
        infantryByTier: {'خارق 12': 10000000, 'مدرع': 1000000},
      );
      await tester.pumpWidget(
        wrapRtl(
          PlayerArmySection(
            troops: troops,
            initialMeteorSafe: 100000000,
            onSave: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('army_field_مشاة_مدرع')), findsOneWidget);
      expect(find.byKey(const Key('army_bag_field_مشاة_مدرع')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('army_convert_armored_btn')));
      await tester.tap(find.byKey(const Key('army_convert_armored_btn')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('armor_conv_units_field')), '7000000');
      await tester.pump();
      await tester.tap(find.byKey(const Key('armor_conv_confirm_btn')));
      await tester.pumpAndSettle();

      // Step 1: Pending conversion reserves X12 without deducting X12 or adding Armored yet
      expect(find.text('10000000'), findsWidgets);
      expect(find.text('1000000'), findsWidgets);
      expect(find.text('تأكيد الاكتمال'), findsOneWidget);

      // Step 2: Confirm completion -> deducts X12 and adds Armored atomically
      await tester.ensureVisible(find.text('تأكيد الاكتمال'));
      await tester.tap(find.text('تأكيد الاكتمال'));
      await tester.pumpAndSettle();

      expect(find.text('3,000,000'), findsWidgets);
      expect(find.text('8,000,000'), findsWidgets);
    });
  });

  group('PW-BOX-01: Resource Chests Percentage Distribution', () {
    testWidgets('Validates distribution sum equals 100%', (tester) async {
      await tester.pumpWidget(wrapRtl(const PlayerResourceChestsView()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chests_distribution_card')), findsOneWidget);
      expect(find.text('المخصص: 100%'), findsOneWidget);
    });
  });

  group('PW-RAT-01: HealingRatesRepository Independent Versioning', () {
    test('Saves, versions, and deletes healing rates independently', () async {
      final repo = HealingRatesRepository();
      final rate = SavedHealingRate(
        id: 'hr_1',
        name: 'علاج الأسطوري',
        warType: 'legendary',
        referenceSoldiers: 1000,
        wheat: 50000,
        wood: 50000,
        speedupSeconds: 120,
      );
      await repo.saveRate(rate);
      var loaded = await repo.getSavedRates();
      expect(loaded.length, 1);
      expect(loaded.first.version, 1);

      await repo.saveRate(rate);
      loaded = await repo.getSavedRates();
      expect(loaded.first.version, 2);

      await repo.deleteRate('hr_1');
      loaded = await repo.getSavedRates();
      expect(loaded, isEmpty);
    });
  });

  group('PW-WAR-01: PlayerWarView Quiet Empty State', () {
    testWidgets('Shows quiet empty state when no active war exists',
        (tester) async {
      await tester.pumpWidget(
        wrapRtl(
          PlayerWarView(
            wars: const [],
            selectedWar: null,
            intervals: const [],
            participants: const [],
            entries: const [],
            onSelectWar: (_) {},
            onSaveEntry: (_) async {},
            onRefresh: () async {},
            onBackToWarsList: () {},
            isDarkMode: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
    });
  });

  group('PW-DS-01 & PW-NAV-01: Responsive Mobile Widths (320, 375, 390, 430)', () {
    for (final width in [320.0, 375.0, 390.0, 430.0]) {
      testWidgets('PlayerProfileScreen renders cleanly at width $width',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: false,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('profile_tab_castle')), findsOneWidget);
        expect(find.byKey(const Key('profile_feature_footer_actions')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
