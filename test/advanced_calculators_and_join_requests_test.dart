import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/auth/models/approval_models.dart';
import 'package:intiqam_flutter/auth/services/kingdom_approval_service.dart';
import 'package:intiqam_flutter/calculators/march_speedup_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/monster_energy_calculator_engine.dart';
import 'package:intiqam_flutter/calculators/screens/march_speedup_screen.dart';
import 'package:intiqam_flutter/calculators/screens/monster_energy_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    KingdomApprovalService.instance.clearForTesting();
  });

  group('March Speedup Calculator Engine & Screen Tests', () {
    test('1. 25% Boost reduces remaining seconds by 25% with whole-second rounding', () {
      expect(MarchSpeedupCalculatorEngine.apply25PercentBoost(100), 75);
      expect(
        MarchSpeedupCalculatorEngine.apply25PercentBoost(75),
        56,
      ); // 75 * 0.75 = 56.25 -> 56
      expect(MarchSpeedupCalculatorEngine.apply25PercentBoost(0), 0);
    });

    test(
      '2. 50% Boost cuts remaining seconds by half with whole-second rounding',
      () {
        expect(MarchSpeedupCalculatorEngine.apply50PercentBoost(100), 50);
        expect(MarchSpeedupCalculatorEngine.apply50PercentBoost(50), 25);
        expect(
          MarchSpeedupCalculatorEngine.apply50PercentBoost(25),
          13,
        ); // 25 * 0.5 = 12.5 -> 13
      },
    );

    test('3. Coordinate distance calculation calculates euclidean distance and march time with bonus', () {
      // Point (100, 100) to (103, 104) -> dx = 3, dy = 4 -> distance = 5
      final result = MarchSpeedupCalculatorEngine.calculateCoordinateMarch(
        x1: 100,
        y1: 100,
        x2: 103,
        y2: 104,
        secondsPerTile: 10.0,
        speedBonusPercent: 0.0,
      );
      expect(result.distance, 5.0);
      expect(result.marchDurationSeconds, 50); // 5 * 10 / 1.0 = 50

      // With 100% speed bonus (effective multiplier = 2.0)
      final bonusResult = MarchSpeedupCalculatorEngine.calculateCoordinateMarch(
        x1: 100,
        y1: 100,
        x2: 103,
        y2: 104,
        secondsPerTile: 10.0,
        speedBonusPercent: 100.0,
      );
      expect(bonusResult.marchDurationSeconds, 25); // 50 / 2.0 = 25
    });

    test('4. Duration formatting formats properly as HH:MM:SS', () {
      expect(MarchSpeedupCalculatorEngine.formatDuration(3665), '01:01:05');
      expect(MarchSpeedupCalculatorEngine.formatDuration(0), '00:00:00');
    });

    testWidgets(
      '5. MarchSpeedupScreen interactive 25% and 50% boosts update remaining time',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: MarchSpeedupScreen(isDarkMode: true)),
        );
        await tester.pumpAndSettle();

        // Enter 1 hour (3600 seconds)
        final hourField = find.widgetWithText(TextField, 'ساعات');
        expect(hourField, findsOneWidget);
        await tester.enterText(hourField, '1');
        await tester.pumpAndSettle();

        expect(find.text('01:00:00'), findsOneWidget);

        // Press 25% boost
        final boost25Btn = find.byKey(const Key('boost_25_btn'));
        expect(boost25Btn, findsOneWidget);
        await tester.tap(boost25Btn);
        await tester.pumpAndSettle();

        // 3600 * 0.75 = 2700s = 00:45:00
        expect(find.text('00:45:00'), findsOneWidget);

        // Press 50% boost
        final boost50Btn = find.byKey(const Key('boost_50_btn'));
        expect(boost50Btn, findsOneWidget);
        await tester.tap(boost50Btn);
        await tester.pumpAndSettle();

        // 2700 * 0.5 = 1350s = 00:22:30
        expect(find.text('00:22:30'), findsOneWidget);
      },
    );
  });

  group('Monster Energy Calculator Engine & Screen Tests', () {
    test('6. Monster energy calculation calculates stamina, attacks, and recovery duration', () {
      final res = MonsterEnergyCalculatorEngine.calculate(
        monsterLevel: 20,
        currentStamina: 100,
        staminaReductionPercent: 10,
        potion10Count: 2,
        potion50Count: 1,
        potion100Count: 0,
        targetXp: 10000,
      );

      // Level 20: base cost 15. With 10% reduction: 15 * 0.9 = 13.5 -> 14
      expect(res.baseStaminaPerMonster, 15);
      expect(res.effectiveStaminaPerMonster, 14);

      // Potions: 2*10 + 1*50 = 70. Total available = 100 + 70 = 170
      expect(res.potionsStamina, 70);
      expect(res.totalStaminaAvailable, 170);

      // Possible attacks = 170 ~/ 14 = 12 attacks
      expect(res.possibleAttacks, 12);
      expect(
        res.remainingStaminaAfterAttacks,
        170 - (12 * 14),
      ); // 170 - 168 = 2

      // Target XP > 0
      expect(res.attacksNeededForTargetXp > 0, isTrue);
      expect(res.staminaNeededForTargetXp > 0, isTrue);
    });

    testWidgets(
      '7. MonsterEnergyScreen renders sliders and input fields correctly',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: MonsterEnergyScreen(isDarkMode: true)),
        );
        await tester.pumpAndSettle();

        expect(find.text('حاسبة طاقة الوحوش والخبرة'), findsOneWidget);
        expect(find.text('المستوى 20'), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);
      },
    );
  });

  group('Kingdom Join Requests & Approval Service Tests', () {
    test('8. Submitting kingdom join request stores request and enforces rate limit', () async {
      final service = KingdomApprovalService.instance;

      final req = await service.submitJoinRequest(
        userId: 'usr-player-1',
        userEmail: 'player1@game.com',
        displayName: 'فارس الميدان',
        kingdomNumber: 1001,
        notes: 'طلب انضمام لتحالف المجد',
      );

      expect(req.id, isNotEmpty);
      expect(req.userId, 'usr-player-1');
      expect(req.kingdomNumber, 1001);
      expect(req.status, ApprovalStatus.pendingApproval);
      expect(service.cachedJoinRequests.length, 1);

      // Duplicate request rejection
      expect(
        () => service.submitJoinRequest(
          userId: 'usr-player-1',
          userEmail: 'player1@game.com',
          kingdomNumber: 1001,
        ),
        throwsA(isA<DuplicateApprovalRequestException>()),
      );
    });

    test(
      '9. Approving join request assigns role and marks request approved',
      () async {
        final service = KingdomApprovalService.instance;

        final req = await service.submitJoinRequest(
          userId: 'usr-player-2',
          userEmail: 'player2@game.com',
          kingdomNumber: 1001,
        );

        final approved = await service.approveJoinRequest(
          requestId: req.id,
          reviewerId: 'reviewer-coordinator-1',
          assignedRole: AppRole.externalPlayer,
        );

        expect(approved.status, ApprovalStatus.approved);
        expect(approved.assignedRole, AppRole.externalPlayer);
        expect(approved.reviewedBy, 'reviewer-coordinator-1');
        expect(approved.reviewedAt, isNotNull);
      },
    );

    test('10. Rejecting join request records reason and reviewer', () async {
      final service = KingdomApprovalService.instance;

      final req = await service.submitJoinRequest(
        userId: 'usr-player-3',
        userEmail: 'player3@game.com',
        kingdomNumber: 1001,
      );

      final rejected = await service.rejectJoinRequest(
        requestId: req.id,
        reviewerId: 'reviewer-kingdom-owner',
        reason: 'المملكة مكتملة حالياً',
      );

      expect(rejected.status, ApprovalStatus.rejected);
      expect(rejected.rejectionReason, 'المملكة مكتملة حالياً');
      expect(rejected.reviewedBy, 'reviewer-kingdom-owner');
    });
  });
}
