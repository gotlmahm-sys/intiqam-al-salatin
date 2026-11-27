import 'war_models.dart';

/// حالات اعتماد قواعد الحرب التكتيكية
enum RuleStatus {
  confirmed, // قاعدة مؤكدة ومعتمدة
  needsDefinition, // قاعدة تحتاج إلى تحديد من المالك / المستخدم
  customized, // قاعدة مخصصة لإعدادات هذه المعركة
}

extension RuleStatusExt on RuleStatus {
  String get label {
    switch (this) {
      case RuleStatus.confirmed:
        return 'قاعدة معتمدة';
      case RuleStatus.needsDefinition:
        return 'قاعدة تحتاج إلى تحديد';
      case RuleStatus.customized:
        return 'إعداد مخصص';
    }
  }
}

/// أنواع الحروب الثمانية المعتمدة في لعبة «انتقام السلاطين»
enum WarCategory {
  kingdomWar, // حرب الممالك
  cloudWar, // حرب السحاب
  mythicalWar, // الحرب الأسطورية
  gloryWar, // حرب المجد
  palaceWar, // حرب القصر
  mysteriousDesert, // الصحراء الغامضة
  pyramidWar, // الهرم
  relicsWar, // الآثار
}

extension WarCategoryExt on WarCategory {
  String get label {
    switch (this) {
      case WarCategory.kingdomWar:
        return 'حرب الممالك';
      case WarCategory.cloudWar:
        return 'حرب السحاب';
      case WarCategory.mythicalWar:
        return 'الحرب الأسطورية';
      case WarCategory.gloryWar:
        return 'حرب المجد';
      case WarCategory.palaceWar:
        return 'حرب القصر';
      case WarCategory.mysteriousDesert:
        return 'الصحراء الغامضة';
      case WarCategory.pyramidWar:
        return 'الهرم';
      case WarCategory.relicsWar:
        return 'الآثار';
    }
  }

  String get description {
    switch (this) {
      case WarCategory.kingdomWar:
        return 'المعركة الدورية الكبرى بين الممالك، تعتمد على الحشود والمنارات واستهلاك التسريعات والموارد.';
      case WarCategory.cloudWar:
        return 'حرب خادم السحاب الاستراتيجية ذات الجولات السريعة والتكتيكات العابرة للممالك.';
      case WarCategory.mythicalWar:
        return 'المواجهة الأسطورية ذات التكليفات الخاصة والحشود المشتركة.';
      case WarCategory.gloryWar:
        return 'حرب المجد الخاصة بنقاط المجد وعملات العلاج المخصصة.';
      case WarCategory.palaceWar:
        return 'معركة السيطرة على القصر الملكي، تنقسم إلى كتائب هجوم القصر وكتائب الدفاع عنه.';
      case WarCategory.mysteriousDesert:
        return 'حرب خريطة الصحراء الغامضة (قواعد الاستهلاك والمعدلات تحتاج إلى تحديد).';
      case WarCategory.pyramidWar:
        return 'حرب أهداف الهرم والآثار الخاصة (قواعد العلاج والاستهلاك تحتاج إلى تحديد).';
      case WarCategory.relicsWar:
        return 'معركة حماية واسترداد الآثار التكتيكية (قواعد النقاط تحتاج إلى تحديد).';
    }
  }

  /// نوع العلاج الافتراضي للنوع
  WarType get defaultHealingMode {
    switch (this) {
      case WarCategory.gloryWar:
        return WarType.speedupsAndCoins;
      case WarCategory.palaceWar:
        return WarType.speedupsAndResources;
      case WarCategory.kingdomWar:
        return WarType.speedupsAndResources;
      case WarCategory.cloudWar:
        return WarType.speedupsOnly;
      case WarCategory.mythicalWar:
        return WarType.speedupsAndResources;
      case WarCategory.mysteriousDesert:
      case WarCategory.pyramidWar:
      case WarCategory.relicsWar:
        return WarType.speedupsOnly;
    }
  }

