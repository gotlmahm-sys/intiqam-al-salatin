import 'package:flutter/foundation.dart';

/// حالة جدول التطوير في لوحة المالك ونظام النشر
enum EvolutionTableStatus {
  draft, // مسودة قيد الإعداد
  approved, // معتمد من المالك ولم يُنشر بعد
  published, // منشور ومتاح لجميع اللاعبين في قسم الحاسبات
  hidden, // مخفي وموقوف مؤقتاً دون حذف بياناته
}

extension EvolutionTableStatusExt on EvolutionTableStatus {
  String get labelArabic {
    switch (this) {
      case EvolutionTableStatus.draft:
        return 'مسودة';
      case EvolutionTableStatus.approved:
        return 'معتمد';
      case EvolutionTableStatus.published:
        return 'منشور للجميع';
      case EvolutionTableStatus.hidden:
        return 'مخفي';
    }
  }
}

/// تفسير معنى رقم المستوى في الجدول الحسابي
enum LevelCostMeaning {
  /// تكلفة الانتقال من المستوى السابق إلى هذا المستوى (مثال: صف المستوى 20 = تكلفة الانتقال من 19 إلى 20)
  transitionToLevel,

  /// تكلفة تطوير المستوى نفسه (مثال: صف المستوى 20 = تكلفة ترقية المستوى 20 للبدء)
  costOfLevelItself,
}

extension LevelCostMeaningExt on LevelCostMeaning {
  String get labelArabic {
    switch (this) {
      case LevelCostMeaning.transitionToLevel:
        return 'تكلفة الوصول إلى هذا المستوى (من المستوى السابق)';
      case LevelCostMeaning.costOfLevelItself:
        return 'تكلفة تطوير هذا المستوى نفسه';
    }
  }

  String get shortDescriptionArabic {
    switch (this) {
      case LevelCostMeaning.transitionToLevel:
        return 'شامل تكلفة الوصول للمستوى المستهدف';
      case LevelCostMeaning.costOfLevelItself:
        return 'شامل تكلفة تطوير المستوى المستهدف';
    }
  }
}

/// نوع معدل التطوير داخل القسم الواحد
enum EvolutionRateType {
  actualTable, // جدول بيانات فعلي مستقل
  calculatedDiscount, // نسبة تخفيض محسوبة من الجدول الأساسي
}

/// قاعدة التقريب للنسب المحسوبة
enum RoundingRule {
  round, // لأقرب عدد صحيح
  floor, // للأدنى
  ceil, // للأعلى
}

/// نموذج معدل التطوير داخل القسم (مثل: بدون تخفيض، تخفيض 10%، تخفيض 20%، ...)
@immutable
class EvolutionRate {
  final String id;
  final String name; // مثل: 'عادي بدون تخفيض', 'تخفيض 20%'
  final EvolutionRateType rateType;
  final double discountPercentage; // مثلاً 0.0 أو 20.0
  final RoundingRule roundingRule;
  final String? actualTableId; // معرف الجدول الفعلي إن كان نوعه actualTable
  final bool isActive;

  const EvolutionRate({
    required this.id,
    required this.name,
    this.rateType = EvolutionRateType.calculatedDiscount,
    this.discountPercentage = 0.0,
    this.roundingRule = RoundingRule.round,
    this.actualTableId,
    this.isActive = true,
  });

