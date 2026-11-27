import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../calculators/models/troop_training_rate.dart';
import '../../calculators/training_calculator_engine.dart';
import '../../coordinator/models/coordinator_army_models.dart';
import '../../kingdom/models/kingdom_models.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/models/player_profile.dart';
import '../../rbac/models/rbac_models.dart';
import '../../war/models/war_models.dart';
import 'account_manager_service.dart';
import 'storage_scope_resolver.dart';
import 'supabase_auth_service.dart';

/// نتيجة فحص ومعاينة التنظيف التجريبي (Dry Run)
class CleanupDryRunSummary {
  final String batchId;
  final bool isSeeded;
  final int accountsCount;
  final List<String> accountsList;
  final int kingdomNumber;
  final String kingdomName;
  final int warsCount;
  final List<String> warsList;
  final int storageKeysCount;
  final List<String> storageKeys;
  final bool canSafelyDelete;
  final String message;

  int get testAccountsCount => accountsCount;
  int get testKeysCount => storageKeysCount;
  List<String> get keysToDelete => storageKeys;

  const CleanupDryRunSummary({
    required this.batchId,
    required this.isSeeded,
    required this.accountsCount,
    required this.accountsList,
    required this.kingdomNumber,
    required this.kingdomName,
    required this.warsCount,
    required this.warsList,
    required this.storageKeysCount,
    required this.storageKeys,
    required this.canSafelyDelete,
    required this.message,
  });

  Map<String, dynamic> toMap() => {
    'batch_id': batchId,
    'is_seeded': isSeeded,
    'accounts_count': accountsCount,
    'accounts_list': accountsList,
    'kingdom_number': kingdomNumber,
    'kingdom_name': kingdomName,
    'wars_count': warsCount,
    'wars_list': warsList,
    'storage_keys_count': storageKeysCount,
    'storage_keys': storageKeys,
    'can_safely_delete': canSafelyDelete,
    'message': message,
  };
}

/// نتيجة عملية تنظيف بيئة الاختبار
class CleanupExecutionResult {
  final bool success;
  final int deletedKeysCount;
  final int deletedAccountsCount;
  final String message;
  final String batchId;

  int get removedAccountsCount => deletedAccountsCount;

  const CleanupExecutionResult({
    required this.success,
    required this.deletedKeysCount,
    required this.deletedAccountsCount,
    required this.message,
    this.batchId = RealisticTestEnvironmentService.batchId,
  });
}

/// خدمة إدارة وتجهيز وتنظيف بيئة الاختبار الواقعية المتكاملة
///
/// توفر:
/// 1. 7 حسابات اختبار حقيقية تغطي هرم الأدوار السبعة بكامل صلاحياتها.
/// 2. مملكة اختبارية معزولة (#999) تربط الحسابات بعلاقات العضوية المعتمدة.
/// 3. بيانات جيش ومخزون واقعية متفاوتة ومفصلة للاعبين الثلاثة مع بقاء الجيش الأساسي مستقلاً عن الخسائر.
/// 4. معدلات تدريب تجريبية محفوظة بنطاق كل مستخدم.
/// 5. 3 حروب تغطي الحالات (جارية قيد الانتظار للتسوية يدويًا، مكتملة ومسواة بإيصال وسجل تدقيق، وأرشيفية دفاعية).
/// 6. سجل تعريفي موحد (`test_env_intiqam_v1`) يمنع المساس ببيانات حقيقية.
/// 7. آلية معاينة وتنظيف دقيقة (`dry-run` ثم حذف موجه بالمعرفات).
class RealisticTestEnvironmentService {
  static const String batchId = 'test_env_intiqam_v1';
  static const int testKingdomNumber = 999;
  static const String testKingdomName = 'مملكة النصر التجريبية #999';
  static const String testKingdomId = 'k-999';
  static const String defaultTestPassword = 'Test@123456';

  static const String _registryKey = 'intiqam_test_environment_registry_v1';
  static final RealisticTestEnvironmentService instance =
      RealisticTestEnvironmentService();

  final AccountManagerService _accountManager;
  final SupabaseAuthService _authService;
  final ActiveKingdomService _kingdomService;
  final StorageScopeResolver _scopeResolver;

  RealisticTestEnvironmentService({
    AccountManagerService? accountManager,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
    StorageScopeResolver? scopeResolver,
  }) : _accountManager = accountManager ?? AccountManagerService.instance,
       _authService = authService ?? SupabaseAuthService.instance,
       _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _scopeResolver = scopeResolver ?? StorageScopeResolver();

  // --------------------------------------------------------------------------
  // تعريف الحسابات السبعة
  // --------------------------------------------------------------------------

