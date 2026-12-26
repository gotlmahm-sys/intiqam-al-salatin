import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/network_connectivity_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/war/services/supabase_war_repository.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

/// محاكي للمستودع السحابي يتيح اختبار الرفع والجلب وفشل الشبكة بدقة تامة
class FakeSupabaseWarRepository extends SupabaseWarRepository {
  final Map<String, WarEntity> remoteWars = {};
  final Map<String, List<WarInterval>> remoteIntervals = {};
  final Map<String, List<WarParticipant>> remoteParticipants = {};
  final Map<String, List<WarEntry>> remoteEntries = {};
  final Map<String, List<WarOpponentKingdom>> remoteOpponents = {};
  final Map<String, List<WarSnapshot>> remoteSnapshots = {};

  bool shouldFail = false;
  String failureReason = 'Network connection failed (Simulated)';
  int upsertWarCallCount = 0;
  int upsertEntryCallCount = 0;
  int fetchWarsCallCount = 0;

  FakeSupabaseWarRepository() : super(client: null);

  @override
  Future<List<WarEntity>> fetchWars({
    String? kingdomId,
    int? kingdomNumber,
    bool asOpponent = false,
  }) async {
    fetchWarsCallCount++;
    if (shouldFail) throw Exception(failureReason);
    return remoteWars.values.where((w) {
      if (kingdomId != null && w.kingdomId != null && w.kingdomId != kingdomId) {
        return false;
      }
      if (kingdomNumber != null &&
          w.kingdomNumber != null &&
          w.kingdomNumber != kingdomNumber) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<void> upsertWar(WarEntity war, {String? kingdomId}) async {
    upsertWarCallCount++;
    if (shouldFail) throw Exception(failureReason);
    remoteWars[war.id] = war;
  }

  @override
  Future<List<WarInterval>> fetchIntervals(String warId) async {
    if (shouldFail) throw Exception(failureReason);
    return remoteIntervals[warId] ?? [];
  }

  @override
  Future<void> upsertInterval(WarInterval interval) async {
    if (shouldFail) throw Exception(failureReason);
    final list = remoteIntervals.putIfAbsent(interval.warId, () => []);
    list.removeWhere((i) => i.id == interval.id);
    list.add(interval);
  }

  @override
  Future<List<WarParticipant>> fetchParticipants(String warId) async {
    if (shouldFail) throw Exception(failureReason);
    return remoteParticipants[warId] ?? [];
  }

  @override
  Future<void> upsertParticipant(WarParticipant participant) async {
    if (shouldFail) throw Exception(failureReason);
    final list = remoteParticipants.putIfAbsent(participant.warId, () => []);
    list.removeWhere((p) => p.id == participant.id);
    list.add(participant);
  }

  @override
  Future<List<WarEntry>> fetchEntries(String warId) async {
    if (shouldFail) throw Exception(failureReason);
    return remoteEntries[warId] ?? [];
  }

  @override
  Future<void> upsertEntry(WarEntry entry) async {
    upsertEntryCallCount++;
    if (shouldFail) throw Exception(failureReason);
    final list = remoteEntries.putIfAbsent(entry.warId, () => []);
    final idx = list.indexWhere((e) => e.id == entry.id);
    if (idx >= 0) {
      list[idx] = entry;
    } else {
      list.add(entry);
    }
  }

  @override
  Future<List<WarOpponentKingdom>> fetchOpponents(String warId) async {
    if (shouldFail) throw Exception(failureReason);
    return remoteOpponents[warId] ?? [];
  }

  @override
  Future<void> upsertOpponent(WarOpponentKingdom opponent) async {
    if (shouldFail) throw Exception(failureReason);
    final list = remoteOpponents.putIfAbsent(opponent.warId, () => []);
    list.removeWhere((o) => o.id == opponent.id);
    list.add(opponent);
  }

  @override
  Future<List<WarSnapshot>> fetchSnapshots(String warId) async {
    if (shouldFail) throw Exception(failureReason);
    return remoteSnapshots[warId] ?? [];
  }

  @override
  Future<void> upsertSnapshot(WarSnapshot snapshot) async {
    if (shouldFail) throw Exception(failureReason);
    final list = remoteSnapshots.putIfAbsent(snapshot.warId, () => []);
    list.removeWhere((s) => s.id == snapshot.id);
    list.add(snapshot);
  }

  @override
  Future<void> deleteWar(String warId) async {
    if (shouldFail) throw Exception(failureReason);
    remoteWars.remove(warId);
    remoteEntries.remove(warId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSupabaseWarRepository fakeRemote;
  late SimpleNetworkConnectivityMonitor connectivityMonitor;
  late LocalWarRepository localRepo;
  late OfflineFirstWarRepository repository;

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
    fakeRemote = FakeSupabaseWarRepository();
    connectivityMonitor = SimpleNetworkConnectivityMonitor(
      initialConnected: true,
    );
    localRepo = LocalWarRepository();

    repository = OfflineFirstWarRepository(
      localRepo: localRepo,
      remote: fakeRemote,
      connectivityMonitor: connectivityMonitor,
      autoSyncOnWrite: false,
    );
  });

  tearDown(() {
    repository.dispose();
  });

  group('Offline-First War Two-Way Sync Test Suite', () {
    test('1. رفع تغيير محلي بنجاح عبر مستودع سحابي وهمي', () async {
      final war = WarEntity(
        id: 'war_local_push_1',
        title: 'معركة التحرير المحلية',
        startTime: DateTime.utc(2026, 10, 20, 10, 0),
        durationHours: 4,
        updateCount: 4,
        kingdomNumber: 750,
      );

      final entry = WarEntry(
        id: 'entry_push_1',
        warId: war.id,
        intervalId: 'itv_1',
        playerId: 'player_alpha',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 20, 10, 30),
        entrySource: EntrySource.onTime,
        armyLost: 15000,
        speedupsUsed: 40.0,
        syncStatus: EntrySyncStatus.pendingSync,
        kingdomNumber: 750,
      );

      // حفظ محلياً
      await repository.saveWar(war);
      await repository.saveEntry(entry);

      // تشغيل المزامنة
      final result = await repository.syncAll(kingdomNumber: 750);

      expect(result.success, isTrue);
      expect(result.pushedWarsCount, 1);
      expect(result.pushedEntriesCount, 1);
      expect(fakeRemote.remoteWars.containsKey(war.id), isTrue);
      expect(
        fakeRemote.remoteEntries[war.id]?.any((e) => e.id == entry.id),
        isTrue,
      );

      // التأكد من تحديث حالة الإدخال محلياً إلى متزامن
      final localEntries = await localRepo.getEntries(war.id);
      expect(localEntries.first.syncStatus, EntrySyncStatus.synced);
    });

    test('2. جلب تغيير سحابي وتطبيقه محليًا', () async {
      final remoteWar = WarEntity(
        id: 'war_cloud_pull_1',
        title: 'معركة الغارة السحابية',
        startTime: DateTime.utc(2026, 10, 21, 14, 0),
        durationHours: 2,
        updateCount: 2,
        kingdomNumber: 750,
      );

      final remoteEntry = WarEntry(
        id: 'entry_remote_1',
        warId: remoteWar.id,
        intervalId: 'itv_remote_1',
        playerId: 'player_remote_user',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 21, 14, 15),
        entrySource: EntrySource.onTime,
        armyLost: 8000,
        speedupsUsed: 12.0,
        syncStatus: EntrySyncStatus.synced,
        kingdomNumber: 750,
      );

      // وضع البيانات في السحابة الوهمية
      fakeRemote.remoteWars[remoteWar.id] = remoteWar;
      fakeRemote.remoteEntries[remoteWar.id] = [remoteEntry];

      // التأكد من غيابها محلياً قبل الجلب
      expect(await localRepo.getWarById(remoteWar.id), isNull);

      // تشغيل المزامنة
      final result = await repository.syncAll(kingdomNumber: 750);

      expect(result.success, isTrue);
      expect(result.pulledWarsCount, 1);
      expect(result.pulledEntriesCount, 1);

      // التأكد من حفظها محلياً
      final localWar = await localRepo.getWarById(remoteWar.id);
      expect(localWar, isNotNull);
      expect(localWar!.title, 'معركة الغارة السحابية');

      final localEntries = await localRepo.getEntries(remoteWar.id);
      expect(localEntries.length, 1);
      expect(localEntries.first.id, 'entry_remote_1');
      expect(localEntries.first.syncStatus, EntrySyncStatus.synced);
    });

    test('3. دمج تعديلين مستقلين دون فقدان أي منهما (3-Way Merge)', () async {
      const warId = 'war_merge_test';
      const entryId = 'entry_concurrent_1';

      final war = WarEntity(
        id: warId,
        title: 'معركة الدمج المتزامن',
        startTime: DateTime.utc(2026, 10, 22, 10, 0),
        kingdomNumber: 750,
      );
      await localRepo.saveWar(war);

      // الجهاز المحلي: عدّل armyLost فقط وترك speedupsUsed = 0.0
      final localEntry = WarEntry(
        id: entryId,
        warId: warId,
        intervalId: 'itv_1',
        playerId: 'player_1',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 22, 10, 10),
        entrySource: EntrySource.onTime,
        armyLost: 50000,
        speedupsUsed: 0.0,
        syncStatus: EntrySyncStatus.pendingSync,
        kingdomNumber: 750,
        revisionVersion: 1,
      );
      await localRepo.saveEntry(localEntry);

      // السحابة: استلمت من جهاز آخر تعديلاً على speedupsUsed فقط مع بقاء armyLost = 0
      final cloudEntry = WarEntry(
        id: entryId,
        warId: warId,
        intervalId: 'itv_1',
        playerId: 'player_1',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 22, 10, 15),
        entrySource: EntrySource.onTime,
        armyLost: 0,
        speedupsUsed: 120.0,
        syncStatus: EntrySyncStatus.synced,
        kingdomNumber: 750,
        revisionVersion: 1,
      );
      fakeRemote.remoteWars[warId] = war;
      fakeRemote.remoteEntries[warId] = [cloudEntry];

      // تشغيل المزامنة
      final result = await repository.syncAll(kingdomNumber: 750);
      expect(result.success, isTrue);

      // التحقق من الدمج: كِلا التعديلين محفوظان دون إسقاط أي منهما!
      final entriesAfterMerge = await localRepo.getEntries(warId);
      final merged = entriesAfterMerge.firstWhere((e) => e.id == entryId);
      expect(
        merged.armyLost,
        50000,
        reason: 'تعديل الخسائر المحلي يجب ألا يُفقد',
      );
      expect(
        merged.speedupsUsed,
        120.0,
        reason: 'تعديل التسريعات السحابي يجب ألا يُفقد',
      );
    });

    test('4. رفض تغيير ينتمي إلى مملكة أخرى (Kingdom Isolation)', () async {
      // السحابة تحتوي على حرب تخص مملكة أخرى (#999)
      final foreignWar = WarEntity(
        id: 'war_foreign_999',
        title: 'معركة المملكة المعادية',
        startTime: DateTime.utc(2026, 10, 23, 10, 0),
        kingdomNumber: 999,
      );
      fakeRemote.remoteWars[foreignWar.id] = foreignWar;

      // المستخدم النشط في المملكة (#750)
      final result = await repository.syncAll(kingdomNumber: 750);
      expect(result.success, isTrue);

      // التأكد التام من عدم تسريب معركة المملكة 999 إلى تخزين المملكة 750
      final localWars = await localRepo.getWars(kingdomNumber: 750);
      expect(localWars.any((w) => w.id == 'war_foreign_999'), isFalse);
    });

    test('5. الاحتفاظ بالتغييرات المعلقة عند فشل الاتصال', () async {
      // إيقاف الاتصال بالإنترنت
      connectivityMonitor.setConnected(false);

      final war = WarEntity(
        id: 'war_offline_1',
        title: 'معركة وضع عدم الاتصال',
        startTime: DateTime.utc(2026, 10, 24, 8, 0),
        kingdomNumber: 750,
      );

      final entry = WarEntry(
        id: 'entry_offline_1',
        warId: war.id,
        intervalId: 'itv_1',
        playerId: 'player_offline',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 24, 8, 30),
        entrySource: EntrySource.onTime,
        armyLost: 5000,
        syncStatus: EntrySyncStatus.pendingSync,
        kingdomNumber: 750,
      );

      // الحفظ يتم محلياً دون أي استثناء أو تعطل
      await repository.saveWar(war);
      await repository.saveEntry(entry);

      final syncResult = await repository.syncAll(kingdomNumber: 750);
      expect(syncResult.success, isTrue);
      expect(syncResult.message, contains('Offline-First'));

      // التأكد من أن السجل لا يزال محفوظاً محلياً وبحالة انتظار المزامنة
      final localEntries = await localRepo.getEntries(war.id);
      expect(localEntries.first.id, 'entry_offline_1');
      expect(localEntries.first.syncStatus, EntrySyncStatus.pendingSync);

      // السحابة لم تستلم أي بيانات أثناء انقطاع الاتصال
      expect(fakeRemote.remoteWars.containsKey(war.id), isFalse);
    });

