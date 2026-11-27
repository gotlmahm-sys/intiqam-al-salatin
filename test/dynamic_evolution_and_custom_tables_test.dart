import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/evolution_calculator_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/evolution/services/seed_titan_table_data.dart';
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

  group('السيناريو الأول: إنشاء جدول جديد ديناميكياً (استهلاك حجر النجم) واستخدامه في الحاسبة', () {
    final now = DateTime.now().toUtc();
    final starStoneCategory = EvolutionCategory(
      id: 'cat_energy_stones',
      name: 'أحجار الطاقة',
      description: 'فئة أحجار الطاقة والتطوير الكوني',
      createdAt: now,
      updatedAt: now,
    );

    // تعريف المورد الجديد كلياً
    const starStoneResource = TableResourceDefinition(
      id: 'star_stone',
      displayName: 'حجر النجم',
      unit: 'حجر',
      isRequiredInCalculation: true,
      displayOrder: 1,
      description: 'أحجار نادرة تسقط من النجوم وتستهلك في الترقية',
    );

    // 20 مستوى بتكاليف مختلفة
    // التكاليف:
    // L1: 0 (مستوى بداية مجاني), L2: 50, L3: 75, L4: 100, L5: 150,
    // L6: 200, L7: 250, L8: 300, L9: 400, L10: 500,
    // L11: 650, L12: 800, L13: 1000, L14: 1200, L15: 1500,
    // L16: 1800, L17: 2200, L18: 2600, L19: 3100, L20: 3700
    // المجموع من 1 إلى 20 = 20,675 حجر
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

    final starStoneRows = starStoneLevelCosts.entries.map((entry) {
      return EvolutionTableRow(
        level: entry.key,
        rowLabel: 'مستوى ${entry.key}',
        costs: {'حجر النجم': entry.value},
        originalCosts: {'حجر النجم': entry.value},
        isConfirmed: true,
      );
    }).toList();

    final starStoneTable = EvolutionTable(
      id: 'table_star_stone_consumption',
      categoryId: starStoneCategory.id,
      tableName: 'استهلاك حجر النجم',
      evolutionType: 'ترقية نجمية',
      publisherName: 'مالك النظام',
      description: 'جدول حساب تكلفة ترقية حجر النجم عبر 20 مستوى',
      status: EvolutionTableStatus.published,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: const ['حجر النجم'],
      resourceDefinitions: const [starStoneResource],
      supportedCalculationMethods: const [
        TableCalculationMethod.rangeCost,
        TableCalculationMethod.reachableLevel,
        TableCalculationMethod.discountDiscovery,
      ],
      sortOrder: 1,
      schemaVersion: 1,
      rows: starStoneRows,
      rates: const [
        EvolutionRate(
          id: 'rate_standard',
          name: 'بدون تخفيض',
          discountPercentage: 0.0,
        ),
        EvolutionRate(
          id: 'rate_event_discount',
          name: 'تخفيض الفعالية 20%',
          discountPercentage: 20.0,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      ownerUserId: 'owner-test-user-id',
    );

    test(
      '1.1 المالك يحفظ وينشر جدول استهلاك حجر النجم دون أي كود مخصص',
      () async {
        final repo = LocalEvolutionTableRepository();
        await repo.saveCategory(starStoneCategory, callerRole: AppRole.owner);
        await repo.saveTable(starStoneTable, callerRole: AppRole.owner);

        final published = await repo.getPublishedTables();
        expect(
          published.any((t) => t.tableName == 'استهلاك حجر النجم'),
          isTrue,
        );

        final fetched = published.firstWhere(
          (t) => t.tableName == 'استهلاك حجر النجم',
        );
        expect(fetched.resources, contains('حجر النجم'));
        expect(fetched.resourceDefinitions.first.unit, 'حجر');
        expect(fetched.rows.length, 20);
        expect(fetched.maxLevel, 20);
        expect(fetched.minLevel, 1);
      },
    );

    test(
      '1.2 محرك الحساب الرياضي يحسب التكلفة التراكمية الدقيقة لـ 20 مستوى',
      () {
        final calcService = EvolutionCalculationService();
        final result = calcService.calculate(
          table: starStoneTable,
          rate: starStoneTable.rates.first,
          fromLevel: 1,
          toLevel: 20,
        );

        // التحقق من حساب 19 انتقالاً
        expect(result.transitionsCount, 19);
        expect(result.breakdownRows.length, 19);
        expect(result.breakdownRows.first.stepLabel, '1 → 2');
        expect(result.breakdownRows.first.costs['حجر النجم'], 50);
        expect(result.breakdownRows.last.stepLabel, '19 → 20');
        expect(result.breakdownRows.last.costs['حجر النجم'], 3700);

        // مجموع التكاليف 20575
        expect(result.totalCosts['حجر النجم'], 20575);
      },
    );

    testWidgets(
      '1.3 واجهة اللاعب تعرض مدخلات حجر النجم وتحسب التكلفة الإجمالية تلقائياً',
      (tester) async {
        final repo = LocalEvolutionTableRepository();
        await repo.saveCategory(starStoneCategory, callerRole: AppRole.owner);
        await repo.saveTable(starStoneTable, callerRole: AppRole.owner);

        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionCalculatorScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              initialTableId: starStoneTable.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من أن الجدول المختار هو استهلاك حجر النجم
        expect(find.text('استهلاك حجر النجم'), findsWidgets);

        // التحقق من ظهور المورد مع وحدة القياس المعرفة ديناميكياً "حجر النجم (حجر)"
        expect(find.text('حجر النجم (حجر)'), findsWidgets);

        // التحقق من وجود حقل الرصيد الخاص بحجر النجم
        final balanceInput = find.byKey(const Key('balance_input_حجر النجم'));
        expect(balanceInput, findsOneWidget);

        // تنفيذ الحساب التراكمي
        final calcBtn = find.byKey(const Key('calculate_evolution_cost_btn'));
        await tester.ensureVisible(calcBtn);
        await tester.tap(calcBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور النتيجة الإجمالية
        expect(
          find.byKey(const Key('comparison_savings_card')),
          findsOneWidget,
        );
        expect(find.textContaining('20575'), findsWidgets);
      },
    );
  });

  group('السيناريو الثاني: جدول ثانٍ مختلف كلياً (ترقية أوسمة التنين) بمستويات وموارد وطرق حساب مختلفة', () {
    final now = DateTime.now().toUtc();
    final dragonCategory = EvolutionCategory(
      id: 'cat_dragon_gear',
      name: 'عتاد التنين',
      description: 'فئة خاصة بتطوير عتاد وتجهيزات التنين',
      createdAt: now,
      updatedAt: now,
    );

    // موردان مختلفان في نفس الجدول
    const dragonBadgeResource = TableResourceDefinition(
      id: 'dragon_badge',
      displayName: 'وسام التنين',
      unit: 'وسام',
      isRequiredInCalculation: true,
      displayOrder: 1,
    );
    const fireCrystalResource = TableResourceDefinition(
      id: 'fire_crystal',
      displayName: 'بلور النار',
      unit: 'بلورة',
      isRequiredInCalculation: true,
      displayOrder: 2,
    );

    // 12 مستوى فقط
    final dragonRows = List.generate(12, (index) {
      final lvl = index + 1;
      return EvolutionTableRow(
        level: lvl,
        rowLabel: 'رتبة $lvl',
        costs: {'وسام التنين': lvl * 10, 'بلور النار': lvl * 500},
        originalCosts: {'وسام التنين': lvl * 10, 'بلور النار': lvl * 500},
        isConfirmed: true,
      );
    });

    final dragonTable = EvolutionTable(
      id: 'table_dragon_badge_upgrade',
      categoryId: dragonCategory.id,
      tableName: 'ترقية أوسمة التنين',
      evolutionType: 'عتاد التنين',
      publisherName: 'مالك النظام',
      status: EvolutionTableStatus.published,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: const ['وسام التنين', 'بلور النار'],
      resourceDefinitions: const [dragonBadgeResource, fireCrystalResource],
      // يدعم فقط حساب التكلفة دون اكتشاف الخصم أو المستوى الممكن
      supportedCalculationMethods: const [TableCalculationMethod.rangeCost],
      sortOrder: 2,
      schemaVersion: 1,
      rows: dragonRows,
      rates: const [
        EvolutionRate(
          id: 'rate_dragon_std',
          name: 'المعدل القياسي',
          discountPercentage: 0.0,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      ownerUserId: 'owner-test-user-id',
    );

    test('2.1 استيعاب الجدول الثاني ذو الموارد المتعددة (وسام التنين وبلور النار) ومستويات مختلفة', () {
      final calcService = EvolutionCalculationService();
      // حساب من المستوى 1 إلى المستوى 12 (11 انتقالاً من 2 إلى 12)
      // وسام التنين: 20 + 30 + ... + 120 = 10 * (2+..+12) = 10 * 77 = 770 وسام
      // بلور النار: 500 * (2+..+12) = 500 * 77 = 38,500 بلورة
      final result = calcService.calculate(
        table: dragonTable,
        rate: dragonTable.rates.first,
        fromLevel: 1,
        toLevel: 12,
      );

      expect(result.transitionsCount, 11);
      expect(result.totalCosts['وسام التنين'], 770);
      expect(result.totalCosts['بلور النار'], 38500);
    });

    testWidgets(
      '2.2 واجهة اللاعب تخفي أزرار الأوضاع غير المدعومة وتعرض الأوضاع المدعومة فقط ديناميكياً',
      (tester) async {
        final repo = LocalEvolutionTableRepository();
        await repo.saveCategory(dragonCategory, callerRole: AppRole.owner);
        await repo.saveTable(dragonTable, callerRole: AppRole.owner);

        await tester.pumpWidget(
          buildTestableWidget(
            EvolutionCalculatorScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              repository: repo,
              initialTableId: dragonTable.id,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // زر "حساب التكلفة" معروض لأنه مدعوم
        expect(
          find.byKey(const Key('calculator_mode_calc_btn')),
          findsOneWidget,
        );

        // زر "المستوى الممكن" وزر "اكتشاف الخصم" غير معروضين لأن هذا الجدول لم يفعّلهما في supportedCalculationMethods!
        expect(
          find.byKey(const Key('calculator_mode_reachable_btn')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('calculator_mode_discovery_btn')),
          findsNothing,
        );

        // كلا الموردين معروضان
        expect(find.text('وسام التنين (وسام)'), findsWidgets);
        expect(find.text('بلور النار (بلورة)'), findsWidgets);
      },
    );
  });

  group(
    'السيناريو الثالث: تعديل تعريف الجدول وتوسيعه دون فقدان البيانات السابقة',
    () {
      test('3.1 إضافة مورد جديد ومعدل جديد لجدول قائم والحفاظ على كافة المستويات والتكاليف القديمة', () async {
        final now = DateTime.now().toUtc();
        final repo = LocalEvolutionTableRepository();

        // جدول أولي بـ 5 مستويات ومورد واحد "فضة"
        final initialTable = EvolutionTable(
          id: 'table_silver_upgrade',
          categoryId: 'cat_test',
          tableName: 'ترقية الفضة',
          evolutionType: 'معادن',
          status: EvolutionTableStatus.published,
          resources: const ['الفضة'],
          resourceDefinitions: const [
            TableResourceDefinition(
              id: 'silver',
              displayName: 'الفضة',
              unit: 'قطعة',
            ),
          ],
          rows: [
            const EvolutionTableRow(
              level: 1,
              costs: {'الفضة': 100},
              isConfirmed: true,
            ),
            const EvolutionTableRow(
              level: 2,
              costs: {'الفضة': 200},
              isConfirmed: true,
            ),
            const EvolutionTableRow(
              level: 3,
              costs: {'الفضة': 300},
              isConfirmed: true,
            ),
            const EvolutionTableRow(
              level: 4,
              costs: {'الفضة': 400},
              isConfirmed: true,
            ),
            const EvolutionTableRow(
              level: 5,
              costs: {'الفضة': 500},
              isConfirmed: true,
            ),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner-test-user-id',
        );

        await repo.saveTable(initialTable, callerRole: AppRole.owner);

        // المالك يضيف مورد جديد "الذهب" ويحدث الصفوف بإضافة تكلفة الذهب دون لمس الفضة
        final updatedRows = initialTable.rows.map((row) {
          final newCosts = Map<String, num>.from(row.costs);
          newCosts['الذهب'] = row.level * 50;
          return row.copyWith(costs: newCosts);
        }).toList();

        final updatedTable = initialTable.copyWith(
          resources: ['الفضة', 'الذهب'],
          resourceDefinitions: [
            ...initialTable.resourceDefinitions,
            const TableResourceDefinition(
              id: 'gold',
              displayName: 'الذهب',
              unit: 'سبيكة',
            ),
          ],
          rows: updatedRows,
          sortOrder: 5,
        );

        await repo.saveTable(updatedTable, callerRole: AppRole.owner);

        final reloaded = await repo.getTableById('table_silver_upgrade');
        expect(reloaded, isNotNull);
        expect(reloaded!.resources, ['الفضة', 'الذهب']);
        expect(reloaded.resourceDefinitions.length, 2);
        expect(reloaded.sortOrder, 5);

        // التحقق من الحفاظ على قيم الفضة دون أي تغيير
        expect(reloaded.rows[0].costs['الفضة'], 100);
        expect(reloaded.rows[1].costs['الفضة'], 200);
        expect(reloaded.rows[4].costs['الفضة'], 500);

        // والتحقق من حفظ قيم الذهب الجديدة
        expect(reloaded.rows[0].costs['الذهب'], 50);
        expect(reloaded.rows[4].costs['الذهب'], 250);
      });
    },
  );

  group('السيناريو الرابع: سلامة البيانات والتحقق من صحة التعريف والصفوف', () {
    test(
      '4.1 رفض تعريف جدول غير صالح (اسم فارغ أو بدون صفوف أو بدون موارد)',
      () {
        final now = DateTime.now().toUtc();

        // جدول باسم فارغ وبدون صفوف وبدون موارد
        final invalidTable = EvolutionTable(
          id: 'invalid_table',
          categoryId: '',
          tableName: '',
          evolutionType: '',
          resources: const [],
          resourceDefinitions: const [],
          rows: const [],
          supportedCalculationMethods: const [],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner-test-user-id',
        );

        final errors = invalidTable.validateDefinition();
        expect(errors.isNotEmpty, isTrue);
        expect(errors.any((e) => e.contains('اسم الجدول مطلوب')), isTrue);
        expect(errors.any((e) => e.contains('قسم التطوير')), isTrue);
        expect(errors.any((e) => e.contains('صف ومستوى واحد')), isTrue);
        expect(errors.any((e) => e.contains('تحديد مورد واحد')), isTrue);
        expect(errors.any((e) => e.contains('طريقة حساب')), isTrue);
      },
    );

    test('4.2 منع نشر جدول يحتوي على فجوة مستويات دون اعتماد صفري صريح', () {
      final now = DateTime.now().toUtc();
      final gapTable = EvolutionTable(
        id: 'gap_table',
        categoryId: 'cat_test',
        tableName: 'جدول به فجوة',
        evolutionType: 'فحص',
        status: EvolutionTableStatus.published,
        resources: const ['خشب'],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'خشب': 10}, isConfirmed: true),
          EvolutionTableRow(level: 2, costs: {'خشب': 20}, isConfirmed: true),
          // المستوى 3 مفقود
          EvolutionTableRow(level: 4, costs: {'خشب': 40}, isConfirmed: true),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-user-id',
      );

      final errors = gapTable.validateDefinition();
      expect(errors.any((e) => e.contains('مستويات ناقصة')), isTrue);
    });

    test('4.3 التمييز الصارم بين الصفر الحقيقي المعتمد والفجوة المفقودة', () {
      final now = DateTime.now().toUtc();
      final calcService = EvolutionCalculationService();

      // المستوى 2 مجاني صراحة (0 تكلفة)
      final tableWithExplicitZero = EvolutionTable(
        id: 'zero_table',
        categoryId: 'cat_test',
        tableName: 'جدول به ترقية مجانية',
        evolutionType: 'فحص',
        status: EvolutionTableStatus.published,
        resources: const ['حديد'],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'حديد': 100}, isConfirmed: true),
          EvolutionTableRow(
            level: 2,
            costs: {'حديد': 0},
            isConfirmed: true,
          ), // مجاني
          EvolutionTableRow(level: 3, costs: {'حديد': 300}, isConfirmed: true),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-user-id',
      );

      // الحساب ينجح ويحتسب تكلفة 0 للمستوى المجاني دون أخطاء
      final result = calcService.calculate(
        table: tableWithExplicitZero,
        rate: const EvolutionRate(id: 'r', name: 'عادي'),
        fromLevel: 1,
        toLevel: 3,
      );
      expect(result.transitionsCount, 2);
      expect(result.totalCosts['حديد'], 300); // 0 للثاني + 300 للثالث

      // بينما جدول يحتوي على فجوة مستويات يرمي استثناء ويمنع إعطاء نتيجة مضللة
      final tableWithGap = EvolutionTable(
        id: 'missing_table',
        categoryId: 'cat_test',
        tableName: 'جدول به نقص',
        evolutionType: 'فحص',
        status: EvolutionTableStatus.published,
        resources: const ['حديد'],
        rows: const [
          EvolutionTableRow(level: 1, costs: {'حديد': 100}, isConfirmed: true),
          // المستوى 2 مفقود تماماً وليست قيمته صفر
          EvolutionTableRow(level: 3, costs: {'حديد': 300}, isConfirmed: true),
        ],
        createdAt: now,
        updatedAt: now,
        ownerUserId: 'owner-test-user-id',
      );

      expect(
        () => calcService.calculate(
          table: tableWithGap,
          rate: const EvolutionRate(id: 'r', name: 'عادي'),
          fromLevel: 1,
          toLevel: 3,
        ),
        throwsA(isA<EvolutionCalculationException>()),
      );
    });

    test(
      '4.4 حجب المسودات والجداول غير المنشورة عن استعلامات اللاعبين',
      () async {
        final now = DateTime.now().toUtc();
        final repo = LocalEvolutionTableRepository();

        final draftTable = EvolutionTable(
          id: 'draft_table_1',
          categoryId: 'cat_test',
          tableName: 'جدول سري قيد الإعداد',
          evolutionType: 'مسودة',
          status: EvolutionTableStatus.draft, // مسودة
          resources: const ['ذهب'],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'ذهب': 10}, isConfirmed: true),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'owner-test-user-id',
        );

        await repo.saveTable(draftTable, callerRole: AppRole.owner);

        // استعلام اللاعبين عن الجداول المنشورة لا يعيد المسودة
        final playerVisibleTables = await repo.getPublishedTables();
        expect(
          playerVisibleTables.any((t) => t.id == 'draft_table_1'),
          isFalse,
        );

        // بينما استعلام المالك getAllTables يظهرها للمراجعة
        final ownerTables = await repo.getAllTables(callerRole: AppRole.owner);
        expect(ownerTables.any((t) => t.id == 'draft_table_1'), isTrue);
      },
    );
  });

  group('السيناريو الخامس: التوافق الكامل مع الجداول القديمة (جداول Titan والقلاع والحاسبات القائمة)', () {
    test(
      '5.1 جداول Titan 350 والقلاع القديمة تُهيأ تلقائياً وتعمل بكفاءة 100%',
      () async {
        final repo = LocalEvolutionTableRepository();
        final published = await repo.getPublishedTables();

        // يجب أن توجد جداول التيتان الافتراضية
        expect(
          published.any((t) => t.id == SeedTitanTableData.tableId),
          isTrue,
        );

        final titan = published.firstWhere(
          (t) => t.id == SeedTitanTableData.tableId,
        );
        // التحقق من توليد resourceDefinitions تلقائياً من resources القديمة
        expect(titan.resourceDefinitions.isNotEmpty, isTrue);
        expect(titan.resourceDefinitions.first.displayName, 'اللهب');

        // التحقق من حساب التكلفة القديمة
        final calcService = EvolutionCalculationService();
        final res1To2 = calcService.calculate(
          table: titan,
          rate: titan.rates.first,
          fromLevel: 1,
          toLevel: 2,
        );
        expect(res1To2.totalCosts['اللهب'], 90);

        final res1To10 = calcService.calculate(
          table: titan,
          rate: titan.rates.first,
          fromLevel: 1,
          toLevel: 10,
        );
        // 1134 دون مضاعفة صفوف الإجمالي
        expect(res1To10.totalCosts['اللهب'], 1134);
      },
    );
  });
}
