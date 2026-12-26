/// أنواع الحقول الآمنة المعتمدة لبيانات اللاعب (تمنع إدخال SQL أو كود تنفيذي)
enum SafePlayerFieldType { number, text, date, select, boolean }

/// تعريف حقل قابل للتوسع داخل فئة بيانات اللاعب
class InventoryFieldSpec {
  final String key;
  final String labelArabic;
  final SafePlayerFieldType fieldType;
  final bool isRequired;
  final num? minValue;
  final num? maxValue;
  final String? unit;
  final int displayOrder;
  final bool isEnabled;
  final List<String> visibleToRoles;
  final List<String> selectOptions;

  const InventoryFieldSpec({
    required this.key,
    required this.labelArabic,
    this.fieldType = SafePlayerFieldType.number,
    this.isRequired = false,
    this.minValue,
    this.maxValue,
    this.unit,
    this.displayOrder = 0,
    this.isEnabled = true,
    this.visibleToRoles = const ['player', 'coordinator', 'kingdom_owner'],
    this.selectOptions = const [],
  });

  /// التحقق الآمن من قيمة الحقل (يميز null عن 0 ولا يسمح بأكواد أو SQL)
  String? validateValue(dynamic value) {
    if (value == null) {
      return isRequired ? 'الحقل ($labelArabic) مطلوب.' : null;
    }
    if (fieldType == SafePlayerFieldType.number) {
      if (value is! num) return 'يجب أن تكون القيمة رقماً.';
      if (minValue != null && value < minValue!) {
        return 'القيمة أقل من الحد الأدنى ($minValue).';
      }
      if (maxValue != null && value > maxValue!) {
        return 'القيمة تتجاوز الحد الأقصى ($maxValue).';
      }
    } else if (fieldType == SafePlayerFieldType.select &&
        selectOptions.isNotEmpty &&
        !selectOptions.contains(value.toString())) {
      return 'الخيار غير معتمد.';
    }
    return null;
  }
}

/// فئات الحقيبة والمخزون الـ 22 المعتمدة في المرحلة الثالثة (قابلة للتوسع دون تعديل الكود)
/// - كل قيمة اختيارية (`int?`)؛ لا تُحوّل القيمة غير المدخلة إلى صفر.
/// - التفاصيل غير المحسومة (أسماء الأبطال، محتويات الصناديق الدقيقة) تبقى معلقة دون اختراع.
class InventoryCategorySpec {
  final String key;
  final String titleArabic;
  final String groupArabic;
  final bool pendingDetails;
  final int displayOrder;
  final bool isEnabled;
  final List<String> visibleToRoles;
  final List<InventoryFieldSpec> fields;

  const InventoryCategorySpec({
    required this.key,
    required this.titleArabic,
    required this.groupArabic,
    this.pendingDetails = false,
    this.displayOrder = 0,
    this.isEnabled = true,
    this.visibleToRoles = const ['player', 'coordinator', 'kingdom_owner'],
    this.fields = const [],
  });
}

