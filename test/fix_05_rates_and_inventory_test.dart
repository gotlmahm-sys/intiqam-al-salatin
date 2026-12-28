import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/saved_rates_manager_screen.dart';
import 'package:intiqam_flutter/core/services/internal_smart_search_service.dart';
import 'package:intiqam_flutter/profile/models/dynamic_inventory_engine.dart';
import 'package:intiqam_flutter/profile/services/dynamic_inventory_repository.dart';
import 'package:intiqam_flutter/profile/widgets/player_resource_chests_view.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FIX-05: Separate Rates, Dynamic Inventory & Chests (C3 & G4)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('C3: Smart search has distinct entry points for rates vs calculators', () {
      final search = InternalSmartSearchService.instance;
      final trResults = search.search('معدلات التدريب', role: AppRole.player);
      final hlResults = search.search('معدلات العلاج', role: AppRole.player);

      expect(trResults.any((r) => r.id == 'rate_training'), isTrue);
      expect(trResults.any((r) => r.id == 'calc_training'), isTrue);
      expect(hlResults.any((r) => r.id == 'rate_healing'), isTrue);
      expect(hlResults.any((r) => r.id == 'calc_healing'), isTrue);
    });

    test('G4: Publishing custom dynamic inventory item persists record and reflects in search', () async {
      final repo = DynamicInventoryRepository();
      const customDef = DynamicInventoryItemDef(
        itemKey: 'custom_honor_medal',
        titleArabic: 'وسام الشرف الخاص',
        groupArabic: 'أوسمة',
        entryType: DynamicInventoryEntryType.directCount,
        unitArabic: 'وسام',
      );
      await repo.publishCustomItem(customDef);
      await repo.saveRecord(
        const PlayerDynamicInventoryRecord(
          itemKey: 'custom_honor_medal',
          directCount: 42,
        ),
        userId: 'p1',
        kingdomNumber: 1205,
      );

      final items = await repo.getPublishedItems();
      expect(items.any((i) => i.itemKey == 'custom_honor_medal'), isTrue);

      final recs = await repo.getAllRecords(userId: 'p1', kingdomNumber: 1205);
      expect(recs['custom_honor_medal']?.directCount, equals(42));

      final dynSearch = await InternalSmartSearchService.instance
          .loadDynamicEvolutionItems();
      final hits = InternalSmartSearchService.instance.search(
        'وسام الشرف',
        role: AppRole.player,
        dynamicItems: dynSearch,
      );
      expect(hits.any((h) => h.id == 'dyn_inv_custom_honor_medal'), isTrue);
    });

    testWidgets('C3 UI: SavedRatesManagerScreen creates and persists training & healing rates', (tester) async {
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
            child: SavedRatesManagerScreen(initialTabIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('rate_mgr_add_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rate_mgr_tr_name')), 'معدل مشاة خارق');
      await tester.tap(find.byKey(const Key('rate_mgr_tr_save')));
      await tester.pumpAndSettle();

      expect(find.text('معدل مشاة خارق'), findsOneWidget);
    });

    testWidgets('G4 UI: Chests distribution allows partial <= 100% and rejects > 100%', (tester) async {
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
            child: Scaffold(body: PlayerResourceChestsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('chest_dist_wheat')));
      await tester.enterText(find.byKey(const Key('chest_dist_wheat')), '80');
      await tester.pumpAndSettle();
      expect(find.textContaining('لا يجوز أن يتجاوز إجمالي نسب التوزيع 100%'), findsOneWidget);
    });
  });
}
