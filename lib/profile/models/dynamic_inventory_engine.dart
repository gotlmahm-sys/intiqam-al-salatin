/// نطاق استخدام التسريع (عام / مقيد بنوع حرب / تطوير)
enum SpeedupScope {
  general,
  warRestricted,
  evolution,
}

/// المجال المرتبط بعنصر الحقيبة
enum InventoryDomainLink {
  general,
  heroes,
  eagle,
  pets,
  weapons,
  cards,
}

/// أنواع عناصر الحقيبة المعتمدة في المحرك الديناميكي (قابلة للتوسع دون كود مكرر)
enum DynamicInventoryEntryType {
  directCount,
  numericTiers,
  durationTiers,
  percentageSpeedups,
  optionalBoxes,
  multiContentBoxes,
}

/// فئة فرعية لعنصر حقيبة (مثل: فئة 50 ذهب، درع 8 ساعات، تسريع 50%)
class DynamicInventoryTierDef {
  final String tierKey;
  final String labelArabic;
  final double? unitValue;
  final int? durationSeconds;
  final int displayOrder;
  final bool isEnabled;

  const DynamicInventoryTierDef({
    required this.tierKey,
    required this.labelArabic,
    this.unitValue,
    this.durationSeconds,
    this.displayOrder = 0,
    this.isEnabled = true,
  });

  Map<String, dynamic> toMap() => {
    'tier_key': tierKey,
    'label_arabic': labelArabic,
    'unit_value': unitValue,
    'duration_seconds': durationSeconds,
    'display_order': displayOrder,
    'is_enabled': isEnabled,
  };

  factory DynamicInventoryTierDef.fromMap(Map<String, dynamic> map) =>
      DynamicInventoryTierDef(
        tierKey: map['tier_key']?.toString() ?? '',
        labelArabic: map['label_arabic']?.toString() ?? '',
        unitValue: (map['unit_value'] as num?)?.toDouble(),
        durationSeconds: (map['duration_seconds'] as num?)?.toInt(),
        displayOrder: (map['display_order'] as num?)?.toInt() ?? 0,
        isEnabled: map['is_enabled'] as bool? ?? true,
      );
}

/// تعريف عنصر حقيبة موحد يديره Owner ويمكن توسيعه دون إنشاء شاشة لكل عنصر
class DynamicInventoryItemDef {
  final String itemKey;
  final String titleArabic;
  final String groupArabic;
  final DynamicInventoryEntryType entryType;
  final String unitArabic;
  final List<DynamicInventoryTierDef> tiers;
  final bool isEnabled;
  final int displayOrder;
  final bool calculatorLinked;
  final SpeedupScope speedupScope;
  final List<String> allowedWarTypes;
  final InventoryDomainLink domainLink;

  const DynamicInventoryItemDef({
    required this.itemKey,
    required this.titleArabic,
    required this.groupArabic,
    required this.entryType,
    this.unitArabic = 'قطعة',
    this.tiers = const [],
    this.isEnabled = true,
    this.displayOrder = 0,
    this.calculatorLinked = false,
    this.speedupScope = SpeedupScope.general,
    this.allowedWarTypes = const [],
    this.domainLink = InventoryDomainLink.general,
  });

  /// التحقق من أهلية التسريع المقيد لحرب معينة (لا يدخل في حرب غير متوافقة)
  bool isEligibleForWar(String? warTypeKey) {
    if (speedupScope == SpeedupScope.general) return true;
    if (speedupScope == SpeedupScope.evolution) return false;
    if (warTypeKey == null || allowedWarTypes.isEmpty) return false;
    return allowedWarTypes.contains(warTypeKey);
  }

  bool hasTier(String tierKey) => tiers.any((t) => t.tierKey == tierKey);

  Map<String, dynamic> toMap() => {
    'item_key': itemKey,
    'title_arabic': titleArabic,
    'group_arabic': groupArabic,
    'entry_type': entryType.name,
    'unit_arabic': unitArabic,
    'tiers': tiers.map((t) => t.toMap()).toList(),
    'is_enabled': isEnabled,
    'display_order': displayOrder,
    'calculator_linked': calculatorLinked,
  };
}

/// سجل إدخال اللاعب لعنصر حقيبة معين:
/// - يحفظ تفاصيل الفئات والأعداد كما هي (لا يستبدلها بالإجمالي)
/// - يفصل بين الإخفاء البصري (hiddenTierKeys) وبين الاستبعاد الصريح من الحساب (excludedTierKeys)
class PlayerDynamicInventoryRecord {
  final String itemKey;
  final int? directCount;
  final Map<String, int?> tierCounts;
  final Set<String> hiddenTierKeys;
  final Set<String> excludedFromCalculationKeys;

  const PlayerDynamicInventoryRecord({
    required this.itemKey,
    this.directCount,
    this.tierCounts = const {},
    this.hiddenTierKeys = const {},
    this.excludedFromCalculationKeys = const {},
  });

