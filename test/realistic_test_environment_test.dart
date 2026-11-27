import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/account_manager_service.dart';
import 'package:intiqam_flutter/core/services/realistic_test_environment_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/calculators/models/troop_training_rate.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('RealisticTestEnvironmentService - Seeding & Structure', () {
    test('seeds 7 accounts, Kingdom #999, armies, inventories, training rates, and 3 wars', () async {
      final service = RealisticTestEnvironmentService.instance;
      await service.seedRealisticTestEnvironment();

      expect(await service.isTestEnvironmentSeeded(), isTrue);

      // 1. فحص الحسابات السبعة المحفوظة
      await AccountManagerService.instance.loadSavedAccounts();
      final accounts = AccountManagerService.instance.savedAccounts;
      expect(accounts.length, greaterThanOrEqualTo(7));

      final ownerAcc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_owner_sys',
      );
      expect(ownerAcc.primaryRole, equals(AppRole.owner));

      final kingdomOwnerAcc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_ko_999',
      );
      expect(kingdomOwnerAcc.primaryRole, equals(AppRole.kingdomOwner));

      final coordAcc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_coord_999',
      );
      expect(coordAcc.primaryRole, equals(AppRole.coordinator));

      final assistantAcc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_assistant_999',
      );
      expect(assistantAcc.primaryRole, equals(AppRole.assistantCoordinator));

      final p1Acc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_player1_999',
      );
      expect(p1Acc.primaryRole, equals(AppRole.player));

      final p2Acc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_player2_999',
      );
      expect(p2Acc.primaryRole, equals(AppRole.player));

      final p3Acc = accounts.firstWhere(
        (a) => a.userId == 'usr_test_player3_999',
      );
      expect(p3Acc.primaryRole, equals(AppRole.player));

      // 2. فحص الجيوش الثلاثة وتنوعها
      final prefs = await SharedPreferences.getInstance();
      final scope = StorageScopeResolver();
      final p1Key = scope.buildKingdomKey(
        'player_profile_v1',
        kingdomNumber: 999,
        overrideUserId: 'usr_test_player1_999',
      );
      final p2Key = scope.buildKingdomKey(
        'player_profile_v1',
        kingdomNumber: 999,
        overrideUserId: 'usr_test_player2_999',
      );
      final p3Key = scope.buildKingdomKey(
        'player_profile_v1',
        kingdomNumber: 999,
        overrideUserId: 'usr_test_player3_999',
      );

      expect(prefs.containsKey(p1Key), isTrue);
      expect(prefs.containsKey(p2Key), isTrue);
      expect(prefs.containsKey(p3Key), isTrue);

      final p1Str = prefs.getString(p1Key)!;
      final p2Str = prefs.getString(p2Key)!;
      final p3Str = prefs.getString(p3Key)!;

      final prof1 = PlayerProfile.fromMap(
        jsonDecode(p1Str) as Map<String, dynamic>,
      );
      final prof2 = PlayerProfile.fromMap(
        jsonDecode(p2Str) as Map<String, dynamic>,
      );
      final prof3 = PlayerProfile.fromMap(
        jsonDecode(p3Str) as Map<String, dynamic>,
      );

      expect(prof1.troops.totalTroops, equals(1400000)); // جيش كبير 1.4M
      expect(prof2.troops.totalTroops, equals(600000)); // جيش متوسط 600K
      expect(prof3.troops.totalTroops, equals(200000)); // جيش أصغر 200K

      // 3. فحص معدلات التدريب
      final rateRepo = TrainingRatesRepository(
        scopedUserId: 'usr_test_player1_999',
      );
      final rates = await rateRepo.getSavedRates();
      expect(rates.any((r) => r.name.contains('تدريب حشود النخبة')), isTrue);
      expect(rates.any((r) => r.name.contains('تدريب سريع للمشاة')), isTrue);

      // 4. فحص الحروب الثلاثة في مستودع الحروب
      final warRepo = LocalWarRepository();
      final wars = await warRepo.getWars(
        userId: 'usr_test_coord_999',
        kingdomNumber: 999,
      );
      expect(wars.length, equals(3));

      // الحرب الأولى: نشطة/جارية وغير مسواة
      final ongoing = wars.firstWhere((w) => w.id == 'war_test_999_ongoing');
      expect(ongoing.status, equals(WarStatus.active));
      expect(ongoing.isSettled, isFalse);
      final ongoingSettlement = await warRepo.getWarSettlement(
        'war_test_999_ongoing',
        userId: 'usr_test_coord_999',
        kingdomNumber: 999,
      );
      expect(ongoingSettlement, isNull);

      // الحرب الثانية: مكتملة ومسواة
      final completed = wars.firstWhere(
        (w) => w.id == 'war_test_999_completed',
      );
      expect(completed.status, equals(WarStatus.finished));
      expect(completed.isSettled, isTrue);
      final completedSettlement = await warRepo.getWarSettlement(
        'war_test_999_completed',
        userId: 'usr_test_coord_999',
        kingdomNumber: 999,
      );
      expect(completedSettlement, isNotNull);
      expect(
        completedSettlement!.settledBy,
        equals('test.coordinator@kingdom999.test'),
      );

      // الحرب الثالثة: مؤرشفة
      final archived = wars.firstWhere((w) => w.id == 'war_test_999_defense');
      expect(archived.status, equals(WarStatus.archived));
    });

    test(
      'authenticates test account with email and default password',
      () async {
        final auth = SupabaseAuthService.instance;

        // تجربة كلمة مرور خاطئة
        expect(
          () => auth.signInWithPassword(
            email: 'test.coordinator@kingdom999.test',
            password: 'WrongPassword!',
          ),
          throwsA(isA<Exception>()),
        );

        // تجربة كلمة المرور الصحيحة
        final session = await auth.signInWithPassword(
          email: 'test.coordinator@kingdom999.test',
          password: RealisticTestEnvironmentService.defaultTestPassword,
        );

        expect(session.isAuthenticated, isTrue);
        expect(session.userId, equals('usr_test_coord_999'));
        expect(session.primaryRole, equals(AppRole.coordinator));
        expect(session.accountStatus, equals(AccountStatus.active));
      },
    );

    test('preserves base army independence from war losses', () async {
      final service = RealisticTestEnvironmentService.instance;
      await service.seedRealisticTestEnvironment();

      final prefs = await SharedPreferences.getInstance();
      final scope = StorageScopeResolver();
      final p1Key = scope.buildKingdomKey(
        'player_profile_v1',
        kingdomNumber: 999,
        overrideUserId: 'usr_test_player1_999',
      );
      final rawArmyBefore = prefs.getString(p1Key)!;

      // فحص بيانات الحرب المسواة
      final warRepo = LocalWarRepository();
      final wars = await warRepo.getWars(
        userId: 'usr_test_coord_999',
        kingdomNumber: 999,
      );
      final completedWar = wars.firstWhere(
        (w) => w.id == 'war_test_999_completed',
      );

      expect(completedWar.isSettled, isTrue);
      final settlement = await warRepo.getWarSettlement(
        'war_test_999_completed',
        userId: 'usr_test_coord_999',
        kingdomNumber: 999,
      );
      expect(settlement, isNotNull);

      // التأكد التام من أن ملف اللاعب وجيشه الأساسي لم يمسه أي تغيير بسبب الخسائر
      final rawArmyAfter = prefs.getString(p1Key)!;
      expect(rawArmyAfter, equals(rawArmyBefore));
    });
  });

  group('RealisticTestEnvironmentService - Isolation & Clean-up', () {
    test(
      'dry-run preview correctly lists test batch and touches 0 real accounts',
      () async {
        final service = RealisticTestEnvironmentService.instance;
        await service.seedRealisticTestEnvironment();

        // إضافة حساب حقيقي في التخزين
        final realSession = const UserSessionState(
          userId: 'usr_real_user_123',
          email: 'real.user@domain.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );
        await AccountManagerService.instance.saveAccount(realSession);

        final summary = await service.previewCleanup();

        expect(
          summary.batchId,
          equals(RealisticTestEnvironmentService.batchId),
        );
        expect(summary.accountsCount, equals(7));
        expect(summary.storageKeysCount, greaterThan(0));

        // التأكد أن مفاتيح الحساب الحقيقي ليست ضمن قائمة الحذف
        expect(
          summary.storageKeys.any((k) => k.contains('usr_real_user_123')),
          isFalse,
        );
      },
    );

    test('cleanup removes only test data with explicit confirmation and preserves real data', () async {
      final service = RealisticTestEnvironmentService.instance;
      await service.seedRealisticTestEnvironment();

      // إضافة حساب حقيقي
      final realSession = const UserSessionState(
        userId: 'usr_real_user_99999',
        email: 'owner@realcompany.com',
        accountStatus: AccountStatus.active,
        rawRoles: ['owner'],
        primaryRole: AppRole.owner,
        isOwner: true,
      );
      await AccountManagerService.instance.saveAccount(realSession);

      // 1. محاولة الحذف بدون تأكيد صريح
      expect(
        () => service.cleanupTestEnvironment(confirm: false),
        throwsA(isA<Exception>()),
      );

      // 2. الحذف مع التأكيد الصريح
      final result = await service.cleanupTestEnvironment(confirm: true);
      expect(result.batchId, equals(RealisticTestEnvironmentService.batchId));
      expect(result.removedAccountsCount, equals(7));
      expect(result.deletedKeysCount, greaterThan(0));

      // التحقق من زوال بيئة الاختبار
      expect(await service.isTestEnvironmentSeeded(), isFalse);

      // التأكد التام من بقاء الحساب الحقيقي سليماً دون مساس
      await AccountManagerService.instance.loadSavedAccounts();
      final remainingAccounts = AccountManagerService.instance.savedAccounts;
      expect(
        remainingAccounts.any((a) => a.userId == 'usr_real_user_99999'),
        isTrue,
      );
      expect(
        remainingAccounts.any((a) => a.userId.startsWith('usr_test_')),
        isFalse,
      );
    });
  });
}
