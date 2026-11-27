import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/card_order_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/widgets/customize_cards_order_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-53: CardOrderService Unit Tests', () {
    late StorageScopeResolver resolver;
    late CardOrderService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      resolver = StorageScopeResolver(fixedUserId: 'user_layout_1');
      service = CardOrderService(scopeResolver: resolver);
    });

    test(
      '1. Returns default card order when no custom order is saved',
      () async {
        final order = await service.getCardOrder();
        expect(order, equals(CalculatorsHubCards.defaultOrder));
        expect(order.first, equals(CalculatorsHubCards.coordinatorArmy));
      },
    );

    test('2. Saves custom card order and persists it scoped by user', () async {
      final customOrder = [
        CalculatorsHubCards.marchSpeedup,
        CalculatorsHubCards.trainingCalc,
        CalculatorsHubCards.healingCalc,
      ];

      await service.saveCardOrder(customOrder);

      final retrieved = await service.getCardOrder();
      expect(retrieved.first, equals(CalculatorsHubCards.marchSpeedup));
      expect(retrieved[1], equals(CalculatorsHubCards.trainingCalc));
    });

    test(
      '3. Reset to default clears custom order and returns default list',
      () async {
        await service.saveCardOrder([CalculatorsHubCards.monsterEnergy]);
        expect(
          (await service.getCardOrder()).first,
          equals(CalculatorsHubCards.monsterEnergy),
        );

        final restored = await service.resetToDefault();
        expect(restored, equals(CalculatorsHubCards.defaultOrder));

        final current = await service.getCardOrder();
        expect(current.first, equals(CalculatorsHubCards.coordinatorArmy));
      },
    );

    test(
      '4. Account isolation: User B does not see User A customized layout',
      () async {
        await service.saveCardOrder([
          CalculatorsHubCards.evolutionCalc,
        ], overrideUserId: 'user_layout_1');

        final orderUser2 = await service.getCardOrder(
          overrideUserId: 'user_layout_2',
        );
        expect(
          orderUser2.first,
          equals(CalculatorsHubCards.coordinatorArmy),
        ); // default
      },
    );
  });

  group('REQ-53: CustomizeCardsOrderDialog Widget Tests', () {
    testWidgets(
      'Renders dialog with reorderable items, reset button, and save button',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final resolver = StorageScopeResolver(
          fixedUserId: 'user_widget_layout',
        );
        final service = CardOrderService(scopeResolver: resolver);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CustomizeCardsOrderDialog(cardOrderService: service),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('تخصيص ترتيب البطاقات'), findsOneWidget);
        expect(find.byType(ReorderableListView), findsOneWidget);
        expect(find.byKey(const Key('reset_order_btn')), findsOneWidget);
        expect(find.byKey(const Key('save_order_btn')), findsOneWidget);

        // اختبار الضغط على حفظ الترتيب
        await tester.tap(find.byKey(const Key('save_order_btn')));
        await tester.pumpAndSettle();

        expect(find.text('تم حفظ ترتيب البطاقات الجديد بنجاح'), findsOneWidget);
      },
    );
  });
}
