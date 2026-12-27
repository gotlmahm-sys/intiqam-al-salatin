import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/models/troop_training_rate.dart';
import 'package:intiqam_flutter/calculators/screens/healing_calculator_screen.dart';
import 'package:intiqam_flutter/calculators/services/calculator_cloud_operations_service.dart';
import 'package:intiqam_flutter/calculators/training_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/resource_boxes_and_speedups.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 5: Training & Healing Calculators, Speedups, Boxes & Atomic Deduction', () {
    final svc = CalculatorCloudOperationsService.instance;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      svc.clearForTesting();
    });

    test('1. Cloud rates loader handles offline/absent rates gracefully without fake rates', () async {
      final res = await svc.loadCloudPlayerRates(userId: 'u_offline_1');
      expect(res.fromCloud, isFalse);
      expect(res.rates, isEmpty);
      expect(res.errorMessage, isNotNull);
    });

    test('2. SpeedupConverterEngine distribution across multiple queues never double-counts pieces', () {
      final allocations = svc.distributeSpeedupsAcrossQueues(
        availableSpeedupPieces: {
          'h8': 2, // 960 min
          'h1': 3, // 180 min
          'm15': 2, // 30 min
        },
        targets: const [
          SpeedupQueueTarget(label: 'تدريب المشاة', requiredMinutes: 600),
          SpeedupQueueTarget(label: 'علاج الجرحى', requiredMinutes: 600),
        ],
      );

      expect(allocations.length, 2);
      // Queue 1 gets h8 (480) + h1*2 (120) = 600 min
      expect(allocations[0].allocatedMinutes, 600);
      expect(allocations[0].remainingMinutes, 0);
      // Queue 2 gets remaining: h8 (480) + h1 (60) + m15*2 (30) = 570 min (remaining 30)
      expect(allocations[1].allocatedMinutes, 570);
      expect(allocations[1].remainingMinutes, 30);
    });

    test('3. Box opening suggestions use 1/1/6/24 factors and NEVER modify inventory', () {
      const boxes = DetailedResourceBoxes(
        safeBoxes: {
          'wheat': {1: 100},
          'iron': {1: 10},
        },
        unsafeBoxes: {
          'wheat': {1: 50},
          'silver': {1: 5},
        },
      );

      final suggestions = svc.suggestBoxOpeningForDeficit(
        deficits: {
          'wheat': 80, // factor 1 -> 50 unsafe + 30 safe
          'iron': 30, // factor 6 -> 5 safe
          'silver': 48, // factor 24 -> 2 unsafe
        },
        boxes: boxes,
      );

      expect(suggestions.length, 3);
      final wheat = suggestions.firstWhere((s) => s.resourceKey == 'wheat');
      expect(wheat.factor, 1);
      expect(wheat.suggestedUnsafeBoxes, 50);
      expect(wheat.suggestedSafeBoxes, 30);

      final iron = suggestions.firstWhere((s) => s.resourceKey == 'iron');
      expect(iron.factor, 6);
      expect(iron.suggestedSafeBoxes, 5);

      final silver = suggestions.firstWhere((s) => s.resourceKey == 'silver');
      expect(silver.factor, 24);
      expect(silver.suggestedUnsafeBoxes, 2);
    });

    test('4. Armored tier is excluded from trainable tiers and rejected by TrainingCalculatorEngine', () {
      expect(kTrainableArmyTiers.any((t) => t.key == 'armored'), isFalse);
      expect(
        () => TrainingCalculatorEngine.assertTrainableTier('armored'),
        throwsArgumentError,
      );
    });

    test('5. Atomic execution enforces sufficiency, idempotency_key, and armored guard', () async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'u_atomic_1');
      await repo.saveProfile(
        PlayerProfile.empty(id: 'c_1', kingdomNumber: 1205).copyWith(
          isInitialized: true,
          resources: const CastleResourceInventory(
            wheat: ResourceBalance(direct: 1000, bag: 500),
            wood: ResourceBalance(direct: 1000, bag: 0),
          ),
          speedups: const CastleSpeedupInventory(h1: 10), // 600 min
        ),
        userId: 'u_atomic_1',
      );

      // Armored rejected
      final armoredRes = await svc.executeAtomicTrainingOrHealing(
        ownerUserId: 'u_atomic_1',
        idempotencyKey: 'idem_armored',
        operationType: 'training',
        armyTier: 'armored',
        unitsCount: 100,
        requiredResources: const {'wheat': 100},
        requiredSpeedupMinutes: 10,
        localProfileRepo: repo,
      );
      expect(armoredRes.success, isFalse);

      // Insufficient resources rejected without deduction
      final insRes = await svc.executeAtomicTrainingOrHealing(
        ownerUserId: 'u_atomic_1',
        idempotencyKey: 'idem_insuf',
        operationType: 'training',
        armyTier: 'gilded',
        unitsCount: 100,
        requiredResources: const {'wheat': 99999},
        requiredSpeedupMinutes: 10,
        localProfileRepo: repo,
      );
      expect(insRes.success, isFalse);
      expect((await repo.getProfile(userId: 'u_atomic_1')).resources.wheat.total, 1500);

      // Valid commit succeeds and deducts once
      final ok1 = await svc.executeAtomicTrainingOrHealing(
        ownerUserId: 'u_atomic_1',
        idempotencyKey: 'idem_ok_1',
        operationType: 'training',
        armyTier: 'gilded',
        unitsCount: 100,
        requiredResources: const {'wheat': 400, 'wood': 200},
        requiredSpeedupMinutes: 60,
        localProfileRepo: repo,
      );
      expect(ok1.success, isTrue);
      expect(ok1.idempotencyHit, isFalse);
      final after1 = await repo.getProfile(userId: 'u_atomic_1');
      expect(after1.resources.wheat.total, 1100);
      expect(after1.resources.wood.total, 800);
      expect(after1.speedups.h1, 9);

      // Duplicate retry with same idempotencyKey returns idempotencyHit without second deduction
      final ok2 = await svc.executeAtomicTrainingOrHealing(
        ownerUserId: 'u_atomic_1',
        idempotencyKey: 'idem_ok_1',
        operationType: 'training',
        armyTier: 'gilded',
        unitsCount: 100,
        requiredResources: const {'wheat': 400, 'wood': 200},
        requiredSpeedupMinutes: 60,
        localProfileRepo: repo,
      );
      expect(ok2.success, isTrue);
      expect(ok2.idempotencyHit, isTrue);
      final after2 = await repo.getProfile(userId: 'u_atomic_1');
      expect(after2.resources.wheat.total, 1100);
      expect(after2.speedups.totalMinutes, 540);

      final partial = await svc.executeAtomicTrainingOrHealing(
        ownerUserId: 'u_atomic_1',
        idempotencyKey: 'idem_partial',
        operationType: 'healing',
        unitsCount: 1,
        requiredResources: const {},
        requiredSpeedupMinutes: 1.5,
        localProfileRepo: repo,
      );
      expect(partial.success, isTrue);
      final after3 = await repo.getProfile(userId: 'u_atomic_1');
      expect(after3.speedups.h1, 8);
      expect(after3.speedups.m1, 58);
      expect(after3.speedups.totalMinutes, 538);
    });

    testWidgets('6. TrainingCalculatorScreen hides armored option & HealingCalculatorScreen renders atomic commit', (tester) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TrainingCalculatorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('مدرع'), findsNothing);
      await tester.dragUntilVisible(
        find.byKey(const Key('training_pull_cloud_rates_btn')),
        find.byType(ListView).first,
        const Offset(0, -300),
      );
      expect(find.byKey(const Key('training_pull_cloud_rates_btn')), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HealingCalculatorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('healing_pull_cloud_rates_btn')), findsOneWidget);
      expect(find.byKey(const Key('commit_healing_atomic_btn')), findsOneWidget);
    });
  });
}
