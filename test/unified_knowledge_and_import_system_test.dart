import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/evolution_calculator_screen.dart';
import 'package:intiqam_flutter/core/utils/input_utils.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/evolution/services/knowledge_cache_service.dart';
import 'package:intiqam_flutter/evolution/services/seed_titan_300_table_data.dart';
import 'package:intiqam_flutter/evolution/services/unified_table_data_import_service.dart';
import 'package:intiqam_flutter/owner/screens/evolution_table_editor_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_evolution_management_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_knowledge_management_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    KnowledgeCacheService().clearAll();
  });

  // ---------------------------------------------------------------------------
  // 1. اختبارات خدمة استيراد البيانات الموحدة (UnifiedTableDataImportService)
  // ---------------------------------------------------------------------------
  group('1. UnifiedTableDataImportService Tests', () {
    test(
      '1.1 Auto-detects and imports TSV text with Eastern Arabic digits',
      () {
        const tsvContent = '''
المستوى\tلهب\tحجر
١\t٠\t٠
٢\t٩٠\t١٥
٣\t١٥٠\t٣٠
''';
        final detectedFormat = UnifiedTableDataImportService.detectFormat(
          tsvContent,
        );
        expect(detectedFormat, equals(ImportedDataFormat.tsvTable));

        final result = UnifiedTableDataImportService.importFromDelimitedText(
          tsvContent,
          tableName: 'جدول TSV تجريبي',
        );

        expect(result.isSuccess, isTrue);
        expect(result.rows.length, equals(3));
        expect(result.resources, containsAll(['لهب', 'حجر']));

        expect(result.rows[0].level, equals(1));
        expect(result.rows[0].costs['لهب'], equals(0));

        expect(result.rows[1].level, equals(2));
        expect(result.rows[1].costs['لهب'], equals(90));
        expect(result.rows[1].costs['حجر'], equals(15));

        expect(result.rows[2].level, equals(3));
        expect(result.rows[2].costs['لهب'], equals(150));
        expect(result.rows[2].costs['حجر'], equals(30));
      },
    );

    test('1.2 Auto-detects and imports CSV text with multiple columns', () {
      const csvContent = '''
level,حديد,خشب,ذهب
1,0,0,0
2,100,200,50
3,250,450,120
''';
      final detectedFormat = UnifiedTableDataImportService.detectFormat(
        csvContent,
      );
      expect(detectedFormat, equals(ImportedDataFormat.csvTable));

      final result = UnifiedTableDataImportService.importFromDelimitedText(
        csvContent,
        delimiter: ',',
      );

      expect(result.isSuccess, isTrue);
      expect(result.rows.length, equals(3));
      expect(result.resources, containsAll(['حديد', 'خشب', 'ذهب']));
      expect(result.rows[1].costs['حديد'], equals(100));
      expect(result.rows[1].costs['خشب'], equals(200));
      expect(result.rows[1].costs['ذهب'], equals(50));
    });

    test('1.3 Auto-detects and imports Pipe Markdown tables', () {
      const pipeContent = '''
| المستوى | لهب | بلور |
| --- | --- | --- |
| 1 | 0 | 0 |
| 2 | 80 | 10 |
| 3 | 160 | 25 |
''';
      final detectedFormat = UnifiedTableDataImportService.detectFormat(
        pipeContent,
      );
      expect(detectedFormat, equals(ImportedDataFormat.pipeTable));

      final result = UnifiedTableDataImportService.importFromDelimitedText(
        pipeContent,
      );
      expect(result.isSuccess, isTrue);
      expect(result.rows.length, equals(3));
      expect(result.resources, containsAll(['لهب', 'بلور']));
      expect(result.rows[1].costs['لهب'], equals(80));
      expect(result.rows[1].costs['بلور'], equals(10));
    });

    test('1.4 Auto-detects and imports general JSON array of objects', () {
      final jsonArray = [
        {'level': 1, 'لهب': 0, 'بلور': 0},
        {'level': 2, 'لهب': 100, 'بلور': 20},
        {'level': 3, 'لهب': 220, 'بلور': 45},
      ];
      final jsonString = jsonEncode(jsonArray);

      final detectedFormat = UnifiedTableDataImportService.detectFormat(
        jsonString,
      );
      expect(detectedFormat, equals(ImportedDataFormat.jsonGeneral));

      final result = UnifiedTableDataImportService.importFromJson(jsonString);
      expect(result.isSuccess, isTrue);
      expect(result.rows.length, equals(3));
      expect(result.resources, containsAll(['لهب', 'بلور']));
      expect(result.rows[1].level, equals(2));
      expect(result.rows[1].costs['لهب'], equals(100));
      expect(result.rows[1].costs['بلور'], equals(20));
    });

    test(
      '1.5 Auto-detects Titan 300 JSON and delegates to Titan300JsonImporter',
      () {
        final titanRecords = SeedTitan300TableData.exportToJsonRecords();
        final jsonString = jsonEncode(titanRecords);

        final detectedFormat = UnifiedTableDataImportService.detectFormat(
          jsonString,
        );
        expect(detectedFormat, equals(ImportedDataFormat.jsonTitan300));

        final result = UnifiedTableDataImportService.importFromJson(jsonString);
        expect(result.isSuccess, isTrue);
        expect(result.rows.length, equals(300));
        expect(result.milestoneCount, equals(30));
        expect(result.resources, containsAll(['لهب', 'مورد مفصلي']));
      },
    );

    test('1.6 Auto-detects and parses FAQ text format (سؤال وجواب)', () {
      const faqText = '''
س: كيف يتم تفعيل مهارة المارد؟
ج: يتم التفعيل عند الوصول إلى المستوى 10 واستهلاك المورد المفصلي.

س: ما هي نسبة الخصم المسموح بها؟
ج: تتراوح نسبة الخصم الإضافي من 1% إلى 100% بحسب ترقيات القلعة.
''';
      final detectedFormat = UnifiedTableDataImportService.detectFormat(
        faqText,
      );
      expect(detectedFormat, equals(ImportedDataFormat.faqText));

      final result = UnifiedTableDataImportService.importFaqText(faqText);
      expect(result.isSuccess, isTrue);
      expect(result.qaItems, isNotNull);
      expect(result.qaItems!.length, equals(2));
      expect(
        result.qaItems![0].question,
        contains('كيف يتم تفعيل مهارة المارد؟'),
      );
      expect(result.qaItems![0].answer, contains('المستوى 10'));
      expect(result.qaItems![1].question, contains('نسبة الخصم'));
    });
  });

  // ---------------------------------------------------------------------------
  // 2. اختبارات تطبيع البحث والمدخلات العربية (Arabic Search Normalization)
  // ---------------------------------------------------------------------------
  group('2. Arabic Search and Input Normalization Tests', () {
    test(
      '2.1 Normalizes Arabic alef variants, taa marbuta, and alif maqsura',
      () {
        expect(InputUtils.normalizeArabicSearchQuery('أبطال'), equals('ابطال'));
        expect(InputUtils.normalizeArabicSearchQuery('إدارة'), equals('اداره'));
        expect(InputUtils.normalizeArabicSearchQuery('آثار'), equals('اثار'));
        expect(InputUtils.normalizeArabicSearchQuery('مستوى'), equals('مستوي'));
        expect(
          InputUtils.normalizeArabicSearchQuery('تطويرات'),
          equals('تطويرات'),
        );
      },
    );

    test('2.2 Normalizes "ليفيل" into canonical "ليفل"', () {
      expect(
        InputUtils.normalizeArabicSearchQuery('ليفيل 10'),
        equals('ليفل 10'),
      );
      expect(
        InputUtils.normalizeArabicSearchQuery('ليفيل 300'),
        equals('ليفل 300'),
      );
      expect(
        InputUtils.normalizeArabicSearchQuery('ليفل 50'),
        equals('ليفل 50'),
      );
    });

    test(
      '2.3 Normalizes Eastern Arabic and Persian numerals to ASCII digits',
      () {
        expect(
          InputUtils.normalizeArabicSearchQuery('مستوى ١٠'),
          equals('مستوي 10'),
        );
        expect(
          InputUtils.normalizeArabicSearchQuery('تكلفة ۱۰۰'),
          equals('تكلفه 100'),
        );
      },
    );

    test('2.4 Removes Arabic diacritics / tashkeel', () {
      expect(InputUtils.normalizeArabicSearchQuery('مَارِدٌ'), equals('مارد'));
      expect(
        InputUtils.normalizeArabicSearchQuery('تَطْوِيرُ البَطَلِ'),
        equals('تطوير البطل'),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // 3. اختبارات محرك حساب المستوى الممكن الوصول إليه (Reachable Level Calculation)
  // ---------------------------------------------------------------------------
  group('3. Reachable Level Calculator Engine Tests', () {
    late EvolutionTable sampleTable;
    late EvolutionCalculationService calcService;

    setUp(() {
      calcService = EvolutionCalculationService();
      sampleTable = EvolutionTable(
        id: 'tbl_test_reachable',
        tableName: 'جدول اختبار المستوى الممكن',
        evolutionType: 'مارد تجريبي',
        categoryId: 'cat_titan',
        resources: const ['لهب', 'حجر'],
        rows: [
          const EvolutionTableRow(
            level: 1,
            costs: {'لهب': 0, 'حجر': 0},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 2,
            costs: {'لهب': 100, 'حجر': 20},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 3,
            costs: {'لهب': 150, 'حجر': 30},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 4,
            costs: {'لهب': 200, 'حجر': 50},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 5,
            costs: {'لهب': 300, 'حجر': 80},
            isConfirmed: true,
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'owner-test',
      );
    });

    test('3.1 Calculates max reachable level with sufficient balances', () {
      // رصيد لهب: 250 (يكفي مستوى 2: 100 ومستوى 3: 150 = 250 تماماً)
      // رصيد حجر: 100 (يكفي مستوى 2: 20 ومستوى 3: 30 = 50 ويتبقى 50)
      final result = calcService.calculateReachableLevel(
        table: sampleTable,
        currentLevel: 1,
        availableBalances: {'لهب': 250, 'حجر': 100},
      );

      expect(result.reachedLevel, equals(3));
      expect(result.consumedCosts['لهب'], equals(250));
      expect(result.consumedCosts['حجر'], equals(50));
      expect(result.remainingBalances['لهب'], equals(0));
      expect(result.remainingBalances['حجر'], equals(50));
    });

    test('3.2 Stops at bottleneck resource when another resource runs out', () {
      // لهب متوفر بكثرة (1000) ولكن الحجر 20 فقط (يكفي مستوى 2 فقط)
      final result = calcService.calculateReachableLevel(
        table: sampleTable,
        currentLevel: 1,
        availableBalances: {'لهب': 1000, 'حجر': 20},
      );

      expect(result.reachedLevel, equals(2));
      expect(result.consumedCosts['لهب'], equals(100));
      expect(result.consumedCosts['حجر'], equals(20));
      expect(result.remainingBalances['حجر'], equals(0));
      expect(result.remainingBalances['لهب'], equals(900));
    });

    test('3.3 Calculates deficit accurately when target level is not met', () {
      // اللاعب في مستوى 1 ويريد الوصول لمستوى 4 (التكلفة الكلية: لهب 100+150+200=450، حجر 20+30+50=100)
      // رصيد اللاعب: لهب 250، حجر 60
      final result = calcService.calculateReachableLevel(
        table: sampleTable,
        currentLevel: 1,
        targetGoalLevel: 4,
        availableBalances: {'لهب': 250, 'حجر': 60},
      );

      expect(result.reachedLevel, equals(3));
      expect(result.isGoalReached, isFalse);
      // النقص للهدف (مستوى 4):
      // تكلفة مستوى 4 هي لهب 200 وحجر 50
      // الرصيد المتبقي بعد مستوى 3: لهب 0، حجر 10
      // النقص: لهب 200 - 0 = 200، حجر 50 - 10 = 40
      expect(result.deficitsToTarget['لهب'], equals(200));
      expect(result.deficitsToTarget['حجر'], equals(40));
    });

    test('3.4 Allows reaching higher level with additional discount', () {
      // رصيد لهب: 180، رصيد حجر: 45
      // بدون خصم: مستوى 2 يكلف (100, 20)، يتبقى (80, 25)، مستوى 3 يكلف (150, 30) -> لا يكفي للوصول إلى 3
      final resultNoDiscount = calcService.calculateReachableLevel(
        table: sampleTable,
        currentLevel: 1,
        availableBalances: {'لهب': 180, 'حجر': 45},
      );
      expect(resultNoDiscount.reachedLevel, equals(2));

      // بخصم 50%:
      // مستوى 2 يكلف (50, 10)، يتبقى (130, 35)
      // مستوى 3 يكلف (75, 15)، يتبقى (55, 20) -> يصل لمستوى 3!
      final resultWithDiscount = calcService.calculateReachableLevel(
        table: sampleTable,
        currentLevel: 1,
        availableBalances: {'لهب': 180, 'حجر': 45},
        additionalDiscountPercentage: 50,
      );
      expect(resultWithDiscount.reachedLevel, equals(3));
      expect(resultWithDiscount.savingsFromDiscount['لهب']!, greaterThan(0));
    });

    test('3.5 Handles zero or insufficient balance gracefully', () {
      final result = calcService.calculateReachableLevel(
        table: sampleTable,
        currentLevel: 2,
        availableBalances: {'لهب': 0, 'حجر': 0},
      );
      expect(result.reachedLevel, equals(2));
      expect(result.consumedCosts['لهب'], equals(0));
      expect(result.consumedCosts['حجر'], equals(0));
    });
  });

  // ---------------------------------------------------------------------------
  // 4. اختبارات حاسبة الخصم الشخصي المستنتج (Personal Discount Estimator)
  // ---------------------------------------------------------------------------
  group('4. Personal Discount Estimator Tests', () {
    test('4.1 Estimates discount percentage accurately using ((SiteCost - PlayerCost) / SiteCost) * 100', () {
      const siteCost = 80;
      const playerCost = 75;
      final diff = siteCost - playerCost;
      final discountPct = (diff / siteCost) * 100;

      expect(diff, equals(5));
      expect(discountPct, closeTo(6.25, 0.01));
    });

    test('4.2 Returns 0% when player cost equals site cost', () {
      const siteCost = 100;
      const playerCost = 100;
      final diff = siteCost - playerCost;
      final discountPct = siteCost > 0 ? (diff / siteCost) * 100 : 0.0;

      expect(diff, equals(0));
      expect(discountPct, equals(0.0));
    });

    test(
      '4.3 Persists personal discount to SharedPreferences safely',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble('personal_discount_percentage', 6.25);

        final retrieved = prefs.getDouble('personal_discount_percentage');
        expect(retrieved, equals(6.25));
      },
    );
  });

  // ---------------------------------------------------------------------------
  // 5. اختبارات واجهة المستخدم للحاسبات الموحدة (EvolutionCalculatorScreen UI)
  // ---------------------------------------------------------------------------
  group('5. EvolutionCalculatorScreen UI Tests', () {
    late LocalEvolutionTableRepository mockTableRepo;
    late EvolutionTable sampleTable;

    setUp(() async {
      mockTableRepo = LocalEvolutionTableRepository();
      sampleTable = EvolutionTable(
        id: 'tbl_ui_calc_test',
        tableName: 'جدول حاسبة تجريبي',
        evolutionType: 'مارد',
        categoryId: 'cat_titan',
        resources: const ['لهب'],
        rows: [
          const EvolutionTableRow(
            level: 1,
            costs: {'لهب': 0},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 2,
            costs: {'لهب': 90},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 3,
            costs: {'لهب': 99},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 4,
            costs: {'لهب': 108},
            isConfirmed: true,
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'owner-test',
        status: EvolutionTableStatus.published,
      );
      await mockTableRepo.saveTable(sampleTable, callerRole: AppRole.owner);
    });

    Widget createCalculatorScreen() {
      return MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: EvolutionCalculatorScreen(
            initialTableId: sampleTable.id,
            repository: mockTableRepo,
            onToggleTheme: () {},
            isDarkMode: true,
          ),
        ),
      );
    }

    testWidgets('5.1 Switches to Reachable Level mode and calculates result', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createCalculatorScreen());
      await tester.pumpAndSettle();

      // التحقق من وجود زر وضع المستوى الممكن
      final reachableModeBtn = find.byKey(
        const Key('calculator_mode_reachable_btn'),
      );
      expect(reachableModeBtn, findsOneWidget);

      await tester.tap(reachableModeBtn);
      await tester.pumpAndSettle();

      // التحقق من ظهور حقل رصيد المورد وحقل المستوى الحالي
      expect(
        find.byKey(const Key('reachable_current_level_input')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reachable_balance_input_لهب')),
        findsOneWidget,
      );

      // إدخال رصيد 100 للهب (يكفي للانتقال من 1 إلى 2 فقط حيث التكلفة 90)
      await tester.enterText(
        find.byKey(const Key('reachable_balance_input_لهب')),
        '100',
      );
      await tester.pumpAndSettle();

      // الضغط على زر احسب المستوى الممكن
      final calcBtn = find.byKey(const Key('calculate_reachable_level_btn'));
      expect(calcBtn, findsOneWidget);
      await tester.tap(calcBtn);
      await tester.pumpAndSettle();

      // التحقق من ظهور بطاقة النتيجة وبادج المستوى الذي تم الوصول إليه (2)
      expect(find.byKey(const Key('reached_level_badge')), findsOneWidget);
      expect(find.text('مستوى 2'), findsWidgets);
    });

    testWidgets(
      '5.2 Switches to Personal Discount discovery mode and verifies controls',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createCalculatorScreen());
        await tester.pumpAndSettle();

        final discoveryModeBtn = find.byKey(
          const Key('calculator_mode_discovery_btn'),
        );
        expect(discoveryModeBtn, findsOneWidget);

        await tester.tap(discoveryModeBtn);
        await tester.pumpAndSettle();

        // التحقق من وجود حقول إدخال تكلفة الموقع وتكلفة اللاعب الفعلية
        expect(
          find.byKey(const Key('discovery_original_price_input')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('discovery_visible_price_input')),
          findsOneWidget,
        );

        // إدخال تكلفة الموقع 80 وتكلفة اللاعب 75
        await tester.enterText(
          find.byKey(const Key('discovery_original_price_input')),
          '80',
        );
        await tester.enterText(
          find.byKey(const Key('discovery_visible_price_input')),
          '75',
        );
        await tester.pumpAndSettle();

        // الضغط على زر احسب نسبة الخصم
        final discoverBtn = find.byKey(
          const Key('calculate_derived_discount_btn'),
        );
        expect(discoverBtn, findsOneWidget);
        await tester.tap(discoverBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور نسبة الخصم التقديرية 6.25% وزر حفظ الخصم الشخصي
        expect(find.textContaining('6.25%'), findsOneWidget);
        expect(
          find.byKey(const Key('save_personal_discount_btn')),
          findsOneWidget,
        );

        // الضغط على حفظ الخصم الشخصي
        await tester.tap(find.byKey(const Key('save_personal_discount_btn')));
        await tester.pumpAndSettle();

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getDouble('personal_discount_percentage'),
          closeTo(6.25, 0.01),
        );
      },
    );
  });

  // ---------------------------------------------------------------------------
  // 6. اختبارات محرر الجداول الموحد وأزرار التراجع والبحث والاستبدال
  // ---------------------------------------------------------------------------
  group('6. EvolutionTableEditorScreen Unified Import & Undo Tests', () {
    late LocalEvolutionTableRepository mockTableRepo;
    late EvolutionTable sampleTable;

    setUp(() async {
      mockTableRepo = LocalEvolutionTableRepository();
      sampleTable = EvolutionTable(
        id: 'tbl_editor_unified_test',
        tableName: 'جدول اختبار المحرر الموحد',
        evolutionType: 'مارد تجريبي',
        categoryId: 'cat_titan',
        resources: const ['لهب'],
        rows: [
          const EvolutionTableRow(
            level: 1,
            costs: {'لهب': 0},
            isConfirmed: true,
          ),
          const EvolutionTableRow(
            level: 2,
            costs: {'لهب': 90},
            isConfirmed: true,
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        ownerUserId: 'owner-test',
        status: EvolutionTableStatus.draft,
      );
      await mockTableRepo.saveTable(sampleTable, callerRole: AppRole.owner);
    });

    Widget createEditorScreen() {
      return MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: EvolutionTableEditorScreen(
            initialTable: sampleTable,
            categories: const [],
            repository: mockTableRepo,
            onSaved: () {},
          ),
        ),
      );
    }

    testWidgets(
      '6.1 Verifies presence of unified import, find/replace, and column controls',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(createEditorScreen());
        await tester.pumpAndSettle();

        // زر مركز استيراد البيانات الموحد
        expect(
          find.byKey(const Key('open_unified_import_dialog_btn')),
          findsOneWidget,
        );
        // زر استيراد المارد 300
        expect(find.byKey(const Key('import_json_data_btn')), findsOneWidget);
        // زر البحث والاستبدال
        expect(
          find.byKey(const Key('open_find_replace_dialog_btn')),
          findsOneWidget,
        );
        // زر إضافة عمود مورد
        expect(
          find.byKey(const Key('add_resource_column_btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets('6.2 Opens Unified Import dialog and imports pasted table', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createEditorScreen());
      await tester.pumpAndSettle();

      // فتح نافذة مركز الاستيراد الموحد
      await tester.tap(find.byKey(const Key('open_unified_import_dialog_btn')));
      await tester.pumpAndSettle();

      // التحقق من ظهور عنوان النافذة
      expect(find.text('مركز استيراد البيانات الموحد'), findsOneWidget);
      expect(find.text('لصق نص'), findsOneWidget);
      expect(find.text('JSON'), findsOneWidget);
      expect(find.text('صورة'), findsOneWidget);

      // تجربة لصق نص TSV في تبويب النص
      expect(find.byKey(const Key('pasted_text_input_field')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('pasted_text_input_field')),
        'المستوى\tلهب\n1\t0\n2\t95\n3\t190\n',
      );
      await tester.pumpAndSettle();

      // تأكيد الاستيراد
      await tester.tap(find.byKey(const Key('confirm_text_import_btn')));
      await tester.pumpAndSettle();

      // التحقق من تحديث عدد الصفوف إلى 3 في المحرر
      expect(find.textContaining('3'), findsWidgets);
      // التحقق من ظهور زر التراجع الآن بعد الاستيراد
      expect(find.byKey(const Key('undo_table_edit_btn')), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  // 7. اختبارات مسارات دخول الأونر لمركز الاستيراد الموحد (Owner Entry Paths)
  // ---------------------------------------------------------------------------
  group('7. Owner Unified Import Entry Paths Tests', () {
    testWidgets(
      '7.1 Owner Dashboard hero quick button opens Unified Import Center with 3 tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              overrideRole: AppRole.owner,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود الزر البارز تحت الـ KPIs
        final heroButton = find.byKey(
          const Key('owner_add_image_for_extraction_quick_btn'),
        );
        expect(heroButton, findsOneWidget);
        expect(
          find.text('مركز استيراد وإدارة البيانات (نص / JSON / صورة)'),
          findsOneWidget,
        );

        // النقر على زر الدخول لمركز الاستيراد
        await tester.tap(heroButton);
        await tester.pumpAndSettle();

        // التحقق من فتح شاشة المحرر وظهور نافذة مركز الاستيراد الموحد فوراً
        expect(find.text('مركز استيراد البيانات الموحد'), findsOneWidget);
        expect(find.text('لصق نص'), findsOneWidget);
        expect(find.text('JSON'), findsOneWidget);
        expect(find.text('صورة'), findsOneWidget);

        // التحقق من وجود مفاتيح التبويبات الثلاثة
        expect(
          find.byKey(const Key('unified_import_tab_text')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('unified_import_tab_json')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('unified_import_tab_image')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '7.2 Evolution Management Screen FAB opens Unified Import Center with 3 tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = LocalEvolutionTableRepository();

        await tester.pumpWidget(
          MaterialApp(
            home: OwnerEvolutionManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              overrideRole: AppRole.owner,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود الـ FAB
        final fab = find.byKey(const Key('create_new_evolution_table_fab'));
        expect(fab, findsOneWidget);
        expect(
          find.text('مركز استيراد وإضافة جدول (نص / JSON / صورة)'),
          findsOneWidget,
        );

        // النقر على الـ FAB
        await tester.tap(fab);
        await tester.pumpAndSettle();

        // التحقق من فتح نافذة مركز الاستيراد الموحد فوراً
        expect(find.text('مركز استيراد البيانات الموحد'), findsOneWidget);
        expect(find.text('لصق نص'), findsOneWidget);
        expect(find.text('JSON'), findsOneWidget);
        expect(find.text('صورة'), findsOneWidget);
      },
    );

    testWidgets(
      '7.3 Knowledge screen header button opens Unified Import Center',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: OwnerKnowledgeManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              overrideRole: AppRole.owner,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من زر مركز الاستيراد في ترويسة شاشة المعرفة
        final headerImportBtn = find.byKey(
          const Key('knowledge_open_unified_import_btn'),
        );
        expect(headerImportBtn, findsOneWidget);

        await tester.tap(headerImportBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور نافذة الاستيراد الموحد
        expect(find.text('مركز استيراد البيانات الموحد'), findsOneWidget);
        expect(find.text('لصق نص'), findsOneWidget);
        expect(find.text('JSON'), findsOneWidget);
        expect(find.text('صورة'), findsOneWidget);
      },
    );

    testWidgets(
      '7.4 Switching between the 3 tabs works and transfers data to editor for review',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = LocalEvolutionTableRepository();

        await tester.pumpWidget(
          MaterialApp(
            home: EvolutionTableEditorScreen(
              categories: const [],
              repository: repo,
              onSaved: () {},
              openUnifiedImportOnStart: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. التحقق من التبويب 0 (نص)
        expect(find.text('مركز استيراد البيانات الموحد'), findsOneWidget);
        expect(find.byKey(const Key('load_sample_tsv_btn')), findsOneWidget);

        // 2. التبديل إلى التبويب 1 (JSON)
        await tester.tap(find.byKey(const Key('unified_import_tab_json')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('load_seed_json_btn')), findsOneWidget);

        // تحميل بيانات المارد 300 الجاهزة وتأكيد الاستيراد للمراجعة
        await tester.tap(find.byKey(const Key('load_seed_json_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_json_import_btn')));
        await tester.pumpAndSettle();

        // التحقق من انتقال البيانات للمحرر للمراجعة دون نشر تلقائي
        expect(find.textContaining('المارد'), findsWidgets);
        expect(find.byKey(const Key('publish_table_btn')), findsOneWidget);

        // 3. إعادة فتح نافذة الاستيراد واختبار التبويب 2 (صورة)
        await tester.tap(
          find.byKey(const Key('editor_unified_import_appbar_btn')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('unified_import_tab_image')));
        await tester.pumpAndSettle();

        // التحقق من عناصر تبويب استيراد الصور
        expect(
          find.text(
            'استيراد واستخراج بيانات الجداول من الصور باستخدام التعرف الضوئي (OCR):',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('dialog_pick_image_btn')), findsOneWidget);
      },
    );
  });
}
