import 'dart:convert';

import '../../core/resource_multiplier_option.dart';
export '../../core/resource_multiplier_option.dart';

const List<ResourceMultiplierOption> kResourceMultiplierOptions = [
  ResourceMultiplierOption(key: 'manual', label: 'يدوي', factor: 1),
  ResourceMultiplierOption(key: '1', label: '×1', factor: 1),
  ResourceMultiplierOption(key: '10000', label: '×10,000', factor: 10000),
  ResourceMultiplierOption(key: '100000', label: '×100,000', factor: 100000),
  ResourceMultiplierOption(
    key: '1000000',
    label: '×1,000,000',
    factor: 1000000,
  ),
  ResourceMultiplierOption(
    key: '1000000000',
    label: '×1,000,000,000',
    factor: 1000000000,
  ),
];

/// الموارد السبعة المعتمدة في المشروع
class ApprovedResourceDef {
  final String key;
  final String label;
  const ApprovedResourceDef({required this.key, required this.label});
}

const List<ApprovedResourceDef> kApprovedResources = [
  ApprovedResourceDef(key: 'wheat', label: 'القمح'),
  ApprovedResourceDef(key: 'wood', label: 'خشب'),
  ApprovedResourceDef(key: 'iron', label: 'حديد'),
  ApprovedResourceDef(key: 'silver', label: 'فضة'),
  ApprovedResourceDef(key: 'crystal', label: 'بلور'),
  ApprovedResourceDef(key: 'meteor', label: 'نيزك'),
  ApprovedResourceDef(key: 'antidote', label: 'ترياق'),
];

/// إعداد محفوظ لمضاعفات الموارد (لكل مورد مضاعف مستقل)
class ResourceMultiplierPreset {
  final String id;
  final String name;
  final Map<String, String> modeByResource; // resourceKey -> optionKey
  final DateTime createdAtUtc;

  const ResourceMultiplierPreset({
    required this.id,
    required this.name,
    required this.modeByResource,
    required this.createdAtUtc,
  });

  static int factorForMode(String? modeKey) {
    for (final opt in kResourceMultiplierOptions) {
      if (opt.key == modeKey) return opt.factor;
    }
    return 1;
  }

  static String labelForMode(String? modeKey) {
    for (final opt in kResourceMultiplierOptions) {
      if (opt.key == modeKey) return opt.label;
    }
    return '×1';
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'mode_by_resource': modeByResource,
    'created_at_utc': createdAtUtc.toIso8601String(),
  };

