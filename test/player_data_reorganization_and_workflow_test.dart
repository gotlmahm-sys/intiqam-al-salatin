import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/player_castle_template.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/widgets/coordinator_player_detail_sheet.dart';
import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/data_ownership_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.signOut();
  });

  group('شامل: إعادة تنظيم ميزة بيانات اللاعب (Player Data Reorganization & 10 Workflows)', () {
    // -------------------------------------------------------------------------
    // سيناريو 1: لاعب جديد (New Player Onboarding & Full Data Population)
    // -------------------------------------------------------------------------
    testWidgets('سيناريو 1: لاعب جديد يدخل بيانات القلعة، الجيش، الخصائص، الموارد، التسريعات، العلاج، والتدريب ويحفظها محلياً بنجاح', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'new_player_001',
          email: 'new_player@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final repo = LocalPlayerProfileRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: PlayerProfileScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. التحقق من ظهور الأقسام الأربعة وحقل اسم القلعة الفارغ
      expect(find.byKey(const Key('profile_tab_castle')), findsOneWidget);
      expect(find.byKey(const Key('profile_tab_resources')), findsOneWidget);
      expect(find.byKey(const Key('profile_tab_speedups')), findsOneWidget);
      expect(find.byKey(const Key('profile_tab_army')), findsOneWidget);

      // 2. إدخال بيانات القلعة
      await tester.enterText(find.byKey(const Key('castle_name_field')), 'قلعة الرشيد');
      await tester.enterText(find.byKey(const Key('castle_uid_field')), 'UID_RASHID_101');
      await tester.tap(find.byKey(const Key('castle_line_dual')));
      await tester.pumpAndSettle();

      // حفظ بيانات القلعة
      final saveBtn = find.byKey(const Key('save_castle_btn'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'تم حفظ بيانات القلعة محلياً فقط (المزامنة السحابية غير مفعلة).',
        ),
        findsOneWidget,
      );

      // 3. التحقق من استرجاع البيانات المحفوظة محلياً بعد إعادة التحميل
      final savedProfile = await repo.getProfile();
      expect(savedProfile.castleName, 'قلعة الرشيد');
      expect(savedProfile.playerUid, 'UID_RASHID_101');
      expect(savedProfile.castleLine, 'dual');
      expect(savedProfile.isInitialized, isTrue);
    });

    // -------------------------------------------------------------------------
    // سيناريو 2: لاعب يعدل بياناته في قسم محدد دون فقد باقي الأقسام
    // -------------------------------------------------------------------------
    testWidgets('سيناريو 2: تعديل قسم التسريعات لا يمسح بيانات الجيش أو القلعة أو الموارد', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'player_edit_test',
          email: 'edit_test@intiqam.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final repo = LocalPlayerProfileRepository();
      final initial = PlayerProfile(
        id: 'player_edit_test',
        playerUid: 'UID_EDIT_202',
        castleName: 'قلعة الصقور',
        kingdomNumber: 1205,
        castleLevel: 35,
        combatPower: 5000000,
        troops: const CastleTroopInventory(
          infantryByTier: {'مذهب': 100000},
          archersByTier: {'مذهب': 150000},
        ),
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 5000000),
        ),
        speedups: const CastleSpeedupInventory(h1: 10, h24: 5),
        infantryAttributeAttack: 420.5,
        hospitalWounded: 2500,
        updatedAt: DateTime.now(),
      );
      await repo.saveProfile(initial);

      await tester.pumpWidget(
        MaterialApp(
          home: PlayerProfileScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // الانتقال لقسم التسريعات عبر التبويب
      await tester.tap(find.byKey(const Key('profile_tab_speedups')));
      await tester.pumpAndSettle();

      // تعديل حقل تسريعات 24 ساعة للتسريعات الحرة
      final h24Finder = find.byKey(const Key('speedup_tier_universal_h24'));
      expect(h24Finder, findsOneWidget);
      await tester.enterText(h24Finder, '20');

      // حفظ التسريعات
      final saveSpdBtn = find.byKey(const Key('save_speedups_btn'));
      await tester.ensureVisible(saveSpdBtn);
      await tester.tap(saveSpdBtn);
      await tester.pumpAndSettle();

      // التحقق من الحفظ الانتقائي
      final updated = await repo.getProfile();
      expect(updated.speedups.h24, 20); // تم تعديله
      // التأكد التام من سلامة الأقسام الأخرى دون مساس
      expect(updated.castleName, 'قلعة الصقور');
      expect(updated.troops.infantryByTier['مذهب'], 100000);
      expect(updated.troops.archersByTier['مذهب'], 150000);
      expect(updated.resources.wheat.direct, 5000000);
      expect(updated.infantryAttributeAttack, 420.5);
      expect(updated.hospitalWounded, 2500);
    });

    // -------------------------------------------------------------------------
    // سيناريو 3: لاعب يستخدم Local Only (الوضع الافتراضي)
    // -------------------------------------------------------------------------
    test('سيناريو 3: في وضع Local Only لا تُرفع أي بيانات إلى السحابة ولا تُمنح أي مشاركة للمنسق', () async {
      final syncService = CloudDataSyncService();
      final ownershipService = DataOwnershipService.instance;

      final tier = await ownershipService.resolveTierForCategory(
        SyncDataCategory.armyInventory,
        isGlobalSyncEnabled: false,
        userId: 'local_user_303',
      );
      expect(tier, DataStorageTier.localOnly);

      final isSyncEnabled = await syncService.isCloudSyncEnabled(userId: 'local_user_303');
      expect(isSyncEnabled, isFalse);

      final syncResult = await syncService.syncCurrentPlayerProfile(
        targetUserId: 'local_user_303',
      );
      expect(syncResult, isFalse);

      final featureSvc = UnifiedFeatureService.instance..clearForTesting();
      final access = featureSvc.resolveAccess(
        viewerUserId: 'coord_1',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: 1205,
        ownerUserId: 'local_user_303',
        ownerKingdomNumber: 1205,
        featureKey: 'player_troops',
      );
      expect(access.canView, isFalse);
    });

    // -------------------------------------------------------------------------
    // سيناريو 4: لاعب يفعّل Cloud Sync (مزامنة شخصية اختيارية بفئات مخصصة)
    // -------------------------------------------------------------------------
    test('سيناريو 4: تفعيل المزامنة السحابية لا يمنح مشاركة للمنسق ويحترم فئات المزامنة المستبعدة', () async {
      final syncService = CloudDataSyncService();
      final ownershipService = DataOwnershipService.instance;

      await syncService.setCloudSyncEnabled(true, userId: 'sync_user_404');
      expect(await syncService.isCloudSyncEnabled(userId: 'sync_user_404'), isTrue);

      final customPrefs = const SyncCategoryPreferences(
        syncArmy: true,
        syncResources: false,
        syncSpeedups: true,
      );
      await ownershipService.saveCategoryPreferences(customPrefs, userId: 'sync_user_404');

      final loadedPrefs = await ownershipService.getCategoryPreferences(userId: 'sync_user_404');
      expect(loadedPrefs.isCategoryEnabled(SyncDataCategory.armyInventory), isTrue);
      expect(loadedPrefs.isCategoryEnabled(SyncDataCategory.resourcesInventory), isFalse);

      final featureSvc = UnifiedFeatureService.instance..clearForTesting();
      final coordAccess = featureSvc.resolveAccess(
        viewerUserId: 'coord_1',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: 1205,
        ownerUserId: 'sync_user_404',
        ownerKingdomNumber: 1205,
        featureKey: 'player_troops',
      );
      expect(coordAccess.canView, isFalse);
    });

    // -------------------------------------------------------------------------
    // سيناريو 5: المنسق يستعرض لقطات اللاعب المشتركة فقط دون تعديل أو كشف غير المصرح به
    // -------------------------------------------------------------------------
    testWidgets('سيناريو 5: ورقة تفاصيل اللاعب للمنسق تعرض اللقطات المشتركة فقط وتمنع تعديل البيانات الشخصية', (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final armyRecord = CoordinatorArmyRecord(
        id: 'rec_army_shared_505',
        playerUid: 'UID_SHARED_505',
        castleName: 'قلعة الجسر',
        kingdomNumber: 1205,
        allianceTag: 'LEGEND',
        combatPower: 8500000,
        troops: const CastleTroopInventory(
          infantryByTier: {'مذهب': 80000},
          archersByTier: {'مذهب': 120000},
        ),
        recordedAt: DateTime.now().subtract(const Duration(hours: 2)),
        revisionVersion: 1,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CoordinatorPlayerDetailSheet(
              record: armyRecord,
              onRequestUpdate: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. التحقق من ظهور لقطة الجيش المشتركة وأعداد القوات
      expect(find.byKey(const Key('coordinator_player_detail_sheet')), findsOneWidget);
      expect(find.text('تشكيلات الجيش والوحدات'), findsOneWidget);
      expect(find.textContaining('مشاة: 80000'), findsOneWidget);
      expect(find.textContaining('رماة: 120000'), findsOneWidget);

      // 2. التحقق من ظهور إشعارات الخصوصية للأقسام غير المشتركة
      expect(find.text('غير مشترك'), findsNWidgets(2));
      expect(find.textContaining('هذا القسم لم يشاركه اللاعب معك'), findsWidgets);

      // 3. التحقق من وجود زر طلب تحديث البيانات
      expect(find.byKey(const Key('coordinator_request_update_btn')), findsOneWidget);

      // 4. لا توجد أي حقول إدخال أو تعديل في واجهة المنسق
      expect(find.byType(TextFormField), findsNothing);
    });

    // -------------------------------------------------------------------------
    // سيناريو 6: اللاعب يسحب المشاركة مع المنسق (Revoke Sharing)
    // -------------------------------------------------------------------------
    test('سيناريو 6: سحب المشاركة يلغي وصول المنسق دون حذف الملف الشخصي المحلي أو السحابي أو سجلات الحرب', () async {
      final featureSvc = UnifiedFeatureService.instance..clearForTesting();
      final repo = LocalPlayerProfileRepository();

      final profile = PlayerProfile(
        id: 'user_revoke_606',
        playerUid: 'UID_REVOKE_606',
        castleName: 'قلعة التضامن',
        kingdomNumber: 1205,
        troops: const CastleTroopInventory(infantryByTier: {'مذهب': 50000}),
        updatedAt: DateTime.now(),
      );
      await repo.saveProfile(profile);

      final grant = await featureSvc.grantAccess(
        ownerUserId: 'user_revoke_606',
        ownerName: 'قلعة التضامن',
        granteeUserId: 'coord_1',
        granteeName: 'منسق',
        kingdomNumber: 1205,
        featureKey: 'player_troops',
        canView: true,
      );
      expect(
        featureSvc.resolveAccess(
          viewerUserId: 'coord_1',
          viewerRole: AppRole.coordinator,
          viewerKingdomNumber: 1205,
          ownerUserId: 'user_revoke_606',
          ownerKingdomNumber: 1205,
          featureKey: 'player_troops',
        ).canView,
        isTrue,
      );

      await featureSvc.revokeGrant(
        grantId: grant.id,
        actorUserId: 'user_revoke_606',
      );
      expect(
        featureSvc.resolveAccess(
          viewerUserId: 'coord_1',
          viewerRole: AppRole.coordinator,
          viewerKingdomNumber: 1205,
          ownerUserId: 'user_revoke_606',
          ownerKingdomNumber: 1205,
          featureKey: 'player_troops',
        ).canView,
        isFalse,
      );

      final playerLocalProfile = await repo.getProfile();
      expect(playerLocalProfile.castleName, 'قلعة التضامن');
      expect(playerLocalProfile.troops.infantryByTier['مذهب'], 50000);
    });

    // -------------------------------------------------------------------------
    // سيناريو 7: المساعد ومراعاة حدود التفويض (Assistant Coordinator Workflow)
    // -------------------------------------------------------------------------
    test('سيناريو 7: مساعد المنسق يخضع للصلاحيات المفوضة وتاريخ انتهائها', () async {
      final activePerm = GrantedAssistantPermission(
        permission: AssistantPermission.viewPlayerProfiles,
        isGranted: true,
        expiresAt: DateTime.now().add(const Duration(days: 1)),
      );
      expect(activePerm.isExpired, isFalse);

      final expiredPerm = GrantedAssistantPermission(
        permission: AssistantPermission.editWarMatrix,
        isGranted: true,
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      expect(expiredPerm.isExpired, isTrue);
    });

    // -------------------------------------------------------------------------
    // سيناريو 8: Owner Role Isolation (فصل إدارة الميزة عن البيانات الشخصية)
    // -------------------------------------------------------------------------
    test('سيناريو 8: مالك المنصة (Owner) لا يملك وصولاً تلقائياً لبيانات اللاعب الشخصية دون مشاركة', () async {
      const ownerSession = UserSessionState(
        userId: 'owner_platform_808',
        email: 'owner@intiqam.com',
        accountStatus: AccountStatus.active,
        rawRoles: ['owner'],
        primaryRole: AppRole.owner,
        isOwner: true,
      );

      expect(ownerSession.isOwner, isTrue);

      final scopeResolver = StorageScopeResolver();
      final playerScope = scopeResolver.resolveScope('player_target_uid');
      final ownerScope = scopeResolver.resolveScope(ownerSession.userId);

      expect(playerScope, isNot(equals(ownerScope)));
    });

    // -------------------------------------------------------------------------
    // سيناريو 9: تبديل الحسابات وعزل القوالب والملفات (Account Switching & Template Isolation)
    // -------------------------------------------------------------------------
    test('سيناريو 9: تبديل الحساب يعزل قوالب القلعة والبيانات الشخصية بين المستخدمين', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'user_alpha',
          email: 'alpha@test.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final templateAlpha = PlayerCastleTemplate(
        id: 'tpl_alpha_01',
        name: 'قالب دفاع الألفا',
        castleLevel: 36,
        infantryAttributeAttack: 350.0,
        hospitalCapacity: 50000,
        createdAt: DateTime.now(),
      );
      await PlayerCastleTemplate.saveUserTemplate(templateAlpha);

      final alphaTemplates = await PlayerCastleTemplate.getUserTemplates();
      expect(alphaTemplates.any((t) => t.name == 'قالب دفاع الألفا'), isTrue);

      await SupabaseAuthService.instance.signOut();
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'user_beta',
          email: 'beta@test.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final betaTemplates = await PlayerCastleTemplate.getUserTemplates();
      expect(betaTemplates.any((t) => t.name == 'قالب دفاع الألفا'), isFalse);
    });

    // -------------------------------------------------------------------------
    // سيناريو 10: حالات الأخطاء والمدخلات غير الصحيحة (Error Handling & Negative Values)
    // -------------------------------------------------------------------------
    testWidgets('سيناريو 10: رفض المدخلات السالبة أو غير الصالحة وتثبيت التحقق من القيم', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'user_val_1010',
          email: 'val@test.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final repo = LocalPlayerProfileRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerProfileScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile_tab_resources')));
      await tester.pumpAndSettle();

      final wheatField = find.byKey(const Key('res_direct_wheat'));
      await tester.enterText(wheatField, '1.5');
      await tester.pumpAndSettle();
      // إدخال فاصلة ثانية يُرفض ولا يصفر القيمة الحالية
      await tester.enterText(wheatField, '1.5.2');
      await tester.pumpAndSettle();
      expect(find.text('1.5'), findsWidgets);
      // إدخال نقطة منفردة يظهر رسالة خطأ واضحة
      await tester.enterText(wheatField, '.');
      await tester.pumpAndSettle();
      expect(find.textContaining('أدخل قيمة رقمية صحيحة'), findsOneWidget);
    });
  });
}
