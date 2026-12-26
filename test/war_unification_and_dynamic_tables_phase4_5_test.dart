import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/coordinator/screens/dynamic_table_designer_screen.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/features/models/unified_feature_models.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() {
    DynamicWarTablesService.instance.clearForTesting();
    UnifiedFeatureService.instance.clearForTesting();
  });

  group('Phase 4 & 5: Dynamic Tables, Multiplier History, Opponent Conflicts & Analytics', () {
    test('Feature Registry filters columns & preserves historical multiplier values (120*1000=120k, then 0.09*1M=90k)', () async {
      final svc = DynamicWarTablesService.instance;

      // Reject feature without table_column capability (active_marches is war_operational only)
      expect(
        () => svc.createTable(
          warId: 'war_1',
          kingdomNumber: 205,
          name: 'جدول غير صالح',
          tableType: DynamicTableType.opponent,
          columns: const [
            DynamicTableColumnDef(
              id: 'c_bad',
              featureKey: 'active_marches',
              columnLabel: 'مسيرات',
              displayOrder: 1,
            ),
          ],
        ),
        throwsArgumentError,
      );

      final table = await svc.createTable(
        warId: 'war_1',
        kingdomNumber: 205,
        name: 'بيانات الخصم - الحرب الأولى',
        tableType: DynamicTableType.opponent,
        columns: const [
          DynamicTableColumnDef(
            id: 'col_troops',
            featureKey: 'player_troops',
            scopeKey: 'archers',
            columnLabel: 'رماة الخصم',
            displayOrder: 1,
            defaultMultiplier: 1000.0,
            editorUserIds: {'player_a'},
          ),
        ],
      );

      final t14 = DateTime.utc(2026, 12, 5, 14, 0);
      final e1 = await svc.submitOpponentCellEntry(
        warId: 'war_1',
        opponentId: 'opp_x',
        opponentName: 'خصم X',
        tableId: table.id,
        columnId: 'col_troops',
        rawInputValue: 120,
        actorUserId: 'player_a',
        actorName: 'لاعب أ',
        recordedAtUtc: t14,
      );
      expect(e1.canonicalValue, 120000);
      expect(e1.appliedMultiplier, 1000.0);

      // Unauthorized player_b blocked from editing this column
      expect(
        () => svc.submitOpponentCellEntry(
          warId: 'war_1',
          opponentId: 'opp_x',
          opponentName: 'خصم X',
          tableId: table.id,
          columnId: 'col_troops',
          rawInputValue: 50,
          actorUserId: 'player_b',
          actorName: 'لاعب ب',
          recordedAtUtc: t14.add(const Duration(minutes: 10)),
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // Coordinator changes column default multiplier to 1,000,000 at 15:00
      svc.updateColumnDefaultMultiplier(
        tableId: table.id,
        columnId: 'col_troops',
        newDefaultMultiplier: 1000000.0,
      );

      final t15 = DateTime.utc(2026, 12, 5, 15, 0);
      final e2 = await svc.submitOpponentCellEntry(
        warId: 'war_1',
        opponentId: 'opp_x',
        opponentName: 'خصم X',
        tableId: table.id,
        columnId: 'col_troops',
        rawInputValue: 0.09,
        actorUserId: 'player_a',
        actorName: 'لاعب أ',
        recordedAtUtc: t15,
      );
      expect(e2.canonicalValue, 90000);
      expect(e2.appliedMultiplier, 1000000.0);

      // Historical entry e1 MUST still equal 120,000
      final state = svc.getOpponentCellState(
        opponentId: 'opp_x',
        columnId: 'col_troops',
      );
      expect(state.history.length, 2);
      expect(state.history.last.canonicalValue, 120000);
      expect(state.latestEntry?.canonicalValue, 90000);
    });

    test('Append-Only conflict detection (<60s between 2 actors), deterministic ordering, and coordinator approval', () async {
      final svc = DynamicWarTablesService.instance;
      final table = await svc.createTable(
        warId: 'war_1',
        kingdomNumber: 205,
        name: 'خصم تعارض',
        tableType: DynamicTableType.opponent,
        columns: const [
          DynamicTableColumnDef(
            id: 'col_attr',
            featureKey: 'player_attributes',
            scopeKey: 'infantry_attr',
            columnLabel: 'خاصيات المشاة',
            displayOrder: 1,
          ),
        ],
      );

      // Enforce 0..5 constraint from Feature Registry
      expect(
        () => svc.submitOpponentCellEntry(
          warId: 'war_1',
          opponentId: 'opp_1',
          opponentName: 'خصم 1',
          tableId: table.id,
          columnId: 'col_attr',
          rawInputValue: 6,
          actorUserId: 'u1',
          actorName: 'مدخل 1',
          isCoordinatorOrManager: true,
        ),
        throwsArgumentError,
      );

      final t0 = DateTime.utc(2026, 12, 5, 12, 0, 0);
      final e1 = await svc.submitOpponentCellEntry(
        warId: 'war_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: table.id,
        columnId: 'col_attr',
        rawInputValue: 3,
        actorUserId: 'u1',
        actorName: 'مدخل 1',
        isCoordinatorOrManager: true,
        recordedAtUtc: t0,
      );
      expect(e1.reviewStatus, 'approved');

      // Second actor enters different value 20s later -> conflict!
      final e2 = await svc.submitOpponentCellEntry(
        warId: 'war_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: table.id,
        columnId: 'col_attr',
        rawInputValue: 4,
        actorUserId: 'u2',
        actorName: 'مدخل 2',
        isCoordinatorOrManager: true,
        recordedAtUtc: t0.add(const Duration(seconds: 20)),
      );
      expect(e2.reviewStatus, 'conflict');

      var cell = svc.getOpponentCellState(
        opponentId: 'opp_1',
        columnId: 'col_attr',
      );
      expect(cell.hasConflict, isTrue);
      expect(cell.latestEntry?.canonicalValue, 4);
      expect(cell.approvedEntry?.canonicalValue, 3); // latest != approved!

      // Coordinator approves e2 -> conflict cleared
      svc.approveOpponentEntry(entryId: e2.id);
      cell = svc.getOpponentCellState(
        opponentId: 'opp_1',
        columnId: 'col_attr',
      );
      expect(cell.hasConflict, isFalse);
      expect(cell.approvedEntry?.canonicalValue, 4);
    });

    test('Player-Opponent Link & Stat Template Comparison validates metrics and compares values', () async {
      final tblSvc = DynamicWarTablesService.instance;
      final featSvc = UnifiedFeatureService.instance;

      // Reject rate metric on rate_level feature (player_attributes)
      expect(
        () => tblSvc.createStatTemplate(
          name: 'قالب خاطئ',
          featureKey: 'player_attributes',
          metric: 'rate',
        ),
        throwsArgumentError,
      );

      final tpl = tblSvc.createStatTemplate(
        name: 'مقارنة الذهب',
        folderName: 'قوالب المقارنة',
        featureKey: 'gold_count',
        comparisonMode: 'player_vs_player',
        metric: 'current',
      );
      expect(tpl.folderName, 'قوالب المقارنة');

      tblSvc.linkPlayerToOpponent(
        warId: 'war_1',
        kingdomPlayerId: 'p_a',
        kingdomPlayerName: 'لاعب المملكة A',
        opponentId: 'opp_x',
        opponentName: 'لاعب الخصم X',
      );
      expect(tblSvc.links.length, 1);

      await featSvc.upsertFeatureValue(
        actorUserId: 'p_a',
        actorName: 'لاعب المملكة A',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'p_a',
        ownerName: 'لاعب المملكة A',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 80000,
        contextType: FeatureContextType.war,
        warId: 'war_1',
      );
      final kdRecords = featSvc.getHistory(
        viewerUserId: 'p_a',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'p_a',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        contextType: FeatureContextType.war,
      );

      final oppTable = await tblSvc.createTable(
        warId: 'war_1',
        kingdomNumber: 205,
        name: 'خصم ذهب',
        tableType: DynamicTableType.opponent,
        columns: const [
          DynamicTableColumnDef(
            id: 'col_gold',
            featureKey: 'gold_count',
            columnLabel: 'ذهب الخصم',
            displayOrder: 1,
          ),
        ],
      );
      await tblSvc.submitOpponentCellEntry(
        warId: 'war_1',
        opponentId: 'opp_x',
        opponentName: 'لاعب الخصم X',
        tableId: oppTable.id,
        columnId: 'col_gold',
        rawInputValue: 50000,
        actorUserId: 'coord_1',
        actorName: 'منسق',
        isCoordinatorOrManager: true,
      );

      final cmp = tblSvc.compareKingdomPlayerWithOpponent(
        featureKey: 'gold_count',
        kingdomPlayerLabel: 'لاعب المملكة A',
        kingdomPlayerRecords: kdRecords,
        opponentLabel: 'لاعب الخصم X',
        opponentRecords: tblSvc
            .getOpponentCellState(opponentId: 'opp_x', columnId: 'col_gold')
            .history,
      );
      expect(cmp.valueA, 80000);
      expect(cmp.valueB, 50000);
      expect(cmp.diff, 30000);
    });

    testWidgets('DynamicTableDesignerScreen creates and renders dynamic table cleanly at 360px RTL', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: DynamicTableDesignerScreen(
              warId: 'war_1',
              kingdomNumber: 205,
              currentUserId: 'coord_1',
              currentUserName: 'المنسق',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('dynamic_table_name_field')),
        'جدول الخصم السريع',
      );
      await tester.tap(find.byKey(const Key('create_dynamic_table_btn')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('جدول الخصم السريع'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('جدول الخصم السريع'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Forward-only SQL migration 20261205000004 includes dynamic tables, append-only guard & RPC', () {
      final file = File(
        'supabase/migrations/20261205000004_dynamic_tables_opponent_history_and_analytics.sql',
      );
      expect(file.existsSync(), isTrue);
      final sql = file.readAsStringSync();
      expect(sql, contains('war_player_opponent_links'));
      expect(sql, contains('fn_guard_opponent_entry_history'));
      expect(sql, contains('submit_opponent_cell_entry'));
      expect(sql, contains('recorded_at_utc DESC, entry_seq DESC, id DESC'));
    });
  });
}
