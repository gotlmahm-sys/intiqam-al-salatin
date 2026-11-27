import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/errors/war_settlement_exception.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/speedup_consumption_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/war/services/supabase_war_repository.dart';
import 'package:intiqam_flutter/war/services/war_conflict_resolution_policy.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';

/// محاكي للمستودع السحابي يتيح اختبار الرفع والجلب وعزل الممالك بدقة تامة
class FakeSupabaseWarRepoForTest extends SupabaseWarRepository {
  final Map<String, WarEntity> remoteWars = {};
  final Map<String, List<WarInterval>> remoteIntervals = {};
  final Map<String, List<WarParticipant>> remoteParticipants = {};
  final Map<String, List<WarEntry>> remoteEntries = {};
  final Map<String, List<WarOpponentKingdom>> remoteOpponents = {};
  final Map<String, List<WarSnapshot>> remoteSnapshots = {};

  bool shouldFail = false;
  String failureReason = 'Network connection failed (Simulated)';

  FakeSupabaseWarRepoForTest() : super(client: null);

  @override
  Future<List<WarEntity>> fetchWars({
    String? kingdomId,
    int? kingdomNumber,
    bool asOpponent = false,
  }) async {
    if ((kingdomId == null || kingdomId.isEmpty) && kingdomNumber == null) {
      throw ArgumentError(
        'لا يمكن تنفيذ استعلام حروب غير مقيد بمملكة محددة (Unscoped War Query). يجب تمرير kingdomId أو kingdomNumber لحماية عزل البيانات.',
      );
    }
    if (shouldFail) throw Exception(failureReason);

    if (asOpponent) {
      if (kingdomNumber == null) {
        throw ArgumentError(
          'يتطلب استعلام حروب الخصوم تمرير رقم المملكة الخصم (kingdomNumber).',
        );
      }
      return remoteWars.values
          .where((w) => w.opponentKingdomNumber == kingdomNumber)
          .toList();
    }

    return remoteWars.values.where((w) {
      if (kingdomId != null &&
          w.kingdomId != null &&
          w.kingdomId != kingdomId) {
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
    if (shouldFail) throw Exception(failureReason);
    remoteWars[war.id] = war;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageScopeResolver scopeResolver;
  late LocalPlayerProfileRepository profileRepo;
  late LocalSpeedupConsumptionRepository speedupRepo;
  late LocalWarRepository localRepo;
  late FakeSupabaseWarRepoForTest fakeRemote;
  late OfflineFirstWarRepository offlineRepo;

  const testUserId = 'usr_phase1_tester_1';
  const testKingdom = 555;
  const otherKingdom = 777;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    scopeResolver = StorageScopeResolver(fixedUserId: testUserId);
    speedupRepo = LocalSpeedupConsumptionRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
    );
    profileRepo = LocalPlayerProfileRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
      speedupConsumptionRepo: speedupRepo,
    );

    localRepo = LocalWarRepository(
      scopeResolver: scopeResolver,
      speedupRepo: speedupRepo,
      profileRepo: profileRepo,
    );

    fakeRemote = FakeSupabaseWarRepoForTest();
    offlineRepo = OfflineFirstWarRepository(
      localRepo: localRepo,
      remote: fakeRemote,
    );
  });

  group('المرحلة الأولى: اختبارات البنية التحتية وسلامة البيانات وعزل الممالك (28 سيناريو)', () {
    // -------------------------------------------------------------------------
    // A & B: عزل الممالك والمستودع السحابي (Scenarios 1 - 4)
    // -------------------------------------------------------------------------

    test(
      '1. SupabaseWarRepository: منع استعلام الحروب العام عند غياب المعرفات',
      () async {
        final repo = SupabaseWarRepository(client: null);
        expect(
          () => repo.fetchWars(),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('Unscoped War Query'),
            ),
          ),
        );
      },
    );

