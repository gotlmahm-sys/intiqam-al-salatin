import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/rbac/services/audit_repository.dart';

void main() {
  group('Phase E: RBAC, Permissions Matrix & Audit Trail Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      '1. Owner Isolation: Owner cannot access private player castle records',
      () {
        final canAccess = RBACAuthorityManager.canAccessPlayerTacticalRecords(
          viewerRole: AppRole.owner,
          viewerId: 'owner_user_1',
          targetPlayerId: 'player_user_99',
          isPlayerPrivacyEnabled: false,
        );

        // يمنع وصول المالك لقلاع اللاعبين الميدانية دون سياق إداري
        expect(canAccess, isFalse);
      },
    );

    test('2. Player Privacy Toggle (ON/OFF) enforcement', () {
      // عندما تكون الخصوصية مفعلة (ON)، يُمنع المنسق من القراءة
      final accessBlocked = RBACAuthorityManager.canAccessPlayerTacticalRecords(
        viewerRole: AppRole.coordinator,
        viewerId: 'coord_1',
        targetPlayerId: 'player_99',
        isPlayerPrivacyEnabled: true,
      );
      expect(accessBlocked, isFalse);

      // عندما تكون الخصوصية مغلقة (OFF)، يُسمح للمنسق بالمشاهدة
      final accessAllowed = RBACAuthorityManager.canAccessPlayerTacticalRecords(
        viewerRole: AppRole.coordinator,
        viewerId: 'coord_1',
        targetPlayerId: 'player_99',
        isPlayerPrivacyEnabled: false,
      );
      expect(accessAllowed, isTrue);

      // اللاعب نفسه يملك الوصول دائماً حتى مع تشغيل الخصوصية
      final selfAccess = RBACAuthorityManager.canAccessPlayerTacticalRecords(
        viewerRole: AppRole.player,
        viewerId: 'player_99',
        targetPlayerId: 'player_99',
        isPlayerPrivacyEnabled: true,
      );
      expect(selfAccess, isTrue);
    });

    test('3. Assistant Coordinator granular permissions verification', () {
      final granted = {
        AssistantPermission.viewPlayerProfiles,
        AssistantPermission.inputOnBehalf,
      };

      // يملك صلاحية viewPlayerProfiles
      expect(
        RBACAuthorityManager.hasAssistantPermission(
          role: AppRole.assistantCoordinator,
          grantedPermissions: granted,
          requiredPermission: AssistantPermission.viewPlayerProfiles,
        ),
        isTrue,
      );

      // لا يملك صلاحية openCloseIntervals
      expect(
        RBACAuthorityManager.hasAssistantPermission(
          role: AppRole.assistantCoordinator,
          grantedPermissions: granted,
          requiredPermission: AssistantPermission.openCloseIntervals,
        ),
        isFalse,
      );

      // المنسق يملك جميع الصلاحيات تلقائياً
      expect(
        RBACAuthorityManager.hasAssistantPermission(
          role: AppRole.coordinator,
          grantedPermissions: const {},
          requiredPermission: AssistantPermission.openCloseIntervals,
        ),
        isTrue,
      );
    });

    test('4. Append-Only Audit Trail retention and logging', () async {
      final repo = LocalAuditRepository();

      final entry1 = AuditLogEntry(
        id: 'audit_1',
        actorId: 'coordinator_12',
        actorRole: AppRole.coordinator,
        actionType: 'freeze_war',
        targetEntity: 'war_88',
        details: 'تجميد فترة الحرب رقم 3',
        timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
      );

      final entry2 = AuditLogEntry(
        id: 'audit_2',
        actorId: 'kingdom_owner_1',
        actorRole: AppRole.kingdomOwner,
        actionType: 'grant_permission',
        targetEntity: 'assistant_4',
        details: 'منح صلاحية إدارة الخصوم للمساعد',
        timestamp: DateTime.now(),
      );

      await repo.appendLog(entry1);
      await repo.appendLog(entry2);

      final logs = await repo.getAuditLogs();
      expect(logs.length, 2);
      expect(logs.first.id, 'audit_2'); // الأحدث أولاً
      expect(logs.first.actionType, 'grant_permission');
      expect(logs.last.id, 'audit_1');
      expect(logs.last.actionType, 'freeze_war');
    });
  });
}
