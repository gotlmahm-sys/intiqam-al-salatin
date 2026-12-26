import 'dart:convert';

import 'package:flutter/foundation.dart';

/// حالة جدول التطوير في لوحة المالك ونظام النشر
enum EvolutionTableStatus {
  draft, // مسودة قيد الإعداد
  approved, // معتمد من المالك ولم يُنشر بعد
  published, // منشور ومتاح لجميع اللاعبين في قسم الحاسبات
  hidden, // مخفي وموقوف مؤقتاً دون حذف بياناته
  archived, // مؤرشف مع إبقاء الإصدارات التاريخية للحسابات السابقة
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
      case EvolutionTableStatus.archived:
        return 'مؤرشف';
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

/// طرق الحساب المدعومة في منظومة الحاسبات وجداول التطوير
enum TableCalculationMethod {
  rangeCost, // حساب تكلفة النطاق من مستوى بداية إلى هدف
  reachableLevel, // حساب أقصى مستوى يمكن الوصول إليه بناء على الرصيد المتوفر
  discountDiscovery, // اكتشاف واشتقاق ومقارنة نسب الخصم
}

extension TableCalculationMethodExt on TableCalculationMethod {
  String get labelArabic {
    switch (this) {
      case TableCalculationMethod.rangeCost:
        return 'حساب التكلفة';
      case TableCalculationMethod.reachableLevel:
        return 'المستوى الممكن';
      case TableCalculationMethod.discountDiscovery:
        return 'اكتشاف الخصم';
    }
  }

  String get descriptionArabic {
    switch (this) {
      case TableCalculationMethod.rangeCost:
        return 'حساب التكلفة التراكمية الإجمالية للانتقال بين مستويين';
      case TableCalculationMethod.reachableLevel:
        return 'تحديد أقصى مستوى يمكن بلوغه ومقدار العجز في المورد الحاكم';
      case TableCalculationMethod.discountDiscovery:
        return 'استنتاج نسبة الخصم تلقائياً بمقارنة التكلفة الأصلية والمعروضة';
    }
  }
}

/// تعريف مورد مستهلك أو معروض في جدول التطوير
@immutable
class TableResourceDefinition {
  final String
  id; // معرّف فريد وثابت للمورد (مثل: star_stone, titan_flame, gold, iron)
  final String
  displayName; // الاسم المعروض للاعب بالعربية (مثل: حجر النجم، شعلة التيتان)
  final String? unit; // وحدة القياس (مثل: حجر، شعلة، قطعة، ألف)
  final bool
  isRequiredInCalculation; // هل يدخل في التكلفة الإجمالية أم معلومة إضافية؟
  final int displayOrder; // ترتيب عرض المورد
  final String? iconName; // أيقونة المورد
  final String? description; // وصف توضيحي للمورد

  const TableResourceDefinition({
    required this.id,
    required this.displayName,
    this.unit,
    this.isRequiredInCalculation = true,
    this.displayOrder = 0,
    this.iconName,
    this.description,
  });