    test('6. إعادة المحاولة التلقائية بعد عودة الاتصال', () async {
      connectivityMonitor.setConnected(false);

      final war = WarEntity(
        id: 'war_reconnect_1',
        title: 'معركة إعادة الاتصال',
        startTime: DateTime.utc(2026, 10, 25, 9, 0),
        kingdomNumber: 750,
      );
      final entry = WarEntry(
        id: 'entry_reconnect_1',
        warId: war.id,
        intervalId: 'itv_1',
        playerId: 'player_reconnect',
        intervalNumber: 1,
        recordedAt: DateTime.utc(2026, 10, 25, 9, 15),
        entrySource: EntrySource.onTime,
        armyLost: 12000,
        syncStatus: EntrySyncStatus.pendingSync,
        kingdomNumber: 750,
      );

      await repository.saveWar(war);
      await repository.saveEntry(entry);

      expect(fakeRemote.remoteWars.containsKey(war.id), isFalse);

      // محاكاة عودة الاتصال
      connectivityMonitor.setConnected(true);
      await Future.delayed(const Duration(milliseconds: 50));

      // التأكد من دفع التغيير تلقائياً بعد عودة الاتصال
      expect(fakeRemote.remoteWars.containsKey(war.id), isTrue);
      expect(
        fakeRemote.remoteEntries[war.id]?.any(
          (e) => e.id == 'entry_reconnect_1',
        ),
        isTrue,
      );

      final localEntries = await localRepo.getEntries(war.id);
      expect(localEntries.first.syncStatus, EntrySyncStatus.synced);
    });

