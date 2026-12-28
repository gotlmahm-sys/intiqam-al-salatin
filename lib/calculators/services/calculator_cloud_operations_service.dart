import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/models/resource_boxes_and_speedups.dart';
import '../../profile/services/player_profile_repository.dart';
import '../speedup_converter_engine.dart';
import '../training_calculator_engine.dart';

class AtomicMultiRateItem {
  final String rateId;
  final DateTime rateVersionUtc;
  final String troopKind;
  final String troopSubtype;
  final int unitsCount;
  final Map<String, int> requiredResources;
  final double requiredSpeedupMinutes;
  final int requiredCoins;

  const AtomicMultiRateItem({
    required this.rateId,
    required this.rateVersionUtc,
    required this.troopKind,
    required this.troopSubtype,
    required this.unitsCount,
    this.requiredResources = const {},
    this.requiredSpeedupMinutes = 0,
    this.requiredCoins = 0,
  });

  Map<String, dynamic> toRpcMap() => {
        'rate_id': rateId,
        'rate_version': rateVersionUtc.toUtc().toIso8601String(),
        'troop_kind': troopKind,
        'troop_subtype': troopSubtype,
        'units': unitsCount,
      };
}

class CloudPlayerRateRecord {
  final String troopKind;
  final String troopSubtype;
  final double trainingTimeSec;
  final double trainingWheat;
  final double trainingWood;
  final double trainingIron;
  final double trainingSilver;
  final double healingTimeSec;
  final double healingWheat;
  final double healingWood;
  final double healingIron;
  final double healingSilver;
  final double powerPerUnit;

  const CloudPlayerRateRecord({
    required this.troopKind,
    required this.troopSubtype,
    required this.trainingTimeSec,
    required this.trainingWheat,
    required this.trainingWood,
    required this.trainingIron,
    required this.trainingSilver,
    required this.healingTimeSec,
    required this.healingWheat,
    required this.healingWood,
    required this.healingIron,
    required this.healingSilver,
    required this.powerPerUnit,
  });

