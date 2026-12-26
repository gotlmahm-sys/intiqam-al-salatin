import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/war/models/rally_timer_model.dart';
import 'package:intiqam_flutter/war/services/unified_war_service.dart';
import 'package:intiqam_flutter/war/widgets/super_ability_timer_widget.dart';
import 'package:intiqam_flutter/war/widgets/war_march_countdown_widget.dart';

void main() {
  group(
    'RallyTimer Model & Countdown Tests (عداد الحشود التنازلي التكتيكي)',
    () {
      test('1. Initializes with default duration and idle state', () {
        final timer = RallyTimer(
          playerId: 'p1',
          playerName: 'قلعة الخصم 1',
          defaultDurationSeconds: 300,
          warningThresholdSeconds: 15,
        );

        expect(timer.remainingSeconds, 300);
        expect(timer.formattedTime, '05:00');
        expect(timer.state, RallyTimerState.idle);
        expect(timer.isInWarningZone, isFalse);
        expect(timer.isExpired, isFalse);
      });

      test(
        '2. Ticking down transitions from running to warning to expired',
        () {
          final timer = RallyTimer(
            playerId: 'p1',
            playerName: 'قلعة الخصم 1',
            defaultDurationSeconds: 20,
            warningThresholdSeconds: 10,
          );
          timer.start();
          expect(timer.state, RallyTimerState.running);

          // عد 10 ثواني ليصل لـ 10
          for (int i = 0; i < 10; i++) {
            timer.tick();
          }
          expect(timer.remainingSeconds, 10);
          expect(timer.isInWarningZone, isTrue);
          expect(timer.state, RallyTimerState.warning);
          expect(timer.formattedTime, '00:10');

          // عد 10 ثواني أخرى ليصل للصفر
          for (int i = 0; i < 10; i++) {
            timer.tick();
          }
          expect(timer.remainingSeconds, 0);
          expect(timer.isExpired, isTrue);
          expect(timer.state, RallyTimerState.expired);
          expect(timer.formattedTime, '00:00');
        },
      );

      test(
        '3. Dynamic adjustments with + and - buttons change remaining seconds',
        () {
          final timer = RallyTimer(
            playerId: 'p1',
            playerName: 'قلعة الخصم 1',
            defaultDurationSeconds: 120, // 2:00
            warningThresholdSeconds: 15,
          );
          timer.start();

          // إضافة 15 ثانية
          timer.adjustSeconds(15);
          expect(timer.remainingSeconds, 135);
          expect(timer.formattedTime, '02:15');

          // خصم 40 ثانية
          timer.adjustSeconds(-40);
          expect(timer.remainingSeconds, 95);
          expect(timer.formattedTime, '01:35');
        },
      );

      test(
        '4. Auto-renew resets countdown on expiration for cyclic rallies',
        () {
          final timer = RallyTimer(
            playerId: 'p1',
            playerName: 'قلعة الخصم 1',
            defaultDurationSeconds: 60,
            warningThresholdSeconds: 10,
            isAutoRenewing: true,
          );
          timer.start();

          for (int i = 0; i < 60; i++) {
            timer.tick();
          }

          // بعد انتهاء الـ 60 ثانية، يُعاد تعيينه تلقائياً
          expect(timer.remainingSeconds, 60);
          expect(timer.state, RallyTimerState.renewed);
        },
      );

      test(
        '5. RallyTimerSettings copyWith updates thresholds and settings',
        () {
          const settings = RallyTimerSettings(
            defaultDurationSeconds: 300,
            warningThresholdSeconds: 10,
          );

          final updated = settings.copyWith(
            warningThresholdSeconds: 20,
            defaultAdjustmentStep: 5,
          );

          expect(updated.warningThresholdSeconds, 20);
          expect(updated.defaultAdjustmentStep, 5);
          expect(updated.defaultDurationSeconds, 300);
        },
      );
    },
  );

  group('SuperAbilityEntry & Timer Widget Tests (سوبر تايمر - ساعة كاملة)', () {
    test('1. Initial state is inactive with 15 initial attributes', () {
      final entry = SuperAbilityEntry(
        playerId: 'player_1',
        playerName: 'بطل المملكة',
      );

      expect(entry.state, SuperAbilityState.inactive);
      expect(entry.remainingAttributes, 15);
      expect(entry.remainingSeconds, 0);
      expect(entry.formattedRemaining, '00:00');
    });

    test(
      '2. Activation starts 60-minute countdown and tracks remaining time',
      () {
        final entry = SuperAbilityEntry(
          playerId: 'player_1',
          playerName: 'بطل المملكة',
        );

        entry.activate();
        expect(entry.state, SuperAbilityState.active);
        expect(entry.remainingSeconds, inInclusiveRange(3598, 3600));
        expect(entry.formattedRemaining, isIn(['60:00', '59:59']));
      },
    );

    test('3. Attributes consumption depletes correctly', () {
      final entry = SuperAbilityEntry(
        playerId: 'player_1',
        playerName: 'بطل المملكة',
      );
      entry.activate();

      entry.useAttribute(5);
      expect(entry.remainingAttributes, 10);
      expect(entry.state, SuperAbilityState.active);

      entry.useAttribute(10);
      expect(entry.remainingAttributes, 0);
      expect(entry.state, SuperAbilityState.depleted);
    });
  });

  group('Unified WarMarchCountdownWidget Rally Tests', () {
    testWidgets('1. WarMarchCountdownWidget renders kingdom/opponent tabs & tactical filters', (
      tester,
    ) async {
      UnifiedWarService.instance.clearForTesting();
      await UnifiedWarService.instance.launchMarch(
        warId: 'war_test_1',
        kingdomNumber: 1205,
        senderUserId: 'opp_01',
        senderName: 'قلعة الخصم 1',
        targetName: 'عرش المملكة',
        marchType: WarMarchType.rally,
        duration: const Duration(minutes: 5),
        tacticalClassification: RallyTacticalClassification.defensePalace,
        isOpponentRally: true,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: WarMarchCountdownWidget(
                warId: 'war_test_1',
                kingdomNumber: 1205,
                currentUserId: 'coord_1',
                currentUserName: 'المنسق',
                isManager: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('المسيرات والحشود الحية'), findsOneWidget);
      expect(find.text('مملكتنا'), findsOneWidget);
      expect(find.text('الخصم'), findsOneWidget);
      expect(find.textContaining('قلعة الخصم 1'), findsOneWidget);
    });

    testWidgets('2. SuperAbilityTimerWidget renders and allows activation', (
      tester,
    ) async {
      final entry = SuperAbilityEntry(
        playerId: 'p1',
        playerName: 'سلطان الحرب',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SuperAbilityTimerWidget(
              entry: entry,
              canEdit: true,
              onActivate: () {
                entry.activate();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('سلطان الحرب'), findsOneWidget);
      expect(find.text('تفعيل السوبر'), findsOneWidget);

      await tester.tap(find.text('تفعيل السوبر'));
      await tester.pumpAndSettle();

      expect(entry.state, SuperAbilityState.active);
    });
  });
}
