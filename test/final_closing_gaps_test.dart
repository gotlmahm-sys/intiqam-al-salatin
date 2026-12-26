import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/widgets/multi_troop_distribution_card.dart';
import 'package:intiqam_flutter/coordinator/screens/dynamic_table_designer_screen.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_resource_chests_view.dart';
import 'package:intiqam_flutter/war/services/unified_war_service.dart';
import 'package:intiqam_flutter/war/widgets/war_march_countdown_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UnifiedFeatureService.instance.clearForTesting();
    DynamicWarTablesService.instance.clearForTesting();
    UnifiedWarService.instance.clearForTesting();
  });

  testWidgets('1. DynamicTableDesignerScreen adds real rows, names, cell inputs, and edits groups during war', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final tbl = await DynamicWarTablesService.instance.createTable(
      warId: 'war_real_1',
      kingdomNumber: 1205,
      name: 'جدول خصم حقيقي',
      tableType: DynamicTableType.opponent,
      columns: const [
        DynamicTableColumnDef(
          id: 'c_army',
          featureKey: 'player_troops',
          columnLabel: 'الجيش',
          displayOrder: 1,
        ),
      ],
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DynamicTableDesignerScreen(
            warId: 'war_real_1',
            kingdomNumber: 1205,
            currentUserId: 'coord_1',
            currentUserName: 'المنسق',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(Key('add_table_row_btn_${tbl.id}')));
    await tester.tap(find.byKey(Key('add_table_row_btn_${tbl.id}')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(Key('table_row_name_input_${tbl.id}_0')),
      'خصم الشمال',
    );
    await tester.enterText(
      find.byKey(Key('table_cell_input_${tbl.id}_0_c_army')),
      '250000',
    );
    await tester.pumpAndSettle();

    expect(find.text('خصم الشمال'), findsOneWidget);
    expect(find.text('250000'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('war_group_name_input')));
    await tester.enterText(find.byKey(const Key('war_group_name_input')), 'مجموعة الطليعة');
    await tester.tap(find.byKey(const Key('create_war_group_btn')));
    await tester.pumpAndSettle();
    expect(find.text('مجموعة الطليعة'), findsOneWidget);

    final grp = DynamicWarTablesService.instance.groups.first;
    await tester.ensureVisible(find.byKey(Key('delete_war_group_${grp.id}')));
    await tester.tap(find.byKey(Key('delete_war_group_${grp.id}')));
    await tester.pumpAndSettle();
    expect(DynamicWarTablesService.instance.groups, isEmpty);
  });

  testWidgets('2. WarMarchCountdownWidget shows Renew button at 00:00:00 and keeps player visible', (tester) async {
    final warSvc = UnifiedWarService.instance;
    final march = await warSvc.launchMarch(
      warId: 'war_march_1',
      kingdomNumber: 1205,
      senderUserId: 'coord_1',
      senderName: 'المنسق',
      targetName: 'قائد الخصم',
      marchType: WarMarchType.rally,
      duration: const Duration(seconds: 5),
      isOpponentRally: true,
    );
    warSvc.markMarchArrived(march.id);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: WarMarchCountdownWidget(
              warId: 'war_march_1',
              kingdomNumber: 1205,
              currentUserId: 'coord_1',
              currentUserName: 'المنسق',
              isManager: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('قائد الخصم'), findsOneWidget);
    final renewBtn = find.byKey(Key('march_renew_btn_${march.id}'));
    expect(renewBtn, findsOneWidget);

    await tester.tap(renewBtn);
    await tester.pumpAndSettle();
    expect(warSvc.getMarchesForWar(warId: 'war_march_1').length, equals(2));
  });

  testWidgets('3. MultiTroopDistributionCard splits equally & customly with summary table', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: MultiTroopDistributionCard(
                title: 'توزيع ساعات التدريب على أكثر من نوع جيش',
                unitLabel: 'ساعة',
                totalAvailable: 100.0,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('multi_dist_summary_table')), findsOneWidget);
    expect(find.text('50.0'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('multi_dist_custom_chip')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('multi_dist_input_infantry')), '40');
    await tester.enterText(find.byKey(const Key('multi_dist_input_archers')), '35');
    await tester.pumpAndSettle();

    expect(find.textContaining('فائض: 25.0'), findsOneWidget);
  });

  testWidgets('4. Castle attributes, custom chest, and glory_coins registration/owner lock work', (tester) async {
    expect(UnifiedFeatureService.instance.getSpec('glory_coins')?.displayName, equals('عملات المجد'));
    await UnifiedFeatureService.instance.setKingdomFeatureEnabled(
      kingdomNumber: 1205,
      featureKey: 'glory_coins',
      enabled: false,
    );
    expect(
      UnifiedFeatureService.instance.isFeatureEnabledForKingdom(
        kingdomNumber: 1205,
        featureKey: 'glory_coins',
      ),
      isFalse,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: PlayerCastleSection(
                  profile: PlayerProfile.empty().copyWith(
                    isInitialized: false,
                    kingdomNumber: 1205,
                  ),
                  onSave: (_) {},
                ),
              ),
              const SizedBox(height: 8),
              const Expanded(child: PlayerResourceChestsView()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('castle_glory_level_field')), findsOneWidget);
    expect(find.byKey(const Key('castle_old_monster_field')), findsOneWidget);
    expect(find.byKey(const Key('castle_new_monster_field')), findsOneWidget);
    expect(find.byKey(const Key('castle_inf_attr_field')), findsOneWidget);
    expect(find.byKey(const Key('chests_add_new_btn')), findsOneWidget);
  });
}
