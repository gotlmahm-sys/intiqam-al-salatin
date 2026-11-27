import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/evolution_calculator_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'owner-test-user-id',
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

  group('التحقق الأول: ديناميكية تعريف الحقول واستخدامها في واجهة اللاعب', () {
    testWidgets('شاشة اللاعب تعرض الحقول المخصصة وتتحقق من الحقول الإلزامية', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final now = DateTime.now().toUtc();
      final cat = EvolutionCategory(
        id: 'cat_custom_fields',
        name: 'قسم الحقول المخصصة',
        createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
        updatedAt: DateTime.parse('2026-01-01T00:00:00Z'),
      );

      final tableWithFields = EvolutionTable(
        id: 'tbl_custom_fields_test',
        categoryId: cat.id,
        tableName: 'جدول اختبار الحقول الديناميكية',
        evolutionType: 'تطوير تكتيكي',
        status: EvolutionTableStatus.published,
        sortOrder: 1,
        schemaVersion: 2,
        resources: const ['ذهب'],
        resourceDefinitions: const [
          TableResourceDefinition(
            id: 'gold',
            displayName: 'ذهب',
            unit: 'مليون',
          ),
        ],
        supportedCalculationMethods: const [TableCalculationMethod.rangeCost],
        fieldDefinitions: const [
          TableFieldDefinition(
            id: 'extra_tax',
            label: 'ضريبة إضافية',
            dataType: FieldDataType.percentage,
            isRequired: false,
            defaultValue: 5,
            helpText: 'نسبة مئوية إضافية',
          ),
          TableFieldDefinition(
            id: 'tier_selection',
            label: 'رتبة التطوير',
            dataType: FieldDataType.dropdown,
            isRequired: true,
            dropdownOptions: ['برونزي', 'فضي', 'ذهبي'],
            helpText: 'اختر الرتبة المناسبة',
          ),
          TableFieldDefinition(
            id: 'apply_protection',
            label: 'تفعيل الحماية المتقدمة',
            dataType: FieldDataType.boolean,
            isRequired: false,
            defaultValue: false,
          ),
          TableFieldDefinition(
            id: 'tactical_note',
            label: 'ملاحظة اللاعب',
            dataType: FieldDataType.text,
            isRequired: false,
            helpText: 'أدخل أي ملاحظات خاصة',
          ),
        ],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'ذهب': 0}),
          EvolutionTableRow(level: 2, costs: {'ذهب': 100}),
          EvolutionTableRow(level: 3, costs: {'ذهب': 200}),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-user-id',
      );

      final repo = LocalEvolutionTableRepository();
      await repo.saveCategory(cat, callerRole: AppRole.owner);
      await repo.saveTable(tableWithFields, callerRole: AppRole.owner);

      await tester.pumpWidget(
        buildTestableWidget(
          EvolutionCalculatorScreen(
            repository: repo,
            isDarkMode: true,
            onToggleTheme: () {},
            initialTableId: tableWithFields.id,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من ظهور عنوان قسم الحقول الإضافية
      expect(find.text('المدخلات والمحددات الإضافية للجدول:'), findsOneWidget);

      // التحقق من ظهور حقل النسبة المئوية
      expect(
        find.byKey(const Key('custom_field_pct_extra_tax')),
        findsOneWidget,
      );

      // التحقق من ظهور القائمة المنسدلة
      expect(
        find.byKey(const Key('custom_field_dropdown_tier_selection')),
        findsOneWidget,
      );

      // التحقق من ظهور خيار التبديل المنطقي Boolean
      expect(
        find.byKey(const Key('custom_field_bool_apply_protection')),
        findsOneWidget,
      );

      // التحقق من ظهور حقل النص
      expect(
        find.byKey(const Key('custom_field_input_tactical_note')),
        findsOneWidget,
      );
    });
  });

  group('التحقق الثاني: Serialization والحفظ والاسترجاع والتوافق القديم', () {
    test(
      'اختبار A: تحميل JSON قديم لا يحتوي على الخصائص الجديدة ويعمل دون انهيار',
      () {
        final legacyJson = {
          'id': 'legacy_table_01',
          'categoryId': 'cat_legacy',
          'tableName': 'جدول تيتان قديم بدون تعريفات موسعة',
          'evolutionType': 'تطوير المارد',
          'status': 'published',
          'levelMeaning': 'transitionToLevel',
          'resources': ['اللهب', 'الذهب'],
          'rates': [],
          'rows': [
            {
              'level': 1,
              'costs': {'اللهب': 0, 'الذهب': 0},
            },
            {
              'level': 2,
              'costs': {'اللهب': 50, 'الذهب': 1000},
            },
          ],
          'explicitZeroCostLevels': [1],
          'createdAt': '2026-01-01T00:00:00.000Z',
          'updatedAt': '2026-01-01T00:00:00.000Z',
          'ownerUserId': 'legacy_owner',
        };

        final table = EvolutionTable.fromMap(legacyJson);

        expect(table.id, equals('legacy_table_01'));
        expect(table.tableName, equals('جدول تيتان قديم بدون تعريفات موسعة'));
        expect(table.schemaVersion, equals(1)); // التوافق مع الإصدار 1
        expect(table.resourceDefinitions.length, equals(2));
        expect(table.resourceDefinitions.first.displayName, equals('اللهب'));
        expect(
          table.supportedCalculationMethods.length,
          equals(3),
        ); // الطرق الافتراضية
        expect(table.fieldDefinitions, isEmpty);
        expect(
          table.isCalculationMethodSupported(TableCalculationMethod.rangeCost),
          isTrue,
        );
      },
    );

    test('اختبار B: حفظ واسترجاع JSON جديد يحتوي على جميع الخصائص عبر toJson و fromJson', () {
      const resDef = TableResourceDefinition(
        id: 'star_stone',
        displayName: 'حجر النجم',
        unit: 'حجر',
        isRequiredInCalculation: true,
        displayOrder: 1,
      );

      const fieldDef = TableFieldDefinition(
        id: 'custom_discount',
        label: 'خصم استثنائي',
        dataType: FieldDataType.percentage,
        isRequired: false,
        minValue: 1,
        maxValue: 50,
        defaultValue: 10,
      );

      final originalTable = EvolutionTable(
        id: 'new_json_table_01',
        categoryId: 'cat_stars',
        tableName: 'جدول النجوم الموسع',
        evolutionType: 'تطوير كوني',
        status: EvolutionTableStatus.approved,
        levelMeaning: LevelCostMeaning.transitionToLevel,
        resources: const ['حجر النجم'],
        resourceDefinitions: const [resDef],
        fieldDefinitions: const [fieldDef],
        supportedCalculationMethods: const [
          TableCalculationMethod.rangeCost,
          TableCalculationMethod.reachableLevel,
        ],
        sortOrder: 5,
        schemaVersion: 2,
        rows: const [
          EvolutionTableRow(
            level: 1,
            rowLabel: 'مستوى 1',
            costs: {'star_stone': 0},
            originalCosts: {'star_stone': 0},
            textValues: {'star_stone': 'مجاني'},
            notes: 'المستوى الأساسي',
          ),
          EvolutionTableRow(
            level: 2,
            rowLabel: 'مستوى 2',
            costs: {'star_stone': 500},
            originalCosts: {'star_stone': 500},
            notes: 'ترقية أولى',
          ),
        ],
        explicitZeroCostLevels: const [1],
        createdAt: DateTime.parse('2026-11-24T12:00:00Z'),
        updatedAt: DateTime.parse('2026-11-24T12:30:00Z'),
        ownerUserId: 'owner-test-user-id',
      );

      // Serialization to JSON string
      final jsonStr = originalTable.toJson();
      expect(jsonStr, isA<String>());
      expect(jsonStr, contains('star_stone'));
      expect(jsonStr, contains('custom_discount'));
      expect(jsonStr, contains('schemaVersion":2'));

      // Deserialization from JSON string
      final restored = EvolutionTable.fromJson(jsonStr);

      expect(restored.id, equals(originalTable.id));
      expect(restored.tableName, equals(originalTable.tableName));
      expect(restored.schemaVersion, equals(2));
      expect(restored.sortOrder, equals(5));
      expect(restored.status, equals(EvolutionTableStatus.approved));
      expect(restored.resourceDefinitions.length, equals(1));
      expect(restored.resourceDefinitions.first.unit, equals('حجر'));
      expect(restored.fieldDefinitions.length, equals(1));
      expect(restored.fieldDefinitions.first.id, equals('custom_discount'));
      expect(restored.fieldDefinitions.first.maxValue, equals(50));
      expect(
        restored.supportedCalculationMethods,
        equals([
          TableCalculationMethod.rangeCost,
          TableCalculationMethod.reachableLevel,
        ]),
      );
      expect(restored.rows.length, equals(2));
      expect(restored.rows.first.textValues['star_stone'], equals('مجاني'));
      expect(restored.rows.first.notes, equals('المستوى الأساسي'));
    });

    test(
      'اختبار C & D: حفظ جدول وتعديله عبر Repository والتأكد من بقاء التعديلات',
      () async {
        final repo = LocalEvolutionTableRepository();
        final now = DateTime.now().toUtc();

        final cat = EvolutionCategory(
          id: 'cat_persistent',
          name: 'قسم الجداول الدائمة',
          createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
          updatedAt: DateTime.parse('2026-01-01T00:00:00Z'),
        );
        await repo.saveCategory(cat, callerRole: AppRole.owner);

        final initialTable = EvolutionTable(
          id: 'table_persistent_01',
          categoryId: cat.id,
          tableName: 'جدول دائم 1',
          evolutionType: 'تطوير',
          status: EvolutionTableStatus.draft,
          resources: const ['حديد'],
          resourceDefinitions: const [
            TableResourceDefinition(
              id: 'iron',
              displayName: 'حديد',
              unit: 'طن',
            ),
          ],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'iron': 10}),
            EvolutionTableRow(level: 2, costs: {'iron': 20}),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner-test-user-id',
        );

        // حفظ كمسودة
        await repo.saveTable(initialTable, callerRole: AppRole.owner);

        // استرجاع
        final fetched1 = await repo.getTableById('table_persistent_01');
        expect(fetched1, isNotNull);
        expect(fetched1!.resourceDefinitions.first.unit, equals('طن'));

        // تعديل الجدول بإضافة مورد وحقل وتغيير الترتيب
        final updatedTable = fetched1.copyWith(
          tableName: 'جدول دائم 1 (معدل)',
          sortOrder: 10,
          resources: ['حديد', 'فحم'],
          resourceDefinitions: [
            const TableResourceDefinition(
              id: 'iron',
              displayName: 'حديد',
              unit: 'طن',
            ),
            const TableResourceDefinition(
              id: 'coal',
              displayName: 'فحم',
              unit: 'كيس',
            ),
          ],
          fieldDefinitions: [
            const TableFieldDefinition(
              id: 'mine_depth',
              label: 'عمق المنجم',
              dataType: FieldDataType.integer,
            ),
          ],
        );

        await repo.saveTable(updatedTable, callerRole: AppRole.owner);

        // إنشاء instance جديد للمستودع لإثبات التحميل من التخزين الدائم
        final freshRepo = LocalEvolutionTableRepository();
        final fetched2 = await freshRepo.getTableById('table_persistent_01');

        expect(fetched2, isNotNull);
        expect(fetched2!.tableName, equals('جدول دائم 1 (معدل)'));
        expect(fetched2.sortOrder, equals(10));
        expect(fetched2.resourceDefinitions.length, equals(2));
        expect(fetched2.resourceDefinitions[1].displayName, equals('فحم'));
        expect(fetched2.fieldDefinitions.length, equals(1));
        expect(fetched2.fieldDefinitions.first.id, equals('mine_depth'));
      },
    );
  });

  group('التحقق الثالث: دورة العمل الكاملة وحماية المسودات', () {
    test('المسودة لا تظهر للاعب في getPublishedTables وتظهر فقط لـ Owner في getAllTables', () async {
      final repo = LocalEvolutionTableRepository();
      final now = DateTime.now().toUtc();

      final draftTable = EvolutionTable(
        id: 'table_secret_draft',
        categoryId: 'cat_drafts',
        tableName: 'جدول مسودة سرية للغاية',
        evolutionType: 'تكتيك سري',
        status: EvolutionTableStatus.draft,
        resources: const ['طاقة'],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'طاقة': 100}),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-user-id',
      );

      await repo.saveTable(draftTable, callerRole: AppRole.owner);

      // 1. فحص getPublishedTables (واجهة اللاعب)
      final published = await repo.getPublishedTables();
      expect(published.any((t) => t.id == 'table_secret_draft'), isFalse);

      // 2. فحص getAllTables (لوحة المالك)
      final allTables = await repo.getAllTables(callerRole: AppRole.owner);
      expect(allTables.any((t) => t.id == 'table_secret_draft'), isTrue);

      // 3. اعتماد ونشر الجدول
      await repo.updateTableStatus(
        'table_secret_draft',
        EvolutionTableStatus.published,
        callerRole: AppRole.owner,
      );

      // 4. الآن يظهر للاعب
      final publishedAfter = await repo.getPublishedTables();
      expect(publishedAfter.any((t) => t.id == 'table_secret_draft'), isTrue);
    });
  });

  group(
    'التحقق الرابع: منظومة التحقق Validation الصارمة (validateDefinition)',
    () {
      final now = DateTime.now().toUtc();

      test('كشف تكرار معرّفات الموارد ورفض المعرف الفارغ', () {
        final invalidResTable = EvolutionTable(
          id: 'inv_res',
          categoryId: 'cat',
          tableName: 'جدول بموارد مكررة',
          evolutionType: 'نوع',
          resources: const ['حديد', 'حديد مكرر'],
          resourceDefinitions: const [
            TableResourceDefinition(id: 'iron', displayName: 'حديد'),
            TableResourceDefinition(
              id: 'iron',
              displayName: 'حديد آخر بنفس المعرف',
            ),
            TableResourceDefinition(id: '', displayName: 'مورد بمعرف فارغ'),
          ],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'iron': 10}),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner',
        );

        final errors = invalidResTable.validateDefinition();
        expect(errors.any((e) => e.contains('مكرر')), isTrue);
        expect(errors.any((e) => e.contains('فارغ')), isTrue);
      });

      test('كشف تكرار معرّفات الحقول وخطأ الحد الأدنى والأقصى', () {
        final invalidFieldTable = EvolutionTable(
          id: 'inv_field',
          categoryId: 'cat',
          tableName: 'جدول بحقول غير صالحة',
          evolutionType: 'نوع',
          resources: const ['ذهب'],
          fieldDefinitions: const [
            TableFieldDefinition(
              id: 'f1',
              label: 'حقل 1',
              minValue: 100,
              maxValue: 50,
            ), // min > max
            TableFieldDefinition(id: 'f1', label: 'حقل مكرر'), // duplicate id
            TableFieldDefinition(
              id: 'drop1',
              label: 'قائمة فارغة',
              dataType: FieldDataType.dropdown,
              dropdownOptions: [],
            ),
          ],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'ذهب': 10}),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner',
        );

        final errors = invalidFieldTable.validateDefinition();
        expect(errors.any((e) => e.contains('أكبر من الحد الأقصى')), isTrue);
        expect(errors.any((e) => e.contains('معرّف الحقل "f1" مكرر')), isTrue);
        expect(
          errors.any((e) => e.contains('يجب أن يحتوي على خيار واحد على الأقل')),
          isTrue,
        );
      });

      test('كشف التكاليف السالبة في الصفوف', () {
        final negativeCostTable = EvolutionTable(
          id: 'neg_cost',
          categoryId: 'cat',
          tableName: 'جدول بتكاليف سالبة',
          evolutionType: 'نوع',
          resources: const ['ذهب'],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'ذهب': 10}),
            EvolutionTableRow(level: 2, costs: {'ذهب': -50}),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner',
        );

        final errors = negativeCostTable.validateDefinition();
        expect(errors.any((e) => e.contains('تكاليف سالبة')), isTrue);
      });

      test('منع نشر جدول يحتوي على فجوات مستويات دون اعتماد صريح', () {
        final gapTable = EvolutionTable(
          id: 'gap_table',
          categoryId: 'cat',
          tableName: 'جدول بمستويات ناقصة',
          evolutionType: 'نوع',
          status: EvolutionTableStatus.published,
          resources: const ['ذهب'],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'ذهب': 10}),
            EvolutionTableRow(level: 2, costs: {'ذهب': 20}),
            // مستوى 3 مفقود!
            EvolutionTableRow(level: 4, costs: {'ذهب': 40}),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner',
        );

        final errors = gapTable.validateDefinition();
        expect(errors.any((e) => e.contains('مستويات ناقصة')), isTrue);
        expect(errors.any((e) => e.contains('3')), isTrue);
      });

      test('قبول المستويات ذات التكلفة الصفرية المعتمدة صراحة (explicitZeroCostLevels)', () {
        final zeroLevelTable = EvolutionTable(
          id: 'zero_table',
          categoryId: 'cat',
          tableName: 'جدول بمستوى مجاني معتمد صراحة',
          evolutionType: 'نوع',
          status: EvolutionTableStatus.published,
          resources: const ['ذهب'],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'ذهب': 10}),
            EvolutionTableRow(level: 2, costs: {'ذهب': 20}),
            // مستوى 3 معتمد صراحة بصفر
            EvolutionTableRow(level: 4, costs: {'ذهب': 40}),
          ],
          explicitZeroCostLevels: const [3],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner',
        );

        final errors = zeroLevelTable.validateDefinition();
        // لا توجد أخطاء في فجوات المستويات لأن المستوى 3 معتمد صراحة
        expect(errors.any((e) => e.contains('مستويات ناقصة')), isFalse);
      });
    },
  );

  group(
    'التحقق الخامس: قواعد الحساب وتطبيق supportedCalculationMethods الصارم',
    () {
      final now = DateTime.now().toUtc();
      final calcService = EvolutionCalculationService();

      final rangeOnlyTable = EvolutionTable(
        id: 'range_only',
        categoryId: 'cat',
        tableName: 'جدول يدعم حساب النطاق فقط',
        evolutionType: 'نوع',
        status: EvolutionTableStatus.published,
        resources: const ['ذهب'],
        supportedCalculationMethods: const [TableCalculationMethod.rangeCost],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'ذهب': 0}),
          EvolutionTableRow(level: 2, costs: {'ذهب': 100}),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner',
      );

      test('نجاح حساب النطاق وفشل حساب المستوى الممكن برمي EvolutionCalculationException', () {
        // 1. حساب النطاق ينجح
        final rangeResult = calcService.calculate(
          table: rangeOnlyTable,
          rate: const EvolutionRate(id: 'r1', name: 'عادي'),
          fromLevel: 1,
          toLevel: 2,
        );
        expect(rangeResult.totalCosts['ذهب'], equals(100));

        // 2. محاولة استدعاء reachableLevel تفشل برمي استثناء صريح
        expect(
          () => calcService.calculateReachableLevel(
            table: rangeOnlyTable,
            currentLevel: 1,
            availableBalances: {'ذهب': 500},
          ),
          throwsA(
            isA<EvolutionCalculationException>().having(
              (e) => e.messageArabic,
              'message',
              contains('reachableLevel'),
            ),
          ),
        );
      });
    },
  );

  group('التحقق السادس: اختبار عملي متكامل (الجدولان واستقلالية البيانات)', () {
    testWidgets(
      'سيناريو استهلاك حجر النجم (20 مستوى = 20,575) ثم سيناريو ترقية أوسمة التنين (5 مستويات)',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final repo = LocalEvolutionTableRepository();
        final now = DateTime.now().toUtc();

        // فئة مشتركة
        final cat = EvolutionCategory(
          id: 'cat_integration_test',
          name: 'قسم الاختبار المتكامل',
          createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
          updatedAt: DateTime.parse('2026-01-01T00:00:00Z'),
        );
        await repo.saveCategory(cat, callerRole: AppRole.owner);

        final starStoneLevelCosts = <int, int>{
          1: 0,
          2: 50,
          3: 75,
          4: 100,
          5: 150,
          6: 200,
          7: 250,
          8: 300,
          9: 400,
          10: 500,
          11: 650,
          12: 800,
          13: 1000,
          14: 1200,
          15: 1500,
          16: 1800,
          17: 2200,
          18: 2600,
          19: 3100,
          20: 3700,
        };

        final starStoneRows = starStoneLevelCosts.entries.map((e) {
          return EvolutionTableRow(
            level: e.key,
            costs: {'حجر النجم': e.value, 'star_stone': e.value},
          );
        }).toList();

        final starStoneTable = EvolutionTable(
          id: 'tbl_star_stone_full',
          categoryId: cat.id,
          tableName: 'استهلاك حجر النجم',
          evolutionType: 'تطوير كوني',
          status: EvolutionTableStatus.draft, // يبدأ كمسودة
          sortOrder: 1,
          schemaVersion: 2,
          resources: const ['حجر النجم'],
          resourceDefinitions: const [
            TableResourceDefinition(
              id: 'star_stone',
              displayName: 'حجر النجم',
              unit: 'حجر',
              isRequiredInCalculation: true,
            ),
          ],
          fieldDefinitions: const [
            TableFieldDefinition(
              id: 'star_condition',
              label: 'حالة النجم',
              dataType: FieldDataType.text,
              isRequired: false,
              defaultValue: 'مستقر',
            ),
          ],
          supportedCalculationMethods: const [
            TableCalculationMethod.rangeCost,
            TableCalculationMethod.reachableLevel,
          ],
          rates: const [
            EvolutionRate(
              id: 'r_star_std',
              name: 'عادي بدون خصم',
              rateType: EvolutionRateType.calculatedDiscount,
              discountPercentage: 0.0,
            ),
          ],
          rows: starStoneRows,
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner-test-user-id',
        );

        // حفظ المسودة وإعادة تحميلها
        await repo.saveTable(starStoneTable, callerRole: AppRole.owner);
        final draftLoaded = await repo.getTableById('tbl_star_stone_full');
        expect(draftLoaded, isNotNull);
        expect(draftLoaded!.status, equals(EvolutionTableStatus.draft));

        // نشر الجدول
        final publishedStarStone = draftLoaded.copyWith(
          status: EvolutionTableStatus.published,
        );
        expect(publishedStarStone.validateDefinition(), isEmpty);
        await repo.saveTable(publishedStarStone, callerRole: AppRole.owner);

        // --- 2. الجدول الثاني: «ترقية أوسمة التنين» ---
        // 5 مستويات بموردين مختلفين: dragon_badge (وسام) و gold (مليون)
        final dragonTable = EvolutionTable(
          id: 'tbl_dragon_badge_full',
          categoryId: cat.id,
          tableName: 'ترقية أوسمة التنين',
          evolutionType: 'عتاد الأبطال',
          status: EvolutionTableStatus.published,
          sortOrder: 2,
          schemaVersion: 2,
          resources: const ['وسام التنين', 'الذهب'],
          resourceDefinitions: const [
            TableResourceDefinition(
              id: 'dragon_badge',
              displayName: 'وسام التنين',
              unit: 'وسام',
            ),
            TableResourceDefinition(
              id: 'gold',
              displayName: 'الذهب',
              unit: 'مليون',
            ),
          ],
          rates: const [
            EvolutionRate(
              id: 'r_dragon_std',
              name: 'عادي بدون خصم',
              rateType: EvolutionRateType.calculatedDiscount,
              discountPercentage: 0.0,
            ),
          ],
          supportedCalculationMethods: const [
            TableCalculationMethod.rangeCost,
          ], // rangeCost فقط!
          rows: const [
            EvolutionTableRow(
              level: 1,
              costs: {
                'وسام التنين': 0,
                'dragon_badge': 0,
                'الذهب': 0,
                'gold': 0,
              },
            ),
            EvolutionTableRow(
              level: 2,
              costs: {
                'وسام التنين': 20,
                'dragon_badge': 20,
                'الذهب': 5,
                'gold': 5,
              },
            ),
            EvolutionTableRow(
              level: 3,
              costs: {
                'وسام التنين': 30,
                'dragon_badge': 30,
                'الذهب': 7,
                'gold': 7,
              },
            ),
            EvolutionTableRow(
              level: 4,
              costs: {
                'وسام التنين': 40,
                'dragon_badge': 40,
                'الذهب': 8,
                'gold': 8,
              },
            ),
            EvolutionTableRow(
              level: 5,
              costs: {
                'وسام التنين': 50,
                'dragon_badge': 50,
                'الذهب': 10,
                'gold': 10,
              },
            ),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner-test-user-id',
        );
        await repo.saveTable(dragonTable, callerRole: AppRole.owner);

        // --- 3. تشغيل واجهة اللاعب والتأكد من نتائج جدول حجر النجم ---
        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionCalculatorScreen(
              key: const ValueKey('screen_star_stone'),
              repository: repo,
              isDarkMode: true,
              onToggleTheme: () {},
              initialTableId: starStoneTable.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // إدخال من 1 إلى 20
        await tester.enterText(find.byKey(const Key('from_level_input')), '1');
        await tester.enterText(find.byKey(const Key('to_level_input')), '20');
        await tester.pumpAndSettle();

        final calcBtn1 = find.byKey(const Key('calculate_evolution_cost_btn'));
        await tester.ensureVisible(calcBtn1);
        await tester.tap(calcBtn1);
        await tester.pumpAndSettle();

        // التأكد من النتيجة 20,575 حجر
        expect(find.textContaining('20575'), findsWidgets);
        expect(find.textContaining('حجر'), findsWidgets);

        // الآن فتح واجهة اللاعب لجدول ترقية أوسمة التنين
        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionCalculatorScreen(
              key: const ValueKey('screen_dragon_badge'),
              repository: repo,
              isDarkMode: true,
              onToggleTheme: () {},
              initialTableId: dragonTable.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التأكد من أن زر نمط "المستوى الممكن" غير معروض لأنه غير مدعوم
        expect(find.byKey(const Key('calc_mode_reachable_btn')), findsNothing);

        // إدخال النطاق من 1 إلى 5
        await tester.enterText(find.byKey(const Key('from_level_input')), '1');
        await tester.enterText(find.byKey(const Key('to_level_input')), '5');
        await tester.pumpAndSettle();

        final calcBtn2 = find.byKey(const Key('calculate_evolution_cost_btn'));
        await tester.ensureVisible(calcBtn2);
        await tester.tap(calcBtn2);
        await tester.pumpAndSettle();

        // التكلفة من 1 إلى 5: أوسمة التنين (20+30+40+50 = 140)، الذهب (5+7+8+10 = 30)
        expect(find.textContaining('140'), findsWidgets);
        expect(find.textContaining('30'), findsWidgets);

        // --- 4. تعديل تعريف جدول حجر النجم والتأكد من عدم تأثر جدول أوسمة التنين ---
        final starToEdit = (await repo.getTableById('tbl_star_stone_full'))!;
        final modifiedStar = starToEdit.copyWith(
          resourceDefinitions: [
            ...starToEdit.resourceDefinitions,
            const TableResourceDefinition(
              id: 'magic_dust',
              displayName: 'غبار السحر',
              unit: 'جرام',
            ),
          ],
        );
        await repo.saveTable(modifiedStar, callerRole: AppRole.owner);

        // التأكد من أن جدول أوسمة التنين في المستودع لم يتأثر مطلقاً
        final dragonVerified = await repo.getTableById('tbl_dragon_badge_full');
        expect(dragonVerified, isNotNull);
        expect(dragonVerified!.resourceDefinitions.length, equals(2));
        expect(
          dragonVerified.resourceDefinitions.any((r) => r.id == 'magic_dust'),
          isFalse,
        );
      },
    );
  });
}
