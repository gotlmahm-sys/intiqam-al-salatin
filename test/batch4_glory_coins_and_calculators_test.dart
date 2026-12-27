import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/healing_calculator_screen.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/coordinator/widgets/coordinator_feature_overview_panel.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('1. DetailedSpeedupStock preserves marchSpeedup25, marchSpeedup50, and gloryCoins', () {
    const stock = DetailedSpeedupStock(
      universal: {'h1': 5},
      boxes2h: 3,
      marchSpeedup25: 12,
      marchSpeedup50: 4,
      gloryCoins: 250000,
    );
    final decoded = DetailedSpeedupStock.fromMap(stock.toMap());
    expect(decoded.marchSpeedup25, equals(12));
    expect(decoded.marchSpeedup50, equals(4));
    expect(decoded.gloryCoins, equals(250000));
    expect(decoded.boxes2h, equals(3));
    expect(decoded.universal['h1'], equals(5));
  });

  testWidgets('2. PlayerSpeedupsSection renders march 25%/50% & glory coins multipliers', (tester) async {
    DetailedSpeedupStock? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: PlayerSpeedupsSection(
              stock: const DetailedSpeedupStock(),
              onSave: (s) async => saved = s,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('speedup_type_march_glory')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('speedup_march25_field')), findsOneWidget);
    expect(find.byKey(const Key('speedup_march50_field')), findsOneWidget);
    expect(find.byKey(const Key('speedup_glory_coins_field')), findsOneWidget);
    expect(find.byKey(const Key('glory_mult_1000')), findsOneWidget);
    expect(find.byKey(const Key('glory_mult_1000000')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('speedup_march25_field')), '7');
    await tester.enterText(find.byKey(const Key('speedup_glory_coins_field')), '25');
    await tester.ensureVisible(find.byKey(const Key('glory_mult_1000')));
    await tester.tap(find.byKey(const Key('glory_mult_1000')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('save_speedups_btn')));
    await tester.tap(find.byKey(const Key('save_speedups_btn')));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.marchSpeedup25, equals(7));
    expect(saved!.gloryCoins, equals(25000));
  });

  testWidgets('3. HealingCalculatorScreen displays all 5 war types & Glory War mode switch', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HealingCalculatorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final k in const ['legendary', 'cloud', 'pyramid', 'desert', 'glory']) {
      expect(find.byKey(Key('healing_war_type_$k')), findsOneWidget);
    }

    await tester.tap(find.byKey(const Key('healing_war_type_glory')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('glory_mode_coins_chip')), findsOneWidget);
    expect(find.byKey(const Key('glory_mode_speedups_chip')), findsOneWidget);
  });

  testWidgets('4. TrainingCalculatorScreen hides meteor/antidote for Super12 & crystal for Super11', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TrainingCalculatorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مدرع'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tier_gilded')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خارق 12').last);
    await tester.pumpAndSettle();
    expect(find.text('نيزك'), findsNothing);
    expect(find.text('ترياق'), findsNothing);
    expect(find.text('بلور'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tier_super12')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خارق 11').last);
    await tester.pumpAndSettle();
    expect(find.text('بلور'), findsNothing);
    expect(find.text('نيزك'), findsOneWidget);
  });

  testWidgets('5. CoordinatorFeatureOverviewPanel allows adding new input type from Feature Registry', (tester) async {
    UnifiedFeatureService.instance.clearForTesting();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: CoordinatorFeatureOverviewPanel(
                coordinatorUserId: 'coord_1',
                coordinatorRole: AppRole.coordinator,
                kingdomNumber: 1205,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('coord_add_input_type_btn')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new_input_type_key_field')), 'dragon_gems');
    await tester.enterText(find.byKey(const Key('new_input_type_name_field')), 'أحجار التنين');
    await tester.tap(find.byKey(const Key('confirm_add_input_type_btn')));
    await tester.pumpAndSettle();

    expect(UnifiedFeatureService.instance.getSpec('dragon_gems')?.displayName, equals('أحجار التنين'));
    expect(find.text('أحجار التنين'), findsWidgets);
  });
}
