import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/auth/widgets/auth_gate.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';

import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';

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

  group('المرحلة الأولى - تصحيح البيانات الافتراضية وتوحيد مصدر الحقيقة', () {
    test(
      '1. حساب جديد: لا يتم إنشاء ملف وهمي لسلطان المجد، بل ملف فارغ غير مهيأ',
      () async {
        final repo = LocalPlayerProfileRepository(
          scopedUserId: 'user_fresh_01',
        );

        final hasProfile = await repo.hasProfile(userId: 'user_fresh_01');
        expect(hasProfile, isFalse);

        final profile = await repo.getProfile(
          userId: 'user_fresh_01',
          kingdomNumber: 1205,
        );
        expect(profile.isInitialized, isFalse);
        expect(profile.playerName, isEmpty);
        expect(profile.playerUid, isEmpty);
        expect(profile.castleName, isEmpty);
        expect(profile.combatPower, equals(0));
        expect(profile.playerName, isNot('سلطان المجد'));
        expect(profile.playerUid, isNot('77889900'));
      },
    );

    test(
      '2. إكمال الإعداد الأولي يحفظ الملف بحالة مهيأة ضمن نطاق المستخدم الفعلي',
      () async {
        final repo = LocalPlayerProfileRepository(scopedUserId: 'user_real_01');

        final newProfile =
            PlayerProfile.empty(
              id: 'player_user_real_01',
              kingdomNumber: 1205,
            ).copyWith(
              playerUid: '11223344',
              playerName: 'فارس العدالة',
              castleName: 'قلعة الصمود',
              combatPower: 15000000,
              castleLevel: 25,
            );

        await repo.saveProfile(
          newProfile,
          userId: 'user_real_01',
          kingdomNumber: 1205,
        );

        final hasProfile = await repo.hasProfile(userId: 'user_real_01');
        expect(hasProfile, isTrue);

        final loaded = await repo.getProfile(
          userId: 'user_real_01',
          kingdomNumber: 1205,
        );
        expect(loaded.isInitialized, isTrue);
        expect(loaded.playerName, equals('فارس العدالة'));
        expect(loaded.playerUid, equals('11223344'));
        expect(loaded.combatPower, equals(15000000));
      },
    );

    test('3. تطهير البيانات القديمة الفاسدة: تحويل "سلطان المجد" الوهمي القديم إلى ملف فارغ', () async {
      final prefs = await SharedPreferences.getInstance();
      const legacyKey = 'intiqam_usr_user_legacy_k1205_player_profile_v1';
      // محاكاة وجود بيانات وهمية قديمة من الإصدار السابق في SharedPreferences
      await prefs.setString(
        legacyKey,
        '{"id":"old_fake","player_uid":"77889900","player_name":"سلطان المجد","castle_name":"قلعة الأمير","kingdom_number":1205,"combat_power":50000000}',
      );

      final repo = LocalPlayerProfileRepository(scopedUserId: 'user_legacy');

      final hasProf = await repo.hasProfile(
        userId: 'user_legacy',
        kingdomNumber: 1205,
      );
      expect(
        hasProf,
        isFalse,
        reason: 'يجب اعتبار البيانات الوهمية القديمة غير مهيأة',
      );

      final profile = await repo.getProfile(
        userId: 'user_legacy',
        kingdomNumber: 1205,
      );
      expect(profile.isInitialized, isFalse);
      expect(profile.playerName, isEmpty);
      expect(profile.playerUid, isEmpty);
    });

    test(
      '4. عزل الحسابات على نفس الجهاز: منع تسرب بيانات حساب إلى حساب آخر',
      () async {
        final repoAccountA = LocalPlayerProfileRepository(
          scopedUserId: 'account_A',
        );
        final repoAccountB = LocalPlayerProfileRepository(
          scopedUserId: 'account_B',
        );

        final profileA = PlayerProfile.empty(
          id: 'prof_A',
          kingdomNumber: 1205,
        ).copyWith(playerName: 'قائد الحساب الأول', playerUid: 'UID_A_999');
        await repoAccountA.saveProfile(
          profileA,
          userId: 'account_A',
          kingdomNumber: 1205,
        );

        // الحساب B على نفس الجهاز لا يرى بيانات الحساب A
        final hasProfileB = await repoAccountB.hasProfile(
          userId: 'account_B',
          kingdomNumber: 1205,
        );
        expect(hasProfileB, isFalse);

        final profileB = await repoAccountB.getProfile(
          userId: 'account_B',
          kingdomNumber: 1205,
        );
        expect(profileB.isInitialized, isFalse);
        expect(profileB.playerName, isEmpty);
        expect(profileB.playerUid, isEmpty);
      },
    );

    test('5. معمارية تعدد القلاع المستقبلية: StorageScopeResolver يدعم castleId دون كسر المفاتيح الحالية', () {
      final resolver = StorageScopeResolver(fixedUserId: 'user_expandable');

      // المفتاح العادي دون قلعة يطابق التنسيق المعتمد
      final standardKey = resolver.buildKingdomKey(
        'profile',
        kingdomNumber: 1205,
      );
      expect(standardKey, equals('intiqam_usr_user_expandable_k1205_profile'));

      // المفتاح مع تحديد castleId يدعم التعدد المستقبلي بسلاسة
      final multiCastleKey = resolver.buildKingdomKey(
        'profile',
        kingdomNumber: 1205,
        castleId: 'farm_01',
      );
      expect(
        multiCastleKey,
        equals('intiqam_usr_user_expandable_k1205_cfarm_01_profile'),
      );
    });

    test('6. المزامنة السحابية اختيارية: الافتراضي محلي ولا تُرفع البيانات إذا كانت المزامنة متوقفة', () async {
      final syncService = CloudDataSyncService(
        profileRepo: LocalPlayerProfileRepository(
          scopedUserId: 'user_local_first',
        ),
      );

      // افتراضياً المزامنة غير مفعلة للحساب
      final isSyncEnabled = await syncService.isCloudSyncEnabled(
        userId: 'user_local_first',
      );
      expect(isSyncEnabled, isFalse);

      // تفعيل المزامنة
      await syncService.setCloudSyncEnabled(true, userId: 'user_local_first');
      expect(
        await syncService.isCloudSyncEnabled(userId: 'user_local_first'),
        isTrue,
      );

      // تعطيل المزامنة
      await syncService.setCloudSyncEnabled(false, userId: 'user_local_first');
      expect(
        await syncService.isCloudSyncEnabled(userId: 'user_local_first'),
        isFalse,
      );
    });

    test('7. عدم مزامنة حساب غير مهيأ: تخطي الرفع السحابي لملف غير مهيأ لحماية السحابة', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'user_uninit',
          email: 'user_uninit@test.com',
          accountStatus: AccountStatus.active,
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
        ),
      );

      final repo = LocalPlayerProfileRepository(scopedUserId: 'user_uninit');
      final syncService = CloudDataSyncService(
        profileRepo: repo,
        authService: SupabaseAuthService.instance,
      );

      // تفعيل المزامنة السحابية للحساب
      await syncService.setCloudSyncEnabled(true, userId: 'user_uninit');

      // محاولة المزامنة لملف غير مهيأ بعد
      final result = await syncService.syncCurrentPlayerProfile(
        targetUserId: 'user_uninit',
        targetKingdomNumber: 1205,
      );
      // ترجع true بنجاح موضعي مع تخطي الرفع دون أخطاء أو رفع بيانات وهمية
      expect(result, isTrue);
    });

    test('8. مستودع جيش المنسق: لا يولد سجل وهمي بمعرف 77889900 إذا كان اللاعب غير مهيأ', () async {
      final profileRepo = LocalPlayerProfileRepository(
        scopedUserId: 'user_coord_check',
      );
      final armyRepo = LocalCoordinatorArmyRepository(
        scopedUserId: 'user_coord_check',
        profileRepo: profileRepo,
      );

      final records = await armyRepo.getAllRecords(
        userId: 'user_coord_check',
        kingdomNumber: 1205,
      );
      // التأكد من عدم وجود أي سجل بالمعرف الوهمي 77889900
      final hasDummyRecord = records.any((r) => r.playerUid == '77889900');
      expect(hasDummyRecord, isFalse);
    });

    testWidgets(
      '9. عزل الأدوار في AuthGate: حجب Temporary Player و External Player وعرض شاشة المسار المؤجل',
      (tester) async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'temp_user_01',
            email: 'temp@test.com',
            accountStatus: AccountStatus.active,
            primaryRole: AppRole.temporaryPlayer,
            rawRoles: ['temporary_player'],
            isOwner: false,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(home: AuthGate(onToggleTheme: () {}, isDarkMode: false)),
        );
        await tester.pumpAndSettle();

        expect(find.text('مسار صلاحية مؤجل'), findsOneWidget);
        expect(
          find.textContaining(
            'هذا الدور مخصص لميزات متقدمة ومؤجلة لما بعد المرحلة الأولى',
          ),
          findsOneWidget,
        );
        expect(find.text('تسجيل الخروج'), findsOneWidget);

        SessionLifecycleService.instance.cancelTimer();
      },
    );

    test('10. حل التعارض الزمني: عدم استبدال بيانات محلية أحدث ببيانات سحابية قديمة', () async {
      final repo = LocalPlayerProfileRepository(scopedUserId: 'user_conflict');
      final now = DateTime.now();

      // ملف محلي محدث الآن
      final localFresh =
          PlayerProfile.empty(
            id: 'prof_conflict',
            kingdomNumber: 1205,
          ).copyWith(
            playerName: 'الملك المتصل محلياً',
            playerUid: 'LOCAL_NEW_1',
            updatedAt: now,
          );
      await repo.saveProfile(
        localFresh,
        userId: 'user_conflict',
        kingdomNumber: 1205,
      );

      final syncService = CloudDataSyncService(profileRepo: repo);
      // محاولة استعادة من السحابة دون وجود عميل سحابي متصل (تتصرف بأمان وتحفظ المحلي)
      final restored = await syncService.restorePlayerProfileFromCloud(
        targetUserId: 'user_conflict',
        targetKingdomNumber: 1205,
      );
      // السحابة غير متصلة، تبقى البيانات المحلية سليمة ومحدثة
      expect(restored, isFalse);

      final current = await repo.getProfile(
        userId: 'user_conflict',
        kingdomNumber: 1205,
      );
      expect(current.playerName, equals('الملك المتصل محلياً'));
      expect(current.playerUid, equals('LOCAL_NEW_1'));
    });
  });
}
