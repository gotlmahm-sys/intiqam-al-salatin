import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-46: Optimistic Locking, Conflict Resolution & UTC Normalization Tests', () {
    late LocalWarRepository warRepository;
    late LocalCoordinatorArmyRepository armyRepository;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final resolver = StorageScopeResolver(fixedUserId: 'req46_scope');
      warRepository = LocalWarRepository(scopeResolver: resolver);
      armyRepository = LocalCoordinatorArmyRepository();
    });

    test('1. Initial WarEntry save establishes revisionVersion = 1 and normalizes timestamp to UTC', () async {
      final localTime = DateTime(2026, 10, 13, 15, 30, 0); // Local time
      final entry = WarEntry(
        id: 'entry-1',
        warId: 'war-100',
        intervalId: 'int-1',
        playerId: 'player-1',
        intervalNumber: 1,
        recordedAt: localTime,
        entrySource: EntrySource.onTime,
        armyLost: 500,
        revisionVersion: 1,
      );

      await warRepository.saveEntry(entry);

      final entries = await warRepository.getEntries('war-100');
      final saved = entries.firstWhere((e) => e.id == 'entry-1');

      expect(saved.revisionVersion, equals(1));
      expect(saved.recordedAt.isUtc, isTrue);
      expect(saved.recordedAt, equals(localTime.toUtc()));
    });

    test('2. Legitimate sequential update advances revisionVersion without conflict', () async {
      final initial = WarEntry(
        id: 'entry-seq-1',
        warId: 'war-100',
        intervalId: 'int-1',
        playerId: 'player-1',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 13, 10, 0, 0),
        entrySource: EntrySource.onTime,
        armyLost: 500,
        revisionVersion: 1,
      );
      await warRepository.saveEntry(initial);

      // Next revision
      final updated = initial.copyWith(
        armyLost: 800,
        revisionVersion: 2,
        recordedAt: DateTime.utc(2026, 10, 13, 10, 5, 0),
      );

      await warRepository.saveEntry(updated);

      final entries = await warRepository.getEntries('war-100');
      final saved = entries.firstWhere((e) => e.id == 'entry-seq-1');
      expect(saved.armyLost, equals(800));
      expect(saved.revisionVersion, equals(2));
    });

    test('3. Stale revision is strictly rejected with OptimisticLockConflictException and does not silently overwrite', () async {
      final v1 = WarEntry(
        id: 'entry-stale-1',
        warId: 'war-100',
        intervalId: 'int-1',
        playerId: 'player-1',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 13, 10, 0, 0),
        entrySource: EntrySource.onTime,
        armyLost: 500,
        revisionVersion: 1,
      );
      await warRepository.saveEntry(v1);

      final v2 = v1.copyWith(
        armyLost: 750,
        revisionVersion: 2,
        recordedAt: DateTime.utc(2026, 10, 13, 10, 2, 0),
      );
      await warRepository.saveEntry(v2);

      // Stale client tries to submit v1 modification
      final staleClientAttempt = v1.copyWith(
        armyLost: 99999, // dangerous overwrite attempt
        revisionVersion: 1,
      );

      await expectLater(
        () => warRepository.saveEntry(staleClientAttempt),
        throwsA(isA<OptimisticLockConflictException>()),
      );

      // Verify that data was NOT overwritten
      final entries = await warRepository.getEntries('war-100');
      final current = entries.firstWhere((e) => e.id == 'entry-stale-1');
      expect(current.armyLost, equals(750));
      expect(current.revisionVersion, equals(2));

      // Verify audit log captured the conflict
      final auditLogs = await warRepository.getAuditLogs('war-100');
      expect(
        auditLogs.any((l) => l.action == 'optimistic_lock_conflict'),
        isTrue,
      );
    });

    test('4. Same revision conflict gives coordinator precedence over player and logs audit', () async {
      final playerEntry = WarEntry(
        id: 'entry-conflict-1',
        warId: 'war-100',
        intervalId: 'int-1',
        playerId: 'player-1',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 13, 11, 0, 0),
        entrySource: EntrySource.onTime,
        armyLost: 500,
        revisionVersion: 1,
      );
      await warRepository.saveEntry(playerEntry, isCoordinatorAction: false);

      // Coordinator submits authoritative correction with same revisionVersion 1
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'coord-77',
          email: 'coord77@intiqam.app',
          primaryRole: AppRole.coordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
        ),
      );
      final coordCorrection = playerEntry.copyWith(
        armyLost: 450,
        entrySource: EntrySource.coordinatorOverride,
        coordinatorId: 'coord-77',
        revisionVersion: 1,
      );

      await warRepository.saveEntry(coordCorrection, isCoordinatorAction: true);
      await SupabaseAuthService.instance.setSessionForTesting(
        UserSessionState.empty(),
      );

      final entries = await warRepository.getEntries('war-100');
      final resolved = entries.firstWhere((e) => e.id == 'entry-conflict-1');
      expect(resolved.armyLost, equals(450));
      expect(resolved.entrySource, equals(EntrySource.coordinatorOverride));
      expect(
        resolved.revisionVersion,
        equals(2),
      ); // Auto-incremented on conflict resolution

      // If player now tries to re-submit revision 1 against coordinator record, it fails
      await expectLater(
        () => warRepository.saveEntry(playerEntry, isCoordinatorAction: false),
        throwsA(isA<OptimisticLockConflictException>()),
      );
    });

    test('5. Rejection when interval is closed using UTC comparison & tagged as rejectedIntervalClosed', () async {
      final interval = WarInterval(
        id: 'inv-1',
        warId: 'war-100',
        intervalNumber: 1,
        openTime: DateTime.utc(2026, 10, 13, 8, 0, 0),
        closeTime: DateTime.utc(2026, 10, 13, 9, 0, 0),
        graceCloseTime: DateTime.utc(
          2026,
          10,
          13,
          9,
          10,
          0,
        ), // Closed at 09:10 UTC
      );

      final lateEntry = WarEntry(
        id: 'entry-late-1',
        warId: 'war-100',
        intervalId: 'inv-1',
        playerId: 'player-1',
        intervalNumber: 1,
        recordedAt: DateTime.utc(
          2026,
          10,
          13,
          9,
          15,
          0,
        ), // Submitted at 09:15 UTC (after grace)
        entrySource: EntrySource.onTime,
        armyLost: 300,
        revisionVersion: 1,
      );

      // Pass serverTimeUtc as 09:15 UTC
      final serverTimeUtc = DateTime.utc(2026, 10, 13, 9, 15, 0);

      await warRepository.saveEntry(
        lateEntry,
        interval: interval,
        serverTimeUtc: serverTimeUtc,
      );

      final entries = await warRepository.getEntries('war-100');
      final saved = entries.firstWhere((e) => e.id == 'entry-late-1');
      expect(saved.syncStatus, equals(EntrySyncStatus.rejectedIntervalClosed));

      // Check audit log
      final auditLogs = await warRepository.getAuditLogs('war-100');
      expect(auditLogs.any((l) => l.action == 'reject_late_entry'), isTrue);
    });

    test('6. CloudDataSyncService filters out rejectedIntervalClosed entries from cloud sync', () {
      final syncService = CloudDataSyncService();
      final entries = [
        WarEntry(
          id: 'valid-1',
          warId: 'war-1',
          intervalId: 'int-1',
          playerId: 'p1',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 13, 10, 0),
          revisionVersion: 1,
          syncStatus: EntrySyncStatus.synced,
        ),
        WarEntry(
          id: 'rejected-1',
          warId: 'war-1',
          intervalId: 'int-1',
          playerId: 'p2',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 13, 10, 0),
          revisionVersion: 1,
          syncStatus: EntrySyncStatus.rejectedIntervalClosed,
        ),
      ];

      final filtered = syncService.filterEntriesForCloudSync(entries);
      expect(filtered.length, equals(1));
      expect(filtered.first.id, equals('valid-1'));
    });

    test(
      '7. CoordinatorArmyRecord enforces optimistic locking and UTC timestamps',
      () async {
        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'coord-77',
            email: 'coord77@intiqam.app',
            primaryRole: AppRole.coordinator,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
          ),
        );
        addTearDown(() async {
          await SupabaseAuthService.instance.setSessionForTesting(
            UserSessionState.empty(),
          );
        });
        final record1 = CoordinatorArmyRecord(
          id: 'army-rec-1',
          playerUid: 'uid-player-1',
          castleName: 'Castle Alpha',
          troops: const CastleTroopInventory(),
          combatPower: 1000.0,
          revisionVersion: 1,
          recordedAt: DateTime(2026, 10, 13, 12, 0, 0), // Local time
        );

        await armyRepository.saveNewRecord(record1);

        final initialList = await armyRepository.getAllRecords();
        final saved1 = initialList.firstWhere((r) => r.id == 'army-rec-1');
        expect(saved1.revisionVersion, equals(1));
        expect(saved1.recordedAt.isUtc, isTrue);

        // Legitimate update with revisionVersion 2
        final record2 = saved1.copyWith(
          combatPower: 2000.0,
          revisionVersion: 2,
        );
        await armyRepository.saveNewRecord(record2);

        final updatedList = await armyRepository.getAllRecords();
        final saved2 = updatedList.firstWhere((r) => r.id == 'army-rec-1');
        expect(saved2.revisionVersion, equals(2));
        expect(saved2.combatPower, equals(2000.0));

        // Stale attempt with revisionVersion 1 must be rejected
        final staleRecord = saved1.copyWith(
          combatPower: 9999.0,
          revisionVersion: 1,
        );

        await expectLater(
          () => armyRepository.saveNewRecord(staleRecord),
          throwsA(isA<OptimisticLockConflictException>()),
        );

        // Check current in repo has not been overwritten
        final currentList = await armyRepository.getAllRecords();
        final current = currentList.firstWhere((r) => r.id == 'army-rec-1');
        expect(current.revisionVersion, equals(2));
        expect(current.combatPower, equals(2000.0));
      },
    );
  });
}
