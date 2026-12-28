import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/calculators/services/calculator_cloud_operations_service.dart';
import 'package:intiqam_flutter/evolution/screens/published_tables_explorer_screen.dart';
import 'package:intiqam_flutter/evolution/services/owner_dynamic_tables_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 2: Multi-rate atomic calculation contract', () {
    test('rejects armored training and ineligible speedup pools', () async {
      final svc = CalculatorCloudOperationsService.instance;
      final resArmored = await svc.executeAtomicMultiRateCalculation(
        ownerUserId: 'u1',
        idempotencyKey: 'op-armored-1',
        operationType: 'training',
        items: [
          AtomicMultiRateItem(
            rateId: 'r1',
            rateVersionUtc: DateTime.utc(2026, 12, 28),
            troopKind: 'infantry',
            troopSubtype: 'مدرع',
            unitsCount: 1000,
          ),
        ],
      );
      expect(resArmored.success, isFalse);

      final resBoxesBlocked = await svc.executeAtomicMultiRateCalculation(
        ownerUserId: 'u1',
        idempotencyKey: 'op-boxes-blocked',
        operationType: 'healing',
        allowBoxes2h: false,
        speedupPools: const ['healing', 'boxes2h'],
        items: [
          AtomicMultiRateItem(
            rateId: 'r2',
            rateVersionUtc: DateTime.utc(2026, 12, 28),
            troopKind: 'infantry',
            troopSubtype: 'خارق 12',
            unitsCount: 1000,
          ),
        ],
      );
      expect(resBoxesBlocked.success, isFalse);
    });

    test('aggregates multiple items atomically and prevents double deduction', () async {
      final repo = LocalPlayerProfileRepository();
      await repo.saveProfile(
        PlayerProfile.empty().copyWith(
          id: 'u1',
          internalPlayerId: 'u1',
          castleName: 'قلعة الاختبار',
          isInitialized: true,
          resources: const CastleResourceInventory(
            wheat: ResourceBalance(direct: 1000, directSet: true),
            wood: ResourceBalance(direct: 1000, directSet: true),
          ),
          speedups: const CastleSpeedupInventory(
            h1: 10,
            boxes2h: 2,
          ),
        ),
        userId: 'u1',
      );

      final svc = CalculatorCloudOperationsService.instance;
      final items = [
        AtomicMultiRateItem(
          rateId: 'r1',
          rateVersionUtc: DateTime.utc(2026, 12, 28),
          troopKind: 'infantry',
          troopSubtype: 'خارق 12',
          unitsCount: 100,
          requiredResources: const {'wheat': 200, 'wood': 100},
          requiredSpeedupMinutes: 60,
        ),
        AtomicMultiRateItem(
          rateId: 'r2',
          rateVersionUtc: DateTime.utc(2026, 12, 28),
          troopKind: 'archers',
          troopSubtype: 'خارق 12',
          unitsCount: 50,
          requiredResources: const {'wheat': 150, 'wood': 50},
          requiredSpeedupMinutes: 30,
        ),
      ];

      final first = await svc.executeAtomicMultiRateCalculation(
        ownerUserId: 'u1',
        idempotencyKey: 'op-multi-001',
        operationType: 'training',
        items: items,
        localProfileRepo: repo,
      );
      expect(first.success, isTrue, reason: first.message);
      expect(first.idempotencyHit, isFalse);

      final second = await svc.executeAtomicMultiRateCalculation(
        ownerUserId: 'u1',
        idempotencyKey: 'op-multi-001',
        operationType: 'training',
        items: items,
        localProfileRepo: repo,
      );
      expect(second.success, isTrue);
      expect(second.idempotencyHit, isTrue);
    });
  });

  group('Phase 2: Castle Info & Evolution foundation', () {
    testWidgets('shows approved title and 4 publishers', (tester) async {
      final names = kInitialApprovedInfoSources.map((s) => s.name).toList();
      expect(names, ['هبوب النود', 'عيوش', 'أمولة', 'ملح']);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: PublishedTablesExplorerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('معلومات وتطوير القلعة'), findsOneWidget);
    });
  });
}
