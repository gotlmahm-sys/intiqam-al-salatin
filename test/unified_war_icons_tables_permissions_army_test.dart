import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/screens/dynamic_table_designer_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/screens/permission_center_screen.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    UnifiedFeatureService.instance.clearForTesting();
    DynamicWarTablesService.instance.clearForTesting();
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord_test_1',
        email: 'coord@kingdom.test',
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
        primaryRole: AppRole.coordinator,
        isOwner: false,
      ),
    );
  });

  testWidgets('1. PlayerWarView hides tables before tablesRevealAtUtc and shows dynamic icons after reveal', (tester) async {
    final now = DateTime.now().toUtc();
    final futureRevealWar = WarEntity(
      id: 'war_hidden_1',
      title: 'حرب مخفية الجداول',
      startTime: now.add(const Duration(hours: 2)),
      tablesRevealAtUtc: now.add(const Duration(hours: 1)),
      featureKeys: const ['player_troops'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PlayerWarView(
            wars: [futureRevealWar],
            selectedWar: futureRevealWar,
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('war_tables_hidden_before_reveal_card')), findsOneWidget);
    expect(find.byKey(const Key('player_war_icon_army')), findsNothing);

    final revealedWar = futureRevealWar.copyWith(
      tablesRevealAtUtc: now.subtract(const Duration(minutes: 10)),
      featureKeys: const ['player_troops', 'player_resources'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PlayerWarView(
            wars: [revealedWar],
            selectedWar: revealedWar,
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('war_tables_hidden_before_reveal_card')), findsNothing);
    expect(find.byKey(const Key('player_war_icon_army')), findsOneWidget);
    expect(find.byKey(const Key('player_war_icon_resources')), findsOneWidget);
  });

  testWidgets('2. WarManagementScreen coordinator active war renders 3 hierarchical icons', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final repo = LocalWarRepository();
    await repo.saveWar(
      WarEntity(
        id: 'war_hub_1',
        title: 'حرب الأيقونات الثلاث',
        startTime: DateTime.now().toUtc(),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: WarManagementScreen(
          repository: repo,
          overrideRole: AppRole.coordinator,
          isDarkMode: false,
          onToggleTheme: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('war_hub_settings_icon')), findsOneWidget);
    expect(find.byKey(const Key('war_hub_kingdom_icon')), findsOneWidget);
    expect(find.byKey(const Key('war_hub_opponent_icon')), findsOneWidget);

    await tester.tap(find.byKey(const Key('war_hub_kingdom_icon')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('kingdom_sub_templates_btn')), findsOneWidget);
    expect(find.byKey(const Key('kingdom_sub_tables_btn')), findsOneWidget);
  });

  testWidgets('3. DynamicTableDesignerScreen renders pinned-first-column Excel rows & columns grid', (tester) async {
    await DynamicWarTablesService.instance.createTable(
      warId: 'war_grid_1',
      kingdomNumber: 1205,
      name: 'جدول الإكسل',
      tableType: DynamicTableType.opponent,
      columns: const [
        DynamicTableColumnDef(
          id: 'c1',
          featureKey: 'gold_count',
          columnLabel: 'الذهب',
          displayOrder: 1,
        ),
      ],
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DynamicTableDesignerScreen(
            warId: 'war_grid_1',
            kingdomNumber: 1205,
            currentUserId: 'coord_test_1',
            currentUserName: 'المنسق',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tbl = DynamicWarTablesService.instance.tables.first;
    await tester.tap(find.byKey(Key('add_table_row_btn_${tbl.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('dynamic_table_excel_grid_${tbl.id}')), findsOneWidget);
  });

  testWidgets('4. PermissionCenterScreen uses hierarchical icons and drills into Army troop types', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PermissionCenterScreen(
            currentUserId: 'player_1',
            currentUserName: 'لاعب 1',
            kingdomNumber: 1205,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('perm_hub_templates_icon')), findsOneWidget);
    expect(find.byKey(const Key('perm_hub_features_icon')), findsOneWidget);

    final troopsIcon = find.byKey(const Key('perm_feature_icon_player_troops'));
    await tester.ensureVisible(troopsIcon);
    await tester.tap(troopsIcon);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('perm_troop_icon_infantry')), findsOneWidget);
    expect(find.byKey(const Key('perm_troop_icon_archers')), findsOneWidget);
    expect(find.byKey(const Key('perm_troop_icon_cavalry')), findsOneWidget);
    expect(find.byKey(const Key('perm_troop_icon_chariots')), findsOneWidget);
  });

  testWidgets('5. PlayerArmySection hides output/0 when empty and shows output next to name on entry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: PlayerArmySection(
              troops: const CastleTroopInventory(),
              onSave: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('الناتج'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w.key?.toString().contains('army_output_') ?? false),
      findsNothing,
    );

    final firstField = find.byType(TextField).first;
    await tester.ensureVisible(firstField);
    await tester.enterText(firstField, '50');
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate((w) => w.key?.toString().contains('army_output_') ?? false),
      findsOneWidget,
    );
  });
}
