import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/models/knowledge_base_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_cache_service.dart';
import 'package:intiqam_flutter/evolution/services/supabase_knowledge_repository.dart';
import 'package:intiqam_flutter/evolution/services/unified_knowledge_search_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

EvolutionTable createTestTable({
  required String id,
  required String tableName,
  String evolutionType = 'dragon',
  String categoryId = 'cat_test',
  String publisherName = 'مالك النظام',
  String? sourceUrl,
  List<String> synonyms = const [],
  List<int> explicitZeroCostLevels = const [],
  LevelCostMeaning levelMeaning = LevelCostMeaning.transitionToLevel,
  EvolutionTableStatus status = EvolutionTableStatus.published,
  List<EvolutionRate>? rates,
  required List<EvolutionTableRow> rows,
}) {
  final now = DateTime.now();
  return EvolutionTable(
    id: id,
    tableName: tableName,
    evolutionType: evolutionType,
    categoryId: categoryId,
    publisherName: publisherName,
    sourceUrl: sourceUrl,
    synonyms: synonyms,
    explicitZeroCostLevels: explicitZeroCostLevels,
    levelMeaning: levelMeaning,
    status: status,
    rates:
        rates ??
        const [
          EvolutionRate(
            id: 'r_std',
            name: 'بدون تخفيض',
            rateType: EvolutionRateType.calculatedDiscount,
            discountPercentage: 0.0,
          ),
        ],
    rows: rows,
    ownerUserId: 'usr_test_owner_sys',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late KnowledgeCacheService cacheService;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cacheService = KnowledgeCacheService();
  });

  group('1. Cloud Save Fallback & Local Draft Retention', () {
    test('Saving draft saves locally without throwing UnauthorizedOperationException for test owner', () async {
      final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

      final table = createTestTable(
        id: 'tbl_draft_1',
        tableName: 'جدول تجريبي محلي',
        status: EvolutionTableStatus.draft,
        rows: const [
          EvolutionTableRow(level: 1, costs: {'لهب': 100}),
          EvolutionTableRow(level: 2, costs: {'لهب': 200}),
        ],
      );

      final post = KnowledgePost(
        id: 'post_draft_1',
        title: 'منشور مسودة تجريبي',
        publisherName: 'مالك النظام',
        categoryId: 'cat_test',
        contentType: KnowledgeContentType.evolutionTable,
        workingTable: table,
        status: EvolutionTableStatus.draft,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'usr_test_owner_sys',
      );

      // Should succeed and save locally without throwing
      await repo.savePost(post, callerRole: AppRole.owner);

      // Verify that repository retains the draft
      final allPosts = await repo.getPosts(
        callerRole: AppRole.owner,
        currentUserId: 'usr_test_owner_sys',
      );
      expect(allPosts.any((p) => p.id == 'post_draft_1'), isTrue);
    });

    test('Publishing to cloud without valid cloud UUID throws UnauthorizedOperationException but retains local draft', () async {
      final repo = SupabaseKnowledgeRepository(cacheService: cacheService);

      final table = createTestTable(
        id: 'tbl_pub_1',
        tableName: 'جدول نشر للتجربة',
        status: EvolutionTableStatus.published,
        rows: const [
          EvolutionTableRow(level: 1, costs: {'لهب': 100}),
          EvolutionTableRow(level: 2, costs: {'لهب': 200}),
        ],
      );

      final post = KnowledgePost(
        id: 'post_pub_1',
        title: 'منشور نشر تجريبي',
        publisherName: 'مالك النظام',
        categoryId: 'cat_test',
        contentType: KnowledgeContentType.evolutionTable,
        workingTable: table,
        status: EvolutionTableStatus.published,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'usr_test_owner_sys',
      );

      // When attempting cloud publish without real Supabase session, throws informative exception
      expect(
        () async => await repo.savePost(
          post,
          callerRole: AppRole.owner,
          requireCloudAuth: true,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // User data MUST NOT be lost! Verify local draft copy was preserved before exception
      final allPosts = await repo.getPosts(
        callerRole: AppRole.owner,
        currentUserId: 'usr_test_owner_sys',
      );
      expect(allPosts.any((p) => p.id == 'post_pub_1'), isTrue);
    });
  });

  group('2. Missing & Duplicate Level Rules', () {
    test('Duplicate level for different resources is valid and merged correctly without double counting', () {
      final table = createTestTable(
        id: 'tbl_multi_res',
        tableName: 'جدول موارد متعددة للمستوى',
        rows: const [
          EvolutionTableRow(level: 9, costs: {'لهب': 80}),
          EvolutionTableRow(level: 10, costs: {'لهب': 100}),
          EvolutionTableRow(
            level: 10,
            costs: {'رماد': 5},
            rowLabel: 'متطلب مفصلي',
          ),
          EvolutionTableRow(level: 11, costs: {'لهب': 120}),
        ],
      );

      expect(table.validAdditionalResourceLevels, contains(10));
      expect(table.suspiciousDuplicateLevels, isEmpty);

      final merged = EvolutionCalculationService.buildMergedRowsByLevel(
        table,
        table.resources,
      );
      expect(merged.length, 3);
      expect(merged[10]!.costs['لهب'], 100);
      expect(merged[10]!.costs['رماد'], 5);
      expect(merged[10]!.rowLabel, 'متطلب مفصلي');
    });

    test('Duplicate level for the SAME resource is flagged as suspicious duplicate', () {
      final table = createTestTable(
        id: 'tbl_suspicious',
        tableName: 'جدول تكرار مشبوه',
        rows: const [
          EvolutionTableRow(level: 10, costs: {'لهب': 100}),
          EvolutionTableRow(level: 10, costs: {'لهب': 150}),
        ],
      );

      expect(table.suspiciousDuplicateLevels, contains(10));
      expect(table.validAdditionalResourceLevels, isEmpty);
    });

    test('Missing level is detected and rejected unless explicitly confirmed as zero cost', () {
      final tableMissing = createTestTable(
        id: 'tbl_missing',
        tableName: 'جدول مستويات ناقصة',
        rows: const [
          EvolutionTableRow(level: 1, costs: {'لهب': 10}),
          EvolutionTableRow(level: 2, costs: {'لهب': 20}),
          // Level 3 is missing!
          EvolutionTableRow(level: 4, costs: {'لهب': 40}),
        ],
      );

      final missing = tableMissing.detectMissingLevels(1, 4);
      expect(missing, contains(3));

      final calcService = EvolutionCalculationService();
      // Without explicit confirmation, calculating through level 3 throws EvolutionCalculationException
      expect(
        () => calcService.calculate(
          table: tableMissing,
          rate: tableMissing.rates.first,
          fromLevel: 1,
          toLevel: 4,
        ),
        throwsA(isA<EvolutionCalculationException>()),
      );

      // When Level 3 is confirmed explicitly as 0-cost:
      final tableExplicitZero = tableMissing.copyWith(
        explicitZeroCostLevels: [3],
      );
      expect(tableExplicitZero.detectMissingLevels(1, 4), isEmpty);

      final result = calcService.calculate(
        table: tableExplicitZero,
        rate: tableExplicitZero.rates.first,
        fromLevel: 1,
        toLevel: 4,
      );

      // Transitions: 1->2 (20), 2->3 (0 explicit), 3->4 (40) => Total = 60
      expect(result.totalCosts['لهب'], 60);
      expect(result.transitionsCount, 3);
    });
  });

  group(
    '3. Section 4 Mandatory Test Case: Upgrade 1 to 20 with Ash at Level 10',
    () {
      late EvolutionTable testTable;
      late EvolutionCalculationService calcService;

      setUp(() {
        calcService = EvolutionCalculationService();

        // Build table 1..20
        // Flame cost = level * 10
        // Level 10 has extra requirement: Ash = 50
        final rows = <EvolutionTableRow>[
          const EvolutionTableRow(level: 1, costs: {'لهب': 0, 'رماد': 0}),
        ];

        for (int lvl = 2; lvl <= 20; lvl++) {
          rows.add(EvolutionTableRow(level: lvl, costs: {'لهب': lvl * 10}));
          if (lvl == 10) {
            rows.add(
              const EvolutionTableRow(
                level: 10,
                costs: {'رماد': 50},
                rowLabel: 'متطلب بلوري خاص',
              ),
            );
          }
        }

        testTable = createTestTable(
          id: 'tbl_test_case_1_20',
          tableName: 'جدول اختبار الترقية من 1 إلى 20',
          evolutionType: 'hero',
          rows: rows,
        );
      });

      test(
        'Mode B: Total costs for levels 1 to 20 with extra Ash at Level 10',
        () {
          final res = calcService.calculate(
            table: testTable,
            rate: testTable.rates.first,
            fromLevel: 1,
            toLevel: 20,
          );

          // Sum of Flame from lvl 2 to 20:
          // (2 + 3 + ... + 20) * 10 = ( (20 * 21)/2 - 1 ) * 10 = (210 - 1) * 10 = 2090
          expect(res.totalCosts['لهب'], 2090);
          // Extra Ash requirement only at Level 10 = 50
          expect(res.totalCosts['رماد'], 50);
          // Flame counted once for level 10 (100) and Ash counted once (50)
          expect(res.transitionsCount, 19);

          final lvl10Breakdown = res.breakdownRows.firstWhere(
            (r) => r.toLevel == 10,
          );
          expect(lvl10Breakdown.costs['لهب'], 100);
          expect(lvl10Breakdown.costs['رماد'], 50);
        },
      );

      test('Mode A: Reachable level calculation when player is constrained by additional resource (Ash)', () {
        // Player has ample Flame (1500) but only 30 Ash (< 50 needed for Level 10)
        final reachable = calcService.calculateReachableLevel(
          table: testTable,
          currentLevel: 1,
          availableBalances: {'لهب': 1500, 'رماد': 30},
          targetGoalLevel: 20,
        );

        // Must reach Level 9 and be blocked at Level 10 by Ash deficit
        expect(reachable.reachedLevel, 9);
        expect(reachable.isNextLevelBlockedByAdditionalResource, isTrue);
        expect(reachable.nextLevelMissingResources, contains('رماد'));

        // Next level (Level 10) requirements:
        expect(reachable.nextLevelCosts['لهب'], 100);
        expect(reachable.nextLevelCosts['رماد'], 50);
        // Deficit: Flame remaining is ample (1500 - 440 = 1060 >= 100), Ash deficit is 50 - 30 = 20
        expect(reachable.nextLevelDeficits['رماد'], 20);
        expect(reachable.nextLevelDeficits['لهب'] ?? 0, 0);

        // Consumed for levels 1->9: (2+..+9)*10 = 440 Flame, 0 Ash
        expect(reachable.consumedResources['لهب'], 440);
        expect(reachable.consumedResources['رماد'], 0);
        // Remaining:
        expect(reachable.remainingBalances['لهب'], 1500 - 440);
        expect(reachable.remainingBalances['رماد'], 30);
      });

      test('Mode A: When player has enough Ash (50), reaches higher level limited by Flame', () {
        final reachable = calcService.calculateReachableLevel(
          table: testTable,
          currentLevel: 1,
          availableBalances: {'لهب': 1500, 'رماد': 50},
          targetGoalLevel: 20,
        );

        // With 50 Ash, passes Level 10!
        // Let's check max level with 1500 Flame:
        // 1..16: (2+..+16)*10 = 1350 <= 1500
        // 1..17: (2+..+17)*10 = 1520 > 1500
        // Reached level must be exactly 16
        expect(reachable.reachedLevel, 16);
        expect(reachable.consumedResources['رماد'], 50);
        expect(reachable.remainingBalances['رماد'], 0);
        expect(reachable.consumedResources['لهب'], 1350);
        expect(reachable.remainingBalances['لهب'], 150);

        // Next level is 17: costs 170 Flame, deficit is 170 - 150 = 20
        expect(reachable.nextLevelCosts['لهب'], 170);
        expect(reachable.nextLevelDeficits['لهب'], 20);
      });
    },
  );

  group('4. Unified Knowledge Search & RBAC Rules', () {
    late List<EvolutionTable> tables;
    late List<KnowledgePost> libraryPosts;

    setUp(() {
      final table = createTestTable(
        id: 'tbl_search_1',
        tableName: 'جدول المارد المتطور 300',
        evolutionType: 'titan',
        publisherName: 'القائد المنتصر',
        sourceUrl: 'https://wiki.intiqam.com/marid300',
        synonyms: const ['عملاق', 'وحش النار'],
        categoryId: 'cat_dragons',
        status: EvolutionTableStatus.published,
        rows: const [
          EvolutionTableRow(
            level: 1,
            costs: {'لهب': 100},
            textValues: {'ملاحظة': 'بداية المسار'},
          ),
          EvolutionTableRow(
            level: 10,
            costs: {'لهب': 1000},
            rowLabel: 'صف الذروة',
          ),
        ],
      );

      final draftTable = createTestTable(
        id: 'tbl_draft_secret',
        tableName: 'جدول سري مستقبلي',
        evolutionType: 'secret',
        status: EvolutionTableStatus.draft,
        rows: const [],
      );

      tables = [table, draftTable];

      libraryPosts = [
        KnowledgePost(
          id: 'post_published_1',
          title: 'جدول المارد المتطور 300',
          publisherName: 'القائد المنتصر',
          categoryId: 'cat_dragons',
          workingTable: table,
          keywords: const ['مارد', 'لهب', 'تطوير'],
          status: EvolutionTableStatus.published,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner_uuid_real',
        ),
        KnowledgePost(
          id: 'post_draft_secret',
          title: 'مسودة سرية للتطوير المستقبلي',
          publisherName: 'مالك النظام',
          categoryId: 'cat_dragons',
          workingTable: draftTable,
          keywords: const ['سري', 'تكتيك'],
          status: EvolutionTableStatus.draft,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          ownerUserId: 'owner_uuid_real',
        ),
      ];
    });

    test('Searches by synonym ("وحش النار") finds table', () {
      final results = UnifiedKnowledgeSearchService.search(
        rawQuery: 'وحش النار',
        tables: tables,
        posts: libraryPosts,
        callerRole: AppRole.player,
      );

      expect(results, isNotEmpty);
      expect(
        results.any((r) => r.matchLocation == SearchMatchLocation.synonym),
        isTrue,
      );
    });

    test('Searches by cell text value ("بداية المسار") finds specific cell and row', () {
      final results = UnifiedKnowledgeSearchService.search(
        rawQuery: 'بداية المسار',
        tables: tables,
        posts: libraryPosts,
        callerRole: AppRole.player,
      );

      expect(results, isNotEmpty);
      final cellMatch = results.firstWhere(
        (r) => r.matchLocation == SearchMatchLocation.cellValue,
      );
      expect(cellMatch.matchedCell?.level, 1);
    });

    test('Searches by row label ("صف الذروة") finds matching row', () {
      final results = UnifiedKnowledgeSearchService.search(
        rawQuery: 'صف الذروة',
        tables: tables,
        posts: libraryPosts,
        callerRole: AppRole.player,
      );

      expect(results, isNotEmpty);
      final rowMatch = results.firstWhere(
        (r) => r.matchLocation == SearchMatchLocation.rowLabel,
      );
      expect(rowMatch.matchedCell?.level, 10);
    });

    test('RBAC: Draft posts are invisible to players but visible to owner', () {
      final playerResults = UnifiedKnowledgeSearchService.search(
        rawQuery: 'سري',
        tables: tables,
        posts: libraryPosts,
        callerRole: AppRole.player,
      );
      expect(playerResults, isEmpty);

      final ownerResults = UnifiedKnowledgeSearchService.search(
        rawQuery: 'سري',
        tables: tables,
        posts: libraryPosts,
        callerRole: AppRole.owner,
      );
      expect(ownerResults, isNotEmpty);
      expect(
        ownerResults.any(
          (r) => r.id == 'tbl_draft_secret' || r.id == 'post_draft_secret',
        ),
        isTrue,
      );
    });
  });
}
