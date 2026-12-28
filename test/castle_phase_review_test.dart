import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/widgets/keyboard_accessory_bar.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_resources_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );
  }

  testWidgets('KeyboardAwareFormScope hides custom accessory bar', (tester) async {
    final fn = FocusNode();
    final ctrl = TextEditingController();
    addTearDown(fn.dispose);
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      wrap(
        KeyboardAwareFormScope(
          fields: [KeyboardFieldEntry(focusNode: fn, controller: ctrl)],
          child: TextField(focusNode: fn, controller: ctrl),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    expect(find.byType(KeyboardAccessoryBar), findsNothing);
    expect(find.text('تم'), findsNothing);
  });

  testWidgets('Castle section has history btn, line dropdown, no UTC', (tester) async {
    tester.view.physicalSize = const Size(430, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final profile = PlayerProfile.empty(id: 'p1', kingdomNumber: 123).copyWith(
      isInitialized: true,
      castleName: 'قلعة النصر',
      playerUid: '123456',
      allianceTag: 'VIP',
      combatPower: 57000000,
      updatedAt: DateTime(2026, 12, 28),
    );

    await tester.pumpWidget(
      wrap(PlayerCastleSection(profile: profile, onSave: (_) {})),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const Key('castle_power_history_btn')), findsOneWidget);
    expect(find.byKey(const Key('castle_line_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('castle_power_multiplier_dropdown')), findsOneWidget);
    expect(find.textContaining('UTC'), findsNothing);
  });

  testWidgets('Resources shows 3 antidote inputs and updated labels', (tester) async {
    tester.view.physicalSize = const Size(430, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final profile = PlayerProfile.empty(id: 'p1', kingdomNumber: 123).copyWith(
      isInitialized: true,
      updatedAt: DateTime(2026, 12, 28),
    );

    await tester.pumpWidget(
      wrap(PlayerResourcesSection(profile: profile, onSave: (_) async {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('إعدادات التخصيص'), findsOneWidget);
    expect(find.text('التصفير'), findsOneWidget);
    expect(find.byKey(const Key('res_antidote_legendary')), findsOneWidget);
  });

  testWidgets('Speedups shows 5 types, glory stones, no duplicate summary', (tester) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrap(
        PlayerSpeedupsSection(
          stock: const DetailedSpeedupStock(),
          onSave: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حرة'), findsOneWidget);
    expect(find.text('تدريب'), findsOneWidget);
    expect(find.text('علاج'), findsOneWidget);
    expect(find.text('صناديق ساعتين'), findsOneWidget);
    expect(find.text('أحجار المجد'), findsOneWidget);
    expect(find.text('ملخص التسريعات اللحظي'), findsNothing);
    expect(find.text('عدد المسيرة'), findsNothing);
  });

  testWidgets('Army uses tabular mode, storage, tents, scope bar, no meteor card', (tester) async {
    tester.view.physicalSize = const Size(430, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrap(
        PlayerArmySection(
          troops: const CastleTroopInventory(),
          onSave: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('army_mode_detailed_chip')), findsNothing);
    expect(find.byKey(const Key('army_meteor_card')), findsNothing);
    expect(find.byKey(const Key('army_storage_section')), findsOneWidget);
    expect(find.byKey(const Key('army_tents_section')), findsOneWidget);
    expect(find.byKey(const Key('army_scope_castle')), findsOneWidget);
    expect(find.byKey(const Key('army_scope_castle_storage')), findsOneWidget);
    expect(find.byKey(const Key('army_scope_all')), findsOneWidget);
  });
}
