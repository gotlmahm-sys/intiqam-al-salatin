import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:intiqam_flutter/coordinator/screens/dynamic_table_designer_screen.dart';
import 'package:intiqam_flutter/coordinator/widgets/coordinator_feature_overview_panel.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/features/widgets/feature_statistics_sheet.dart';
import 'package:intiqam_flutter/features/widgets/player_feature_card.dart';
import 'package:intiqam_flutter/features/widgets/stat_metric_card.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  group('Unified Workflow: 3-State Ranking, Stats Sheet, Cards, Dynamic Tables & War Features', () {
    test('3-state ranking privacy (rankAndValue, rankOnly without leak, hidden) and owner exclusion', () async {
      final svc = UnifiedFeatureService.instance;
      svc.clearForTesting();
      const kd = 1205;

      // Player A: rankAndValue
      await svc.upsertFeatureValue(
        actorUserId: 'pA',
        actorName: 'لاعب أ',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'pA',
        ownerName: 'لاعب أ',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 5000000,
      );
      await svc.setRankingVisibility(
        userId: 'pA',
        kingdomNumber: kd,
        featureKey: 'gold_count',
        visibility: FeatureRankingVisibility.rankAndValue,
      );

      // Player B: rankOnly (value MUST NOT be exposed)
      await svc.upsertFeatureValue(
        actorUserId: 'pB',
        actorName: 'لاعب ب',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'pB',
        ownerName: 'لاعب ب',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 3000000,
      );
      await svc.setRankingVisibility(
        userId: 'pB',
        kingdomNumber: kd,
        featureKey: 'gold_count',
        visibility: FeatureRankingVisibility.rankOnly,
      );

      // Player C: hidden (excluded from ranking)
      await svc.upsertFeatureValue(
        actorUserId: 'pC',
        actorName: 'لاعب ج',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'pC',
        ownerName: 'لاعب ج',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 9000000,
      );
      await svc.setRankingVisibility(
        userId: 'pC',
        kingdomNumber: kd,
        featureKey: 'gold_count',
        visibility: FeatureRankingVisibility.hidden,
      );

      // Grant pD view access to both pA and pB:
      // pA allows rankAndValue -> pD sees value; pB allows rankOnly -> pD STILL does not see value!
      await svc.grantAccess(
        ownerUserId: 'pA',
        ownerName: 'لاعب أ',
        granteeUserId: 'pD',
        granteeName: 'مشاهد',
        kingdomNumber: kd,
        featureKey: 'gold_count',
        canView: true,
      );
      await svc.grantAccess(
        ownerUserId: 'pB',
        ownerName: 'لاعب ب',
        granteeUserId: 'pD',
        granteeName: 'مشاهد',
        kingdomNumber: kd,
        featureKey: 'gold_count',
        canView: true,
      );

      final ranking = svc.getRanking(
        viewerUserId: 'pD',
        viewerRole: AppRole.player,
        kingdomNumber: kd,
        featureKey: 'gold_count',
      );

      expect(ranking.length, 2);
      expect(ranking[0].ownerUserId, 'pA');
      expect(ranking[0].rank, 1);
      expect(ranking[0].currentValue, 5000000);
      expect(ranking[0].isHiddenByPrivacy, isFalse);

      expect(ranking[1].ownerUserId, 'pB');
      expect(ranking[1].rank, 2);
      expect(ranking[1].currentValue, isNull);
      expect(ranking[1].isHiddenByPrivacy, isTrue);

      // Owner never participates in player rankings
      final ownerRanking = svc.getRanking(
        viewerUserId: 'owner1',
        viewerRole: AppRole.owner,
        kingdomNumber: kd,
        featureKey: 'gold_count',
      );
      expect(ownerRanking, isEmpty);
    });

    test('FeatureStatisticsSummary separates net change vs documented consumption and handles insufficient data', () async {
      final svc = UnifiedFeatureService.instance;
      svc.clearForTesting();
      final t0 = DateTime.utc(2026, 12, 1, 10, 0);
      final t1 = DateTime.utc(2026, 12, 5, 10, 0);

      // Only 1 entry -> insufficient data
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        rawInputValue: 1000,
        recordedAtUtc: t0,
      );
      final single = svc.computeFeatureStatistics(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        nowUtc: t1,
      );
      expect(single.insufficientData, isTrue);
      expect(single.netChange, 0);

      // Second entry: net decrease without documented consumption event -> documentedConsumption stays null
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        rawInputValue: 600,
        recordedAtUtc: t1,
      );
      final two = svc.computeFeatureStatistics(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        nowUtc: t1,
      );
      expect(two.insufficientData, isFalse);
      expect(two.lastDelta, -400);
      expect(two.confirmedDecrease, 400);
      expect(two.confirmedIncrease, 0);
      expect(two.documentedConsumption, isNull);
    });

    test('CoordinatorPlayerFeatureStatus distinguishes allowed(0), notEntered, notAllowed, explicitDeny, expired', () async {
      final svc = UnifiedFeatureService.instance;
      svc.clearForTesting();
      const kd = 1205;
      final now = DateTime.utc(2026, 12, 6, 12, 0);

      // pAllowedZero: entered true 0 and granted view to coord1
      await svc.upsertFeatureValue(
        actorUserId: 'pAllowedZero',
        actorName: 'صفر حقيقي',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'pAllowedZero',
        ownerName: 'صفر حقيقي',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 0,
        recordedAtUtc: now,
      );
      await svc.grantAccess(
        ownerUserId: 'pAllowedZero',
        ownerName: 'صفر حقيقي',
        kingdomNumber: kd,
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        featureKey: 'gold_count',
        canView: true,
      );

      // pNotEntered: granted view, no entry yet
      await svc.grantAccess(
        ownerUserId: 'pNotEntered',
        ownerName: 'لم يدخل',
        kingdomNumber: kd,
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        featureKey: 'gold_count',
        canView: true,
      );

      // pExplicitDeny: entered value, explicit deny to coord1
      await svc.upsertFeatureValue(
        actorUserId: 'pExplicitDeny',
        actorName: 'منع صريح',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'pExplicitDeny',
        ownerName: 'منع صريح',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 500,
        recordedAtUtc: now,
      );
      await svc.grantAccess(
        ownerUserId: 'pExplicitDeny',
        ownerName: 'منع صريح',
        kingdomNumber: kd,
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        featureKey: 'gold_count',
        explicitDeny: true,
      );

      // pExpired: expired grant
      await svc.grantAccess(
        ownerUserId: 'pExpired',
        ownerName: 'منتهي',
        kingdomNumber: kd,
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        featureKey: 'gold_count',
        canView: true,
        expiresAtUtc: now.subtract(const Duration(hours: 1)),
      );

      final overview = svc.getCoordinatorOverviewForFeature(
        coordinatorUserId: 'coord1',
        coordinatorRole: AppRole.coordinator,
        kingdomNumber: kd,
        featureKey: 'gold_count',
        kingdomPlayers: const [
          (userId: 'pAllowedZero', name: 'صفر حقيقي'),
          (userId: 'pNotEntered', name: 'لم يدخل'),
          (userId: 'pNotAllowed', name: 'غير مسموح'),
          (userId: 'pExplicitDeny', name: 'منع صريح'),
          (userId: 'pExpired', name: 'منتهي'),
        ],
        nowUtc: now,
      );

      final byId = {for (final s in overview) s.playerUserId: s};
      expect(byId['pAllowedZero']!.state, CoordinatorAccessState.allowed);
      expect(byId['pAllowedZero']!.canonicalValue, 0);
      expect(byId['pNotEntered']!.state, CoordinatorAccessState.notEntered);
      expect(byId['pNotAllowed']!.state, CoordinatorAccessState.notAllowed);
      expect(byId['pExplicitDeny']!.state, CoordinatorAccessState.explicitDeny);
      expect(byId['pExpired']!.state, CoordinatorAccessState.expired);
    });

    test('DynamicWarTablesService: schemaVersion, publishStatus, archivedColumns, confidenceLevel, and strict assistant column hiding', () async {
      final svc = DynamicWarTablesService.instance;
      svc.clearForTesting();
      final table = await svc.createTable(
        warId: 'war_1',
        kingdomNumber: 1205,
        name: 'جدول خصوم',
        tableType: DynamicTableType.opponent,
        columns: const [
          DynamicTableColumnDef(
            id: 'col_visible',
            featureKey: 'gold_count',
            columnLabel: 'الذهب',
            displayOrder: 0,
            editorUserIds: {'assistant_1'},
          ),
          DynamicTableColumnDef(
            id: 'col_secret',
            featureKey: 'player_troops',
            columnLabel: 'الجيش السري',
            displayOrder: 1,
            editorUserIds: {'other_assistant'},
          ),
        ],
      );

      // Assistant sees ONLY col_visible; col_secret is strictly hidden (not locked)
      final visibleForAssistant = svc.visibleColumnsForActor(
        table: table,
        actorUserId: 'assistant_1',
        isCoordinatorOrManager: false,
      );
      expect(visibleForAssistant.map((c) => c.id), ['col_visible']);

      // Publish bumps schemaVersion
      svc.setTablePublishStatus(
        tableId: table.id,
        status: TablePublishStatus.published,
      );
      expect(svc.tables.first.publishStatus, TablePublishStatus.published);
      expect(svc.tables.first.schemaVersion, 2);

      // Submit opponent cell with confidence & sourceNote
      final entry = await svc.submitOpponentCellEntry(
        warId: 'war_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: table.id,
        columnId: 'col_visible',
        rawInputValue: 12,
        actorUserId: 'assistant_1',
        actorName: 'مساعد',
        confidenceLevel: 'estimated',
        sourceNote: 'تقدير من تقرير الاستطلاع',
      );
      expect(entry.confidenceLevel, 'estimated');
      expect(entry.sourceNote, 'تقدير من تقرير الاستطلاع');

      // Archive column preserves history and bumps schemaVersion
      svc.archiveTableColumn(tableId: table.id, columnId: 'col_visible');
      expect(svc.tables.first.columns.length, 1);
      expect(svc.tables.first.archivedColumns.map((c) => c.id), ['col_visible']);
      expect(svc.tables.first.schemaVersion, 3);
    });

    test('WarFeatureConfig and Start vs End war comparison never mislabels net delta as confirmed consumption', () {
      final svc = UnifiedFeatureService.instance;
      svc.clearForTesting();
      svc.configureWarFeature(
        warId: 'war_99',
        featureKey: 'gold_count',
        usageTiming: WarFeatureUsageTiming.comparison,
      );
      expect(svc.getWarFeatureConfigs('war_99').length, 1);

      final missing = svc.compareWarFeatureStartVsEnd(
        warId: 'war_99',
        ownerUserId: 'p1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
      );
      expect(missing.status, 'missing');

      final partial = svc.compareWarFeatureStartVsEnd(
        warId: 'war_99',
        ownerUserId: 'p1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        startValueOverride: 1000,
      );
      expect(partial.status, 'partial');

      final confirmed = svc.compareWarFeatureStartVsEnd(
        warId: 'war_99',
        ownerUserId: 'p1',
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        startValueOverride: 1000,
        endValueOverride: 750,
      );
      expect(confirmed.status, 'confirmed');
      expect(confirmed.netDelta, -250);
      expect(confirmed.statusLabel.contains('ليس استهلاكاً مؤكداً'), isTrue);
    });

    testWidgets('PlayerFeatureCard, StatMetricCard, FeatureStatisticsSheet & DynamicTableDesignerScreen render RTL cleanly', (tester) async {
      final svc = UnifiedFeatureService.instance;
      svc.clearForTesting();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(
                children: [
                  const StatMetricCard(
                    title: 'توفر الذهب',
                    primaryValue: '1 متاحة من 2',
                    subtitle: 'غير مدخل: 1',
                    dataSource: 'Feature Registry',
                    calculationMethod: 'عد المصرح بهم',
                    periodLabel: 'الحالي',
                    authorizedCount: 1,
                    notEnteredCount: 1,
                    authorizedPlayers: ['أحمد'],
                  ),
                  const PlayerFeatureCard(
                    status: CoordinatorPlayerFeatureStatus(
                      playerUserId: 'p1',
                      playerName: 'أحمد',
                      state: CoordinatorAccessState.explicitDeny,
                    ),
                    featureDisplayName: 'الذهب',
                  ),
                  const CoordinatorFeatureOverviewPanel(
                    coordinatorUserId: 'coord1',
                    coordinatorRole: AppRole.coordinator,
                    kingdomNumber: 1205,
                    players: [(userId: 'p1', name: 'أحمد')],
                  ),
                  const SizedBox(
                    height: 300,
                    child: DynamicTableDesignerScreen(
                      warId: 'war_1',
                      kingdomNumber: 1205,
                      currentUserId: 'coord1',
                      currentUserName: 'منسق',
                    ),
                  ),
                  SizedBox(
                    height: 300,
                    child: FeatureStatisticsSheet(
                      spec: UnifiedFeatureService.defaultSpecs.first,
                      viewerUserId: 'p1',
                      viewerRole: AppRole.player,
                      kingdomNumber: 1205,
                      ownerUserId: 'p1',
                      ownerName: 'أحمد',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('توفر الذهب'), findsOneWidget);
      expect(find.text('محجوب بمنع صريح'), findsOneWidget);

      // Tap StatMetricCard -> opens detail dialog
      await tester.tap(find.text('توفر الذهب'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Feature Registry', findRichText: true), findsWidgets);
    });
  });
}