  static const List<Map<String, dynamic>> testAccountsDefinitions = [
    {
      'id': 'usr_test_owner_sys',
      'email': 'test.owner@system.local',
      'name': 'مالك النظام العام',
      'role': AppRole.owner,
      'is_owner': true,
      'raw_roles': ['owner'],
      'desc':
          'اختبار الإدارة العامة وصلاحيات المالك وتراخيص الممالك وسجل التدقيق',
    },
    {
      'id': 'usr_test_ko_999',
      'email': 'test.kingdom.owner@kingdom999.test',
      'name': 'صاحب مملكة 999',
      'role': AppRole.kingdomOwner,
      'is_owner': false,
      'raw_roles': ['kingdom_owner'],
      'desc': 'اختبار إدارة المملكة وتعيين المنسقين والترخيص',
    },
    {
      'id': 'usr_test_coord_999',
      'email': 'test.coordinator@kingdom999.test',
      'name': 'منسق حرب مملكة 999',
      'role': AppRole.coordinator,
      'is_owner': false,
      'raw_roles': ['coordinator'],
      'desc': 'اختبار إدارة اللاعبين وإنشاء الحروب ومراجعة واعتماد الاستهلاك',
    },
    {
      'id': 'usr_test_assistant_999',
      'email': 'test.assistant@kingdom999.test',
      'name': 'مساعد منسق مملكة 999',
      'role': AppRole.assistantCoordinator,
      'is_owner': false,
      'raw_roles': ['assistant'],
      'desc': 'اختبار مصفوفة الحرب والصلاحيات السبع المحدودة للمساعد',
    },
    {
      'id': 'usr_test_player1_999',
      'email': 'test.player1@kingdom999.test',
      'name': 'قائد الحشود (اللاعب 1)',
      'role': AppRole.player,
      'is_owner': false,
      'raw_roles': ['player'],
      'desc': 'اختبار لاعب بجيش كبير (1.4M) ومخزون ضخم وتسريعات عالية',
    },
    {
      'id': 'usr_test_player2_999',
      'email': 'test.player2@kingdom999.test',
      'name': 'فارس الدعم (اللاعب 2)',
      'role': AppRole.player,
      'is_owner': false,
      'raw_roles': ['player'],
      'desc': 'اختبار لاعب بجيش متوسط (600K) ومخزون متوازن',
    },
    {
      'id': 'usr_test_player3_999',
      'email': 'test.player3@kingdom999.test',
      'name': 'حارس القلعة (اللاعب 3)',
      'role': AppRole.player,
      'is_owner': false,
      'raw_roles': ['player'],
      'desc':
          'اختبار لاعب بجيش أصغر (200K) واختبار مقارنة اللاعبين وتعدد الحسابات',
    },
  ];

  // --------------------------------------------------------------------------
  // التحقق من حالة البيئة
  // --------------------------------------------------------------------------

