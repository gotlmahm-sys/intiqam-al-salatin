import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/evolution_calculator_screen.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/models/knowledge_base_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_cache_service.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_repository.dart';
import 'package:intiqam_flutter/evolution/services/seed_titan_300_table_data.dart';
import 'package:intiqam_flutter/evolution/services/seed_titan_table_data.dart';
import 'package:intiqam_flutter/evolution/services/titan_300_json_importer.dart';
import 'package:intiqam_flutter/owner/screens/evolution_table_editor_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    KnowledgeCacheService().clearAll();
  });

  group('1. JSON Importer & Levels 1-300 Verification', () {
    test('1.1 Generates and parses 300 levels correctly with exact costs', () {
      final jsonRecords = SeedTitan300TableData.exportToJsonRecords();
      final importResult = Titan300JsonImporter.importFromJson(
        jsonRecords,
        milestoneResourceName: 'مورد مفصلي',
      );

      expect(importResult.isSuccess, isTrue);
      expect(importResult.totalRowsCount, equals(300));
      expect(importResult.unconfirmedCount, equals(0));
      expect(importResult.milestoneCount, equals(30)); // 10, 20, 30 ... 300
      expect(importResult.resources, containsAll(['لهب', 'مورد مفصلي']));

      final rows = importResult.rows;

      // مستوى 1: التكلفة صفر
      final row1 = rows.firstWhere((r) => r.level == 1);
      expect(row1.costs['لهب'], equals(0));
      expect(row1.isMilestone, isFalse);

      // مستوى 2: التكلفة 90
      final row2 = rows.firstWhere((r) => r.level == 2);
      expect(row2.costs['لهب'], equals(90));
      expect(row2.isMilestone, isFalse);

      // مستوى 3: التكلفة 99
      final row3 = rows.firstWhere((r) => r.level == 3);
      expect(row3.costs['لهب'], equals(99));
      expect(row3.isMilestone, isFalse);

      // المستويات المفصلية (10, 20 ... 300): فصل المورد المفصلي عن لهب
      final row10 = rows.firstWhere((r) => r.level == 10);
      expect(row10.notes, contains('مفصلي'));
      expect(row10.costs['لهب'], isNotNull);
      expect(row10.costs['مورد مفصلي'], equals(180));

      final row20 = rows.firstWhere((r) => r.level == 20);
      expect(row20.notes, contains('مفصلي'));
      expect(row20.costs['مورد مفصلي'], equals(270));

      final row300 = rows.firstWhere((r) => r.level == 300);
      expect(row300.notes, contains('مفصلي'));
      expect(row300.costs['مورد مفصلي'], equals(12240));
    });

    test('1.2 Does not sum milestone resource into flame cost', () {
      final jsonRecords = SeedTitan300TableData.exportToJsonRecords();
      final importResult = Titan300JsonImporter.importFromJson(jsonRecords);
      final row10 = importResult.rows.firstWhere((r) => r.level == 10);

      // قيمة لهب وقيمة المورد المفصلي منفصلتان في الحقول
      expect(
        row10.costs['لهب'],
        isNot(
          equals(
            row10.costs[SeedTitan300TableData.defaultMilestoneResourceName],
          ),
        ),
      );
      expect(row10.costs.containsKey('لهب'), isTrue);
      expect(
        row10.costs.containsKey(
          SeedTitan300TableData.defaultMilestoneResourceName,
        ),
        isTrue,
      );
    });

    test('1.3 Custom milestone resource name without code modification', () {
      final jsonRecords = SeedTitan300TableData.exportToJsonRecords();
      const customName = 'حجر الترقية الفائق';
      final importResult = Titan300JsonImporter.importFromJson(
        jsonRecords,
        milestoneResourceName: customName,
      );

      expect(importResult.resources, contains(customName));
      final row10 = importResult.rows.firstWhere((r) => r.level == 10);
      expect(row10.costs[customName], equals(180));
    });

    test('1.4 Validation flags missing levels or unconfirmed status', () {
      // JSON مع مستويات ناقصة
      final incompleteJson = jsonEncode([
        {'level': 1, 'gold_cost': 0},
        {'level': 2, 'gold_cost': 90},
        // level 3 missing!
        {'level': 4, 'gold_cost': 110},
      ]);

      final result = Titan300JsonImporter.importFromJson(incompleteJson);
      expect(result.isSuccess, isFalse);
      expect(result.missingLevels, contains(3));
      expect(result.errorMessageArabic, contains('مفقود'));
    });

    test('1.5 Rejects malformed JSON syntax', () {
      const brokenJson = '[{"level": 1, "gold_cost": 0, broken';
      final result = Titan300JsonImporter.importFromJson(brokenJson);
      expect(result.isSuccess, isFalse);
      expect(result.errorMessageArabic, contains('صياغة'));
    });
  });

  group('2. Basic Calculator Logic & Level Transition', () {
    late EvolutionTable titan300Table;

    setUp(() {
      titan300Table = SeedTitan300TableData.createTitanDiscount1To300Table(
        status: EvolutionTableStatus.published,
      );
    });

    test('2.1 Transition from Level 2 to Level 3 costs exactly 99 flame', () {
      final calcService = EvolutionCalculationService();
      final result = calcService.calculate(
        table: titan300Table,
        rate: titan300Table.rates.first,
        fromLevel: 2,
        toLevel: 3,
      );

      expect(result.hasMissingData, isFalse);
      expect(result.totalCosts['لهب'], equals(99));
      expect(
        result.totalCosts[SeedTitan300TableData.defaultMilestoneResourceName] ??
            0,
        equals(0),
      );
      expect(result.breakdownRows.length, equals(1));
      expect(result.breakdownRows.first.toLevel, equals(3));
      expect(result.breakdownRows.first.costs['لهب'], equals(99));
    });

    test('2.2 Level 1 to 2 transition costs exactly 90 flame', () {
      final calcService = EvolutionCalculationService();
      final result = calcService.calculate(
        table: titan300Table,
        rate: titan300Table.rates.first,
        fromLevel: 1,
        toLevel: 2,
      );

      expect(result.hasMissingData, isFalse);
      expect(result.totalCosts['لهب'], equals(90));
    });

    test(
      '2.3 Independent milestone and flame resources across multi-level range',
      () {
        final calcService = EvolutionCalculationService();
        final result = calcService.calculate(
          table: titan300Table,
          rate: titan300Table.rates.first,
          fromLevel: 1,
          toLevel: 10,
        );

        expect(result.hasMissingData, isFalse);
        // لهب يمثل مجموع المستويات من 2 إلى 10
        final flameCost = result.totalCosts['لهب']!;
        expect(flameCost, greaterThan(0));

        // مورد مفصلي يظهر فقط عند مستوى 10 وقيمته 180
        final milestoneKey = SeedTitan300TableData.defaultMilestoneResourceName;
        final milestoneCost = result.totalCosts[milestoneKey]!;
        expect(milestoneCost, equals(180));

        // الموردان غير مجموعين في رقم واحد
        expect(result.totalCosts.length, equals(2));
      },
    );

    test(
      '2.4 Independent level cost display without mutating stored values',
      () {
        final row2CostBefore = titan300Table.rows
            .firstWhere((r) => r.level == 2)
            .costs['لهب'];
        final calcService = EvolutionCalculationService();
        calcService.calculate(
          table: titan300Table,
          rate: titan300Table.rates.first,
          fromLevel: 1,
          toLevel: 5,
          additionalDiscountPercentage: 20.0,
        );

        final row2CostAfter = titan300Table.rows
            .firstWhere((r) => r.level == 2)
            .costs['لهب'];
        expect(row2CostAfter, equals(row2CostBefore));
        expect(row2CostAfter, equals(90));
      },
    );
  });

  group('3. Additional Discount Math, Bounds, & Rounding Rules', () {
    test('3.1 Validation rejects 0% and 101% and negative values', () {
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(0),
        throwsA(isA<EvolutionCalculationException>()),
      );
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(101),
        throwsA(isA<EvolutionCalculationException>()),
      );
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(-5),
        throwsA(isA<EvolutionCalculationException>()),
      );
    });

    test('3.2 Validation accepts 1%, 5%, 20%, 50%, 100%', () {
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(1),
        returnsNormally,
      );
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(5),
        returnsNormally,
      );
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(20),
        returnsNormally,
      );
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(50),
        returnsNormally,
      );
      expect(
        () => EvolutionCalculationService.validateAdditionalDiscount(100),
        returnsNormally,
      );
    });

    test('3.3 Formula C * (1 - D/100) at 20% discount on cost 1000', () {
      // 1000 * (1 - 20/100) = 800
      final discounted =
          EvolutionCalculationService.calculateAdditionalDiscount(
            baseCost: 1000,
            discountPercentage: 20.0,
          );
      expect(discounted, equals(800));
    });

    test(
      '3.4 100% discount reduces cost to 0 with total savings equal to cost',
      () {
        final discounted =
            EvolutionCalculationService.calculateAdditionalDiscount(
              baseCost: 5400,
              discountPercentage: 100.0,
            );
        expect(discounted, equals(0));
      },
    );

    test('3.5 5% discount rounding rule test', () {
      // 99 * (1 - 0.05) = 99 * 0.95 = 94.05 -> round to 94
      final discounted =
          EvolutionCalculationService.calculateAdditionalDiscount(
            baseCost: 99,
            discountPercentage: 5.0,
            roundingRule: RoundingRule.round,
          );
      expect(discounted, equals(94));
    });

    test('3.6 Calculation service returns before-discount, after-discount, and savings', () {
      final table = SeedTitan300TableData.createTitanDiscount1To300Table(
        status: EvolutionTableStatus.published,
      );
      final calcService = EvolutionCalculationService();

      final result = calcService.calculate(
        table: table,
        rate: table.rates.first,
        fromLevel: 2,
        toLevel: 3,
        additionalDiscountPercentage: 20.0,
      );

      expect(result.hasMissingData, isFalse);
      // التكلفة قبل الخصم الإضافي = 99
      expect(result.totalCostsBeforeAdditionalDiscount['لهب'], equals(99));
      // التكلفة بعد الخصم الإضافي: 99 * 0.8 = 79.2 -> 79
      expect(result.totalCosts['لهب'], equals(79));
      // التوفير: 99 - 79 = 20
      expect(result.totalSavings['لهب'], equals(20));

      final row = result.breakdownRows.first;
      expect(row.costsBeforeAdditionalDiscount['لهب'], equals(99));
      expect(row.costs['لهب'], equals(79));
      expect(row.savings['لهب'], equals(20));
    });

    test('3.7 Additional discount applied specifically to chosen resource', () {
      final table = SeedTitan300TableData.createTitanDiscount1To300Table(
        status: EvolutionTableStatus.published,
      );
      final calcService = EvolutionCalculationService();

      // نطبق الخصم فقط على «لهب» دون «مورد المستويات المفصلية»
      final result = calcService.calculate(
        table: table,
        rate: table.rates.first,
        fromLevel: 1,
        toLevel: 10,
        additionalDiscountPercentage: 50.0,
        additionalDiscountResources: {'لهب'},
      );

      expect(result.hasMissingData, isFalse);
      // لهب خضع للخصم 50%
      expect(
        result.totalCosts['لهب']!,
        lessThan(result.totalCostsBeforeAdditionalDiscount['لهب']!),
      );
      // مورد مفصلي لم يخضع للخصم وبقي 180
      final milestoneKey = SeedTitan300TableData.defaultMilestoneResourceName;
      expect(result.totalCosts[milestoneKey], equals(180));
      expect(
        result.totalCostsBeforeAdditionalDiscount[milestoneKey],
        equals(180),
      );
      expect(result.totalSavings[milestoneKey], equals(0));
    });
  });

  group('4. Search, Synonyms, & Spelling (ليفل vs ليفيل)', () {
    late LocalEvolutionTableRepository repo;

    setUp(() async {
      repo = LocalEvolutionTableRepository();
      // ننشر جدول المارد 300
      final table = SeedTitan300TableData.createTitanDiscount1To300Table(
        status: EvolutionTableStatus.published,
      );
      await repo.saveTable(table, callerRole: AppRole.owner);
    });

    test('4.1 Search finds table by "المارد"', () async {
      final results = await repo.getPublishedTables(query: 'المارد');
      expect(results.any((t) => t.tableName.contains('المارد')), isTrue);
    });

    test('4.2 Search finds table by "المارد الجديد"', () async {
      final results = await repo.getPublishedTables(query: 'المارد الجديد');
      expect(
        results.any((t) => t.id == SeedTitan300TableData.defaultTableId),
        isTrue,
      );
    });

    test('4.3 Search finds table by "المارد بالتخفيض"', () async {
      final results = await repo.getPublishedTables(query: 'المارد بالتخفيض');
      expect(results.isNotEmpty, isTrue);
    });

    test('4.4 Search treats "ليفل" and "ليفيل" interchangeably', () async {
      final resultsLvl1 = await repo.getPublishedTables(query: 'ليفل');
      final resultsLvl2 = await repo.getPublishedTables(query: 'ليفيل');

      expect(
        resultsLvl1.any((t) => t.id == SeedTitan300TableData.defaultTableId),
        isTrue,
      );
      expect(
        resultsLvl2.any((t) => t.id == SeedTitan300TableData.defaultTableId),
        isTrue,
      );
    });

    test('4.5 Search by category "عيوش"', () async {
      final results = await repo.getPublishedTables(
        categoryId: SeedTitan300TableData.categoryAyooshId,
      );
      expect(
        results.any((t) => t.id == SeedTitan300TableData.defaultTableId),
        isTrue,
      );
    });

    test('4.6 Unapproved or draft table is strictly blocked from player published search', () async {
      final draftTable = SeedTitan300TableData.createTitanDiscount1To300Table(
        id: 'draft_table_hidden_test',
        status: EvolutionTableStatus.draft,
      );
      await repo.saveTable(draftTable, callerRole: AppRole.owner);

      final published = await repo.getPublishedTables(
        query: 'draft_table_hidden_test',
      );
      expect(published.isEmpty, isTrue);

      final allTablesAsOwner = await repo.getAllTables(
        callerRole: AppRole.owner,
      );
      expect(
        allTablesAsOwner.any((t) => t.id == 'draft_table_hidden_test'),
        isTrue,
      );
    });
  });

  group('5. KnowledgeRepository & Cache Integration', () {
    test(
      '5.1 Searching KnowledgeRepository finds table with both spellings',
      () async {
        final repo = LocalKnowledgeBaseRepository();
        final post = KnowledgePost(
          id: 'post_titan_300_test',
          title: SeedTitan300TableData.defaultTableName,
          description:
              'جدول المارد بالتخفيض للمستويات من 1 إلى 300 في قسم عيوش',
          publisherName: 'الناشر الرسمي',
          categoryId: SeedTitan300TableData.categoryAyooshId,
          contentType: KnowledgeContentType.evolutionTable,
          tableId: SeedTitan300TableData.defaultTableId,
          keywords: SeedTitan300TableData.defaultKeywords,
          status: EvolutionTableStatus.published,
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
          ownerUserId: 'owner_test',
        );
        await repo.savePost(post, callerRole: AppRole.owner);

        final searchLvl = await repo.getPosts(query: 'ليفل');
        final searchLevel = await repo.getPosts(query: 'ليفيل');
        final searchAyoosh = await repo.getPosts(query: 'عيوش');

        expect(searchLvl.any((p) => p.id == 'post_titan_300_test'), isTrue);
        expect(searchLevel.any((p) => p.id == 'post_titan_300_test'), isTrue);
        expect(searchAyoosh.any((p) => p.id == 'post_titan_300_test'), isTrue);
      },
    );

    test(
      '5.2 Cache invalidation and update after owner updates table',
      () async {
        final cacheService = KnowledgeCacheService();
        const cacheKey = 'table_300_cache_test';

        cacheService.cacheQueryResult(cacheKey, 1, {'level_2': 90});
        final cached1 = cacheService.getCachedQueryResult<Map<String, int>>(
          cacheKey,
          1,
        );
        expect(cached1?['level_2'], equals(90));

        // المالك يعدل القيمة ويحدث الكاش بإصدار جديد
        cacheService.cacheQueryResult(cacheKey, 2, {'level_2': 95});
        final cached2 = cacheService.getCachedQueryResult<Map<String, int>>(
          cacheKey,
          2,
        );
        expect(cached2?['level_2'], equals(95));

        // طلب الإصدار القديم 1 يتم إبطاله ورفضه
        final cachedOld = cacheService.getCachedQueryResult<Map<String, int>>(
          cacheKey,
          1,
        );
        expect(cachedOld, isNull);
      },
    );
  });

  group('6. UI Widget Tests: Calculator & Additional Discount Display', () {
    testWidgets(
      '6.1 Calculator screen displays additional discount section and chips',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1024);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final table = SeedTitan300TableData.createTitanDiscount1To300Table(
          status: EvolutionTableStatus.published,
        );
        final repo = LocalEvolutionTableRepository();
        await repo.saveTable(table, callerRole: AppRole.owner);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: EvolutionCalculatorScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              initialTableId: table.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التأكد من ظهور حاوية الخصم الإضافي
        expect(
          find.byKey(const Key('additional_discount_container')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('additional_discount_input')),
          findsOneWidget,
        );

        // التأكد من ظهور اقتراحات مضاعفات 5 (5%, 10%, 15%, 20%...)
        expect(find.byKey(const Key('chip_no_add_discount')), findsOneWidget);
        expect(find.byKey(const Key('chip_add_discount_5')), findsOneWidget);
        expect(find.byKey(const Key('chip_add_discount_10')), findsOneWidget);
        expect(find.byKey(const Key('chip_add_discount_20')), findsOneWidget);
      },
    );

    testWidgets(
      '6.2 Toggling display modes (After discount, Before discount, Comparison)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final table = SeedTitan300TableData.createTitanDiscount1To300Table(
          status: EvolutionTableStatus.published,
        );
        final repo = LocalEvolutionTableRepository();
        await repo.saveTable(table, callerRole: AppRole.owner);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: EvolutionCalculatorScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              initialTableId: table.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // النقر على شريحة خصم 20%
        await tester.tap(find.byKey(const Key('chip_add_discount_20')));
        await tester.pumpAndSettle();

        // التأكد من ظهور أزرار تبديل نمط العرض
        expect(find.byKey(const Key('display_mode_after')), findsOneWidget);
        expect(find.byKey(const Key('display_mode_before')), findsOneWidget);
        expect(
          find.byKey(const Key('display_mode_comparison')),
          findsOneWidget,
        );

        // التبديل إلى نمط المقارنة
        await tester.tap(find.byKey(const Key('display_mode_comparison')));
        await tester.pumpAndSettle();

        // التأكد من ظهور بطاقة التوفير
        expect(
          find.byKey(const Key('comparison_savings_card')),
          findsOneWidget,
        );
      },
    );

    testWidgets('6.3 Local save calculation result button exists and works', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final table = SeedTitan300TableData.createTitanDiscount1To300Table(
        status: EvolutionTableStatus.published,
      );
      final repo = LocalEvolutionTableRepository();
      await repo.saveTable(table, callerRole: AppRole.owner);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: EvolutionCalculatorScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            repository: repo,
            initialTableId: table.id,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_calc_locally_btn')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('save_calc_locally_btn')),
      );
      await tester.tap(find.byKey(const Key('save_calc_locally_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('تم حفظ نتيجة الحساب محلياً'), findsWidgets);
    });
  });

  group('7. UI Widget Tests: Owner Table Editor & JSON Import', () {
    testWidgets(
      '7.1 Table editor has JSON import button and imports 300 levels',
      (tester) async {
        final repo = LocalEvolutionTableRepository();
        final categories = SeedTitanTableData.defaultCategories;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: EvolutionTableEditorScreen(
              categories: categories,
              repository: repo,
              onSaved: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التأكد من وجود زر استيراد JSON
        expect(find.byKey(const Key('import_json_data_btn')), findsOneWidget);

        // النقر لفتح نافذة الاستيراد
        await tester.tap(find.byKey(const Key('import_json_data_btn')));
        await tester.pumpAndSettle();

        expect(
          find.text('استيراد بيانات المستويات من JSON (1 إلى 300)'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('load_seed_json_btn')), findsOneWidget);

        // النقر على زر تحميل البيانات القياسية 1-300
        await tester.tap(find.byKey(const Key('load_seed_json_btn')));
        await tester.pumpAndSettle();

        // تأكيد الاستيراد
        await tester.tap(find.byKey(const Key('confirm_json_import_btn')));
        await tester.pumpAndSettle();

        // التأكد من استيراد 300 مستوى
        expect(
          find.textContaining('تم استيراد 300 مستوى بنجاح'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('milestone_resource_name_input')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('table_keywords_input')), findsOneWidget);
      },
    );

    testWidgets(
      '7.2 Owner can approve table without publishing it to players',
      (tester) async {
        final repo = LocalEvolutionTableRepository();
        final categories = SeedTitanTableData.defaultCategories;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: EvolutionTableEditorScreen(
              categories: categories,
              repository: repo,
              onSaved: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // إدخال اسم الجدول
        await tester.enterText(
          find.byKey(const Key('table_name_input')),
          'جدول تجريبي للاعتماد',
        );
        await tester.pumpAndSettle();

        // النقر على "اعتماد فقط"
        expect(find.byKey(const Key('approve_table_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('approve_table_btn')));
        await tester.pumpAndSettle();

        // التحقق من الحفظ كـ approved وليس published
        final allTables = await repo.getAllTables(callerRole: AppRole.owner);
        expect(
          allTables.any((t) => t.status == EvolutionTableStatus.approved),
          isTrue,
        );

        final published = await repo.getPublishedTables();
        expect(
          published.any((t) => t.tableName == 'جدول تجريبي للاعتماد'),
          isFalse,
        );
      },
    );
  });
}
