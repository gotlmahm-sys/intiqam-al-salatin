/// تصنيفات الأبطال المعتمدة (المشاة، الرماة، الفرسان، أخرى)
enum HeroTroopCategory {
  infantry('infantry', 'مشاة', 0),
  archers('archers', 'رماة', 1),
  cavalry('cavalry', 'فرسان', 2),
  other('other', 'أخرى', 3);

  final String key;
  final String labelArabic;
  final int sortOrder;
  const HeroTroopCategory(this.key, this.labelArabic, this.sortOrder);

  static HeroTroopCategory fromKey(String? raw) => values.firstWhere(
    (e) => e.key == raw,
    orElse: () => HeroTroopCategory.other,
  );
}

/// رتب الأبطال المعتمدة (ترتيب تنازلي: SSS -> SS -> S -> A -> B)
enum HeroRank {
  sss('SSS', 5),
  ss('SS', 4),
  s('S', 3),
  a('A', 2),
  b('B', 1);

  final String label;
  final int weight;
  const HeroRank(this.label, this.weight);

  static HeroRank fromLabel(String? raw) => values.firstWhere(
    (e) => e.label.toUpperCase() == raw?.toUpperCase(),
    orElse: () => HeroRank.s,
  );
}

enum HeroPublishStatus { draft, preview, published, archived }

/// قيمة رقمية داخل مرحلة بطل مع لونها الدلالي داخل اللعبة (استثناء وظيفي من قاعدة الأرقام السوداء)
class HeroStageValueItem {
  final String valueText;
  final String? unit;
  final String? colorHex; // مثل #EA580C للون البرتقالي المؤكد لقيمة 24%

  const HeroStageValueItem({
    required this.valueText,
    this.unit,
    this.colorHex,
  });

  Map<String, dynamic> toMap() => {
    'value_text': valueText,
    'unit': unit,
    'color_hex': colorHex,
  };

  factory HeroStageValueItem.fromMap(Map<String, dynamic> map) =>
      HeroStageValueItem(
        valueText: map['value_text']?.toString() ?? '',
        unit: map['unit']?.toString(),
        colorHex: map['color_hex']?.toString(),
      );
}

/// خاصية داخل مرحلة من مراحل البطل الأربع
class HeroStageAttribute {
  final String id;
  final String attributeName;
  final List<HeroStageValueItem> values;
  final String? description;
  final int displayOrder;

  const HeroStageAttribute({
    required this.id,
    required this.attributeName,
    this.values = const [],
    this.description,
    this.displayOrder = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'attribute_name': attributeName,
    'values': values.map((v) => v.toMap()).toList(),
    'description': description,
    'display_order': displayOrder,
  };

  factory HeroStageAttribute.fromMap(Map<String, dynamic> map) =>
      HeroStageAttribute(
        id: map['id']?.toString() ?? '',
        attributeName: map['attribute_name']?.toString() ?? '',
        values: (map['values'] as List? ?? const [])
            .map((e) => HeroStageValueItem.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        description: map['description']?.toString(),
        displayOrder: (map['display_order'] as num?)?.toInt() ?? 0,
      );
}

/// مرحلة واحدة من المراحل الأربع الثابتة للبطل (1..4)
class HeroStageDefinition {
  final int stageNumber; // 1..4
  final String stageTitleArabic;
  final List<HeroStageAttribute> attributes;

  const HeroStageDefinition({
    required this.stageNumber,
    required this.stageTitleArabic,
    this.attributes = const [],
  });

  Map<String, dynamic> toMap() => {
    'stage_number': stageNumber,
    'stage_title_arabic': stageTitleArabic,
    'attributes': attributes.map((a) => a.toMap()).toList(),
  };

  factory HeroStageDefinition.fromMap(Map<String, dynamic> map) =>
      HeroStageDefinition(
        stageNumber: (map['stage_number'] as num?)?.toInt() ?? 1,
        stageTitleArabic: map['stage_title_arabic']?.toString() ?? '',
        attributes: (map['attributes'] as List? ?? const [])
            .map((e) => HeroStageAttribute.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// بطل في مكتبة الأبطال المرجعية (منفصل تماماً عن ملكية اللاعب)
class HeroCatalogEntry {
  final String heroId;
  final String nameArabic;
  final HeroTroopCategory category;
  final HeroRank? rank; // قد تكون غير مؤكدة بعد (تبقى فارغة دون اختراع)
  final String? imageUrl;
  final String? generalInfo;
  final List<HeroStageDefinition> stages; // 1..4 مرتبة من أعلى إلى أسفل
  final HeroPublishStatus status;
  final bool isPartialData;
  final DateTime updatedAtUtc;

  const HeroCatalogEntry({
    required this.heroId,
    required this.nameArabic,
    required this.category,
    this.rank,
    this.imageUrl,
    this.generalInfo,
    this.stages = const [],
    this.status = HeroPublishStatus.draft,
    this.isPartialData = true,
    required this.updatedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'hero_id': heroId,
    'name_arabic': nameArabic,
    'category': category.key,
    'rank': rank?.label,
    'image_url': imageUrl,
    'general_info': generalInfo,
    'stages': stages.map((s) => s.toMap()).toList(),
    'status': status.name,
    'is_partial_data': isPartialData,
    'updated_at_utc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory HeroCatalogEntry.fromMap(Map<String, dynamic> map) => HeroCatalogEntry(
    heroId: map['hero_id']?.toString() ?? '',
    nameArabic: map['name_arabic']?.toString() ?? '',
    category: HeroTroopCategory.fromKey(map['category']?.toString()),
    rank: map['rank'] != null ? HeroRank.fromLabel(map['rank']?.toString()) : null,
    imageUrl: map['image_url']?.toString(),
    generalInfo: map['general_info']?.toString(),
    stages: (map['stages'] as List? ?? const [])
        .map((e) => HeroStageDefinition.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList()
      ..sort((a, b) => a.stageNumber.compareTo(b.stageNumber)),
    status: HeroPublishStatus.values.firstWhere(
      (e) => e.name == map['status'],
      orElse: () => HeroPublishStatus.draft,
    ),
    isPartialData: map['is_partial_data'] as bool? ?? true,
    updatedAtUtc:
        DateTime.tryParse(map['updated_at_utc']?.toString() ?? '')?.toUtc() ??
        DateTime.now().toUtc(),
  );
}

/// بيانات ملكية اللاعب لبطل محدد (مربوطة بـ heroId فقط، Null != False)
class PlayerHeroOwnership {
  final String heroId;
  final bool? isOwned; // null = مجهولة، true = يملك، false = لا يملك
  final int? level;
  final int? shardsCount;
  final String? notes;
  final DateTime updatedAtUtc;

  const PlayerHeroOwnership({
    required this.heroId,
    this.isOwned,
    this.level,
    this.shardsCount,
    this.notes,
    required this.updatedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'hero_id': heroId,
    'is_owned': isOwned,
    'level': level,
    'shards_count': shardsCount,
    'notes': notes,
    'updated_at_utc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory PlayerHeroOwnership.fromMap(Map<String, dynamic> map) =>
      PlayerHeroOwnership(
        heroId: map['hero_id']?.toString() ?? '',
        isOwned: map['is_owned'] as bool?,
        level: (map['level'] as num?)?.toInt(),
        shardsCount: (map['shards_count'] as num?)?.toInt(),
        notes: map['notes']?.toString(),
        updatedAtUtc:
            DateTime.tryParse(map['updated_at_utc']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc(),
      );
}