  EvolutionRate copyWith({
    String? id,
    String? name,
    EvolutionRateType? rateType,
    double? discountPercentage,
    RoundingRule? roundingRule,
    String? actualTableId,
    bool? isActive,
  }) {
    return EvolutionRate(
      id: id ?? this.id,
      name: name ?? this.name,
      rateType: rateType ?? this.rateType,
      discountPercentage: discountPercentage ?? this.discountPercentage,
      roundingRule: roundingRule ?? this.roundingRule,
      actualTableId: actualTableId ?? this.actualTableId,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'rateType': rateType.name,
        'discountPercentage': discountPercentage,
        'roundingRule': roundingRule.name,
        'actualTableId': actualTableId,
        'isActive': isActive,
      };

  factory EvolutionRate.fromMap(Map<String, dynamic> map) {
    return EvolutionRate(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      rateType: EvolutionRateType.values.firstWhere(
        (e) => e.name == map['rateType'],
        orElse: () => EvolutionRateType.calculatedDiscount,
      ),
      discountPercentage:
          (map['discountPercentage'] as num?)?.toDouble() ?? 0.0,
      roundingRule: RoundingRule.values.firstWhere(
        (e) => e.name == map['roundingRule'],
        orElse: () => RoundingRule.round,
      ),
      actualTableId: map['actualTableId']?.toString(),
      isActive: map['isActive'] != false,
    );
  }
}

/// صف بيانات مستوى في جدول التطوير
@immutable
class EvolutionTableRow {
  final int level;
  final String? rowLabel; // اسم أو مسمى الصف/المستوى إن وجد (مثل: 'مستوى 10 - مرحلة 1')
  final Map<String, num> costs; // اسم المورد -> التكلفة العددية (مثال: {'اللهب': 90})
  final Map<String, num> originalCosts; // التكلفة الأصلية بنسبة 100% إن كانت معروفة
  final Map<String, String> textValues; // للقيم النصية مثل: {'اللهب': '-'} أو 'مجاني'
  final bool isMilestone; // هل هو صف إجمالي أو حد فاصل (مثل صفوف التميز كل 10 أو 50 مستوى)
  final bool isConfirmed; // هل تم تأكيد الرقم من المالك عند الاستخراج
  final String? notes; // ملاحظات تكتيكية خاصة بهذا المستوى

  const EvolutionTableRow({
    required this.level,
    this.rowLabel,
    this.costs = const {},
    this.originalCosts = const {},
    this.textValues = const {},
    this.isMilestone = false,
    this.isConfirmed = true,
    this.notes,
  });

  /// التحقق مما إذا كان المورد معرّفاً بقيمة صفر صريحة ومعتمدة
  bool isExplicitZero(String resourceName) {
    return costs.containsKey(resourceName) &&
        costs[resourceName] == 0 &&
        (!textValues.containsKey(resourceName) || textValues[resourceName]!.trim().isEmpty);
  }

  /// التحقق مما إذا كانت قيمة المورد مفقودة أو غير محددة (ليست صفراً صريحاً)
  bool isMissingOrUnspecified(String resourceName) {
    if (costs.containsKey(resourceName)) return false;
    final txt = textValues[resourceName];
    return txt == null || txt.trim().isEmpty;
  }

  /// الحصول على قيمة المورد (عددياً أو نصياً)
  dynamic getResourceValue(String resourceName) {
    if (costs.containsKey(resourceName)) {
      return costs[resourceName];
    }
    if (textValues.containsKey(resourceName)) {
      return textValues[resourceName];
    }
    return 0;
  }

  /// القيمة النصية المعروضة في الخلية
  String formatResourceDisplay(String resourceName) {
    if (textValues.containsKey(resourceName)) {
      return textValues[resourceName]!;
    }
    final numVal = costs[resourceName];
    if (numVal == null) return '';
    return numVal.toString();
  }