const List<InventoryCategorySpec> kApprovedInventoryCategories = [
  InventoryCategorySpec(
    key: 'marches_50_25_cloud_desert',
    titleArabic: 'مسيرات 50% و25% والسحاب والصحراء',
    groupArabic: 'المسيرات والتنقل',
  ),
  InventoryCategorySpec(
    key: 'scrolls_and_teleports',
    titleArabic: 'اللفافات ووسائل النقل المتقدمة والعشوائية',
    groupArabic: 'المسيرات والتنقل',
  ),
  InventoryCategorySpec(
    key: 'stamina_tiers',
    titleArabic: 'الطاقة (فئات 10 و50 و100 وغيرها)',
    groupArabic: 'الطاقة والخبرة',
  ),
  InventoryCategorySpec(
    key: 'hero_leadership_points',
    titleArabic: 'نقاط قيادة الأبطال (×1000 / ×500)',
    groupArabic: 'الأبطال والأمير',
  ),
  InventoryCategorySpec(
    key: 'hero_specialty_exp',
    titleArabic: 'خبرة تخصص البطل',
    groupArabic: 'الأبطال والأمير',
  ),
  InventoryCategorySpec(
    key: 'prison_keys',
    titleArabic: 'مفاتيح السجن',
    groupArabic: 'متنوعات القلعة',
  ),
  InventoryCategorySpec(
    key: 'prince_exp_tiers',
    titleArabic: 'خبرة الأمير (1000 / 5000 / 100000)',
    groupArabic: 'الأبطال والأمير',
  ),
  InventoryCategorySpec(
    key: 'vip_and_super_vip',
    titleArabic: 'VIP العادي وSuper VIP (1 Super = 3 VIP)',
    groupArabic: 'الأبطال والأمير',
  ),
  InventoryCategorySpec(
    key: 'pet_exp_tiers',
    titleArabic: 'خبرة الحيوان',
    groupArabic: 'الطاقة والخبرة',
  ),
  InventoryCategorySpec(
    key: 'medals_drops_hero_tears',
    titleArabic: 'الأوسمة وقطرات القصر والممالك ودموع الأبطال (50 دمعة = 1 قطرة)',
    groupArabic: 'الأوسمة والقطرات',
  ),
  InventoryCategorySpec(
    key: 'medals_hero_star_coat_chests',
    titleArabic: 'صناديق الأوسمة والقهرمان والنجوم واختيار الكوت',
    groupArabic: 'الصناديق',
    pendingDetails: true,
  ),
  InventoryCategorySpec(
    key: 'titan_lamp_magic_legendary_chests',
    titleArabic: 'صناديق مصباح المارد والمصباح السحري والتطوير والوحش الأسطوري',
    groupArabic: 'الصناديق',
    pendingDetails: true,
  ),
  InventoryCategorySpec(
    key: 'enhancement_essence',
    titleArabic: 'جوهر التقوية',
    groupArabic: 'مواد التطوير',
  ),
  InventoryCategorySpec(
    key: 'bag_gold_separate',
    titleArabic: 'ذهب الحقيبة (مفصول عن ذهب القلعة)',
    groupArabic: 'متنوعات القلعة',
  ),
  InventoryCategorySpec(
    key: 'fruit_decree_decor_coupons',
    titleArabic: 'فاكهة الحياة ومرسوم المعركة وكوبونات الزينات النادرة والمجانية',
    groupArabic: 'الزينات والمراسيم',
  ),
  InventoryCategorySpec(
    key: 'decorations_castle_and_march',
    titleArabic: 'الزينات (المؤقتة/اليومية/الأسبوعية/الشهرية/الدائمة — قلعة ومسيرة)',
    groupArabic: 'الزينات والمراسيم',
  ),
  InventoryCategorySpec(
    key: 'royal_coins_and_pigeon',
    titleArabic: 'العملات السلطانية والزاجل',
    groupArabic: 'متنوعات القلعة',
  ),
  InventoryCategorySpec(
    key: 'hero_ratios_bark_pet_hunt',
    titleArabic: 'نسب البطل وجوهر البارك والعملات الحيوانية ونقاط الصيد',
    groupArabic: 'البارك والتطوير',
  ),
  InventoryCategorySpec(
    key: 'flame_ember_essence_star_hero',
    titleArabic: 'جمرة اللهب وجوهر اللهب والنجم والقهرمان',
    groupArabic: 'مواد التطوير',
  ),
  InventoryCategorySpec(
    key: 'general_development_materials',
    titleArabic: 'مواد التطوير العامة (ترتبط بجداول التطوير)',
    groupArabic: 'مواد التطوير',
    pendingDetails: true,
  ),
  InventoryCategorySpec(
    key: 'march_boosts_50_35_25',
    titleArabic: 'تعزيزات المسيرة (50% / 35% / 25%)',
    groupArabic: 'المسيرات والتنقل',
  ),
  InventoryCategorySpec(
    key: 'combat_buffs_and_guide',
    titleArabic: 'مكافآت الدفاع والهجوم والصحة والدليل وصناديق تطوير مصباح المارد',
    groupArabic: 'المسيرات والتنقل',
  ),
];