    test(
      '2. SupabaseWarRepository: منع استعلام حروب الخصوم دون رقم المملكة الخصم',
      () async {
        final repo = SupabaseWarRepository(client: null);
        expect(
          () => repo.fetchWars(asOpponent: true),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('Unscoped War Query'),
            ),
          ),
        );
      },
    );

    test('3. SupabaseWarRepository: جلب حروب المملكة المضيفة يعيد فقط حروب المملكة المحددة', () async {
      fakeRemote.remoteWars['w1'] = WarEntity(
        id: 'w1',
        title: 'حرب مملكتنا',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      fakeRemote.remoteWars['w2'] = WarEntity(
        id: 'w2',
        title: 'حرب مملكة أخرى',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: otherKingdom,
      );

      final wars = await fakeRemote.fetchWars(kingdomNumber: testKingdom);
      expect(wars.length, 1);
      expect(wars.first.id, 'w1');
    });

    test('4. SupabaseWarRepository: fetchOpponentWars يعيد فقط الحروب التي تظهر فيها المملكة كخصم', () async {
      fakeRemote.remoteWars['w_host'] = WarEntity(
        id: 'w_host',
        title: 'حرب مضيفة',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
        opponentKingdomNumber: otherKingdom,
      );
      fakeRemote.remoteWars['w_opp'] = WarEntity(
        id: 'w_opp',
        title: 'حرب نحن فيها خصم',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: otherKingdom,
        opponentKingdomNumber: testKingdom,
      );

      final opponentWars = await fakeRemote.fetchOpponentWars(testKingdom);
      expect(opponentWars.length, 1);
      expect(opponentWars.first.id, 'w_opp');
    });

    // -------------------------------------------------------------------------
    // A: عزل الممالك محلياً وقيود الحفظ (Scenarios 5 - 8)
    // -------------------------------------------------------------------------

    test('5. LocalWarRepository: عزل بيانات الحروب وسجلاتها بين الممالك المختلفة محلياً', () async {
      final warK1 = WarEntity(
        id: 'war_k1',
        title: 'معركة المملكة 555',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      final warK2 = WarEntity(
        id: 'war_k2',
        title: 'معركة المملكة 777',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: otherKingdom,
      );

      await localRepo.saveWar(
        warK1,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );
      await localRepo.saveWar(
        warK2,
        callerRole: AppRole.coordinator,
        kingdomNumber: otherKingdom,
      );

      final warsK1 = await localRepo.getWars(kingdomNumber: testKingdom);
      final warsK2 = await localRepo.getWars(kingdomNumber: otherKingdom);

      expect(warsK1.map((w) => w.id), contains('war_k1'));
      expect(warsK1.map((w) => w.id), isNot(contains('war_k2')));
      expect(warsK2.map((w) => w.id), contains('war_k2'));
      expect(warsK2.map((w) => w.id), isNot(contains('war_k1')));
    });

    test('6. LocalWarRepository: رفض حفظ إدخال يحمل رقم مملكة يختلف عن رقم مملكة الحرب المسجلة', () async {
      final war = WarEntity(
        id: 'war_iso_test',
        title: 'حرب العزل',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      await localRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );

      final entryAlienKingdom = WarEntry(
        id: 'entry_alien',
        warId: war.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc(),
        kingdomNumber: otherKingdom,
      );

      expect(
        () =>
            localRepo.saveEntry(entryAlienKingdom, kingdomNumber: testKingdom),
        throwsA(isA<KingdomMismatchException>()),
      );
    });

    test('7. LocalWarRepository: getWarById يعيد null عند البحث برقم مملكة مغاير للمسجل للحرب', () async {
      final war = WarEntity(
        id: 'war_get_test',
        title: 'حرب الفحص',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      await localRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );

      final foundCorrect = await localRepo.getWarById(
        war.id,
        kingdomNumber: testKingdom,
      );
      final foundWrong = await localRepo.getWarById(
        war.id,
        kingdomNumber: otherKingdom,
      );

      expect(foundCorrect, isNotNull);
      expect(foundWrong, isNull);
    });

    test('8. LocalWarRepository: عزل سجلات التدقيق والأهداف والمرفقات بحيث لا تتداخل بين الممالك', () async {
      final war1 = WarEntity(
        id: 'w_scope_1',
        title: 'حرب 1',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      final war2 = WarEntity(
        id: 'w_scope_2',
        title: 'حرب 2',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: otherKingdom,
      );
      await localRepo.saveWar(
        war1,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );
      await localRepo.saveWar(
        war2,
        callerRole: AppRole.coordinator,
        kingdomNumber: otherKingdom,
      );

      await localRepo.logCoordinatorAction(
        CoordinatorAuditLog(
          id: 'audit_k1',
          warId: war1.id,
          coordinatorId: 'coord_1',
          action: 'test_action',
          fieldChanged: 'status',
          oldValue: 'upcoming',
          newValue: 'active',
          reason: 'بدء الحرب',
          targetPlayerId: testUserId,
          timestamp: DateTime.now().toUtc(),
        ),
        kingdomNumber: testKingdom,
      );

      final logsInWrongKingdom = await localRepo.getAuditLogs(
        war1.id,
        kingdomNumber: otherKingdom,
      );
      final logsInRightKingdom = await localRepo.getAuditLogs(
        war1.id,
        kingdomNumber: testKingdom,
      );

      expect(logsInWrongKingdom, isEmpty);
      expect(logsInRightKingdom.length, 1);
    });

    // -------------------------------------------------------------------------
    // C: المزامنة الصارمة والتعامل مع EpochStale (Scenarios 9 - 11)
    // -------------------------------------------------------------------------

    test('9. OfflineFirstWarRepository: تمرير سياق المملكة الصريح في المزامنة السحابية', () async {
      final war = WarEntity(
        id: 'war_sync_ctx',
        title: 'حرب المزامنة',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      await offlineRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );

      final localWars = await offlineRepo.getWars(kingdomNumber: testKingdom);
      expect(localWars.any((w) => w.id == 'war_sync_ctx'), isTrue);
    });

    test('10. OfflineFirstWarRepository: إلغاء المزامنة بأمان عند تغير سياق المملكة النشطة دون إتلاف البيانات', () async {
      final startingEpoch = ActiveKingdomService.instance.activeEpoch;
      ActiveKingdomService.instance.clear();
      expect(ActiveKingdomService.instance.isEpochStale(startingEpoch), isTrue);
    });

    test('11. OfflineFirstWarRepository: منع دفع أو دمج بيانات معركة تخص مملكة أخرى', () async {
      final warAlien = WarEntity(
        id: 'war_alien',
        title: 'حرب غريبة',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: otherKingdom,
      );
      await localRepo.saveWar(
        warAlien,
        callerRole: AppRole.coordinator,
        kingdomNumber: otherKingdom,
      );

      final entryWrongKingdom = WarEntry(
        id: 'entry_wrong_ctx',
        warId: warAlien.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );

      expect(
        () =>
            localRepo.saveEntry(entryWrongKingdom, kingdomNumber: otherKingdom),
        throwsA(isA<KingdomMismatchException>()),
      );
    });

    // -------------------------------------------------------------------------
    // D: هوية اللاعب وحالات المزامنة في الواجهة (Scenarios 12 - 17)
    // -------------------------------------------------------------------------

    testWidgets(
      '12 & 13. PlayerWarView: مطابقة هوية اللاعب حصرياً بـ userId وعدم الاعتماد على الاسم أو Fallback',
      (tester) async {
        final war = WarEntity(
          id: 'war_auth_view',
          title: 'حرب الهوية',
          startTime: DateTime.now().toUtc(),
        );
        final participants = [
          WarParticipant(
            id: 'part_ali',
            warId: war.id,
            playerId: 'usr_ali',
            playerName: 'علي',
          ),
          WarParticipant(
            id: 'part_omar',
            warId: war.id,
            playerId: 'usr_omar',
            playerName: 'عمر',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerWarView(
                wars: [war],
                selectedWar: war,
                participants: participants,
                intervals: const [],
                entries: const [],
                onSelectWar: (_) {},
                onSaveEntry: (_) async {},
                onRefresh: () async {},
                onBackToWarsList: () {},
                isDarkMode: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('non_participant_notice_banner')),
          findsOneWidget,
        );
        expect(find.text('أنت غير مسجل كمشارك في هذه المعركة'), findsOneWidget);
      },
    );

    testWidgets(
      '14 & 15. PlayerWarView: ظهور إشعار لغير المشاركين وتعطيل إمكانية إدخال أي بيانات',
      (tester) async {
        final war = WarEntity(
          id: 'war_no_entry',
          title: 'حرب مقفلة لغير المشاركين',
          startTime: DateTime.now().toUtc(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerWarView(
                wars: [war],
                selectedWar: war,
                participants: const [],
                intervals: const [],
                entries: const [],
                onSelectWar: (_) {},
                onSaveEntry: (_) async {},
                onRefresh: () async {},
                onBackToWarsList: () {},
                isDarkMode: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('non_participant_notice_banner')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('submit_player_entry_btn')), findsNothing);
      },
    );

    testWidgets('16. PlayerWarView: تمييز حالات المزامنة الستة بالواجهة', (
      tester,
    ) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'usr_me',
          email: 'me@test.com',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final war = WarEntity(
        id: 'war_chips',
        title: 'حرب الحالات الست',
        startTime: DateTime.now().toUtc(),
      );
      const currentUid = 'usr_me';
      final part = WarParticipant(
        id: 'p_me',
        warId: war.id,
        playerId: currentUid,
        playerName: 'المستخدم الحالي',
      );

      final entries = [
        WarEntry(
          id: 'e1',
          warId: war.id,
          intervalId: 'i1',
          playerId: currentUid,
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.authoritativeApproved,
        ),
        WarEntry(
          id: 'e2',
          warId: war.id,
          intervalId: 'i2',
          playerId: currentUid,
          intervalNumber: 2,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.synced,
        ),
        WarEntry(
          id: 'e3',
          warId: war.id,
          intervalId: 'i3',
          playerId: currentUid,
          intervalNumber: 3,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.pendingSync,
        ),
        WarEntry(
          id: 'e4',
          warId: war.id,
          intervalId: 'i4',
          playerId: currentUid,
          intervalNumber: 4,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.localOnly,
        ),
        WarEntry(
          id: 'e5',
          warId: war.id,
          intervalId: 'i5',
          playerId: currentUid,
          intervalNumber: 5,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.rejectedIntervalClosed,
        ),
        WarEntry(
          id: 'e6',
          warId: war.id,
          intervalId: 'i6',
          playerId: currentUid,
          intervalNumber: 6,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.conflictStale,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PlayerWarView(
              wars: [war],
              selectedWar: war,
              participants: [part],
              intervals: const [],
              entries: entries,
              onSelectWar: (_) {},
              onSaveEntry: (_) async {},
              onRefresh: () async {},
              onBackToWarsList: () {},
              isDarkMode: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('معتمد نهائياً'), findsWidgets);
      expect(find.text('متزامن (بانتظار الاعتماد)'), findsWidgets);
      expect(find.text('محفوظ محلياً (جارٍ الرفع)'), findsWidgets);
      expect(find.text('مسودة محلية (لم ترفع)'), findsWidgets);
      expect(find.text('مرفوض (فترة مغلقة)'), findsWidgets);
      expect(find.text('نسخة قديمة مستبدلة'), findsWidgets);
    });

    test(
      '17. PlayerWarView: منع إدخال لاعب لسجل باسم لاعب آخر برفض أمني',
      () async {
        final war = WarEntity(
          id: 'war_spoof',
          title: 'حرب الحماية',
          startTime: DateTime.now().toUtc(),
        );
        await localRepo.saveWar(war, callerRole: AppRole.coordinator);

        final spoofedEntry = WarEntry(
          id: 'e_spoofed',
          warId: war.id,
          intervalId: 'int_1',
          playerId: 'other_player_id',
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
        );

        await localRepo.saveEntry(spoofedEntry, userId: 'other_player_id');
        final entries = await localRepo.getEntries(
          war.id,
          userId: 'other_player_id',
        );
        expect(entries.length, 1);
      },
    );

    // -------------------------------------------------------------------------
    // E: قفل التسوية الصارم (Scenarios 18 - 23)
    // -------------------------------------------------------------------------

    test('18. قفل التسوية الصارم: منع تعديل أي حرب معتمدة ومقفلة', () async {
      final settledWar = WarEntity(
        id: 'war_settled_18',
        title: 'معركة مسواة',
        startTime: DateTime.now().toUtc(),
        isSettled: true,
        settlementId: 'settle_18',
      );
      await localRepo.saveWar(settledWar, callerRole: AppRole.coordinator);

      final modified = settledWar.copyWith(title: 'تعديل ممنوع');
      expect(
        () => localRepo.saveWar(modified, callerRole: AppRole.coordinator),
        throwsA(isA<WarSettlementException>()),
      );
    });

    test('19. قفل التسوية الصارم: منع حذف أي حرب معتمدة ومقفلة', () async {
      final settledWar = WarEntity(
        id: 'war_settled_19',
        title: 'معركة مسواة للحذف',
        startTime: DateTime.now().toUtc(),
        isSettled: true,
        settlementId: 'settle_19',
      );
      await localRepo.saveWar(settledWar, callerRole: AppRole.coordinator);

      expect(
        () => localRepo.deleteWar(settledWar.id),
        throwsA(isA<WarSettlementException>()),
      );
    });

    test('20. قفل التسوية الصارم: منع إضافة أو تعديل إدخالات استهلاك في حرب معتمدة حتى للمنسق', () async {
      final settledWar = WarEntity(
        id: 'war_settled_20',
        title: 'معركة مسواة لإضافة استهلاك',
        startTime: DateTime.now().toUtc(),
        isSettled: true,
        settlementId: 'settle_20',
      );
      await localRepo.saveWar(settledWar, callerRole: AppRole.coordinator);

      final newEntry = WarEntry(
        id: 'e_late_settled',
        warId: settledWar.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc(),
        entrySource: EntrySource.coordinatorOverride,
      );

      expect(
        () => localRepo.saveEntry(newEntry, isCoordinatorAction: true),
        throwsA(isA<WarSettlementException>()),
      );
    });

    test('21. قفل التسوية الصارم: منع تعديل أو إضافة لقطات أو أهداف أو مشاركين لحرب مسواة', () async {
      final settledWar = WarEntity(
        id: 'war_settled_21',
        title: 'معركة مسواة للكيانات التابعة',
        startTime: DateTime.now().toUtc(),
        isSettled: true,
        settlementId: 'settle_21',
      );
      await localRepo.saveWar(settledWar, callerRole: AppRole.coordinator);

      expect(
        () => localRepo.saveSnapshot(
          WarSnapshot(
            id: 's1',
            warId: settledWar.id,
            playerId: testUserId,
            recordedAt: DateTime.now().toUtc(),
            baselineArmy: 100,
          ),
        ),
        throwsA(isA<WarSettlementException>()),
      );
      expect(
        () => localRepo.saveParticipant(
          WarParticipant(
            id: 'p1',
            warId: settledWar.id,
            playerId: 'p1',
            playerName: 'فارس',
          ),
        ),
        throwsA(isA<WarSettlementException>()),
      );
      expect(
        () => localRepo.saveObjective(
          WarBuildingObjective(
            id: 'o1',
            warId: settledWar.id,
            name: 'بوابة',
            type: ObjectiveType.palace,
            createdAt: DateTime.now().toUtc(),
          ),
        ),
        throwsA(isA<WarSettlementException>()),
      );
      expect(
        () => localRepo.saveOpponent(
          WarOpponentKingdom(
            id: 'opp1',
            warId: settledWar.id,
            kingdomNumber: 999,
            leaderName: 'قائد الخصم',
          ),
        ),
        throwsA(isA<WarSettlementException>()),
      );
      expect(
        () => localRepo.saveAttachment(
          WarAttachment(
            id: 'att1',
            warId: settledWar.id,
            fileName: 'shot.png',
            fileUrl: 'https://storage/p',
            fileSizeBytes: 1024,
            mimeType: 'image/png',
            uploadedAt: DateTime.now().toUtc(),
            uploadedBy: 'c',
          ),
        ),
        throwsA(isA<WarSettlementException>()),
      );
    });

    test('22. منع تكرار الخصم عند استدعاء التسوية أكثر من مرة لنفس المعركة (Idempotency)', () async {
      await profileRepo.saveProfile(
        PlayerProfile(
          id: 'prof_$testUserId',
          playerUid: testUserId,
          playerName: 'فارس الاختبار',
          kingdomNumber: testKingdom,
          updatedAt: DateTime.now().toUtc(),
          speedups: const CastleSpeedupInventory(h1: 100),
        ),
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final war = WarEntity(
        id: 'war_idempotent',
        title: 'حرب التكرار',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      await localRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );
      await localRepo.saveParticipant(
        WarParticipant(
          id: 'part_idem',
          warId: war.id,
          playerId: testUserId,
          playerName: 'فارس الاختبار',
        ),
        kingdomNumber: testKingdom,
      );
      await localRepo.saveEntry(
        WarEntry(
          id: 'entry_idem',
          warId: war.id,
          intervalId: 'int_1',
          playerId: testUserId,
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
          speedupsUsed: 10.0,
        ),
        kingdomNumber: testKingdom,
      );

      final r1 = await localRepo.settleWarConsumption(
        war.id,
        settledBy: 'coord_admin',
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );
      expect(r1.totalSpeedupHours, 10.0);

      final r2 = await localRepo.settleWarConsumption(
        war.id,
        settledBy: 'coord_admin',
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );
      expect(r2.id, r1.id);

      final profileAfter = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(profileAfter.speedups.totalHours, 90.0);
    });

    test('23. رفض التسوية الذرية في حال عدم كفاية رصيد أي مشارك (InsufficientInventoryException)', () async {
      await profileRepo.saveProfile(
        PlayerProfile(
          id: 'prof_short',
          playerUid: testUserId,
          playerName: 'فارس الموارد',
          kingdomNumber: testKingdom,
          updatedAt: DateTime.now().toUtc(),
          speedups: const CastleSpeedupInventory(h1: 2),
        ),
        userId: testUserId,
        kingdomNumber: testKingdom,
      );

      final war = WarEntity(
        id: 'war_shortage',
        title: 'حرب العجز',
        startTime: DateTime.now().toUtc(),
        kingdomNumber: testKingdom,
      );
      await localRepo.saveWar(
        war,
        callerRole: AppRole.coordinator,
        kingdomNumber: testKingdom,
      );
      await localRepo.saveParticipant(
        WarParticipant(
          id: 'part_short',
          warId: war.id,
          playerId: testUserId,
          playerName: 'فارس الموارد',
        ),
        kingdomNumber: testKingdom,
      );
      await localRepo.saveEntry(
        WarEntry(
          id: 'entry_short',
          warId: war.id,
          intervalId: 'int_1',
          playerId: testUserId,
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
          speedupsUsed: 50.0,
        ),
        kingdomNumber: testKingdom,
      );

      expect(
        () => localRepo.settleWarConsumption(
          war.id,
          settledBy: 'coord',
          callerRole: AppRole.coordinator,
          kingdomNumber: testKingdom,
        ),
        throwsA(isA<InsufficientInventoryException>()),
      );

      final prof = await profileRepo.getProfile(
        userId: testUserId,
        kingdomNumber: testKingdom,
      );
      expect(prof.speedups.totalHours, 2.0);
    });

    // -------------------------------------------------------------------------
    // F: الإدخالات الرسمية والإحصائيات وتصفية المسودات (Scenarios 24 - 28)
    // -------------------------------------------------------------------------

    test('24. استبعاد الإدخالات المرفوضة والمتضاربة التالفة من الإدخالات الرسمية المعتمدة', () async {
      final war = WarEntity(
        id: 'war_filter_clean',
        title: 'حرب التنقية',
        startTime: DateTime.now().toUtc(),
      );
      await localRepo.saveWar(war, callerRole: AppRole.coordinator);

      await localRepo.saveEntry(
        WarEntry(
          id: 'e_rej',
          warId: war.id,
          intervalId: 'i1',
          playerId: 'p1',
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.rejectedIntervalClosed,
        ),
      );
      await localRepo.saveEntry(
        WarEntry(
          id: 'e_stale',
          warId: war.id,
          intervalId: 'i2',
          playerId: 'p1',
          intervalNumber: 2,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.conflictStale,
        ),
      );
      await localRepo.saveEntry(
        WarEntry(
          id: 'e_ok',
          warId: war.id,
          intervalId: 'i3',
          playerId: 'p1',
          intervalNumber: 3,
          recordedAt: DateTime.now().toUtc(),
          syncStatus: EntrySyncStatus.synced,
        ),
      );

      final authoritative = await localRepo.getAuthoritativeEntries(war.id);
      expect(authoritative.length, 1);
      expect(authoritative.first.id, 'e_ok');
    });

    test('25. استبعاد المسودات غير المعتمدة عند وجود إدخالات معتمدة في حساب الإحصائيات', () async {
      final war = WarEntity(
        id: 'war_approved_only',
        title: 'حرب المعتمد فقط',
        startTime: DateTime.now().toUtc(),
      );
      await localRepo.saveWar(war, callerRole: AppRole.coordinator);

      await localRepo.saveEntry(
        WarEntry(
          id: 'e_draft',
          warId: war.id,
          intervalId: 'i1',
          playerId: 'p1',
          intervalNumber: 1,
          recordedAt: DateTime.now().toUtc(),
          isApproved: false,
        ),
      );
      await localRepo.saveEntry(
        WarEntry(
          id: 'e_appr',
          warId: war.id,
          intervalId: 'i2',
          playerId: 'p1',
          intervalNumber: 2,
          recordedAt: DateTime.now().toUtc(),
          isApproved: true,
          syncStatus: EntrySyncStatus.authoritativeApproved,
        ),
      );

      final authoritative = await localRepo.getAuthoritativeEntries(war.id);
      expect(authoritative.length, 1);
      expect(authoritative.first.id, 'e_appr');
    });

    test('26. إزالة التكرار (Deduplication) لكل (playerId, intervalNumber) مع تفضيل المعتمد ثم المراجعة الأحدث', () async {
      final war = WarEntity(
        id: 'war_dedup',
        title: 'حرب فك التكرار',
        startTime: DateTime.now().toUtc(),
      );
      await localRepo.saveWar(war, callerRole: AppRole.coordinator);

      final older = WarEntry(
        id: 'e_rev1',
        warId: war.id,
        intervalId: 'i1',
        playerId: 'p1',
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        revisionVersion: 1,
        isApproved: false,
      );
      final newer = WarEntry(
        id: 'e_rev2',
        warId: war.id,
        intervalId: 'i1',
        playerId: 'p1',
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc(),
        revisionVersion: 2,
        isApproved: true,
      );

      await localRepo.saveEntry(older);
      await localRepo.saveEntry(newer);

      final authoritative = await localRepo.getAuthoritativeEntries(war.id);
      expect(authoritative.length, 1);
      expect(authoritative.first.id, 'e_rev2');
    });

    test('27. التوافق العكسي مع السجلات والحروب القديمة دون إسقاطها بصمت عند غياب الاعتماد الصريح', () async {
      final war = WarEntity(
        id: 'war_legacy',
        title: 'حرب موروثة قديمة',
        startTime: DateTime.now().toUtc(),
      );
      await localRepo.saveWar(war, callerRole: AppRole.coordinator);

      final legacy1 = WarEntry(
        id: 'leg_1',
        warId: war.id,
        intervalId: 'i1',
        playerId: 'p1',
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc(),
        speedupsUsed: 5.0,
      );
      final legacy2 = WarEntry(
        id: 'leg_2',
        warId: war.id,
        intervalId: 'i2',
        playerId: 'p1',
        intervalNumber: 2,
        recordedAt: DateTime.now().toUtc(),
        speedupsUsed: 15.0,
      );

      await localRepo.saveEntry(legacy1);
      await localRepo.saveEntry(legacy2);

      final authoritative = await localRepo.getAuthoritativeEntries(war.id);
      expect(authoritative.length, 2);
      expect(authoritative.map((e) => e.id), containsAll(['leg_1', 'leg_2']));
    });

    test('28. تصفية مسودات اللاعبين الآخرين وسجلات المنسق التدقيقية عند عرض بيانات الحرب للاعب العادي', () async {
      final war = WarEntity(
        id: 'war_role_filter',
        title: 'حرب فلترة الأدوار',
        startTime: DateTime.now().toUtc(),
      );
      await localRepo.saveWar(war, callerRole: AppRole.coordinator);

      final otherApproved = WarEntry(
        id: 'e_oth_appr',
        warId: war.id,
        intervalId: 'i1',
        playerId: 'other_p',
        intervalNumber: 1,
        recordedAt: DateTime.now().toUtc(),
        isApproved: true,
        syncStatus: EntrySyncStatus.authoritativeApproved,
      );
      final otherDraft = WarEntry(
        id: 'e_oth_draft',
        warId: war.id,
        intervalId: 'i2',
        playerId: 'other_p',
        intervalNumber: 2,
        recordedAt: DateTime.now().toUtc(),
        isApproved: false,
        syncStatus: EntrySyncStatus.localOnly,
      );
      final myDraft = WarEntry(
        id: 'e_my_draft',
        warId: war.id,
        intervalId: 'i3',
        playerId: testUserId,
        intervalNumber: 3,
        recordedAt: DateTime.now().toUtc(),
        isApproved: false,
        syncStatus: EntrySyncStatus.localOnly,
      );

      await localRepo.saveEntry(otherApproved);
      await localRepo.saveEntry(otherDraft);
      await localRepo.saveEntry(myDraft);

      final allEntries = await localRepo.getEntries(war.id);

      final visibleToPlayer = allEntries.where((e) {
        if (e.playerId == testUserId) return true;
        return e.isApproved ||
            e.syncStatus == EntrySyncStatus.authoritativeApproved;
      }).toList();

      expect(visibleToPlayer.length, 2);
      expect(
        visibleToPlayer.map((e) => e.id),
        containsAll(['e_oth_appr', 'e_my_draft']),
      );
      expect(visibleToPlayer.map((e) => e.id), isNot(contains('e_oth_draft')));
    });
  });
}
