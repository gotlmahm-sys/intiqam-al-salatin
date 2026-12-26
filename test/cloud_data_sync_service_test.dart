import 'dart:typed_data';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CloudDataSyncService Offline-First Tests', () {
    setUp(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord_test_user',
        email: 'coord@kingdom.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
      SharedPreferences.setMockInitialValues({});
    });

    test(
      '1. Sync service defaults to offline mode when cloud client is null',
      () async {
        final syncService = CloudDataSyncService();
        expect(syncService.isCloudAvailable, isFalse);

        final result = await syncService.performFullSync();
        expect(result.success, isTrue);
        expect(result.message.contains('Offline-First'), isTrue);
      },
    );

    test('2. Player profile sync does not fail in offline mode and preserves local state', () async {
      final profileRepo = LocalPlayerProfileRepository();
      final original = await profileRepo.getProfile();
      await profileRepo.saveProfile(
        original.copyWith(playerUid: 'test_uid_999', playerName: 'سلطان العرب'),
      );

      final syncService = CloudDataSyncService(profileRepo: profileRepo);
      final success = await syncService.syncCurrentPlayerProfile();
      expect(success, isTrue);

      final after = await profileRepo.getProfile();
      expect(after.playerUid, 'test_uid_999');
      expect(after.playerName, 'سلطان العرب');
    });

    test(
      '3. War records and coordinator army data sync smoothly offline',
      () async {
        final warRepo = LocalWarRepository();
        await warRepo.saveWar(
          WarEntity(
            id: 'war_sync_test_1',
            title: 'معركة الدفاع الكبرى',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 24,
            updateCount: 4,
            graceMinutes: 15,
            entryMode: EntryMode.duringInterval,
            coordinatorInstructions: 'تعليمات المعركة',
          ),
        );

        final armyRepo = LocalCoordinatorArmyRepository();
        final syncService = CloudDataSyncService(
          warRepo: warRepo,
          armyRepo: armyRepo,
        );

        final count = await syncService.syncWars();
        expect(count, greaterThanOrEqualTo(1));
      },
    );

    test('4. Storage attachment upload enforces 5MB size limit', () async {
      final syncService = CloudDataSyncService();
      // إنشاء مصفوفة بايت تتجاوز 5 ميجابايت (5 * 1024 * 1024 + 1)
      final oversizedBytes = Uint8List(5 * 1024 * 1024 + 10);

      expect(
        () => syncService.uploadWarAttachment(
          warId: 'war_test',
          fileName: 'oversized_report.pdf',
          fileBytes: oversizedBytes,
          mimeType: 'application/pdf',
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('5 ميجابايت'),
          ),
        ),
      );
    });

    test('5. RBACAuthorityManager enforces server delegation boundaries', () {
      // 1. عزل المالك: محظور عليه قراءة بيانات قلاع اللاعبين التكتيكية
      expect(
        RBACAuthorityManager.canAccessPlayerTacticalRecords(
          viewerRole: AppRole.owner,
          viewerId: 'owner_user_id',
          targetPlayerId: 'player_user_id',
          isPlayerPrivacyEnabled: false,
        ),
        isFalse,
      );

      // 2. خصوصية اللاعب: إذا كانت مفعلة يُحجب عن المنسق
      expect(
        RBACAuthorityManager.canAccessPlayerTacticalRecords(
          viewerRole: AppRole.coordinator,
          viewerId: 'coord_id',
          targetPlayerId: 'player_id',
          isPlayerPrivacyEnabled: true,
        ),
        isFalse,
      );

      // 3. خصوصية اللاعب: إذا كانت غير مفعلة يحق للمنسق
      expect(
        RBACAuthorityManager.canAccessPlayerTacticalRecords(
          viewerRole: AppRole.coordinator,
          viewerId: 'coord_id',
          targetPlayerId: 'player_id',
          isPlayerPrivacyEnabled: false,
        ),
        isTrue,
      );

      // 4. إنشاء الممالك: محصور حصراً بمالك النظام
      expect(RBACAuthorityManager.canCreateKingdom(AppRole.owner), isTrue);
      expect(
        RBACAuthorityManager.canCreateKingdom(AppRole.kingdomOwner),
        isFalse,
      );
      expect(
        RBACAuthorityManager.canCreateKingdom(AppRole.coordinator),
        isFalse,
      );

      // 5. صلاحيات المساعد الجزئية الفعلية
      final assistantPerms = {
        AssistantPermission.viewPlayerProfiles,
        AssistantPermission.reviewAndApprove,
      };

      // يملك الصلاحيات الممنوحة له فقط
      expect(
        RBACAuthorityManager.canReviewAndApprove(
          role: AppRole.assistantCoordinator,
          assistantPermissions: assistantPerms,
        ),
        isTrue,
      );

      // لا يملك الصلاحيات غير المفوض بها
      expect(
        RBACAuthorityManager.canInputOnBehalf(
          role: AppRole.assistantCoordinator,
          assistantPermissions: assistantPerms,
        ),
        isFalse,
      );

      expect(
        RBACAuthorityManager.canOpenCloseIntervals(
          role: AppRole.assistantCoordinator,
          assistantPermissions: assistantPerms,
        ),
        isFalse,
      );
    });

    test(
      '6. REQ-42 Player Privacy enforcement and sync compatibility',
      () async {
        final profileRepo = LocalPlayerProfileRepository();
        final base = await profileRepo.getProfile();

        // تجربة حفظ القلعة مع تفعيل الخصوصية (الافتراضي)
        await profileRepo.saveProfile(base.copyWith(isPrivacyEnabled: true));
        final syncService = CloudDataSyncService(profileRepo: profileRepo);
        final syncSuccess = await syncService.syncCurrentPlayerProfile();
        expect(syncSuccess, isTrue);

        var current = await profileRepo.getProfile();
        expect(current.isPrivacyEnabled, isTrue);
        expect(
          RBACAuthorityManager.canAccessPlayerTacticalRecords(
            viewerRole: AppRole.coordinator,
            viewerId: 'coord_1',
            targetPlayerId: current.id,
            isPlayerPrivacyEnabled: current.isPrivacyEnabled,
          ),
          isFalse,
        );

        // تجربة إلغاء الخصوصية ومزامنة الحالة
        await profileRepo.saveProfile(base.copyWith(isPrivacyEnabled: false));
        final syncSuccess2 = await syncService.syncCurrentPlayerProfile();
        expect(syncSuccess2, isTrue);

        current = await profileRepo.getProfile();
        expect(current.isPrivacyEnabled, isFalse);
        expect(
          RBACAuthorityManager.canAccessPlayerTacticalRecords(
            viewerRole: AppRole.coordinator,
            viewerId: 'coord_1',
            targetPlayerId: current.id,
            isPlayerPrivacyEnabled: current.isPrivacyEnabled,
          ),
          isTrue,
        );
      },
    );
  });
}
