import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../training_calculator_engine.dart';

/// تعريف نوع الجندي (مشاة، رماة، فرسان، عربات)
class TroopKindDefinition {
  final String key;
  final String label;

  const TroopKindDefinition({required this.key, required this.label});
}

const List<TroopKindDefinition> kTroopKinds = [
  TroopKindDefinition(key: 'infantry', label: 'مشاة'),
  TroopKindDefinition(key: 'archers', label: 'رماة'),
  TroopKindDefinition(key: 'cavalry', label: 'فرسان'),
  TroopKindDefinition(key: 'chariots', label: 'عربات'),
];

/// تعريف رتبة الجيش (مذهب، مدرع، خارق 12، خارق 11، ومن 1 إلى 10)
class ArmyTierDefinition {
  final String key;
  final String label;
  final bool isTopTier; // هل هي ضمن الرتب الأربع الأبرز
  final bool isTrainable; // هل يمكن تدريبها مباشرة (المدرع يُحوَّل من خارق 12 بالنيزك)

  const ArmyTierDefinition({
    required this.key,
    required this.label,
    this.isTopTier = false,
    this.isTrainable = true,
  });
}

/// الرتب الأربع الأساسية أولاً بالترتيب الطبيعي، ثم الرتب من 1 إلى 10
const List<ArmyTierDefinition> kArmyTiers = [
  ArmyTierDefinition(key: 'gilded', label: 'مذهب', isTopTier: true),
  ArmyTierDefinition(
    key: 'armored',
    label: 'مدرع',
    isTopTier: true,
    isTrainable: false,
  ),
  ArmyTierDefinition(key: 'super12', label: 'خارق 12', isTopTier: true),
  ArmyTierDefinition(key: 'super11', label: 'خارق 11', isTopTier: true),
  ArmyTierDefinition(key: 'tier10', label: 'المستوى 10'),
  ArmyTierDefinition(key: 'tier9', label: 'المستوى 9'),
  ArmyTierDefinition(key: 'tier8', label: 'المستوى 8'),
  ArmyTierDefinition(key: 'tier7', label: 'المستوى 7'),
  ArmyTierDefinition(key: 'tier6', label: 'المستوى 6'),
  ArmyTierDefinition(key: 'tier5', label: 'المستوى 5'),
  ArmyTierDefinition(key: 'tier4', label: 'المستوى 4'),
  ArmyTierDefinition(key: 'tier3', label: 'المستوى 3'),
  ArmyTierDefinition(key: 'tier2', label: 'المستوى 2'),
  ArmyTierDefinition(key: 'tier1', label: 'المستوى 1'),
];

/// الرتب المتاحة للتدريب المباشر (تستثني المدرع لأنه تحويل بالنيزك)
final List<ArmyTierDefinition> kTrainableArmyTiers =
    kArmyTiers.where((t) => t.isTrainable).toList(growable: false);

/// استرجاع الاسم العربي لرتبة الجيش
String getArmyTierLabel(String key) {
  return kArmyTiers
      .firstWhere(
        (t) => t.key == key,
        orElse: () => ArmyTierDefinition(key: key, label: key),
      )
      .label;
}

/// استرجاع الاسم العربي لنوع الجندي
String getTroopKindLabel(String key) {
  return kTroopKinds
      .firstWhere(
        (t) => t.key == key,
        orElse: () => TroopKindDefinition(key: key, label: key),
      )
      .label;
}

/// نموذج مستقل لمعدل تدريب مخصص وقابل لإعادة الاستخدام والتعديل
class SavedTrainingRate {
  final String id;
  final String name;
  final String troopType; // infantry, archers, cavalry, chariots
  final String armyTier; // gilded, armored, super12, super11, tier10..tier1
  final int referenceSoldiers; // وحدة التدريب المرجعية (سعة الدورة)
  final TrainingCycleTime cycleTime; // زمن الدورة بالثواني الموحدة
  final double powerPerSoldier; // قوة الجندي الواحد
  final TrainingResourceCosts resourceCosts; // تكاليف الموارد للدورة
  final double discountPct; // نسبة التخفيض المفضلة
  final Map<String, int>
  resourceMultipliers; // مضاعفات الإدخال المحفوظة لكل مورد

