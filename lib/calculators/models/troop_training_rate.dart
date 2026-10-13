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

  const ArmyTierDefinition({
    required this.key,
    required this.label,
    this.isTopTier = false,
  });
}

/// الرتب الأربع الأساسية أولاً بالترتيب الطبيعي، ثم الرتب من 1 إلى 10
const List<ArmyTierDefinition> kArmyTiers = [
  ArmyTierDefinition(key: 'gilded', label: 'مذهب', isTopTier: true),
  ArmyTierDefinition(key: 'armored', label: 'مدرع', isTopTier: true),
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

/// مستودع حفظ واسترجاع معدلات التدريب محلياً للمستخدم
class TrainingRatesRepository {
  static const String _storageKey = 'intiqam_saved_training_rates';

  Future<List<SavedTrainingRate>> getSavedRates() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_storageKey) ?? [];
    final list = <SavedTrainingRate>[];

    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(SavedTrainingRate.fromMap(map));
      } catch (_) {}
    }
    return list;
  }

  Future<void> saveRate(SavedTrainingRate rate) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getSavedRates();
    final filtered = current.where((r) => r.id != rate.id).toList();
    filtered.insert(0, rate);

    final toSave = filtered.map((r) => jsonEncode(r.toMap())).toList();
    await prefs.setStringList(_storageKey, toSave);
  }

  Future<void> deleteRate(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getSavedRates();
    final filtered = current.where((r) => r.id != id).toList();
    final toSave = filtered.map((r) => jsonEncode(r.toMap())).toList();
    await prefs.setStringList(_storageKey, toSave);
  }
}
