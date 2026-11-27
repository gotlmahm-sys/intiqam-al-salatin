import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/speedup_consumption_record.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/speedup_consumption_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/rbac/services/audit_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
  });

  tearDown(() {
    SupabaseAuthService.resetForTesting();
  });

  group('REQ-17: SpeedupConsumptionRecord Model Tests', () {
    test('1. Creates valid consumption record and computes minutes/hours accurately', () {
      final record = SpeedupConsumptionRecord(
        id: 'rec_1',
        speedupType: 'universal',
        tierKey: 'h1',
        quantity: 5,
        battleTitle: 'معركة قصر الخلافة',
      );

      expect(record.id, 'rec_1');
      expect(record.speedupType, 'universal');
      expect(record.speedupTypeLabel, 'تسريع حر');
      expect(record.tierKey, 'h1');
      expect(record.tierLabel, '1 ساعة');
      expect(record.minutesPerUnit, 60);
      expect(record.quantity, 5);
      expect(record.totalMinutes, 300);
      expect(record.totalHours, 5.0);
      expect(record.battleTitle, 'معركة قصر الخلافة');
      expect(record.timestamp, isNotNull);
    });

    test('2. Defaults battle title to empty string if omitted', () {
      final record = SpeedupConsumptionRecord(
        id: 'rec_2',
        speedupType: 'training',
        tierKey: 'h8',
        quantity: 2,
      );

      expect(record.battleTitle, '');
      expect(record.totalHours, 16.0);
    });

    test(
      '3. Rejects non-positive or negative quantities with ArgumentError',
      () {
        expect(
          () => SpeedupConsumptionRecord(
            id: 'invalid_0',
            speedupType: 'healing',
            tierKey: 'h1',
            quantity: 0,
          ),
          throwsArgumentError,
        );

        expect(
          () => SpeedupConsumptionRecord(
            id: 'invalid_neg',
            speedupType: 'healing',
            tierKey: 'h1',
            quantity: -3,
          ),
          throwsArgumentError,
        );
      },
    );

    test('4. Correctly serializes to and deserializes from Map and JSON', () {
      final record = SpeedupConsumptionRecord(
        id: 'rec_json',
        userId: 'usr_777',
        kingdomNumber: 700,
        speedupType: 'boxes2h',
        tierKey: 'boxes2h',
        quantity: 10,
        battleTitle: 'حرب المجد الشاملة',
        notes: 'تم استهلاكها أثناء تعزيز البوابة',
        timestamp: DateTime.utc(2026, 10, 20, 14, 30),
      );

      final map = record.toMap();
      final fromMap = SpeedupConsumptionRecord.fromMap(map);
      expect(fromMap.id, record.id);
      expect(fromMap.userId, 'usr_777');
      expect(fromMap.kingdomNumber, 700);
      expect(fromMap.speedupType, 'boxes2h');
      expect(fromMap.quantity, 10);
      expect(fromMap.totalHours, 20.0);
      expect(fromMap.battleTitle, 'حرب المجد الشاملة');
      expect(fromMap.notes, 'تم استهلاكها أثناء تعزيز البوابة');
      expect(fromMap.timestamp, DateTime.utc(2026, 10, 20, 14, 30));

      final jsonStr = record.toJson();
      final fromJson = SpeedupConsumptionRecord.fromJson(jsonStr);
      expect(fromJson.id, record.id);
      expect(fromJson.totalHours, 20.0);
    });
  });

  group('REQ-17: LocalSpeedupConsumptionRepository & PlayerProfileRepository Integration Tests', () {
    test('1. Saves records and orders them chronologically (descending - newest first)', () async {
      final repo = LocalSpeedupConsumptionRepository();

      final now = DateTime.now().toUtc();
      final r1 = SpeedupConsumptionRecord(
        id: 'r_old',
        speedupType: 'universal',
        tierKey: 'h1',
        quantity: 2,
        battleTitle: 'مناوشة الصباح',
        timestamp: now.subtract(const Duration(days: 10)),
      );
      final r2 = SpeedupConsumptionRecord(
        id: 'r_newest',
        speedupType: 'training',
        tierKey: 'h24',
        quantity: 1,
        battleTitle: 'حرب المساء الكبرى',
        timestamp: now.subtract(const Duration(hours: 1)),
      );
      final r3 = SpeedupConsumptionRecord(
        id: 'r_middle',
        speedupType: 'healing',
        tierKey: 'h2',
        quantity: 3,
        battleTitle: 'حصار الظهيرة',
        timestamp: now.subtract(const Duration(days: 3)),
      );

      await repo.addConsumptionRecord(r1);
      await repo.addConsumptionRecord(r2);
      await repo.addConsumptionRecord(r3);

      final records = await repo.getConsumptionRecords();
      expect(records.length, 3);
      expect(records[0].id, 'r_newest');
      expect(records[1].id, 'r_middle');
      expect(records[2].id, 'r_old');
    });

    test(
      '2. Accurately calculates total hours consumed within 90 days',
      () async {
        final repo = LocalSpeedupConsumptionRepository();
        final now = DateTime.now().toUtc();

        // r1: 2 pieces of 1h = 2h
        await repo.addConsumptionRecord(
          SpeedupConsumptionRecord(
            id: 'r_1',
            speedupType: 'universal',
            tierKey: 'h1',
            quantity: 2,
            timestamp: now.subtract(const Duration(days: 5)),
          ),
        );

        // r2: 3 pieces of 2h = 6h
        await repo.addConsumptionRecord(
          SpeedupConsumptionRecord(
            id: 'r_2',
            speedupType: 'training',
            tierKey: 'h2',
            quantity: 3,
            timestamp: now.subtract(const Duration(days: 20)),
          ),
        );

        // r3: 1 piece of 24h = 24h
        await repo.addConsumptionRecord(
          SpeedupConsumptionRecord(
            id: 'r_3',
            speedupType: 'healing',
            tierKey: 'h24',
            quantity: 1,
            timestamp: now.subtract(const Duration(days: 40)),
          ),
        );

        final totalHours = await repo.getTotalHoursConsumed();
        expect(totalHours, 32.0); // 2 + 6 + 24

        final trainingHours = await repo.getTotalHoursConsumed(
          speedupType: 'training',
        );
        expect(trainingHours, 6.0);

        final universalHours = await repo.getTotalHoursConsumed(
          speedupType: 'universal',
        );
        expect(universalHours, 2.0);
      },
    );

    test('3. Enforces 90-day retention pruning: drops records older than 90 days from operational log', () async {
      final repo = LocalSpeedupConsumptionRepository();
      final now = DateTime.now().toUtc();

      // Within 90 days (retained)
      final recentRecord = SpeedupConsumptionRecord(
        id: 'recent_1',
        speedupType: 'universal',
        tierKey: 'h8',
        quantity: 2,
        battleTitle: 'معركة حديثة',
        timestamp: now.subtract(const Duration(days: 45)),
      );

      // Boundary within 90 days (retained)
      final boundaryRecord = SpeedupConsumptionRecord(
        id: 'boundary_89d',
        speedupType: 'training',
        tierKey: 'h1',
        quantity: 5,
        battleTitle: 'معركة اليوم 89',
        timestamp: now.subtract(const Duration(days: 89)),
      );

      // Expired: 95 days ago (> 90 days, should be pruned)
      final expiredRecord1 = SpeedupConsumptionRecord(
        id: 'expired_95d',
        speedupType: 'healing',
        tierKey: 'h24',
        quantity: 10,
        battleTitle: 'معركة قديمة جداً',
        timestamp: now.subtract(const Duration(days: 95)),
      );

      // Expired: 120 days ago (> 90 days, should be pruned)
      final expiredRecord2 = SpeedupConsumptionRecord(
        id: 'expired_120d',
        speedupType: 'universal',
        tierKey: 'h12',
        quantity: 4,
        battleTitle: 'معركة من 4 أشهر',
        timestamp: now.subtract(const Duration(days: 120)),
      );

      await repo.addConsumptionRecord(recentRecord);
      await repo.addConsumptionRecord(boundaryRecord);
      await repo.addConsumptionRecord(expiredRecord1);
      await repo.addConsumptionRecord(expiredRecord2);

      final activeRecords = await repo.getConsumptionRecords();
      expect(activeRecords.length, 2);
      expect(activeRecords.any((r) => r.id == 'recent_1'), isTrue);
      expect(activeRecords.any((r) => r.id == 'boundary_89d'), isTrue);
      expect(activeRecords.any((r) => r.id == 'expired_95d'), isFalse);
      expect(activeRecords.any((r) => r.id == 'expired_120d'), isFalse);

      final totalHours = await repo.getTotalHoursConsumed();
      // recent: 2 * 8 = 16h; boundary: 5 * 1 = 5h. Total = 21h.
      expect(totalHours, 21.0);
    });

    test('4. Account switching isolation: records of User A do not appear for User B', () async {
      final auth = SupabaseAuthService.instance;
      final scopeResolver = StorageScopeResolver(authService: auth);
      final profileRepo = LocalPlayerProfileRepository(
        scopeResolver: scopeResolver,
      );

      // Step 1: Login as User A
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'player_alpha_uuid',
          email: 'alpha@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final recordA = SpeedupConsumptionRecord(
        id: 'cons_alpha_1',
        speedupType: 'universal',
        tierKey: 'h1',
        quantity: 10,
        battleTitle: 'معركة ألفا الخاصة',
      );
      await profileRepo.addSpeedupConsumptionRecord(recordA);

      final alphaRecords = await profileRepo.getSpeedupConsumptionRecords();
      expect(alphaRecords.length, 1);
      expect(alphaRecords.first.battleTitle, 'معركة ألفا الخاصة');
      expect(await profileRepo.getTotalSpeedupHoursConsumed(), 10.0);

      // Step 2: Switch account to User B
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'player_bravo_uuid',
          email: 'bravo@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      // Verify User B starts completely clean
      final bravoRecordsBefore = await profileRepo
          .getSpeedupConsumptionRecords();
      expect(bravoRecordsBefore, isEmpty);
      expect(await profileRepo.getTotalSpeedupHoursConsumed(), 0.0);

      // Add record for User B
      final recordB = SpeedupConsumptionRecord(
        id: 'cons_bravo_1',
        speedupType: 'training',
        tierKey: 'h24',
        quantity: 2,
        battleTitle: 'معركة برافو المستقلة',
      );
      await profileRepo.addSpeedupConsumptionRecord(recordB);

      final bravoRecordsAfter = await profileRepo
          .getSpeedupConsumptionRecords();
      expect(bravoRecordsAfter.length, 1);
      expect(bravoRecordsAfter.first.battleTitle, 'معركة برافو المستقلة');
      expect(await profileRepo.getTotalSpeedupHoursConsumed(), 48.0);

      // Step 3: Switch back to User A
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'player_alpha_uuid',
          email: 'alpha@kingdom.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final alphaRecordsRestored = await profileRepo
          .getSpeedupConsumptionRecords();
      expect(alphaRecordsRestored.length, 1);
      expect(alphaRecordsRestored.first.id, 'cons_alpha_1');
      expect(alphaRecordsRestored.first.battleTitle, 'معركة ألفا الخاصة');
      expect(await profileRepo.getTotalSpeedupHoursConsumed(), 10.0);
    });

    test('5. Critical Rule: 90-day pruning never touches audit repository or security logs', () async {
      final auditRepo = LocalAuditRepository();
      final speedupRepo = LocalSpeedupConsumptionRepository();

      // Record a critical security audit event
      await auditRepo.appendLog(
        AuditLogEntry(
          id: 'audit_01',
          actorId: 'admin_user_01',
          actorRole: AppRole.kingdomOwner,
          actionType: 'KINGDOM_TRANSFER',
          targetEntity: 'kingdom_700',
          details: 'نقل ملكية المملكة وتوثيق صلاحيات المنسق',
          timestamp: DateTime.now().toUtc(),
        ),
      );

      // Record speedup consumption with some older records
      final now = DateTime.now().toUtc();
      await speedupRepo.addConsumptionRecord(
        SpeedupConsumptionRecord(
          id: 'speedup_old',
          speedupType: 'healing',
          tierKey: 'h1',
          quantity: 5,
          timestamp: now.subtract(const Duration(days: 100)),
        ),
      );
      await speedupRepo.addConsumptionRecord(
        SpeedupConsumptionRecord(
          id: 'speedup_new',
          speedupType: 'universal',
          tierKey: 'h2',
          quantity: 4,
          timestamp: now.subtract(const Duration(days: 10)),
        ),
      );

      // Trigger retrieval which prunes operational records
      final speedupRecords = await speedupRepo.getConsumptionRecords();
      expect(speedupRecords.length, 1);
      expect(speedupRecords.first.id, 'speedup_new');

      // Verify audit logs are 100% intact and untouched
      final auditEvents = await auditRepo.getAuditLogs();
      expect(auditEvents.length, 1);
      expect(auditEvents.first.actionType, 'KINGDOM_TRANSFER');
      expect(auditEvents.first.details, contains('نقل ملكية المملكة'));
    });
  });
}
