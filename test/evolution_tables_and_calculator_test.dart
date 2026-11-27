import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_image_extraction_engine.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/evolution/services/seed_titan_table_data.dart';
import 'package:intiqam_flutter/evolution/widgets/reference_image_viewer_dialog.dart';
import 'package:intiqam_flutter/owner/screens/owner_evolution_management_screen.dart';
import 'package:intiqam_flutter/owner/screens/evolution_table_editor_screen.dart';
import 'package:intiqam_flutter/calculators/screens/evolution_calculator_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'owner-test-id',
        email: 'owner@intiqam.com',
        primaryRole: AppRole.owner,
        isOwner: true,
        accountStatus: AccountStatus.active,
        rawRoles: [],
      ),
    );
  });

  tearDown(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(home: child, theme: ThemeData.dark());
  }

  group(
    '1. اختبارات استخراج البيانات من الصور (Image Extraction & Structure)',
    () {
      final engine = LocalEvolutionImageExtractionEngine();

      test(
        '1.1 استخراج جدول المارد لـ 350 متعدد الأعمدة والمجموعات المتكررة',
        () async {
          final fakeBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
          final candidate = await engine.extractTableFromImage(
            imageBytes: fakeBytes,
            fileName: 'titan_discount_350.jpg',
            hintText: 'جدول المارد بالتخفيض ل 350',
          );

          expect(candidate.detectedTableName, contains('جدول المارد'));
          expect(candidate.detectedEvolutionType, contains('المارد'));
          expect(candidate.detectedResources, contains('اللهب'));
          expect(
            candidate.detectedLevelMeaning,
            LevelCostMeaning.transitionToLevel,
          );
          expect(candidate.extractedRows.isNotEmpty, isTrue);

          // التحقق من احتواء الاستخراج على كافة المستويات حتى 350
          expect(candidate.extractedRows.any((r) => r.level == 350), isTrue);

          // التحقق من رصد صفوف الإجمالي/المجاميع الفرعية كعلامات محطات (Milestones)
          final milestone10 = candidate.extractedRows.firstWhere(
            (r) => r.level == 10 && r.isMilestone,
          );
          expect(milestone10.costs['اللهب'], 180);

          // المستوى الأول يحتوي على قيمة نصية (-)
          final row1 = candidate.extractedRows.firstWhere((r) => r.level == 1);
          expect(row1.textValues.isNotEmpty, isTrue);
          expect(row1.textValues['اللهب'], '-');
        },
      );

      test('1.2 رصد القيم غير المؤكدة ووضع علامة مراجعة للمالك', () async {
        final fakeBytes = Uint8List.fromList([10, 20, 30]);
        final candidate = await engine.extractTableFromImage(
          imageBytes: fakeBytes,
          fileName: 'unclear_table.png',
          hintText: 'جدول غير واضح به تشويش',
        );

        // يجب أن تحتوي على صفوف بعلامة unconfirmed لمراجعة وتصحيح المالك
        final unconfirmedRows = candidate.extractedRows
            .where((r) => !r.isConfirmed)
            .toList();
        expect(unconfirmedRows.isNotEmpty, isTrue);
        expect(unconfirmedRows.first.isConfirmed, isFalse);
      });

      test('1.3 دعم الجداول متعددة الموارد واستخراج صفوف الإجماليات بدقة', () {
        final multiResRow = EvolutionTableRow(
          level: 5,
          costs: {'الذهب': 50000, 'اللهب': 300, 'الصلب': 1500},
          isConfirmed: true,
        );
        expect(multiResRow.costs.length, 3);
        expect(multiResRow.costs['الذهب'], 50000);
        expect(multiResRow.isMilestone, isFalse);
      });
    },
  );

  group(
    '2. اختبارات خوارزمية الحساب التراكمي (EvolutionCalculationService)',
    () {
      final titanTable = SeedTitanTableData.createTitanDiscount350Table();
      final calcService = EvolutionCalculationService();

      test('2.1 من المستوى 1 إلى المستوى 1: تكلفة الانتقال تكون صفرًا', () {
        final result = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 1,
          toLevel: 1,
        );

        expect(result.transitionsCount, 0);
        expect(result.totalCosts['اللهب'], 0);
        expect(result.breakdownRows.isEmpty, isTrue);
      });

      test('2.2 من المستوى 1 إلى المستوى 2: تكلفة الانتقال 90 لهب وفق الجدول المعتمد', () {
        final result = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 1,
          toLevel: 2,
        );

        expect(result.transitionsCount, 1);
        expect(result.totalCosts['اللهب'], 90);
        expect(result.breakdownRows.length, 1);
        expect(result.breakdownRows.first.stepLabel, '1 → 2');
      });

      test('2.3 من المستوى 1 إلى المستوى 10: استبعاد صفوف الإجمالي تمامًا وعدم مضاعفتها', () {
        // المستويات 2..10:
        // L2: 90
        // L3: 99
        // L4: 108
        // L5: 117
        // L6: 126
        // L7: 135
        // L8: 144
        // L9: 153
        // L10: 162
        // المجموع = 90 + 99 + 108 + 117 + 126 + 135 + 144 + 153 + 162 = 1134
        // ملاحظة: الصف الإجمالي 10 الذي قيمته 180 يجب ألا يُجمع إطلاقًا!
        final result = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 1,
          toLevel: 10,
        );

        expect(result.transitionsCount, 9);
        expect(result.totalCosts['اللهب'], 1134);
        // التأكد من عدم إضافة الـ 180 (صف المجموع الفرعي في الصورة)
        expect(result.totalCosts['اللهب'], isNot(1134 + 180));
      });

      test('2.4 من المستوى 10 إلى المستوى 20: حساب دقيق للنطاق الجزئي', () {
        final result = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 10,
          toLevel: 20,
        );

        expect(result.transitionsCount, 10);
        // 10 -> 20 يتضمن الانتقالات: 10->11, 11->12, ..., 19->20
        expect(result.breakdownRows.first.stepLabel, '10 → 11');
        expect(result.breakdownRows.last.stepLabel, '19 → 20');
        expect(result.totalCosts['اللهب']! > 0, isTrue);
      });

      test('2.5 تطبيق معدلات التخفيض المحسوبة بدقة ودون تكرار التخفيض', () {
        // معدل تخفيض 20%
        final rate20 = titanTable.rates.firstWhere(
          (r) => r.id == 'rate_discount_20',
        );
        final result = calcService.calculate(
          table: titanTable,
          rate: rate20,
          fromLevel: 1,
          toLevel: 2, // التكلفة الأصلية 90، بعد تخفيض 20% = 90 - 18 = 72
        );

        expect(result.totalCosts['اللهب'], 72);
        expect(result.breakdownRows.first.costs['اللهب'], 72);
      });

      test('2.6 حساب العجز والفائض بعد خصم الرصيد الحالي للمستخدم', () {
        // التكلفة المطلوبة من 1 إلى 2 هي 90 لهب
        // الحالة أ: الرصيد 50 لهب -> عجز 40
        final resultDeficit = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 1,
          toLevel: 2,
          userCurrentBalances: {'اللهب': 50},
        );

        expect(resultDeficit.deficits['اللهب'], 40);
        expect(resultDeficit.surplus['اللهب'], 0);

        // الحالة ب: الرصيد 150 لهب -> فائض 60، وعجز 0
        final resultSurplus = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 1,
          toLevel: 2,
          userCurrentBalances: {'اللهب': 150},
        );

        expect(resultSurplus.deficits['اللهب'], 0);
        expect(resultSurplus.surplus['اللهب'], 60);
      });

      test(
        '2.7 رفض النطاق غير المنطقي عندما يكون مستوى البداية أكبر من المستهدف',
        () {
          expect(
            () => calcService.calculate(
              table: titanTable,
              rate: titanTable.rates.first,
              fromLevel: 25,
              toLevel: 10,
            ),
            throwsA(isA<EvolutionCalculationException>()),
          );
        },
      );

      test('2.8 رفض الحساب والتنبيه عند وجود مستوى مفقود داخل النطاق', () {
        // إنشاء جدول فيه فجوة بحذف المستوى 5
        final gapRows = titanTable.rows.where((r) => r.level != 5).toList();
        final tableWithGap = titanTable.copyWith(rows: gapRows);

        expect(
          () => calcService.calculate(
            table: tableWithGap,
            rate: titanTable.rates.first,
            fromLevel: 1,
            toLevel: 10,
          ),
          throwsA(isA<EvolutionCalculationException>()),
        );
      });
    },
  );

  group(
    '3. اختبارات حراسة الصلاحيات والأمان (Owner Security & RBAC Guard)',
    () {
      late LocalEvolutionTableRepository repo;

      setUp(() {
        repo = LocalEvolutionTableRepository();
      });

      test(
        '3.1 المالك يستطيع إنشاء وحفظ ونشر الأقسام والجداول بنجاح',
        () async {
          final newCategory = EvolutionCategory(
            id: 'cat_hero_rank',
            name: 'مقام البطل',
            description: 'جداول ترقيات مقام البطل',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          );

          // المالك يحفظ القسم
          await repo.saveCategory(newCategory, callerRole: AppRole.owner);
          final categories = await repo.getCategories();
          expect(categories.any((c) => c.id == 'cat_hero_rank'), isTrue);

          final newTable = EvolutionTable(
            id: 'tbl_hero_1',
            categoryId: 'cat_hero_rank',
            tableName: 'مقام البطل - الترقية الأولى',
            evolutionType: 'مقام البطل',
            imageFileName: 'hero_table.jpg',
            status: EvolutionTableStatus.published,
            levelMeaning: LevelCostMeaning.transitionToLevel,
            resources: const ['الذهب', 'اللهب'],
            rates: const [
              EvolutionRate(
                id: 'r_std',
                name: 'عادي',
                rateType: EvolutionRateType.actualTable,
              ),
            ],
            rows: [
              EvolutionTableRow(
                level: 1,
                costs: {'الذهب': 0, 'اللهب': 0},
                isConfirmed: true,
              ),
              EvolutionTableRow(
                level: 2,
                costs: {'الذهب': 1000, 'اللهب': 50},
                isConfirmed: true,
              ),
            ],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
            ownerUserId: 'owner-test-id',
          );

          await repo.saveTable(newTable, callerRole: AppRole.owner);
          final published = await repo.getPublishedTables();
          expect(published.any((t) => t.id == 'tbl_hero_1'), isTrue);
        },
      );

      test('3.2 رفض أي محاولة من دور اللاعب (Player) لإنشاء أو تعديل الجداول في طبقة البيانات', () async {
        final newCategory = EvolutionCategory(
          id: 'cat_hacked',
          name: 'قسم غير مصرح',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        // دور اللاعب يستدعي حفظ القسم مباشرة
        expect(
          () async =>
              await repo.saveCategory(newCategory, callerRole: AppRole.player),
          throwsA(isA<UnauthorizedOperationException>()),
        );

        final testTable = SeedTitanTableData.createTitanDiscount350Table()
            .copyWith(id: 'tbl_hacked');

        // دور اللاعب يستدعي حفظ الجدول مباشرة
        expect(
          () async =>
              await repo.saveTable(testTable, callerRole: AppRole.player),
          throwsA(isA<UnauthorizedOperationException>()),
        );

        // دور اللاعب يستدعي حذف الجدول
        expect(
          () async => await repo.deleteTable(
            'titan_discount_350',
            callerRole: AppRole.player,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      });

      test(
        '3.3 عزل المسودات: اللاعبون يتاح لهم فقط الجداول المنشورة (published)',
        () async {
          final draftTable = SeedTitanTableData.createTitanDiscount350Table()
              .copyWith(
                id: 'tbl_draft_only',
                tableName: 'جدول مسودة قيد التدقيق',
                status: EvolutionTableStatus.draft,
              );

          await repo.saveTable(draftTable, callerRole: AppRole.owner);

          // اللاعب يطلب الجداول المنشورة
          final publishedTables = await repo.getPublishedTables();
          expect(publishedTables.any((t) => t.id == 'tbl_draft_only'), isFalse);

          // بينما المالك يستعرض جميع الجداول بما فيها المسودة
          final allTables = await repo.getAllTables();
          expect(allTables.any((t) => t.id == 'tbl_draft_only'), isTrue);
        },
      );
    },
  );

  group('4. اختبارات الواجهات الرسومية (UI & Screen Tests)', () {
    late LocalEvolutionTableRepository repo;

    setUp(() async {
      repo = LocalEvolutionTableRepository();
      // ضمان وجود الجدول الافتراضي
      await repo.getAllTables();
    });

    testWidgets(
      '4.1 شاشة حاسبة التطور (EvolutionCalculatorScreen) تعرض الجدول وتحسب التكلفة',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionCalculatorScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور العناصر الأساسية
        expect(find.text('حاسبة جداول التطوير والتكاليف'), findsOneWidget);
        expect(find.text('جدول التطوير المعتمد:'), findsOneWidget);
        expect(find.byKey(const Key('from_level_input')), findsOneWidget);
        expect(find.byKey(const Key('to_level_input')), findsOneWidget);
        expect(find.text('احسب التكلفة التراكمية'), findsOneWidget);

        // الضغط على زر الحساب (الافتراضي من 1 إلى 20)
        final calcBtn = find.byKey(const Key('calculate_evolution_cost_btn'));
        expect(calcBtn, findsOneWidget);
        await tester.ensureVisible(calcBtn);
        await tester.tap(calcBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور ملخص الحساب والتفاصيل
        expect(find.text('ملخص الترقية التراكمية'), findsOneWidget);
        expect(find.textContaining('جدول التفاصيل لكل مرحلة'), findsOneWidget);
        expect(find.text('إجمالي تكلفة التطوير المطلوبة:'), findsOneWidget);
      },
    );

    testWidgets(
      '4.2 نافذة معاينة الصورة الأصلية مع التكبير والتصغير (ReferenceImageViewerDialog)',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  ReferenceImageViewerDialog.show(
                    ctx,
                    title: 'جدول المارد لـ 350',
                    imageFileName: 'titan_discount_350.jpg',
                  );
                },
                child: const Text('فتح الصورة'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // فتح نافذة المعاينة
        await tester.tap(find.text('فتح الصورة'));
        await tester.pumpAndSettle();

        // التحقق من ظهور النافذة مع أدوات التحكم
        expect(
          find.text('الصورة المرجعية: جدول المارد لـ 350'),
          findsOneWidget,
        );
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byTooltip('إغلاق'), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);
      },
    );

    testWidgets(
      '4.3 شاشة إدارة جداول التطوير للمالك (OwnerEvolutionManagementScreen)',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            OwnerEvolutionManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور العنوان وأزرار الإدارة
        expect(find.text('إدارة جداول التطوير والتكاليف'), findsOneWidget);
        expect(find.byKey(const Key('create_category_btn')), findsOneWidget);
        expect(
          find.byKey(const Key('create_new_evolution_table_fab')),
          findsOneWidget,
        );

        // التحقق من ظهور جدول المارد لـ 350 كجدول معتمد
        expect(find.text('جدول المارد بالتخفيض لـ 350'), findsOneWidget);
        expect(find.text('تطوير المارد'), findsWidgets);
      },
    );

    testWidgets(
      '4.4 محرر جداول التطوير للمالك (EvolutionTableEditorScreen) يعرض المستويات والتعديلات',
      (tester) async {
        final initialTable = SeedTitanTableData.createTitanDiscount350Table();
        final categories = [SeedTitanTableData.titanCategory];

        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionTableEditorScreen(
              initialTable: initialTable,
              categories: categories,
              repository: repo,
              onSaved: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من عنوان المحرر وخيارات معنى المستوى
        expect(find.textContaining('مراجعة وتعديل الجدول'), findsOneWidget);
        expect(
          find.byKey(const Key('meaning_transition_radio')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('meaning_itself_radio')), findsOneWidget);
        expect(find.byKey(const Key('save_draft_table_btn')), findsOneWidget);
        expect(find.byKey(const Key('publish_table_btn')), findsOneWidget);
      },
    );
  });

  group('5. اختبارات متطلبات تعديل ميزة جداول التطوير وحاسبة الترقية (Strict Requirements Suite)', () {
    late LocalEvolutionTableRepository repo;
    final calcService = EvolutionCalculationService();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = LocalEvolutionTableRepository();
      await repo.getAllTables(callerRole: AppRole.owner);
    });

    test('5.1 يستطيع الـ Owner رفع صورتين وتسميتهما باسمين مختلفين وحفظهما باستقلالية', () async {
      final now = DateTime.now().toUtc();
      final table1 = EvolutionTable(
        id: 'table_owner_upload_1',
        categoryId: SeedTitanTableData.categoryId,
        tableName: 'جدول المارد بالتخفيض 350',
        evolutionType: 'تطوير المارد',
        imageFileName: 'titan_discount_owner_upload.jpg',
        status: EvolutionTableStatus.approved,
        resources: const ['اللهب'],
        rows: const [
          EvolutionTableRow(
            level: 1,
            costs: {'اللهب': 0},
            textValues: {'اللهب': '-'},
            isConfirmed: true,
          ),
          EvolutionTableRow(level: 2, costs: {'اللهب': 90}, isConfirmed: true),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-id',
      );

      final table2 = EvolutionTable(
        id: 'table_owner_upload_2',
        categoryId: SeedTitanTableData.categoryId,
        tableName: 'جدول المارد بدون تخفيض',
        evolutionType: 'تطوير المارد',
        imageFileName: 'titan_no_discount_owner_upload.jpg',
        status: EvolutionTableStatus.approved,
        resources: const ['اللهب'],
        rows: const [
          EvolutionTableRow(
            level: 1,
            costs: {'اللهب': 0},
            textValues: {'اللهب': '-'},
            isConfirmed: true,
          ),
          EvolutionTableRow(level: 2, costs: {'اللهب': 113}, isConfirmed: true),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-id',
      );

      await repo.saveTable(table1, callerRole: AppRole.owner);
      await repo.saveTable(table2, callerRole: AppRole.owner);

      final fetched1 = await repo.getTableById('table_owner_upload_1');
      final fetched2 = await repo.getTableById('table_owner_upload_2');

      expect(fetched1, isNotNull);
      expect(fetched2, isNotNull);
      expect(fetched1!.tableName, 'جدول المارد بالتخفيض 350');
      expect(fetched2!.tableName, 'جدول المارد بدون تخفيض');
      expect(fetched1.imageFileName, 'titan_discount_owner_upload.jpg');
      expect(fetched2.imageFileName, 'titan_no_discount_owner_upload.jpg');
    });

    test('5.2 يظهر كل جدول عند البحث باسمه وتصفية النتائج بدقة', () async {
      final resultsDiscount = await repo.getPublishedTables(
        query: 'جدول المارد بالتخفيض',
      );
      expect(resultsDiscount.isNotEmpty, isTrue);
      expect(
        resultsDiscount.every((t) => t.tableName.contains('بالتخفيض')),
        isTrue,
      );
      expect(
        resultsDiscount.any((t) => t.tableName == 'جدول المارد بدون تخفيض'),
        isFalse,
      );

      final resultsNoDiscount = await repo.getPublishedTables(
        query: 'جدول المارد بدون تخفيض',
      );
      expect(resultsNoDiscount.isNotEmpty, isTrue);
      expect(
        resultsNoDiscount.every((t) => t.tableName.contains('بدون تخفيض')),
        isTrue,
      );

      final resultsCastle = await repo.getPublishedTables(
        query: 'جدول تطوير القلعة',
      );
      expect(resultsCastle.isNotEmpty, isTrue);
      expect(resultsCastle.first.tableName, 'جدول تطوير القلعة');

      final resultsHero = await repo.getPublishedTables(
        query: 'جدول مقام البطل',
      );
      expect(resultsHero.isNotEmpty, isTrue);
      expect(resultsHero.first.tableName, 'جدول مقام البطل');
    });

    test(
      '5.3 يؤدي اختيار جدول إلى تحميل بياناته وحدها دون خلط بين الجداول',
      () async {
        final castleTable = await repo.getTableById('table_castle_upgrade');
        final titanDiscountTable = await repo.getTableById(
          SeedTitanTableData.tableId,
        );

        expect(castleTable, isNotNull);
        expect(titanDiscountTable, isNotNull);

        // موارد القلعة هي الخشب والحديد والذهب، بينما المارد اللهب فقط
        expect(
          castleTable!.resources,
          containsAll(['الخشب', 'الحديد', 'الذهب']),
        );
        expect(castleTable.resources.contains('اللهب'), isFalse);

        expect(titanDiscountTable!.resources, ['اللهب']);
        expect(titanDiscountTable.resources.contains('الخشب'), isFalse);

        // مستويات القلعة محددة، ومستويات المارد حتى 350
        expect(castleTable.maxLevel, 35);
        expect(titanDiscountTable.maxLevel, 350);
      },
    );

    test('5.4 تظهر المستويات المتاحة فعليًا فقط في الجدول المختار', () {
      final castleTable = SeedTitanTableData.createCastleUpgradeTable();
      final titanTable = SeedTitanTableData.createTitanDiscount350Table();

      // مستويات القلعة المدعومة فعلياً
      expect(castleTable.availableLevels, [1, 5, 10, 15, 20, 25, 30, 35]);
      expect(castleTable.isLevelAvailable(7), isFalse);
      expect(castleTable.isLevelAvailable(12), isFalse);

      // مستويات المارد
      expect(titanTable.availableLevels.length, 350);
      expect(titanTable.isLevelAvailable(1), isTrue);
      expect(titanTable.isLevelAvailable(350), isTrue);
      expect(titanTable.isLevelAvailable(351), isFalse);
    });

    test(
      '5.5 يُرفض اختيار مستوى غير مدعوم في بيانات الجدول ولا يتم تخمين تكلفته',
      () {
        final castleTable = SeedTitanTableData.createCastleUpgradeTable();

        // مستوى البداية 3 غير موجود في جدول القلعة
        expect(
          () => calcService.calculate(
            table: castleTable,
            rate: castleTable.rates.first,
            fromLevel: 3,
            toLevel: 10,
          ),
          throwsA(isA<EvolutionCalculationException>()),
        );

        // المستوى المستهدف 7 غير موجود في جدول القلعة
        expect(
          () => calcService.calculate(
            table: castleTable,
            rate: castleTable.rates.first,
            fromLevel: 1,
            toLevel: 7,
          ),
          throwsA(isA<EvolutionCalculationException>()),
        );
      },
    );

    test('5.6 يُرفض الحساب عند وجود بيانات ناقصة أو فجوات داخل النطاق', () {
      final titanTable = SeedTitanTableData.createTitanDiscount350Table();
      // حذف المستوى 155 من النطاق بين 150 و 160
      final gapRows = titanTable.rows.where((r) => r.level != 155).toList();
      final gapTable = titanTable.copyWith(rows: gapRows);

      expect(
        () => calcService.calculate(
          table: gapTable,
          rate: gapTable.rates.first,
          fromLevel: 150,
          toLevel: 160,
        ),
        throwsA(isA<EvolutionCalculationException>()),
      );
    });

    test('5.7 يحسب الانتقال من 1 إلى 10 حتى الوصول إلى المستوى 10 وفق تعريف الجدول', () {
      final titanTable = SeedTitanTableData.createTitanDiscount350Table();
      final result = calcService.calculate(
        table: titanTable,
        rate: titanTable.rates.first,
        fromLevel: 1,
        toLevel: 10,
      );

      // يشمل الانتقالات: 1->2, 2->3 ... 9->10 (عددها 9 انتقالات)
      expect(result.transitionsCount, 9);
      expect(result.breakdownRows.first.stepLabel, '1 → 2');
      expect(result.breakdownRows.last.stepLabel, '9 → 10');
      // لا يشمل 10 -> 11
      expect(
        result.breakdownRows.any((r) => r.stepLabel == '10 → 11'),
        isFalse,
      );
      expect(result.totalCosts['اللهب'], 1134);
    });

    test(
      '5.8 يحسب الانتقال من 150 إلى 160 بصورة صحيحة وفق البيانات المعتمدة',
      () {
        final titanTable = SeedTitanTableData.createTitanDiscount350Table();
        final result = calcService.calculate(
          table: titanTable,
          rate: titanTable.rates.first,
          fromLevel: 150,
          toLevel: 160,
        );

        // المستويات من 151 إلى 160:
        // 151: 306, 152: 340, 153: 374, 154: 408, 155: 442,
        // 156: 476, 157: 510, 158: 544, 159: 578, 160: 612
        // المجموع = 4590 لهب
        expect(result.transitionsCount, 10);
        expect(result.breakdownRows.first.stepLabel, '150 → 151');
        expect(result.breakdownRows.first.costs['اللهب'], 306);
        expect(result.breakdownRows.last.stepLabel, '159 → 160');
        expect(result.breakdownRows.last.costs['اللهب'], 612);
        expect(result.totalCosts['اللهب'], 4590);
      },
    );

    test('5.9 لا يتم جمع صفوف الإجمالي أو المجاميع الفرعية مرتين', () {
      final titanTable = SeedTitanTableData.createTitanDiscount350Table();
      final result = calcService.calculate(
        table: titanTable,
        rate: titanTable.rates.first,
        fromLevel: 150,
        toLevel: 160,
      );

      // صف محطة المستوى 160 قيمته 4250 في الصورة الأصلية، ويجب ألا يُضاف للناتج
      expect(result.totalCosts['اللهب'], 4590);
      expect(result.totalCosts['اللهب'], isNot(4590 + 4250));
    });

    test('5.10 لا تختلط تكاليف جدول بالتخفيض مع تكاليف جدول بدون تخفيض', () {
      final discountTable = SeedTitanTableData.createTitanDiscount350Table();
      final noDiscountTable = SeedTitanTableData.createTitanNoDiscountTable();

      final resDiscount = calcService.calculate(
        table: discountTable,
        rate: discountTable.rates.first,
        fromLevel: 1,
        toLevel: 2,
      );

      final resNoDiscount = calcService.calculate(
        table: noDiscountTable,
        rate: noDiscountTable.rates.first,
        fromLevel: 1,
        toLevel: 2,
      );

      // تكلفة 1->2 في جدول التخفيض = 90 لهب
      expect(resDiscount.totalCosts['اللهب'], 90);
      // تكلفة 1->2 في جدول بدون تخفيض = 113 لهب
      expect(resNoDiscount.totalCosts['اللهب'], 113);
      expect(
        resDiscount.totalCosts['اللهب'],
        isNot(resNoDiscount.totalCosts['اللهب']),
      );
    });

    test(
      '5.11 لا يُسمح للاعب بتعديل الجداول وتُحرس الصلاحيات في طبقة البيانات',
      () async {
        final table = SeedTitanTableData.createTitanDiscount350Table();

        expect(
          () async => await repo.saveTable(table, callerRole: AppRole.player),
          throwsA(isA<UnauthorizedOperationException>()),
        );

        expect(
          () async => await repo.updateTableStatus(
            table.id,
            EvolutionTableStatus.hidden,
            callerRole: AppRole.player,
          ),
          throwsA(isA<UnauthorizedOperationException>()),
        );
      },
    );

    testWidgets(
      '5.12 تظل الصورة الأصلية قابلة للعرض بعد اعتماد الجدول وفي الحاسبة والنتائج',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionCalculatorScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // زر فتح الصورة الأصلية موجود في بطاقة الجدول
        final viewImageBtn = find.byKey(const Key('calculator_view_image_btn'));
        expect(viewImageBtn, findsOneWidget);

        await tester.ensureVisible(viewImageBtn);
        await tester.tap(viewImageBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور نافذة المعاينة مع الصورة
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byTooltip('إغلاق'), findsOneWidget);
        await tester.tap(find.byTooltip('إغلاق'));
        await tester.pumpAndSettle();

        // تنفيذ الحساب
        final calcBtn = find.byKey(const Key('calculate_evolution_cost_btn'));
        await tester.ensureVisible(calcBtn);
        await tester.tap(calcBtn);
        await tester.pumpAndSettle();

        // زر الصورة المرجعية متاح داخل نتائج الحساب
        expect(find.text('الصورة المرجعية'), findsOneWidget);
      },
    );
  });
}
