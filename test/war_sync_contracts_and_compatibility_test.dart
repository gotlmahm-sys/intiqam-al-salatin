import 'dart:convert';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_conflict_resolution_policy.dart';
import 'package:intiqam_flutter/war/services/war_data_migration_service.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('War Sync Contracts, Backward Compatibility & Conflict Resolution Tests', () {
    late LocalWarRepository warRepository;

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
      warRepository = LocalWarRepository();
    });

    // ------------------------------------------------------------------------
    // المجموعة الأولى: اختبارات التوافق مع البيانات القديمة والترحيل الآمن
    // ------------------------------------------------------------------------
    test('1. Legacy WarEntity JSON without kingdomId/timestamps deserializes safely with sensible defaults', () {
      final legacyWarJson = {
        'id': 'legacy_war_001',
        'title': 'معركة قديمة 2025',
        'war_type': 'speedupsOnly',
        'status': 'active',
        'opponent_kingdom': 505,
        'start_time': '2026-01-01T12:00:00.000Z',
        'entry_mode': 'duringInterval',
        'coordinator_id': 'coord_old',
        'duration_hours': 2,
        'update_count': 4,
        'grace_minutes': 10,
        'is_settled': false,
      };

      // التأكد من أن الكاشف يحددها كبيانات قديمة
      expect(WarDataMigrationService.isLegacyWarMap(legacyWarJson), isTrue);

      final migratedWar = WarDataMigrationService.migrateWarMap(
        legacyWarJson,
        fallbackKingdomNumber: 100,
        fallbackKingdomId: 'uuid-kingdom-100',
      );

      expect(migratedWar.id, equals('legacy_war_001'));
      expect(migratedWar.title, equals('معركة قديمة 2025'));
      expect(migratedWar.kingdomNumber, equals(100));
      expect(migratedWar.kingdomId, equals('uuid-kingdom-100'));
      expect(migratedWar.createdAt, isNotNull);
      expect(migratedWar.updatedAt, isNotNull);
      expect(migratedWar.version, equals(1));
    });

    test('2. Legacy WarEntry JSON without kingdom context or conflict log deserializes safely', () {
      final legacyEntryJson = {
        'id': 'legacy_entry_001',
        'war_id': 'war_100',
        'interval_id': 'int_1',
        'player_id': 'player_alpha',
        'interval_number': 1,
        'recorded_at': '2026-01-01T12:30:00.000Z',
        'entry_source': 'onTime',
        'army_lost': 15000,
        'army_healed': 10000,
        'army_added': 0,
        'speedups_used': 25.5,
        'coins_used': 0.0,
        'resources_used': 0.0,
        'revision_version': 1,
        'sync_status': 'localOnly',
      };

      expect(WarDataMigrationService.isLegacyEntryMap(legacyEntryJson), isTrue);

      final migratedEntry = WarDataMigrationService.migrateEntryMap(
        legacyEntryJson,
        fallbackKingdomNumber: 100,
      );

      expect(migratedEntry.id, equals('legacy_entry_001'));
      expect(migratedEntry.armyLost, equals(15000));
      expect(migratedEntry.speedupsUsed, equals(25.5));
      expect(migratedEntry.kingdomNumber, equals(100));
      expect(migratedEntry.createdAt, equals(DateTime.utc(2026, 1, 1, 12, 30)));
      expect(migratedEntry.conflictLog, isNull);
    });

    test('3. LocalWarRepository.getWars seamlessly reads and migrates legacy data stored in SharedPreferences', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        UserSessionState.empty(),
      );
      final prefs = await SharedPreferences.getInstance();

      // محاكاة كتابة بيانات قديمة في مفتاح الإرث intiqam_wars_list_v1
      final legacyRawList = [
        jsonEncode({
          'id': 'v0_war_historical',
          'title': 'حرب الإرث القديمة',
          'war_type': 'speedupsAndCoins',
          'status': 'finished',
          'opponent_kingdom': 99,
          'start_time': '2026-05-01T08:00:00.000Z',
          'entry_mode': 'duringInterval',
          'duration_hours': 3,
          'update_count': 6,
        }),
      ];

      await prefs.setStringList('intiqam_wars_list_v1', legacyRawList);

      final loadedWars = await warRepository.getWars(kingdomNumber: 100);

      expect(loadedWars.length, equals(1));
      final war = loadedWars.first;
      expect(war.id, equals('v0_war_historical'));
      expect(war.kingdomNumber, equals(100)); // تم إلحاق سياق المملكة بأمان
      expect(war.version, equals(1));
      expect(war.updatedAt, isNotNull);
    });

    // ------------------------------------------------------------------------
    // المجموعة الثانية: اختبارات عزل سياق المملكة ومنع الخلط
    // ------------------------------------------------------------------------
    test('4. Saving a war with a mismatched kingdomNumber throws KingdomMismatchException', () async {
      final warForKingdom200 = WarEntity(
        id: 'war_k200',
        title: 'معركة المملكة 200',
        startTime: DateTime.utc(2026, 10, 20, 10, 0),
        kingdomNumber: 200,
      );

      // محاولة حفظ حرب المملكة 200 في مساحة تخزين المملكة 100
      await expectLater(
        () => warRepository.saveWar(
          warForKingdom200,
          kingdomNumber: 100,
        ),
        throwsA(isA<KingdomMismatchException>()),
      );
    });

    test('5. Saving a WarEntry with a kingdomNumber differing from its parent war throws KingdomMismatchException', () async {
      final parentWar = WarEntity(
        id: 'parent_war_100',
        title: 'حرب المملكة 100',
        startTime: DateTime.utc(2026, 10, 20, 10, 0),
        kingdomNumber: 100,
      );
      await warRepository.saveWar(
        parentWar,
        kingdomNumber: 100,
      );

      final foreignEntry = WarEntry(
        id: 'foreign_entry_1',
        warId: 'parent_war_100',
        intervalId: 'int_1',
        playerId: 'player_intruder',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 20, 10, 15),
        kingdomNumber: 999, // مملكة دخيلة غير متوافقة
        armyLost: 5000,
      );

      await expectLater(
        () => warRepository.saveEntry(foreignEntry),
        throwsA(isA<KingdomMismatchException>()),
      );
    });

    test(
      '6. WarConflictResolutionPolicy rejects cross-kingdom entry merge',
      () {
        final entryK100 = WarEntry(
          id: 'entry_same_id',
          warId: 'war_1',
          intervalId: 'int_1',
          playerId: 'player_1',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 20, 10, 0),
          kingdomNumber: 100,
        );

        final entryK500 = WarEntry(
          id: 'entry_same_id',
          warId: 'war_1',
          intervalId: 'int_1',
          playerId: 'player_1',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 20, 10, 5),
          kingdomNumber: 500,
        );

        expect(
          () => WarConflictResolutionPolicy.resolveEntryConflict(
            existing: entryK100,
            incoming: entryK500,
          ),
          throwsA(isA<KingdomMismatchException>()),
        );
      },
    );

    // ------------------------------------------------------------------------
    // المجموعة الثالثة: اختبارات فض التعارض الحبيبي غير الإتلافي
    // ------------------------------------------------------------------------
    test('7. Non-overlapping concurrent field modifications merge together without dropping either change', () {
      final baseEntry = WarEntry(
        id: 'concurrent_entry_1',
        warId: 'war_100',
        intervalId: 'int_1',
        playerId: 'player_lion',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 20, 12, 0, 0),
        armyLost: 0,
        speedupsUsed: 0.0,
        revisionVersion: 1,
      );

      // الجهاز (أ) حدّث خسائر الجيش: 50,000
      final deviceA = baseEntry.copyWith(
        armyLost: 50000,
        updatedAt: DateTime.utc(2026, 10, 20, 12, 1, 0),
      );

      // الجهاز (ب) حدّث التسريعات المستخدمة: 120 ساعة
      final deviceB = baseEntry.copyWith(
        speedupsUsed: 120.0,
        updatedAt: DateTime.utc(2026, 10, 20, 12, 2, 0),
      );

      final result = WarConflictResolutionPolicy.resolveEntryConflict(
        existing: deviceA,
        incoming: deviceB,
        activeKingdomContext: 100,
      );

      // التأكد من دمج التعديلين معاً وعدم ضياع أي منهما
      expect(result.resolved.armyLost, equals(50000));
      expect(result.resolved.speedupsUsed, equals(120.0));
      expect(result.resolved.revisionVersion, equals(2));
      expect(result.strategy, equals(ConflictResolutionStrategy.cleanMerge));
    });

    test('8. Same-field concurrent modification keeps newer value AND preserves superseded value in conflictLog (No Silent Deletion)', () {
      final existingEntry = WarEntry(
        id: 'entry_same_field',
        warId: 'war_100',
        intervalId: 'int_1',
        playerId: 'player_falcon',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 20, 14, 0, 0),
        updatedAt: DateTime.utc(2026, 10, 20, 14, 0, 0),
        armyLost: 20000, // القيمة السابقة
        revisionVersion: 1,
      );

      final incomingEntry = existingEntry.copyWith(
        armyLost: 28000, // القيمة الأحدث المتنازع عليها
        updatedAt: DateTime.utc(2026, 10, 20, 14, 5, 0),
      );

      final result = WarConflictResolutionPolicy.resolveEntryConflict(
        existing: existingEntry,
        incoming: incomingEntry,
        activeKingdomContext: 100,
      );

      expect(result.hasConflicts, isTrue);
      expect(result.resolved.armyLost, equals(28000));

      // التحقق الصارم من توثيق القيمة السابقة في conflictLog ومنع الحذف الصامت
      final conflictLog = result.resolved.conflictLog;
      expect(conflictLog, isNotNull);
      final history = conflictLog!['audit_history'] as List<dynamic>;
      expect(history.isNotEmpty, isTrue);

      final firstAudit = history.first as Map<String, dynamic>;
      expect(firstAudit['field_name'], equals('armyLost'));
      expect(firstAudit['old_value'], equals(20000)); // القيمة المحفوظة
      expect(firstAudit['new_value'], equals(28000));
    });

    test('9. Settled war cannot be un-settled or overridden by an unsettled concurrent war', () {
      final settledWar = WarEntity(
        id: 'war_settled_1',
        title: 'حرب معتمدة نهائياً',
        startTime: DateTime.utc(2026, 10, 1, 10, 0),
        isSettled: true,
        settlementId: 'settlement_token_xyz',
        settledAt: DateTime.utc(2026, 10, 1, 18, 0),
        settledBy: 'admin_general',
      );

      final staleUnsettledWar = settledWar.copyWith(
        isSettled: false,
        settlementId: null,
      );

      final result = WarConflictResolutionPolicy.resolveWarConflict(
        existing: settledWar,
        incoming: staleUnsettledWar,
        activeKingdomContext: 100,
      );

      expect(result.hasConflicts, isTrue);
      expect(result.resolved.isSettled, isTrue);
      expect(result.resolved.settlementId, equals('settlement_token_xyz'));
      expect(
        result.strategy,
        equals(ConflictResolutionStrategy.settlementImmutable),
      );
    });

    test('10. End-to-end repository test: Conflict fields generate CoordinatorAuditLog entries', () async {
      final war = WarEntity(
        id: 'war_audit_test',
        title: 'حرب التدقيق',
        startTime: DateTime.utc(2026, 10, 20, 10, 0),
        kingdomNumber: 100,
      );
      await warRepository.saveWar(
        war,
        kingdomNumber: 100,
      );

      final entryV1 = WarEntry(
        id: 'entry_audit_conflict',
        warId: 'war_audit_test',
        intervalId: 'int_1',
        playerId: 'player_audit',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 20, 10, 10),
        armyLost: 10000,
        revisionVersion: 1,
      );
      await warRepository.saveEntry(entryV1);

      // تعديل متزامن يحمل نفس رقم المراجعة ولكن بقيمة مختلفة
      final entryV1Concurrent = entryV1.copyWith(
        armyLost: 14000,
        updatedAt: DateTime.utc(2026, 10, 20, 10, 12),
      );
      await warRepository.saveEntry(entryV1Concurrent);

      final savedEntries = await warRepository.getEntries('war_audit_test');
      final resolved = savedEntries.firstWhere(
        (e) => e.id == 'entry_audit_conflict',
      );
      expect(resolved.armyLost, equals(14000));
      expect(resolved.conflictLog, isNotNull);

      // التحقق من توثيق النتيجة في سجل تدقيق المنسق
      final auditLogs = await warRepository.getAuditLogs('war_audit_test');
      expect(
        auditLogs.any((l) => l.action == 'conflict_field_resolved'),
        isTrue,
      );
    });
  });
}
