import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../profile/services/player_profile_repository.dart';

/// إعداد حقل ديناميكي داخل حرب محددة يضبطه المنسق دون تكرار بيانات اللاعب
@immutable
class WarFieldConfig {
  final String fieldKey;
  final String labelArabic;
  final bool includeInWar;
  final bool showInTable;
  final bool includeInStats;
  final bool allocatable;
  final bool readOnly;
  final bool updatableDuringWar;
  final String unitMode; // 'quantity' | 'count' | 'duration' | 'text'
  final int sortOrder;

  const WarFieldConfig({
    required this.fieldKey,
    required this.labelArabic,
    this.includeInWar = true,
    this.showInTable = true,
    this.includeInStats = true,
    this.allocatable = false,
    this.readOnly = false,
    this.updatableDuringWar = true,
    this.unitMode = 'quantity',
    this.sortOrder = 0,
  });

  WarFieldConfig copyWith({
    bool? includeInWar,
    bool? showInTable,
    bool? includeInStats,
    bool? allocatable,
    bool? readOnly,
    bool? updatableDuringWar,
    String? unitMode,
    int? sortOrder,
  }) {
    return WarFieldConfig(
      fieldKey: fieldKey,
      labelArabic: labelArabic,
      includeInWar: includeInWar ?? this.includeInWar,
      showInTable: showInTable ?? this.showInTable,
      includeInStats: includeInStats ?? this.includeInStats,
      allocatable: allocatable ?? this.allocatable,
      readOnly: readOnly ?? this.readOnly,
      updatableDuringWar: updatableDuringWar ?? this.updatableDuringWar,
      unitMode: unitMode ?? this.unitMode,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
    'fieldKey': fieldKey,
    'labelArabic': labelArabic,
    'includeInWar': includeInWar,
    'showInTable': showInTable,
    'includeInStats': includeInStats,
    'allocatable': allocatable,
    'readOnly': readOnly,
    'updatableDuringWar': updatableDuringWar,
    'unitMode': unitMode,
    'sortOrder': sortOrder,
  };

  factory WarFieldConfig.fromMap(Map<String, dynamic> map) {
    return WarFieldConfig(
      fieldKey: map['fieldKey']?.toString() ?? '',
      labelArabic: map['labelArabic']?.toString() ?? '',
      includeInWar: (map['includeInWar'] as bool?) ?? true,
      showInTable: (map['showInTable'] as bool?) ?? true,
      includeInStats: (map['includeInStats'] as bool?) ?? true,
      allocatable: (map['allocatable'] as bool?) ?? false,
      readOnly: (map['readOnly'] as bool?) ?? false,
      updatableDuringWar: (map['updatableDuringWar'] as bool?) ?? true,
      unitMode: map['unitMode']?.toString() ?? 'quantity',
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }
}

/// تخصيص مشاركة اللاعب لحقل قابل للتجزئة في الحرب:
/// المعادلة المعتمدة: الكمية المشاركة = الكمية الكلية - الكمية المحتفظ بها خارج الحرب.
/// لا يُكشف totalAvailable أو keptOutsideAmount أو النسبة للمنسق أبداً.
@immutable
class WarFieldAllocation {
  final String warId;
  final String playerId;
  final String fieldKey;
  final double totalAvailable;
  final bool participateFull;
  final double keptOutsideAmount;
  final double warAdditions;
  final double confirmedConsumed;
  final DateTime updatedAtUtc;

  const WarFieldAllocation({
    required this.warId,
    required this.playerId,
    required this.fieldKey,
    required this.totalAvailable,
    this.participateFull = true,
    this.keptOutsideAmount = 0.0,
    this.warAdditions = 0.0,
    this.confirmedConsumed = 0.0,
    required this.updatedAtUtc,
  });

  /// الكمية المصرح بمشاركتها فقط
  double get participatingAmount {
    if (participateFull) return math.max(0.0, totalAvailable);
    final kept = keptOutsideAmount.clamp(0.0, math.max(0.0, totalAvailable));
    return math.max(0.0, totalAvailable - kept);
  }

  /// الرصيد المشارك المتبقي بعد الإضافات والاستهلاك المؤكد
  double get remainingParticipating =>
      math.max(0.0, participatingAmount + warAdditions - confirmedConsumed);

  /// التحقق من صحة التخصيص (لا يتجاوز المحتفظ به إجمالي المتاح)
  bool get isValid =>
      keptOutsideAmount >= 0 && keptOutsideAmount <= totalAvailable + 1e-6;

  /// بيانات العرض الآمنة للمنسق: لا تحتوي على الإجمالي الخاص أو الجزء المحتفظ به أو النسبة
  Map<String, dynamic> toCoordinatorSafeMap() => {
    'warId': warId,
    'playerId': playerId,
    'fieldKey': fieldKey,
    'participatingAmount': participatingAmount,
    'warAdditions': warAdditions,
    'confirmedConsumed': confirmedConsumed,
    'remainingParticipating': remainingParticipating,
    'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
  };

  Map<String, dynamic> toPrivateStorageMap() => {
    'warId': warId,
    'playerId': playerId,
    'fieldKey': fieldKey,
    'totalAvailable': totalAvailable,
    'participateFull': participateFull,
    'keptOutsideAmount': keptOutsideAmount,
    'warAdditions': warAdditions,
    'confirmedConsumed': confirmedConsumed,
    'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory WarFieldAllocation.fromMap(Map<String, dynamic> map) {
    return WarFieldAllocation(
      warId: map['warId']?.toString() ?? '',
      playerId: map['playerId']?.toString() ?? '',
      fieldKey: map['fieldKey']?.toString() ?? '',
      totalAvailable: (map['totalAvailable'] as num?)?.toDouble() ?? 0.0,
      participateFull: (map['participateFull'] as bool?) ?? true,
      keptOutsideAmount: (map['keptOutsideAmount'] as num?)?.toDouble() ?? 0.0,
      warAdditions: (map['warAdditions'] as num?)?.toDouble() ?? 0.0,
      confirmedConsumed: (map['confirmedConsumed'] as num?)?.toDouble() ?? 0.0,
      updatedAtUtc:
          DateTime.tryParse(map['updatedAtUtc']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}

/// تأكيد زمني لعدم تغير البيانات دون اختلاق تغير في القيمة
@immutable
class WarNoChangeConfirmation {
  final String id;
  final String warId;
  final String playerId;
  final DateTime confirmedAtUtc;
  final String? note;

  const WarNoChangeConfirmation({
    required this.id,
    required this.warId,
    required this.playerId,
    required this.confirmedAtUtc,
    this.note,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'warId': warId,
    'playerId': playerId,
    'confirmedAtUtc': confirmedAtUtc.toUtc().toIso8601String(),
    'note': note,
  };

  factory WarNoChangeConfirmation.fromMap(Map<String, dynamic> map) {
    return WarNoChangeConfirmation(
      id: map['id']?.toString() ?? '',
      warId: map['warId']?.toString() ?? '',
      playerId: map['playerId']?.toString() ?? '',
      confirmedAtUtc:
          DateTime.tryParse(map['confirmedAtUtc']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      note: map['note']?.toString(),
    );
  }
}

/// نوع التحديث الزمني للتمييز الدقيق بين الاستهلاك الفعلي والتحويلات والتصحيحات
enum WarTemporalEventType {
  observation,
  actualConsumption,
  warAddition,
  inventoryTransfer,
  allocationEdit,
  errorCorrection,
}

@immutable
class WarTemporalSample {
  final String playerId;
  final String fieldKey;
  final DateTime timestampUtc;
  final double value;
  final WarTemporalEventType eventType;

  const WarTemporalSample({
    required this.playerId,
    required this.fieldKey,
    required this.timestampUtc,
    required this.value,
    this.eventType = WarTemporalEventType.actualConsumption,
  });
}

@immutable
class WarTemporalStatResult {
  final String fieldKey;
  final double? startValue;
  final double? currentValue;
  final double increaseAmount;
  final double decreaseAmount;
  final double netChange;
  final double? changePercent;
  final double avgConsumptionPerHour;
  final double? estimatedRemainingHours;
  final int updatedPlayersCount;
  final int notUpdatedPlayersCount;

  const WarTemporalStatResult({
    required this.fieldKey,
    required this.startValue,
    required this.currentValue,
    required this.increaseAmount,
    required this.decreaseAmount,
    required this.netChange,
    required this.changePercent,
    required this.avgConsumptionPerHour,
    required this.estimatedRemainingHours,
    required this.updatedPlayersCount,
    required this.notUpdatedPlayersCount,
  });
}

/// محرك الاستعلام الزمني وتوقعات الاستهلاك للحرب
class WarTemporalAnalyticsEngine {
  WarTemporalAnalyticsEngine._();

  static WarTemporalStatResult analyze({
    required String fieldKey,
    required List<String> scopedPlayerIds,
    required List<WarTemporalSample> samples,
    required DateTime rangeStartUtc,
    required DateTime rangeEndUtc,
    List<WarNoChangeConfirmation> confirmations = const [],
  }) {
    final actualHours =
        rangeEndUtc.difference(rangeStartUtc).inMicroseconds /
        Duration.microsecondsPerHour;

    double? totalStart;
    double? totalCurrent;
    double increase = 0.0;
    double observedConsumption = 0.0;
    int updatedCount = 0;

    final ids = scopedPlayerIds.toSet();
    for (final pid in ids) {
      final confirmed = confirmations.any(
        (c) =>
            c.playerId == pid &&
            !c.confirmedAtUtc.isBefore(rangeStartUtc) &&
            !c.confirmedAtUtc.isAfter(rangeEndUtc),
      );
      final playerSamples =
          samples
              .where(
                (s) =>
                    s.playerId == pid &&
                    s.fieldKey == fieldKey &&
                    !s.timestampUtc.isAfter(rangeEndUtc),
              )
              .toList()
            ..sort((a, b) => a.timestampUtc.compareTo(b.timestampUtc));

      if (confirmed ||
          playerSamples.any((s) => !s.timestampUtc.isBefore(rangeStartUtc))) {
        updatedCount++;
      }
      if (playerSamples.isEmpty) continue;

      // أقرب قيمة عند بداية الفترة أو قبلها
      final beforeOrAtStart = playerSamples
          .where((s) => !s.timestampUtc.isAfter(rangeStartUtc))
          .toList();
      final startSample = beforeOrAtStart.isNotEmpty
          ? beforeOrAtStart.last
          : playerSamples.first;
      final endSample = playerSamples.last;

      totalStart = (totalStart ?? 0.0) + startSample.value;
      totalCurrent = (totalCurrent ?? 0.0) + endSample.value;

      // تتبع التغيرات داخل الفترة مع استبعاد التحويلات وتعديل التخصيص وتصحيح الأخطاء من الاستهلاك
      final inRange = playerSamples
          .where((s) => s.timestampUtc.isAfter(rangeStartUtc))
          .toList();
      var prev = startSample.value;
      for (final s in inRange) {
        final delta = s.value - prev;
        if (s.eventType == WarTemporalEventType.warAddition && delta > 0) {
          increase += delta;
        } else if (s.eventType == WarTemporalEventType.actualConsumption &&
            delta < 0) {
          observedConsumption += (-delta);
        }
        prev = s.value;
      }
    }

    final netChange = (totalStart != null && totalCurrent != null)
        ? (totalCurrent - totalStart)
        : 0.0;
    final changePct = (totalStart != null && totalStart > 0)
        ? (netChange / totalStart) * 100.0
        : null;
    final avgPerHour = actualHours > 0
        ? observedConsumption / actualHours
        : 0.0;
    final estRemaining = (avgPerHour > 0 && totalCurrent != null)
        ? (totalCurrent / avgPerHour)
        : null;

    return WarTemporalStatResult(
      fieldKey: fieldKey,
      startValue: totalStart,
      currentValue: totalCurrent,
      increaseAmount: increase,
      decreaseAmount: observedConsumption,
      netChange: netChange,
      changePercent: changePct,
      avgConsumptionPerHour: avgPerHour,
      estimatedRemainingHours: estRemaining,
      updatedPlayersCount: updatedCount,
      notUpdatedPlayersCount: ids.length - updatedCount,
    );
  }
}

/// خدمة حفظ واسترجاع إعدادات الحقول وتخصيص المشاركة وتأكيدات عدم التغير
class WarAllocationAndConfirmationService {
  WarAllocationAndConfirmationService._();
  static final WarAllocationAndConfirmationService instance =
      WarAllocationAndConfirmationService._();

  static const _allocPrefix = 'war_allocations_v1_';
  static const _noChangePrefix = 'war_no_change_v1_';
  static const _fieldConfigPrefix = 'war_field_configs_v1_';

  Future<Map<String, double>> balances(String playerId, int? kingdom) async {
    final repo = LocalPlayerProfileRepository();
    final p = await repo.getProfile(userId: playerId, kingdomNumber: kingdom);
    final stock = await repo.getDetailedSpeedupStock(
      userId: playerId,
      kingdomNumber: kingdom,
    );
    final r = p.resources;
    final stones = p.customFields['healing_stones'];
    return {
      for (final item in {
        'wheat': r.wheat,
        'wood': r.wood,
        'iron': r.iron,
        'silver': r.silver,
        'crystal': r.crystal,
        'meteor': r.meteor,
        'antidote': r.antidote,
      }.entries)
        if (item.value.directSet && item.value.bagSet)
          'resources_${item.key}': item.value.availableTotal,
      if (stock.healing.isNotEmpty) 'speedups_healing': stock.healingHours * 60,
      if (stones is num && stones.isFinite && stones >= 0)
        'healing_stones': stones.toDouble(),
    };
  }

  Future<Map<String, double>> sharedBalances(
    String war,
    String player,
    int? kingdom,
  ) async {
    final allocations = await getPlayerAllocations(war, player);
    if (allocations.isEmpty) return {};
    final values = await balances(player, kingdom);
    final eligible = (await getWarFieldConfigs(war))
        .where((f) => f.includeInWar && f.allocatable)
        .map((f) => f.fieldKey)
        .toSet();
    final result = <String, double>{};
    for (final a in allocations) {
      if (!eligible.contains(a.fieldKey)) continue;
      final total = values[a.fieldKey];
      if (total == null || total < a.keptOutsideAmount) {
        throw StateError('راجع حصة المشاركة بعد تغير الرصيد');
      }
      result[a.fieldKey] = total - a.keptOutsideAmount;
    }
    return result;
  }

  static List<WarFieldConfig> defaultWarFields() => [
    WarFieldConfig(
      fieldKey: 'power',
      labelArabic: 'قوة القتال',
      includeInWar: true,
      showInTable: true,
      includeInStats: true,
      allocatable: false,
      readOnly: true,
      updatableDuringWar: false,
      unitMode: 'quantity',
      sortOrder: 1,
    ),
    WarFieldConfig(
      fieldKey: 'army_total',
      labelArabic: 'إجمالي الجيش',
      includeInWar: true,
      showInTable: true,
      includeInStats: true,
      allocatable: false,
      readOnly: true,
      updatableDuringWar: true,
      unitMode: 'count',
      sortOrder: 2,
    ),
    for (final resource in const {
      'wood': 'خشب',
      'iron': 'حديد',
      'silver': 'فضة',
      'crystal': 'بلور',
      'meteor': 'نيزك',
      'antidote': 'ترياق',
    }.entries)
      WarFieldConfig(
        fieldKey: 'resources_${resource.key}',
        labelArabic: resource.value,
        includeInWar: false,
        showInTable: true,
        includeInStats: true,
        allocatable: true,
        readOnly: false,
        updatableDuringWar: true,
        unitMode: 'quantity',
        sortOrder: 6,
      ),
    WarFieldConfig(
      fieldKey: 'resources_wheat',
      labelArabic: 'القمح',
      includeInWar: true,
      showInTable: true,
      includeInStats: true,
      allocatable: true,
      readOnly: false,
      updatableDuringWar: true,
      unitMode: 'quantity',
      sortOrder: 3,
    ),
    WarFieldConfig(
      fieldKey: 'speedups_healing',
      labelArabic: 'تسريعات العلاج',
      includeInWar: true,
      showInTable: true,
      includeInStats: true,
      allocatable: true,
      readOnly: false,
      updatableDuringWar: true,
      unitMode: 'duration',
      sortOrder: 4,
    ),
    WarFieldConfig(
      fieldKey: 'healing_stones',
      labelArabic: 'أحجار العلاج',
      includeInWar: true,
      showInTable: true,
      includeInStats: true,
      allocatable: true,
      readOnly: false,
      updatableDuringWar: true,
      unitMode: 'count',
      sortOrder: 5,
    ),
  ];

  Future<List<WarFieldConfig>> getWarFieldConfigs(String warId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_fieldConfigPrefix$warId');
    if (raw == null || raw.isEmpty) return defaultWarFields();
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => WarFieldConfig.fromMap(e as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    } catch (_) {
      return defaultWarFields();
    }
  }

  Future<void> saveWarFieldConfigs(
    String warId,
    List<WarFieldConfig> configs,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_fieldConfigPrefix$warId',
      jsonEncode(configs.map((e) => e.toMap()).toList()),
    );
  }

  Future<List<WarFieldAllocation>> getPlayerAllocations(
    String warId,
    String playerId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_allocPrefix${warId}_$playerId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => WarFieldAllocation.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePlayerAllocation(WarFieldAllocation allocation) async {
    if (!allocation.isValid) {
      throw ArgumentError('الكمية المحتفظ بها تتجاوز إجمالي المخزون المتاح.');
    }
    final current = await getPlayerAllocations(
      allocation.warId,
      allocation.playerId,
    );
    final updated = [
      ...current.where((a) => a.fieldKey != allocation.fieldKey),
      allocation,
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_allocPrefix${allocation.warId}_${allocation.playerId}',
      jsonEncode(updated.map((e) => e.toPrivateStorageMap()).toList()),
    );
  }

  Future<WarNoChangeConfirmation> recordNoChangeConfirmation({
    required String warId,
    required String playerId,
    String? note,
  }) async {
    final now = DateTime.now().toUtc();
    final entry = WarNoChangeConfirmation(
      id: 'nc_${now.microsecondsSinceEpoch}',
      warId: warId,
      playerId: playerId,
      confirmedAtUtc: now,
      note: note,
    );
    final list = await getNoChangeConfirmations(warId, playerId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_noChangePrefix${warId}_$playerId',
      jsonEncode([entry.toMap(), ...list.map((e) => e.toMap())]),
    );
    return entry;
  }

  Future<List<WarNoChangeConfirmation>> getNoChangeConfirmations(
    String warId,
    String playerId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_noChangePrefix${warId}_$playerId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map(
            (e) => WarNoChangeConfirmation.fromMap(e as Map<String, dynamic>),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }
}
