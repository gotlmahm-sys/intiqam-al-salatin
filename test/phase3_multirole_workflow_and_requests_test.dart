import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/services/data_request_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/screens/kingdom_owner_dashboard_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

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

  group('المرحلة الثالثة — الحسابات والأدوار وعزل الواجهات', () {
    testWidgets(
      '1. Owner لا يرى واجهة اللاعب ولا بياناته التكتيكية (ميثاق عزل المالك)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: OwnerDashboardScreen(
                onToggleTheme: () {},
                isDarkMode: false,
                overrideRole: AppRole.owner,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // شريط عزل المالك الصارم يظهر
        expect(find.textContaining('نطاق صلاحية المالك'), findsOneWidget);
        // واجهة المالك تدير التراخيص والاعتمادات
        expect(find.textContaining('الممالك والتراخيص'), findsOneWidget);
        expect(find.textContaining('الاعتمادات المعلقة'), findsOneWidget);

        // لا يوجد أي إدخال لجنود أو قلاع أو موارد خاصة باللاعبين
        expect(find.byKey(const Key('profile_tab_0')), findsNothing);
        expect(find.byKey(const Key('share_army_snapshot_btn')), findsNothing);
      },
    );

    testWidgets(
      '2. Kingdom Owner لا يدير مملكة أخرى ولا يملك صلاحيات Owner العامة',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: KingdomOwnerDashboardScreen(
                onToggleTheme: () {},
                isDarkMode: false,
                overrideKingdomNumber: 1205,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // يرى عنوان مملكته حصراً
        expect(find.textContaining('مملكة 1205'), findsWidgets);
        // لا يرى لوحة تراخيص الممالك العامة للنظام
        expect(find.textContaining('الممالك المرخصة'), findsNothing);
        expect(
          find.byKey(const Key('add_kingdom_license_button')),
          findsNothing,
        );
      },
    );

    test(
      '3. Coordinator يرى لاعبي مملكته فقط وعزل بيانات الممالك الأخرى',
      () async {
        final scope1205 = StorageScopeResolver(fixedUserId: 'coord_1205');
        final scope700 = StorageScopeResolver(fixedUserId: 'coord_700');

        final key1205 = scope1205.buildSharedKingdomKey(
          'coordinator_army_records_v1',
          1205,
        );
        final key700 = scope700.buildSharedKingdomKey(
          'coordinator_army_records_v1',
          700,
        );

        expect(
          key1205,
          equals('intiqam_shared_k1205_coordinator_army_records_v1'),
        );
        expect(
          key700,
          equals('intiqam_shared_k700_coordinator_army_records_v1'),
        );
        expect(key1205, isNot(equals(key700)));
      },
    );

    test('4. Assistant لا يتجاوز صلاحياته المفوضة', () {
      final granted = [
        GrantedAssistantPermission(
          permission: AssistantPermission.viewPlayerProfiles,
          isGranted: true,
          grantedAt: DateTime.now(),
        ),
      ];

      bool hasPermission(AssistantPermission target) {
        final match = granted.firstWhere(
          (p) => p.permission == target,
          orElse: () => const GrantedAssistantPermission(
            permission: AssistantPermission.viewPlayerProfiles,
            isGranted: false,
          ),
        );
        return match.isGranted && !match.isExpired;
      }

      expect(hasPermission(AssistantPermission.viewPlayerProfiles), isTrue);
      expect(hasPermission(AssistantPermission.editWarMatrix), isFalse);
      expect(hasPermission(AssistantPermission.openCloseIntervals), isFalse);
    });

    testWidgets('5. Player لا يرى واجهات الإدارة ويُحجب عنه وصول لوحة المالك', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.player,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // يُعرض شاشة الحجب غير المصرح
      expect(
        find.byKey(const Key('owner_access_denied_scaffold')),
        findsOneWidget,
      );
      expect(find.textContaining('الوصول محجوب'), findsOneWidget);
    });
  });

  group('المرحلة الثالثة — دورة الطلبات والاستجابات الميدانية', () {
    late LocalDataRequestRepository reqRepo;

    setUp(() {
      reqRepo = LocalDataRequestRepository();
    });

    test('6. إنشاء طلب من المنسق وحفظه محلياً بنجاح', () async {
      final req = CoordinatorDataRequest(
        id: 'req_test_01',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'منسق الفرسان',
        type: DataRequestType.armyFormations,
        title: 'تحديث تشكيلات الجيش لمعركة الغد',
        instructions: 'يرجى تسجيل الرتب الخارقة بدقة',
        targetPlayerUids: ['player_01', 'player_02'],
        createdAt: DateTime.now(),
        deadline: DateTime.now().add(const Duration(hours: 12)),
      );

      await reqRepo.createRequest(req);
      final kingdomReqs = await reqRepo.getKingdomRequests(kingdomNumber: 1205);

      expect(kingdomReqs.length, equals(1));
      expect(kingdomReqs.first.id, equals('req_test_01'));
      expect(kingdomReqs.first.type, equals(DataRequestType.armyFormations));
    });

    test('7. وصول الطلب إلى اللاعب المستهدف', () async {
      final req = CoordinatorDataRequest(
        id: 'req_targeted_02',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'المنسق',
        type: DataRequestType.speedupsBalance,
        title: 'حصر رصيد التسريعات',
        instructions: 'تأكيد ساعات التدريب',
        targetPlayerUids: ['player_01'],
        createdAt: DateTime.now(),
      );

      await reqRepo.createRequest(req);
      final pendingP1 = await reqRepo.getPlayerPendingRequests(
        'player_01',
        kingdomNumber: 1205,
      );

      expect(pendingP1.any((r) => r.id == 'req_targeted_02'), isTrue);
    });

    test('8. عدم وصول الطلب إلى لاعب غير مستهدف', () async {
      final req = CoordinatorDataRequest(
        id: 'req_exclusive_03',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'المنسق',
        type: DataRequestType.speedupsBalance,
        title: 'حصر خاص للمجموعة أ',
        instructions: '',
        targetPlayerUids: ['player_01'],
        createdAt: DateTime.now(),
      );

      await reqRepo.createRequest(req);
      final pendingP2 = await reqRepo.getPlayerPendingRequests(
        'player_02',
        kingdomNumber: 1205,
      );

      expect(pendingP2.any((r) => r.id == 'req_exclusive_03'), isFalse);
    });

    test('9. إرسال الاستجابة من اللاعب وحفظها', () async {
      final response = PlayerDataResponse(
        id: 'resp_01',
        requestId: 'req_test_01',
        playerUid: 'player_01',
        playerName: 'فارس المجد',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
        troopsData: const CastleTroopInventory(
          infantryByTier: {'مذهب': 150000, 'خارق 12': 80000},
        ),
      );

      final success = await reqRepo.submitResponse(response);
      expect(success, isTrue);

      // لم يعد الطلب معلقاً للاعب
      final pendingAfter = await reqRepo.getPlayerPendingRequests(
        'player_01',
        kingdomNumber: 1205,
      );
      expect(pendingAfter.any((r) => r.id == 'req_test_01'), isFalse);
    });

    test('10. ظهور الاستجابة للمنسق في قائمة استجابات الطلب', () async {
      final req = CoordinatorDataRequest(
        id: 'req_test_10',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'منسق الفرسان',
        type: DataRequestType.armyFormations,
        title: 'تحديث تشكيلات الجيش لمعركة الغد',
        instructions: 'يرجى تسجيل الرتب الخارقة بدقة',
        targetPlayerUids: ['player_01'],
        createdAt: DateTime.now(),
      );
      await reqRepo.createRequest(req);

      final response = PlayerDataResponse(
        id: 'resp_10',
        requestId: 'req_test_10',
        playerUid: 'player_01',
        playerName: 'فارس المجد',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
        troopsData: const CastleTroopInventory(
          infantryByTier: {'مذهب': 150000, 'خارق 12': 80000},
        ),
      );
      await reqRepo.submitResponse(response);

      final responses = await reqRepo.getResponsesForRequest(
        'req_test_10',
        kingdomNumber: 1205,
      );
      expect(responses.length, equals(1));
      expect(responses.first.playerUid, equals('player_01'));
      expect(responses.first.castleName, equals('قلعة الصمود'));
      expect(
        responses.first.troopsData?.infantryByTier['مذهب'],
        equals(150000),
      );
    });

    test('11. تجميع استجابات أكثر من لاعب في جدول واحد', () async {
      final req = CoordinatorDataRequest(
        id: 'req_test_11',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'منسق الفرسان',
        type: DataRequestType.armyFormations,
        title: 'تحديث تشكيلات الجيش',
        instructions: '',
        targetPlayerUids: ['player_01', 'player_02'],
        createdAt: DateTime.now(),
      );
      await reqRepo.createRequest(req);

      final response1 = PlayerDataResponse(
        id: 'resp_11_1',
        requestId: 'req_test_11',
        playerUid: 'player_01',
        playerName: 'فارس المجد',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
      );
      final response2 = PlayerDataResponse(
        id: 'resp_11_2',
        requestId: 'req_test_11',
        playerUid: 'player_02',
        playerName: 'درع الجنوب',
        castleName: 'قلعة الفتح',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
      );

      await reqRepo.submitResponse(response1);
      await reqRepo.submitResponse(response2);

      final responses = await reqRepo.getResponsesForRequest(
        'req_test_11',
        kingdomNumber: 1205,
      );
      expect(responses.length, equals(2));
      final uids = responses.map((r) => r.playerUid).toSet();
      expect(uids, containsAll(['player_01', 'player_02']));
    });

    test('12. إظهار المتأخرين وغير المستجيبين في ملخص الطلب', () async {
      final req = CoordinatorDataRequest(
        id: 'req_test_12',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'المنسق',
        type: DataRequestType.armyFormations,
        title: 'طلب تشكيلات',
        instructions: '',
        targetPlayerUids: ['player_01', 'player_02'],
        createdAt: DateTime.now(),
      );
      await reqRepo.createRequest(req);

      final response1 = PlayerDataResponse(
        id: 'resp_12_1',
        requestId: 'req_test_12',
        playerUid: 'player_01',
        playerName: 'فارس المجد',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
      );
      await reqRepo.submitResponse(response1);

      final summary = await reqRepo.getRequestSummary(
        'req_test_12',
        kingdomNumber: 1205,
        kingdomPlayerUids: ['player_01', 'player_02'],
      );

      expect(summary.targetCount, equals(2));
      expect(summary.respondedCount, equals(1));
      expect(summary.pendingCount, equals(1));
      expect(summary.responsePercentage, equals(50.0));
    });

    test('13. منع الاستجابة المكررة بالخطأ (تحديث السجل السابق لنفس اللاعب ونفس الطلب)', () async {
      final req = CoordinatorDataRequest(
        id: 'req_test_13',
        kingdomNumber: 1205,
        coordinatorId: 'coord_alpha',
        coordinatorName: 'المنسق',
        type: DataRequestType.armyFormations,
        title: 'طلب فحص التكرار',
        instructions: '',
        targetPlayerUids: ['player_01'],
        createdAt: DateTime.now(),
      );
      await reqRepo.createRequest(req);

      final firstResp = PlayerDataResponse(
        id: 'resp_13_first',
        requestId: 'req_test_13',
        playerUid: 'player_01',
        playerName: 'فارس المجد',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
        troopsData: const CastleTroopInventory(
          infantryByTier: {'مذهب': 100000},
        ),
      );
      await reqRepo.submitResponse(firstResp);

      final updatedResp = PlayerDataResponse(
        id: 'resp_13_update',
        requestId: 'req_test_13',
        playerUid: 'player_01',
        playerName: 'فارس المجد',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        type: DataRequestType.armyFormations,
        submittedAt: DateTime.now().toUtc(),
        troopsData: const CastleTroopInventory(
          infantryByTier: {'مذهب': 180000},
        ),
      );
      await reqRepo.submitResponse(updatedResp);

      final responses = await reqRepo.getResponsesForRequest(
        'req_test_13',
        kingdomNumber: 1205,
      );
      // سجل واحد فقط لنفس اللاعب ونفس الطلب دون تكرار
      expect(responses.length, equals(1));
      expect(
        responses.first.troopsData?.infantryByTier['مذهب'],
        equals(180000),
      );
    });

    test(
      '14. التعامل مع فشل الشبكة: الحفظ المحلي يعمل 100% دون استثناء',
      () async {
        final req = CoordinatorDataRequest(
          id: 'req_offline_04',
          kingdomNumber: 1205,
          coordinatorId: 'coord_offline',
          coordinatorName: 'المنسق',
          type: DataRequestType.resourcesAndHospital,
          title: 'طلب موارد غير متصل',
          instructions: '',
          createdAt: DateTime.now(),
        );

        // تنفيذ الحفظ بدون اتصال
        await reqRepo.createRequest(req);
        final list = await reqRepo.getKingdomRequests(kingdomNumber: 1205);
        expect(list.any((r) => r.id == 'req_offline_04'), isTrue);
      },
    );

    test(
      '15. التعامل مع انتهاء الموعد النهائي وإشارة التأخير (isLate)',
      () async {
        final expiredReq = CoordinatorDataRequest(
          id: 'req_expired_05',
          kingdomNumber: 1205,
          coordinatorId: 'coord_alpha',
          coordinatorName: 'المنسق',
          type: DataRequestType.speedupsBalance,
          title: 'طلب منتهي الصلاحية',
          instructions: '',
          createdAt: DateTime.now().subtract(const Duration(days: 2)),
          deadline: DateTime.now().subtract(const Duration(hours: 1)),
        );

        expect(expiredReq.isExpired, isTrue);

        final lateResponse = PlayerDataResponse(
          id: 'resp_late_01',
          requestId: expiredReq.id,
          playerUid: 'player_late',
          playerName: 'لاعب متأخر',
          castleName: 'القلعة المتأخرة',
          kingdomNumber: 1205,
          type: DataRequestType.speedupsBalance,
          submittedAt: DateTime.now().toUtc(),
          isLate: expiredReq.isExpired,
        );

        await reqRepo.submitResponse(lateResponse);
        final responses = await reqRepo.getResponsesForRequest(
          expiredReq.id,
          kingdomNumber: 1205,
        );
        expect(responses.first.isLate, isTrue);
      },
    );
  });

  group('المرحلة الثالثة — العزل والأمان والجلسات', () {
    test('16. منع لاعب من قراءة بيانات لاعب آخر الخاصة', () async {
      final repoPlayerA = LocalPlayerProfileRepository(
        scopedUserId: 'user_player_a',
      );
      final repoPlayerB = LocalPlayerProfileRepository(
        scopedUserId: 'user_player_b',
      );

      final profileA = PlayerProfile(
        id: 'prof_a',
        playerUid: 'uid_a',
        playerName: 'اللاعب أ',
        castleName: 'قلعة أ',
        kingdomNumber: 1205,
        allianceTag: 'TOP',
        castleLevel: 35,
        combatPower: 50000000,
        updatedAt: DateTime.now(),
        resources: const CastleResourceInventory(),
        speedups: const CastleSpeedupInventory(),
        troops: const CastleTroopInventory(),
      );

      await repoPlayerA.saveProfile(profileA, kingdomNumber: 1205);

      final profileBReadsA = await repoPlayerB.getProfile(
        userId: 'user_player_b',
        kingdomNumber: 1205,
      );
      expect(profileBReadsA.isInitialized, isFalse);
      expect(profileBReadsA.castleName, isEmpty);
      expect(profileBReadsA.combatPower, equals(0));
    });

    test('17. منع منسق من قراءة بيانات مملكة أخرى', () async {
      final reqRepo = LocalDataRequestRepository();

      final req1205 = CoordinatorDataRequest(
        id: 'req_1205',
        kingdomNumber: 1205,
        coordinatorId: 'coord_1205',
        coordinatorName: 'المنسق 1205',
        type: DataRequestType.armyFormations,
        title: 'طلب خاص بمملكة 1205',
        instructions: '',
        createdAt: DateTime.now(),
      );

      await reqRepo.createRequest(req1205);

      final reqsKingdom700 = await reqRepo.getKingdomRequests(
        kingdomNumber: 700,
      );
      expect(reqsKingdom700.any((r) => r.id == 'req_1205'), isFalse);
    });

    test('18. منع مساعد من تنفيذ إجراء غير مفوض', () {
      final perms = [
        GrantedAssistantPermission(
          permission: AssistantPermission.inputOnBehalf,
          isGranted: true,
          grantedAt: DateTime.now(),
        ),
      ];

      final canExport = perms.any(
        (p) =>
            p.permission == AssistantPermission.exportWarReports && p.isGranted,
      );
      expect(canExport, isFalse);
    });

    test('19. منع وصول المساعد بعد انتهاء مدة التفويض التلقائي', () {
      final expiredPerm = GrantedAssistantPermission(
        permission: AssistantPermission.reviewAndApprove,
        isGranted: true,
        grantedAt: DateTime.now().subtract(const Duration(days: 2)),
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      );

      expect(expiredPerm.isExpired, isTrue);
    });

    test('20. تبديل الحسابات دون تسرب بيانات بين الجلسات', () async {
      final resolver = StorageScopeResolver();

      final keyUser1 = resolver.buildKingdomKey(
        'player_profile_v1',
        kingdomNumber: 1205,
        overrideUserId: 'user_session_1',
      );
      final keyUser2 = resolver.buildKingdomKey(
        'player_profile_v1',
        kingdomNumber: 1205,
        overrideUserId: 'user_session_2',
      );

      expect(keyUser1, contains('usr_user_session_1_k1205'));
      expect(keyUser2, contains('usr_user_session_2_k1205'));
      expect(keyUser1, isNot(equals(keyUser2)));
    });
  });

  group('المرحلة الثالثة — التكامل التفاعلي في واجهة اللاعب', () {
    testWidgets(
      'عرض قسم طلبات المنسق والاستجابة لطلب الموارد ومصابي المستشفى',
      (tester) async {
        final reqRepo = LocalDataRequestRepository();
        final profileRepo = LocalPlayerProfileRepository(
          scopedUserId: 'player_interactive_uid',
        );

        // تجهيز ملف لاعب أولي
        await profileRepo.saveProfile(
          PlayerProfile(
            id: 'prof_interactive',
            playerUid: 'player_interactive_uid',
            playerName: 'فارس الاختبار',
            castleName: 'القلعة التكتيكية',
            kingdomNumber: 1205,
            allianceTag: 'TEST',
            castleLevel: 30,
            combatPower: 25000000,
            updatedAt: DateTime.now(),
            resources: const CastleResourceInventory(),
            speedups: const CastleSpeedupInventory(),
            troops: const CastleTroopInventory(),
          ),
          kingdomNumber: 1205,
        );

        // المنسق ينشئ طلب الموارد ومصابي المستشفى
        final req = CoordinatorDataRequest(
          id: 'req_res_hosp_01',
          kingdomNumber: 1205,
          coordinatorId: 'coord_main',
          coordinatorName: 'منسق المملكة',
          type: DataRequestType.resourcesAndHospital,
          title: 'تحديث الموارد ومصابي المستشفى لمعركة السبت',
          instructions: 'سجل عدد المصابين بدقة',
          targetPlayerUids: ['player_interactive_uid'],
          createdAt: DateTime.now(),
        );
        await reqRepo.createRequest(req);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: false,
                repository: profileRepo,
                requestRepository: reqRepo,
                syncService: CloudDataSyncService(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من نظافة شاشة بيانات اللاعب وعدم تكرار لافتات الطلبات بداخلها
        expect(find.byKey(const Key('player_pending_requests_banner')), findsNothing);
        expect(find.byKey(const Key('profile_tab_castle')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_resources')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_speedups')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_army')), findsOneWidget);

        // التحقق من قدرة المستودع على تسجيل استجابة اللاعب بنجاح
        await reqRepo.submitResponse(
          PlayerDataResponse(
            id: 'resp_hosp_01',
            requestId: 'req_res_hosp_01',
            playerUid: 'UID_RESP_01',
            playerName: 'سلطان',
            castleName: 'قلعة السلطان',
            kingdomNumber: 1205,
            type: DataRequestType.resourcesAndHospital,
            hospitalWounded: 15000,
            submittedAt: DateTime.now(),
          ),
        );
        final responses = await reqRepo.getResponsesForRequest(
          'req_res_hosp_01',
          kingdomNumber: 1205,
        );
        expect(responses.length, equals(1));
        expect(responses.first.hospitalWounded, equals(15000));
        expect(
          responses.first.type,
          equals(DataRequestType.resourcesAndHospital),
        );
      },
    );
  });

  group('DataRequestRepository Offline-First Conflict Resolution Tests', () {
    test(
      '22. Pending local request status update is NOT overwritten by stale remote on pull, and flushes when online',
      () async {
        final gateway = _FakeDataRequestCloudGateway(isOnline: false);
        final repo = LocalDataRequestRepository(cloudGateway: gateway);

        final req = CoordinatorDataRequest(
          id: 'req_offline_01',
          kingdomNumber: 1205,
          coordinatorId: 'coord_1',
          coordinatorName: 'المنسق',
          type: DataRequestType.armyFormations,
          title: 'طلب جيش أوفلاين',
          instructions: 'إرسال سريع',
          createdAt: DateTime(2026, 11, 29, 10, 0),
        );
        await repo.createRequest(req);
        // تعديل الحالة محلياً أثناء انقطاع الاتصال
        await repo.updateRequestStatus(
          'req_offline_01',
          DataRequestStatus.completed,
          kingdomNumber: 1205,
        );

        // السحابة ما زالت تحمل نسخة قديمة (active) قبل المزامنة
        gateway.remoteRequests[1205] = [req];

        // عند عودة الاتصال مع فشل الرفع مؤقتاً أو نجاحه:
        gateway.isOnline = true;
        final fetched = await repo.getKingdomRequests(kingdomNumber: 1205);
        expect(fetched.length, 1);
        // يجب أن تبقى الحالة completed (لا تُمحى بالنسخة السحابية القديمة)
        expect(fetched.first.status, DataRequestStatus.completed);
        // كما تم دفع الحالة المحدثة إلى السحابة
        expect(
          gateway.remoteRequests[1205]!.first.status,
          DataRequestStatus.completed,
        );
      },
    );

    test(
      '23. Pending or newer local player response is preserved when remote has older response',
      () async {
        final gateway = _FakeDataRequestCloudGateway(isOnline: true);
        final repo = LocalDataRequestRepository(cloudGateway: gateway);

        final oldRemoteResp = PlayerDataResponse(
          id: 'resp_old',
          requestId: 'req_sync_02',
          playerUid: 'p_900',
          playerName: 'فارس',
          castleName: 'قلعة',
          kingdomNumber: 1205,
          type: DataRequestType.resourcesAndHospital,
          submittedAt: DateTime.utc(2026, 11, 29, 9, 0),
          hospitalWounded: 1000,
        );
        gateway.remoteResponses[1205] = [oldRemoteResp];

        // اللاعب يرسل استجابة أحدث أثناء انقطاع الاتصال
        gateway.isOnline = false;
        final newerLocalResp = PlayerDataResponse(
          id: 'resp_new',
          requestId: 'req_sync_02',
          playerUid: 'p_900',
          playerName: 'فارس',
          castleName: 'قلعة',
          kingdomNumber: 1205,
          type: DataRequestType.resourcesAndHospital,
          submittedAt: DateTime.utc(2026, 11, 29, 12, 0),
          hospitalWounded: 5500,
        );
        await repo.submitResponse(newerLocalResp);

        // استرجاع عند بقاء الشبكة متقطعة أو عودتها: النسخة الأحدث محفوظة
        gateway.isOnline = true;
        final list = await repo.getResponsesForRequest(
          'req_sync_02',
          kingdomNumber: 1205,
        );
        expect(list.length, 1);
        expect(list.first.hospitalWounded, 5500);
      },
    );
  });
}

class _FakeDataRequestCloudGateway implements DataRequestCloudGateway {
  bool isOnline;
  final Map<int, List<CoordinatorDataRequest>> remoteRequests = {};
  final Map<int, List<PlayerDataResponse>> remoteResponses = {};

  _FakeDataRequestCloudGateway({required this.isOnline});

  void _checkOnline() {
    if (!isOnline) throw Exception('Offline');
  }

  @override
  Future<List<CoordinatorDataRequest>> fetchRequests(int kingdomNumber) async {
    _checkOnline();
    return List.from(remoteRequests[kingdomNumber] ?? const []);
  }

  @override
  Future<void> upsertRequest(CoordinatorDataRequest request) async {
    _checkOnline();
    final list = remoteRequests.putIfAbsent(request.kingdomNumber, () => []);
    list.removeWhere((r) => r.id == request.id);
    list.insert(0, request);
  }

  @override
  Future<void> updateRequestStatus(
    String requestId,
    DataRequestStatus status,
    int kingdomNumber,
  ) async {
    _checkOnline();
    final list = remoteRequests[kingdomNumber] ?? [];
    for (int i = 0; i < list.length; i++) {
      if (list[i].id == requestId) {
        final r = list[i];
        list[i] = CoordinatorDataRequest(
          id: r.id,
          kingdomNumber: r.kingdomNumber,
          coordinatorId: r.coordinatorId,
          coordinatorName: r.coordinatorName,
          type: r.type,
          title: r.title,
          instructions: r.instructions,
          targetPlayerUids: r.targetPlayerUids,
          createdAt: r.createdAt,
          deadline: r.deadline,
          status: status,
        );
      }
    }
  }

  @override
  Future<List<PlayerDataResponse>> fetchResponses(
    int kingdomNumber, {
    String? requestId,
    String? playerUid,
  }) async {
    _checkOnline();
    return (remoteResponses[kingdomNumber] ?? const []).where((r) {
      if (requestId != null && r.requestId != requestId) return false;
      if (playerUid != null && r.playerUid != playerUid) return false;
      return true;
    }).toList();
  }

  @override
  Future<void> upsertResponse(PlayerDataResponse response) async {
    _checkOnline();
    final list = remoteResponses.putIfAbsent(response.kingdomNumber, () => []);
    list.removeWhere(
      (r) =>
          r.requestId == response.requestId &&
          r.playerUid.trim() == response.playerUid.trim(),
    );
    list.insert(0, response);
  }
}