  const SavedTrainingRate({
    required this.id,
    required this.name,
    required this.troopType,
    required this.armyTier,
    required this.referenceSoldiers,
    required this.cycleTime,
    required this.powerPerSoldier,
    required this.resourceCosts,
    this.discountPct = 0.0,
    this.resourceMultipliers = const {},
  });

  SavedTrainingRate copyWith({
    String? id,
    String? name,
    String? troopType,
    String? armyTier,
    int? referenceSoldiers,
    TrainingCycleTime? cycleTime,
    double? powerPerSoldier,
    TrainingResourceCosts? resourceCosts,
    double? discountPct,
    Map<String, int>? resourceMultipliers,
  }) {
    return SavedTrainingRate(
      id: id ?? this.id,
      name: name ?? this.name,
      troopType: troopType ?? this.troopType,
      armyTier: armyTier ?? this.armyTier,
      referenceSoldiers: referenceSoldiers ?? this.referenceSoldiers,
      cycleTime: cycleTime ?? this.cycleTime,
      powerPerSoldier: powerPerSoldier ?? this.powerPerSoldier,
      resourceCosts: resourceCosts ?? this.resourceCosts,
      discountPct: discountPct ?? this.discountPct,
      resourceMultipliers: resourceMultipliers ?? this.resourceMultipliers,
    );
  }

  /// زمن تدريب الجندي الواحد بالثواني
  double get secondsPerSoldier {
    if (referenceSoldiers <= 0) return 0.0;
    return cycleTime.totalSeconds / referenceSoldiers;
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'troop_type': troopType,
    'army_tier': armyTier,
    'reference_soldiers': referenceSoldiers,
    'cycle_time': {
      'days': cycleTime.days,
      'hours': cycleTime.hours,
      'minutes': cycleTime.minutes,
      'seconds': cycleTime.seconds,
    },
    'power_per_soldier': powerPerSoldier,
    'resource_costs': resourceCosts.toMap(),
    'discount_pct': discountPct,
    'resource_multipliers': resourceMultipliers,
  };

  factory SavedTrainingRate.fromMap(Map<String, dynamic> map) {
    final cycleMap = Map<String, dynamic>.from(map['cycle_time'] as Map? ?? {});
    final rawMultipliers = map['resource_multipliers'];
    final mults = <String, int>{};
    if (rawMultipliers is Map) {
      rawMultipliers.forEach((k, v) {
        if (v is num) mults[k.toString()] = v.toInt();
      });
    }

    return SavedTrainingRate(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'معدل مخصص',
      troopType: map['troop_type'] as String? ?? 'infantry',
      armyTier: map['army_tier'] as String? ?? 'gilded',
      referenceSoldiers: (map['reference_soldiers'] as num?)?.toInt() ?? 1000,
      cycleTime: TrainingCycleTime(
        days: (cycleMap['days'] as num?)?.toInt() ?? 0,
        hours: (cycleMap['hours'] as num?)?.toInt() ?? 0,
        minutes: (cycleMap['minutes'] as num?)?.toInt() ?? 0,
        seconds: (cycleMap['seconds'] as num?)?.toInt() ?? 0,
      ),
      powerPerSoldier: (map['power_per_soldier'] as num?)?.toDouble() ?? 1.0,
      resourceCosts: TrainingResourceCosts.fromMap(
        Map<String, dynamic>.from(map['resource_costs'] as Map? ?? {}),
      ),
      discountPct: (map['discount_pct'] as num?)?.toDouble() ?? 0.0,
      resourceMultipliers: mults,
    );
  }
}

/// مستودع حفظ واسترجاع معدلات التدريب محلياً للمستخدم مع العزل الآمن للحساب والمملكة
class TrainingRatesRepository {
  static const String _legacyStorageKey = 'intiqam_saved_training_rates';
  static const String _baseKey = 'saved_training_rates_v1';
  static const String _lastSelectedBaseKey = 'last_selected_training_rate_id';

