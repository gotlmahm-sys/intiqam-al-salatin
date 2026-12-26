import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/account_manager_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  group('AccountManagerService & Multi-Account Persistence Tests', () {
    late AccountManagerService accountManager;
    late SupabaseAuthService authService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      accountManager = AccountManagerService();
      authService = SupabaseAuthService.instance;
      await accountManager.loadSavedAccounts();
      await accountManager.removeAllAccountsFromDevice();
    });

    tearDown(() async {
      await accountManager.removeAllAccountsFromDevice();
      await authService.setSessionForTesting(UserSessionState.empty());
    });

    test(
      '1. Saves multiple accounts and persists them to device storage',
      () async {
        const session1 = UserSessionState(
          userId: 'usr-1',
          email: 'commander1@game.com',
          displayName: 'القائد صقر',
          primaryRole: AppRole.kingdomOwner,
          accountStatus: AccountStatus.active,
          rawRoles: ['kingdom_owner'],
          isOwner: false,
        );

        const session2 = UserSessionState(
          userId: 'usr-2',
          email: 'scout@game.com',
          displayName: 'المستطلع فهد',
          primaryRole: AppRole.coordinator,
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
          isOwner: false,
        );

        await accountManager.saveAccount(
          session1,
          provider: AuthProviderType.emailPassword,
        );
        await accountManager.saveAccount(
          session2,
          provider: AuthProviderType.google,
        );

        final accounts = accountManager.savedAccounts;
        expect(accounts.length, 2);
        expect(
          accounts.any(
            (a) => a.userId == 'usr-1' && a.email == 'commander1@game.com',
          ),
          isTrue,
        );
        expect(
          accounts.any(
            (a) =>
                a.userId == 'usr-2' &&
                a.authProvider == AuthProviderType.google,
          ),
          isTrue,
        );
      },
    );

    test('2. Switching accounts updates current user and wipes old context without leaking', () async {
      const session1 = UserSessionState(
        userId: 'usr-owner',
        email: 'owner@system.com',
        displayName: 'المالك العام',
        primaryRole: AppRole.owner,
        accountStatus: AccountStatus.active,
        rawRoles: ['owner'],
        isOwner: true,
      );
      const session2 = UserSessionState(
        userId: 'usr-player',
        email: 'player@game.com',
        displayName: 'المحارب',
        primaryRole: AppRole.player,
        accountStatus: AccountStatus.active,
        rawRoles: ['player'],
        isOwner: false,
      );

      await accountManager.saveAccount(
        session1,
        provider: AuthProviderType.emailPassword,
      );
      await accountManager.saveAccount(
        session2,
        provider: AuthProviderType.apple,
      );

      // تبديل للحساب الأول
      await accountManager.switchToAccount('usr-owner');
      expect(accountManager.activeUserId, 'usr-owner');
      expect(authService.currentSession.userId, 'usr-owner');
      expect(authService.currentSession.primaryRole, AppRole.owner);

      // تبديل للحساب الثاني
      await accountManager.switchToAccount('usr-player');
      expect(accountManager.activeUserId, 'usr-player');
      expect(authService.currentSession.userId, 'usr-player');
      expect(authService.currentSession.primaryRole, AppRole.player);
      // التأكد من عدم بقاء بريد أو صلاحيات الحساب القديم
      expect(authService.currentSession.email, 'player@game.com');
    });

    test(
      '3. Removing single account from device does NOT wipe all other accounts',
      () async {
        const sessionA = UserSessionState(
          userId: 'usr-a',
          email: 'a@game.com',
          displayName: 'حساب أ',
          primaryRole: AppRole.player,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          isOwner: false,
        );
        const sessionB = UserSessionState(
          userId: 'usr-b',
          email: 'b@game.com',
          displayName: 'حساب ب',
          primaryRole: AppRole.player,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          isOwner: false,
        );

        await accountManager.saveAccount(
          sessionA,
          provider: AuthProviderType.phone,
        );
        await accountManager.saveAccount(
          sessionB,
          provider: AuthProviderType.emailPassword,
        );

        await accountManager.removeAccount('usr-a');

        final remaining = accountManager.savedAccounts;
        expect(remaining.length, 1);
        expect(remaining.first.userId, 'usr-b');
      },
    );

    test('4. Remove all accounts clears device storage completely', () async {
      await accountManager.saveAccount(
        const UserSessionState(
          userId: 'usr-x',
          email: 'x@game.com',
          primaryRole: AppRole.player,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );
      await accountManager.removeAllAccountsFromDevice();
      final list = accountManager.savedAccounts;
      expect(list.isEmpty, isTrue);
      expect(accountManager.activeUserId, isNull);
    });
  });

  group('SessionLifecycleService & 12-Hour Refresh Tests', () {
    late SessionLifecycleService sessionLifecycle;
    late SupabaseAuthService authService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SessionLifecycleService.resetForTesting();
      sessionLifecycle = SessionLifecycleService.instance;
      authService = SupabaseAuthService.instance;
      await sessionLifecycle.init();
    });

    tearDown(() {
      SessionLifecycleService.resetForTesting();
    });

    test(
      '5. Session lifecycle defaults to 12 hours and is configurable',
      () async {
        expect(sessionLifecycle.refreshInterval.inHours, 12);

        await sessionLifecycle.setRefreshInterval(const Duration(hours: 6));
        expect(sessionLifecycle.refreshInterval.inHours, 6);
      },
    );

    test(
      '6. Concurrent silent refreshes are protected by mutex without colliding',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr-refresh-test',
            email: 'soldier@game.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
          ),
        );

        expect(sessionLifecycle.isRefreshing, isFalse);

        // تشغيل تجديدين صامتين بالتوازي
        final future1 = sessionLifecycle.performSilentRefresh();
        final future2 = sessionLifecycle.performSilentRefresh();

        final results = await Future.wait([future1, future2]);
        // أحدهما ينفذ والآخر يرصد وجود تجديد نشط (refreshing)
        expect(results.contains(SessionHealthStatus.valid), isTrue);
        expect(results.contains(SessionHealthStatus.refreshing), isTrue);
        expect(sessionLifecycle.isRefreshing, isFalse);
      },
    );
  });

  group('Multi-Provider Auth & Linking Tests in SupabaseAuthService', () {
    late SupabaseAuthService authService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SupabaseAuthService.allowOfflineMockForTesting = true;
      authService = SupabaseAuthService.instance;
      await authService.setSessionForTesting(UserSessionState.empty());
    });

    tearDown(() {
      SupabaseAuthService.allowOfflineMockForTesting = false;
    });

    test(
      '7. Phone OTP sign-in creates session without generating fake emails',
      () async {
        final state = await authService.verifyPhoneOtp(
          phone: '+966500000000',
          token: '123456',
        );

        expect(state.isAuthenticated, isTrue);
        expect(state.phoneNumber, '+966500000000');
        // لا ننشئ بريد وهمي للمستخدم الذي يدخل برقم الهاتف
        expect(state.email, '');
        expect(state.linkedProviders.contains('phone'), isTrue);
      },
    );

    test(
      '8. Linking and unlinking providers guards against orphaning account',
      () async {
        await authService.setSessionForTesting(
          const UserSessionState(
            userId: 'usr-link-test',
            email: 'soldier@game.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.player,
            rawRoles: ['player'],
            isOwner: false,
            linkedProviders: ['email_password'],
          ),
        );

        // ربط حساب Google
        final linkGoogle = await authService.linkProvider('google');
        expect(linkGoogle, isTrue);
        expect(
          authService.currentSession.linkedProviders.contains('google'),
          isTrue,
        );

        // فك ارتباط البريد طالما يوجد مزود آخر
        final unlinkEmail = await authService.unlinkProvider('email_password');
        expect(unlinkEmail, isTrue);
        expect(
          authService.currentSession.linkedProviders.contains('email_password'),
          isFalse,
        );

        // محاولة فك ارتباط المزود الأخير الوحيد يجب أن ترفض لحماية الحساب من الضياع
        expect(
          () => authService.unlinkProvider('google'),
          throwsA(isA<Exception>()),
        );
        expect(
          authService.currentSession.linkedProviders.contains('google'),
          isTrue,
        );
      },
    );
  });
}
