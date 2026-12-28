import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/features/services/unified_leaderboard_service.dart';
import 'package:intiqam_flutter/features/screens/unified_leaderboard_screen.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/safe_unsafe_boxes_panel.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:intiqam_flutter/war/services/war_operations_hub_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrap(Widget child, {double width = 390, double height = 844}) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, height)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets('1. HomeScreen has search, collapsed recent/frequent, and compact player card', (tester) async {
    final repo = LocalPlayerProfileRepository();
    await repo.saveProfile(
      PlayerProfile(
        id: 'p1',
        castleName: 'سلطان الاختبار',
        playerUid: '12345678',
        kingdomNumber: 9901,
        combatPower: 1500000000,
        isInitialized: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    // ملاحظة: saveProfile يستخدم kingdomNumber=9901 من الملف؛ نتحقق أن الواجهة تقرأه
    expect(find.byType(HomeScreen), findsNothing);

    await tester.pumpWidget(
      wrap(HomeScreen(onToggleTheme: () {}, isDarkMode: false)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_smart_search_field')), findsOneWidget);
    expect(find.byKey(const Key('home_recent_searches_btn')), findsOneWidget);
    expect(find.byKey(const Key('home_frequent_searches_btn')), findsOneWidget);
    // مغلقتان افتراضياً
    expect(find.byKey(const Key('home_history_panel_recent')), findsNothing);
    expect(find.byKey(const Key('home_history_panel_frequent')), findsNothing);

    expect(find.text('سلطان الاختبار'), findsOneWidget);
    expect(find.text('12345678'), findsOneWidget);
    expect(find.text('#9901'), findsOneWidget);
    expect(find.text('1.5 مليار'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home_recent_searches_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home_history_panel_recent')), findsOneWidget);
  });

  testWidgets('2. PlayerCastleSection shows MAX badges, no 7-day shield, and direct inputs', (tester) async {
    final profile = PlayerProfile(
      id: 'p1',
      castleName: 'قلعة الفحص',
      playerUid: '99887766',
      kingdomNumber: 9901,
      oldTitanLevel: 350,
      newTitanLevel: 450,
      infantryAttributeAttack: 5,
      archersAttributeAttack: 5,
      cavalryAttributeAttack: 5,
      customFields: const {
        'traits_entered': true,
        'eagle_star': 8,
        'eagle_level': 45,
      },
      isInitialized: true,
      updatedAt: DateTime.now().toUtc(),
    );

    await tester.pumpWidget(
      wrap(PlayerCastleSection(profile: profile, onSave: (_) {})),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('castle_edit_btn')), findsNothing);
    expect(find.text('اسم اللاعب'), findsOneWidget);
    expect(find.text('رمز التحالف'), findsOneWidget);
    expect(find.text('الإجمالي: 15 / 15'), findsOneWidget);
    // 5 badges: oldTitan(350), newTitan(450), traits(15/15), eagleStar(8), eagleLevel(45)
    expect(find.text('ماكس'), findsNWidgets(5));
    // درع الحماية لا يحتوي 7 أيام؛ مضاد التجسس يحتوي 7 أيام و28 يومًا وشهر
    expect(find.byKey(const Key('shield_preset_7 أيام')), findsNothing);
    expect(find.byKey(const Key('antispy_preset_7 أيام')), findsOneWidget);
    expect(find.byKey(const Key('antispy_preset_28 يومًا')), findsOneWidget);
    expect(find.byKey(const Key('antispy_preset_شهر')), findsOneWidget);
  });

  testWidgets('3. SafeUnsafeBoxesPanel supports 1B manual wheat-eq allocation without exceeding', (tester) async {
    final boxes = DetailedResourceBoxes(
      safeBoxes: {
        'wheat': {100000000: 10}, // 10 * 100M = 1,000,000,000 (1 مليار)
      },
    );
    await tester.pumpWidget(wrap(SafeUnsafeBoxesPanel(initialBoxes: boxes)));
    await tester.pumpAndSettle();

    expect(kApprovedBoxTiers.length, 13);
    await tester.ensureVisible(find.byKey(const Key('box_qty_wheat')));
    await tester.enterText(find.byKey(const Key('box_qty_wheat')), '300');
    await tester.ensureVisible(find.byKey(const Key('box_qty_wood')));
    await tester.enterText(find.byKey(const Key('box_qty_wood')), '300');
    await tester.ensureVisible(find.byKey(const Key('box_qty_iron')));
    await tester.enterText(find.byKey(const Key('box_qty_iron')), '50');
    await tester.pumpAndSettle();

    final summaryText = tester
        .widget<Text>(find.byKey(const Key('boxes_manual_allocation_summary')))
        .data!;
    expect(summaryText, contains('900'));
    expect(summaryText, contains('100'));
  });

  test('4. War settlement does not overwrite base player troops', () async {
    final repo = LocalPlayerProfileRepository();
    const baseTroops = CastleTroopInventory(
      infantryByTier: {'خارق 12': 100000000},
    );
    await repo.saveProfile(
      PlayerProfile(
        id: 'p_war',
        castleName: 'محارب',
        kingdomNumber: 9901,
        troops: baseTroops,
        isInitialized: true,
        updatedAt: DateTime.utc(2026, 12, 26),
      ),
      userId: 'p_war',
      kingdomNumber: 9901,
    );

    final res = await WarOperationsHubService.instance.confirmAndSettlePlayerArmy(
      warId: 'war_test_1',
      playerUserId: 'p_war',
      kingdomNumber: 9901,
      idempotencyKey: 'idem_1',
      warEndedAtUtc: DateTime.now().toUtc().add(const Duration(minutes: 1)),
      finalConfirmedTroops: const CastleTroopInventory(
        infantryByTier: {'خارق 12': 60000000},
      ),
      profileRepo: repo,
    );

    expect(res.status, SettlementOutcomeStatus.settled);
    final after = await repo.getProfile(userId: 'p_war', kingdomNumber: 9901);
    expect(after.troops.totalTroops, 100000000);
  });

  testWidgets('5. Leaderboard enforces 3 approved levels (legacy value_only -> none), excluded section, and date-only', (tester) async {
    final candidates = [
      LeaderboardCandidateInput(
        playerId: 'u1',
        playerName: 'أحمد',
        value: 20000,
        participationLevel: LeaderboardParticipationLevel.rankAndValue,
        lastUpdatedAtUtc: DateTime.utc(2026, 12, 27, 15, 30),
      ),
      LeaderboardCandidateInput(
        playerId: 'u2',
        playerName: 'خالد',
        value: 15000,
        participationLevel: LeaderboardParticipationLevel.rankOnly,
        lastUpdatedAtUtc: DateTime.utc(2026, 12, 26, 10, 0),
      ),
      LeaderboardCandidateInput(
        playerId: 'u3',
        playerName: 'سعد',
        value: 10000,
        participationLevel: LeaderboardParticipationLevel.fromKey('value_only'),
        lastUpdatedAtUtc: DateTime.utc(2026, 12, 25, 8, 0),
      ),
      const LeaderboardCandidateInput(
        playerId: 'u4',
        playerName: 'فهد',
        value: 50000,
        participationLevel: LeaderboardParticipationLevel.none,
      ),
    ];

    final result = UnifiedLeaderboardService.instance.computeScopedLeaderboard(
      feature: UnifiedLeaderboardService.rankableFeatures.first,
      candidates: candidates,
      currentUserId: 'u1',
    );

    expect(result.rows.length, 2);
    expect(result.rows[1].authorizedValue, isNull); // خالد: المركز فقط
    expect(result.excludedPlayers.map((e) => e.playerName), containsAll(['سعد', 'فهد']));

    await tester.pumpWidget(
      wrap(UnifiedLeaderboardScreen(overrideCandidates: candidates)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('leaderboard_excluded_section')), findsOneWidget);
    expect(find.text('فهد'), findsOneWidget);
    expect(find.text('2026-12-27'), findsOneWidget);
    expect(find.text('محجوب'), findsOneWidget);
  });
}