  factory ResourceMultiplierPreset.fromMap(Map<String, dynamic> map) {
    final raw = map['mode_by_resource'] as Map? ?? const {};
    return ResourceMultiplierPreset(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'إعداد مضاعفات',
      modeByResource: raw.map((k, v) => MapEntry(k.toString(), v.toString())),
      createdAtUtc:
          DateTime.tryParse(map['created_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// سجل زمني لحالة الموارد العادية (مفصول تماماً عن قياسات الحرب)
class ResourceHistoryEntry {
  final String id;
  final DateTime recordedAtUtc;
  final bool isWarMeasurement; // false دائماً في السجل العادي
  final double totalAvailable;
  final Map<String, Map<String, double>> perResourceValues;
  final Map<String, Map<String, bool>>? perResourcePresence;

  const ResourceHistoryEntry({
    required this.id,
    required this.recordedAtUtc,
    this.isWarMeasurement = false,
    required this.totalAvailable,
    required this.perResourceValues,
    this.perResourcePresence,
  });

  bool isDirectKnown(String resourceKey) {
    if (perResourcePresence != null) {
      return perResourcePresence![resourceKey]?['direct'] == true;
    }
    return (perResourceValues[resourceKey]?['direct'] ?? 0.0) > 0.0;
  }

  bool isBagKnown(String resourceKey) {
    if (perResourcePresence != null) {
      return perResourcePresence![resourceKey]?['bag'] == true;
    }
    return (perResourceValues[resourceKey]?['bag'] ?? 0.0) > 0.0;
  }

  bool isTotalKnown(String resourceKey) =>
      isDirectKnown(resourceKey) || isBagKnown(resourceKey);

  double? directValueOrNull(String resourceKey) => isDirectKnown(resourceKey)
      ? (perResourceValues[resourceKey]?['direct'] ?? 0.0)
      : null;

  double? bagValueOrNull(String resourceKey) => isBagKnown(resourceKey)
      ? (perResourceValues[resourceKey]?['bag'] ?? 0.0)
      : null;

  double? totalValueOrNull(String resourceKey) {
    if (!isTotalKnown(resourceKey)) return null;
    return (directValueOrNull(resourceKey) ?? 0.0) +
        (bagValueOrNull(resourceKey) ?? 0.0);
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'recorded_at_utc': recordedAtUtc.toIso8601String(),
    'is_war_measurement': isWarMeasurement,
    'total_available': totalAvailable,
    'per_resource_values': perResourceValues,
    if (perResourcePresence != null)
      'per_resource_presence': perResourcePresence,
  };

  factory ResourceHistoryEntry.fromMap(Map<String, dynamic> map) {
    final rawRes = map['per_resource_values'] as Map? ?? const {};
    final parsed = <String, Map<String, double>>{};
    rawRes.forEach((resKey, valMap) {
      if (valMap is Map) {
        parsed[resKey.toString()] = valMap.map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toDouble() ?? 0.0),
        );
      }
    });
    Map<String, Map<String, bool>>? parsedPresence;
    final rawPresence = map['per_resource_presence'];
    if (rawPresence is Map) {
      parsedPresence = <String, Map<String, bool>>{};
      rawPresence.forEach((resKey, presMap) {
        if (presMap is Map) {
          parsedPresence![resKey.toString()] = presMap.map(
            (k, v) => MapEntry(k.toString(), v == true),
          );
        }
      });
    }
    return ResourceHistoryEntry(
      id: map['id']?.toString() ?? '',
      recordedAtUtc:
          DateTime.tryParse(map['recorded_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      isWarMeasurement: map['is_war_measurement'] == true,
      totalAvailable: (map['total_available'] as num?)?.toDouble() ?? 0.0,
      perResourceValues: parsed,
      perResourcePresence: parsedPresence,
    );
  }
}

/// تعريف صندوق موارد مخصص يضيفه المستخدم بمضاعفه وأساس معادلته (قمحة أو خشب فقط)
class CustomChestDefinition {
  final String id;
  final String name;
  final double multiplier;
  final String baseFormula; // 'wheat' | 'wood'

  const CustomChestDefinition({
    required this.id,
    required this.name,
    required this.multiplier,
    this.baseFormula = 'wheat',
  });

  CustomChestDefinition copyWith({
    String? id,
    String? name,
    double? multiplier,
    String? baseFormula,
  }) {
    return CustomChestDefinition(
      id: id ?? this.id,
      name: name ?? this.name,
      multiplier: multiplier ?? this.multiplier,
      baseFormula: baseFormula ?? this.baseFormula,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'multiplier': multiplier,
    'base_formula': baseFormula,
  };

  factory CustomChestDefinition.fromMap(Map<String, dynamic> map) {
    final formula = map['base_formula']?.toString() == 'wood'
        ? 'wood'
        : 'wheat';
    return CustomChestDefinition(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'صندوق موارد',
      multiplier: (map['multiplier'] as num?)?.toDouble() ?? 1.0,
      baseFormula: formula,
    );
  }
}

class ChestMultiplierPreset {
  final String id;
  final String name;
  final Map<String, double> multiplierByChestId;
  final DateTime createdAtUtc;

  const ChestMultiplierPreset({
    required this.id,
    required this.name,
    required this.multiplierByChestId,
    required this.createdAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'multiplier_by_chest_id': multiplierByChestId,
    'created_at_utc': createdAtUtc.toIso8601String(),
  };

  factory ChestMultiplierPreset.fromMap(Map<String, dynamic> map) {
    final raw = map['multiplier_by_chest_id'] as Map? ?? const {};
    return ChestMultiplierPreset(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'إعداد صناديق',
      multiplierByChestId: raw.map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toDouble() ?? 1.0),
      ),
      createdAtUtc:
          DateTime.tryParse(map['created_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class ChestHistoryRow {
  final String chestName;
  final double count;
  final double multiplier;
  final double total;
  final String baseFormula; // 'wheat' | 'wood'
  final double wheatEquivalent;
  final double woodEquivalent;

  const ChestHistoryRow({
    required this.chestName,
    required this.count,
    required this.multiplier,
    required this.total,
    required this.baseFormula,
    required this.wheatEquivalent,
    required this.woodEquivalent,
  });

  Map<String, dynamic> toMap() => {
    'chest_name': chestName,
    'count': count,
    'multiplier': multiplier,
    'total': total,
    'base_formula': baseFormula,
    'wheat_equivalent': wheatEquivalent,
    'wood_equivalent': woodEquivalent,
  };

  factory ChestHistoryRow.fromMap(Map<String, dynamic> map) => ChestHistoryRow(
    chestName: map['chest_name']?.toString() ?? '',
    count: (map['count'] as num?)?.toDouble() ?? 0.0,
    multiplier: (map['multiplier'] as num?)?.toDouble() ?? 1.0,
    total: (map['total'] as num?)?.toDouble() ?? 0.0,
    baseFormula: map['base_formula']?.toString() == 'wood' ? 'wood' : 'wheat',
    wheatEquivalent: (map['wheat_equivalent'] as num?)?.toDouble() ?? 0.0,
    woodEquivalent: (map['wood_equivalent'] as num?)?.toDouble() ?? 0.0,
  );
}

class ChestHistoryEntry {
  final String id;
  final DateTime recordedAtUtc;
  final double grandTotal;
  final double totalWheatEquivalent;
  final double totalWoodEquivalent;
  final List<ChestHistoryRow> rows;

  const ChestHistoryEntry({
    required this.id,
    required this.recordedAtUtc,
    required this.grandTotal,
    required this.totalWheatEquivalent,
    required this.totalWoodEquivalent,
    required this.rows,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'recorded_at_utc': recordedAtUtc.toIso8601String(),
    'grand_total': grandTotal,
    'total_wheat_equivalent': totalWheatEquivalent,
    'total_wood_equivalent': totalWoodEquivalent,
    'rows': rows.map((r) => r.toMap()).toList(),
  };

  factory ChestHistoryEntry.fromMap(Map<String, dynamic> map) {
    final rawRows = map['rows'] as List? ?? const [];
    return ChestHistoryEntry(
      id: map['id']?.toString() ?? '',
      recordedAtUtc:
          DateTime.tryParse(map['recorded_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      grandTotal: (map['grand_total'] as num?)?.toDouble() ?? 0.0,
      totalWheatEquivalent:
          (map['total_wheat_equivalent'] as num?)?.toDouble() ?? 0.0,
      totalWoodEquivalent:
          (map['total_wood_equivalent'] as num?)?.toDouble() ?? 0.0,
      rows: rawRows
          .whereType<Map>()
          .map((e) => ChestHistoryRow.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// سجل زمني لحالة التسريعات (مع فصل النوع)
class SpeedupHistoryEntry {
  final String id;
  final DateTime recordedAtUtc;
  final String category; // universal | training | healing | boxes2h
  final double totalHours;
  final Map<String, int> countsByTier;

  const SpeedupHistoryEntry({
    required this.id,
    required this.recordedAtUtc,
    required this.category,
    required this.totalHours,
    required this.countsByTier,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'recorded_at_utc': recordedAtUtc.toIso8601String(),
    'category': category,
    'total_hours': totalHours,
    'counts_by_tier': countsByTier,
  };

  factory SpeedupHistoryEntry.fromMap(Map<String, dynamic> map) {
    final raw = map['counts_by_tier'] as Map? ?? const {};
    return SpeedupHistoryEntry(
      id: map['id']?.toString() ?? '',
      recordedAtUtc:
          DateTime.tryParse(map['recorded_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      category: map['category']?.toString() ?? 'universal',
      totalHours: (map['total_hours'] as num?)?.toDouble() ?? 0.0,
      countsByTier: raw.map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
      ),
    );
  }
}

/// الأنواع المعتمدة للجيش والأنواع الفرعية الفعلية في المشروع
const List<String> kApprovedArmyKinds = ['مشاة', 'رماة', 'فرسان', 'عربات'];

const List<String> kApprovedArmySubtypes = [
  'مذهب',
  'مدرع',
  'خارق 12',
  'خارق 11',
  'عادي 12',
  'عادي 11',
];

const List<String> kAllArmySubtypes = [
  'مذهب',
  'مدرع',
  'خارق 12',
  'خارق 11',
  'عادي 12',
  'عادي 11',
  'عادي 10',
  'عادي 9',
  'عادي 8',
  'عادي 7',
  'عادي 6',
  'عادي 5',
  'عادي 4',
  'عادي 3',
  'عادي 2',
  'عادي 1',
];

const List<int> kArmyMultiplierValues = [
  1,
  1000,
  10000,
  100000,
  1000000,
  1000000000,
];

/// إعدادات العرض والترتيب والمضاعفات لقسم الجيش
class ArmyDisplaySettings {
  final List<String> kindOrder;
  final Map<String, List<String>> visibleSubtypesByKind;
  final bool useUnifiedMultiplier;
  final int unifiedMultiplier;
  final Map<String, Map<String, int>> perEntryMultipliers;

  const ArmyDisplaySettings({
    this.kindOrder = kApprovedArmyKinds,
    this.visibleSubtypesByKind = const {},
    this.useUnifiedMultiplier = true,
    this.unifiedMultiplier = 1,
    this.perEntryMultipliers = const {},
  });

  factory ArmyDisplaySettings.defaults() => ArmyDisplaySettings(
    kindOrder: List<String>.from(kApprovedArmyKinds),
    visibleSubtypesByKind: {
      for (final kind in kApprovedArmyKinds)
        kind: List<String>.from(kApprovedArmySubtypes),
    },
    useUnifiedMultiplier: true,
    unifiedMultiplier: 1,
    perEntryMultipliers: const {},
  );

  int multiplierFor(String kind, String subtype) {
    if (useUnifiedMultiplier) return unifiedMultiplier;
    return perEntryMultipliers[kind]?[subtype] ?? 1;
  }

  List<String> subtypesFor(String kind) {
    return visibleSubtypesByKind[kind] ?? kApprovedArmySubtypes;
  }

  ArmyDisplaySettings copyWith({
    List<String>? kindOrder,
    Map<String, List<String>>? visibleSubtypesByKind,
    bool? useUnifiedMultiplier,
    int? unifiedMultiplier,
    Map<String, Map<String, int>>? perEntryMultipliers,
  }) {
    return ArmyDisplaySettings(
      kindOrder: kindOrder ?? this.kindOrder,
      visibleSubtypesByKind:
          visibleSubtypesByKind ?? this.visibleSubtypesByKind,
      useUnifiedMultiplier: useUnifiedMultiplier ?? this.useUnifiedMultiplier,
      unifiedMultiplier: unifiedMultiplier ?? this.unifiedMultiplier,
      perEntryMultipliers: perEntryMultipliers ?? this.perEntryMultipliers,
    );
  }

  Map<String, dynamic> toMap() => {
    'kind_order': kindOrder,
    'visible_subtypes_by_kind': visibleSubtypesByKind,
    'use_unified_multiplier': useUnifiedMultiplier,
    'unified_multiplier': unifiedMultiplier,
    'per_entry_multipliers': perEntryMultipliers,
  };

  factory ArmyDisplaySettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return ArmyDisplaySettings.defaults();
    final rawOrder = (map['kind_order'] as List?)
        ?.map((e) => e.toString())
        .where((e) => kApprovedArmyKinds.contains(e))
        .toList();
    final order = (rawOrder != null && rawOrder.isNotEmpty)
        ? rawOrder
        : List<String>.from(kApprovedArmyKinds);
    for (final k in kApprovedArmyKinds) {
      if (!order.contains(k)) order.add(k);
    }

    final rawSubs = map['visible_subtypes_by_kind'] as Map? ?? const {};
    final subs = <String, List<String>>{};
    for (final k in kApprovedArmyKinds) {
      final list = (rawSubs[k] as List?)
          ?.map((e) => e.toString())
          .where((e) => kApprovedArmySubtypes.contains(e))
          .toList();
      subs[k] = list ?? List<String>.from(kApprovedArmySubtypes);
    }

    final rawMults = map['per_entry_multipliers'] as Map? ?? const {};
    final mults = <String, Map<String, int>>{};
    rawMults.forEach((kind, subMap) {
      if (subMap is Map) {
        mults[kind.toString()] = subMap.map(
          (sk, sv) => MapEntry(sk.toString(), (sv as num?)?.toInt() ?? 1),
        );
      }
    });

    return ArmyDisplaySettings(
      kindOrder: order,
      visibleSubtypesByKind: subs,
      useUnifiedMultiplier: map['use_unified_multiplier'] != false,
      unifiedMultiplier: (map['unified_multiplier'] as num?)?.toInt() ?? 1,
      perEntryMultipliers: mults,
    );
  }
}

class ArmyPreset {
  final String id;
  final String name;
  final ArmyDisplaySettings settings;
  final DateTime createdAtUtc;

  const ArmyPreset({
    required this.id,
    required this.name,
    required this.settings,
    required this.createdAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'settings': settings.toMap(),
    'created_at_utc': createdAtUtc.toIso8601String(),
  };

  factory ArmyPreset.fromMap(Map<String, dynamic> map) => ArmyPreset(
    id: map['id']?.toString() ?? '',
    name: map['name']?.toString() ?? 'إعداد جيش',
    settings: ArmyDisplaySettings.fromMap(
      map['settings'] is Map
          ? Map<String, dynamic>.from(map['settings'] as Map)
          : null,
    ),
    createdAtUtc:
        DateTime.tryParse(map['created_at_utc']?.toString() ?? '') ??
        DateTime.now().toUtc(),
  );
}

class ArmyHistoryRow {
  final String kind;
  final String subtype;
  final double count;
  final int multiplier;
  final int total;

  const ArmyHistoryRow({
    required this.kind,
    required this.subtype,
    required this.count,
    required this.multiplier,
    required this.total,
  });

  Map<String, dynamic> toMap() => {
    'kind': kind,
    'subtype': subtype,
    'count': count,
    'multiplier': multiplier,
    'total': total,
  };

  factory ArmyHistoryRow.fromMap(Map<String, dynamic> map) => ArmyHistoryRow(
    kind: map['kind']?.toString() ?? '',
    subtype: map['subtype']?.toString() ?? '',
    count: (map['count'] as num?)?.toDouble() ?? 0.0,
    multiplier: (map['multiplier'] as num?)?.toInt() ?? 1,
    total: (map['total'] as num?)?.toInt() ?? 0,
  );
}

class ArmyHistoryEntry {
  final String id;
  final DateTime recordedAtUtc;
  final int grandTotal;
  final List<ArmyHistoryRow> rows;

  const ArmyHistoryEntry({
    required this.id,
    required this.recordedAtUtc,
    required this.grandTotal,
    required this.rows,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'recorded_at_utc': recordedAtUtc.toIso8601String(),
    'grand_total': grandTotal,
    'rows': rows.map((r) => r.toMap()).toList(),
  };

  factory ArmyHistoryEntry.fromMap(Map<String, dynamic> map) {
    final rawRows = map['rows'] as List? ?? const [];
    return ArmyHistoryEntry(
      id: map['id']?.toString() ?? '',
      recordedAtUtc:
          DateTime.tryParse(map['recorded_at_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      grandTotal: (map['grand_total'] as num?)?.toInt() ?? 0,
      rows: rawRows
          .whereType<Map>()
          .map((e) => ArmyHistoryRow.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// تنسيق الأرقام بأسلوب واضح يدعم الأرقام العشرية والكبيرة
String formatNumberReadable(num value) {
  if (value is int || value == value.roundToDouble()) {
    final s = value.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0 && s[i - 1] != '-') {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

String encodeJsonList(List<Map<String, dynamic>> list) => jsonEncode(list);