    test(
      '7. منع تكرار تطبيق العملية عند إعادة المحاولة (Idempotent Sync)',
      () async {
        final war = WarEntity(
          id: 'war_idempotent_1',
          title: 'معركة عدم التكرار',
          startTime: DateTime.utc(2026, 10, 26, 10, 0),
          kingdomNumber: 750,
        );
        final entry = WarEntry(
          id: 'entry_idempotent_1',
          warId: war.id,
          intervalId: 'itv_1',
          playerId: 'player_idempotent',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 26, 10, 15),
          entrySource: EntrySource.onTime,
          armyLost: 7000,
          syncStatus: EntrySyncStatus.pendingSync,
          kingdomNumber: 750,
        );

        await repository.saveWar(war);
        await repository.saveEntry(entry);

        // المحاولة الأولى
        final res1 = await repository.syncAll(kingdomNumber: 750);
        expect(res1.pushedEntriesCount, 1);
        final initialUpsertCalls = fakeRemote.upsertEntryCallCount;

        // المحاولة الثانية دون أي تعديلات جديدة
        final res2 = await repository.syncAll(kingdomNumber: 750);
        expect(
          res2.pushedEntriesCount,
          0,
          reason: 'السجلات المتزامنة يجب ألا يُعاد رفعها مراراً بلا داعٍ',
        );
        expect(fakeRemote.upsertEntryCallCount, initialUpsertCalls);
      },
    );

    test(
      '8. الحفاظ على سجلات التعارض عبر عمليات الحفظ والدمج المتكررة',
      () async {
        const warId = 'war_conflict_log_test';
        const entryId = 'entry_conflict_log_1';

        final war = WarEntity(
          id: warId,
          title: 'معركة استمرارية سجل التعارض',
          startTime: DateTime.utc(2026, 10, 27, 10, 0),
          kingdomNumber: 750,
        );
        await localRepo.saveWar(war);

        // نسخة محلية تحمل تعديلاً على speedupsUsed
        final localEntry = WarEntry(
          id: entryId,
          warId: warId,
          intervalId: 'itv_1',
          playerId: 'player_1',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 27, 10, 5),
          entrySource: EntrySource.onTime,
          speedupsUsed: 50.0,
          syncStatus: EntrySyncStatus.pendingSync,
          kingdomNumber: 750,
        );
        await localRepo.saveEntry(localEntry);

        // نسخة سحابية متنافسة تحمل قيمة أخرى
        final cloudEntry = WarEntry(
          id: entryId,
          warId: warId,
          intervalId: 'itv_1',
          playerId: 'player_1',
          intervalNumber: 1,
          recordedAt: DateTime.utc(2026, 10, 27, 10, 10),
          entrySource: EntrySource.onTime,
          speedupsUsed: 75.0,
          syncStatus: EntrySyncStatus.synced,
          kingdomNumber: 750,
        );
        fakeRemote.remoteWars[warId] = war;
        fakeRemote.remoteEntries[warId] = [cloudEntry];

        // الدمج الأول
        await repository.syncAll(kingdomNumber: 750);

        final mergedEntries = await localRepo.getEntries(warId);
        final firstMerge = mergedEntries.firstWhere((e) => e.id == entryId);
        expect(firstMerge.conflictLog, isNotNull);
        final history1 = (firstMerge.conflictLog!['audit_history'] as List);
        expect(history1.length, greaterThanOrEqualTo(1));
        expect(history1.first['old_value'], 50.0);

        // محاولة دمج ثانية للتأكد من عدم محو السجل التاريخي
        await repository.syncAll(kingdomNumber: 750);

        final finalEntries = await localRepo.getEntries(warId);
        final secondMerge = finalEntries.firstWhere((e) => e.id == entryId);
        final history2 = (secondMerge.conflictLog!['audit_history'] as List);
        expect(
          history2.length,
          greaterThanOrEqualTo(1),
          reason: 'سجل التدقيق يجب ألا يُمحى بتكرار عمليات الدمج',
        );
      },
    );

    test('9. عدم إلغاء تسوية نهائية لمعركة معتمدة ومسوّاة (Settlement Immutability)', () async {
      const warId = 'war_settled_protect_1';

      // معركة معتمدة ومسوّاة محلياً
      final settledWar = WarEntity(
        id: warId,
        title: 'معركة معتمدة نهائياً',
        startTime: DateTime.utc(2026, 10, 28, 8, 0),
        status: WarStatus.finished,
        isSettled: true,
        settlementId: 'stl_token_999',
        settledBy: 'coord_supreme',
        settledAt: DateTime.utc(2026, 10, 28, 12, 0),
        kingdomNumber: 750,
      );
      await localRepo.saveWar(settledWar);

      // نسخة سحابية قديمة أو غير معتمدة تحاول إلغاء الاعتماد
      final unSettledCloudWar = WarEntity(
        id: warId,
        title: 'معركة معتمدة نهائياً (محاولة إلغاء)',
        startTime: DateTime.utc(2026, 10, 28, 8, 0),
        status: WarStatus.active,
        isSettled: false,
        kingdomNumber: 750,
      );
      fakeRemote.remoteWars[warId] = unSettledCloudWar;

      // تشغيل المزامنة
      await repository.syncAll(kingdomNumber: 750);

      // التأكد من أن الحرب المحلية لا تزال معتمدة ومسوّاة ولم تفقد إغلاقها
      final localCheck = await localRepo.getWarById(warId);
      expect(localCheck!.isSettled, isTrue);
      expect(localCheck.status, WarStatus.finished);
      expect(localCheck.settledBy, 'coord_supreme');
    });

    test('10. عدم الإبلاغ عن نجاح المزامنة عند فشل الرفع أو الجلب', () async {
      fakeRemote.shouldFail = true;
      fakeRemote.failureReason = 'Supabase REST 503 Service Unavailable';

      final war = WarEntity(
        id: 'war_fail_test',
        title: 'معركة اختبار الفشل',
        startTime: DateTime.utc(2026, 10, 29, 10, 0),
        kingdomNumber: 750,
      );
      await repository.saveWar(war);

      // محاولة المزامنة مع سحابة ترجع خطأ
      final result = await repository.syncAll(kingdomNumber: 750);

      expect(
        result.success,
        isFalse,
        reason: 'لا يجوز عرض العملية كناجحة عند فشل السحابة',
      );
      expect(result.error, contains('503 Service Unavailable'));
      expect(repository.currentSyncStatus.phase, WarSyncPhase.error);
      expect(
        repository.currentSyncStatus.lastError,
        contains('503 Service Unavailable'),
      );
    });
  });
}
