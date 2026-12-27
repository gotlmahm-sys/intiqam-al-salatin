import 'package:flutter/foundation.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/models/resource_boxes_and_speedups.dart';
import '../../profile/services/player_profile_repository.dart';
import '../speedup_converter_engine.dart';
import '../training_calculator_engine.dart';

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

  final Set<String> _localCommittedIdempotencyKeys = {};

  void clearForTesting() {
    _localCommittedIdempotencyKeys.clear();
  }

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

    // المسار السحابي الحقيقي (confirm_calculation_v2: مراجعة المخزون + إصدار المعدل + مصادر الخصم)
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      if (kingdomId == null ||
          inventoryRevision == null ||
          rateId == null ||
          rateVersionUtc == null) {
        return const AtomicExecutionResult(
          success: false,
          message:
              'تعذر الاعتماد السحابي: يلزم تمرير معرف المملكة ومراجعة المخزون ومعرف المعدل وإصداره.',
        );
      }
      final resolvedPools =
          speedupPools ?? [operationType, 'universal'];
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

    final idemComposite = '$ownerUserId:$idempotencyKey';
    if (_localCommittedIdempotencyKeys.contains(idemComposite)) {
      return const AtomicExecutionResult(
        success: true,
        idempotencyHit: true,
        message: 'العملية نُفذت سابقاً بنفس المفتاح (تم منع الخصم المكرر).',
      );
    }

    final profile = await repo.getProfile(userId: ownerUserId);
    if (inventoryRevision != null &&
        inventoryRevision > 0 &&
        profile.updatedAt.millisecondsSinceEpoch != inventoryRevision) {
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
        requiredResources.values.any((amount) => amount < 0)) {
      return const AtomicExecutionResult(
        success: false,
        message: 'تكلفة العملية غير صالحة.',
      );
    }
    if (requiredSpeedupMinutes > profile.speedups.totalMinutes) {
      return AtomicExecutionResult(
        success: false,
        message:
            'رصيد التسريعات غير كافٍ: المطلوب ${requiredSpeedupMinutes.toStringAsFixed(0)}د والمتاح ${profile.speedups.totalMinutes}د.',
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
      return ResourceBalance(direct: direct, bag: bag, boxes: b.boxes);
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

    // Local inventory stores whole minutes. Keep untouched packs intact.
    final stock = profile.speedups.toMap();
    var minutes = requiredSpeedupMinutes.ceil();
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
    final updatedProfile = profile.copyWith(
      speedups: CastleSpeedupInventory.fromMap(stock),
      resources: nextResources,
      updatedAt: DateTime.now().toUtc(),
    );
    await repo.saveProfile(updatedProfile, userId: ownerUserId);
    _localCommittedIdempotencyKeys.add(idemComposite);

    return const AtomicExecutionResult(
      success: true,
      idempotencyHit: false,
      message: 'تم اعتماد العملية وخصم المخزون ذرياً بنجاح.',
    );
  }
}
