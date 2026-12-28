import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/dynamic_definition_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/models/dynamic_inventory_engine.dart';
import 'package:intiqam_flutter/profile/services/dynamic_inventory_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('§12 End-to-End Integration: Owner Definitions -> Player -> Sharing -> Coordinator -> Reload', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      DynamicDefinitionService.instance.clearForTesting();
    });

    test('Full §12 flow: Owner creates category, numeric/text fields & bag item -> Player 1/2 isolation -> Share & Revoke -> Reload', () async {
      final defSvc = DynamicDefinitionService.instance;
      final invRepo = DynamicInventoryRepository();
      final featSvc = UnifiedFeatureService.instance;

      // 1. Owner creates category, numeric field, text field, and bag item
      const testCat = DynamicCategoryDef(
        id: 'cat_test_e2e',
        name: 'فئة تجريبية',
        description: 'فئة اختبار التكامل',
        order: 1,
      );
      await defSvc.saveCategory(testCat);

      const numField = DynamicFieldDef(
        fieldKey: 'test_num_e2e',
        name: 'حقل رقمي تجريبي',
        categoryId: 'cat_test_e2e',
        dataType: DynamicFieldDataType.integer,
        unit: 'نقطة',
        multipliers: [1, 1000],
        isShareable: true,
        usableInTables: true,
        usableInStats: true,
      );
      await defSvc.saveField(numField);

      const textField = DynamicFieldDef(
        fieldKey: 'test_text_e2e',
        name: 'حقل نصي تجريبي',
        categoryId: 'cat_test_e2e',
        dataType: DynamicFieldDataType.text,
        isShareable: true,
        usableInTables: true,
      );
      await defSvc.saveField(textField);

      const bagItem = DynamicInventoryItemDef(
        itemKey: 'bag_test_e2e',
        titleArabic: 'عنصر حقيبة تجريبي',
        groupArabic: 'مواد تجريبية',
        entryType: DynamicInventoryEntryType.directCount,
        unitArabic: 'قطعة',
      );
      await invRepo.publishCustomItem(bagItem);

      // 2. Reload definitions -> persist
      defSvc.clearForTesting();
      await defSvc.ensureLoaded(forceReload: true);
      expect(defSvc.categories.any((c) => c.id == 'cat_test_e2e'), isTrue);
      expect(defSvc.fields.any((f) => f.fieldKey == 'test_num_e2e'), isTrue);
      expect(defSvc.fields.any((f) => f.fieldKey == 'test_text_e2e'), isTrue);
      expect((await invRepo.getPublishedItems()).any((i) => i.itemKey == 'bag_test_e2e'), isTrue);

      // 3. Player 1 enters & saves values
      await defSvc.savePlayerValues(
        userId: 'player_1',
        userName: 'اللاعب الأول',
        kingdomNumber: 1205,
        values: {'test_num_e2e': 5000, 'test_text_e2e': 'ملاحظة تجريبية'},
      );
      await invRepo.saveRecord(
        const PlayerDynamicInventoryRecord(itemKey: 'bag_test_e2e', directCount: 42),
        userId: 'player_1',
        kingdomNumber: 1205,
      );

      // 4. Player 2 has completely independent data
      final p2Vals = await defSvc.getPlayerValues(userId: 'player_2', kingdomNumber: 1205);
      final p2Bag = await invRepo.getAllRecords(userId: 'player_2', kingdomNumber: 1205);
      expect(p2Vals, isEmpty);
      expect(p2Bag, isEmpty);

      // 5. Player 1 shares numeric field with Coordinator -> Coordinator sees 5000
      final grant = await featSvc.grantAccess(
        ownerUserId: 'player_1',
        ownerName: 'اللاعب الأول',
        granteeUserId: 'coord_1',
        granteeName: 'المنسق',
        kingdomNumber: 1205,
        featureKey: 'test_num_e2e',
        canView: true,
      );
      final visible = featSvc.getCoordinatorOverviewForFeature(
        coordinatorUserId: 'coord_1',
        coordinatorRole: AppRole.coordinator,
        kingdomNumber: 1205,
        featureKey: 'test_num_e2e',
        kingdomPlayers: [(userId: 'player_1', name: 'اللاعب الأول')],
      );
      expect(visible.first.state, equals(CoordinatorAccessState.allowed));
      expect(visible.first.canonicalValue, equals(5000.0));

      // 6. Player 1 withdraws sharing -> Coordinator sees hidden
      await featSvc.revokeGrant(
        grantId: grant.id,
        actorUserId: 'player_1',
      );
      final afterRevoke = featSvc.getCoordinatorOverviewForFeature(
        coordinatorUserId: 'coord_1',
        coordinatorRole: AppRole.coordinator,
        kingdomNumber: 1205,
        featureKey: 'test_num_e2e',
        kingdomPlayers: [(userId: 'player_1', name: 'اللاعب الأول')],
      );
      expect(afterRevoke.first.state, isNot(equals(CoordinatorAccessState.allowed)));
    });

    testWidgets('OwnerDashboardScreen displays Tab 5 (الفئات والحقول والحقيبة)', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.owner,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('owner_definitions_tab')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('owner_definitions_tab')));
      await tester.tap(find.byKey(const Key('owner_definitions_tab')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner_add_cat_btn')), findsOneWidget);
      expect(find.byKey(const Key('owner_add_field_btn')), findsOneWidget);
      expect(find.byKey(const Key('owner_add_bag_item_btn')), findsOneWidget);
    });
  });
}