  /// هل بيئة الاختبار مجهزة ومسجلة حالياً؟
  Future<bool> isEnvironmentSeeded() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_registryKey);
  }

  /// الاسم البديل المتوافق لـ isEnvironmentSeeded
  Future<bool> isTestEnvironmentSeeded() => isEnvironmentSeeded();

  /// البحث عن حساب اختبار بالبريد
  static Map<String, dynamic>? findTestAccountByEmail(String email) {
    final clean = email.trim().toLowerCase();
    for (final acc in testAccountsDefinitions) {
      if ((acc['email'] as String).toLowerCase() == clean) {
        return acc;
      }
    }
    return null;
  }

  /// إنشاء UserSessionState لحساب اختبار معين
  static UserSessionState createSessionForTestAccount(
    Map<String, dynamic> def,
  ) {
    return UserSessionState(
      userId: def['id'] as String,
      email: def['email'] as String,
      displayName: def['name'] as String,
      accountStatus: AccountStatus.active,
      rawRoles: List<String>.from(def['raw_roles'] as List),
      primaryRole: def['role'] as AppRole,
      isOwner: def['is_owner'] as bool,
    );
  }

  // --------------------------------------------------------------------------
  // تجهيز بيئة الاختبار (Seeding)
  // --------------------------------------------------------------------------

  Future<void> seedRealisticTestEnvironment() async {
    final prefs = await SharedPreferences.getInstance();
    final trackedKeys = <String>{};

    // 1. تسجيل الحسابات السبعة في AccountManagerService
    for (final def in testAccountsDefinitions) {
      final role = def['role'] as AppRole;
      final session = UserSessionState(
        userId: def['id'] as String,
        email: def['email'] as String,
        displayName: def['name'] as String,
        accountStatus: AccountStatus.active,
        rawRoles: List<String>.from(def['raw_roles'] as List),
        primaryRole: role,
        isOwner: def['is_owner'] as bool,
      );
      await _accountManager.saveAccount(session);
    }

    // 2. ربط عضويات المملكة التجريبية 999
    final kingdomMembers = [
      {'id': 'usr_test_ko_999', 'role': AppRole.kingdomOwner},
      {'id': 'usr_test_coord_999', 'role': AppRole.coordinator},
      {'id': 'usr_test_assistant_999', 'role': AppRole.assistantCoordinator},
      {'id': 'usr_test_player1_999', 'role': AppRole.player},
      {'id': 'usr_test_player2_999', 'role': AppRole.player},
      {'id': 'usr_test_player3_999', 'role': AppRole.player},
    ];

    const allAssistantPerms = {
      AssistantPermission.viewPlayerProfiles,
      AssistantPermission.editWarMatrix,
      AssistantPermission.inputOnBehalf,
      AssistantPermission.reviewAndApprove,
      AssistantPermission.manageOpponentData,
      AssistantPermission.openCloseIntervals,
      AssistantPermission.exportWarReports,
    };

    for (final mem in kingdomMembers) {
      final uid = mem['id'] as String;
      final role = mem['role'] as AppRole;

      final membership = KingdomMembership(
        id: 'mb-$uid-$testKingdomNumber',
        kingdomId: testKingdomId,
        userId: uid,
        kingdomNumber: testKingdomNumber,
        kingdomName: testKingdomName,
        roleInKingdom: role,
        grantedPermissions: role == AppRole.assistantCoordinator
            ? allAssistantPerms
            : const {},
        joinedAt: DateTime.now().toUtc(),
      );

      final memRaw = jsonEncode(membership.toMap());
      final memKey = _scopeResolver.buildKey(
        'user_kingdom_memberships_v1',
        uid,
      );
      await prefs.setStringList(memKey, [memRaw]);
      trackedKeys.add(memKey);

      final activeKdKey = _scopeResolver.buildKey(
        'active_kingdom_number_v1',
        uid,
      );
      await prefs.setString(activeKdKey, testKingdomNumber.toString());
      trackedKeys.add(activeKdKey);
    }

    // 3. تجهيز بيانات اللاعبين الثلاثة (الجيش والمخزون ومعدلات التدريب)
    await _seedPlayerData(
      prefs: prefs,
      userId: 'usr_test_player1_999',
      playerUid: 'PL-999-01',
      playerName: 'قائد الحشود (اللاعب 1)',
      castleLevel: 40,
      gloryLevel: 5,
      princeLevel: 60,
      combatPower: 45000000.0,
      infantryByTier: {
        'gilded': 40000,
        'armored': 50000,
        'super12': 75000,
        'super11': 60000,
        'tier10': 125000,
      },
      archersByTier: {
        'gilded': 40000,
        'armored': 50000,
        'super12': 75000,
        'super11': 65000,
        'tier10': 120000,
      },
      cavalryByTier: {
        'gilded': 40000,
        'armored': 50000,
        'super12': 75000,
        'super11': 65000,
        'tier10': 120000,
      },
      chariotsByTier: {
        'gilded': 30000,
        'armored': 50000,
        'super12': 75000,
        'super11': 60000,
        'tier10': 135000,
      },
      wheatDirect: 200000000.0,
      wheatBag: 300000000.0,
      woodDirect: 200000000.0,
      woodBag: 250000000.0,
      ironDirect: 50000000.0,
      ironBag: 70000000.0,
      silverDirect: 25000000.0,
      silverBag: 35000000.0,
      meteorDirect: 10000000.0,
      meteorBag: 15000000.0,
      crystalDirect: 5000000.0,
      crystalBag: 10000000.0,
      antidoteDirect: 3000000.0,
      antidoteBag: 5000000.0,
      m1: 600,
      m5: 360,
      m15: 200,
      m30: 120,
      h1: 150,
      h2: 100,
      h8: 30,
      h12: 20,
      h24: 10,
      boxes2h: 50,
      gloryCoins: 5000.0,
      trainingRates: [
        const SavedTrainingRate(
          id: 'rate_pl1_elite',
          name: 'تدريب حشود النخبة (مضاعف 2.5x)',
          troopType: 'infantry',
          armyTier: 'gilded',
          referenceSoldiers: 5000,
          cycleTime: TrainingCycleTime(
            days: 0,
            hours: 8,
            minutes: 30,
            seconds: 0,
          ),
          powerPerSoldier: 45.0,
          resourceCosts: TrainingResourceCosts(
            wheat: 2500000,
            wood: 2500000,
            iron: 800000,
            silver: 400000,
            crystal: 80000,
            meteor: 150000,
            antidote: 40000,
          ),
          discountPct: 15.0,
          resourceMultipliers: {'iron': 6, 'silver': 24},
        ),
        const SavedTrainingRate(
          id: 'rate_pl1_speed',
          name: 'تدريب سريع للمشاة (1.8x)',
          troopType: 'infantry',
          armyTier: 'super12',
          referenceSoldiers: 4000,
          cycleTime: TrainingCycleTime(
            days: 0,
            hours: 4,
            minutes: 15,
            seconds: 0,
          ),
          powerPerSoldier: 35.0,
          resourceCosts: TrainingResourceCosts(
            wheat: 1600000,
            wood: 1600000,
            iron: 500000,
            silver: 250000,
            crystal: 40000,
            meteor: 80000,
            antidote: 20000,
          ),
        ),
      ],
      trackedKeys: trackedKeys,
    );

    await _seedPlayerData(
      prefs: prefs,
      userId: 'usr_test_player2_999',
      playerUid: 'PL-999-02',
      playerName: 'فارس الدعم (اللاعب 2)',
      castleLevel: 35,
      gloryLevel: 3,
      princeLevel: 50,
      combatPower: 20000000.0,
      infantryByTier: {
        'armored': 25000,
        'super12': 35000,
        'super11': 35000,
        'tier10': 55000,
      },
      archersByTier: {
        'armored': 25000,
        'super12': 35000,
        'super11': 35000,
        'tier10': 55000,
      },
      cavalryByTier: {
        'armored': 25000,
        'super12': 35000,
        'super11': 35000,
        'tier10': 55000,
      },
      chariotsByTier: {
        'armored': 25000,
        'super12': 35000,
        'super11': 35000,
        'tier10': 55000,
      },
      wheatDirect: 80000000.0,
      wheatBag: 120000000.0,
      woodDirect: 70000000.0,
      woodBag: 110000000.0,
      ironDirect: 15000000.0,
      ironBag: 25000000.0,
      silverDirect: 8000000.0,
      silverBag: 12000000.0,
      meteorDirect: 3000000.0,
      meteorBag: 5000000.0,
      crystalDirect: 1500000.0,
      crystalBag: 2500000.0,
      antidoteDirect: 1000000.0,
      antidoteBag: 1000000.0,
      m1: 300,
      m5: 180,
      m15: 100,
      m30: 60,
      h1: 60,
      h2: 40,
      h8: 15,
      h12: 10,
      h24: 5,
      boxes2h: 20,
      gloryCoins: 2000.0,
      trainingRates: [
        const SavedTrainingRate(
          id: 'rate_pl2_cavalry',
          name: 'تدريب متوازن للفرسان (1.5x)',
          troopType: 'cavalry',
          armyTier: 'super12',
          referenceSoldiers: 3500,
          cycleTime: TrainingCycleTime(
            days: 0,
            hours: 3,
            minutes: 45,
            seconds: 0,
          ),
          powerPerSoldier: 35.0,
          resourceCosts: TrainingResourceCosts(
            wheat: 1400000,
            wood: 1400000,
            iron: 450000,
            silver: 220000,
            crystal: 35000,
            meteor: 70000,
            antidote: 18000,
          ),
          discountPct: 10.0,
        ),
      ],
      trackedKeys: trackedKeys,
    );

    await _seedPlayerData(
      prefs: prefs,
      userId: 'usr_test_player3_999',
      playerUid: 'PL-999-03',
      playerName: 'حارس القلعة (اللاعب 3)',
      castleLevel: 30,
      gloryLevel: 1,
      princeLevel: 40,
      combatPower: 6500000.0,
      infantryByTier: {'super11': 15000, 'tier10': 35000},
      archersByTier: {'super11': 15000, 'tier10': 35000},
      cavalryByTier: {'super11': 15000, 'tier10': 35000},
      chariotsByTier: {'super11': 15000, 'tier10': 35000},
      wheatDirect: 30000000.0,
      wheatBag: 50000000.0,
      woodDirect: 25000000.0,
      woodBag: 45000000.0,
      ironDirect: 5000000.0,
      ironBag: 10000000.0,
      silverDirect: 3000000.0,
      silverBag: 5000000.0,
      meteorDirect: 1000000.0,
      meteorBag: 1500000.0,
      crystalDirect: 400000.0,
      crystalBag: 600000.0,
      antidoteDirect: 200000.0,
      antidoteBag: 300000.0,
      m1: 120,
      m5: 60,
      m15: 40,
      m30: 25,
      h1: 25,
      h2: 15,
      h8: 5,
      h12: 3,
      h24: 2,
      boxes2h: 10,
      gloryCoins: 500.0,
      trainingRates: [
        const SavedTrainingRate(
          id: 'rate_pl3_archers',
          name: 'تدريب اقتصادي للرماة (1.2x)',
          troopType: 'archers',
          armyTier: 'super11',
          referenceSoldiers: 2000,
          cycleTime: TrainingCycleTime(
            days: 0,
            hours: 2,
            minutes: 10,
            seconds: 0,
          ),
          powerPerSoldier: 28.0,
          resourceCosts: TrainingResourceCosts(
            wheat: 700000,
            wood: 700000,
            iron: 200000,
            silver: 100000,
            crystal: 15000,
            meteor: 30000,
            antidote: 8000,
          ),
        ),
      ],
      trackedKeys: trackedKeys,
    );

    // 4. تجهيز سجلات جيش المملكة للمنسق
    final armyRecords = [
      CoordinatorArmyRecord(
        id: 'rec_pl1_999',
        kingdomNumber: testKingdomNumber,
        playerUid: 'PL-999-01',
        castleName: 'قلعة قائد الحشود (اللاعب 1)',
        troops: const CastleTroopInventory(
          infantryByTier: {
            'gilded': 40000,
            'armored': 50000,
            'super12': 75000,
            'super11': 60000,
            'tier10': 125000,
          },
          archersByTier: {
            'gilded': 40000,
            'armored': 50000,
            'super12': 75000,
            'super11': 65000,
            'tier10': 120000,
          },
          cavalryByTier: {
            'gilded': 40000,
            'armored': 50000,
            'super12': 75000,
            'super11': 65000,
            'tier10': 120000,
          },
          chariotsByTier: {
            'gilded': 30000,
            'armored': 50000,
            'super12': 75000,
            'super11': 60000,
            'tier10': 135000,
          },
        ),
        combatPower: 45000000.0,
        recordedAt: DateTime.now().toUtc(),
      ),
      CoordinatorArmyRecord(
        id: 'rec_pl2_999',
        kingdomNumber: testKingdomNumber,
        playerUid: 'PL-999-02',
        castleName: 'قلعة فارس الدعم (اللاعب 2)',
        troops: const CastleTroopInventory(
          infantryByTier: {
            'armored': 25000,
            'super12': 35000,
            'super11': 35000,
            'tier10': 55000,
          },
          archersByTier: {
            'armored': 25000,
            'super12': 35000,
            'super11': 35000,
            'tier10': 55000,
          },
          cavalryByTier: {
            'armored': 25000,
            'super12': 35000,
            'super11': 35000,
            'tier10': 55000,
          },
          chariotsByTier: {
            'armored': 25000,
            'super12': 35000,
            'super11': 35000,
            'tier10': 55000,
          },
        ),
        combatPower: 20000000.0,
        recordedAt: DateTime.now().toUtc(),
      ),
      CoordinatorArmyRecord(
        id: 'rec_pl3_999',
        kingdomNumber: testKingdomNumber,
        playerUid: 'PL-999-03',
        castleName: 'قلعة حارس القلعة (اللاعب 3)',
        troops: const CastleTroopInventory(
          infantryByTier: {'super11': 15000, 'tier10': 35000},
          archersByTier: {'super11': 15000, 'tier10': 35000},
          cavalryByTier: {'super11': 15000, 'tier10': 35000},
          chariotsByTier: {'super11': 15000, 'tier10': 35000},
        ),
        combatPower: 6500000.0,
        recordedAt: DateTime.now().toUtc(),
      ),
    ];

    final armyRecordsRaw = armyRecords
        .map((r) => jsonEncode(r.toMap()))
        .toList();
    for (final uid in [
      'usr_test_ko_999',
      'usr_test_coord_999',
      'usr_test_assistant_999',
      'usr_test_player1_999',
      'usr_test_player2_999',
      'usr_test_player3_999',
    ]) {
      final key = _scopeResolver.buildKingdomKey(
        'coordinator_army_records_v1',
        kingdomNumber: testKingdomNumber,
        overrideUserId: uid,
      );
      await prefs.setStringList(key, armyRecordsRaw);
      trackedKeys.add(key);
    }

    // 5. تجهيز الحروب الثلاثة في المملكة 999
    await _seedWarsData(prefs: prefs, trackedKeys: trackedKeys);

    // 6. حفظ السجل التعريفي المركزي لبيئة الاختبار
    final registryData = {
      'batch_id': batchId,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'kingdom_number': testKingdomNumber,
      'kingdom_name': testKingdomName,
      'user_ids': testAccountsDefinitions
          .map((a) => a['id'] as String)
          .toList(),
      'war_ids': [
        'war_test_999_ongoing',
        'war_test_999_completed',
        'war_test_999_defense',
      ],
      'storage_keys': trackedKeys.toList(),
    };

    await prefs.setString(_registryKey, jsonEncode(registryData));
  }

  Future<void> _seedPlayerData({
    required SharedPreferences prefs,
    required String userId,
    required String playerUid,
    required String playerName,
    required int castleLevel,
    required int gloryLevel,
    required int princeLevel,
    required double combatPower,
    required Map<String, int> infantryByTier,
    required Map<String, int> archersByTier,
    required Map<String, int> cavalryByTier,
    required Map<String, int> chariotsByTier,
    required double wheatDirect,
    required double wheatBag,
    required double woodDirect,
    required double woodBag,
    required double ironDirect,
    required double ironBag,
    required double silverDirect,
    required double silverBag,
    required double meteorDirect,
    required double meteorBag,
    required double crystalDirect,
    required double crystalBag,
    required double antidoteDirect,
    required double antidoteBag,
    required int m1,
    required int m5,
    required int m15,
    required int m30,
    required int h1,
    required int h2,
    required int h8,
    required int h12,
    required int h24,
    required int boxes2h,
    required double gloryCoins,
    required List<SavedTrainingRate> trainingRates,
    required Set<String> trackedKeys,
  }) async {
    final troops = CastleTroopInventory(
      infantryByTier: infantryByTier,
      archersByTier: archersByTier,
      cavalryByTier: cavalryByTier,
      chariotsByTier: chariotsByTier,
    );

    final resources = CastleResourceInventory(
      wheat: ResourceBalance(direct: wheatDirect, bag: wheatBag),
      wood: ResourceBalance(direct: woodDirect, bag: woodBag),
      iron: ResourceBalance(direct: ironDirect, bag: ironBag),
      silver: ResourceBalance(direct: silverDirect, bag: silverBag),
      crystal: ResourceBalance(direct: crystalDirect, bag: crystalBag),
      meteor: ResourceBalance(direct: meteorDirect, bag: meteorBag),
      antidote: ResourceBalance(direct: antidoteDirect, bag: antidoteBag),
    );

    final speedups = CastleSpeedupInventory(
      m1: m1,
      m5: m5,
      m15: m15,
      m30: m30,
      h1: h1,
      h2: h2,
      h8: h8,
      h12: h12,
      h24: h24,
      boxes2h: boxes2h,
    );

    final profile = PlayerProfile(
      id: 'prof_$userId',
      playerUid: playerUid,
      playerName: playerName,
      castleName: 'قلعة $playerName',
      kingdomNumber: testKingdomNumber,
      kingdomName: testKingdomName,
      coordinatorName: 'منسق حرب مملكة 999',
      allianceTag: '[VIP999]',
      castleLevel: castleLevel,
      princeLevel: princeLevel,
      gloryLevel: gloryLevel,
      combatPower: combatPower,
      oldTitanLevel: 350,
      newTitanLevel: 450,
      glandLevel: 45,
      starLevel: 8,
      eagleLevel: 30,
      eagleRank: 5,
      updatedAt: DateTime.now().toUtc(),
      troops: troops,
      resources: resources,
      speedups: speedups,
    );

    final profKey = _scopeResolver.buildKingdomKey(
      'player_profile_v1',
      kingdomNumber: testKingdomNumber,
      overrideUserId: userId,
    );
    await prefs.setString(profKey, jsonEncode(profile.toMap()));
    trackedKeys.add(profKey);

    // معدلات تدريب اللاعب
    if (trainingRates.isNotEmpty) {
      final rateRepo = TrainingRatesRepository(scopedUserId: userId);
      for (final r in trainingRates) {
        await rateRepo.saveRate(r);
      }
      final rateKey = 'intiqam_usr_${userId}_saved_training_rates_v1';
      trackedKeys.add(rateKey);
      final lastRateKey = 'intiqam_usr_${userId}_last_selected_rate_id_v1';
      trackedKeys.add(lastRateKey);
    }
  }

  Future<void> _seedWarsData({
    required SharedPreferences prefs,
    required Set<String> trackedKeys,
  }) async {
    final now = DateTime.now().toUtc();

    // ------------------------------------------------------------------------
    // الحرب 1: جارية قيد الانتظار للتسوية يدويًا
    // ------------------------------------------------------------------------
    const war1Id = 'war_test_999_ongoing';
    final war1 = WarEntity(
      id: war1Id,
      title: 'معركة القصر الكبرى #999 (جارية)',
      warType: WarType.speedupsAndResources,
      status: WarStatus.active,
      opponentKingdomNumber: 555,
      startTime: now.subtract(const Duration(hours: 1)),
      endTime: now.add(const Duration(hours: 3)),
      entryMode: EntryMode.duringInterval,
      coordinatorId: 'usr_test_coord_999',
      durationHours: 4,
      updateCount: 4,
      graceMinutes: 10,
      coordinatorInstructions:
          'معركة نشطة لتجربة دورة الاستهلاك والاعتماد الميداني.',
      isSettled: false,
    );

    final participants1 = [
      const WarParticipant(
        id: 'part_w1_pl1',
        warId: war1Id,
        playerId: 'usr_test_player1_999',
        playerName: 'قائد الحشود (اللاعب 1)',
        baselineArmy: 1400000,
        participationBudgetPct: 100.0,
        lockedBaselineSpeedups: 200.0,
        lockedBaselineResources: 50.0,
      ),
      const WarParticipant(
        id: 'part_w1_pl2',
        warId: war1Id,
        playerId: 'usr_test_player2_999',
        playerName: 'فارس الدعم (اللاعب 2)',
        baselineArmy: 600000,
        participationBudgetPct: 80.0,
        lockedBaselineSpeedups: 100.0,
        lockedBaselineResources: 20.0,
      ),
      const WarParticipant(
        id: 'part_w1_pl3',
        warId: war1Id,
        playerId: 'usr_test_player3_999',
        playerName: 'حارس القلعة (اللاعب 3)',
        baselineArmy: 200000,
        participationBudgetPct: 50.0,
        lockedBaselineSpeedups: 40.0,
        lockedBaselineResources: 5.0,
      ),
    ];

    final intervals1 = [
      WarInterval(
        id: 'int_w1_1',
        warId: war1Id,
        intervalNumber: 1,
        openTime: now.subtract(const Duration(hours: 1)),
        closeTime: now.subtract(const Duration(minutes: 15)),
        graceCloseTime: now.subtract(const Duration(minutes: 5)),
      ),
      WarInterval(
        id: 'int_w1_2',
        warId: war1Id,
        intervalNumber: 2,
        openTime: now.subtract(const Duration(minutes: 15)),
        closeTime: now.add(const Duration(minutes: 45)),
        graceCloseTime: now.add(const Duration(minutes: 55)),
      ),
    ];

    final entries1 = [
      WarEntry(
        id: 'ent_w1_p1_1',
        warId: war1Id,
        intervalId: 'int_w1_1',
        playerId: 'usr_test_player1_999',
        intervalNumber: 1,
        recordedAt: now.subtract(const Duration(minutes: 40)),
        armyLost: 15000,
        armyHealed: 12000,
        speedupsUsed: 35.0,
        resourcesUsed: 4.5,
      ),
      WarEntry(
        id: 'ent_w1_p2_1',
        warId: war1Id,
        intervalId: 'int_w1_1',
        playerId: 'usr_test_player2_999',
        intervalNumber: 1,
        recordedAt: now.subtract(const Duration(minutes: 35)),
        armyLost: 8000,
        armyHealed: 6000,
        speedupsUsed: 18.0,
        resourcesUsed: 2.0,
      ),
    ];

    final snapshots1 = [
      WarSnapshot(
        id: 'snap_w1_pl1',
        warId: war1Id,
        playerId: 'usr_test_player1_999',
        baselineArmy: 1400000,
        armyLost: 15000,
        armyHealed: 12000,
        armyAdded: 0,
        recordedAt: now.subtract(const Duration(minutes: 30)),
        isVerified: false,
      ),
      WarSnapshot(
        id: 'snap_w1_pl2',
        warId: war1Id,
        playerId: 'usr_test_player2_999',
        baselineArmy: 600000,
        armyLost: 8000,
        armyHealed: 6000,
        armyAdded: 0,
        recordedAt: now.subtract(const Duration(minutes: 30)),
        isVerified: false,
      ),
    ];

    // ------------------------------------------------------------------------
    // الحرب 2: مكتملة ومسواة رسمياً
    // ------------------------------------------------------------------------
    const war2Id = 'war_test_999_completed';
    final war2 = WarEntity(
      id: war2Id,
      title: 'معركة الفتح والتسوية #999 (مكتملة ومسواة)',
      warType: WarType.speedupsOnly,
      status: WarStatus.finished,
      opponentKingdomNumber: 333,
      startTime: now.subtract(const Duration(days: 2, hours: 4)),
      endTime: now.subtract(const Duration(days: 2)),
      entryMode: EntryMode.afterInterval,
      coordinatorId: 'usr_test_coord_999',
      durationHours: 4,
      updateCount: 4,
      isSettled: true,
      settlementId: 'settle_$war2Id',
      settledAt: now.subtract(const Duration(days: 2)),
      settledBy: 'test.coordinator@kingdom999.test',
    );

    final participants2 = [
      const WarParticipant(
        id: 'part_w2_pl1',
        warId: war2Id,
        playerId: 'usr_test_player1_999',
        playerName: 'قائد الحشود (اللاعب 1)',
        baselineArmy: 1400000,
        participationBudgetPct: 100.0,
        lockedBaselineSpeedups: 200.0,
      ),
      const WarParticipant(
        id: 'part_w2_pl2',
        warId: war2Id,
        playerId: 'usr_test_player2_999',
        playerName: 'فارس الدعم (اللاعب 2)',
        baselineArmy: 600000,
        participationBudgetPct: 80.0,
        lockedBaselineSpeedups: 100.0,
      ),
    ];

    final snapshots2 = [
      WarSnapshot(
        id: 'snap_w2_pl1',
        warId: war2Id,
        playerId: 'usr_test_player1_999',
        baselineArmy: 1400000,
        armyLost: 45000,
        armyHealed: 40000,
        armyAdded: 10000,
        recordedAt: now.subtract(const Duration(days: 2)),
        isVerified: true,
      ),
      WarSnapshot(
        id: 'snap_w2_pl2',
        warId: war2Id,
        playerId: 'usr_test_player2_999',
        baselineArmy: 600000,
        armyLost: 25000,
        armyHealed: 20000,
        armyAdded: 5000,
        recordedAt: now.subtract(const Duration(days: 2)),
        isVerified: true,
      ),
    ];

    final settlementRecord2 = WarSettlementRecord(
      id: 'settle_$war2Id',
      warId: war2Id,
      kingdomNumber: testKingdomNumber,
      settledBy: 'test.coordinator@kingdom999.test',
      settledAt: now.subtract(const Duration(days: 2)),
      totalSpeedupHours: 85.0,
      totalResourcesMillions: 0.0,
      participantDetails: [
        const ParticipantSettlementDetail(
          playerId: 'usr_test_player1_999',
          playerName: 'قائد الحشود (اللاعب 1)',
          speedupHoursConsumed: 55.0,
          resourcesConsumedMillions: 0.0,
          preSpeedupHours: 555.0,
          postSpeedupHours: 500.0,
          preResourcesDirect: 125.0,
          postResourcesDirect: 125.0,
        ),
        const ParticipantSettlementDetail(
          playerId: 'usr_test_player2_999',
          playerName: 'فارس الدعم (اللاعب 2)',
          speedupHoursConsumed: 30.0,
          resourcesConsumedMillions: 0.0,
          preSpeedupHours: 230.0,
          postSpeedupHours: 200.0,
          preResourcesDirect: 50.0,
          postResourcesDirect: 50.0,
        ),
      ],
      notes: 'تمت مراجعة واعتماد معركة الفتح بنجاح وخصم التسريعات لمرة واحدة.',
    );

    // ------------------------------------------------------------------------
    // الحرب 3: مؤرشفة بأرشيف النتائج
    // ------------------------------------------------------------------------
    const war3Id = 'war_test_999_defense';
    final war3 = WarEntity(
      id: war3Id,
      title: 'معركة الدفاع الحصين #999 (أرشيف)',
      warType: WarType.armyLossOnly,
      status: WarStatus.archived,
      opponentKingdomNumber: 777,
      startTime: now.subtract(const Duration(days: 7)),
      endTime: now.subtract(const Duration(days: 6, hours: 20)),
      coordinatorId: 'usr_test_coord_999',
      durationHours: 4,
      updateCount: 4,
      isSettled: true,
      settlementId: 'settle_$war3Id',
      settledAt: now.subtract(const Duration(days: 6, hours: 20)),
      settledBy: 'test.coordinator@kingdom999.test',
    );

    final participants3 = [
      const WarParticipant(
        id: 'part_w3_pl2',
        warId: war3Id,
        playerId: 'usr_test_player2_999',
        playerName: 'فارس الدعم (اللاعب 2)',
        baselineArmy: 600000,
        participationBudgetPct: 100.0,
      ),
      const WarParticipant(
        id: 'part_w3_pl3',
        warId: war3Id,
        playerId: 'usr_test_player3_999',
        playerName: 'حارس القلعة (اللاعب 3)',
        baselineArmy: 200000,
        participationBudgetPct: 100.0,
      ),
    ];

    final snapshots3 = [
      WarSnapshot(
        id: 'snap_w3_pl2',
        warId: war3Id,
        playerId: 'usr_test_player2_999',
        baselineArmy: 600000,
        armyLost: 30000,
        armyHealed: 0,
        armyAdded: 0,
        recordedAt: now.subtract(const Duration(days: 6, hours: 20)),
        isVerified: true,
      ),
      WarSnapshot(
        id: 'snap_w3_pl3',
        warId: war3Id,
        playerId: 'usr_test_player3_999',
        baselineArmy: 200000,
        armyLost: 12000,
        armyHealed: 0,
        armyAdded: 0,
        recordedAt: now.subtract(const Duration(days: 6, hours: 20)),
        isVerified: true,
      ),
    ];

    // حفظ الحروب وقوائمها لكل أعضاء المملكة 999
    final allWars = [war1, war2, war3];
    final allWarsRaw = allWars.map((w) => jsonEncode(w.toMap())).toList();

    final allMemberUids = [
      'usr_test_ko_999',
      'usr_test_coord_999',
      'usr_test_assistant_999',
      'usr_test_player1_999',
      'usr_test_player2_999',
      'usr_test_player3_999',
    ];

    for (final uid in allMemberUids) {
      final warsKey = _scopeResolver.buildKingdomKey(
        'wars_list_v1',
        kingdomNumber: testKingdomNumber,
        overrideUserId: uid,
      );
      await prefs.setStringList(warsKey, allWarsRaw);
      trackedKeys.add(warsKey);

      // الحرب 1
      final p1Key = _scopeResolver.buildKey('war_participants_$war1Id', uid);
      await prefs.setStringList(
        p1Key,
        participants1.map((p) => jsonEncode(p.toMap())).toList(),
      );
      trackedKeys.add(p1Key);

      final int1Key = _scopeResolver.buildKey('war_intervals_$war1Id', uid);
      await prefs.setStringList(
        int1Key,
        intervals1.map((i) => jsonEncode(i.toMap())).toList(),
      );
      trackedKeys.add(int1Key);

      final ent1Key = _scopeResolver.buildKey('war_entries_$war1Id', uid);
      await prefs.setStringList(
        ent1Key,
        entries1.map((e) => jsonEncode(e.toMap())).toList(),
      );
      trackedKeys.add(ent1Key);

      final snap1Key = _scopeResolver.buildKey('war_snapshots_$war1Id', uid);
      await prefs.setStringList(
        snap1Key,
        snapshots1.map((s) => jsonEncode(s.toMap())).toList(),
      );
      trackedKeys.add(snap1Key);

      // الحرب 2
      final p2Key = _scopeResolver.buildKey('war_participants_$war2Id', uid);
      await prefs.setStringList(
        p2Key,
        participants2.map((p) => jsonEncode(p.toMap())).toList(),
      );
      trackedKeys.add(p2Key);

      final snap2Key = _scopeResolver.buildKey('war_snapshots_$war2Id', uid);
      await prefs.setStringList(
        snap2Key,
        snapshots2.map((s) => jsonEncode(s.toMap())).toList(),
      );
      trackedKeys.add(snap2Key);

      final settle2Key = _scopeResolver.buildKingdomKey(
        'war_settlement_$war2Id',
        kingdomNumber: testKingdomNumber,
        overrideUserId: uid,
      );
      await prefs.setString(settle2Key, jsonEncode(settlementRecord2.toMap()));
      trackedKeys.add(settle2Key);

      // الحرب 3
      final p3Key = _scopeResolver.buildKey('war_participants_$war3Id', uid);
      await prefs.setStringList(
        p3Key,
        participants3.map((p) => jsonEncode(p.toMap())).toList(),
      );
      trackedKeys.add(p3Key);

      final snap3Key = _scopeResolver.buildKey('war_snapshots_$war3Id', uid);
      await prefs.setStringList(
        snap3Key,
        snapshots3.map((s) => jsonEncode(s.toMap())).toList(),
      );
      trackedKeys.add(snap3Key);
    }
  }

  // --------------------------------------------------------------------------
  // المعاينة الدقيقة قبل التنظيف (Dry Run)
  // --------------------------------------------------------------------------

  Future<CleanupDryRunSummary> previewCleanup() async {
    final prefs = await SharedPreferences.getInstance();
    final rawRegistry = prefs.getString(_registryKey);

    if (rawRegistry == null) {
      return const CleanupDryRunSummary(
        batchId: batchId,
        isSeeded: false,
        accountsCount: 0,
        accountsList: [],
        kingdomNumber: testKingdomNumber,
        kingdomName: testKingdomName,
        warsCount: 0,
        warsList: [],
        storageKeysCount: 0,
        storageKeys: [],
        canSafelyDelete: false,
        message: 'بيئة الاختبار غير مسجلة حالياً أو تم تنظيفها مسبقاً.',
      );
    }

    try {
      final map = jsonDecode(rawRegistry) as Map<String, dynamic>;
      final userIds = List<String>.from(map['user_ids'] as List? ?? []);
      final warIds = List<String>.from(map['war_ids'] as List? ?? []);
      final registeredKeys = List<String>.from(
        map['storage_keys'] as List? ?? [],
      );

      // مطابقة المفاتيح الموجودة فعلياً في SharedPreferences
      final existingKeys = <String>[];
      for (final k in registeredKeys) {
        if (prefs.containsKey(k)) {
          existingKeys.add(k);
        }
      }

      final accountsList = testAccountsDefinitions
          .where((a) => userIds.contains(a['id']))
          .map(
            (a) =>
                '${a['name']} (${a['email']}) - [${(a['role'] as AppRole).titleArabic}]',
          )
          .toList();

      final warsList = [
        'معركة القصر الكبرى #999 (جارية - war_test_999_ongoing)',
        'معركة الفتح والتسوية #999 (مكتملة ومسواة - war_test_999_completed)',
        'معركة الدفاع الحصين #999 (أرشيف - war_test_999_defense)',
      ];

      return CleanupDryRunSummary(
        batchId: batchId,
        isSeeded: true,
        accountsCount: userIds.length,
        accountsList: accountsList,
        kingdomNumber: testKingdomNumber,
        kingdomName: testKingdomName,
        warsCount: warIds.length,
        warsList: warsList,
        storageKeysCount: existingKeys.length,
        storageKeys: existingKeys,
        canSafelyDelete: true,
        message:
            'تم تحديد ${existingKeys.length} مفتاح تخزين دائم و ${userIds.length} حسابات تجريبية تابعة لمجموعة $batchId حصراً. لا توجد أي بيانات حقيقية معرضة للحذف.',
      );
    } catch (e) {
      return CleanupDryRunSummary(
        batchId: batchId,
        isSeeded: false,
        accountsCount: 0,
        accountsList: [],
        kingdomNumber: testKingdomNumber,
        kingdomName: testKingdomName,
        warsCount: 0,
        warsList: [],
        storageKeysCount: 0,
        storageKeys: [],
        canSafelyDelete: false,
        message: 'تعذر قراءة السجل المركزي لبيئة الاختبار: $e',
      );
    }
  }

  // --------------------------------------------------------------------------
  // تنفيذ التنظيف الآمن المحدد بالمعرفات (Cleanup Execution)
  // --------------------------------------------------------------------------

  Future<CleanupExecutionResult> cleanupTestEnvironment({
    required bool confirm,
  }) async {
    if (!confirm) {
      throw Exception(
        'تم رفض العملية: يجب تقديم تأكيد صريح (confirm: true) لتنفيذ الحذف.',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final rawRegistry = prefs.getString(_registryKey);
    if (rawRegistry == null) {
      return const CleanupExecutionResult(
        success: false,
        deletedKeysCount: 0,
        deletedAccountsCount: 0,
        message: 'لا توجد بيئة اختبار مسجلة لحذفها.',
      );
    }

    final map = jsonDecode(rawRegistry) as Map<String, dynamic>;
    final userIds = List<String>.from(map['user_ids'] as List? ?? []);
    final registeredKeys = List<String>.from(
      map['storage_keys'] as List? ?? [],
    );

    int deletedKeys = 0;
    for (final key in registeredKeys) {
      // حراسة أمان إضافية: التأكد أن المفتاح يخص إما نطاق معرفات الاختبار أو المملكة 999
      final isSafelyScoped =
          userIds.any((uid) => key.contains(uid)) ||
          key.contains('k$testKingdomNumber');
      if (isSafelyScoped && prefs.containsKey(key)) {
        await prefs.remove(key);
        deletedKeys++;
      }
    }

    // إزالة الحسابات من AccountManagerService
    int deletedAccounts = 0;
    for (final uid in userIds) {
      await _accountManager.removeAccount(uid);
      deletedAccounts++;
    }

    // إذا كانت الجلسة الحالية أو المملكة النشطة تتبع بيئة الاختبار، يتم تفريغها
    if (userIds.contains(_authService.currentSession.userId)) {
      await _authService.signOut();
    }
    if (_kingdomService.activeKingdomNumber == testKingdomNumber) {
      _kingdomService.clear();
    }

    // حذف السجل التعريفي نفسه
    await prefs.remove(_registryKey);

    return CleanupExecutionResult(
      success: true,
      deletedKeysCount: deletedKeys,
      deletedAccountsCount: deletedAccounts,
      message:
          'تم تنظيف بيئة الاختبار بنجاح: تم حذف $deletedKeys مفتاح تخزين و $deletedAccounts حسابات اختبار دون المساس بأي بيانات حقيقية.',
    );
  }
}
