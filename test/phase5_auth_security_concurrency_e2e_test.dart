import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/auth/services/login_rate_limiter_service.dart';
import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/auth/widgets/auth_gate.dart';
import 'package:intiqam_flutter/core/errors/optimistic_lock_exception.dart';
import 'package:intiqam_flutter/core/services/bootstrap_context_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Phase 5: Auth, Progressive Rate Limit, Sessions & Concurrency', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SessionLifecycleService.resetForTesting();
      BootstrapContextService.instance.resetForTesting();
    });

    tearDown(() {
      SessionLifecycleService.instance.cancelTimer();
    });

    test('1. Password policy allows special characters and rejects < 6 chars', () {
      expect(SupabaseAuthService.validatePasswordPolicy('12345'), isNotNull);
      expect(
        SupabaseAuthService.validatePasswordPolicy('Abc!@#\$%^&*()_+-=123'),
        isNull,
      );
      expect(
        SupabaseAuthService.validatePasswordPolicy('P@ssw0rd!2026'),
        isNull,
      );
    });

    test('2. Progressive rate limiting escalates wait time after 10 failures', () async {
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(0), 0);
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(9), 0);
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(10), 60);
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(11), 60);
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(12), 300);
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(14), 900);
      expect(LoginRateLimiterService.progressiveWaitSecondsForAttempts(15), 3600);

      final prefs = await SharedPreferences.getInstance();
      final limiter = LoginRateLimiterService(prefs);
      for (int i = 0; i < 10; i++) {
        await limiter.recordServerAttempt(
          'brute@kingdom.test',
          isSuccess: false,
        );
      }
      final status = await limiter.checkServerRateLimit('brute@kingdom.test');
      expect(status.isAllowed, isFalse);
      expect(status.remainingAttemptsThisHour, 0);
    });

    test('3. Password reset validates empty input without account enumeration', () async {
      await expectLater(
        () => SupabaseAuthService.instance.sendPasswordResetEmail('   '),
        throwsA(isA<Exception>()),
      );
    });

    test('4. OAuth Google/Apple do NOT fall back to mock login in production mode', () async {
      await expectLater(
        () => SupabaseAuthService.instance.signInWithGoogle(),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        () => SupabaseAuthService.instance.signInWithApple(),
        throwsA(isA<Exception>()),
      );
    });

    test('5. Multi-session token tracking, revocation, and 12h expiry check', () async {
      final lifecycle = SessionLifecycleService.instance;
      expect(lifecycle.refreshInterval, const Duration(hours: 12));

      final tokenDeviceA = await lifecycle.issueActiveSessionToken('user-1');
      expect(
        await lifecycle.verifySessionTokenValidity('user-1', tokenDeviceA),
        isTrue,
      );

      // Simulate newer login from Device B
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final tokenDeviceB = await lifecycle.issueActiveSessionToken('user-1');
      expect(tokenDeviceB, isNot(equals(tokenDeviceA)));

      // Device A token is now invalidated by Device B
      expect(
        await lifecycle.verifySessionTokenValidity('user-1', tokenDeviceA),
        isFalse,
      );
      expect(
        await lifecycle.verifySessionTokenValidity('user-1', tokenDeviceB),
        isTrue,
      );
    });

    test('6. Optimistic concurrency conflict exception preserves revision details', () {
      int serverRevision = 4;

      void saveFromDevice({
        required String deviceName,
        required int expectedRevision,
      }) {
        if (expectedRevision != serverRevision) {
          throw OptimisticLockConflictException(
            message: 'تعارض تعديل متزامن من $deviceName',
            recordId: 'war-record-1',
            entityType: 'war_record',
            currentRevision: serverRevision,
            attemptedRevision: expectedRevision,
            attemptedAtUtc: DateTime.now().toUtc(),
          );
        }
        serverRevision++;
      }

      // Device 1 & 2 both read revision 4; Device 1 saves first -> v5
      saveFromDevice(deviceName: 'Device 1', expectedRevision: 4);
      expect(serverRevision, 5);

      // Device 2 tries to save with stale revision 4 -> rejected
      expect(
        () => saveFromDevice(deviceName: 'Device 2', expectedRevision: 4),
        throwsA(
          isA<OptimisticLockConflictException>()
              .having((e) => e.currentRevision, 'currentRevision', 5)
              .having((e) => e.attemptedRevision, 'attemptedRevision', 4),
        ),
      );
    });

    test('7. BootstrapContextService deduplicates concurrent calls and caches by TTL', () async {
      final svc = BootstrapContextService.instance;
      final results = await Future.wait([
        svc.getBootstrapContext(),
        svc.getBootstrapContext(),
        svc.getBootstrapContext(),
      ]);
      expect(results.length, 3);
      expect(svc.networkCallCountForTesting, 1);

      // Subsequent call within TTL uses cache
      await svc.getBootstrapContext();
      expect(svc.networkCallCountForTesting, 1);
    });

    testWidgets('8. AuthGate renders SupabaseAuthScreen when unauthenticated in prod mode', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AuthGate(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.byType(SupabaseAuthScreen), findsOneWidget);
    });

    test('9. Phase 2, 4, and 5 SQL migrations exist with RLS and SECURITY DEFINER hardening', () {
      final m1 = File(
        'supabase/migrations/20261225000001_phase2_identity_shield_consent_rls_audit.sql',
      );
      final m2 = File(
        'supabase/migrations/20261225000002_phase4_war_post_feedback_march_audit_and_shield_rls.sql',
      );
      final m3 = File(
        'supabase/migrations/20261225000003_phase5_server_rate_limit_sessions_concurrency.sql',
      );

      expect(m1.existsSync(), isTrue);
      expect(m2.existsSync(), isTrue);
      expect(m3.existsSync(), isTrue);

      final s1 = m1.readAsStringSync();
      final s2 = m2.readAsStringSync();
      final s3 = m3.readAsStringSync();

      expect(s1, contains('ENABLE ROW LEVEL SECURITY'));
      expect(s1, contains('phase2_player_castles_owner_isolation'));
      expect(s2, contains('ENABLE ROW LEVEL SECURITY'));
      expect(s2, contains('WITH (security_invoker = true)'));
      expect(s3, contains('auth_login_rate_limits'));
      expect(s3, contains('check_login_rate_limit'));
      expect(s3, contains('record_login_attempt'));
      expect(s3, contains('user_sessions_registry'));
      expect(s3, contains('revoke_user_session'));
      expect(s3, contains('SECURITY DEFINER'));
    });

    test('10. Authoritative role never elevates from SharedPreferences outside LOCAL_DEV_PREVIEW', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_rbac_current_role', 'owner');
      final role = await SupabaseAuthService.instance.getEffectiveRole();
      expect(role, AppRole.player);
    });
  });
}
