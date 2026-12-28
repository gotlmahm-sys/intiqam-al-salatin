import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/widgets/unified_arabic_number.dart';
import 'package:intiqam_flutter/evolution/services/owner_dynamic_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_leaderboard_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/unified_tab_display_settings.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Field Review v3 Acceptance Tests (2026.12.27-field-review-v3)', () {
    testWidgets('§03: Multiplier 200 x 1000 = 200,000 and dark/white styling',
        (tester) async {
      double? latest;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: UnifiedQuantityField(
                value: null,
                initialUnit: ArabicQuantityUnit.thousand,
                onChanged: (v) => latest = v,
              ),
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '200');
      await tester.pump();
      expect(latest, 200000.0);
    });

    test('§04: UnifiedTabDisplaySettings persists presets & hides without data loss',
        () async {
      final svc = TabDisplaySettingsService.instance;
      const defaultOrder = ['basic', 'info', 'legion'];
      const cfg = TabDisplayConfig(
        sectionOrder: ['info', 'basic', 'legion'],
        hiddenSections: {'legion'},
        hiddenFields: {'eagle'},
      );
      await svc.savePreset(
        tabKey: 'castle',
        preset: NamedTabDisplayPreset(
          id: 'p1',
          name: 'إعدادي المفضل',
          config: cfg,
          updatedAtUtc: DateTime.utc(2026, 12, 27),
        ),
        defaultOrder: defaultOrder,
      );
      await svc.saveConfig(tabKey: 'castle', config: cfg);

      final loaded = await svc.loadConfig(
        tabKey: 'castle',
        defaultOrder: defaultOrder,
      );
      expect(loaded.sectionOrder, ['info', 'basic', 'legion']);
      expect(loaded.isSectionVisible('legion'), isFalse);
      expect(loaded.isFieldVisible('eagle'), isFalse);

      final presets = await svc.loadPresets(
        tabKey: 'castle',
        defaultOrder: defaultOrder,
      );
      expect(presets.length, 1);
      expect(presets.first.name, 'إعدادي المفضل');
    });

    testWidgets('§09-§11, §15: Castle top settings, traits 1-5 dropdown, unified legion table & march count',
        (tester) async {
      final profile = PlayerProfile(
        id: 'p1',
        castleName: 'قلعة الاختبار',
        castleLevel: 30,
        kingdomNumber: 9901,
        isInitialized: true,
        updatedAt: DateTime.utc(2026, 12, 27),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerCastleSection(
                profile: profile,
                onSave: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('castle_top_settings_btn')), findsOneWidget);
      expect(
        find.byKey(const Key('castle_traits_count_dropdown')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('castle_legion_card')), findsOneWidget);
      expect(find.byKey(const Key('save_legion_section_btn')), findsOneWidget);
      expect(find.byKey(const Key('castle_march_count_card')), findsOneWidget);
      expect(find.byKey(const Key('save_march_count_btn')), findsOneWidget);
    });

    testWidgets('§05: War UI hides resources & speedups when war is armyLossOnly',
        (tester) async {
      final now = DateTime.now();
      final war = WarEntity(
        id: 'w_army_only',
        title: 'حرب جيش فقط',
        category: WarCategory.kingdomWar,
        warType: WarType.armyLossOnly,
        status: WarStatus.active,
        startTime: now.subtract(const Duration(hours: 1)),
        endTime: now.add(const Duration(hours: 5)),
        durationHours: 6,
        updateCount: 1,
        graceMinutes: 15,
        requiredFields: const ['army_healed'],
        featureKeys: const ['player_troops'],
        marchAllowedRoles: const ['coordinator'],
      );
      final participant = WarParticipant(
        id: 'wp1',
        warId: war.id,
        playerId: 'local_player',
        playerName: 'اللاعب',
        baselineArmy: 100000,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PlayerWarView(
              wars: [war],
              selectedWar: war,
              intervals: [
                WarInterval(
                  id: 'itv1',
                  warId: war.id,
                  intervalNumber: 1,
                  openTime: war.startTime,
                  closeTime: war.endTime!,
                  graceCloseTime: war.endTime!,
                ),
              ],
              participants: [participant],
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

      expect(find.byKey(const Key('player_war_icon_army')), findsOneWidget);
      expect(find.byKey(const Key('player_war_icon_resources')), findsNothing);
      expect(find.byKey(const Key('player_war_icon_speedups')), findsNothing);
      expect(find.byKey(const Key('player_war_icon_opponent')), findsNothing);
      expect(
        find.byKey(const Key('player_war_icon_super_traits')),
        findsOneWidget,
      );
      expect(find.textContaining('الموارد'), findsNothing);
    });

    test('§28: Leaderboard resource criteria & legacy value_only maps safely to none',
        () {
      final woodSpec = UnifiedLeaderboardService.rankableFeatures
          .firstWhere((f) => f.featureKey == 'wood');
      expect(
        woodSpec.subcategories,
        containsAll(['الشامل', 'المباشر (القلعة)', 'الحقيبة']),
      );

      final res = UnifiedLeaderboardService.instance.computeScopedLeaderboard(
        feature: woodSpec,
        currentUserId: 'u1',
        subcategory: 'الشامل',
        candidates: [
          LeaderboardCandidateInput(
            playerId: 'u_z',
            playerName: 'زين',
            value: 500000,
            participationLevel: LeaderboardParticipationLevel.fromKey('value_only'),
          ),
          LeaderboardCandidateInput(
            playerId: 'u_a',
            playerName: 'أحمد',
            value: 100000,
            participationLevel: LeaderboardParticipationLevel.fromKey('value_only'),
          ),
        ],
      );
      expect(res.rows, isEmpty);
      expect(res.excludedPlayers.map((e) => e.playerName), containsAll(['زين', 'أحمد']));
    });

    test('§37: Celebrities spelling corrected to هبوب النود & ملح', () {
      final names = kInitialApprovedInfoSources.map((s) => s.name).toList();
      expect(names, ['هبوب النود', 'عيوش', 'أمولة', 'ملح']);
    });
  });
}
