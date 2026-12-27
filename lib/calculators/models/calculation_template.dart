import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../training_calculator_engine.dart';
import '../healing_calculator_engine.dart';

/// نوع قالب المعدل (تدريب أو علاج)
enum CalculationTemplateType { training, healing }

/// قالب معدل حساب محفوظ (لا يحفظ أرصدة الموارد أو بيانات القلعة، بل إعدادات وتكاليف الحساب فقط)
class SavedCalculationTemplate {
  final String id;
  final String name; // اسم القالب المختار من المستخدم
  final CalculationTemplateType type;
  final String troopType; // مشاة، رماة، فرسان، عربات
  final String armyTier; // مذهب، مدرع، خارق 12، خارق 11، ...
  final int referenceUnits; // عدد الجنود المرجعي (مثلاً 1000)

  // بيانات التدريب
  final TrainingCycleTime cycleTime;
  final double powerPerSoldier;
  final double discountPct;
  final TrainingResourceCosts trainingCosts;

  // بيانات العلاج
  final HealingCostPerSoldier healingCost;
  final bool isGloryWar;
  final String? warType;

  const SavedCalculationTemplate({
    required this.id,
    required this.name,
    required this.type,
    required this.troopType,
    required this.armyTier,
    this.referenceUnits = 1000,
    this.cycleTime = const TrainingCycleTime(hours: 2),
    this.powerPerSoldier = 2.0,
    this.discountPct = 0.0,
    this.trainingCosts = const TrainingResourceCosts(),
    this.healingCost = const HealingCostPerSoldier(),
    this.isGloryWar = false,
    this.warType,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'type': type.name,
    'troop_type': troopType,
    'army_tier': armyTier,
    'reference_units': referenceUnits,
    'cycle_time': {
      'days': cycleTime.days,
      'hours': cycleTime.hours,
      'minutes': cycleTime.minutes,
      'seconds': cycleTime.seconds,
    },
    'power_per_soldier': powerPerSoldier,
    'discount_pct': discountPct,
    'training_costs': trainingCosts.toMap(),
    'healing_cost': {
      'wheat': healingCost.wheat,
      'wood': healingCost.wood,
      'iron': healingCost.iron,
      'silver': healingCost.silver,
      'seconds': healingCost.seconds,
      'glory_coins': healingCost.gloryCoins,
    },
    'is_glory_war': isGloryWar,
    'war_type': warType,
  };

  factory SavedCalculationTemplate.fromMap(Map<String, dynamic> map) {
    final cycleMap = Map<String, dynamic>.from(map['cycle_time'] as Map? ?? {});
    final healMap = Map<String, dynamic>.from(
      map['healing_cost'] as Map? ?? {},
    );
    final typeStr = map['type']?.toString() ?? 'training';

    return SavedCalculationTemplate(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'قالب معدل',
      type: typeStr == 'healing'
          ? CalculationTemplateType.healing
          : CalculationTemplateType.training,
      troopType: map['troop_type'] as String? ?? 'infantry',
      armyTier: map['army_tier'] as String? ?? 'gilded',
      referenceUnits: (map['reference_units'] as num?)?.toInt() ?? 1000,
      cycleTime: TrainingCycleTime(
        days: (cycleMap['days'] as num?)?.toInt() ?? 0,
        hours: (cycleMap['hours'] as num?)?.toInt() ?? 0,
        minutes: (cycleMap['minutes'] as num?)?.toInt() ?? 0,
        seconds: (cycleMap['seconds'] as num?)?.toInt() ?? 0,
      ),
      powerPerSoldier: (map['power_per_soldier'] as num?)?.toDouble() ?? 2.0,
      discountPct: (map['discount_pct'] as num?)?.toDouble() ?? 0.0,
      trainingCosts: TrainingResourceCosts.fromMap(
        Map<String, dynamic>.from(map['training_costs'] as Map? ?? {}),
      ),
      healingCost: HealingCostPerSoldier(
        wheat: (healMap['wheat'] as num?)?.toDouble() ?? 0.0,
        wood: (healMap['wood'] as num?)?.toDouble() ?? 0.0,
        iron: (healMap['iron'] as num?)?.toDouble() ?? 0.0,
        silver: (healMap['silver'] as num?)?.toDouble() ?? 0.0,
        seconds: (healMap['seconds'] as num?)?.toDouble() ?? 0.0,
        gloryCoins: (healMap['glory_coins'] as num?)?.toDouble() ?? 0.0,
      ),
      warType: map['war_type'] as String?,
      isGloryWar: map['is_glory_war'] as bool? ?? false,
    );
  }
}

/// مستودع حفظ واسترجاع قوالب معدلات الحسابات محلياً
class CalculationTemplatesRepository {
  static const String _storageKey = 'intiqam_calculation_templates';

  Future<List<SavedCalculationTemplate>> getTemplates({
    CalculationTemplateType? filterType,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_storageKey) ?? [];
    final list = <SavedCalculationTemplate>[];

    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final template = SavedCalculationTemplate.fromMap(map);
        if (filterType == null || template.type == filterType) {
          list.add(template);
        }
      } catch (_) {}
    }
    return list;
  }

  Future<void> saveTemplate(SavedCalculationTemplate template) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getTemplates();
    final filtered = all.where((t) => t.id != template.id).toList();
    filtered.insert(0, template);

    final rawList = filtered.map((t) => jsonEncode(t.toMap())).toList();
    await prefs.setStringList(_storageKey, rawList);
  }

  Future<void> deleteTemplate(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getTemplates();
    final filtered = all.where((t) => t.id != id).toList();
    final rawList = filtered.map((t) => jsonEncode(t.toMap())).toList();
    await prefs.setStringList(_storageKey, rawList);
  }
}
