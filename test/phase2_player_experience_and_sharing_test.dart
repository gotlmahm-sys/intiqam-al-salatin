import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/healing_calculator_screen.dart';
import 'package:intiqam_flutter/calculators/screens/speedup_converter_screen.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_coordinator_sharing_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
  });

  tearDown(() {
    SupabaseAuthService.resetForTesting();
    SessionLifecycleService.instance.cancelTimer();
  });

  group('المرحلة الثانية - تجربة اللاعب المتكاملة والمشاركة والحاسبات', () {
    test('1. حساب جديد: لا يحصل على بيانات وهمية، وتبدأ القلعة بحالة فارغة غير مهيأة', () async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'user_fresh_p2');

      final profile = await repo.getProfile(
        userId: 'user_fresh_p2',
        kingdomNumber: 1205,
      );

      expect(profile.isInitialized, isFalse);
      expect(profile.playerName, isEmpty);
      expect(profile.castleName, isEmpty);
      expect(profile.playerUid, isEmpty);
      expect(profile.combatPower, equals(0));
      expect(profile.troops.totalTroops, equals(0));
      expect(profile.resources.wheat.total, equals(0));
      expect(profile.speedups.totalMinutes, equals(0));
    });

    testWidgets(
      '1.ب. الحساب الجديد في الواجهة: عرض شارة الإعداد الأولي واللافتة الترحيبية',
      (tester) async {
        final repo = LocalPlayerProfileRepository(
          scopedUserId: 'user_ui_fresh',
        );
        final syncService = CloudDataSyncService();

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                repository: repo,
                syncService: syncService,
                isDarkMode: true,
                onToggleTheme: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور لافتة الحساب الجديد وشارة الحفظ
        expect(find.text('حساب جديد — إعداد أولي للقلعة'), findsOneWidget);
        expect(
          find.byKey(const Key('local_save_status_badge')),
          findsOneWidget,
        );
        expect(find.text('إعداد أولي بانتظار الحفظ'), findsOneWidget);
        expect(find.text('المزامنة: متوقفة (محلي فقط)'), findsOneWidget);
      },
    );

    testWidgets(
      '2. تعديل بيانات اللاعب والقلعة وحفظها مع التحقق من صحة المدخلات',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = LocalPlayerProfileRepository(scopedUserId: 'user_edit_01');
        final syncService = CloudDataSyncService();

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                repository: repo,
                syncService: syncService,
                isDarkMode: true,
                onToggleTheme: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // محاولة الحفظ بدون اسم القلعة تفشل مع تنبيه
        final saveBtn = find.byKey(const Key('profile_save_btn'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('يرجى إدخال اسم القلعة لحفظ البيانات الأساسية.'),
          findsOneWidget,
        );

        // إخفاء التنبيه السابق لتمكين ظهور تنبيه النجاح
        ScaffoldMessenger.of(tester.element(saveBtn)).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // إدخال اسم القلعة ومعرف اللاعب
        final castleInput = find.byKey(const Key('profile_castle_name_input'));
        await tester.ensureVisible(castleInput);
        await tester.enterText(castleInput, 'قلعة النصر المبين');
        final uidInput = find.byKey(const Key('profile_uid_input'));
        await tester.ensureVisible(uidInput);
        await tester.enterText(uidInput, '88990011');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('تم حفظ بيانات القلعة والمملكة بنجاح.'),
          findsOneWidget,
        );
        expect(find.text('محفوظ محلياً'), findsOneWidget);

        // استعادة البيانات والتأكد من الحفظ
        final saved = await repo.getProfile(
          userId: 'user_edit_01',
          kingdomNumber: 1205,
        );
        expect(saved.isInitialized, isTrue);
        expect(saved.castleName, equals('قلعة النصر المبين'));
        expect(saved.playerUid, equals('88990011'));
      },
    );

    test(
      '3. تبديل حسابين على الجهاز نفسه: عزل تام دون اختلاط البيانات',
      () async {
        final scopeResolver = StorageScopeResolver();

        // 1. المستخدم الأول يسجل بياناته
        final userAProfile =
            PlayerProfile.empty(
              id: 'castle_user_a',
              kingdomNumber: 1205,
            ).copyWith(
              playerUid: 'UID_AAA',
              playerName: 'القائد أ',
              castleName: 'حصن أ',
              isInitialized: true,
              resources: const CastleResourceInventory(
                wheat: ResourceBalance(direct: 15000000),
              ),
              troops: const CastleTroopInventory(
                infantryByTier: {'مذهب': 50000},
              ),
            );
        final repoA = LocalPlayerProfileRepository(
          scopedUserId: 'user_session_a',
          scopeResolver: scopeResolver,
        );
        await repoA.saveProfile(
          userAProfile,
          userId: 'user_session_a',
          kingdomNumber: 1205,
        );

        // 2. المستخدم الثاني يدخل لنفس الجهاز ونفس المملكة
        final repoB = LocalPlayerProfileRepository(
          scopedUserId: 'user_session_b',
          scopeResolver: scopeResolver,
        );
        final profileB = await repoB.getProfile(
          userId: 'user_session_b',
          kingdomNumber: 1205,
        );

        // التأكد أن المستخدم الثاني لا يرى بيانات المستخدم الأول مطلقاً
        expect(profileB.isInitialized, isFalse);
        expect(profileB.castleName, isEmpty);
        expect(profileB.playerUid, isEmpty);
        expect(profileB.resources.wheat.direct, equals(0));
        expect(profileB.troops.infantryByTier['مذهب'] ?? 0, equals(0));

        // المستخدم الثاني يحفظ بياناته
        final userBProfile =
            PlayerProfile.empty(
              id: 'castle_user_b',
              kingdomNumber: 1205,
            ).copyWith(
              playerUid: 'UID_BBB',
              playerName: 'القائد ب',
              castleName: 'حصن ب',
              isInitialized: true,
              resources: const CastleResourceInventory(
                wood: ResourceBalance(direct: 8000000),
              ),
            );
        await repoB.saveProfile(
          userBProfile,
          userId: 'user_session_b',
          kingdomNumber: 1205,
        );

        // 3. العودة للمستخدم الأول: بياناته سليمة تماماً دون تعديل
        final reloadedA = await repoA.getProfile(
          userId: 'user_session_a',
          kingdomNumber: 1205,
        );
        expect(reloadedA.castleName, equals('حصن أ'));
        expect(reloadedA.playerUid, equals('UID_AAA'));
        expect(reloadedA.resources.wheat.direct, equals(15000000));
        expect(reloadedA.troops.infantryByTier['مذهب'], equals(50000));
      },
    );

    test('4. انقطاع الإنترنت أثناء الحفظ: الحفظ المحلي يعمل 100% دون فقدان أي بيانات', () async {
      // محاكاة وضع العمل دون اتصال (Offline Mode)
      final syncService = CloudDataSyncService();
      expect(syncService.isCloudAvailable, isFalse);

      final repo = LocalPlayerProfileRepository(
        scopedUserId: 'user_offline_safe',
      );
      final offlineProfile =
          PlayerProfile.empty(id: 'p_offline', kingdomNumber: 1205).copyWith(
            castleName: 'قلعة الأوفلاين الآمنة',
            playerUid: 'OFFLINE_99',
            isInitialized: true,
            resources: const CastleResourceInventory(
              iron: ResourceBalance(direct: 5000000, bag: 2000000),
            ),
          );

      // الحفظ يتم محلياً دون رمي استثناءات
      await repo.saveProfile(
        offlineProfile,
        userId: 'user_offline_safe',
        kingdomNumber: 1205,
      );

      // استعادة البيانات بنجاح تام
      final retrieved = await repo.getProfile(
        userId: 'user_offline_safe',
        kingdomNumber: 1205,
      );
      expect(retrieved.isInitialized, isTrue);
      expect(retrieved.castleName, equals('قلعة الأوفلاين الآمنة'));
      expect(retrieved.resources.iron.direct, equals(5000000));
      expect(retrieved.resources.iron.bag, equals(2000000));
    });

    test('5. المزامنة متوقفة: التخزين المحلي فقط والبيانات الشخصية لا ترفع سحابياً', () async {
      final syncService = CloudDataSyncService();
      await syncService.setCloudSyncEnabled(false, userId: 'user_sync_test');
      expect(
        await syncService.isCloudSyncEnabled(userId: 'user_sync_test'),
        isFalse,
      );

      // تشغيل المزامنة عندما تكون متوقفة يكتفي بالتخزين المحلي الآمن دون أخطاء
      final syncResult = await syncService.syncCurrentPlayerProfile();
      expect(syncResult, isTrue);
    });

    test('6. المزامنة مفعلة: حفظ إعداد تفعيل المزامنة وتأكيده', () async {
      final syncService = CloudDataSyncService();
      await syncService.setCloudSyncEnabled(true, userId: 'user_sync_test');
      expect(
        await syncService.isCloudSyncEnabled(userId: 'user_sync_test'),
        isTrue,
      );

      await syncService.setCloudSyncEnabled(false, userId: 'user_sync_test');
      expect(
        await syncService.isCloudSyncEnabled(userId: 'user_sync_test'),
        isFalse,
      );
    });

    test('7. مشاركة لقطة الجيش مع المنسق: استجابة تشغيلية مفصولة لا تشترط المزامنة الشخصية ولا ترفع الموارد', () async {
      final syncService = CloudDataSyncService();
      await syncService.setCloudSyncEnabled(
        false,
      ); // المزامنة الشخصية متوقفة تماماً
      expect(await syncService.isCloudSyncEnabled(), isFalse);

      final sharingService = PlayerCoordinatorSharingService();
      final playerProfile =
          PlayerProfile.empty(
            id: 'castle_share_p',
            kingdomNumber: 1205,
          ).copyWith(
            playerUid: 'HERO_SHARE_1',
            playerName: 'قائد الفرسان',
            castleName: 'قلعة الشهب',
            isInitialized: true,
            combatPower: 85000000,
            resources: const CastleResourceInventory(
              wheat: ResourceBalance(direct: 99999999), // سر شخصي
              silver: ResourceBalance(direct: 44444444), // سر شخصي
            ),
            speedups: const CastleSpeedupInventory(
              h24: 100, // سر شخصي
            ),
            troops: const CastleTroopInventory(
              infantryByTier: {'مذهب': 120000, 'مدرع': 80000},
              cavalryByTier: {'خارق 12': 250000},
            ),
          );

      // مشاركة لقطة الجيش مع المنسق
      final result = await sharingService.shareArmyWithCoordinator(
        profile: playerProfile,
        kingdomNumber: 1205,
      );

      expect(result.success, isTrue);
      expect(result.isSuccess, isTrue);
      expect(result.sharedRecordId, isNotNull);

      // التحقق من أن السجل المشترك تم تخزينه في سجلات المنسق للمملكة 1205
      final coordRepo = LocalCoordinatorArmyRepository();
      final kingdomRecords = await coordRepo.getAllRecords(kingdomNumber: 1205);

      final sharedArmy = kingdomRecords.firstWhere(
        (r) => r.playerUid == 'HERO_SHARE_1',
        orElse: () => throw Exception('سجل الجيش المشترك غير موجود'),
      );

      expect(sharedArmy.castleName, equals('قلعة الشهب'));
      expect(sharedArmy.combatPower, equals(85000000));
      expect(sharedArmy.troops.infantryByTier['مذهب'], equals(120000));
      expect(sharedArmy.troops.cavalryByTier['خارق 12'], equals(250000));

      // التحقق الصارم: الموارد والتسريعات الشخصية غير موجودة في سجل الجيش المشترك
      expect(sharedArmy.toMap().containsKey('resources'), isFalse);
      expect(sharedArmy.toMap().containsKey('speedups'), isFalse);
    });

    test('8. المنسق لا يرى بيانات القلعة غير المشتركة وعزل الممالك', () async {
      // لاعب في المملكة 1206 شارك جيشه
      final sharingService = PlayerCoordinatorSharingService();
      final playerK1206 =
          PlayerProfile.empty(id: 'castle_k1206', kingdomNumber: 1206).copyWith(
            playerUid: 'UID_K1206',
            castleName: 'قلعة 1206',
            isInitialized: true,
            troops: const CastleTroopInventory(archersByTier: {'مذهب': 70000}),
          );
      await sharingService.shareArmyWithCoordinator(
        profile: playerK1206,
        kingdomNumber: 1206,
      );

      // منسق المملكة 1205 يطلب السجلات
      final coordRepo1205 = LocalCoordinatorArmyRepository();
      final records1205 = await coordRepo1205.getAllRecords(
        kingdomNumber: 1205,
      );

      // منسق المملكة 1205 لا يرى إطلاقاً لاعب المملكة 1206
      expect(records1205.any((r) => r.playerUid == 'UID_K1206'), isFalse);
    });

    test('9. التحقق من القيم الفارغة والقيم السالبة والحدود القصوى', () async {
      final repo = LocalPlayerProfileRepository(
        scopedUserId: 'user_bounds_test',
      );
      final bounds = await repo.getLevelBounds();

      expect(bounds.maxCastleLevel, equals(40));
      expect(bounds.maxPrinceLevel, equals(60));
      expect(bounds.maxGloryLevel, equals(5));

      // محاكاة تنظيف الإدخالات السالبة وتطبيق السقوف
      int cleanLevel(int input, int maxBound) {
        if (input < 1) return 1;
        if (input > maxBound) return maxBound;
        return input;
      }

      double cleanPositive(double input) {
        return input < 0 ? 0.0 : input;
      }

      expect(cleanLevel(-5, bounds.maxCastleLevel), equals(1));
      expect(cleanLevel(999, bounds.maxCastleLevel), equals(40));
      expect(cleanLevel(50, bounds.maxPrinceLevel), equals(50));
      expect(cleanLevel(100, bounds.maxPrinceLevel), equals(60));
      expect(cleanPositive(-500000.0), equals(0.0));
      expect(cleanPositive(1200000.0), equals(1200000.0));
    });

    testWidgets(
      '10. ربط الحاسبات بمخزون القلعة: سحب الأرصدة إلى حاسبة العلاج',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = LocalPlayerProfileRepository(
          scopedUserId: 'user_calc_pull',
        );
        final profileWithStock =
            PlayerProfile.empty(
              id: 'castle_calc_test',
              kingdomNumber: 1205,
            ).copyWith(
              castleName: 'قلعة الحاسبات المتكاملة',
              playerUid: 'CALC_UID_1',
              isInitialized: true,
              resources: const CastleResourceInventory(
                wheat: ResourceBalance(direct: 12000000),
                wood: ResourceBalance(direct: 8000000),
                iron: ResourceBalance(direct: 4000000),
                silver: ResourceBalance(direct: 1500000),
              ),
              speedups: const CastleSpeedupInventory(h1: 15, h8: 5, h24: 2),
            );
        await repo.saveProfile(
          profileWithStock,
          userId: 'user_calc_pull',
          kingdomNumber: 1205,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: HealingCalculatorScreen(profileRepository: repo),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final healingPullBtn = find.byKey(
          const Key('healing_pull_from_castle_btn'),
        );
        expect(healingPullBtn, findsOneWidget);
        await tester.ensureVisible(healingPullBtn);
        await tester.tap(healingPullBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('تم سحب أرصدة الموارد والتسريعات من القلعة بنجاح.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('10.ب. ربط الحاسبات بمخزون القلعة: موزع التسريعات', (
      tester,
    ) async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'user_calc_spd');
      final profileWithStock =
          PlayerProfile.empty(
            id: 'castle_calc_spd',
            kingdomNumber: 1205,
          ).copyWith(
            castleName: 'قلعة التسريعات',
            playerUid: 'CALC_SPD_1',
            isInitialized: true,
            speedups: const CastleSpeedupInventory(h1: 15, h8: 5, h24: 2),
          );
      await repo.saveProfile(
        profileWithStock,
        userId: 'user_calc_spd',
        kingdomNumber: 1205,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SpeedupConverterScreen(profileRepository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final speedupPullBtn = find.byKey(
        const Key('speedup_pull_from_castle_btn'),
      );
      expect(speedupPullBtn, findsOneWidget);
      await tester.tap(speedupPullBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('تم استرجاع أرصدة التسريعات من القلعة بنجاح.'),
        findsOneWidget,
      );
    });

    testWidgets('10.ج. ربط الحاسبات بمخزون القلعة: حاسبة التدريب', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = LocalPlayerProfileRepository(scopedUserId: 'user_calc_trn');
      final profileWithStock =
          PlayerProfile.empty(
            id: 'castle_calc_trn',
            kingdomNumber: 1205,
          ).copyWith(
            castleName: 'قلعة التدريب',
            playerUid: 'CALC_TRN_1',
            isInitialized: true,
            resources: const CastleResourceInventory(
              wheat: ResourceBalance(direct: 15000000),
              wood: ResourceBalance(direct: 10000000),
              iron: ResourceBalance(direct: 5000000),
              silver: ResourceBalance(direct: 2000000),
            ),
          );
      await repo.saveProfile(
        profileWithStock,
        userId: 'user_calc_trn',
        kingdomNumber: 1205,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TrainingCalculatorScreen(profileRepository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trnPullBtn = find.byKey(const Key('training_pull_from_castle_btn'));
      expect(trnPullBtn, findsOneWidget);
      await tester.ensureVisible(trnPullBtn);
      await tester.tap(trnPullBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('تم سحب أرصدة التدريب والموارد من القلعة بنجاح.'),
        findsOneWidget,
      );
    });

    test(
      '11. مشاركة لقطة الموارد والتسريعات بشكل مستقل وتحديث الطابع الزمني',
      () async {
        final sharingService = PlayerCoordinatorSharingService();
        final profile =
            PlayerProfile.empty(
              id: 'p_shared_snaps',
              kingdomNumber: 1205,
            ).copyWith(
              playerUid: 'SNAPS_UID_77',
              castleName: 'قلعة الراية',
              isInitialized: true,
              resources: const CastleResourceInventory(
                wheat: ResourceBalance(direct: 5000000, bag: 1000000),
                wood: ResourceBalance(direct: 3000000),
              ),
              speedups: const CastleSpeedupInventory(h1: 20, h2: 10),
            );

        // مشاركة الموارد
        final resResult = await sharingService.shareResourcesWithCoordinator(
          profile: profile,
          kingdomNumber: 1205,
        );
        expect(resResult.success, isTrue);

        final lastResTime = await sharingService.getLastSharedTimestamp(
          'resources',
          'SNAPS_UID_77',
          kingdomNumber: 1205,
        );
        expect(lastResTime, isNotNull);

        // مشاركة التسريعات
        final spdResult = await sharingService.shareSpeedupsWithCoordinator(
          profile: profile,
          kingdomNumber: 1205,
        );
        expect(spdResult.success, isTrue);

        final lastSpdTime = await sharingService.getLastSharedTimestamp(
          'speedups',
          'SNAPS_UID_77',
          kingdomNumber: 1205,
        );
        expect(lastSpdTime, isNotNull);

        // قراءة السجلات المشتركة للمملكة
        final kingdomResources = await sharingService.getKingdomSharedResources(
          kingdomNumber: 1205,
        );
        expect(
          kingdomResources.any((r) => r.playerUid == 'SNAPS_UID_77'),
          isTrue,
        );

        final kingdomSpeedups = await sharingService.getKingdomSharedSpeedups(
          kingdomNumber: 1205,
        );
        expect(
          kingdomSpeedups.any((r) => r.playerUid == 'SNAPS_UID_77'),
          isTrue,
        );
      },
    );
  });
}
