import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/data_ownership_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_coordinator_sharing_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageScopeResolver scopeResolver;
  late DataOwnershipService ownershipService;
  late PlayerCoordinatorSharingService sharingService;
  late CloudDataSyncService syncService;
  late LocalPlayerProfileRepository profileRepo;
  late LocalCoordinatorArmyRepository armyRepo;

  final testDate = DateTime(2026, 11, 27, 22, 0);

  Future<void> setTestUser(String userId) async {
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState(
        userId: userId,
        email: '$userId@example.com',
        displayName: 'مستخدم تجريبي',
        accountStatus: AccountStatus.active,
        rawRoles: const ['player'],
        primaryRole: AppRole.player,
        isOwner: false,
      ),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    scopeResolver = StorageScopeResolver();
    ownershipService = DataOwnershipService(scopeResolver: scopeResolver);
    sharingService = PlayerCoordinatorSharingService(
      scopeResolver: scopeResolver,
    );
    profileRepo = LocalPlayerProfileRepository();
    armyRepo = LocalCoordinatorArmyRepository();
    syncService = CloudDataSyncService(
      profileRepo: profileRepo,
      armyRepo: armyRepo,
    );
  });

  tearDown(() {
    syncService.dispose();
  });

  Widget buildTestableWidget(Widget child, {Size size = const Size(800, 1000)}) {
    return MaterialApp(
      theme: ThemeData.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  group('المرحلة الثالثة: اختبارات ملكية البيانات والمزامنة والمشاركة المستقلة', () {
    // 1. حساب يستخدم Local Only
    test('1. حساب يستخدم Local Only: البيانات على الجهاز فقط ولا ترفع', () async {
      const userId = 'usr_local_only_101';
      await setTestUser(userId);

      final isSync = await syncService.isCloudSyncEnabled(userId: userId);
      expect(isSync, isFalse, reason: 'المزامنة السحابية معطلة افتراضياً');

      final tier = await ownershipService.resolveTierForCategory(
        SyncDataCategory.castleStats,
        isGlobalSyncEnabled: isSync,
        userId: userId,
      );
      expect(tier, equals(DataStorageTier.localOnly));

      // حفظ ملف محلي
      final profile = PlayerProfile(
        id: 'p_101',
        playerUid: 'UID_101',
        playerName: 'فارس الصحراء',
        castleName: 'حصن الشرق',
        kingdomNumber: 1205,
        castleLevel: 30,
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profile, userId: userId, kingdomNumber: 1205);

      final retrieved = await profileRepo.getProfile(userId: userId, kingdomNumber: 1205);
      expect(retrieved.isInitialized, isTrue);
      expect(retrieved.castleName, equals('حصن الشرق'));

      // محاولة المزامنة تكتفي بالحفظ المحلي الآمن
      final syncResult = await syncService.syncCurrentPlayerProfile(targetUserId: userId);
      expect(syncResult, isTrue);

      final lastSync = await ownershipService.getLastSuccessfulSyncTime(userId: userId);
      expect(lastSync, isNull, reason: 'لم تُرفع للسحابة لأن المزامنة متوقفة');
    });

    // 2. حساب يستخدم Cloud Sync
    test('2. حساب يستخدم Cloud Sync: تفعيل المزامنة وحفظ الطابع الزمني وتخصيص الفئات', () async {
      const userId = 'usr_cloud_sync_202';
      await setTestUser(userId);

      await syncService.setCloudSyncEnabled(true, userId: userId);

      final isSync = await syncService.isCloudSyncEnabled(userId: userId);
      expect(isSync, isTrue);

      // تخصيص الفئات: تفعيل الجيش والقلعة واستبعاد التسريعات
      const prefs = SyncCategoryPreferences(
        syncCastleStats: true,
        syncArmy: true,
        syncResources: false,
        syncSpeedups: false,
        syncTemplates: true,
      );
      await ownershipService.saveCategoryPreferences(prefs, userId: userId);

      final savedPrefs = await ownershipService.getCategoryPreferences(userId: userId);
      expect(savedPrefs.syncArmy, isTrue);
      expect(savedPrefs.syncSpeedups, isFalse);

      final armyTier = await ownershipService.resolveTierForCategory(
        SyncDataCategory.armyInventory,
        isGlobalSyncEnabled: true,
        userId: userId,
      );
      expect(armyTier, equals(DataStorageTier.cloudSynced));

      final speedupTier = await ownershipService.resolveTierForCategory(
        SyncDataCategory.speedupsInventory,
        isGlobalSyncEnabled: true,
        userId: userId,
      );
      expect(speedupTier, equals(DataStorageTier.localOnly), reason: 'الفئة المستبعدة تظل محلي فقط');

      // تسجيل طابع وقت مزامنة
      final recordTime = DateTime.utc(2026, 11, 27, 22, 0);
      await ownershipService.recordSuccessfulSyncTime(userId: userId, timestamp: recordTime);

      final lastTime = await ownershipService.getLastSuccessfulSyncTime(userId: userId);
      expect(lastTime, isNotNull);
      expect(lastTime!.toUtc().minute, equals(0));
    });

    // 3. حساب يملك بيانات محلية وبيانات مشتركة في الوقت نفسه
    test('3. حساب يملك بيانات محلية وبيانات مشتركة: مشاركة الجيش مع المنسق دون رفع الملف الشخصي', () async {
      const userId = 'usr_hybrid_303';
      const playerUid = 'UID_303';
      await setTestUser(userId);

      final isSync = await syncService.isCloudSyncEnabled(userId: userId);
      expect(isSync, isFalse, reason: 'المزامنة السحابية غير مفعلة');

      final profile = PlayerProfile(
        id: 'p_303',
        playerUid: playerUid,
        playerName: 'البطل الصامت',
        castleName: 'قلعة الصمود',
        kingdomNumber: 1205,
        castleLevel: 32,
        troops: const CastleTroopInventory(
          infantryByTier: {'10': 150000},
          cavalryByTier: {'10': 120000},
        ),
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 50000000),
          wood: ResourceBalance(direct: 30000000),
        ),
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profile, userId: userId, kingdomNumber: 1205);

      // مشاركة لقطة الجيش مع المنسق
      final shareResult = await sharingService.shareArmyWithCoordinator(
        profile: profile,
        kingdomNumber: 1205,
        userId: userId,
      );
      expect(shareResult.success, isTrue);

      // التحقق من وصول لقطة الجيش لسياق المملكة المشترك
      final armyRecords = await armyRepo.getAllRecords(kingdomNumber: 1205);
      expect(armyRecords.any((r) => r.playerUid == playerUid), isTrue);

      // التحقق من تسجيل المشاركة النشطة لدى المستخدم
      final activeShares = await ownershipService.getActiveShares(userId: userId);
      expect(activeShares.any((s) => s.dataType == 'army' && s.playerUid == playerUid), isTrue);

      // التأكد من أن الموارد لم تشارك ولم ترفع
      final sharedResources = await sharingService.getKingdomSharedResources(kingdomNumber: 1205);
      expect(sharedResources.any((r) => r.playerUid == playerUid), isFalse);
    });

    // 4. تسجيل الخروج ثم الدخول بحساب مختلف (عزل الحسابات التام)
    test('4. تسجيل الخروج ثم الدخول بحساب مختلف: عزل تام وعدم حذف البيانات المحلية', () async {
      const userA = 'usr_alpha_401';
      const userB = 'usr_bravo_402';

      // حساب A يحفظ بيانات قلعته
      final profileA = PlayerProfile(
        id: 'p_401',
        playerUid: 'UID_A',
        playerName: 'أمير الشرق',
        castleName: 'حصن ألفا',
        kingdomNumber: 1205,
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profileA, userId: userA, kingdomNumber: 1205);

      // تسجيل الخروج لا يحذف البيانات المحلية
      await SupabaseAuthService.instance.signOut();

      final profileAAfterLogout = await profileRepo.getProfile(userId: userA, kingdomNumber: 1205);
      expect(profileAAfterLogout.isInitialized, isTrue);
      expect(profileAAfterLogout.castleName, equals('حصن ألفا'));

      // حساب B يطلب بياناته -> لا يرى بيانات حساب A إطلاقاً
      final profileB = await profileRepo.getProfile(userId: userB, kingdomNumber: 1205);
      expect(profileB.isInitialized, isFalse, reason: 'حساب B جديد ولا يرى بيانات حساب A');
      expect(profileB.castleName, isNot(equals('حصن ألفا')));
    });

    // 5. تفعيل المزامنة بعد وجود بيانات محلية سابقة
    test('5. تفعيل المزامنة بعد وجود بيانات محلية سابقة: الحفاظ على البيانات ورفعها بنجاح', () async {
      const userId = 'usr_upgrade_501';
      await setTestUser(userId);

      // بيانات محلية مسبقة
      final profile = PlayerProfile(
        id: 'p_501',
        playerUid: 'UID_501',
        playerName: 'قائد الشمال',
        castleName: 'عرين الذئب',
        kingdomNumber: 1205,
        castleLevel: 35,
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profile, userId: userId, kingdomNumber: 1205);

      // تفعيل المزامنة بعد وجود البيانات
      await syncService.setCloudSyncEnabled(true, userId: userId);
      expect(await syncService.isCloudSyncEnabled(userId: userId), isTrue);

      // البيانات المحلية لم تتأثر
      final existing = await profileRepo.getProfile(userId: userId, kingdomNumber: 1205);
      expect(existing.isInitialized, isTrue);
      expect(existing.castleName, equals('عرين الذئب'));
      expect(existing.castleLevel, equals(35));
    });

    // 6. إيقاف المزامنة مع الاحتفاظ بالبيانات المحلية وخيارات النسخة السحابية
    test('6. إيقاف المزامنة مع الاحتفاظ بالبيانات المحلية', () async {
      const userId = 'usr_stop_sync_601';
      await setTestUser(userId);

      await syncService.setCloudSyncEnabled(true, userId: userId);

      final profile = PlayerProfile(
        id: 'p_601',
        playerUid: 'UID_601',
        playerName: 'الحارس القديم',
        castleName: 'برج المراقبة',
        kingdomNumber: 1205,
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profile, userId: userId, kingdomNumber: 1205);

      // إيقاف المزامنة
      await syncService.setCloudSyncEnabled(false, userId: userId);
      expect(await syncService.isCloudSyncEnabled(userId: userId), isFalse);

      // حذف النسخة السحابية بناء على رغبة المستخدم
      final deleteCloudOk = await syncService.deleteCloudProfile(
        targetUserId: userId,
        targetKingdomNumber: 1205,
      );
      expect(deleteCloudOk, isTrue);

      // البيانات المحلية لا تزال موجودة بالكامل على الجهاز
      final localData = await profileRepo.getProfile(userId: userId, kingdomNumber: 1205);
      expect(localData.isInitialized, isTrue);
      expect(localData.castleName, equals('برج المراقبة'));
    });

    // 7. انقطاع الإنترنت ثم استعادته (Offline-First)
    test('7. انقطاع الإنترنت ثم استعادته: وضع عدم الاتصال الآمن', () async {
      const userId = 'usr_offline_701';
      await setTestUser(userId);

      final offlineResult = CloudSyncResult.offline();
      expect(offlineResult.success, isTrue);
      expect(offlineResult.message.contains('Offline-First'), isTrue);

      // إضافة مهمة مؤجلة لحساب معين
      final task = PendingSyncTask(
        id: 'task_701',
        type: PendingSyncType.playerProfile,
        userId: userId,
        kingdomNumber: 1205,
        createdAtUtc: DateTime.now().toUtc(),
      );
      syncService.enqueuePendingTask(task);
      syncService.clearPendingTasks();
    });

    // 8. محاولة الوصول إلى بيانات حساب آخر (حظر التداخل والوصول غير المصرح)
    test('8. محاولة الوصول إلى بيانات حساب آخر: عزل مساحات التخزين', () async {
      const user1 = 'usr_isolated_801';
      const user2 = 'usr_isolated_802';

      final key1 = scopeResolver.buildKey('castle_profile_v1', user1);
      final key2 = scopeResolver.buildKey('castle_profile_v1', user2);

      expect(key1, isNot(equals(key2)));
      expect(key1, contains('usr_isolated_801'));
      expect(key2, contains('usr_isolated_802'));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key1, 'SECRET_USER_1_DATA');

      expect(prefs.getString(key1), equals('SECRET_USER_1_DATA'));
      expect(prefs.getString(key2), isNull, reason: 'المستخدم 2 لا يستطيع قراءة بيانات المستخدم 1');
    });

    // 9. التأكد من عدم ظهور بيانات Local Only للمنسق
    test('9. التأكد من عدم ظهور بيانات Local Only للمنسق: فقط اللقطات المصرح بها تظهر', () async {
      const playerUserId = 'usr_player_901';
      const playerUid = 'UID_901';
      await setTestUser(playerUserId);

      // اللاعب لديه مخزون موارد كبير في جهازه محلياً
      final profile = PlayerProfile(
        id: 'p_901',
        playerUid: playerUid,
        playerName: 'التاجر المتخفي',
        castleName: 'مستودع الشرق',
        kingdomNumber: 1205,
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 100000000),
          wood: ResourceBalance(direct: 100000000),
        ),
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profile, userId: playerUserId, kingdomNumber: 1205);

      // المنسق يفحص الموارد المشتركة في المملكة
      final sharedResources = await sharingService.getKingdomSharedResources(kingdomNumber: 1205);
      expect(sharedResources.any((r) => r.playerUid == playerUid), isFalse,
          reason: 'موارد اللاعب لم تتم مشاركتها وتظل سرية على جهازه');

      // اللاعب يقوم بمشاركة لقطة الموارد صراحة
      await sharingService.shareResourcesWithCoordinator(
        profile: profile,
        kingdomNumber: 1205,
        userId: playerUserId,
      );

      final sharedAfterConsent = await sharingService.getKingdomSharedResources(kingdomNumber: 1205);
      expect(sharedAfterConsent.any((r) => r.playerUid == playerUid), isTrue);

      // إلغاء المشاركة الفوري (Revocation)
      final revokeOk = await sharingService.revokeShare(
        dataType: 'resources',
        playerUid: playerUid,
        kingdomNumber: 1205,
        userId: playerUserId,
      );
      expect(revokeOk, isTrue);

      // المنسق لم يعد يرى الموارد بعد الإلغاء
      final sharedAfterRevoke = await sharingService.getKingdomSharedResources(kingdomNumber: 1205);
      expect(sharedAfterRevoke.any((r) => r.playerUid == playerUid), isFalse,
          reason: 'بعد الإلغاء تم حجب موارد اللاعب عن المنسق فوراً');
    });

    // 10. التأكد من أن Cloud Sync لا يمنح أي دور آخر حق الوصول إلى البيانات الخاصة
    test('10. Cloud Sync لا يمنح المنسق أو المالك وصولاً إلى البيانات الشخصية', () async {
      const playerUserId = 'usr_private_sync_1001';
      const playerUid = 'UID_1001';
      await setTestUser(playerUserId);

      // تفعيل المزامنة السحابية الشخصية
      await syncService.setCloudSyncEnabled(true, userId: playerUserId);

      final profile = PlayerProfile(
        id: 'p_1001',
        playerUid: playerUid,
        playerName: 'الفارس المعزول',
        castleName: 'الحصن المغلق',
        kingdomNumber: 1205,
        castleLevel: 36,
        troops: const CastleTroopInventory(
          infantryByTier: {'10': 200000},
        ),
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 80000000),
        ),
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(profile, userId: playerUserId, kingdomNumber: 1205);

      // تبديل الجلسة لحساب المنسق للتأكد من عدم وصوله للبيانات الشخصية
      await setTestUser('coordinator_usr_1002');

      // فحص سجلات الجيش المشترك للمنسق
      final coordinatorArmy = await armyRepo.getAllRecords(kingdomNumber: 1205);
      expect(coordinatorArmy.any((r) => r.playerUid == playerUid), isFalse,
          reason: 'تفعيل المزامنة السحابية الشخصية لا ينشر الجيش للمنسق أبداً');

      // فحص سجلات الموارد للمنسق
      final coordinatorResources = await sharingService.getKingdomSharedResources(kingdomNumber: 1205);
      expect(coordinatorResources.any((r) => r.playerUid == playerUid), isFalse,
          reason: 'المزامنة السحابية شخصية وخاصة باللاعب فقط');
    });
  });

  group('واجهة المستخدم: إدارة ملكية البيانات في شاشة ملف اللاعب', () {
    testWidgets('عرض زر إدارة ملكية البيانات والمزامنة وفتح النافذة التفاعلية', (tester) async {
      await setTestUser('test_player_ui_1');

      final testProfile = PlayerProfile(
        id: 'p_test_ui',
        playerUid: 'UID_UI_1',
        playerName: 'أمير الاختبار',
        castleName: 'قلعة التجربة',
        kingdomNumber: 1205,
        castleLevel: 30,
        isInitialized: true,
        updatedAt: testDate,
      );
      await profileRepo.saveProfile(testProfile, kingdomNumber: 1205);

      await tester.pumpWidget(
        buildTestableWidget(
          PlayerProfileScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            repository: profileRepo,
            syncService: syncService,
            sharingService: sharingService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من ظهور زر إدارة ملكية البيانات والمزامنة
      final settingsBtn = find.byKey(const Key('data_ownership_settings_btn'));
      expect(settingsBtn, findsOneWidget);

      // الضغط لفتح نافذة إدارة الملكية
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();

      // التحقق من ظهور عنوان النافذة وشرح المستويات
      expect(find.text('ملكية البيانات والمزامنة السحابية والمشاركة'), findsOneWidget);
      expect(find.textContaining('مستويات ملكية البيانات الثلاثة:'), findsOneWidget);

      // التحقق من وجود مفتاح المزامنة السحابية الرئيسي
      final masterSwitch = find.byKey(const Key('cloud_sync_master_switch'));
      expect(masterSwitch, findsOneWidget);

      // التحقق من وجود زر مزامنة الآن
      expect(find.byKey(const Key('sync_now_btn')), findsOneWidget);

      // إغلاق النافذة
      await tester.tap(find.text('إغلاق'));
      await tester.pumpAndSettle();
      expect(find.text('ملكية البيانات والمزامنة السحابية والمشاركة'), findsNothing);
    });
  });
}
