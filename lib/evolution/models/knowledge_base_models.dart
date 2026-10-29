import 'package:flutter/foundation.dart';
import 'evolution_table_models.dart';

/// نوع المحتوى المستخرج من الصورة في مكتبة المعلومات
enum KnowledgeContentType {
  evolutionTable, // جدول تكاليف تطوير
  cardProperties, // بطاقات وخصائص وتأثيرات
  questionAnswer, // أسئلة وإجابات
  structuredText, // معلومات نصية منظمة
  imageOnly, // مجرد عرض الصورة كمرجع بدون نتائج
  custom, // نوع مخصص آخر
}

extension KnowledgeContentTypeExt on KnowledgeContentType {
  String get labelArabic {
    switch (this) {
      case KnowledgeContentType.evolutionTable:
        return 'جدول رقمي / تكاليف تطوير';
      case KnowledgeContentType.structuredText:
        return 'جدول نصي / معلومات منظمة';
      case KnowledgeContentType.cardProperties:
        return 'جدول نصوص وأرقام / بطاقات وخصائص';
      case KnowledgeContentType.custom:
        return 'نصوص أو معلومات غير منظمة / مخصص';
      case KnowledgeContentType.imageOnly:
        return 'صورة مرئية مطلوبة كما هي (تشكيلة أبطال / مرجع)';
      case KnowledgeContentType.questionAnswer:
        return 'أسئلة وإجابات';
    }
  }
}

/// سجل بطاقة مستخرجة من صورة البطاقات والخصائص (مثل بطاقات المارد)
@immutable
class EvolutionCardRecord {
  final String id;
  final int cardOrder; // ترتيب البطاقة (مثال: 1)
  final String cardName; // اسم البطاقة (مثال: «قمع الحرب»)
  final String fullAttributes; // الخصائص الكاملة (مثال: "179.4")
  final String specialEffect; // التأثير الخاص (مثال: «احتمال 100% لنزع سلاح 10% من الجنود»)
  final String rawExtractedText; // النص الأصلي المستخرج
  final List<String> keywords; // الكلمات المفتاحية
  final String referenceImageId; // معرف الصورة المرجعية
  final bool isConfirmed; // حالة المراجعة والتأكيد من المالك
  final Map<String, String> extraFields; // حقول إضافية مستخرجة

  const EvolutionCardRecord({
    required this.id,
    required this.cardOrder,
    required this.cardName,
    required this.fullAttributes,
    required this.specialEffect,
    this.rawExtractedText = '',
    this.keywords = const [],
    this.referenceImageId = '',
    this.isConfirmed = false,
    this.extraFields = const {},
  });

