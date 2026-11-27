import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/auth/services/login_rate_limiter_service.dart';

void main() {
  group('LoginRateLimiterService Tests (حد 10 محاولات/ساعة و 15/يوم)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('1. Initial state allows login with full attempt budget', () async {
      final prefs = await SharedPreferences.getInstance();
      final limiter = LoginRateLimiterService(prefs);

      final status = limiter.checkRateLimit('player@example.com');
      expect(status.isAllowed, isTrue);
      expect(status.remainingAttemptsThisHour, 10);
      expect(status.remainingAttemptsToday, 15);
      expect(status.message, isNull);
    });

    test('2. Records failed attempts and reduces remaining attempts', () async {
      final prefs = await SharedPreferences.getInstance();
      final limiter = LoginRateLimiterService(prefs);

      await limiter.recordAttempt('player@example.com', isSuccess: false);
      await limiter.recordAttempt('player@example.com', isSuccess: false);

      final status = limiter.checkRateLimit('player@example.com');
      expect(status.isAllowed, isTrue);
      expect(status.remainingAttemptsThisHour, 8);
      expect(status.remainingAttemptsToday, 13);
    });

    test('3. Enforces 10 attempts per hour limit strictly', () async {
      final prefs = await SharedPreferences.getInstance();
      final limiter = LoginRateLimiterService(prefs);

      for (int i = 0; i < 10; i++) {
        await limiter.recordAttempt('attacker@example.com', isSuccess: false);
      }

      final status = limiter.checkRateLimit('attacker@example.com');
      expect(status.isAllowed, isFalse);
      expect(status.remainingAttemptsThisHour, 0);
      expect(status.message, contains('10 محاولات في الساعة'));
      expect(status.retryAfter, isNotNull);
    });

    test('4. Enforces 15 attempts per day limit strictly', () async {
      final prefs = await SharedPreferences.getInstance();
      final limiter = LoginRateLimiterService(prefs);

      // نحاكي 15 محاولة موزعة على اليوم
      final now = DateTime.now().millisecondsSinceEpoch;
      // 9 محاولات قبل 3 ساعات، و 6 محاولات الآن (المجموع 15 في اليوم ولكن 6 في الساعة)
      final timestamps = <int>[];
      for (int i = 0; i < 9; i++) {
        timestamps.add(
          now - const Duration(hours: 3).inMilliseconds + i * 1000,
        );
      }
      for (int i = 0; i < 6; i++) {
        timestamps.add(
          now - const Duration(minutes: 5).inMilliseconds + i * 1000,
        );
      }

      // نحفظ السجل مباشرة لمحاكاة التوزيع الزمني
      await prefs.setString(
        'intiqam_login_attempts_attacker2@example.com',
        timestamps.toString(),
      );

      final status = limiter.checkRateLimit('attacker2@example.com');
      expect(status.isAllowed, isFalse);
      expect(status.remainingAttemptsToday, 0);
      expect(status.message, contains('15 محاولة في اليوم'));
    });

    test(
      '5. Successful login resets failed attempts for the account',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final limiter = LoginRateLimiterService(prefs);

        await limiter.recordAttempt('user@example.com', isSuccess: false);
        await limiter.recordAttempt('user@example.com', isSuccess: false);
        expect(
          limiter.checkRateLimit('user@example.com').remainingAttemptsThisHour,
          8,
        );

        // نجاح تسجيل الدخول
        await limiter.recordAttempt('user@example.com', isSuccess: true);
        expect(
          limiter.checkRateLimit('user@example.com').remainingAttemptsThisHour,
          10,
        );
        expect(
          limiter.checkRateLimit('user@example.com').remainingAttemptsToday,
          15,
        );
      },
    );

    test('6. Email normalization prevents evasion by case tampering', () async {
      final prefs = await SharedPreferences.getInstance();
      final limiter = LoginRateLimiterService(prefs);

      await limiter.recordAttempt('Player@Kingdom.COM', isSuccess: false);
      final status = limiter.checkRateLimit('player@kingdom.com');
      expect(status.remainingAttemptsThisHour, 9);
    });
  });
}
