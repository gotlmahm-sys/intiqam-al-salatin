import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/march_speedup_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/screens/march_speedup_screen.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_workspace_screen.dart';
import 'package:intiqam_flutter/coordinator/screens/dynamic_table_designer_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_icon_tracker_and_planner.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/profile/widgets/player_resource_chests_view.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/unified_war_service.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/live_enemy_radar_sheet.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DynamicWarTablesService.instance.clearForTesting();
    UnifiedWarService.instance.clearForTesting();
  });

  testWidgets('1. CoordinatorWorkspaceScreen restricts to 3 tabs and removes personal calculators', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CoordinatorWorkspaceScreen(
          onToggleTheme: () {},
          isDarkMode: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الحاسبات والأدوات'), findsNothing);
    expect(find.text('المجموعات والقوالب'), findsNothing);
    expect(find.text('الإعدادات'), findsNothing);
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('اللاعبون'), findsOneWidget);
    expect(find.text('الحروب'), findsOneWidget);
  });

  testWidgets('2. LiveEnemyRadarSheet displays march status, super buttons, and 0-5 traits', (tester) async {
    final war = WarEntity(
      id: 'w_radar_1',
      title: 'حرب الرادار',
      warType: WarType.speedupsAndResources,
      status: WarStatus.active,
      startTime: DateTime.now().toUtc(),
      durationHours: 8,
      updateCount: 4,
      graceMinutes: 10,
      opponentKingdomNumber: 1299,
      entryMode: EntryMode.duringInterval,
    );
    final opp = WarOpponentKingdom(
      id: 'opp_1',
      warId: war.id,
      kingdomNumber: 1299,
      leaderName: 'قائد الخصم',
      currentTraits: const OpponentTraits(infantry: 3, archers: 5, cavalry: 5),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveEnemyRadarSheet(
            war: war,
            kingdomNumber: 1205,
            opponents: [opp],
            actorUserId: 'coord_1',
            actorName: 'المنسق',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('قائد الخصم'), findsOneWidget);
    expect(find.text('لم يطلع'), findsOneWidget);
    expect(find.text('الخاصيات: 3/5'), findsOneWidget);

    await tester.tap(find.byKey(const Key('radar_super_5m_opp_1')));
    await tester.pump();
    expect(find.textContaining('سوبر: 5 د'), findsOneWidget);
  });

  testWidgets('3. DynamicTableDesignerScreen filters 3 presets by warFeatureKeys (no resources in army-only war)', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DynamicTableDesignerScreen(
          warId: 'w_army_only',
          kingdomNumber: 1205,
          currentUserId: 'coord_1',
          currentUserName: 'المنسق',
          warFeatureKeys: ['player_troops'],
          kingdomPlayers: [(userId: 'p1', name: 'اللاعب 1')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('preset_kingdom_group_btn')), findsOneWidget);
    expect(find.byKey(const Key('preset_opponent_btn')), findsOneWidget);
    expect(find.byKey(const Key('preset_stat_chip_current_army')), findsOneWidget);
    expect(find.byKey(const Key('preset_stat_chip_burn_10m')), findsNothing);
    expect(find.byKey(const Key('preset_stat_chip_max_min_consumption')), findsNothing);
  });

  testWidgets('4. PlayerWarView hides opponent icon unless delegated by coordinator', (tester) async {
    final now = DateTime.now().toUtc();
    final warNoOpp = WarEntity(
      id: 'w_p_1',
      title: 'حرب مملكة',
      warType: WarType.armyLossOnly,
      status: WarStatus.active,
      startTime: now.subtract(const Duration(hours: 1)),
      durationHours: 8,
      updateCount: 4,
      graceMinutes: 10,
      opponentKingdomNumber: 1250,
      entryMode: EntryMode.duringInterval,
      featureKeys: const ['player_troops'],
      marchAllowedRoles: const ['coordinator'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PlayerWarView(
          wars: [warNoOpp],
          selectedWar: warNoOpp,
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

    expect(find.byKey(const Key('player_war_icon_army')), findsOneWidget);
    expect(find.byKey(const Key('player_war_icon_resources')), findsNothing);
    expect(find.byKey(const Key('player_war_icon_opponent')), findsNothing);

    final warWithOpp = warNoOpp.copyWith(marchAllowedRoles: const ['coordinator', 'player']);
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerWarView(
          wars: [warWithOpp],
          selectedWar: warWithOpp,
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
    expect(find.byKey(const Key('player_war_icon_opponent')), findsOneWidget);
  });

  testWidgets('5. PlayerResourceChestsView supports add/edit custom chest button', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PlayerResourceChestsView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('إضافة/تعديل صندوق مخصص'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chests_add_new_btn')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new_chest_name_field')), 'صندوق قمح 10K');
    await tester.enterText(find.byKey(const Key('new_chest_multiplier_field')), '10000');
    await tester.tap(find.byKey(const Key('confirm_add_chest_btn')));
    await tester.pumpAndSettle();

    expect(find.text('صندوق قمح 10K'), findsOneWidget);
  });

  testWidgets('6. 8-hour Kingdom War simulation with 50 players + 50 opponents & frequent updates', (tester) async {
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord_sim',
        email: 'coord@kingdom1205.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    addTearDown(() {
      ActiveKingdomService.resetForTesting();
      SupabaseAuthService.resetForTesting();
    });

    final repo = LocalWarRepository();
    final start = DateTime.now().toUtc().subtract(const Duration(hours: 2));
    final war = WarEntity(
      id: 'war_sim_8h',
      title: 'محاكاة حرب 8 ساعات',
      warType: WarType.speedupsAndResources,
      status: WarStatus.active,
      startTime: start,
      durationHours: 8,
      updateCount: 8,
      graceMinutes: 10,
      opponentKingdomNumber: 1300,
      entryMode: EntryMode.duringInterval,
      featureKeys: const ['player_troops', 'player_resources'],
      marchAllowedRoles: const ['coordinator', 'player'],
    );
    await repo.saveWar(war, userId: 'coord_sim', kingdomNumber: 1205);
    await repo.generateDefaultIntervals(war);

    // 50 لاعب مملكة + 50 خصم
    final participants = List.generate(
      50,
      (i) => WarParticipant(
        id: 'p_sim_$i',
        warId: war.id,
        playerId: 'uid_p_$i',
        playerName: 'لاعب مملكة ${i + 1}',
        baselineArmy: 1000000 + (i * 10000),
      ),
    );
    for (final p in participants) {
      await repo.saveParticipant(p, userId: 'coord_sim', kingdomNumber: 1205);
    }

    final opponents = List.generate(
      50,
      (i) => WarOpponentKingdom(
        id: 'opp_sim_$i',
        warId: war.id,
        kingdomNumber: 1300,
        leaderName: 'خصم ${i + 1}',
        currentTraits: OpponentTraits(infantry: i % 6, archers: 5, cavalry: 5),
      ),
    );
    for (final o in opponents) {
      await repo.saveOpponent(o, userId: 'coord_sim', kingdomNumber: 1205);
    }

    // تحديثات متكررة لـ 50 لاعباً عبر فترات الحرب
    final intervals = await repo.getIntervals(war.id);
    expect(intervals.length, 8);
    for (var i = 0; i < 50; i++) {
      await repo.saveEntry(
        WarEntry(
          id: 'ent_sim_${i}_1',
          warId: war.id,
          intervalId: intervals.first.id,
          playerId: 'uid_p_$i',
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
          armyLost: 15000 + i * 100,
          armyHealed: 10000,
          speedupsUsed: 3.5,
          resourcesUsed: 1.2,
        ),
        userId: 'uid_p_$i',
        kingdomNumber: 1205,
      );
    }

    final savedParts = await repo.getParticipants(war.id);
    final savedOpps = await repo.getOpponents(war.id);
    final savedEntries = await repo.getEntries(war.id);
    expect(savedParts.length, 50);
    expect(savedOpps.length, 50);
    expect(savedEntries.length, 50);

    // التحقق من رادار الخصم للـ 50 خصماً
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveEnemyRadarSheet(
            war: war,
            kingdomNumber: 1205,
            opponents: savedOpps,
            actorUserId: 'coord_sim',
            actorName: 'المنسق',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('خصم 1 (#1300)'), findsOneWidget);
  });

  testWidgets('7. Settings screen removes account switcher/management, marches & default army multiplier', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MainNavigationShell(
          onToggleTheme: () {},
          isDarkMode: false,
          initialIndex: 4, // Settings tab
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_account_switcher_btn')), findsNothing);
    expect(find.byKey(const Key('settings_auth_management_btn')), findsNothing);
    expect(find.byKey(const Key('settings_active_marches_tile')), findsNothing);
    expect(find.byKey(const Key('settings_default_army_mult_tile')), findsNothing);

    // محدّث وفق قرار المرحلة 1: تبسيط الإعدادات إلى الوضع الداكن واللغة وتسجيل الخروج + الصلاحيات
    expect(find.byKey(const Key('settings_card_logout_btn')), findsOneWidget);
    expect(find.byKey(const Key('settings_theme_switch')), findsOneWidget);
    expect(find.byKey(const Key('settings_language_tile')), findsOneWidget);
    expect(find.byKey(const Key('settings_permission_center_tile')), findsOneWidget);
    expect(find.byKey(const Key('settings_rbac_tile')), findsOneWidget);
  });

  testWidgets('8. March Forward & Reverse modes hide 0 hours and Training shows fastest kingdom rate button', (tester) async {
    expect(MarchSpeedupCalculatorEngine.formatCompactArabic(600), '10 د : 00 ث');
    expect(MarchSpeedupCalculatorEngine.formatCompactArabic(600).contains('س'), isFalse);
    expect(MarchSpeedupCalculatorEngine.formatCompactArabic(3665), '1 س : 01 د : 05 ث');

    await tester.pumpWidget(const MaterialApp(home: MarchSpeedupScreen(isDarkMode: false)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('march_forward_remaining_label')), findsOneWidget);
    expect(find.textContaining('10 د : 00 ث'), findsOneWidget);
    await tester.tap(find.byKey(const Key('march_forward_50_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('march_forward_steps_table')), findsOneWidget);
    expect(find.textContaining('05 د : 00 ث'), findsWidgets);

    await tester.tap(find.byKey(const Key('march_mode_reverse_tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('march_reverse_plan_table')), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: TrainingCalculatorScreen()));
    await tester.pumpAndSettle();
    // محدّث وفق قرار المرحلة 2 (2C): حذف زر أسرع معدل في المملكة من واجهة التدريب
    expect(find.byKey(const Key('training_fastest_rate_btn')), findsNothing);
  });

  test('9. Evolution icon tracker & tiered range discount planner compute max reachable level', () async {
    final tracker = EvolutionIconUsageTracker.instance;
    tracker.clearForTesting();
    await tracker.recordTap(categoryId: 'cat_mard', categoryName: 'المارد', userId: 'p1');
    await tracker.recordTap(categoryId: 'cat_mard', categoryName: 'المارد', userId: 'p1');
    await tracker.recordTap(categoryId: 'cat_celeb', categoryName: 'مشاهير', userId: 'p1');
    expect(tracker.mostUsedCategory?.categoryId, 'cat_mard');
    expect(tracker.mostUsedCategory?.tapCount, 2);

    final now = DateTime.now().toUtc();
    final table = EvolutionTable(
      id: 'mard_1_350',
      categoryId: 'cat_mard',
      tableName: 'جدول تطوير المارد بالتخفيض 1-350',
      evolutionType: 'mard',
      publisherName: 'Admin',
      ownerUserId: 'owner_1',
      createdAt: now,
      updatedAt: now,
      status: EvolutionTableStatus.published,
      resources: const ['جمرة لهب'],
      rows: [
        for (var lvl = 2; lvl <= 20; lvl++)
          EvolutionTableRow(level: lvl, costs: const {'جمرة لهب': 100}),
      ],
    );

    // 1-10 بخصم 50% (50/مستوى => 9*50=450)، 11-20 بخصم 20% (80/مستوى)
    // رصيد 610 جمرة: يكفي حتى 10 (450) + مستويين 11 و12 (160) => أقصى مستوى 12
    final summary = EvolutionTieredPlanner.compute(
      table: table,
      fromLevel: 1,
      toLevel: 20,
      rules: const [
        TieredDiscountRule(fromLevel: 1, toLevel: 10, discountPercent: 50),
        TieredDiscountRule(fromLevel: 11, toLevel: 100, discountPercent: 20),
      ],
      playerBalances: const {'جمرة لهب': 610},
    );

    expect(summary.rows.length, 19);
    expect(summary.rows.first.fromLevel, 1);
    expect(summary.rows.first.toLevel, 2);
    expect(summary.rows.first.appliedDiscountPercent, 50);
    expect(summary.totalRequiredByResource['جمرة لهب'], 1250);
    expect(summary.deficitByResource['جمرة لهب'], 640);
    expect(summary.maxReachableLevel, 12);
  });
}