  EvolutionCardRecord copyWith({
    String? id,
    int? cardOrder,
    String? cardName,
    String? fullAttributes,
    String? specialEffect,
    String? rawExtractedText,
    List<String>? keywords,
    String? referenceImageId,
    bool? isConfirmed,
    Map<String, String>? extraFields,
  }) {
    return EvolutionCardRecord(
      id: id ?? this.id,
      cardOrder: cardOrder ?? this.cardOrder,
      cardName: cardName ?? this.cardName,
      fullAttributes: fullAttributes ?? this.fullAttributes,
      specialEffect: specialEffect ?? this.specialEffect,
      rawExtractedText: rawExtractedText ?? this.rawExtractedText,
      keywords: keywords ?? this.keywords,
      referenceImageId: referenceImageId ?? this.referenceImageId,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      extraFields: extraFields ?? this.extraFields,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'cardOrder': cardOrder,
        'cardName': cardName,
        'fullAttributes': fullAttributes,
        'specialEffect': specialEffect,
        'rawExtractedText': rawExtractedText,
        'keywords': keywords,
        'referenceImageId': referenceImageId,
        'isConfirmed': isConfirmed,
        'extraFields': extraFields,
      };

  factory EvolutionCardRecord.fromMap(Map<String, dynamic> map) {
    return EvolutionCardRecord(
      id: map['id']?.toString() ?? '',
      cardOrder: (map['cardOrder'] as num?)?.toInt() ?? 0,
      cardName: map['cardName']?.toString() ?? '',
      fullAttributes: map['fullAttributes']?.toString() ?? '',
      specialEffect: map['specialEffect']?.toString() ?? '',
      rawExtractedText: map['rawExtractedText']?.toString() ?? '',
      keywords: (map['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      referenceImageId: map['referenceImageId']?.toString() ?? '',
      isConfirmed: map['isConfirmed'] == true,
      extraFields: (map['extraFields'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, v?.toString() ?? ''),
          ) ??
          const {},
    );
  }
}

/// سجل سؤال وجواب تفاعلي مستخرج من الصورة
@immutable
class KnowledgeQAItem {
  final String id;
  final String question; // السؤال
  final String answer; // الإجابة المعتمدة
  final String category; // التصنيف
  final bool isConfirmed; // هل الإجابة معتمدة
  final String? sourceEntityId; // معرف البطاقة أو السجل المرتبط إن وجد
  final String? sourceField; // اسم الحقل المرجعي

  const KnowledgeQAItem({
    required this.id,
    required this.question,
    required this.answer,
    this.category = 'عام',
    this.isConfirmed = true,
    this.sourceEntityId,
    this.sourceField,
  });

  KnowledgeQAItem copyWith({
    String? id,
    String? question,
    String? answer,
    String? category,
    bool? isConfirmed,
    String? sourceEntityId,
    String? sourceField,
  }) {
    return KnowledgeQAItem(
      id: id ?? this.id,
      question: question ?? this.question,
      answer: answer ?? this.answer,
      category: category ?? this.category,
      isConfirmed: isConfirmed ?? this.isConfirmed,
      sourceEntityId: sourceEntityId ?? this.sourceEntityId,
      sourceField: sourceField ?? this.sourceField,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'question': question,
        'answer': answer,
        'category': category,
        'isConfirmed': isConfirmed,
        'sourceEntityId': sourceEntityId,
        'sourceField': sourceField,
      };

  factory KnowledgeQAItem.fromMap(Map<String, dynamic> map) {
    return KnowledgeQAItem(
      id: map['id']?.toString() ?? '',
      question: map['question']?.toString() ?? '',
      answer: map['answer']?.toString() ?? '',
      category: map['category']?.toString() ?? 'عام',
      isConfirmed: map['isConfirmed'] != false,
      sourceEntityId: map['sourceEntityId']?.toString(),
      sourceField: map['sourceField']?.toString(),
    );
  }
}

/// منشور أو صورة معتمدة داخل مكتبة الصور والمعلومات
@immutable
class KnowledgePost {
  final String id;
  final String title; // اسم المنشور أو الصورة
  final String description; // وصف الصورة للبحث
  final String publisherName; // اسم الناشر المعتمد
  final String categoryId; // معرف المجموعة أو القسم
  final KnowledgeContentType contentType; // نوع المحتوى
  final String? referenceImageBase64; // الصورة الأصلية
  final String? imageUrl; // رابط الصورة السحابية من Supabase Storage
  final String? imageFileName;
  final String? imageFingerprint; // البصمة الرقمية الفريدة لمحتوى الصورة
  final List<String> keywords; // الكلمات المفتاحية للبحث
  final EvolutionTableStatus status; // مسودة / معتمد / منشور / مخفي
  final String rawOcrText; // النص الخام المستخرج
  final List<EvolutionCardRecord> cards; // قائمة البطاقات إن وجدت
  final List<KnowledgeQAItem> qaItems; // قائمة الأسئلة والأجوبة إن وجدت
  final String? structuredText; // النص المنظم
  final String? tableId; // معرف جدول التطوير المقترن إن وجد
  final EvolutionTable? workingTable; // جدول التطوير المقترن كاملاً
  final String? associatedPersonName; // اسم الشخص المرتبط بالمحتوى (اختياري)
  final Map<String, bool> displayOptions; // خيارات ما سيظهر للاعبين قبل الحفظ
  final List<int> targetKingdoms; // قائمة أرقام الممالك المحددة المصرح لها برؤية المحتوى
  final double? originalDiscountPercentage; // نسبة الخصم الأصلية في الصورة
  final int version; // إصدار البيانات للكاش
  final DateTime createdAt;
  final DateTime updatedAt;
  final String ownerUserId;

  const KnowledgePost({
    required this.id,
    required this.title,
    this.description = '',
    required this.publisherName,
    required this.categoryId,
    this.contentType = KnowledgeContentType.cardProperties,
    this.referenceImageBase64,
    this.imageUrl,
    this.imageFileName,
    this.imageFingerprint,
    this.keywords = const [],
    this.status = EvolutionTableStatus.draft,
    this.rawOcrText = '',
    this.cards = const [],
    this.qaItems = const [],
    this.structuredText,
    this.tableId,
    this.workingTable,
    this.associatedPersonName,
    this.displayOptions = const {
      'showImage': true,
      'showAttributes': true,
      'showSpecialEffect': true,
      'showOrder': true,
      'showQA': true,
    },
    this.targetKingdoms = const [],
    this.originalDiscountPercentage,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    required this.ownerUserId,
  });

  bool get isPublished => status == EvolutionTableStatus.published;
  bool get isApproved =>
      status == EvolutionTableStatus.approved || status == EvolutionTableStatus.published;
  bool get isTargetedToKingdoms => targetKingdoms.isNotEmpty;
  bool get hasReferenceImage =>
      (referenceImageBase64 != null && referenceImageBase64!.trim().isNotEmpty) ||
      (imageUrl != null && imageUrl!.trim().isNotEmpty);

  /// فحص إمكانية الاطلاع للمستخدم وفق مملكته النشطة
  bool canViewForKingdom(int? userKingdomNumber, {bool isOwner = false}) {
    if (isOwner) return true;
    if (!isPublished) return false;
    if (targetKingdoms.isEmpty) return true;
    if (userKingdomNumber == null) return false;
    return targetKingdoms.contains(userKingdomNumber);
  }

  KnowledgePost copyWith({
    String? id,
    String? title,
    String? description,
    String? publisherName,
    String? categoryId,
    KnowledgeContentType? contentType,
    String? referenceImageBase64,
    String? imageUrl,
    String? imageFileName,
    String? imageFingerprint,
    List<String>? keywords,
    EvolutionTableStatus? status,
    String? rawOcrText,
    List<EvolutionCardRecord>? cards,
    List<KnowledgeQAItem>? qaItems,
    String? structuredText,
    String? tableId,
    EvolutionTable? workingTable,
    String? associatedPersonName,
    Map<String, bool>? displayOptions,
    List<int>? targetKingdoms,
    double? originalDiscountPercentage,
    int? version,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? ownerUserId,
  }) {
    return KnowledgePost(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      publisherName: publisherName ?? this.publisherName,
      categoryId: categoryId ?? this.categoryId,
      contentType: contentType ?? this.contentType,
      referenceImageBase64: referenceImageBase64 ?? this.referenceImageBase64,
      imageUrl: imageUrl ?? this.imageUrl,
      imageFileName: imageFileName ?? this.imageFileName,
      imageFingerprint: imageFingerprint ?? this.imageFingerprint,
      keywords: keywords ?? this.keywords,
      status: status ?? this.status,
      rawOcrText: rawOcrText ?? this.rawOcrText,
      cards: cards ?? this.cards,
      qaItems: qaItems ?? this.qaItems,
      structuredText: structuredText ?? this.structuredText,
      tableId: tableId ?? this.tableId,
      workingTable: workingTable ?? this.workingTable,
      associatedPersonName: associatedPersonName ?? this.associatedPersonName,
      displayOptions: displayOptions ?? this.displayOptions,
      targetKingdoms: targetKingdoms ?? this.targetKingdoms,
      originalDiscountPercentage:
          originalDiscountPercentage ?? this.originalDiscountPercentage,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      ownerUserId: ownerUserId ?? this.ownerUserId,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'publisherName': publisherName,
        'categoryId': categoryId,
        'contentType': contentType.name,
        'referenceImageBase64': referenceImageBase64,
        'imageUrl': imageUrl,
        'imageFileName': imageFileName,
        'imageFingerprint': imageFingerprint,
        'keywords': keywords,
        'status': status.name,
        'rawOcrText': rawOcrText,
        'cards': cards.map((c) => c.toMap()).toList(),
        'qaItems': qaItems.map((q) => q.toMap()).toList(),
        'structuredText': structuredText,
        'tableId': tableId,
        'workingTable': workingTable?.toMap(),
        'associatedPersonName': associatedPersonName,
        'displayOptions': displayOptions,
        'targetKingdoms': targetKingdoms,
        'originalDiscountPercentage': originalDiscountPercentage,
        'version': version,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'ownerUserId': ownerUserId,
      };

  factory KnowledgePost.fromMap(Map<String, dynamic> map) {
    final rawKingdoms = map['targetKingdoms'] ??
        (map['displayOptions'] is Map ? map['displayOptions']['targetKingdoms'] : null);
    final List<int> parsedKingdoms = [];
    if (rawKingdoms is List) {
      for (final k in rawKingdoms) {
        final parsed = int.tryParse(k.toString());
        if (parsed != null && !parsedKingdoms.contains(parsed)) {
          parsedKingdoms.add(parsed);
        }
      }
    }

    return KnowledgePost(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      publisherName: map['publisherName']?.toString() ?? 'الناشر الرسمي',
      categoryId: map['categoryId']?.toString() ?? '',
      contentType: KnowledgeContentType.values.firstWhere(
        (c) => c.name == map['contentType'],
        orElse: () => KnowledgeContentType.cardProperties,
      ),
      referenceImageBase64: map['referenceImageBase64']?.toString(),
      imageUrl: map['imageUrl']?.toString(),
      imageFileName: map['imageFileName']?.toString(),
      imageFingerprint: map['imageFingerprint']?.toString(),
      keywords: (map['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      status: EvolutionTableStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => EvolutionTableStatus.draft,
      ),
      rawOcrText: map['rawOcrText']?.toString() ?? '',
      cards: (map['cards'] as List<dynamic>?)
              ?.map((c) => EvolutionCardRecord.fromMap(c as Map<String, dynamic>))
              .toList() ??
          const [],
      qaItems: (map['qaItems'] as List<dynamic>?)
              ?.map((q) => KnowledgeQAItem.fromMap(q as Map<String, dynamic>))
              .toList() ??
          const [],
      structuredText: map['structuredText']?.toString(),
      tableId: map['tableId']?.toString(),
      workingTable: map['workingTable'] != null && map['workingTable'] is Map
          ? EvolutionTable.fromMap(
              Map<String, dynamic>.from(map['workingTable'] as Map),
            )
          : null,
      associatedPersonName: map['associatedPersonName']?.toString(),
      displayOptions: (map['displayOptions'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, v == true),
          ) ??
          const {
            'showImage': true,
            'showAttributes': true,
            'showSpecialEffect': true,
            'showOrder': true,
            'showQA': true,
          },
      targetKingdoms: parsedKingdoms,
      originalDiscountPercentage:
          (map['originalDiscountPercentage'] as num?)?.toDouble(),
      version: (map['version'] as num?)?.toInt() ?? 1,
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      ownerUserId: map['ownerUserId']?.toString() ?? '',
    );
  }
}

/// نتيجة استعادة التكلفة الأصلية من صورة مخفضة
@immutable
class DiscountRestorationResult {
  final num visibleCost;
  final double originalDiscountPercentage;
  final num restoredOriginalCost;
  final bool hasRoundingWarning;
  final String formulaExplanationArabic;

  const DiscountRestorationResult({
    required this.visibleCost,
    required this.originalDiscountPercentage,
    required this.restoredOriginalCost,
    this.hasRoundingWarning = true,
    required this.formulaExplanationArabic,
  });
}

/// مدخلات استنتاج نسبة الخصم لمستوى محدد
@immutable
class DerivedDiscountInput {
  final int level;
  final num visiblePrice;
  final num referenceOriginalPrice;

  const DerivedDiscountInput({
    required this.level,
    required this.visiblePrice,
    required this.referenceOriginalPrice,
  });
}

/// نتيجة استنتاج نسبة الخصم من السعر الفعلي لمستوى
@immutable
class DerivedDiscountResult {
  final int level;
  final num visiblePrice;
  final num referenceOriginalPrice;
  final double derivedDiscountPercentage;
  final bool isEstimated;

  const DerivedDiscountResult({
    required this.level,
    required this.visiblePrice,
    required this.referenceOriginalPrice,
    required this.derivedDiscountPercentage,
    this.isEstimated = true,
  });
}

/// نتيجة مقارنة نسب الخصم عبر عدة مستويات للتحقق من الاتساق
@immutable
class MultiLevelDiscountComparison {
  final List<DerivedDiscountResult> results;
  final bool isConsistent;
  final double averageDiscountPercentage;
  final String statusDescriptionArabic;

  const MultiLevelDiscountComparison({
    required this.results,
    required this.isConsistent,
    required this.averageDiscountPercentage,
    required this.statusDescriptionArabic,
  });
}