  factory CloudPlayerRateRecord.fromMap(Map<String, dynamic> map) {
    return CloudPlayerRateRecord(
      troopKind: map['troop_kind']?.toString() ?? 'infantry',
      troopSubtype: map['troop_subtype']?.toString() ?? 'gilded',
      trainingTimeSec: (map['training_time_sec'] as num?)?.toDouble() ?? 0,
      trainingWheat: (map['training_wheat'] as num?)?.toDouble() ?? 0,
      trainingWood: (map['training_wood'] as num?)?.toDouble() ?? 0,
      trainingIron: (map['training_iron'] as num?)?.toDouble() ?? 0,
      trainingSilver: (map['training_silver'] as num?)?.toDouble() ?? 0,
      healingTimeSec: (map['healing_time_sec'] as num?)?.toDouble() ?? 0,
      healingWheat: (map['healing_wheat'] as num?)?.toDouble() ?? 0,
      healingWood: (map['healing_wood'] as num?)?.toDouble() ?? 0,
      healingIron: (map['healing_iron'] as num?)?.toDouble() ?? 0,
      healingSilver: (map['healing_silver'] as num?)?.toDouble() ?? 0,
      powerPerUnit: (map['power_per_unit'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CloudRatesLoadResult {
  final List<CloudPlayerRateRecord> rates;
  final bool fromCloud;
  final String? errorMessage;

  const CloudRatesLoadResult({
    required this.rates,
    required this.fromCloud,
    this.errorMessage,
  });
}

class SpeedupQueueTarget {
  final String label;
  final int requiredMinutes;

  const SpeedupQueueTarget({
    required this.label,
    required this.requiredMinutes,
  });
}

class SpeedupQueueAllocation {
  final String label;
  final int requiredMinutes;
  final int allocatedMinutes;
  final int remainingMinutes;
  final Map<String, int> allocatedPieces;

  const SpeedupQueueAllocation({
    required this.label,
    required this.requiredMinutes,
    required this.allocatedMinutes,
    required this.remainingMinutes,
    required this.allocatedPieces,
  });
}

class ResourceBoxSuggestion {
  final String resourceKey;
  final String label;
  final int deficitAmount;
  final int factor; // 1 (wheat/wood), 6 (iron), 24 (silver)
  final int suggestedSafeBoxes;
  final int suggestedUnsafeBoxes;
  final int totalAvailableBoxes;
  final int remainingUncovered;

  const ResourceBoxSuggestion({
    required this.resourceKey,
    required this.label,
    required this.deficitAmount,
    required this.factor,
    required this.suggestedSafeBoxes,
    required this.suggestedUnsafeBoxes,
    required this.totalAvailableBoxes,
    required this.remainingUncovered,
  });
}

class AtomicExecutionResult {
  final bool success;
  final bool idempotencyHit;
  final String message;
  final String? executionId;

  const AtomicExecutionResult({
    required this.success,
    this.idempotencyHit = false,
    required this.message,
    this.executionId,
  });
}

/// خدمة الربط السحابي وتوزيع التسريعات واقتراح الصناديق والخصم الذري لحاسبتي التدريب والعلاج
class CalculatorCloudOperationsService {
  static final CalculatorCloudOperationsService instance =
      CalculatorCloudOperationsService._();
  CalculatorCloudOperationsService._();

  static const _idemStorageBaseKey = 'calc_committed_idempotency_v1';
  final Map<String, String> _localCommittedIdempotency = {};

  @visibleForTesting
  Future<void> Function(String key, String value)? persistOverride;

  void clearForTesting() {
    _localCommittedIdempotency.clear();
    persistOverride = null;
  }

  static final Random _rng = Random.secure();

  /// توليد معرف UUID v4 صالح لعقد confirm_calculation_v2
  static String generateUuidV4() {
    final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final h = bytes.map(hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20, 32)}';
  }

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  static bool isValidUuid(String? value) =>
      value != null && _uuidRegex.hasMatch(value.trim());

  /// 1. قراءة معدلات اللاعب الحالي من جدول player_rates في Supabase (مع احترام RLS)
  Future<CloudRatesLoadResult> loadCloudPlayerRates({
    required String userId,
    String? kingdomId,
  }) async {
    if (!SupabaseConfig.isConfigured || SupabaseService.client == null) {
      return const CloudRatesLoadResult(
        rates: [],
        fromCloud: false,
        errorMessage: 'السحابة غير متصلة: لا تتوفر معدلات سحابية محفوظة.',
      );
    }
    if (userId.isEmpty) {
      return const CloudRatesLoadResult(
        rates: [],
        fromCloud: false,
        errorMessage: 'يرجى تسجيل الدخول لقراءة معدلاتك من السحابة.',
      );
    }
    try {
      var query = SupabaseService.client!
          .from('player_rates')
          .select()
          .eq('user_id', userId);
      if (kingdomId != null && kingdomId.isNotEmpty) {
        query = query.eq('kingdom_id', kingdomId);
      }
      final rows = await query;
      final parsed = (rows as List)
          .whereType<Map<String, dynamic>>()
          .map(CloudPlayerRateRecord.fromMap)
          .toList();
      return CloudRatesLoadResult(rates: parsed, fromCloud: true);
    } catch (e) {
      debugPrint('⚠️ [CloudRates] $e');
      return CloudRatesLoadResult(
        rates: const [],
        fromCloud: false,
        errorMessage: 'تعذر تحميل معدلات اللاعب من السحابة.',
      );
    }
  }

  /// 2. توزيع التسريعات المتاحة على أكثر من صف (تدريب أو علاج) باستخدام SpeedupConverterEngine دون تكرار
  List<SpeedupQueueAllocation> distributeSpeedupsAcrossQueues({
    required Map<String, int> availableSpeedupPieces,
    required List<SpeedupQueueTarget> targets,
  }) {
    final pool = Map<String, int>.from(availableSpeedupPieces);
    final results = <SpeedupQueueAllocation>[];

    for (final target in targets) {
      if (target.requiredMinutes <= 0) {
        results.add(
          SpeedupQueueAllocation(
            label: target.label,
            requiredMinutes: 0,
            allocatedMinutes: 0,
            remainingMinutes: 0,
            allocatedPieces: const {},
          ),
        );
        continue;
      }

      final alloc = SpeedupConverterEngine.allocateOptimalSpeedups(
        targetMinutes: target.requiredMinutes,
        availablePieces: pool,
      );

      // خصم القطع المستخدمة من المجمع المشترك حتى لا تُحتسب مرتين
      for (final used in alloc.piecesUsed.entries) {
        final cur = pool[used.key] ?? 0;
        final next = cur - used.value;
        pool[used.key] = next < 0 ? 0 : next;
      }

      final rem = target.requiredMinutes - alloc.totalMinutesProvided;
      results.add(
        SpeedupQueueAllocation(
          label: target.label,
          requiredMinutes: target.requiredMinutes,
          allocatedMinutes: alloc.totalMinutesProvided,
          remainingMinutes: rem < 0 ? 0 : rem,
          allocatedPieces: alloc.piecesUsed,
        ),
      );
    }

    return results;
  }

  /// 3. اقتراح فك صناديق الحقيبة عند العجز (1/1/6/24) دون خصم أو تعديل المخزون
  List<ResourceBoxSuggestion> suggestBoxOpeningForDeficit({
    required Map<String, int> deficits,
    required DetailedResourceBoxes boxes,
  }) {
    const labels = {
      'wheat': 'القمح',
      'wood': 'الخشب',
      'iron': 'الحديد',
      'silver': 'الفضة',
    };
    const factors = {'wheat': 1, 'wood': 1, 'iron': 6, 'silver': 24};

    final suggestions = <ResourceBoxSuggestion>[];
    for (final entry in deficits.entries) {
      final deficit = entry.value;
      if (deficit <= 0) continue;
      final factor = factors[entry.key];
      if (factor == null) continue;

      final safeAvail = _sumResourceBoxesForKey(boxes.safeBoxes, entry.key);
      final unsafeAvail = _sumResourceBoxesForKey(boxes.unsafeBoxes, entry.key);
      final totalBoxes = safeAvail + unsafeAvail;
      final boxesNeeded = (deficit / factor).ceil();
      final usedUnsafe = boxesNeeded.clamp(0, unsafeAvail);
      final remAfterUnsafe = (boxesNeeded - usedUnsafe).clamp(0, 1 << 30);
      final usedSafe = remAfterUnsafe.clamp(0, safeAvail);
      final uncoveredUnits = (deficit - ((usedUnsafe + usedSafe) * factor))
          .clamp(0, 1 << 30);

      suggestions.add(
        ResourceBoxSuggestion(
          resourceKey: entry.key,
          label: labels[entry.key] ?? entry.key,
          deficitAmount: deficit,
          factor: factor,
          suggestedSafeBoxes: usedSafe,
          suggestedUnsafeBoxes: usedUnsafe,
          totalAvailableBoxes: totalBoxes,
          remainingUncovered: uncoveredUnits,
        ),
      );
    }
    return suggestions;
  }

  int _sumResourceBoxesForKey(
    Map<String, Map<int, int>> boxMap,
    String resourceKey,
  ) {
    final resTierMap = boxMap[resourceKey];
    if (resTierMap == null) return 0;
    var sum = 0;
    for (final e in resTierMap.entries) {
      // e.key قد يكون القيمة الاسمية للصندوق أو 1 لعدّ مباشر
      sum += e.value * (e.key > 0 ? e.key : 1);
    }
    return sum;
  }

  /// 4b. تنفيذ الاعتماد الذري متعدد المعدلات (confirm_calculation_v3)
  /// يجمع الموارد والتسريعات عبر جميع العناصر مرة واحدة دون خصم جزئي أو مزدوج.
  Future<AtomicExecutionResult> executeAtomicMultiRateCalculation({
    required String ownerUserId,
    String? kingdomId,
    required String idempotencyKey,
    required String operationType, // 'training' | 'healing'
    required List<AtomicMultiRateItem> items,
    int? inventoryRevision,
    List<String> resourceSources = const ['direct', 'bag'],
    List<String>? speedupPools,
    bool allowBoxes2h = false,
    String? extraHealingCategory,
    PlayerProfileRepository? localProfileRepo,
  }) async {
    if (idempotencyKey.trim().isEmpty) {
      return const AtomicExecutionResult(
        success: false,
        message: 'مفتاح عدم التكرار (idempotency_key) مطلوب.',
      );
    }
    if (operationType != 'training' && operationType != 'healing') {
      return const AtomicExecutionResult(
        success: false,
        message: 'نوع العملية غير معتمد.',
      );
    }
    if (items.isEmpty) {
      return const AtomicExecutionResult(
        success: false,
        message: 'يجب تحديد معدل واحد على الأقل للاعتماد.',
      );
    }
    for (final item in items) {
      if (item.unitsCount <= 0) {
        return const AtomicExecutionResult(
          success: false,
          message: 'عدد الوحدات في كل معدل يجب أن يكون أكبر من صفر.',
        );
      }
      if (operationType == 'training') {
        try {
          TrainingCalculatorEngine.assertTrainableTier(item.troopSubtype);
        } catch (e) {
          return AtomicExecutionResult(success: false, message: '$e');
        }
      }
    }

    final resolvedPools = speedupPools ?? [operationType, 'universal'];
    final allowedExtra = operationType == 'healing' &&
        extraHealingCategory != null &&
        extraHealingCategory.trim().isNotEmpty;
    for (final p in resolvedPools) {
      final okBase = p == 'universal' || p == operationType;
      final okBoxes = allowBoxes2h && p == 'boxes2h';
      final okExtra = allowedExtra && p == extraHealingCategory;
      if (!okBase && !okBoxes && !okExtra) {
        return AtomicExecutionResult(
          success: false,
          message: 'فئة التسريع ($p) غير مؤهلة أو غير مختارة صراحة لهذه العملية.',
        );
      }
    }

    // المسار السحابي (confirm_calculation_v3)
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      if (!isValidUuid(kingdomId) ||
          !isValidUuid(idempotencyKey) ||
          inventoryRevision == null ||
          items.any((e) => !isValidUuid(e.rateId))) {
        return const AtomicExecutionResult(
          success: false,
          message:
              'تعذر الاعتماد السحابي متعدد المعدلات: يلزم UUID صحيح للمملكة والعملية وكل معدل مع inventory_revision.',
        );
      }
      try {
        final res = await SupabaseService.client!.rpc(
          'confirm_calculation_v3',
          params: {
            'p_kingdom': kingdomId,
            'p_operation': idempotencyKey,
            'p_revision': inventoryRevision,
            'p_mode': operationType,
            'p_items': items.map((e) => e.toRpcMap()).toList(),
            'p_sources': resourceSources,
            'p_pools': resolvedPools,
            'p_allow_boxes2h': allowBoxes2h,
            'p_extra_healing_category': extraHealingCategory,
          },
        );
        if (res is Map) {
          final hit = res['idempotency_hit'] == true;
          return AtomicExecutionResult(
            success: true,
            idempotencyHit: hit,
            executionId: res['id']?.toString(),
            message: hit
                ? 'العملية نُفذت سابقاً بنفس المفتاح (تم منع الخصم المكرر).'
                : 'تم اعتماد العملية متعددة المعدلات ذرياً من السحابة.',
          );
        }
      } catch (e) {
        return AtomicExecutionResult(
          success: false,
          message: 'فشل الاعتماد السحابي متعدد المعدلات دون خصم: $e',
        );
      }
    }

    // المسار المحلي المجمع: تجميع كل الموارد والأوقات مرة واحدة ثم تمريرها للعقد الذري
    final aggregatedResources = <String, int>{};
    double totalMinutes = 0;
    int totalCoins = 0;
    for (final item in items) {
      for (final entry in item.requiredResources.entries) {
        aggregatedResources[entry.key] =
            (aggregatedResources[entry.key] ?? 0) + entry.value;
      }
      totalMinutes += item.requiredSpeedupMinutes;
      totalCoins += item.requiredCoins;
    }

    return executeAtomicTrainingOrHealing(
      ownerUserId: ownerUserId,
      kingdomId: kingdomId,
      idempotencyKey: idempotencyKey,
      operationType: operationType,
      unitsCount: items.fold<int>(0, (acc, e) => acc + e.unitsCount),
      requiredResources: aggregatedResources,
      requiredSpeedupMinutes: totalMinutes,
      requiredCoins: totalCoins,
      inventoryRevision: inventoryRevision,
      resourceSources: resourceSources,
      speedupPools: resolvedPools.where((p) => p == 'universal' || p == operationType).toList(),
      localProfileRepo: localProfileRepo,
    );
  }

  /// 4. تنفيذ الخصم الذري المعتمد عبر confirm_calculation_v2 مع Idempotency-Key
  Future<AtomicExecutionResult> executeAtomicTrainingOrHealing({
    required String ownerUserId,
    String? kingdomId,
    required String idempotencyKey,
    required String operationType, // 'training' | 'healing'
    String? armyTier,
    required int unitsCount,
    required Map<String, int> requiredResources,
    required double requiredSpeedupMinutes,
    int requiredCoins = 0,
    int? inventoryRevision,
    String? rateId,
    DateTime? rateVersionUtc,
    List<String> resourceSources = const ['direct', 'bag'],
    List<String>? speedupPools,
    PlayerProfileRepository? localProfileRepo,
  }) async {
    if (idempotencyKey.trim().isEmpty) {
      return const AtomicExecutionResult(
        success: false,
        message: 'مفتاح عدم التكرار (idempotency_key) مطلوب.',
      );
    }
    if (operationType != 'training' && operationType != 'healing') {
      return const AtomicExecutionResult(
        success: false,
        message: 'نوع العملية غير معتمد.',
      );
    }
    if (operationType == 'training' && armyTier != null) {
      try {
        TrainingCalculatorEngine.assertTrainableTier(armyTier);
      } catch (e) {
        return AtomicExecutionResult(success: false, message: '$e');
      }
    }
    if (unitsCount <= 0) {
      return const AtomicExecutionResult(
        success: false,
        message: 'عدد الوحدات يجب أن يكون أكبر من صفر.',
      );
    }
    final resolvedPools = speedupPools ?? [operationType, 'universal'];
    if (resolvedPools.any((p) => p != 'universal' && p != operationType)) {
      return const AtomicExecutionResult(
        success: false,
        message: 'فئة التسريع غير مؤهلة لهذه العملية.',
      );
    }

    // المسار السحابي الحقيقي (confirm_calculation_v2: مراجعة المخزون + إصدار المعدل + مصادر الخصم)
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      if (!isValidUuid(kingdomId) ||
          !isValidUuid(idempotencyKey) ||
          !isValidUuid(rateId) ||
          inventoryRevision == null ||
          rateVersionUtc == null) {
        return const AtomicExecutionResult(
          success: false,
          message:
              'تعذر الاعتماد السحابي: يلزم معدل محفوظ بصيغة UUID وإصدار ومراجعة مخزون صحيحة.',
        );
      }
      try {
        final res = await SupabaseService.client!.rpc(
          'confirm_calculation_v2',
          params: {
            'p_kingdom': kingdomId,
            'p_operation': idempotencyKey,
            'p_revision': inventoryRevision,
            'p_rate': rateId,
            'p_version': rateVersionUtc.toUtc().toIso8601String(),
            'p_kind': operationType,
            'p_units': unitsCount,
            'p_sources': resourceSources,
            'p_pools': resolvedPools,
          },
        );
        if (res is Map) {
          final hit = res['idempotency_hit'] == true;
          return AtomicExecutionResult(
            success: true,
            idempotencyHit: hit,
            executionId: res['id']?.toString(),
            message: hit
                ? 'العملية نُفذت سابقاً بنفس المفتاح (تم منع الخصم المكرر).'
                : 'تم اعتماد العملية وخصم الموارد والتسريعات ذرياً من السحابة.',
          );
        }
      } catch (e) {
        return AtomicExecutionResult(
          success: false,
          message: 'فشل الاعتماد السحابي دون خصم: $e',
        );
      }
    }

    // المسار المحلي المعزول للاختبارات وحالات عدم اتصال السحابة (باستخدام LocalPlayerProfileRepository)
    final repo = localProfileRepo;
    if (repo == null) {
      return const AtomicExecutionResult(
        success: false,
        message: 'السحابة غير متصلة: تعذر تنفيذ الاعتماد الذري في Backend.',
      );
    }

    final profile = await repo.getProfile(userId: ownerUserId);
    final scopeKey = StorageScopeResolver().buildKingdomKey(
      _idemStorageBaseKey,
      kingdomNumber: profile.kingdomNumber,
      overrideUserId: ownerUserId,
    );
    final persistedIdem = await _loadPersistedIdempotency(scopeKey);
    final requestSig = jsonEncode({
      'op': operationType,
      'units': unitsCount,
      'res': requiredResources,
      'min': requiredSpeedupMinutes,
      'coins': requiredCoins,
      'pools': resolvedPools,
      'rate': rateId,
      'ver': rateVersionUtc?.toUtc().toIso8601String(),
    });
    final existingSig =
        persistedIdem[idempotencyKey] ??
        _localCommittedIdempotency['$scopeKey:$idempotencyKey'];
    if (existingSig != null) {
      if (existingSig != requestSig) {
        return const AtomicExecutionResult(
          success: false,
          message: 'تم استخدام معرف العملية لطلب مختلف (تم رفض التعديل).',
        );
      }
      return const AtomicExecutionResult(
        success: true,
        idempotencyHit: true,
        message: 'العملية نُفذت سابقاً بنفس المفتاح (تم منع الخصم المكرر).',
      );
    }

    if (inventoryRevision != null &&
        profile.inventoryRevision != inventoryRevision) {
      return const AtomicExecutionResult(
        success: false,
        message: 'تغير رصيد المخزون بعد الحساب؛ يرجى إعادة الحساب قبل الاعتماد.',
      );
    }
    final res = profile.resources;

    double availableForKey(String k) => switch (k) {
      'wheat' => res.wheat.availableTotal,
      'wood' => res.wood.availableTotal,
      'iron' => res.iron.availableTotal,
      'silver' => res.silver.availableTotal,
      'crystal' => res.crystal.availableTotal,
      'meteor' => res.meteor.availableTotal,
      'antidote' => res.antidote.availableTotal,
      _ => 0.0,
    };

    for (final req in requiredResources.entries) {
      if (req.value <= 0) continue;
      final avail = availableForKey(req.key);
      if (avail < req.value) {
        return AtomicExecutionResult(
          success: false,
          message:
              'رصيد ${req.key} غير كافٍ: المطلوب ${req.value} والمتاح ${avail.toStringAsFixed(0)}.',
        );
      }
    }

    if (!requiredSpeedupMinutes.isFinite ||
        requiredSpeedupMinutes < 0 ||
        requiredCoins < 0 ||
        requiredResources.values.any((amount) => amount < 0)) {
      return const AtomicExecutionResult(
        success: false,
        message: 'تكلفة العملية غير صالحة.',
      );
    }
    if (requiredCoins > 0 && profile.gloryCoins < requiredCoins) {
      return AtomicExecutionResult(
        success: false,
        message:
            'رصيد عملات المجد غير كافٍ: المطلوب $requiredCoins والمتاح ${profile.gloryCoins}.',
      );
    }

    final detailedStock = await repo.getDetailedSpeedupStock(
      userId: ownerUserId,
      kingdomNumber: profile.kingdomNumber,
    );
    final useDetailedStock =
        (detailedStock.universalHours +
            detailedStock.trainingHours +
            detailedStock.healingHours +
            detailedStock.boxHours) >
        0;
    final requiredMinutesCeil = requiredSpeedupMinutes.ceil();

    int eligibleDetailedMinutes() {
      var sum = 0;
      for (final pool in resolvedPools) {
        final poolMap = pool == 'training'
            ? detailedStock.training
            : pool == 'healing'
                ? detailedStock.healing
                : detailedStock.universal;
        for (final tier in kSpeedupTimeTiers) {
          sum += (poolMap[tier.key] ?? 0) * tier.minutes;
        }
      }
      if (resolvedPools.contains('universal')) {
        sum += detailedStock.boxes2h * 120;
      }
      return sum;
    }

    final availableSpeedupMin = useDetailedStock
        ? eligibleDetailedMinutes()
        : profile.speedups.totalMinutes;
    if (requiredMinutesCeil > availableSpeedupMin) {
      return AtomicExecutionResult(
        success: false,
        message:
            'رصيد التسريعات المؤهلة غير كافٍ: المطلوب $requiredMinutesCeilد والمتاح $availableSpeedupMinد.',
      );
    }

    ResourceBalance deductBalance(ResourceBalance b, int amount) {
      if (amount <= 0) return b;
      var rem = amount.toDouble();
      var direct = b.direct;
      var bag = b.bag;
      final fromDirect = direct < rem ? direct : rem;
      direct -= fromDirect;
      rem -= fromDirect;
      bag = (bag - rem) < 0 ? 0.0 : (bag - rem);
      return b.copyWith(
        direct: direct,
        bag: bag,
        directSet: b.directSet || direct > 0,
        bagSet: b.bagSet || bag > 0,
      );
    }

    final nextResources = CastleResourceInventory(
      wheat: deductBalance(res.wheat, requiredResources['wheat'] ?? 0),
      wood: deductBalance(res.wood, requiredResources['wood'] ?? 0),
      iron: deductBalance(res.iron, requiredResources['iron'] ?? 0),
      silver: deductBalance(res.silver, requiredResources['silver'] ?? 0),
      crystal: deductBalance(res.crystal, requiredResources['crystal'] ?? 0),
      meteor: deductBalance(res.meteor, requiredResources['meteor'] ?? 0),
      antidote: deductBalance(res.antidote, requiredResources['antidote'] ?? 0),
    );

    DetailedSpeedupStock? nextDetailedStock;
    CastleSpeedupInventory nextSpeedups;
    if (useDetailedStock) {
      final univ = Map<String, int>.from(detailedStock.universal);
      final train = Map<String, int>.from(detailedStock.training);
      final heal = Map<String, int>.from(detailedStock.healing);
      var boxes2h = detailedStock.boxes2h;
      var remMin = requiredMinutesCeil;
      final sortedTiers = List<SpeedupTimeTier>.from(kSpeedupTimeTiers)
        ..sort((a, b) => b.minutes.compareTo(a.minutes));

      for (final pool in resolvedPools) {
        if (remMin <= 0) break;
        final targetMap = pool == 'training'
            ? train
            : pool == 'healing'
                ? heal
                : univ;
        for (final tier in sortedTiers) {
          if (remMin <= 0) break;
          final count = targetMap[tier.key] ?? 0;
          final used = (remMin ~/ tier.minutes).clamp(0, count);
          if (used > 0) {
            targetMap[tier.key] = count - used;
            remMin -= used * tier.minutes;
          }
        }
        if (pool == 'universal' && remMin > 0 && boxes2h > 0) {
          final usedBoxes = (remMin ~/ 120).clamp(0, boxes2h);
          if (usedBoxes > 0) {
            boxes2h -= usedBoxes;
            remMin -= usedBoxes * 120;
          }
        }
      }
      // إذا تبقّت دقائق أقل من أصغر قطعة متاحة في الحزم المؤهلة
      if (remMin > 0) {
        for (final pool in resolvedPools) {
          if (remMin <= 0) break;
          final targetMap = pool == 'training'
              ? train
              : pool == 'healing'
                  ? heal
                  : univ;
          final ascTiers = sortedTiers.reversed;
          for (final tier in ascTiers) {
            final count = targetMap[tier.key] ?? 0;
            if (count > 0 && tier.minutes > remMin) {
              targetMap[tier.key] = count - 1;
              targetMap['m1'] = (targetMap['m1'] ?? 0) + (tier.minutes - remMin);
              remMin = 0;
              break;
            }
          }
          if (remMin > 0 && pool == 'universal' && boxes2h > 0 && 120 > remMin) {
            boxes2h -= 1;
            univ['m1'] = (univ['m1'] ?? 0) + (120 - remMin);
            remMin = 0;
          }
        }
      }
      nextDetailedStock = DetailedSpeedupStock(
        universal: univ,
        training: train,
        healing: heal,
        boxes2h: boxes2h,
        marchSpeedup25: detailedStock.marchSpeedup25,
        marchSpeedup50: detailedStock.marchSpeedup50,
        gloryCoins: (detailedStock.gloryCoins - requiredCoins)
            .clamp(0, detailedStock.gloryCoins),
      );
      nextSpeedups = CastleSpeedupInventory(
        m1: (univ['m1'] ?? 0) + (train['m1'] ?? 0) + (heal['m1'] ?? 0),
        m5: (univ['m5'] ?? 0) + (train['m5'] ?? 0) + (heal['m5'] ?? 0),
        m15: (univ['m15'] ?? 0) + (train['m15'] ?? 0) + (heal['m15'] ?? 0),
        m30: (univ['m30'] ?? 0) + (train['m30'] ?? 0) + (heal['m30'] ?? 0),
        h1: (univ['h1'] ?? 0) + (train['h1'] ?? 0) + (heal['h1'] ?? 0),
        h2: (univ['h2'] ?? 0) + (train['h2'] ?? 0) + (heal['h2'] ?? 0),
        h8: (univ['h8'] ?? 0) + (train['h8'] ?? 0) + (heal['h8'] ?? 0),
        h12: (univ['h12'] ?? 0) + (train['h12'] ?? 0) + (heal['h12'] ?? 0),
        h24: (univ['h24'] ?? 0) + (train['h24'] ?? 0) + (heal['h24'] ?? 0),
        boxes2h: boxes2h,
      );
    } else {
      final stock = profile.speedups.toMap();
      var minutes = requiredMinutesCeil;
      const tiers = {
        'h24': 1440,
        'h12': 720,
        'h8': 480,
        'h2': 120,
        'boxes2h': 120,
        'h1': 60,
        'm30': 30,
        'm15': 15,
        'm5': 5,
        'm1': 1,
      };
      for (final tier in tiers.entries) {
        final count = stock[tier.key] as int;
        final used = (minutes ~/ tier.value).clamp(0, count);
        stock[tier.key] = count - used;
        minutes -= used * tier.value;
      }
      if (minutes > 0) {
        final pack = tiers.entries.toList().reversed.firstWhere(
          (tier) => (stock[tier.key] as int) > 0 && tier.value > minutes,
        );
        stock[pack.key] -= 1;
        stock['m1'] += pack.value - minutes;
      }
      nextSpeedups = CastleSpeedupInventory.fromMap(stock);
    }

    final updatedProfile = profile.copyWith(
      speedups: nextSpeedups,
      resources: nextResources,
      gloryCoins: profile.gloryCoins - requiredCoins,
      updatedAt: DateTime.now().toUtc(),
    );

    try {
      persistedIdem[idempotencyKey] = requestSig;
      await _persistIdempotency(scopeKey, persistedIdem);
      if (nextDetailedStock != null) {
        await repo.saveDetailedSpeedupStock(
          nextDetailedStock,
          userId: ownerUserId,
          kingdomNumber: profile.kingdomNumber,
        );
      }
      await repo.saveProfile(updatedProfile, userId: ownerUserId);
      _localCommittedIdempotency['$scopeKey:$idempotencyKey'] = requestSig;
    } catch (e) {
      // تراجع كامل عند فشل أي خطوة تخزين
      persistedIdem.remove(idempotencyKey);
      try {
        await _persistIdempotency(scopeKey, persistedIdem);
      } catch (_) {}
      try {
        if (useDetailedStock) {
          await repo.saveDetailedSpeedupStock(
            detailedStock,
            userId: ownerUserId,
            kingdomNumber: profile.kingdomNumber,
          );
        }
        await repo.saveProfile(profile, userId: ownerUserId);
      } catch (_) {}
      return AtomicExecutionResult(
        success: false,
        message: 'فشل حفظ الاعتماد وتم التراجع عن الخصم: $e',
      );
    }

    return const AtomicExecutionResult(
      success: true,
      idempotencyHit: false,
      message: 'تم اعتماد العملية وخصم المخزون ذرياً بنجاح.',
    );
  }

  Future<Map<String, String>> _loadPersistedIdempotency(String scopeKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(scopeKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> _persistIdempotency(
    String scopeKey,
    Map<String, String> data,
  ) async {
    final payload = jsonEncode(data);
    if (persistOverride != null) {
      await persistOverride!(scopeKey, payload);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(scopeKey, payload);
    if (!ok) {
      throw StateError('فشل حفظ سجل عدم التكرار.');
    }
  }
}
