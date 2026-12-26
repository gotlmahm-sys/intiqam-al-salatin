import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/auth/models/approval_models.dart';
import 'package:intiqam_flutter/auth/services/kingdom_approval_service.dart';
import 'package:intiqam_flutter/calculators/march_speedup_calculator_engine.dart';

import 'package:intiqam_flutter/calculators/screens/march_speedup_screen.dart';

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
          12,
        ); // 25 * 0.5 = 12.5 -> floor 12
      },
    );

    test('3. Optimal plan calculates 50%-only, 25%-only, and optimal 50%+25% mix', () {
      // 600s -> target 60s
      final plan = MarchSpeedupCalculatorEngine.calculateOptimalPlan(
        currentSeconds: 600,
        targetSeconds: 60,
      );
      // 50%-only: 600 -> 300 -> 150 -> 75 -> 37 (4 clicks, CF-02 floor)
      expect(plan.clicks50Only, 4);
      expect(plan.finalSeconds50Only, 37);
      // 25%-only: 600 -> 450 -> 337 -> 252 -> 189 -> 141 -> 105 -> 78 -> 58 (8 clicks)
      expect(plan.clicks25Only, 8);
      expect(plan.finalSeconds25Only, 58);
      // Optimal mix reaches <= 60s with minimal waste (2s under CF-02 floor)
      expect(plan.mixFinalSeconds, lessThanOrEqualTo(60));
      expect(plan.mixWasteSeconds, 2);
    });

    test('4. Duration formatting formats properly as HH:MM:SS', () {
      expect(MarchSpeedupCalculatorEngine.formatDuration(3665), '01:01:05');
      expect(MarchSpeedupCalculatorEngine.formatDuration(0), '00:00:00');
    });

    testWidgets(
      '5. MarchSpeedupScreen renders direct time inputs without coordinates and shows optimal mix',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: MarchSpeedupScreen(
              isDarkMode: false,
              initialStock50: 2,
              initialStock25: 10,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('حساب من الإحداثيات (X, Y)'), findsNothing);
        expect(find.byKey(const Key('march_mode_forward_tab')), findsOneWidget);
        expect(find.byKey(const Key('march_mode_reverse_tab')), findsOneWidget);
        await tester.tap(find.byKey(const Key('march_mode_reverse_tab')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('march_plan_50_only')), findsOneWidget);
        expect(find.byKey(const Key('march_plan_25_only')), findsOneWidget);
        expect(find.byKey(const Key('march_plan_optimal_mix')), findsOneWidget);

        await tester.enterText(find.byKey(const Key('march_current_h')), '0');
        await tester.enterText(find.byKey(const Key('march_current_m')), '10');
        await tester.enterText(find.byKey(const Key('march_current_s')), '0');
        await tester.enterText(find.byKey(const Key('march_target_m')), '1');
        await tester.pumpAndSettle();

        expect(find.textContaining('4 ضغطة'), findsOneWidget);
        expect(find.textContaining('8 ضغطة'), findsOneWidget);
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
