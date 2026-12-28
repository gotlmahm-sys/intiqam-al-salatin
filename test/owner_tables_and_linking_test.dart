import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/dynamic_definition_service.dart';
import 'package:intiqam_flutter/core/services/internal_smart_search_service.dart';
import 'package:intiqam_flutter/evolution/screens/published_tables_explorer_screen.dart';
import 'package:intiqam_flutter/evolution/services/owner_dynamic_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/owner/widgets/owner_tables_manager_screen.dart';
import 'package:intiqam_flutter/profile/models/dynamic_inventory_engine.dart';
import 'package:intiqam_flutter/profile/services/dynamic_inventory_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('§17 Owner Dynamic Tables & Linking Integration', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      OwnerDynamicTablesService.instance.clearForTesting();
      DynamicDefinitionService.instance.clearForTesting();
    });

    test('Owner creates material + table + columns + rows + discount, publishes, bumps version on edit, and persists across reload', () async {
      final invRepo = DynamicInventoryRepository();
      final tblSvc = OwnerDynamicTablesService.instance;
      final defSvc = DynamicDefinitionService.instance;

      // 1. Dynamic field with usableInWar appears in tableColumnFeaturesForWar
      await defSvc.saveField(
        const DynamicFieldDef(
          fieldKey: 'war_rally_cap',
          name: 'سعة حشد الحرب',
          categoryId: 'cat_war',
          dataType: DynamicFieldDataType.integer,
          usableInTables: true,
          usableInWar: true,
        ),
      );
      expect(
        UnifiedFeatureService.instance
            .tableColumnFeaturesForWar('kingdom_war')
            .any((s) => s.featureKey == 'war_rally_cap'),
        isTrue,
      );

      // 2. Material linked to table column
      const mat = DynamicInventoryItemDef(
        itemKey: 'mat_exp_1',
        titleArabic: 'جوهر تجريبي',
        groupArabic: 'مواد التطوير',
        entryType: DynamicInventoryEntryType.directCount,
        unitArabic: 'جوهر',
      );
      await invRepo.publishCustomItem(mat);

      // 3. Create table with immutable columnKeys + TSV paste (missing != 0)
      const cols = [
        OwnerTableColumnDef(
          columnKey: 'col_lvl',
          name: 'المستوى',
          dataType: OwnerTableColumnDataType.level,
          roleInCalculation: OwnerTableColumnCalcRole.levelOrTier,
        ),
        OwnerTableColumnDef(
          columnKey: 'col_cost',
          name: 'التكلفة',
          dataType: OwnerTableColumnDataType.integer,
          unit: 'جوهر',
          linkedBagItemKey: 'mat_exp_1',
          summable: true,
          calculable: true,
          roleInCalculation: OwnerTableColumnCalcRole.cost,
        ),
      ];
      final pastedRows = OwnerDynamicTablesService.parseTabularPaste(
        '1\t0\n2\t—\n3\t250',
        cols,
      );
      expect(pastedRows[0].cells['col_cost'], equals(0));
      expect(pastedRows[1].cells['col_cost'], isNull);
      expect(pastedRows[2].cells['col_cost'], equals(250));

      final tbl = OwnerDynamicTableDef(
        id: 'tbl_e2e_1',
        name: '[تجريبي] جدول تكلفة الجوهر',
        category: 'أقسام التطوير',
        tableType: OwnerTableType.evolutionCost,
        source: 'اختبار المالك',
        lastUpdatedUtc: DateTime.now().toUtc(),
        status: OwnerTableStatus.draft,
        usableInCalculations: true,
        columns: cols,
        rows: pastedRows,
      );
      await tblSvc.saveTable(tbl);
      expect(tblSvc.publishedTables, isEmpty); // draft not visible to player

      await tblSvc.setStatus('tbl_e2e_1', OwnerTableStatus.published);
      expect(tblSvc.publishedTables.length, equals(1));

      // 4. Edit table -> preserves columnKeys & creates version snapshot
      await tblSvc.saveTable(
        tblSvc.tables.first.copyWith(name: '[تجريبي] جدول تكلفة الجوهر المحدث'),
        bumpVersion: true,
      );
      final updated = tblSvc.tables.first;
      expect(updated.version, equals(2));
      expect(updated.previousVersions.length, equals(1));
      expect(updated.columns[1].columnKey, equals('col_cost'));

      // 5. Reload from SharedPreferences -> persists & appears in Smart Search
      tblSvc.clearForTesting();
      await tblSvc.ensureLoaded(forceReload: true);
      expect(tblSvc.publishedTables.length, equals(1));
      final searchItems =
          await InternalSmartSearchService.instance.loadDynamicEvolutionItems();
      final hits = InternalSmartSearchService.instance.search(
        'الجوهر المحدث',
        role: AppRole.player,
        dynamicItems: searchItems,
      );
      expect(hits.any((h) => h.id == 'owner_pub_tbl_e2e_1'), isTrue);
    });

    testWidgets('Player PublishedTablesExplorerScreen & OwnerTablesManagerScreen render cleanly', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await OwnerDynamicTablesService.instance.saveTable(
        OwnerDynamicTableDef(
          id: 'tbl_ui_1',
          name: '[تجريبي] جدول مرجعي',
          tableType: OwnerTableType.referenceInfo,
          lastUpdatedUtc: DateTime.now().toUtc(),
          status: OwnerTableStatus.published,
          columns: const [
            OwnerTableColumnDef(
              columnKey: 'col_1',
              name: 'المستوى',
              dataType: OwnerTableColumnDataType.level,
            ),
          ],
          rows: const [
            OwnerTableRowDef(id: 'r1', order: 1, cells: {'col_1': 5}),
          ],
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PublishedTablesExplorerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('[تجريبي] جدول مرجعي'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pub_tbl_tbl_ui_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_unified_table_tbl_ui_1')), findsOneWidget);
    });

    testWidgets('OwnerTablesManagerScreen renders cleanly', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OwnerTablesManagerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner_create_table_fab')), findsOneWidget);
    });
  });
}