  /// حساب الإجمالي بناءً على الفئات المفعلة غير المستبعدة من الحساب
  /// ملاحظة: الإخفاء البصري لا يستبعد المخزون من الحساب!
  double? computeTotalValue(DynamicInventoryItemDef def) {
    if (def.entryType == DynamicInventoryEntryType.directCount) {
      return directCount?.toDouble();
    }
    if (def.entryType == DynamicInventoryEntryType.percentageSpeedups ||
        def.entryType == DynamicInventoryEntryType.durationTiers) {
      // التسريعات النسبية والمدد الزمنية للحماية تُحفظ كأعداد فئات مستقلة ولا تُدمج كقيمة زمنية واحدة
      return null;
    }
    var hasAny = false;
    var sum = 0.0;
    for (final tier in def.tiers) {
      if (excludedFromCalculationKeys.contains(tier.tierKey)) continue;
      final count = tierCounts[tier.tierKey];
      if (count != null) {
        hasAny = true;
        sum += count * (tier.unitValue ?? 1.0);
      }
    }
    return hasAny ? sum : null;
  }

  /// إجمالي عدد القطع لفئات التسريع النسبي أو الحماية دون دمج المدد
  int? computeTotalCount(DynamicInventoryItemDef def) {
    if (def.entryType == DynamicInventoryEntryType.directCount) {
      return directCount;
    }
    var hasAny = false;
    var total = 0;
    for (final tier in def.tiers) {
      if (excludedFromCalculationKeys.contains(tier.tierKey)) continue;
      final count = tierCounts[tier.tierKey];
      if (count != null) {
        hasAny = true;
        total += count;
      }
    }
    return hasAny ? total : null;
  }
}

/// التعريفات المبدئية المعتمدة لعناصر الحقيبة الديناميكية (تُحترم الفئات المؤكدة ولا تُخترع قيم غير مؤكدة)
const List<DynamicInventoryItemDef> kDefaultDynamicInventoryItems = [
  DynamicInventoryItemDef(
    itemKey: 'gold_tiers',
    titleArabic: 'الذهب (فئات الحقيبة)',
    groupArabic: 'الذهب والموارد',
    entryType: DynamicInventoryEntryType.numericTiers,
    unitArabic: 'ذهب',
    tiers: [
      DynamicInventoryTierDef(tierKey: 'gold_50', labelArabic: 'فئة 50 ذهب', unitValue: 50, displayOrder: 1),
      DynamicInventoryTierDef(tierKey: 'gold_100', labelArabic: 'فئة 100 ذهب', unitValue: 100, displayOrder: 2),
      DynamicInventoryTierDef(tierKey: 'gold_500', labelArabic: 'فئة 500 ذهب', unitValue: 500, displayOrder: 3),
      DynamicInventoryTierDef(tierKey: 'gold_1000', labelArabic: 'فئة 1000 ذهب', unitValue: 1000, displayOrder: 4),
    ],
  ),
  DynamicInventoryItemDef(
    itemKey: 'march_speedups_pct',
    titleArabic: 'تسريعات المسيرة النسبية',
    groupArabic: 'المسيرات والتنقل',
    entryType: DynamicInventoryEntryType.percentageSpeedups,
    unitArabic: 'تسريع',
    calculatorLinked: true,
    tiers: [
      DynamicInventoryTierDef(tierKey: 'march_25', labelArabic: 'تسريع مسيرة 25%', displayOrder: 1),
      DynamicInventoryTierDef(tierKey: 'march_50', labelArabic: 'تسريع مسيرة 50%', displayOrder: 2),
    ],
  ),
  DynamicInventoryItemDef(
    itemKey: 'protection_shields',
    titleArabic: 'درع الحماية (فئات زمنية)',
    groupArabic: 'الحماية والتجسس',
    entryType: DynamicInventoryEntryType.durationTiers,
    unitArabic: 'درع',
    tiers: [
      DynamicInventoryTierDef(tierKey: 'shield_8h', labelArabic: 'درع 8 ساعات', durationSeconds: 28800, displayOrder: 1),
      DynamicInventoryTierDef(tierKey: 'shield_24h', labelArabic: 'درع 24 ساعة', durationSeconds: 86400, displayOrder: 2),
      DynamicInventoryTierDef(tierKey: 'shield_3d', labelArabic: 'درع 3 أيام', durationSeconds: 259200, displayOrder: 3),
    ],
  ),
  DynamicInventoryItemDef(
    itemKey: 'anti_spy_items',
    titleArabic: 'مضاد التجسس (فئات زمنية)',
    groupArabic: 'الحماية والتجسس',
    entryType: DynamicInventoryEntryType.durationTiers,
    unitArabic: 'بطاقة',
    tiers: [
      DynamicInventoryTierDef(tierKey: 'antispy_1d', labelArabic: 'مضاد تجسس يوم', durationSeconds: 86400, displayOrder: 1),
      DynamicInventoryTierDef(tierKey: 'antispy_7d', labelArabic: 'مضاد تجسس أسبوع', durationSeconds: 604800, displayOrder: 2),
      DynamicInventoryTierDef(tierKey: 'antispy_30d', labelArabic: 'مضاد تجسس شهر', durationSeconds: 2592000, displayOrder: 3),
    ],
  ),
];