  final String? scopedUserId;

  TrainingRatesRepository({this.scopedUserId});

  Future<String> _resolveKey(SharedPreferences prefs) async {
    final effectiveUserId = scopedUserId;
    if (effectiveUserId != null && effectiveUserId.isNotEmpty) {
      return 'intiqam_usr_${effectiveUserId}_$_baseKey';
    }
    return _legacyStorageKey;
  }

  Future<String> _resolveLastKey(SharedPreferences prefs) async {
    final effectiveUserId = scopedUserId;
    if (effectiveUserId != null && effectiveUserId.isNotEmpty) {
      return 'intiqam_usr_${effectiveUserId}_$_lastSelectedBaseKey';
    }
    return _lastSelectedBaseKey;
  }

  Future<List<SavedTrainingRate>> getSavedRates() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _resolveKey(prefs);
    var rawList = prefs.getStringList(key);

    // توافقية عكسية: إذا لم توجد في المفتاح المقسم، نفحص المفتاح القديم العام
    if ((rawList == null || rawList.isEmpty) && key != _legacyStorageKey) {
      rawList = prefs.getStringList(_legacyStorageKey);
    }
    rawList ??= [];

    final list = <SavedTrainingRate>[];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(SavedTrainingRate.fromMap(map));
      } catch (_) {}
    }
    return list;
  }

  Future<SavedTrainingRate?> getRateById(String id) async {
    final rates = await getSavedRates();
    try {
      return rates.firstWhere((r) => r.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveRate(SavedTrainingRate rate) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _resolveKey(prefs);
    final current = await getSavedRates();
    final filtered = current.where((r) => r.id != rate.id).toList();
    filtered.insert(0, rate);

    final toSave = filtered.map((r) => jsonEncode(r.toMap())).toList();
    await prefs.setStringList(key, toSave);
    await setLastSelectedRateId(rate.id);
  }

  Future<void> updateRate(SavedTrainingRate rate) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _resolveKey(prefs);
    final current = await getSavedRates();
    final index = current.indexWhere((r) => r.id == rate.id);

    if (index >= 0) {
      current[index] = rate;
    } else {
      current.insert(0, rate);
    }

    final toSave = current.map((r) => jsonEncode(r.toMap())).toList();
    await prefs.setStringList(key, toSave);
    await setLastSelectedRateId(rate.id);
  }

  Future<void> deleteRate(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _resolveKey(prefs);
    final current = await getSavedRates();
    final filtered = current.where((r) => r.id != id).toList();
    final toSave = filtered.map((r) => jsonEncode(r.toMap())).toList();
    await prefs.setStringList(key, toSave);

    final lastId = await getLastSelectedRateId();
    if (lastId == id) {
      final lastKey = await _resolveLastKey(prefs);
      await prefs.remove(lastKey);
    }
  }

  Future<void> setLastSelectedRateId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final lastKey = await _resolveLastKey(prefs);
    if (id.trim().isEmpty) {
      await prefs.remove(lastKey);
    } else {
      await prefs.setString(lastKey, id.trim());
    }
  }

  Future<String?> getLastSelectedRateId() async {
    final prefs = await SharedPreferences.getInstance();
    final lastKey = await _resolveLastKey(prefs);
    final val = prefs.getString(lastKey);
    return (val == null || val.trim().isEmpty) ? null : val.trim();
  }
}

/// نموذج مستقل لمعدل علاج محفوظ ومفصول عن شاشة الحساب (يدعم الحرب، نوع/رتبة الجيش، العدد المرجعي، والإصدار)
class SavedHealingRate {
  final String id;
  final String name;
  final String warType;
  final String troopType;
  final String armyTier;
  final int referenceSoldiers;
  final double wheat;
  final double wood;
  final double iron;
  final double silver;
  final double speedupSeconds;
  final double gloryCoins;
  final int version;
  final DateTime updatedAtUtc;

