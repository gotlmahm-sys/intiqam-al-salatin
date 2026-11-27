import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
    'REQ-36: Single-Session Enforcement & Concurrent Session Lifecycle Tests',
    () {
      late SupabaseAuthService authService;
      late SessionLifecycleService lifecycleService;

      setUp(() async {
        SharedPreferences.setMockInitialValues({});
        authService = SupabaseAuthService.instance;
        lifecycleService = SessionLifecycleService(authService: authService);
      });

      tearDown(() async {
        await authService.setSessionForTesting(UserSessionState.empty());
        lifecycleService.cancelTimer();
      });

      test(
        '1. Issues unique active session token on login and verifies validity',
        () async {
          const user = 'user_player_concurrent_1';
          final token = await lifecycleService.issueActiveSessionToken(user);

          expect(token, startsWith('sess_'));

          final isValid = await lifecycleService.verifySessionTokenValidity(
            user,
            token,
          );
          expect(isValid, isTrue);
        },
      );

      test('2. Invalidation: Registering a newer session token marks the older token invalid', () async {
        const user = 'user_player_concurrent_2';
        final oldToken = await lifecycleService.issueActiveSessionToken(user);

        // تأخير بسيط لمحاكاة تسجيل دخول من جهاز آخر
        await Future.delayed(const Duration(milliseconds: 5));
        final newToken = await lifecycleService.issueActiveSessionToken(user);

        expect(newToken, isNot(equals(oldToken)));

        // التحقق من أن الرمز القديم أصبح غير صالح
        final isOldValid = await lifecycleService.verifySessionTokenValidity(
          user,
          oldToken,
        );
        expect(isOldValid, isFalse);

        // الرمز الجديد صالح
        final isNewValid = await lifecycleService.verifySessionTokenValidity(
          user,
          newToken,
        );
        expect(isNewValid, isTrue);
      });

      test('3. Termination: Terminating concurrent session invalidates current session state', () async {
        const user = 'user_player_concurrent_3';
        final token = await lifecycleService.issueActiveSessionToken(user);

        await authService.setSessionForTesting(
          const UserSessionState(
            userId: user,
            email: 'concurrent@intiqam.com',
            accountStatus: AccountStatus.active,
            rawRoles: ['player'],
            primaryRole: AppRole.player,
            isOwner: false,
          ).copyWith(sessionToken: token),
        );

        expect(authService.isAuthenticated, isTrue);

        // محاكاة إشعار سحابي/محلي بوجود جلسة أحدث
        await lifecycleService.terminateConcurrentSession(user);

        // الجلسة الحالية أصبحت غير مصادقة
        expect(
          authService.currentSession.isTerminatedByConcurrentLogin,
          isTrue,
        );
        expect(authService.isAuthenticated, isFalse);
      });

      test(
        '4. SignOut clears session and unsets active authentication state',
        () async {
          await authService.setSessionForTesting(
            const UserSessionState(
              userId: 'user_signout_test',
              email: 'signout@intiqam.com',
              accountStatus: AccountStatus.active,
              rawRoles: ['player'],
              primaryRole: AppRole.player,
              isOwner: false,
            ),
          );

          expect(authService.isAuthenticated, isTrue);
          await authService.signOut();

          expect(authService.isAuthenticated, isFalse);
          expect(authService.currentSession.userId, isEmpty);
        },
      );
    },
  );
}