  TableResourceDefinition copyWith({
    String? id,
    String? displayName,
    String? unit,
    bool? isRequiredInCalculation,
    int? displayOrder,
    String? iconName,
    String? description,
  }) {
    return TableResourceDefinition(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      unit: unit ?? this.unit,
      isRequiredInCalculation:
          isRequiredInCalculation ?? this.isRequiredInCalculation,
      displayOrder: displayOrder ?? this.displayOrder,
      iconName: iconName ?? this.iconName,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'displayName': displayName,
    'unit': unit,
    'isRequiredInCalculation': isRequiredInCalculation,
    'displayOrder': displayOrder,
    'iconName': iconName,
    'description': description,
  };

  factory TableResourceDefinition.fromMap(Map<String, dynamic> map) {
    return TableResourceDefinition(
      id: map['id']?.toString() ?? '',
      displayName:
          map['displayName']?.toString() ?? map['id']?.toString() ?? '',
      unit: map['unit']?.toString(),
      isRequiredInCalculation: map['isRequiredInCalculation'] != false,
      displayOrder: (map['displayOrder'] as num?)?.toInt() ?? 0,
      iconName: map['iconName']?.toString(),
      description: map['description']?.toString(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory TableResourceDefinition.fromJson(String source) =>
      TableResourceDefinition.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TableResourceDefinition &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// أنواع بيانات حقول الإدخال الديناميكية
enum FieldDataType {
  integer, // عدد صحيح
  decimal, // عدد عشري
  text, // نص
  boolean, // قيمة منطقية
  dropdown, // اختيار من قائمة
  percentage, // نسبة مئوية
  duration, // مدة زمنية
  startLevel, // مستوى البداية
  targetLevel, // المستوى الهدف
  resourceBalance, // رصيد مورد متوفر
  discountPercentage, // نسبة خصم
  durationMinutes, // مدة زمنية بالدقائق
}

extension FieldDataTypeExt on FieldDataType {
  String get labelArabic {
    switch (this) {
      case FieldDataType.integer:
        return 'عدد صحيح';
      case FieldDataType.decimal:
        return 'عدد عشري';
      case FieldDataType.text:
        return 'نص';
      case FieldDataType.boolean:
        return 'قيمة منطقية (نعم/لا)';
      case FieldDataType.dropdown:
        return 'اختيار من قائمة';
      case FieldDataType.percentage:
      case FieldDataType.discountPercentage:
        return 'نسبة مئوية (%)';
      case FieldDataType.duration:
      case FieldDataType.durationMinutes:
        return 'مدة زمنية';
      case FieldDataType.startLevel:
        return 'مستوى البداية';
      case FieldDataType.targetLevel:
        return 'المستوى المستهدف';
      case FieldDataType.resourceBalance:
        return 'رصيد مورد متوفر';
    }
  }
}

/// تعريف حقل إدخال في واجهة الحاسبة لجدول معين
@immutable
class TableFieldDefinition {
  final String
  id; // معرّف ثابت للحقل (مثل: from_level, target_level, balance_star_stone)
  final String label; // الاسم الظاهر للاعب (مثل: مستوى البداية، رصيدك الحالي)
  final FieldDataType dataType;
  final bool isRequired;
  final dynamic defaultValue;
  final num? minValue;
  final num? maxValue;
  final List<String>? dropdownOptions;
  final int displayOrder;
  final bool isVisible;
  final String? helpText;
  final String? linkedResourceId; // معرّف المورد المرتبط إن وجد

  const TableFieldDefinition({
    required this.id,
    required this.label,
    this.dataType = FieldDataType.integer,
    this.isRequired = true,
    this.defaultValue,
    this.minValue,
    this.maxValue,
    this.dropdownOptions,
    this.displayOrder = 0,
    this.isVisible = true,
    this.helpText,
    this.linkedResourceId,
  });

  TableFieldDefinition copyWith({
    String? id,
    String? label,
    FieldDataType? dataType,
    bool? isRequired,
    dynamic defaultValue,
    num? minValue,
    num? maxValue,
    List<String>? dropdownOptions,
    int? displayOrder,
    bool? isVisible,
    String? helpText,
    String? linkedResourceId,
  }) {
    return TableFieldDefinition(
      id: id ?? this.id,
      label: label ?? this.label,
      dataType: dataType ?? this.dataType,
      isRequired: isRequired ?? this.isRequired,
      defaultValue: defaultValue ?? this.defaultValue,
      minValue: minValue ?? this.minValue,
      maxValue: maxValue ?? this.maxValue,
      dropdownOptions: dropdownOptions ?? this.dropdownOptions,
      displayOrder: displayOrder ?? this.displayOrder,
      isVisible: isVisible ?? this.isVisible,
      helpText: helpText ?? this.helpText,
      linkedResourceId: linkedResourceId ?? this.linkedResourceId,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'label': label,
    'dataType': dataType.name,
    'isRequired': isRequired,
    'defaultValue': defaultValue,
    'minValue': minValue,
    'maxValue': maxValue,
    'dropdownOptions': dropdownOptions,
    'displayOrder': displayOrder,
    'isVisible': isVisible,
    'helpText': helpText,
    'linkedResourceId': linkedResourceId,
  };

  factory TableFieldDefinition.fromMap(Map<String, dynamic> map) {
    return TableFieldDefinition(
      id: map['id']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      dataType: FieldDataType.values.firstWhere(
        (e) => e.name == map['dataType'],
        orElse: () => FieldDataType.integer,
      ),
      isRequired: map['isRequired'] != false,
      defaultValue: map['defaultValue'],
      minValue: map['minValue'] as num?,
      maxValue: map['maxValue'] as num?,
      dropdownOptions: (map['dropdownOptions'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      displayOrder: (map['displayOrder'] as num?)?.toInt() ?? 0,
      isVisible: map['isVisible'] != false,
      helpText: map['helpText']?.toString(),
      linkedResourceId: map['linkedResourceId']?.toString(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory TableFieldDefinition.fromJson(String source) =>
      TableFieldDefinition.fromMap(jsonDecode(source) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TableFieldDefinition &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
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

  String toJson() => jsonEncode(toMap());

  factory EvolutionRate.fromJson(String source) =>
      EvolutionRate.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// صف بيانات مستوى في جدول التطوير
@immutable
class EvolutionTableRow {
  final int level;
  final String?
  rowLabel; // اسم أو مسمى الصف/المستوى إن وجد (مثل: 'مستوى 10 - مرحلة 1')
  final Map<String, num>
  costs; // اسم المورد -> التكلفة العددية (مثال: {'اللهب': 90})
  final Map<String, num>
  originalCosts; // التكلفة الأصلية بنسبة 100% إن كانت معروفة
  final Map<String, String>
  textValues; // للقيم النصية مثل: {'اللهب': '-'} أو 'مجاني'
  final bool
  isMilestone; // هل هو صف إجمالي أو حد فاصل (مثل صفوف التميز كل 10 أو 50 مستوى)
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
        (!textValues.containsKey(resourceName) ||
            textValues[resourceName]!.trim().isEmpty);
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

  String toJson() => jsonEncode(toMap());

  factory EvolutionTableRow.fromJson(String source) =>
      EvolutionTableRow.fromMap(jsonDecode(source) as Map<String, dynamic>);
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
      keywords:
          (map['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isActive: map['isActive'] != false,
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory EvolutionCategory.fromJson(String source) =>
      EvolutionCategory.fromMap(jsonDecode(source) as Map<String, dynamic>);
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
  final List<String>
  resources; // الموارد المعرفة (مثل: ['اللهب'] أو ['الذهب', 'اللهب'])
  final List<EvolutionRate> rates; // معدلات التخفيض المرتبطة
  final List<EvolutionTableRow> rows; // صفوف المستويات
  final List<int>
  explicitZeroCostLevels; // المستويات المعتمدة صراحة بأن متطلباتها صفر
  final double? originalDiscountPercentage; // نسبة الخصم الأصلية بالصورة
  final List<TableResourceDefinition>
  resourceDefinitions; // تعريف الموارد الموسع
  final List<TableFieldDefinition>
  fieldDefinitions; // تعريف الحقول والمدخلات المخصصة
  final List<TableCalculationMethod>
  supportedCalculationMethods; // طرق الحساب المدعومة لهذا الجدول
  final int sortOrder; // ترتيب عرض الجدول للاعب
  final int schemaVersion; // إصدار مخطط البيانات
  final int contentVersion; // رقم إصدار المحتوى
  final int publishedVersion; // رقم آخر إصدار منشور معتمد للاعبين
  final String? activePublishedVersionId; // معرّف لقطة الإصدار المنشور النشط
  final DateTime? archivedAt; // وقت الأرشفة
  final List<int> targetKingdomNumbers; // الممالك المستهدفة (فارغ = للجميع)
  final List<String> targetPlayerIds; // اللاعبون المستهدفون (فارغ = للجميع)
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
    this.resourceDefinitions = const [],
    this.fieldDefinitions = const [],
    this.supportedCalculationMethods = const [
      TableCalculationMethod.rangeCost,
      TableCalculationMethod.reachableLevel,
      TableCalculationMethod.discountDiscovery,
    ],
    this.sortOrder = 0,
    this.schemaVersion = 1,
    this.contentVersion = 1,
    this.publishedVersion = 0,
    this.activePublishedVersionId,
    this.archivedAt,
    this.targetKingdomNumbers = const [],
    this.targetPlayerIds = const [],
    required this.createdAt,
    required this.updatedAt,
    required this.ownerUserId,
  });

  bool get isArchived => status == EvolutionTableStatus.archived;

  /// التحقق من أهلية المستخدم/المملكة لرؤية الجدول المنشور حسب الاستهداف
  bool isTargetedFor({int? kingdomNumber, String? playerId}) {
    if (targetKingdomNumbers.isNotEmpty) {
      if (kingdomNumber == null ||
          !targetKingdomNumbers.contains(kingdomNumber)) {
        return false;
      }
    }
    if (targetPlayerIds.isNotEmpty) {
      if (playerId == null ||
          playerId.isEmpty ||
          !targetPlayerIds.contains(playerId)) {
        return false;
      }
    }
    return true;
  }

  /// الحصول على تعريف مورد معين بمعرّفه الثابت أو اسمه المعروض
  TableResourceDefinition? getResourceDefinition(String resourceIdOrName) {
    for (final def in resourceDefinitions) {
      if (def.id == resourceIdOrName || def.displayName == resourceIdOrName) {
        return def;
      }
    }
    return null;
  }

  /// هل طريقة الحساب المحددة مدعومة في هذا الجدول؟
  bool isCalculationMethodSupported(TableCalculationMethod method) {
    return supportedCalculationMethods.contains(method);
  }

  /// التحقق من صحة واكتمال تعريف الجدول وصفوفه قبل الاعتماد أو النشر
  List<String> validateDefinition() {
    final errors = <String>[];
    if (tableName.trim().isEmpty) {
      errors.add('اسم الجدول مطلوب ولا يمكن تركه فارغاً.');
    }
    if (categoryId.trim().isEmpty) {
      errors.add('يجب تحديد قسم التطوير التابع له الجدول.');
    }
    if (rows.isEmpty) {
      errors.add('يجب أن يحتوي الجدول على صف ومستوى واحد على الأقل.');
    }
    if (resources.isEmpty && resourceDefinitions.isEmpty) {
      errors.add('يجب تحديد مورد واحد على الأقل للاستهلاك.');
    }
    if (supportedCalculationMethods.isEmpty) {
      errors.add('يجب تحديد طريقة حساب مدعومة واحدة على الأقل لهذا الجدول.');
    }

    // فحص تكرار وصلاحية معرّفات الموارد
    final seenResourceIds = <String>{};
    for (final resDef in resourceDefinitions) {
      final trimmedId = resDef.id.trim();
      if (trimmedId.isEmpty) {
        errors.add('يوجد مورد يحتوي على معرّف فارغ.');
      } else if (seenResourceIds.contains(trimmedId)) {
        errors.add(
          'معرّف المورد "$trimmedId" مكرر، يجب أن يكون معرّف كل مورد فريداً.',
        );
      } else {
        seenResourceIds.add(trimmedId);
      }
    }

    // فحص تكرار وصلاحية معرّفات الحقول والقيود
    final seenFieldIds = <String>{};
    for (final fieldDef in fieldDefinitions) {
      final trimmedId = fieldDef.id.trim();
      if (trimmedId.isEmpty) {
        errors.add('يوجد حقل إدخال يحتوي على معرّف فارغ.');
      } else if (seenFieldIds.contains(trimmedId)) {
        errors.add(
          'معرّف الحقل "$trimmedId" مكرر، يجب أن يكون معرّف كل حقل فريداً.',
        );
      } else {
        seenFieldIds.add(trimmedId);
      }

      if (fieldDef.minValue != null &&
          fieldDef.maxValue != null &&
          fieldDef.minValue! > fieldDef.maxValue!) {
        errors.add(
          'الحد الأدنى (${fieldDef.minValue}) للحقل "${fieldDef.label}" أكبر من الحد الأقصى (${fieldDef.maxValue}).',
        );
      }

      if (fieldDef.dataType == FieldDataType.dropdown &&
          (fieldDef.dropdownOptions == null ||
              fieldDef.dropdownOptions!.isEmpty)) {
        errors.add(
          'حقل القائمة المنسدلة "${fieldDef.label}" يجب أن يحتوي على خيار واحد على الأقل.',
        );
      }

      if (fieldDef.defaultValue != null && fieldDef.defaultValue is num) {
        final defNum = fieldDef.defaultValue as num;
        if (fieldDef.minValue != null && defNum < fieldDef.minValue!) {
          errors.add(
            'القيمة الافتراضية ($defNum) للحقل "${fieldDef.label}" أقل من الحد الأدنى (${fieldDef.minValue}).',
          );
        }
        if (fieldDef.maxValue != null && defNum > fieldDef.maxValue!) {
          errors.add(
            'القيمة الافتراضية ($defNum) للحقل "${fieldDef.label}" أكبر من الحد الأقصى (${fieldDef.maxValue}).',
          );
        }
      }
    }

    // فحص سلامة تكاليف الصفوف
    final allKnownResourceKeys = <String>{
      ...resources,
      ...resourceDefinitions.map((r) => r.id),
      ...resourceDefinitions.map((r) => r.displayName),
    };

    bool hasNegativeCost = false;
    bool hasUndefinedResourceCost = false;
    for (final row in rows) {
      for (final entry in row.costs.entries) {
        if (entry.value < 0) {
          hasNegativeCost = true;
        }
        if (resourceDefinitions.isNotEmpty &&
            !allKnownResourceKeys.contains(entry.key)) {
          hasUndefinedResourceCost = true;
        }
      }
    }
    if (hasNegativeCost) {
      errors.add('تحتوي بعض الصفوف على تكاليف سالبة غير مسموح بها.');
    }
    if (hasUndefinedResourceCost) {
      errors.add(
        'تحتوي بعض الصفوف على تكلفة لمورد غير معرّف في قائمة موارد الجدول.',
      );
    }

    // فحص التكرار المشبوه في المستويات
    if (suspiciousDuplicateLevels.isNotEmpty) {
      errors.add(
        'يوجد تكرار مشبوه لنفس المورد في المستويات: ${suspiciousDuplicateLevels.take(5).join(", ")}',
      );
    }

    // فحص المستويات الناقصة عند النشر
    if (status == EvolutionTableStatus.published) {
      final minL = minLevel;
      final maxL = maxLevel;
      if (minL > 0 && maxL > minL) {
        final missing = detectMissingLevels(minL, maxL);
        if (missing.isNotEmpty) {
          errors.add(
            'لا يمكن نشر الجدول لوجود مستويات ناقصة دون اعتماد صريح: ${missing.take(5).join(", ")}',
          );
        }
      }
    }
    return errors;
  }

  bool get isPublished => status == EvolutionTableStatus.published;
  bool get isApproved =>
      status == EvolutionTableStatus.approved ||
      status == EvolutionTableStatus.published;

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
    return availableLevels.contains(level) ||
        explicitZeroCostLevels.contains(level);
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
    List<TableResourceDefinition>? resourceDefinitions,
    List<TableFieldDefinition>? fieldDefinitions,
    List<TableCalculationMethod>? supportedCalculationMethods,
    int? sortOrder,
    int? schemaVersion,
    int? contentVersion,
    int? publishedVersion,
    String? activePublishedVersionId,
    DateTime? archivedAt,
    List<int>? targetKingdomNumbers,
    List<String>? targetPlayerIds,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? ownerUserId,
  }) {
    final effectiveResDefs = resourceDefinitions ?? this.resourceDefinitions;
    final effectiveResources =
        resources ??
        (effectiveResDefs.isNotEmpty
            ? effectiveResDefs.map((r) => r.displayName).toList()
            : this.resources);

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
      resources: effectiveResources,
      rates: rates ?? this.rates,
      rows: rows ?? this.rows,
      explicitZeroCostLevels:
          explicitZeroCostLevels ?? this.explicitZeroCostLevels,
      originalDiscountPercentage:
          originalDiscountPercentage ?? this.originalDiscountPercentage,
      resourceDefinitions: effectiveResDefs,
      fieldDefinitions: fieldDefinitions ?? this.fieldDefinitions,
      supportedCalculationMethods:
          supportedCalculationMethods ?? this.supportedCalculationMethods,
      sortOrder: sortOrder ?? this.sortOrder,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      contentVersion: contentVersion ?? this.contentVersion,
      publishedVersion: publishedVersion ?? this.publishedVersion,
      activePublishedVersionId:
          activePublishedVersionId ?? this.activePublishedVersionId,
      archivedAt: archivedAt ?? this.archivedAt,
      targetKingdomNumbers: targetKingdomNumbers ?? this.targetKingdomNumbers,
      targetPlayerIds: targetPlayerIds ?? this.targetPlayerIds,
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
    'resourceDefinitions': resourceDefinitions.map((r) => r.toMap()).toList(),
    'fieldDefinitions': fieldDefinitions.map((f) => f.toMap()).toList(),
    'supportedCalculationMethods': supportedCalculationMethods
        .map((m) => m.name)
        .toList(),
    'sortOrder': sortOrder,
    'schemaVersion': schemaVersion,
    'contentVersion': contentVersion,
    'publishedVersion': publishedVersion,
    'activePublishedVersionId': activePublishedVersionId,
    'archivedAt': archivedAt?.toIso8601String(),
    'targetKingdomNumbers': targetKingdomNumbers,
    'targetPlayerIds': targetPlayerIds,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'ownerUserId': ownerUserId,
  };

  factory EvolutionTable.fromMap(Map<String, dynamic> map) {
    final rawResDefs = map['resourceDefinitions'] as List<dynamic>?;
    final List<TableResourceDefinition> parsedResDefs;
    if (rawResDefs != null && rawResDefs.isNotEmpty) {
      parsedResDefs = rawResDefs
          .map(
            (e) => TableResourceDefinition.fromMap(e as Map<String, dynamic>),
          )
          .toList();
    } else {
      // توافق تلقائي مع الجداول المخزنة مسبقاً
      final resList =
          (map['resources'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          ['اللهب'];
      parsedResDefs = resList
          .map((r) => TableResourceDefinition(id: r, displayName: r))
          .toList();
    }

    final rawFieldDefs = map['fieldDefinitions'] as List<dynamic>?;
    final List<TableFieldDefinition> parsedFieldDefs = rawFieldDefs != null
        ? rawFieldDefs
              .map(
                (e) => TableFieldDefinition.fromMap(e as Map<String, dynamic>),
              )
              .toList()
        : const [];

    final rawMethods = map['supportedCalculationMethods'] as List<dynamic>?;
    final List<TableCalculationMethod> parsedMethods =
        rawMethods != null && rawMethods.isNotEmpty
        ? rawMethods
              .map(
                (m) => TableCalculationMethod.values.firstWhere(
                  (v) => v.name == m,
                  orElse: () => TableCalculationMethod.rangeCost,
                ),
              )
              .toList()
        : const [
            TableCalculationMethod.rangeCost,
            TableCalculationMethod.reachableLevel,
            TableCalculationMethod.discountDiscovery,
          ];

    final rawResources = (map['resources'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .toList();
    final effectiveResources = rawResources != null && rawResources.isNotEmpty
        ? rawResources
        : parsedResDefs.map((r) => r.displayName).toList();

    return EvolutionTable(
      id: map['id']?.toString() ?? '',
      categoryId: map['categoryId']?.toString() ?? '',
      tableName: map['tableName']?.toString() ?? '',
      evolutionType: map['evolutionType']?.toString() ?? '',
      publisherName: map['publisherName']?.toString() ?? 'الموقع',
      sourceUrl: map['sourceUrl']?.toString(),
      description: map['description']?.toString(),
      keywords:
          (map['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      synonyms:
          (map['synonyms'] as List<dynamic>?)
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
      resources: effectiveResources,
      rates:
          (map['rates'] as List<dynamic>?)
              ?.map((r) => EvolutionRate.fromMap(r as Map<String, dynamic>))
              .toList() ??
          [],
      rows:
          (map['rows'] as List<dynamic>?)
              ?.map((r) => EvolutionTableRow.fromMap(r as Map<String, dynamic>))
              .toList() ??
          [],
      explicitZeroCostLevels:
          (map['explicitZeroCostLevels'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      originalDiscountPercentage: (map['originalDiscountPercentage'] as num?)
          ?.toDouble(),
      resourceDefinitions: parsedResDefs,
      fieldDefinitions: parsedFieldDefs,
      supportedCalculationMethods: parsedMethods,
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      contentVersion: (map['contentVersion'] as num?)?.toInt() ?? 1,
      publishedVersion: (map['publishedVersion'] as num?)?.toInt() ?? 0,
      activePublishedVersionId: map['activePublishedVersionId']?.toString(),
      archivedAt: map['archivedAt'] != null
          ? DateTime.tryParse(map['archivedAt'].toString())?.toUtc()
          : null,
      targetKingdomNumbers:
          (map['targetKingdomNumbers'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      targetPlayerIds:
          (map['targetPlayerIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      ownerUserId: map['ownerUserId']?.toString() ?? '',
    );
  }

  String toJson() => jsonEncode(toMap());

  factory EvolutionTable.fromJson(String source) =>
      EvolutionTable.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// لقطة إصدار منشور ثابت (Immutable Published Version Snapshot)
/// تضمن ثبات حسابات اللاعبين عند تعديل المالك لمسودة مستقبلية من الجدول
class EvolutionTableVersion {
  final String id;
  final String tableId;
  final int versionNumber;
  final EvolutionTable snapshot;
  final String? changelog;
  final bool isActive;
  final String publishedBy;
  final DateTime publishedAt;

  const EvolutionTableVersion({
    required this.id,
    required this.tableId,
    required this.versionNumber,
    required this.snapshot,
    this.changelog,
    this.isActive = true,
    required this.publishedBy,
    required this.publishedAt,
  });

  EvolutionTableVersion copyWith({
    String? id,
    String? tableId,
    int? versionNumber,
    EvolutionTable? snapshot,
    String? changelog,
    bool? isActive,
    String? publishedBy,
    DateTime? publishedAt,
  }) {
    return EvolutionTableVersion(
      id: id ?? this.id,
      tableId: tableId ?? this.tableId,
      versionNumber: versionNumber ?? this.versionNumber,
      snapshot: snapshot ?? this.snapshot,
      changelog: changelog ?? this.changelog,
      isActive: isActive ?? this.isActive,
      publishedBy: publishedBy ?? this.publishedBy,
      publishedAt: publishedAt ?? this.publishedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'table_id': tableId,
    'version_number': versionNumber,
    'snapshot': snapshot.toMap(),
    'changelog': changelog,
    'is_active': isActive,
    'published_by': publishedBy,
    'published_at': publishedAt.toUtc().toIso8601String(),
  };

  factory EvolutionTableVersion.fromMap(Map<String, dynamic> map) {
    final rawSnap = map['snapshot'];
    final snapMap = rawSnap is String
        ? jsonDecode(rawSnap) as Map<String, dynamic>
        : (rawSnap as Map<String, dynamic>);
    return EvolutionTableVersion(
      id: map['id']?.toString() ?? '',
      tableId: map['table_id']?.toString() ?? map['tableId']?.toString() ?? '',
      versionNumber:
          (map['version_number'] as num? ?? map['versionNumber'] as num?)
              ?.toInt() ??
          1,
      snapshot: EvolutionTable.fromMap(snapMap),
      changelog: map['changelog']?.toString(),
      isActive: map['is_active'] as bool? ?? map['isActive'] as bool? ?? true,
      publishedBy:
          map['published_by']?.toString() ??
          map['publishedBy']?.toString() ??
          '',
      publishedAt:
          DateTime.tryParse(
            map['published_at']?.toString() ??
                map['publishedAt']?.toString() ??
                '',
          )?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}