  /// هل تدعم مهام القصر (هجوم ودفاع)؟
  bool get allowsPalaceAttackDefense =>
      this == WarCategory.palaceWar || this == WarCategory.kingdomWar;

  /// هل تدعم المباني التكتيكية الرسمية (منارات، عروش، أسود)؟
  bool get supportsBuildings =>
      this == WarCategory.palaceWar ||
      this == WarCategory.kingdomWar ||
      this == WarCategory.mythicalWar;
}

/// قواعد وإعدادات نوع الحرب القابلة للتهيئة (WarCategoryRuleConfig)
class WarCategoryRuleConfig {
  final WarCategory category;
  final RuleStatus ruleStatus;
  final WarType defaultWarType;
  final bool allowsPalaceAttackDefense;
  final bool supportsBuildings;
  final bool isFixedArmyMode;
  final int? fixedArmyCap;
  final bool separatePermanentArmy; // فصل خسائر الحرب عن الجيش الدائم
  final List<String> requiredFields;
  final String notes;

  const WarCategoryRuleConfig({
    required this.category,
    this.ruleStatus = RuleStatus.confirmed,
    required this.defaultWarType,
    this.allowsPalaceAttackDefense = false,
    this.supportsBuildings = false,
    this.isFixedArmyMode = false,
    this.fixedArmyCap,
    this.separatePermanentArmy = true,
    this.requiredFields = const [
      'army_lost',
      'army_healed',
      'speedups',
      'resources',
    ],
    this.notes = '',
  });

  /// إنشاء إعداد قياسي لنوع الحرب
  factory WarCategoryRuleConfig.defaultFor(WarCategory category) {
    switch (category) {
      case WarCategory.kingdomWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.kingdomWar,
          ruleStatus: RuleStatus.confirmed,
          defaultWarType: WarType.speedupsAndResources,
          allowsPalaceAttackDefense: true,
          supportsBuildings: true,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups', 'resources'],
          notes: 'حرب الممالك الدورية: تدعم هجوم/دفاع القصر والمنارات وسجل الاستهلاك.',
        );

      case WarCategory.palaceWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.palaceWar,
          ruleStatus: RuleStatus.confirmed,
          defaultWarType: WarType.speedupsAndResources,
          allowsPalaceAttackDefense: true,
          supportsBuildings: true,
          separatePermanentArmy: true,
          requiredFields: [
            'army_lost',
            'army_healed',
            'speedups',
            'coins',
            'resources',
          ],
          notes: 'حرب القصر: تقسيم اللاعبين إلى قصر هجوم وقصر دفاع ومنسقين متخصصين.',
        );