/// نموذج مخزون الحقيبة الاختياري مع قواعد التحويل المعتمدة
class PlayerInventoryCatalog {
  final Map<String, int?> quantities;
  final int? regularVipCount;
  final int? superVipCount;
  final int? heroTearsCount;
  final int? kingdomDropsCount;
  final int? palaceDropsCount;
  final int? regularMedalsCount;
  final int? advancedMedalsCount;
  final int? legendaryPiecesCount;
  final int? ssPiecesCount;
  final int? tripleSPiecesCount;

  const PlayerInventoryCatalog({
    this.quantities = const {},
    this.regularVipCount,
    this.superVipCount,
    this.heroTearsCount,
    this.kingdomDropsCount,
    this.palaceDropsCount,
    this.regularMedalsCount,
    this.advancedMedalsCount,
    this.legendaryPiecesCount,
    this.ssPiecesCount,
    this.tripleSPiecesCount,
  });

  /// قاعدة التحويل المعتمدة: كل 50 دمعة بطل = قطرة ممالك واحدة
  static int? heroTearsToKingdomDrops(int? heroTears) {
    if (heroTears == null || heroTears < 0) return null;
    return heroTears ~/ 50;
  }

  /// قاعدة التحويل المعتمدة: كل Super VIP يعادل 3 VIP عادي
  static int? superVipToRegularVip(int? superVip) {
    if (superVip == null || superVip < 0) return null;
    return superVip * 3;
  }

  int? get convertedKingdomDropsFromTears =>
      heroTearsToKingdomDrops(heroTearsCount);

  int? get totalEffectiveRegularVip {
    if (regularVipCount == null && superVipCount == null) return null;
    return (regularVipCount ?? 0) + (superVipToRegularVip(superVipCount) ?? 0);
  }

  Map<String, dynamic> toMap() => {
    'quantities': quantities,
    'regular_vip_count': regularVipCount,
    'super_vip_count': superVipCount,
    'hero_tears_count': heroTearsCount,
    'kingdom_drops_count': kingdomDropsCount,
    'palace_drops_count': palaceDropsCount,
    'regular_medals_count': regularMedalsCount,
    'advanced_medals_count': advancedMedalsCount,
    'legendary_pieces_count': legendaryPiecesCount,
    'ss_pieces_count': ssPiecesCount,
    'triple_s_pieces_count': tripleSPiecesCount,
  };

  factory PlayerInventoryCatalog.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const PlayerInventoryCatalog();
    final rawQ = map['quantities'] is Map
        ? (map['quantities'] as Map)
        : const {};
    return PlayerInventoryCatalog(
      quantities: rawQ.map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toInt()),
      ),
      regularVipCount: (map['regular_vip_count'] as num?)?.toInt(),
      superVipCount: (map['super_vip_count'] as num?)?.toInt(),
      heroTearsCount: (map['hero_tears_count'] as num?)?.toInt(),
      kingdomDropsCount: (map['kingdom_drops_count'] as num?)?.toInt(),
      palaceDropsCount: (map['palace_drops_count'] as num?)?.toInt(),
      regularMedalsCount: (map['regular_medals_count'] as num?)?.toInt(),
      advancedMedalsCount: (map['advanced_medals_count'] as num?)?.toInt(),
      legendaryPiecesCount: (map['legendary_pieces_count'] as num?)?.toInt(),
      ssPiecesCount: (map['ss_pieces_count'] as num?)?.toInt(),
      tripleSPiecesCount: (map['triple_s_pieces_count'] as num?)?.toInt(),
    );
  }
}
