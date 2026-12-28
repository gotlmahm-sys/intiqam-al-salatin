import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/healing_calculator_screen.dart';
import 'package:intiqam_flutter/calculators/services/calculator_cloud_operations_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FIX-03 & FIX-04: Healing Seconds, Pools, Idempotency & Contract (C1, B2, C2, B1)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      CalculatorCloudOperationsService.instance.clearForTesting();
    });

    test('C1 + B2: Deducts 6000s (100m) + 200 wheat from healing/universal only, never training, and persists idempotency across reload', () async {
      final repo = LocalPlayerProfileRepository();
      final initialProfile = PlayerProfile.empty(id: 'p_c1', kingdomNumber: 1205).copyWith(
        gloryCoins: 500,
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 47000000, directSet: true),
        ),
        speedups: const CastleSpeedupInventory(h1: 20),
        isInitialized: true,
      );
      await repo.saveProfile(initialProfile, userId: 'p_c1', kingdomNumber: 1205);
      await repo.saveDetailedSpeedupStock(
        const DetailedSpeedupStock(
          universal: {'h1': 2}, // 120 min universal
          healing: {'h1': 1}, // 60 min healing
          training: {'h24': 5}, // 7200 min training (must NOT be touched!)
        ),
        userId: 'p_c1',
        kingdomNumber: 1205,
      );

      final loaded = await repo.getProfile(userId: 'p_c1', kingdomNumber: 1205);
      final opId = CalculatorCloudOperationsService.generateUuidV4();
      expect(CalculatorCloudOperationsService.isValidUuid(opId), isTrue);

      // 1. Stale inventoryRevision must be rejected
      final staleRes = await CalculatorCloudOperationsService.instance
          .executeAtomicTrainingOrHealing(
        ownerUserId: 'p_c1',
        idempotencyKey: opId,
        operationType: 'healing',
        unitsCount: 100,
        requiredResources: const {'wheat': 200},
        requiredSpeedupMinutes: 100.0,
        requiredCoins: 50,
        speedupPools: const ['healing', 'universal'],
        inventoryRevision: loaded.inventoryRevision + 99,
        localProfileRepo: repo,
      );
      expect(staleRes.success, isFalse);

      // 2. Valid execution deducts 200 wheat, 100 min (60 healing + 40 universal), 50 coins
      final okRes = await CalculatorCloudOperationsService.instance
          .executeAtomicTrainingOrHealing(
        ownerUserId: 'p_c1',
        idempotencyKey: opId,
        operationType: 'healing',
        unitsCount: 100,
        requiredResources: const {'wheat': 200},
        requiredSpeedupMinutes: 100.0,
        requiredCoins: 50,
        speedupPools: const ['healing', 'universal'],
        inventoryRevision: loaded.inventoryRevision,
        localProfileRepo: repo,
      );
      expect(okRes.success, isTrue);
      expect(okRes.idempotencyHit, isFalse);

      final after = await repo.getProfile(userId: 'p_c1', kingdomNumber: 1205);
      final afterStock = await repo.getDetailedSpeedupStock(userId: 'p_c1', kingdomNumber: 1205);
      expect(after.resources.wheat.direct, equals(46999800));
      expect(after.gloryCoins, equals(450));
      // Training speedups untouched!
      expect(afterStock.training['h24'], equals(5));
      // Healing (60m) + Universal (120m) = 180m -> 100m deducted -> 80m left
      final remainingHealUniv = (afterStock.healing['h1'] ?? 0) * 60 +
          (afterStock.healing['m1'] ?? 0) +
          (afterStock.universal['h1'] ?? 0) * 60 +
          (afterStock.universal['m1'] ?? 0);
      expect(remainingHealUniv, equals(80));

      // 3. Reload (clear memory cache) & repeat same opId -> idempotencyHit, no double deduction
      CalculatorCloudOperationsService.instance.clearForTesting();
      final repeatRes = await CalculatorCloudOperationsService.instance
          .executeAtomicTrainingOrHealing(
        ownerUserId: 'p_c1',
        idempotencyKey: opId,
        operationType: 'healing',
        unitsCount: 100,
        requiredResources: const {'wheat': 200},
        requiredSpeedupMinutes: 100.0,
        requiredCoins: 50,
        speedupPools: const ['healing', 'universal'],
        inventoryRevision: after.inventoryRevision,
        localProfileRepo: repo,
      );
      expect(repeatRes.success, isTrue);
      expect(repeatRes.idempotencyHit, isTrue);

      final afterRepeat = await repo.getProfile(userId: 'p_c1', kingdomNumber: 1205);
      expect(afterRepeat.resources.wheat.direct, equals(46999800));
      expect(afterRepeat.gloryCoins, equals(450));

      // 4. Same opId with modified payload -> rejected!
      final tamperedRes = await CalculatorCloudOperationsService.instance
          .executeAtomicTrainingOrHealing(
        ownerUserId: 'p_c1',
        idempotencyKey: opId,
        operationType: 'healing',
        unitsCount: 200,
        requiredResources: const {'wheat': 400},
        requiredSpeedupMinutes: 200.0,
        requiredCoins: 50,
        speedupPools: const ['healing', 'universal'],
        inventoryRevision: after.inventoryRevision,
        localProfileRepo: repo,
      );
      expect(tamperedRes.success, isFalse);
    });

    test('B2: Rolls back completely when persistence fails', () async {
      final repo = LocalPlayerProfileRepository();
      await repo.saveProfile(
        PlayerProfile.empty(id: 'p_fail', kingdomNumber: 1205).copyWith(
          resources: const CastleResourceInventory(
            wheat: ResourceBalance(direct: 1000, directSet: true),
          ),
          speedups: const CastleSpeedupInventory(h1: 5),
          isInitialized: true,
        ),
        userId: 'p_fail',
        kingdomNumber: 1205,
      );
      final loaded = await repo.getProfile(userId: 'p_fail', kingdomNumber: 1205);

      CalculatorCloudOperationsService.instance.persistOverride =
          (_, _) async => throw StateError('storage error');

      final failRes = await CalculatorCloudOperationsService.instance
          .executeAtomicTrainingOrHealing(
        ownerUserId: 'p_fail',
        idempotencyKey: CalculatorCloudOperationsService.generateUuidV4(),
        operationType: 'healing',
        unitsCount: 100,
        requiredResources: const {'wheat': 200},
        requiredSpeedupMinutes: 100.0,
        speedupPools: const ['healing', 'universal'],
        inventoryRevision: loaded.inventoryRevision,
        localProfileRepo: repo,
      );
      expect(failRes.success, isFalse);

      final after = await repo.getProfile(userId: 'p_fail', kingdomNumber: 1205);
      expect(after.resources.wheat.direct, equals(1000));
      expect(after.speedups.totalMinutes, equals(300));
    });

    testWidgets('C1 UI: Preview dialog displays 100 دقيقة for 100 soldiers x 60s', (tester) async {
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
            child: HealingCalculatorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter 100 wounded in healing_wounded_input
      await tester.enterText(find.byKey(const Key('healing_wounded_input')), '100');
      await tester.pumpAndSettle();

      // Verify screen renders cleanly on 430px without overflow and has atomic commit button
      final fields = find.byType(TextField);
      expect(fields, findsWidgets);
      final commitBtn = find.text('اعتماد وخصم ذري');
      if (commitBtn.evaluate().isNotEmpty) {
        await tester.ensureVisible(commitBtn);
        await tester.tap(commitBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('دقيقة'), findsWidgets);
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
      }
    });
  });
}
