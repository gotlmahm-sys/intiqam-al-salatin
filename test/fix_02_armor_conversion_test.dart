import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/pending_armor_service.dart';
import 'package:intiqam_flutter/profile/widgets/player_army_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FIX-02: Atomic Armor Conversion (G1 & Q1)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PendingArmorService.instance.clearForTesting();
    });

    test('Rejects start when meteor is insufficient and rolls back on storage failure', () async {
      final svc = PendingArmorService.instance;
      await svc.loadForScope(userId: 'p1', kingdomNumber: 1205, forceReload: true);

      // 1. Insufficient meteor (0 < 80) -> throws StateError
      await expectLater(
        () => svc.startPendingConversionAtomic(
          userId: 'p1',
          kingdomNumber: 1205,
          troopType: 'مشاة',
          unitsCount: 10,
          meteorCost: 80,
          availableSuper12: 100,
          availableMeteor: 0,
        ),
        throwsStateError,
      );
      expect(svc.getForUser('p1', kingdomNumber: 1205), isEmpty);

      // 2. Storage write failure -> rolls back in-memory state and calls rollback
      var meteor = 100.0;
      svc.persistOverride = (_, _) async => throw StateError('disk full');
      await expectLater(
        () => svc.startPendingConversionAtomic(
          userId: 'p1',
          kingdomNumber: 1205,
          troopType: 'مشاة',
          unitsCount: 10,
          meteorCost: 80,
          availableSuper12: 100,
          availableMeteor: meteor,
          idempotencyKey: 'op_fail_1',
          onCommitDeduction: () async => meteor -= 80,
          onRollbackDeduction: () async => meteor += 80,
        ),
        throwsStateError,
      );
      expect(meteor, equals(100.0));
      expect(svc.getForUser('p1', kingdomNumber: 1205), isEmpty);

      // 3. Successful atomic start persists across reload
      svc.persistOverride = null;
      final created = await svc.startPendingConversionAtomic(
        userId: 'p1',
        kingdomNumber: 1205,
        troopType: 'مشاة',
        unitsCount: 10,
        meteorCost: 80,
        availableSuper12: 100,
        availableMeteor: meteor,
        idempotencyKey: 'op_ok_1',
        onCommitDeduction: () async => meteor -= 80,
      );
      expect(meteor, equals(20.0));
      expect(svc.reservedUnitsFor('p1', 'مشاة', kingdomNumber: 1205), equals(10));

      // Reload from SharedPreferences
      svc.clearForTesting();
      await svc.loadForScope(userId: 'p1', kingdomNumber: 1205, forceReload: true);
      expect(svc.reservedUnitsFor('p1', 'مشاة', kingdomNumber: 1205), equals(10));

      // 4. Approve once -> applies troops, never deducts meteor again, repeat is no-op
      var super12 = 100;
      var armored = 0;
      final firstApprove = await svc.approveConversionAtomic(
        conversionId: created.id,
        onCommitTroops: (_, units) async {
          super12 -= units;
          armored += units;
        },
      );
      expect(firstApprove, isTrue);
      expect(super12, equals(90));
      expect(armored, equals(10));
      expect(meteor, equals(20.0));

      final secondApprove = await svc.approveConversionAtomic(
        conversionId: created.id,
        onCommitTroops: (_, units) async {
          super12 -= units;
          armored += units;
        },
      );
      expect(secondApprove, isFalse);
      expect(super12, equals(90));
      expect(armored, equals(10));
    });

    test('Isolates reservations across users and kingdoms', () async {
      final svc = PendingArmorService.instance;
      await svc.loadForScope(userId: 'u1', kingdomNumber: 1001, forceReload: true);
      await svc.startPendingConversionAtomic(
        userId: 'u1',
        kingdomNumber: 1001,
        troopType: 'مشاة',
        unitsCount: 10,
        meteorCost: 80,
        availableSuper12: 50,
        availableMeteor: 100,
      );

      expect(svc.reservedUnitsFor('u1', 'مشاة', kingdomNumber: 1001), equals(10));
      expect(svc.reservedUnitsFor('u2', 'مشاة', kingdomNumber: 1001), equals(0));
      expect(svc.reservedUnitsFor('u1', 'مشاة', kingdomNumber: 1002), equals(0));
    });

    testWidgets(
      'UI rejects conversion without meteor and blocks lowering X12 below reserved',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var currentTroops = const CastleTroopInventory(
          infantryByTier: {'خارق 12': 100, 'مدرع': 0},
        );
        var saveCount = 0;

        // 1. Empty meteor -> confirm button is disabled
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PlayerArmySection(
                  troops: currentTroops,
                  userId: 'p_ui',
                  kingdomNumber: 1205,
                  initialMeteorSafe: 0,
                  initialMeteorUnsafe: 0,
                  onSave: (updated) async {
                    currentTroops = updated;
                    saveCount++;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(const Key('army_convert_armored_btn')));
        await tester.tap(find.byKey(const Key('army_convert_armored_btn')));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('armor_conv_units_field')), '10');
        await tester.pumpAndSettle();
        final disabledBtn = tester.widget<FilledButton>(
          find.byKey(const Key('armor_conv_confirm_btn')),
        );
        expect(disabledBtn.onPressed, isNull);
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();

        // 2. With 100 meteor -> start pending conversion -> try lowering X12 to 3 -> blocked!
        await tester.enterText(find.byKey(const Key('meteor_safe_field')), '100');
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(const Key('army_convert_armored_btn')));
        await tester.tap(find.byKey(const Key('army_convert_armored_btn')));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('armor_conv_units_field')), '10');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('armor_conv_confirm_btn')));
        await tester.pumpAndSettle();

        expect(
          PendingArmorService.instance.reservedUnitsFor(
            'p_ui',
            'مشاة',
            kingdomNumber: 1205,
          ),
          equals(10),
        );

        // Try lowering X12 to 3 and saving -> must be rejected
        await tester.ensureVisible(find.byKey(const Key('army_field_مشاة_خارق 12')));
        await tester.enterText(find.byKey(const Key('army_field_مشاة_خارق 12')), '3');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('save_army_btn')));
        await tester.tap(find.byKey(const Key('save_army_btn')));
        await tester.pumpAndSettle();
        expect(saveCount, equals(0));

        // Restore X12 to 100 and approve -> persists 90 X12 and 10 Armored immediately
        await tester.ensureVisible(find.byKey(const Key('army_field_مشاة_خارق 12')));
        await tester.enterText(find.byKey(const Key('army_field_مشاة_خارق 12')), '100');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('تأكيد الاكتمال'));
        await tester.tap(find.text('تأكيد الاكتمال'));
        await tester.pumpAndSettle();

        expect(saveCount, equals(1));
        expect(currentTroops.infantryByTier['خارق 12'], equals(90));
        expect(currentTroops.infantryByTier['مدرع'], equals(10));
      },
    );
  });
}