      case WarCategory.cloudWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.cloudWar,
          ruleStatus: RuleStatus.confirmed,
          defaultWarType: WarType.speedupsOnly,
          allowsPalaceAttackDefense: false,
          supportsBuildings: false,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups'],
          notes: 'حرب السحاب: جولات مكثفة سريعة تعتمد على التسريعات.',
        );

      case WarCategory.gloryWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.gloryWar,
          ruleStatus: RuleStatus.confirmed,
          defaultWarType: WarType.speedupsAndCoins,
          allowsPalaceAttackDefense: false,
          supportsBuildings: false,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups', 'coins'],
          notes: 'حرب المجد: علاج التسريعات مقروناً بعملات المجد الخاصة.',
        );

      case WarCategory.mythicalWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.mythicalWar,
          ruleStatus: RuleStatus.confirmed,
          defaultWarType: WarType.speedupsAndResources,
          allowsPalaceAttackDefense: true,
          supportsBuildings: true,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups', 'resources'],
          notes: 'الحرب الأسطورية: مهام كبرى مشتركة.',
        );

      case WarCategory.mysteriousDesert:
        return const WarCategoryRuleConfig(
          category: WarCategory.mysteriousDesert,
          ruleStatus: RuleStatus.needsDefinition,
          defaultWarType: WarType.speedupsOnly,
          allowsPalaceAttackDefense: false,
          supportsBuildings: true,
          isFixedArmyMode: true,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups'],
          notes: 'قاعدة الصحراء الغامضة تحتاج إلى تحديد معدلات الاستهلاك والخرائط من المالك.',
        );

      case WarCategory.pyramidWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.pyramidWar,
          ruleStatus: RuleStatus.needsDefinition,
          defaultWarType: WarType.speedupsOnly,
          allowsPalaceAttackDefense: false,
          supportsBuildings: true,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups'],
          notes: 'قاعدة الهرم تحتاج إلى تحديد جداول النقاط وشروط الاستهلاك.',
        );

      case WarCategory.relicsWar:
        return const WarCategoryRuleConfig(
          category: WarCategory.relicsWar,
          ruleStatus: RuleStatus.needsDefinition,
          defaultWarType: WarType.speedupsOnly,
          allowsPalaceAttackDefense: false,
          supportsBuildings: true,
          separatePermanentArmy: true,
          requiredFields: ['army_lost', 'army_healed', 'speedups'],
          notes: 'قاعدة الآثار تحتاج إلى تحديد جداول حماية المعالم.',
        );
    }
  }

  Map<String, dynamic> toMap() => {
    'category': category.name,
    'rule_status': ruleStatus.name,
    'default_war_type': defaultWarType.name,
    'allows_palace_attack_defense': allowsPalaceAttackDefense,
    'supports_buildings': supportsBuildings,
    'is_fixed_army_mode': isFixedArmyMode,
    'fixed_army_cap': fixedArmyCap,
    'separate_permanent_army': separatePermanentArmy,
    'required_fields': requiredFields,
    'notes': notes,
  };

  factory WarCategoryRuleConfig.fromMap(Map<String, dynamic> map) {
    final cat = WarCategory.values.firstWhere(
      (c) => c.name == map['category'],
      orElse: () => WarCategory.kingdomWar,
    );
    final def = WarCategoryRuleConfig.defaultFor(cat);

    return WarCategoryRuleConfig(
      category: cat,
      ruleStatus: RuleStatus.values.firstWhere(
        (s) => s.name == map['rule_status'],
        orElse: () => def.ruleStatus,
      ),
      defaultWarType: WarType.values.firstWhere(
        (t) => t.name == map['default_war_type'],
        orElse: () => def.defaultWarType,
      ),
      allowsPalaceAttackDefense:
          map['allows_palace_attack_defense'] as bool? ??
          def.allowsPalaceAttackDefense,
      supportsBuildings:
          map['supports_buildings'] as bool? ?? def.supportsBuildings,
      isFixedArmyMode:
          map['is_fixed_army_mode'] as bool? ?? def.isFixedArmyMode,
      fixedArmyCap: (map['fixed_army_cap'] as num?)?.toInt(),
      separatePermanentArmy:
          map['separate_permanent_army'] as bool? ?? def.separatePermanentArmy,
      requiredFields:
          (map['required_fields'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          def.requiredFields,
      notes: map['notes']?.toString() ?? def.notes,
    );
  }
}

/// مساعد قواعد تصنيفات وأنواع الحروب
class WarCategoryRules {
  /// جلب الإعداد القياسي لتصنيف الحرب
  static WarCategoryRuleConfig getConfig(WarCategory category) {
    return WarCategoryRuleConfig.defaultFor(category);
  }

  /// هل القاعدة معتمدة ومؤكدة بالكامل أم تحتاج إلى تحديد؟
  static bool isRuleConfirmed(WarCategory category) {
    return getConfig(category).ruleStatus == RuleStatus.confirmed;
  }

  /// تسمية الحقل بالعربية
  static String fieldLabel(String key) {
    switch (key) {
      case 'army_lost':
        return 'الجيش المفقود';
      case 'army_healed':
        return 'الجيش المعالج';
      case 'army_added':
        return 'الجيش المضاف';
      case 'speedups':
        return 'التسريعات';
      case 'coins':
        return 'العملات';
      case 'resources':
        return 'الموارد';
      default:
        return key;
    }
  }
}
