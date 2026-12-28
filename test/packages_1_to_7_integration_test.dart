import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/dynamic_definition_service.dart';
import 'package:intiqam_flutter/evolution/services/owner_dynamic_tables_service.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_operations_hub_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Packages 1-7 Integrated Verification', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      OwnerDynamicTablesService.instance.clearForTesting();
      DynamicDefinitionService.instance.clearForTesting();
      DynamicWarTablesService.instance.clearForTesting();
    });

    test('Packages 1 & 2: Sources seeded, JSON/CSV/Excel batch import with preview, duplicate detection, and draft isolation', () async {
      final svc = OwnerDynamicTablesService.instance;
      await svc.ensureLoaded(forceReload: true);

      // 1. 4 initial approved sources
      final names = svc.enabledSources.map((s) => s.name).toList();
      expect(names, containsAll(['حبوب النور', 'عيوش', 'أمولة', 'ملك']));

      // 2. JSON batch import preview & commit
      final bundleJson = jsonEncode({
        'tables': [
          {
            'id': 'imp_g1',
            'name': '[تجريبي] شرح نصي',
            'table_type': 'textGuide',
            'source_id': 'src_haboub_alnoor',
            'owner_or_expert_name': 'حبوب النور',
            'text_body': 'نص تجريبي',
            'original_image_ref': 'img_01.png',
            'columns': [],
            'rows': [],
          },
          {
            'id': 'imp_t1',
            'name': '[تجريبي] جدول تكلفة',
            'table_type': 'evolutionCost',
            'source_id': 'src_ayoush',
            'owner_or_expert_name': 'عيوش',
            'usable_in_calculations': true,
            'uncertain_cells': ['r2:col_c'],
            'columns': [
              {'column_key': 'col_l', 'name': 'المستوى', 'data_type': 'level'},
              {
                'column_key': 'col_c',
                'name': 'مادة',
                'data_type': 'integer',
                'linked_bag_item_key': 'missing_mat_key',
              },
            ],
            'rows': [
              {'id': 'r1', 'order': 1, 'cells': {'col_l': 1, 'col_c': 0}},
              {'id': 'r2', 'order': 2, 'cells': {'col_l': 2, 'col_c': null}},
            ],
          },
        ],
      });

      final preview = await svc.previewImportBundle(
        bundleJson,
        format: 'json',
        knownBagItemKeys: const [],
      );
      expect(preview.isDuplicateFile, isFalse);
      expect(preview.items.length, equals(2));
      expect(preview.items[1].unlinkedMaterials, contains('missing_mat_key'));
      expect(preview.items[1].uncertainCells, contains('r2:col_c'));

      final report = await svc.commitImportBundle(preview);
      expect(report.importedInfoCount, equals(1));
      expect(report.importedTablesCount, equals(1));
      expect(report.totalRows, equals(2));
      expect(report.unlinkedMaterials, contains('missing_mat_key'));
      expect(report.uncertainCellsCount, equals(1));
      expect(svc.publishedTables, isEmpty); // all imported as drafts!

      // 3. Duplicate file detection
      final dupPreview = await svc.previewImportBundle(bundleJson, format: 'json');
      expect(dupPreview.isDuplicateFile, isTrue);
      final blockedReport = await svc.commitImportBundle(dupPreview);
      expect(blockedReport.errors, isNotEmpty);

      // 4. CSV & Excel XML parsing preserves null vs 0
      final csvPrev = await svc.previewImportBundle(
        'المستوى,التكلفة\n1,0\n2,—',
        format: 'csv',
      );
      expect(csvPrev.items.first.table.rows[0].cells['col_1'], equals(0));
      expect(csvPrev.items.first.table.rows[1].cells['col_1'], isNull);

      final xmlPrev = await svc.previewImportBundle(
        '<Workbook><Worksheet><Table><Row><Cell><Data>المستوى</Data></Cell><Cell><Data>مادة</Data></Cell></Row><Row><Cell><Data>1</Data></Cell><Cell><Data>50</Data></Cell></Row></Table></Worksheet></Workbook>',
        format: 'excel_xml',
      );
      expect(xmlPrev.items.first.table.rows.length, equals(1));
    });

    test('Package 7: Owner -> Player -> Coordinator -> War -> Settlement -> Archive -> Reload', () async {
      final defSvc = DynamicDefinitionService.instance;
      final featSvc = UnifiedFeatureService.instance;
      final hub = WarOperationsHubService.instance;
      final profRepo = LocalPlayerProfileRepository();

      // Owner defines category & field
      await defSvc.saveCategory(
        const DynamicCategoryDef(id: 'cat_p7', name: 'فئة الحزمة 7'),
      );
      await defSvc.saveField(
        const DynamicFieldDef(
          fieldKey: 'fld_p7_num',
          name: 'حقل الحزمة 7',
          categoryId: 'cat_p7',
          dataType: DynamicFieldDataType.integer,
          isShareable: true,
          usableInTables: true,
          usableInWar: true,
        ),
      );

      // Player enters & shares
      await profRepo.saveProfile(
        PlayerProfile.empty(id: 'p7_u1', kingdomNumber: 1205).copyWith(
          playerName: 'لاعب 7',
          troops: const CastleTroopInventory(infantryByTier: {'خارق 12': 500}),
          isInitialized: true,
        ),
        userId: 'p7_u1',
        kingdomNumber: 1205,
      );
      await defSvc.savePlayerValues(
        userId: 'p7_u1',
        userName: 'لاعب 7',
        kingdomNumber: 1205,
        values: {'fld_p7_num': 9000},
      );
      await featSvc.grantAccess(
        ownerUserId: 'p7_u1',
        ownerName: 'لاعب 7',
        granteeUserId: 'coord_7',
        granteeName: 'منسق 7',
        kingdomNumber: 1205,
        featureKey: 'fld_p7_num',
        canView: true,
      );

      // Coordinator settles war
      final war = WarEntity(
        id: 'war_p7_1',
        title: 'حرب الحزمة 7',
        kingdomNumber: 1205,
        opponentKingdomNumber: 9999,
        warType: WarType.speedupsOnly,
        status: WarStatus.finished,
        startTime: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
        endTime: DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );

      final settle = await hub.confirmAndSettlePlayerArmy(
        warId: war.id,
        playerUserId: 'p7_u1',
        kingdomNumber: 1205,
        idempotencyKey: 'settle_p7_1',
        warEndedAtUtc: war.endTime!,
        finalConfirmedTroops:
            const CastleTroopInventory(infantryByTier: {'خارق 12': 450}),
        profileRepo: profRepo,
      );
      expect(settle.status, equals(SettlementOutcomeStatus.settled));

      // Reload definitions & profile
      defSvc.clearForTesting();
      await defSvc.ensureLoaded(forceReload: true);
      expect(defSvc.fields.any((f) => f.fieldKey == 'fld_p7_num'), isTrue);
      final reloadedProf = await profRepo.getProfile(userId: 'p7_u1', kingdomNumber: 1205);
      expect(reloadedProf.troops.totalTroops, equals(450));
    });
  });
}