  SavedHealingRate({
    required this.id,
    required this.name,
    required this.warType,
    this.troopType = 'infantry',
    this.armyTier = 'gilded',
    this.referenceSoldiers = 1,
    this.wheat = 0,
    this.wood = 0,
    this.iron = 0,
    this.silver = 0,
    this.speedupSeconds = 0,
    this.gloryCoins = 0,
    this.version = 1,
    DateTime? updatedAtUtc,
  }) : updatedAtUtc = (updatedAtUtc ?? DateTime.now()).toUtc();

  double get unitWheat => referenceSoldiers > 0 ? wheat / referenceSoldiers : wheat;
  double get unitWood => referenceSoldiers > 0 ? wood / referenceSoldiers : wood;
  double get unitIron => referenceSoldiers > 0 ? iron / referenceSoldiers : iron;
  double get unitSilver => referenceSoldiers > 0 ? silver / referenceSoldiers : silver;
  double get unitSeconds =>
      referenceSoldiers > 0 ? speedupSeconds / referenceSoldiers : speedupSeconds;
  double get unitGloryCoins =>
      referenceSoldiers > 0 ? gloryCoins / referenceSoldiers : gloryCoins;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'war_type': warType,
    'troop_type': troopType,
    'army_tier': armyTier,
    'reference_soldiers': referenceSoldiers,
    'wheat': wheat,
    'wood': wood,
    'iron': iron,
    'silver': silver,
    'speedup_seconds': speedupSeconds,
    'glory_coins': gloryCoins,
    'version': version,
    'updated_at_utc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory SavedHealingRate.fromMap(Map<String, dynamic> map) {
    return SavedHealingRate(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'معدل علاج',
      warType: map['war_type']?.toString() ?? 'legendary',
      troopType: map['troop_type']?.toString() ?? 'infantry',
      armyTier: map['army_tier']?.toString() ?? 'gilded',
      referenceSoldiers: (map['reference_soldiers'] as num?)?.toInt() ?? 1,
      wheat: (map['wheat'] as num?)?.toDouble() ?? 0,
      wood: (map['wood'] as num?)?.toDouble() ?? 0,
      iron: (map['iron'] as num?)?.toDouble() ?? 0,
      silver: (map['silver'] as num?)?.toDouble() ?? 0,
      speedupSeconds: (map['speedup_seconds'] as num?)?.toDouble() ?? 0,
      gloryCoins: (map['glory_coins'] as num?)?.toDouble() ?? 0,
      version: (map['version'] as num?)?.toInt() ?? 1,
      updatedAtUtc:
          DateTime.tryParse(map['updated_at_utc']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}

/// مستودع معدلات العلاج المحفوظة (مستقل عن معدلات التدريب)
class HealingRatesRepository {
  static const _storageKey = 'saved_healing_rates_v1';

  Future<List<SavedHealingRate>> getSavedRates() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_storageKey) ?? const [];
    return list
        .map((raw) {
          try {
            return SavedHealingRate.fromMap(
              jsonDecode(raw) as Map<String, dynamic>,
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<SavedHealingRate>()
        .toList();
  }

  Future<void> saveRate(SavedHealingRate rate) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getSavedRates();
    final existingIdx = current.indexWhere((r) => r.id == rate.id);
    if (existingIdx >= 0) {
      final prev = current[existingIdx];
      current[existingIdx] = SavedHealingRate(
        id: rate.id,
        name: rate.name,
        warType: rate.warType,
        troopType: rate.troopType,
        armyTier: rate.armyTier,
        referenceSoldiers: rate.referenceSoldiers,
        wheat: rate.wheat,
        wood: rate.wood,
        iron: rate.iron,
        silver: rate.silver,
        speedupSeconds: rate.speedupSeconds,
        gloryCoins: rate.gloryCoins,
        version: prev.version + 1,
      );
    } else {
      current.insert(0, rate);
    }
    await prefs.setStringList(
      _storageKey,
      current.map((r) => jsonEncode(r.toMap())).toList(),
    );
  }

  Future<void> deleteRate(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getSavedRates();
    current.removeWhere((r) => r.id == id);
    await prefs.setStringList(
      _storageKey,
      current.map((r) => jsonEncode(r.toMap())).toList(),
    );
  }
}