  EvolutionTableRow copyWith({
    int? level,
    String? rowLabel,
    Map<String, num>? costs,
    Map<String, num>? originalCosts,
    Map<String, String>? textValues,
    bool? isMilestone,
    bool? isConfirmed,
    String? notes,
  }) {
    return EvolutionTableRow(
      level: level ?? this.level,
      rowLabel: rowLabel ?? this.rowLabel,
      costs: costs ?? this.costs,
      originalCosts: originalCosts ?? this.originalCosts,
      textValues: textValues ?? this.textValues,
      isMilestone: isMilestone ?? this.isMilestone,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toMap() => {
        'level': level,
        'rowLabel': rowLabel,
        'costs': costs,
        'originalCosts': originalCosts,
        'textValues': textValues,
        'isMilestone': isMilestone,
        'isConfirmed': isConfirmed,
        'notes': notes,
      };

  factory EvolutionTableRow.fromMap(Map<String, dynamic> map) {
    final rawCosts = map['costs'] as Map<String, dynamic>? ?? {};
    final parsedCosts = <String, num>{};
    rawCosts.forEach((k, v) {
      if (v is num) {
        parsedCosts[k] = v;
      } else if (v is String) {
        final parsed = num.tryParse(v);
        if (parsed != null) parsedCosts[k] = parsed;
      }
    });

    final rawOrig = map['originalCosts'] as Map<String, dynamic>? ?? {};
    final parsedOrig = <String, num>{};
    rawOrig.forEach((k, v) {
      if (v is num) {
        parsedOrig[k] = v;
      } else if (v is String) {
        final parsed = num.tryParse(v);
        if (parsed != null) parsedOrig[k] = parsed;
      }
    });

    final rawText = map['textValues'] as Map<String, dynamic>? ?? {};
    final parsedText = <String, String>{};
    rawText.forEach((k, v) => parsedText[k] = v?.toString() ?? '');

    return EvolutionTableRow(
      level: (map['level'] as num?)?.toInt() ?? 1,
      rowLabel: map['rowLabel']?.toString(),
      costs: parsedCosts,
      originalCosts: parsedOrig,
      textValues: parsedText,
      isMilestone: map['isMilestone'] == true,
      isConfirmed: map['isConfirmed'] != false,
      notes: map['notes']?.toString(),
    );
  }
}

/// قسم التطوير الرئيسي (مثل: تطوير المارد، تطوير مقام البطل، تطوير القلاع، إلخ)
@immutable
class EvolutionCategory {
  final String id;
  final String name; // ديناميكي ينشئه المالك
  final String? description;
  final String publisherName; // اسم الناشر
  final List<String> keywords; // الكلمات المفتاحية
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const EvolutionCategory({
    required this.id,
    required this.name,
    this.description,
    this.publisherName = 'الناشر الرسمي',
    this.keywords = const [],
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  EvolutionCategory copyWith({
    String? id,
    String? name,
    String? description,
    String? publisherName,
    List<String>? keywords,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return EvolutionCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      publisherName: publisherName ?? this.publisherName,
      keywords: keywords ?? this.keywords,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'publisherName': publisherName,
        'keywords': keywords,
        'isActive': isActive,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory EvolutionCategory.fromMap(Map<String, dynamic> map) {
    return EvolutionCategory(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString(),
      publisherName: map['publisherName']?.toString() ?? 'الناشر الرسمي',
      keywords: (map['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isActive: map['isActive'] != false,
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

@immutable
class EvolutionTable {
  final String id;
  final String categoryId;
  final String tableName; // مثل: "جدول المارد بالتخفيض لـ 350"
  final String evolutionType; // نوع التطوير التكتيكي
  final String publisherName; // اسم الناشر
  final String? sourceUrl; // رابط أو اسم مصدر البيانات
  final String? description;
  final List<String> keywords; // الكلمات المفتاحية
  final List<String> synonyms; // المرادفات للبحث الذكي
  final String? referenceImageBase64; // الصورة الأصلية المرجعية (Base64 أو URI)
  final String? imageFileName;
  final EvolutionTableStatus status;
  final LevelCostMeaning levelMeaning;
  final List<String> resources; // الموارد المعرفة (مثل: ['اللهب'] أو ['الذهب', 'اللهب'])
  final List<EvolutionRate> rates; // معدلات التخفيض المرتبطة
  final List<EvolutionTableRow> rows; // صفوف المستويات
  final List<int> explicitZeroCostLevels; // المستويات المعتمدة صراحة بأن متطلباتها صفر
  final double? originalDiscountPercentage; // نسبة الخصم الأصلية بالصورة
  final DateTime createdAt;
  final DateTime updatedAt;
  final String ownerUserId;

  const EvolutionTable({
    required this.id,
    required this.categoryId,
    required this.tableName,
    required this.evolutionType,
    this.publisherName = 'الموقع',
    this.sourceUrl,
    this.description,
    this.keywords = const [],
    this.synonyms = const [],
    this.referenceImageBase64,
    this.imageFileName,
    this.status = EvolutionTableStatus.draft,
    this.levelMeaning = LevelCostMeaning.transitionToLevel,
    this.resources = const ['اللهب'],
    this.rates = const [],
    this.rows = const [],
    this.explicitZeroCostLevels = const [],
    this.originalDiscountPercentage,
    required this.createdAt,
    required this.updatedAt,
    required this.ownerUserId,
  });

  bool get isPublished => status == EvolutionTableStatus.published;
  bool get isApproved =>
      status == EvolutionTableStatus.approved || status == EvolutionTableStatus.published;

  /// تجميع الصفوف حسب المستوى لدعم كشف التكرار والموارد الإضافية
  Map<int, List<EvolutionTableRow>> get rowsGroupedByLevel {
    final map = <int, List<EvolutionTableRow>>{};
    for (final r in rows) {
      map.putIfAbsent(r.level, () => []).add(r);
    }
    return map;
  }

  /// كشف المستويات المكررة لمورد إضافي مختلف (استثناء معتمد)
  List<int> get validAdditionalResourceLevels {
    final result = <int>[];
    rowsGroupedByLevel.forEach((level, levelRows) {
      if (levelRows.length > 1) {
        // التحقق من أن الموارد المعرفة في هذه الصفوف مختلفة ولا تكرر نفس المورد
        final seenResources = <String>{};
        bool hasConflict = false;
        for (final r in levelRows) {
          for (final res in r.costs.keys) {
            if (seenResources.contains(res)) {
              hasConflict = true;
              break;
            }
            seenResources.add(res);
          }
          if (hasConflict) break;
        }
        if (!hasConflict && seenResources.length > 1) {
          result.add(level);
        }
      }
    });
    return result;
  }

  /// كشف التكرار المشبوه (تكرار نفس المورد عند نفس المستوى دون مبرر)
  List<int> get suspiciousDuplicateLevels {
    final result = <int>[];
    rowsGroupedByLevel.forEach((level, levelRows) {
      if (levelRows.length > 1) {
        final seenResources = <String>{};
        for (final r in levelRows) {
          for (final res in r.costs.keys) {
            if (seenResources.contains(res)) {
              if (!result.contains(level)) result.add(level);
              break;
            }
            seenResources.add(res);
          }
        }
      }
    });
    return result;
  }

  /// كشف الفجوات والمستويات الناقصة غير المعتمدة صراحة كصفر
  List<int> detectMissingLevels(int fromLevel, int toLevel) {
    final missing = <int>[];
    if (fromLevel >= toLevel) return missing;
    final available = availableLevels.toSet();
    final explicitZero = explicitZeroCostLevels.toSet();

    final targetLevels = levelMeaning == LevelCostMeaning.transitionToLevel
        ? [for (int i = fromLevel + 1; i <= toLevel; i++) i]
        : [for (int i = fromLevel; i < toLevel; i++) i];

    for (final lvl in targetLevels) {
      if (!available.contains(lvl) && !explicitZero.contains(lvl)) {
        missing.add(lvl);
      }
    }
    return missing;
  }

  /// الحصول على الصفوف الفعلية (مستبعداً منها صفوف الإجماليات والمحطات الفاصلة المكررة للحساب)
  List<EvolutionTableRow> get calculationRows {
    final levelsWithNonMilestone = <int>{};
    for (final r in rows) {
      if (!r.isMilestone) {
        levelsWithNonMilestone.add(r.level);
      }
    }
    return rows.where((r) {
      if (!r.isMilestone) return true;
      // إذا كان الصف محطة/إجمالي، ولهذا المستوى صف عادي آخر، نستبعد صف المحطة/الإجمالي
      return !levelsWithNonMilestone.contains(r.level);
    }).toList();
  }

  /// أقصى مستوى في الجدول
  int get maxLevel {
    if (rows.isEmpty) return 0;
    return rows.map((r) => r.level).reduce((a, b) => a > b ? a : b);
  }

  /// أدنى مستوى في الجدول
  int get minLevel {
    if (rows.isEmpty) return 0;
    return rows.map((r) => r.level).reduce((a, b) => a < b ? a : b);
  }

  /// المستويات الفعلية المتاحة للاختيار (مرتبة تصاعدياً وبدون تكرار وبدون صفوف المحطات/الإجماليات)
  List<int> get availableLevels {
    final levels = calculationRows.map((r) => r.level).toSet().toList()..sort();
    return levels;
  }

  /// هل المستوى محدد ومتاح ضمن بيانات هذا الجدول؟
  bool isLevelAvailable(int level) {
    return availableLevels.contains(level) || explicitZeroCostLevels.contains(level);
  }

  /// التحقق من أن جميع مستويات النطاق المطلوبة موجودة في الجدول دون أي فجوات
  bool hasAllIntermediateLevels(int fromLevel, int toLevel) {
    if (fromLevel >= toLevel) return false;
    return detectMissingLevels(fromLevel, toLevel).isEmpty;
  }

  EvolutionTable copyWith({
    String? id,
    String? categoryId,
    String? tableName,
    String? evolutionType,
    String? publisherName,
    String? sourceUrl,
    String? description,
    List<String>? keywords,
    List<String>? synonyms,
    String? referenceImageBase64,
    String? imageFileName,
    EvolutionTableStatus? status,
    LevelCostMeaning? levelMeaning,
    List<String>? resources,
    List<EvolutionRate>? rates,
    List<EvolutionTableRow>? rows,
    List<int>? explicitZeroCostLevels,
    double? originalDiscountPercentage,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? ownerUserId,
  }) {
    return EvolutionTable(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      tableName: tableName ?? this.tableName,
      evolutionType: evolutionType ?? this.evolutionType,
      publisherName: publisherName ?? this.publisherName,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      description: description ?? this.description,
      keywords: keywords ?? this.keywords,
      synonyms: synonyms ?? this.synonyms,
      referenceImageBase64: referenceImageBase64 ?? this.referenceImageBase64,
      imageFileName: imageFileName ?? this.imageFileName,
      status: status ?? this.status,
      levelMeaning: levelMeaning ?? this.levelMeaning,
      resources: resources ?? this.resources,
      rates: rates ?? this.rates,
      rows: rows ?? this.rows,
      explicitZeroCostLevels: explicitZeroCostLevels ?? this.explicitZeroCostLevels,
      originalDiscountPercentage:
          originalDiscountPercentage ?? this.originalDiscountPercentage,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      ownerUserId: ownerUserId ?? this.ownerUserId,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'categoryId': categoryId,
        'tableName': tableName,
        'evolutionType': evolutionType,
        'publisherName': publisherName,
        'sourceUrl': sourceUrl,
        'description': description,
        'keywords': keywords,
        'synonyms': synonyms,
        'referenceImageBase64': referenceImageBase64,
        'imageFileName': imageFileName,
        'status': status.name,
        'levelMeaning': levelMeaning.name,
        'resources': resources,
        'rates': rates.map((r) => r.toMap()).toList(),
        'rows': rows.map((r) => r.toMap()).toList(),
        'explicitZeroCostLevels': explicitZeroCostLevels,
        'originalDiscountPercentage': originalDiscountPercentage,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'ownerUserId': ownerUserId,
      };

  factory EvolutionTable.fromMap(Map<String, dynamic> map) {
    return EvolutionTable(
      id: map['id']?.toString() ?? '',
      categoryId: map['categoryId']?.toString() ?? '',
      tableName: map['tableName']?.toString() ?? '',
      evolutionType: map['evolutionType']?.toString() ?? '',
      publisherName: map['publisherName']?.toString() ?? 'الموقع',
      sourceUrl: map['sourceUrl']?.toString(),
      description: map['description']?.toString(),
      keywords: (map['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      synonyms: (map['synonyms'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      referenceImageBase64: map['referenceImageBase64']?.toString(),
      imageFileName: map['imageFileName']?.toString(),
      status: EvolutionTableStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => EvolutionTableStatus.draft,
      ),
      levelMeaning: LevelCostMeaning.values.firstWhere(
        (m) => m.name == map['levelMeaning'],
        orElse: () => LevelCostMeaning.transitionToLevel,
      ),
      resources: (map['resources'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          ['اللهب'],
      rates: (map['rates'] as List<dynamic>?)
              ?.map((r) => EvolutionRate.fromMap(r as Map<String, dynamic>))
              .toList() ??
          [],
      rows: (map['rows'] as List<dynamic>?)
              ?.map((r) => EvolutionTableRow.fromMap(r as Map<String, dynamic>))
              .toList() ??
          [],
      explicitZeroCostLevels: (map['explicitZeroCostLevels'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      originalDiscountPercentage:
          (map['originalDiscountPercentage'] as num?)?.toDouble(),
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      ownerUserId: map['ownerUserId']?.toString() ?? '',
    );
  }
}
