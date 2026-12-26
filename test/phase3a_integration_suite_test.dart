import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/screens/kingdom_stats_tables_screen.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/screens/unified_leaderboard_screen.dart';
import 'package:intiqam_flutter/features/services/kingdom_statistics_engine.dart';
import 'package:intiqam_flutter/features/services/unified_leaderboard_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/screens/personal_progress_screen.dart';
import 'package:intiqam_flutter/profile/services/personal_progress_engine.dart';
import 'package:intiqam_flutter/profile/services/player_data_audit_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/widgets/player_speedups_section.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.signOut();
    ActiveKingdomService.instance.clear();
  });

  group('Phase 3A Path 2: Speedups 99,999 x repeat + extra', () {
    testWidgets('calculates 99,999 x 3 + 500 = 300,497 and saves via UI',
        (tester) async {
      DetailedSpeedupStock? savedStock;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerSpeedupsSection(
                stock: const DetailedSpeedupStock(),
                onSave: (s) async => savedStock = s,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('speedups_99999_helper_btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('speedups_99999_repeat_field')),
        '3',
      );
      await tester.enterText(
        find.byKey(const Key('speedups_99999_extra_field')),
        '500',
      );
      await tester.pumpAndSettle();
      expect(find.text('الإجمالي: 300497 عنصر'), findsOneWidget);

      await tester.tap(find.byKey(const Key('speedups_99999_apply_btn')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_speedups_btn')));
      await tester.tap(find.byKey(const Key('save_speedups_btn')));
      await tester.pumpAndSettle();

      expect(savedStock, isNotNull);
      expect(savedStock!.universal['m1'], 300497);
    });
  });

  group('Phase 3A Path 4: Audit Log & PersonalProgressEngine', () {
    test('10,000 -> 15,000 -> 3,000 -> 5,000 produces exact progress & skips no-op',
        () async {
      final now = DateTime.now().toUtc();
      final entries = [
        PlayerDataChangeAuditEntry(
          id: '1',
          enteredByUserId: 'u1',
          editedByUserId: 'u1',
          editedAtUtc: now.subtract(const Duration(days: 3)),
          fieldKey: 'combat_power',
          previousValue: '10000',
          newValue: '15000',
          changeSource: 'player_ui',
          dataVersion: 1,
        ),
        PlayerDataChangeAuditEntry(
          id: '2',
          enteredByUserId: 'u1',
          editedByUserId: 'u1',
          editedAtUtc: now.subtract(const Duration(days: 2)),
          fieldKey: 'combat_power',
          previousValue: '15000',
          newValue: '3000',
          changeSource: 'player_ui',
          dataVersion: 2,
        ),
        PlayerDataChangeAuditEntry(
          id: '3',
          enteredByUserId: 'u1',
          editedByUserId: 'u1',
          editedAtUtc: now.subtract(const Duration(days: 1)),
          fieldKey: 'combat_power',
          previousValue: '3000',
          newValue: '5000',
          changeSource: 'player_ui',
          dataVersion: 3,
        ),
        // سجل حرب يجب عزله عن التطور العام
        PlayerDataChangeAuditEntry(
          id: '4',
          enteredByUserId: 'u1',
          editedByUserId: 'u1',
          editedAtUtc: now.subtract(const Duration(hours: 6)),
          fieldKey: 'combat_power',
          previousValue: '5000',
          newValue: '4000',
          changeSource: 'war',
          context: 'war',
          dataVersion: 4,
        ),
      ];

      final summary = PersonalProgressEngine.compute(
        fieldKey: 'combat_power',
        allAuditEntries: entries,
        fromUtc: now.subtract(const Duration(days: 7)),
        toUtc: now,
      );

      expect(summary.initialKnownValue, 10000);
      expect(summary.currentValue, 5000);
      expect(summary.totalObservedIncreases, 7000);
      expect(summary.totalObservedDecreases, 12000);
      expect(summary.netChange, -5000);
    });

    test('LocalPlayerProfileRepository.saveProfile records diff & isolates Owner',
        () async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'p_audit_1');
      await repo.saveProfile(
        PlayerProfile(
          id: 'p_audit_1',
          playerName: 'لاعب',
          kingdomNumber: 9901,
          combatPower: 10000,
          updatedAt: DateTime.now().toUtc(),
        ),
        userId: 'p_audit_1',
        kingdomNumber: 9901,
      );
      await repo.saveProfile(
        PlayerProfile(
          id: 'p_audit_1',
          playerName: 'لاعب',
          kingdomNumber: 9901,
          combatPower: 15000,
          updatedAt: DateTime.now().toUtc(),
        ),
        userId: 'p_audit_1',
        kingdomNumber: 9901,
      );
      // حفظ متكرر بدون تغيير القيمة لا يكرر السجل
      await repo.saveProfile(
        PlayerProfile(
          id: 'p_audit_1',
          playerName: 'لاعب',
          kingdomNumber: 9901,
          combatPower: 15000,
          updatedAt: DateTime.now().toUtc(),
        ),
        userId: 'p_audit_1',
        kingdomNumber: 9901,
      );

      final changes = await PlayerDataAuditService().getChanges(
        callerRole: AppRole.player,
        userId: 'p_audit_1',
        kingdomNumber: 9901,
      );
      final powerChanges = changes.where((c) => c.fieldKey == 'combat_power').toList();
      expect(powerChanges.length, 1);
      expect(powerChanges.first.previousValue, '10000.0');
      expect(powerChanges.first.newValue, '15000.0');

      expect(
        () => PlayerDataAuditService().getChanges(
          callerRole: AppRole.owner,
          userId: 'p_audit_1',
          kingdomNumber: 9901,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    testWidgets('PersonalProgressScreen renders cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: PersonalProgressScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('progress_summary_card')), findsOneWidget);
      expect(find.byKey(const Key('progress_audit_table')), findsOneWidget);
    });
  });

  group('Phase 3A Path 5: Unified Leaderboard & Privacy', () {
    test('enforces 3-tier participation and never leaks rankOnly values', () {
      final res = UnifiedLeaderboardService.instance.computeScopedLeaderboard(
        feature: UnifiedLeaderboardService.rankableFeatures.first,
        currentUserId: 'u2',
        candidates: const [
          LeaderboardCandidateInput(
            playerId: 'u1',
            playerName: 'الأول',
            value: 5000000,
            participationLevel: LeaderboardParticipationLevel.rankAndValue,
          ),
          LeaderboardCandidateInput(
            playerId: 'u2',
            playerName: 'المخفي',
            value: 3000000,
            participationLevel: LeaderboardParticipationLevel.rankOnly,
          ),
          LeaderboardCandidateInput(
            playerId: 'u3',
            playerName: 'غير مشارك',
            value: 9000000,
            participationLevel: LeaderboardParticipationLevel.none,
          ),
          LeaderboardCandidateInput(
            playerId: 'u4',
            playerName: 'مفقود',
            value: null,
            participationLevel: LeaderboardParticipationLevel.rankAndValue,
          ),
        ],
      );

      expect(res.participantCount, 2);
      expect(res.rows[0].playerId, 'u1');
      expect(res.rows[0].authorizedValue, 5000000);
      expect(res.rows[1].playerId, 'u2');
      expect(res.rows[1].isValueHidden, isTrue);
      expect(res.rows[1].authorizedValue, isNull); // لم تصل للواجهة
    });

    testWidgets('UnifiedLeaderboardScreen displays rankOnly warning when selected',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: UnifiedLeaderboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('leaderboard_participation_dd')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إظهار المركز وإخفاء القيمة').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboard_rank_only_warning')), findsOneWidget);
    });
  });

  group('Phase 3A Path 7 & 9: Kingdom Tables, Statistics (100+ Players) & RLS', () {
    test('KingdomStatisticsEngine excludes hidden fields from totals', () {
      final stats = KingdomStatisticsEngine.instance.computeFeatureStats(
        fieldKey: 'wheat',
        records: const [
          KingdomPlayerStatRecord(
            playerId: 'p1',
            playerName: 'P1',
            playerUid: '1',
            authorizedValues: {'wheat': 1000},
          ),
          KingdomPlayerStatRecord(
            playerId: 'p2',
            playerName: 'P2',
            playerUid: '2',
            authorizedValues: {'wheat': 9000},
            hiddenFieldKeys: {'wheat'},
          ),
        ],
      );
      expect(stats.availableCount, 1);
      expect(stats.missingOrHiddenCount, 1);
      expect(stats.sum, 1000);
    });

    testWidgets('KingdomStatsTablesScreen handles 100+ players at 360px & 1440px RTL Light/Dark',
        (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'coord_1',
          email: 'coord@demo.local',
          displayName: 'منسق',
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          primaryRole: AppRole.coordinator,
          isOwner: false,
        ),
      );

      final records = List.generate(
        105,
        (i) => KingdomPlayerStatRecord(
          playerId: 'p_$i',
          playerName: 'لاعب $i',
          playerUid: '${10000 + i}',
          authorizedValues: {
            'combat_power': (i + 1) * 1000000.0,
            'total_troops': (i + 1) * 50000.0,
            'wheat': (i + 1) * 200000.0,
          },
        ),
      );

      for (final size in const [Size(360, 800), Size(1440, 900)]) {
        for (final isDark in const [false, true]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

          await tester.pumpWidget(
            MaterialApp(
              theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: KingdomStatsTablesScreen(
                  overrideRecords: records,
                  isDarkMode: isDark,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('kingdom_unified_stats_table')), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });

    test('Forward-only migration 20261227000001 closes all 3 RLS gaps', () {
      final sql = File(
        'supabase/migrations/20261227000001_phase3a_rls_fixes_and_kingdom_contracts.sql',
      ).readAsStringSync();

      expect(sql, contains('ALTER TABLE public.inventory_item_definitions ENABLE ROW LEVEL SECURITY'));
      expect(sql, contains('ALTER TABLE public.inventory_tier_definitions ENABLE ROW LEVEL SECURITY'));
      expect(sql, contains('ALTER TABLE public.box_conversion_options ENABLE ROW LEVEL SECURITY'));
      expect(sql, contains('ALTER TABLE public.evolution_experts ENABLE ROW LEVEL SECURITY'));
      expect(sql, contains('player_inv_own_all'));
      expect(sql, contains('player_hero_own_all'));
      expect(sql, contains('REVOKE UPDATE, DELETE ON public.player_data_audit_log FROM authenticated'));
      expect(sql, contains('get_unified_leaderboard_scoped'));
      expect(sql, contains('SET search_path = public, pg_temp'));
    });
  });
}
