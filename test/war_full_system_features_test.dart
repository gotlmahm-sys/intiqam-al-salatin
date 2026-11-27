import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/war_stats_engine.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/services/offline_first_war_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/core/services/network_connectivity_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('1. Canonical War Categories & Configurable Rules (§3)', () {
    test(
      'Supports all 8 canonical war categories from project specifications',
      () {
        expect(WarCategory.values.length, 8);
        final categories = WarCategory.values.map((c) => c.label).toList();
        expect(
          categories,
          containsAll([
            'حرب الممالك',
            'حرب السحاب',
            'الحرب الأسطورية',
            'حرب المجد',
            'حرب القصر',
            'الصحراء الغامضة',
            'الهرم',
            'الآثار',
          ]),
        );
      },
    );

    test('Identifies confirmed vs unconfirmed rules accurately without invented defaults', () {
      // حرب الممالك وحرب القصر وحرب السحاب مؤكدة بحسب المواصفات المعتمدة
      expect(WarCategoryRules.isRuleConfirmed(WarCategory.kingdomWar), isTrue);
      expect(WarCategoryRules.isRuleConfirmed(WarCategory.palaceWar), isTrue);
      expect(WarCategoryRules.isRuleConfirmed(WarCategory.cloudWar), isTrue);

      // باقي الحروب (الصحراء، الآثار، الهرم) تصنف كقواعد تحتاج إلى تحديد لمنع ادعاء أرقام أو قواعد لعب وهمية
      expect(
        WarCategoryRules.isRuleConfirmed(WarCategory.mysteriousDesert),
        isFalse,
      );
      expect(WarCategoryRules.isRuleConfirmed(WarCategory.relicsWar), isFalse);
      expect(WarCategoryRules.isRuleConfirmed(WarCategory.pyramidWar), isFalse);

      final desertConfig = WarCategoryRules.getConfig(
        WarCategory.mysteriousDesert,
      );
      expect(desertConfig.ruleStatus, RuleStatus.needsDefinition);
      expect(desertConfig.ruleStatus.label, 'قاعدة تحتاج إلى تحديد');
    });

    test('WarEntity cleanly serializes and deserializes category field', () {
      final now = DateTime.now().toUtc();
      final war = WarEntity(
        id: 'war_cat_test',
        title: 'معركة السحاب التجريبية',
        category: WarCategory.cloudWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.upcoming,
        coordinatorId: 'coord_1',
        startTime: now.add(const Duration(hours: 1)),
        endTime: now.add(const Duration(hours: 5)),
        durationHours: 4,
        updateCount: 4,
        graceMinutes: 15,
        entryMode: EntryMode.duringInterval,
      );

      final map = war.toMap();
      expect(map['category'], 'cloudWar');

      final reconstructed = WarEntity.fromMap(map);
      expect(reconstructed.category, WarCategory.cloudWar);
      expect(reconstructed.category.label, 'حرب السحاب');
    });
  });

  group('2. Palace & Building Objectives Domain & Assignment Audit (§5)', () {
    late LocalWarRepository repo;

    setUp(() {
      repo = LocalWarRepository();
    });

    test('Objective creation and retrieval works cleanly per war', () async {
      final palaceObj = WarBuildingObjective(
        id: 'obj_palace_1',
        warId: 'war_obj_test',
        name: 'قصر الخلافة المركزي',
        type: ObjectiveType.palace,
        role: ObjectiveRole.defense,
        status: ObjectiveStatus.active,
        instructions: 'تعزيز الدفاع المستمر وتعيين حراس الصف الأول',
        createdAt: DateTime.now().toUtc(),
      );

      await repo.saveObjective(palaceObj);
      final objs = await repo.getObjectives('war_obj_test');
      expect(objs.length, 1);
      expect(objs.first.name, 'قصر الخلافة المركزي');
      expect(objs.first.type, ObjectiveType.palace);
      expect(objs.first.role, ObjectiveRole.defense);
    });

    test('Assigning player to objective and reassigning preserves historical audit trail', () async {
      final now = DateTime.now().toUtc();
      final initialAssignment = PlayerObjectiveAssignment(
        id: 'assign_101',
        warId: 'war_obj_test',
        objectiveId: 'obj_palace_1',
        playerId: 'player_sulaiman',
        playerName: 'سليمان القانوني',
        playerGroup: 'كتيبة الصقور',
        assignedRole: ObjectiveRole.defense,
        assignedAt: now,
        assignedBy: 'coord_main',
        isActive: true,
      );

      await repo.assignPlayerToObjective(initialAssignment);

      var assignments = await repo.getObjectiveAssignments('war_obj_test');
      expect(assignments.length, 1);
      expect(assignments.first.isActive, isTrue);

      // إعادة تعيين اللاعب لهدف آخر (مثلاً برج المنارة للهجوم) مع بيان سبب إلزامي
      await repo.reassignPlayerObjective(
        assignmentId: 'assign_101',
        newObjectiveId: 'obj_turret_2',
        newRole: ObjectiveRole.rally,
        reason: 'نقل تكتيكي لكسر حشد الخصم على المنارة الغربية',
        reassignedBy: 'coord_main',
      );

      assignments = await repo.getObjectiveAssignments('war_obj_test');
      // يجب أن يكون لدينا سجلان: السجل القديم مغلق ومحفوظ، والسجل الجديد نشط
      expect(assignments.length, 2);

      final closed = assignments.firstWhere((a) => a.id == 'assign_101');
      expect(closed.isActive, isFalse);
      expect(
        closed.reassignmentReason,
        'نقل تكتيكي لكسر حشد الخصم على المنارة الغربية',
      );
      expect(closed.reassignedAt, isNotNull);

      final active = assignments.firstWhere((a) => a.isActive);
      expect(active.objectiveId, 'obj_turret_2');
      expect(active.assignedRole, ObjectiveRole.rally);
      expect(active.assignedBy, 'coord_main');
      expect(active.playerName, 'سليمان القانوني');
    });
  });

  group('3. Detailed Inventory Allocation & Consumption Calculation Engine (§9)', () {
    test(
      'Calculates inventory allocation with percentage allocation cleanly',
      () {
        // مخزون التسريعات الكلي = 2000 ساعة
        // المخصص للحرب = 50%
        // خط الأساس للمخصص = 1000 ساعة
        // استهلاك داخل الحرب = 300 ساعة
        final alloc = WarStatsEngine.computeDetailedInventoryAllocation(
          totalStock: 2000.0,
          allocationPercentage: 50.0,
          inWarConsumption: 300.0,
        );

        expect(alloc.baselineAllocated, 1000.0);
        expect(alloc.inWarConsumption, 300.0);
        expect(alloc.remainingAllocated, 700.0);
        expect(alloc.isExceeded, isFalse);
      },
    );

    test(
      'Prevents negative remaining allocated when consumption exceeds cap',
      () {
        final alloc = WarStatsEngine.computeDetailedInventoryAllocation(
          totalStock: 1000.0,
          allocationPercentage: 100.0,
          inWarConsumption: 1400.0,
        );

        expect(alloc.baselineAllocated, 1000.0);
        expect(alloc.inWarConsumption, 1400.0);
        expect(alloc.remainingAllocated, 0.0);
        expect(alloc.isExceeded, isTrue);
        expect(alloc.excessAmount, 400.0);
      },
    );

    test(
      'Computes cumulative and interval consumption without duplicate summing',
      () {
        // لقطة 1: 300 ساعة
        final res1 = WarStatsEngine.computeCumulativeAndIntervalConsumption(
          previousCumulative: 0.0,
          currentCumulative: 300.0,
        );
        expect(res1['interval_delta'], 300.0);

        // لقطة 2: 800 ساعة (استهلاك الفترة الثانية 500 ساعة)
        final res2 = WarStatsEngine.computeCumulativeAndIntervalConsumption(
          previousCumulative: 300.0,
          currentCumulative: 800.0,
        );
        expect(res2['interval_delta'], 500.0);
        expect(res2['current_cumulative'], 800.0);
      },
    );

    test('Estimates consumption pace accurately and flags insufficient data when needed', () {
      final pace = WarStatsEngine.estimateConsumptionPace(
        elapsedHours: 2.0,
        totalDurationHours: 10.0,
        actualConsumed: 200.0,
        budgetLimit: 800.0,
      );

      expect(pace.hasReliableData, isTrue);
      expect(pace.actualPacePerHour, 100.0);
      expect(pace.expectedPacePerHour, 80.0);
      expect(pace.statusMessage, contains('أعلى من المعدل المستهدف'));

      // بيانات غير كافية (أقل من ربع ساعة)
      final insufficient = WarStatsEngine.estimateConsumptionPace(
        elapsedHours: 0.1,
        totalDurationHours: 10.0,
        actualConsumed: 10.0,
        budgetLimit: 800.0,
      );
      expect(insufficient.hasReliableData, isFalse);
      expect(insufficient.statusMessage, contains('البيانات غير كافية'));
    });
  });

  group('4. Online-First Strict Persistence Contracts (§2)', () {
    test('Throws OnlineFirstSyncException when online confirmation is required and server is offline', () async {
      final localRepo = LocalWarRepository();
      final offlineRepo = OfflineFirstWarRepository(
        localRepo: localRepo,
        remote: null,
        connectivityMonitor: SimpleNetworkConnectivityMonitor(
          initialConnected: false,
        ),
        autoSyncOnWrite: false,
      );

      final now = DateTime.now().toUtc();
      final war = WarEntity(
        id: 'war_sync_req',
        title: 'حرب تجريبية لمزامنة الخادم',
        category: WarCategory.kingdomWar,
        warType: WarType.speedupsOnly,
        status: WarStatus.upcoming,
        coordinatorId: 'coord_test',
        startTime: now,
        endTime: now.add(const Duration(hours: 2)),
        durationHours: 2,
        updateCount: 2,
        graceMinutes: 10,
        entryMode: EntryMode.duringInterval,
      );

      // عند طلب requireOnlineConfirmation: true، يجب رمي الاستثناء الصريح لمنع إظهار نجاح وهمي
      await expectLater(
        () => offlineRepo.saveWar(
          war,
          callerRole: AppRole.coordinator,
          requireOnlineConfirmation: true,
        ),
        throwsA(isA<OnlineFirstSyncException>()),
      );

      // التحقق من أن السجل حُفظ محلياً كمسودة لحماية عمل المستخدم من الضياع
      final localWars = await localRepo.getWars();
      expect(localWars.any((w) => w.id == 'war_sync_req'), isTrue);
    });

    test('getAuthoritativeEntries filters out unconfirmed drafts from official shared stats', () async {
      final repo = LocalWarRepository();
      final now = DateTime.now().toUtc();

      // إدخال معتمد سحابياً
      final confirmedEntry = WarEntry(
        id: 'entry_conf_1',
        warId: 'war_auth_test',
        intervalId: 'int_1',
        playerId: 'p1',
        intervalNumber: 1,
        recordedAt: now,
        syncStatus: EntrySyncStatus.synced,
      );

      // مسودة محلية لم تؤكد من الخادم
      final draftEntry = WarEntry(
        id: 'entry_draft_2',
        warId: 'war_auth_test',
        intervalId: 'int_1',
        playerId: 'p2',
        intervalNumber: 1,
        recordedAt: now,
        syncStatus: EntrySyncStatus.localOnly,
      );

      await repo.saveEntry(confirmedEntry);
      await repo.saveEntry(draftEntry);

      final allEntries = await repo.getEntries('war_auth_test');
      expect(allEntries.length, 2);

      final authoritative = await repo.getAuthoritativeEntries('war_auth_test');
      expect(authoritative.length, 1);
      expect(authoritative.first.id, 'entry_conf_1');
      expect(authoritative.first.syncStatus, EntrySyncStatus.synced);
    });
  });

  group('5. Army Calculation Formula & Separation (§10)', () {
    test(
      'Calculates current army = max(0, baseline - lost + healed + added)',
      () {
        // 100k أساسي - 30k خسائر + 10k شفاء + 5k تعزيز
        final stats = WarStatsEngine.computeArmyStats(
          baselineArmy: 100000,
          armyLost: 30000,
          armyHealed: 10000,
          armyAdded: 5000,
        );
        expect(stats.currentArmy, 85000);
        expect(stats.lossPct, 30.0);
        expect(stats.remainingPct, 85.0);

        // منع القيم السالبة
        final zeroClamped = WarStatsEngine.computeArmyStats(
          baselineArmy: 10000,
          armyLost: 50000,
          armyHealed: 0,
          armyAdded: 0,
        );
        expect(zeroClamped.currentArmy, 0);
        expect(zeroClamped.lossPct, 500.0);
        expect(zeroClamped.remainingPct, 0.0);
      },
    );
  });
}
