import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تعريف مصدر معلومات أو مشهور يديره المالك (الحزمة 1)
class OwnerInfoSourceDef {
  final String id;
  final String name;
  final String description;
  final String imageRef;
  final bool isCelebrity;
  final bool isEnabled;
  final int order;

  const OwnerInfoSourceDef({
    required this.id,
    required this.name,
    this.description = '',
    this.imageRef = '',
    this.isCelebrity = true,
    this.isEnabled = true,
    this.order = 10,
  });

  OwnerInfoSourceDef copyWith({
    String? name,
    String? description,
    String? imageRef,
    bool? isCelebrity,
    bool? isEnabled,
    int? order,
  }) =>
      OwnerInfoSourceDef(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        imageRef: imageRef ?? this.imageRef,
        isCelebrity: isCelebrity ?? this.isCelebrity,
        isEnabled: isEnabled ?? this.isEnabled,
        order: order ?? this.order,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'image_ref': imageRef,
        'is_celebrity': isCelebrity,
        'is_enabled': isEnabled,
        'order': order,
      };

  factory OwnerInfoSourceDef.fromMap(Map<String, dynamic> map) =>
      OwnerInfoSourceDef(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        description: map['description']?.toString() ?? '',
        imageRef: map['image_ref']?.toString() ?? '',
        isCelebrity: map['is_celebrity'] as bool? ?? true,
        isEnabled: map['is_enabled'] as bool? ?? true,
        order: (map['order'] as num?)?.toInt() ?? 10,
      );
}

const List<OwnerInfoSourceDef> kInitialApprovedInfoSources = [
  OwnerInfoSourceDef(id: 'src_haboub_alnoor', name: 'هبوب النود', order: 1),
  OwnerInfoSourceDef(id: 'src_ayoush', name: 'عيوش', order: 2),
  OwnerInfoSourceDef(id: 'src_amoula', name: 'أمولة', order: 3),
  OwnerInfoSourceDef(id: 'src_malak', name: 'ملح', order: 4),
];

/// أنواع الجداول والمحتوى الموحدة القابلة للتوسع (§4 و الحزمة 1)
enum OwnerTableType {
  referenceInfo, // مرجعي ومعلوماتي (للقراءة فقط دون حاسبة)
  evolutionCost, // تكاليف التطوير
  tierTransition, // الانتقال بين الرتب
  levelUnlock, // فتح الميزات حسب المستوى
  requirementsConditions, // المتطلبات والشروط
  ratesAndDiscounts, // المعدلات والخصومات المرجعية
  textGuide, // المعلومات والشروحات النصية
  referenceImage, // الصور المرجعية
  mixed, // مختلط
}

extension OwnerTableTypeExt on OwnerTableType {
  String get labelArabic => switch (this) {
        OwnerTableType.referenceInfo => 'جدول مرجعي ومعلوماتي',
        OwnerTableType.evolutionCost => 'جدول تكاليف التطوير',
        OwnerTableType.tierTransition => 'جدول الانتقال بين الرتب',
        OwnerTableType.levelUnlock => 'جدول فتح الميزات حسب المستوى',
        OwnerTableType.requirementsConditions => 'جدول المتطلبات والشروط',
        OwnerTableType.ratesAndDiscounts => 'جدول المعدلات والخصومات المرجعية',
        OwnerTableType.textGuide => 'معلومة / شرح نصي',
        OwnerTableType.referenceImage => 'صورة مرجعية',
        OwnerTableType.mixed => 'محتوى مختلط',
      };

  bool get isReferenceOnly =>
      this == OwnerTableType.referenceInfo ||
      this == OwnerTableType.textGuide ||
      this == OwnerTableType.referenceImage;
}

enum OwnerTableStatus { draft, published, disabled }

extension OwnerTableStatusExt on OwnerTableStatus {
  String get labelArabic => switch (this) {
        OwnerTableStatus.draft => 'مسودة',
        OwnerTableStatus.published => 'منشور',
        OwnerTableStatus.disabled => 'معطل',
      };
}

enum OwnerTableColumnDataType {
  integer,
  decimal,
  text,
  level,
  tier,
  percentage,
  duration,
  choice,
  boolean,
  imageRef,
  conditionalReq,
}

extension OwnerTableColumnDataTypeExt on OwnerTableColumnDataType {
  String get labelArabic => switch (this) {
        OwnerTableColumnDataType.integer => 'رقم صحيح',
        OwnerTableColumnDataType.decimal => 'رقم عشري',
        OwnerTableColumnDataType.text => 'نص',
        OwnerTableColumnDataType.level => 'مستوى',
        OwnerTableColumnDataType.tier => 'رتبة',
        OwnerTableColumnDataType.percentage => 'نسبة مئوية %',
        OwnerTableColumnDataType.duration => 'مدة زمنية',
        OwnerTableColumnDataType.choice => 'اختيار',
        OwnerTableColumnDataType.boolean => 'نعم / لا',
        OwnerTableColumnDataType.imageRef => 'صورة / مرجع صورة',
        OwnerTableColumnDataType.conditionalReq => 'متطلب مشروط',
      };

  bool get isNumeric =>
      this == OwnerTableColumnDataType.integer ||
      this == OwnerTableColumnDataType.decimal ||
      this == OwnerTableColumnDataType.level ||
      this == OwnerTableColumnDataType.percentage;
}

/// دور العمود في التهيئة للحاسبات المستقبلية (§15)
enum OwnerTableColumnCalcRole {
  none,
  levelOrTier,
  cost,
  material,
  condition,
  referenceValue,
  percentage,
  time,
}

extension OwnerTableColumnCalcRoleExt on OwnerTableColumnCalcRole {
  String get labelArabic => switch (this) {
        OwnerTableColumnCalcRole.none => 'عرض فقط',
        OwnerTableColumnCalcRole.levelOrTier => 'المستوى / الرتبة',
        OwnerTableColumnCalcRole.cost => 'التكلفة',
        OwnerTableColumnCalcRole.material => 'المادة',
        OwnerTableColumnCalcRole.condition => 'الشرط',
        OwnerTableColumnCalcRole.referenceValue => 'القيمة المرجعية',
        OwnerTableColumnCalcRole.percentage => 'النسبة',
        OwnerTableColumnCalcRole.time => 'الوقت',
      };
}

/// تعريف عمود مستقل بمفتاح ثابت (§6)
class OwnerTableColumnDef {
  final String columnKey; // مفتاح داخلي ثابت لا يتأثر بتغيير الاسم العربي
  final String name;
  final OwnerTableColumnDataType dataType;
  final String unit;
  final List<int> multipliers;
  final bool allowDecimal;
  final List<String> options;
  final double? minValue;
  final double? maxValue;
  final bool isRequired;
  final String missingValueDisplay;
  final bool sortable;
  final bool summable;
  final bool calculable;
  final String? linkedBagItemKey;
  final String? linkedPlayerFieldKey;
  final bool visibleToPlayer;
  final bool visibleInCalculator;
  final OwnerTableColumnCalcRole roleInCalculation;

  const OwnerTableColumnDef({
    required this.columnKey,
    required this.name,
    required this.dataType,
    this.unit = '',
    this.multipliers = const [1],
    this.allowDecimal = false,
    this.options = const [],
    this.minValue,
    this.maxValue,
    this.isRequired = false,
    this.missingValueDisplay = '—',
    this.sortable = true,
    this.summable = false,
    this.calculable = false,
    this.linkedBagItemKey,
    this.linkedPlayerFieldKey,
    this.visibleToPlayer = true,
    this.visibleInCalculator = false,
    this.roleInCalculation = OwnerTableColumnCalcRole.none,
  });

  Map<String, dynamic> toMap() => {
        'column_key': columnKey,
        'name': name,
        'data_type': dataType.name,
        'unit': unit,
        'multipliers': multipliers,
        'allow_decimal': allowDecimal,
        'options': options,
        'min_value': minValue,
        'max_value': maxValue,
        'is_required': isRequired,
        'missing_value_display': missingValueDisplay,
        'sortable': sortable,
        'summable': summable,
        'calculable': calculable,
        'linked_bag_item_key': linkedBagItemKey,
        'linked_player_field_key': linkedPlayerFieldKey,
        'visible_to_player': visibleToPlayer,
        'visible_in_calculator': visibleInCalculator,
        'role_in_calculation': roleInCalculation.name,
      };

  factory OwnerTableColumnDef.fromMap(Map<String, dynamic> map) {
    final dtName = map['data_type']?.toString() ?? 'text';
    final roleName = map['role_in_calculation']?.toString() ?? 'none';
    return OwnerTableColumnDef(
      columnKey: map['column_key']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      dataType: OwnerTableColumnDataType.values.firstWhere(
        (e) => e.name == dtName,
        orElse: () => OwnerTableColumnDataType.text,
      ),
      unit: map['unit']?.toString() ?? '',
      multipliers: (map['multipliers'] as List<dynamic>? ?? const [1])
          .map((e) => (e as num).toInt())
          .toList(),
      allowDecimal: map['allow_decimal'] as bool? ?? false,
      options: (map['options'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      minValue: (map['min_value'] as num?)?.toDouble(),
      maxValue: (map['max_value'] as num?)?.toDouble(),
      isRequired: map['is_required'] as bool? ?? false,
      missingValueDisplay: map['missing_value_display']?.toString() ?? '—',
      sortable: map['sortable'] as bool? ?? true,
      summable: map['summable'] as bool? ?? false,
      calculable: map['calculable'] as bool? ?? false,
      linkedBagItemKey: map['linked_bag_item_key']?.toString(),
      linkedPlayerFieldKey: map['linked_player_field_key']?.toString(),
      visibleToPlayer: map['visible_to_player'] as bool? ?? true,
      visibleInCalculator: map['visible_in_calculator'] as bool? ?? false,
      roleInCalculation: OwnerTableColumnCalcRole.values.firstWhere(
        (e) => e.name == roleName,
        orElse: () => OwnerTableColumnCalcRole.none,
      ),
    );
  }
}

/// صف جدول يدعم القيم المفقودة (null) والصفر الصريح (0) دون اشتراط كل الأعمدة (§7)
class OwnerTableRowDef {
  final String id;
  final int order;
  final Map<String, dynamic> cells;
  final String notes;
  final bool isReferenced;

  const OwnerTableRowDef({
    required this.id,
    required this.order,
    required this.cells,
    this.notes = '',
    this.isReferenced = false,
  });

  OwnerTableRowDef copyWith({
    int? order,
    Map<String, dynamic>? cells,
    String? notes,
    bool? isReferenced,
  }) =>
      OwnerTableRowDef(
        id: id,
        order: order ?? this.order,
        cells: cells ?? this.cells,
        notes: notes ?? this.notes,
        isReferenced: isReferenced ?? this.isReferenced,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'order': order,
        'cells': cells,
        'notes': notes,
        'is_referenced': isReferenced,
      };

  factory OwnerTableRowDef.fromMap(Map<String, dynamic> map) =>
      OwnerTableRowDef(
        id: map['id']?.toString() ?? '',
        order: (map['order'] as num?)?.toInt() ?? 0,
        cells: Map<String, dynamic>.from((map['cells'] as Map?) ?? const {}),
        notes: map['notes']?.toString() ?? '',
        isReferenced: map['is_referenced'] as bool? ?? false,
      );
}

/// تعريف خصم مشروط منفصل عن التكلفة الأساسية للجدول (§11)
class OwnerTableDiscountDef {
  final String id;
  final String name;
  final String discountType; // percentage | conditional
  final String affectedColumnKey;
  final double percentage;
  final String affectedCategory;
  final String levelRange;
  final String tierRange;
  final String conditionText;
  final DateTime? startDateUtc;
  final DateTime? endDateUtc;
  final bool isEnabled;

  const OwnerTableDiscountDef({
    required this.id,
    required this.name,
    this.discountType = 'percentage',
    required this.affectedColumnKey,
    required this.percentage,
    this.affectedCategory = '',
    this.levelRange = '',
    this.tierRange = '',
    this.conditionText = '',
    this.startDateUtc,
    this.endDateUtc,
    this.isEnabled = true,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'discount_type': discountType,
        'affected_column_key': affectedColumnKey,
        'percentage': percentage,
        'affected_category': affectedCategory,
        'level_range': levelRange,
        'tier_range': tierRange,
        'condition_text': conditionText,
        'start_date_utc': startDateUtc?.toIso8601String(),
        'end_date_utc': endDateUtc?.toIso8601String(),
        'is_enabled': isEnabled,
      };

  factory OwnerTableDiscountDef.fromMap(Map<String, dynamic> map) =>
      OwnerTableDiscountDef(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        discountType: map['discount_type']?.toString() ?? 'percentage',
        affectedColumnKey: map['affected_column_key']?.toString() ?? '',
        percentage: (map['percentage'] as num?)?.toDouble() ?? 0,
        affectedCategory: map['affected_category']?.toString() ?? '',
        levelRange: map['level_range']?.toString() ?? '',
        tierRange: map['tier_range']?.toString() ?? '',
        conditionText: map['condition_text']?.toString() ?? '',
        startDateUtc: map['start_date_utc'] != null
            ? DateTime.tryParse(map['start_date_utc'].toString())?.toUtc()
            : null,
        endDateUtc: map['end_date_utc'] != null
            ? DateTime.tryParse(map['end_date_utc'].toString())?.toUtc()
            : null,
        isEnabled: map['is_enabled'] as bool? ?? true,
      );
}

/// نسخة محفوظة من جدول سابق عند تعديل البيانات المؤثرة على الحسابات (§5)
class OwnerTableVersionSnapshot {
  final int version;
  final DateTime savedAtUtc;
  final List<OwnerTableColumnDef> columns;
  final List<OwnerTableRowDef> rows;

  const OwnerTableVersionSnapshot({
    required this.version,
    required this.savedAtUtc,
    required this.columns,
    required this.rows,
  });

  Map<String, dynamic> toMap() => {
        'version': version,
        'saved_at_utc': savedAtUtc.toIso8601String(),
        'columns': columns.map((e) => e.toMap()).toList(),
        'rows': rows.map((e) => e.toMap()).toList(),
      };

  factory OwnerTableVersionSnapshot.fromMap(Map<String, dynamic> map) =>
      OwnerTableVersionSnapshot(
        version: (map['version'] as num?)?.toInt() ?? 1,
        savedAtUtc: DateTime.tryParse(map['saved_at_utc']?.toString() ?? '')
                ?.toUtc() ??
            DateTime.now().toUtc(),
        columns: (map['columns'] as List<dynamic>? ?? const [])
            .map((e) =>
                OwnerTableColumnDef.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        rows: (map['rows'] as List<dynamic>? ?? const [])
            .map((e) =>
                OwnerTableRowDef.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// تعريف جدول معلومات أو تطوير موحد يديره المالك (§5)
class OwnerDynamicTableDef {
  final String id;
  final String name;
  final String description;
  final String category;
  final String subcategory;
  final OwnerTableType tableType;
  final String source;
  final String? sourceId;
  final String ownerOrExpertName;
  final DateTime lastUpdatedUtc;
  final int displayOrder;
  final OwnerTableStatus status;
  final bool usableInCalculations;
  final String notes;
  final String textBody;
  final String originalText;
  final String translatedText;
  final String originalImageRef;
  final List<String> uncertainCells;
  final int version;
  final List<OwnerTableColumnDef> columns;
  final List<OwnerTableRowDef> rows;
  final List<OwnerTableDiscountDef> discounts;
  final List<OwnerTableVersionSnapshot> previousVersions;

  const OwnerDynamicTableDef({
    required this.id,
    required this.name,
    this.description = '',
    this.category = 'أقسام التطوير',
    this.subcategory = '',
    this.tableType = OwnerTableType.referenceInfo,
    this.source = '',
    this.sourceId,
    this.ownerOrExpertName = '',
    required this.lastUpdatedUtc,
    this.displayOrder = 100,
    this.status = OwnerTableStatus.draft,
    this.usableInCalculations = false,
    this.notes = '',
    this.textBody = '',
    this.originalText = '',
    this.translatedText = '',
    this.originalImageRef = '',
    this.uncertainCells = const [],
    this.version = 1,
    this.columns = const [],
    this.rows = const [],
    this.discounts = const [],
    this.previousVersions = const [],
  });

  OwnerDynamicTableDef copyWith({
    String? name,
    String? description,
    String? category,
    String? subcategory,
    OwnerTableType? tableType,
    String? source,
    String? sourceId,
    String? ownerOrExpertName,
    DateTime? lastUpdatedUtc,
    int? displayOrder,
    OwnerTableStatus? status,
    bool? usableInCalculations,
    String? notes,
    String? textBody,
    String? originalText,
    String? translatedText,
    String? originalImageRef,
    List<String>? uncertainCells,
    int? version,
    List<OwnerTableColumnDef>? columns,
    List<OwnerTableRowDef>? rows,
    List<OwnerTableDiscountDef>? discounts,
    List<OwnerTableVersionSnapshot>? previousVersions,
  }) =>
      OwnerDynamicTableDef(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        category: category ?? this.category,
        subcategory: subcategory ?? this.subcategory,
        tableType: tableType ?? this.tableType,
        source: source ?? this.source,
        sourceId: sourceId ?? this.sourceId,
        ownerOrExpertName: ownerOrExpertName ?? this.ownerOrExpertName,
        lastUpdatedUtc: lastUpdatedUtc ?? this.lastUpdatedUtc,
        displayOrder: displayOrder ?? this.displayOrder,
        status: status ?? this.status,
        usableInCalculations: usableInCalculations ?? this.usableInCalculations,
        notes: notes ?? this.notes,
        textBody: textBody ?? this.textBody,
        originalText: originalText ?? this.originalText,
        translatedText: translatedText ?? this.translatedText,
        originalImageRef: originalImageRef ?? this.originalImageRef,
        uncertainCells: uncertainCells ?? this.uncertainCells,
        version: version ?? this.version,
        columns: columns ?? this.columns,
        rows: rows ?? this.rows,
        discounts: discounts ?? this.discounts,
        previousVersions: previousVersions ?? this.previousVersions,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'subcategory': subcategory,
        'table_type': tableType.name,
        'source': source,
        if (sourceId != null) 'source_id': sourceId,
        'owner_or_expert_name': ownerOrExpertName,
        'last_updated_utc': lastUpdatedUtc.toIso8601String(),
        'display_order': displayOrder,
        'status': status.name,
        'usable_in_calculations': usableInCalculations,
        'notes': notes,
        'text_body': textBody,
        'original_text': originalText,
        'translated_text': translatedText,
        'original_image_ref': originalImageRef,
        'uncertain_cells': uncertainCells,
        'version': version,
        'columns': columns.map((e) => e.toMap()).toList(),
        'rows': rows.map((e) => e.toMap()).toList(),
        'discounts': discounts.map((e) => e.toMap()).toList(),
        'previous_versions': previousVersions.map((e) => e.toMap()).toList(),
      };

  factory OwnerDynamicTableDef.fromMap(Map<String, dynamic> map) {
    final ttName = map['table_type']?.toString() ?? 'referenceInfo';
    final stName = map['status']?.toString() ?? 'draft';
    return OwnerDynamicTableDef(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      category: map['category']?.toString() ?? 'أقسام التطوير',
      subcategory: map['subcategory']?.toString() ?? '',
      tableType: OwnerTableType.values.firstWhere(
        (e) => e.name == ttName,
        orElse: () => OwnerTableType.referenceInfo,
      ),
      source: map['source']?.toString() ?? '',
      sourceId: map['source_id']?.toString(),
      ownerOrExpertName: map['owner_or_expert_name']?.toString() ?? '',
      lastUpdatedUtc: DateTime.tryParse(map['last_updated_utc']?.toString() ?? '')
              ?.toUtc() ??
          DateTime.now().toUtc(),
      displayOrder: (map['display_order'] as num?)?.toInt() ?? 100,
      status: OwnerTableStatus.values.firstWhere(
        (e) => e.name == stName,
        orElse: () => OwnerTableStatus.draft,
      ),
      usableInCalculations: map['usable_in_calculations'] as bool? ?? false,
      notes: map['notes']?.toString() ?? '',
      textBody: map['text_body']?.toString() ?? '',
      originalText: map['original_text']?.toString() ?? '',
      translatedText: map['translated_text']?.toString() ?? '',
      originalImageRef: map['original_image_ref']?.toString() ?? '',
      uncertainCells: (map['uncertain_cells'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      version: (map['version'] as num?)?.toInt() ?? 1,
      columns: (map['columns'] as List<dynamic>? ?? const [])
          .map((e) =>
              OwnerTableColumnDef.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      rows: (map['rows'] as List<dynamic>? ?? const [])
          .map((e) =>
              OwnerTableRowDef.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      discounts: (map['discounts'] as List<dynamic>? ?? const [])
          .map((e) => OwnerTableDiscountDef.fromMap(
              Map<String, dynamic>.from(e as Map)))
          .toList(),
      previousVersions: (map['previous_versions'] as List<dynamic>? ?? const [])
          .map((e) => OwnerTableVersionSnapshot.fromMap(
              Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class ImportPreviewItem {
  final OwnerDynamicTableDef table;
  final String? duplicateOfTableId;
  final List<String> unlinkedMaterials;
  final List<String> uncertainCells;
  final List<String> errors;

  const ImportPreviewItem({
    required this.table,
    this.duplicateOfTableId,
    this.unlinkedMaterials = const [],
    this.uncertainCells = const [],
    this.errors = const [],
  });
}

class ImportPreviewResult {
  final String fileHash;
  final bool isDuplicateFile;
  final List<ImportPreviewItem> items;
  final List<String> globalErrors;

  const ImportPreviewResult({
    required this.fileHash,
    required this.isDuplicateFile,
    required this.items,
    this.globalErrors = const [],
  });
}

class ImportReportResult {
  final int importedTablesCount;
  final int importedInfoCount;
  final int totalRows;
  final int totalCells;
  final List<String> errors;
  final List<String> duplicates;
  final List<String> unlinkedMaterials;
  final int uncertainCellsCount;

  const ImportReportResult({
    required this.importedTablesCount,
    required this.importedInfoCount,
    required this.totalRows,
    required this.totalCells,
    this.errors = const [],
    this.duplicates = const [],
    this.unlinkedMaterials = const [],
    this.uncertainCellsCount = 0,
  });
}

/// خدمة إدارة جداول المعلومات والتطوير القابلة للتوسع من واجهة المالك
class OwnerDynamicTablesService extends ChangeNotifier {
  static final OwnerDynamicTablesService instance =
      OwnerDynamicTablesService._();
  OwnerDynamicTablesService._();

  static const _storageKey = 'owner_dynamic_tables_v1';
  static const _sourcesKey = 'owner_info_sources_v1';
  static const _hashesKey = 'owner_imported_file_hashes_v1';

  final List<OwnerDynamicTableDef> _tables = [];
  final List<OwnerInfoSourceDef> _sources = [];
  final Set<String> _importedFileHashes = {};
  bool _loaded = false;

  List<OwnerDynamicTableDef> get tables => List.unmodifiable(_tables);
  List<OwnerInfoSourceDef> get sources => List.unmodifiable(_sources);
  List<OwnerInfoSourceDef> get enabledSources =>
      _sources.where((s) => s.isEnabled).toList()
        ..sort((a, b) => a.order.compareTo(b.order));

  List<OwnerDynamicTableDef> get publishedTables => _tables
      .where((t) => t.status == OwnerTableStatus.published)
      .toList()
    ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

  void clearForTesting() {
    _tables.clear();
    _sources.clear();
    _importedFileHashes.clear();
    _loaded = false;
  }

  Future<void> ensureLoaded({bool forceReload = false}) async {
    if (_loaded && !forceReload) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    _tables.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        for (final item in (jsonDecode(raw) as List<dynamic>)) {
          _tables.add(
            OwnerDynamicTableDef.fromMap(
              Map<String, dynamic>.from(item as Map),
            ),
          );
        }
      } catch (_) {}
    }

    _sources.clear();
    final rawSrc = prefs.getString(_sourcesKey);
    if (rawSrc != null && rawSrc.isNotEmpty) {
      try {
        for (final item in (jsonDecode(rawSrc) as List<dynamic>)) {
          _sources.add(
            OwnerInfoSourceDef.fromMap(
              Map<String, dynamic>.from(item as Map),
            ),
          );
        }
      } catch (_) {}
    }
    if (_sources.isEmpty) {
      _sources.addAll(kInitialApprovedInfoSources);
    }

    _importedFileHashes.clear();
    for (final h in (prefs.getStringList(_hashesKey) ?? const <String>[])) {
      _importedFileHashes.add(h);
    }

    _tables.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    _sources.sort((a, b) => a.order.compareTo(b.order));
    _loaded = true;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_tables.map((e) => e.toMap()).toList()),
    );
    await prefs.setString(
      _sourcesKey,
      jsonEncode(_sources.map((e) => e.toMap()).toList()),
    );
    await prefs.setStringList(_hashesKey, _importedFileHashes.toList());
  }

  Future<void> saveSource(OwnerInfoSourceDef source) async {
    await ensureLoaded();
    final idx = _sources.indexWhere((s) => s.id == source.id);
    if (idx >= 0) {
      _sources[idx] = source;
    } else {
      _sources.add(source);
    }
    _sources.sort((a, b) => a.order.compareTo(b.order));
    await _persist();
    notifyListeners();
  }

  Future<void> toggleSource(String sourceId, bool enabled) async {
    await ensureLoaded();
    final idx = _sources.indexWhere((s) => s.id == sourceId);
    if (idx < 0) return;
    _sources[idx] = _sources[idx].copyWith(isEnabled: enabled);
    await _persist();
    notifyListeners();
  }

  /// معاينة حزمة استيراد (JSON / CSV / TSV / Excel XML) قبل الاعتماد دون تعديل المخزون أو النشر التلقائي (الحزمة 2)
  Future<ImportPreviewResult> previewImportBundle(
    String rawContent, {
    required String format, // json | csv | tsv | excel_xml
    List<String> knownBagItemKeys = const [],
  }) async {
    await ensureLoaded();
    final fileHash = sha256.convert(utf8.encode(rawContent.trim())).toString();
    final isDupFile = _importedFileHashes.contains(fileHash);
    final items = <ImportPreviewItem>[];
    final globalErrors = <String>[];

    try {
      if (format == 'json') {
        final decoded = jsonDecode(rawContent);
        final list = decoded is List
            ? decoded
            : (decoded is Map && decoded['tables'] is List)
                ? decoded['tables'] as List
                : [decoded];
        for (var i = 0; i < list.length; i++) {
          final m = Map<String, dynamic>.from(list[i] as Map);
          final parsed = OwnerDynamicTableDef.fromMap({
            ...m,
            'id': (m['id']?.toString().isNotEmpty ?? false)
                ? m['id'].toString()
                : 'imp_${DateTime.now().microsecondsSinceEpoch}_$i',
            'status': 'draft', // يُحفظ كمسودة دائماً
          });
          items.add(_buildPreviewItem(parsed, knownBagItemKeys));
        }
      } else if (format == 'excel_xml') {
        final rowsList = <List<String>>[];
        final rowMatches = RegExp(r'<Row[^>]*>([\s\S]*?)<\/Row>', caseSensitive: false)
            .allMatches(rawContent);
        for (final rm in rowMatches) {
          final cells = <String>[];
          final dataMatches = RegExp(r'<Data[^>]*>([\s\S]*?)<\/Data>', caseSensitive: false)
              .allMatches(rm.group(1) ?? '');
          for (final dm in dataMatches) {
            cells.add((dm.group(1) ?? '').trim());
          }
          if (cells.isNotEmpty) rowsList.add(cells);
        }
        if (rowsList.isEmpty) {
          globalErrors.add('لم يتم العثور على صفوف صالحة في ملف Excel XML.');
        } else {
          final headers = rowsList.first;
          final cols = [
            for (var c = 0; c < headers.length; c++)
              OwnerTableColumnDef(
                columnKey: 'col_$c',
                name: headers[c].isEmpty ? 'عمود ${c + 1}' : headers[c],
                dataType: OwnerTableColumnDataType.text,
              ),
          ];
          final tsv = rowsList.skip(1).map((r) => r.join('\t')).join('\n');
          final parsedRows = parseTabularPaste(tsv, cols);
          final tbl = OwnerDynamicTableDef(
            id: 'imp_xls_${DateTime.now().microsecondsSinceEpoch}',
            name: 'جدول Excel مستورد',
            lastUpdatedUtc: DateTime.now().toUtc(),
            status: OwnerTableStatus.draft,
            columns: cols,
            rows: parsedRows,
          );
          items.add(_buildPreviewItem(tbl, knownBagItemKeys));
        }
      } else {
        // CSV / TSV
        final sep = format == 'tsv' || rawContent.contains('\t') ? '\t' : ',';
        final lines = rawContent
            .split(RegExp(r'\r?\n'))
            .where((l) => l.trim().isNotEmpty)
            .toList();
        if (lines.isEmpty) {
          globalErrors.add('الملف فارغ.');
        } else {
          final headers = lines.first.split(sep).map((e) => e.trim()).toList();
          final cols = [
            for (var c = 0; c < headers.length; c++)
              OwnerTableColumnDef(
                columnKey: 'col_$c',
                name: headers[c].isEmpty ? 'عمود ${c + 1}' : headers[c],
                dataType: c == 0
                    ? OwnerTableColumnDataType.level
                    : OwnerTableColumnDataType.decimal,
              ),
          ];
          final body = lines.skip(1).join('\n');
          final parsedRows = parseTabularPaste(body, cols);
          final tbl = OwnerDynamicTableDef(
            id: 'imp_csv_${DateTime.now().microsecondsSinceEpoch}',
            name: 'جدول ${format.toUpperCase()} مستورد',
            lastUpdatedUtc: DateTime.now().toUtc(),
            status: OwnerTableStatus.draft,
            columns: cols,
            rows: parsedRows,
          );
          items.add(_buildPreviewItem(tbl, knownBagItemKeys));
        }
      }
    } catch (e) {
      globalErrors.add('تعذر تحليل بيانات الاستيراد: $e');
    }

    return ImportPreviewResult(
      fileHash: fileHash,
      isDuplicateFile: isDupFile,
      items: items,
      globalErrors: globalErrors,
    );
  }

  ImportPreviewItem _buildPreviewItem(
    OwnerDynamicTableDef tbl,
    List<String> knownBagItemKeys,
  ) {
    final dup = _tables
        .where((t) => t.name.trim() == tbl.name.trim())
        .firstOrNull;
    final unlinked = <String>[];
    for (final col in tbl.columns) {
      if (col.linkedBagItemKey != null &&
          col.linkedBagItemKey!.isNotEmpty &&
          !knownBagItemKeys.contains(col.linkedBagItemKey)) {
        unlinked.add(col.linkedBagItemKey!);
      }
    }
    return ImportPreviewItem(
      table: tbl,
      duplicateOfTableId: dup?.id,
      unlinkedMaterials: unlinked,
      uncertainCells: tbl.uncertainCells,
    );
  }

  /// اعتماد الاستيراد كمسودات مع إرجاع تقرير مفصل ومنع الاستيراد المكرر الصامت
  Future<ImportReportResult> commitImportBundle(
    ImportPreviewResult preview, {
    bool allowDuplicateFile = false,
    Map<String, String> materialLinks = const {},
  }) async {
    await ensureLoaded();
    if (preview.isDuplicateFile && !allowDuplicateFile) {
      return ImportReportResult(
        importedTablesCount: 0,
        importedInfoCount: 0,
        totalRows: 0,
        totalCells: 0,
        errors: const ['تم استيراد هذا الملف مسبقاً (تم إيقاف التكرار).'],
        duplicates: [preview.fileHash],
      );
    }

    var tablesCount = 0;
    var infoCount = 0;
    var totalRows = 0;
    var totalCells = 0;
    var uncertainCount = 0;
    final duplicates = <String>[];
    final unlinked = <String>[];

    for (final item in preview.items) {
      var tbl = item.table.copyWith(status: OwnerTableStatus.draft);
      if (materialLinks.isNotEmpty) {
        final nextCols = tbl.columns.map((c) {
          final mapped = c.linkedBagItemKey != null
              ? materialLinks[c.linkedBagItemKey!]
              : null;
          if (mapped == null) return c;
          return OwnerTableColumnDef(
            columnKey: c.columnKey,
            name: c.name,
            dataType: c.dataType,
            unit: c.unit,
            multipliers: c.multipliers,
            allowDecimal: c.allowDecimal,
            options: c.options,
            minValue: c.minValue,
            maxValue: c.maxValue,
            isRequired: c.isRequired,
            missingValueDisplay: c.missingValueDisplay,
            sortable: c.sortable,
            summable: c.summable,
            calculable: c.calculable,
            linkedBagItemKey: mapped,
            linkedPlayerFieldKey: c.linkedPlayerFieldKey,
            visibleToPlayer: c.visibleToPlayer,
            visibleInCalculator: c.visibleInCalculator,
            roleInCalculation: c.roleInCalculation,
          );
        }).toList();
        tbl = tbl.copyWith(columns: nextCols);
      }
      if (item.duplicateOfTableId != null) {
        duplicates.add(tbl.name);
        // لا نحذف أو ندمج تلقائياً: نحفظ نسخة مستقلة للمراجعة
        tbl = OwnerDynamicTableDef(
          id: '${tbl.id}_dup_${DateTime.now().microsecondsSinceEpoch}',
          name: '${tbl.name} (مستورد للمراجعة)',
          description: tbl.description,
          category: tbl.category,
          subcategory: tbl.subcategory,
          tableType: tbl.tableType,
          source: tbl.source,
          sourceId: tbl.sourceId,
          ownerOrExpertName: tbl.ownerOrExpertName,
          lastUpdatedUtc: DateTime.now().toUtc(),
          status: OwnerTableStatus.draft,
          usableInCalculations: tbl.usableInCalculations,
          notes: tbl.notes,
          textBody: tbl.textBody,
          originalText: tbl.originalText,
          translatedText: tbl.translatedText,
          originalImageRef: tbl.originalImageRef,
          uncertainCells: tbl.uncertainCells,
          columns: tbl.columns,
          rows: tbl.rows,
          discounts: tbl.discounts,
        );
      }
      unlinked.addAll(item.unlinkedMaterials);
      uncertainCount += item.uncertainCells.length;
      totalRows += tbl.rows.length;
      totalCells += tbl.rows.fold<int>(0, (s, r) => s + r.cells.length);
      if (tbl.tableType.isReferenceOnly) {
        infoCount++;
      } else {
        tablesCount++;
      }
      await saveTable(tbl);
    }

    _importedFileHashes.add(preview.fileHash);
    await _persist();
    notifyListeners();

    return ImportReportResult(
      importedTablesCount: tablesCount,
      importedInfoCount: infoCount,
      totalRows: totalRows,
      totalCells: totalCells,
      errors: preview.globalErrors,
      duplicates: duplicates,
      unlinkedMaterials: unlinked.toSet().toList(),
      uncertainCellsCount: uncertainCount,
    );
  }

  /// حفظ جدول مع حفظ الإصدار السابق تلقائياً عند تغيير البيانات المؤثرة على الحسابات (§5)
  Future<void> saveTable(
    OwnerDynamicTableDef table, {
    bool bumpVersion = false,
  }) async {
    await ensureLoaded();
    final idx = _tables.indexWhere((t) => t.id == table.id);
    if (idx >= 0) {
      final prev = _tables[idx];
      var next = table.copyWith(lastUpdatedUtc: DateTime.now().toUtc());
      if (bumpVersion) {
        final snap = OwnerTableVersionSnapshot(
          version: prev.version,
          savedAtUtc: prev.lastUpdatedUtc,
          columns: prev.columns,
          rows: prev.rows,
        );
        next = next.copyWith(
          version: prev.version + 1,
          previousVersions: [...prev.previousVersions, snap],
        );
      }
      _tables[idx] = next;
    } else {
      _tables.add(table);
    }
    _tables.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    await _persist();
    notifyListeners();
  }

  Future<OwnerDynamicTableDef> duplicateTable(String tableId) async {
    await ensureLoaded();
    final orig = _tables.firstWhere((t) => t.id == tableId);
    final copy = OwnerDynamicTableDef(
      id: 'tbl_${DateTime.now().microsecondsSinceEpoch}',
      name: '${orig.name} (نسخة)',
      description: orig.description,
      category: orig.category,
      subcategory: orig.subcategory,
      tableType: orig.tableType,
      source: orig.source,
      ownerOrExpertName: orig.ownerOrExpertName,
      lastUpdatedUtc: DateTime.now().toUtc(),
      displayOrder: orig.displayOrder + 1,
      status: OwnerTableStatus.draft,
      usableInCalculations: orig.usableInCalculations,
      notes: orig.notes,
      columns: List<OwnerTableColumnDef>.from(orig.columns),
      rows: List<OwnerTableRowDef>.from(orig.rows),
      discounts: List<OwnerTableDiscountDef>.from(orig.discounts),
    );
    await saveTable(copy);
    return copy;
  }

  Future<void> setStatus(String tableId, OwnerTableStatus status) async {
    await ensureLoaded();
    final idx = _tables.indexWhere((t) => t.id == tableId);
    if (idx < 0) return;
    _tables[idx] = _tables[idx].copyWith(
      status: status,
      lastUpdatedUtc: DateTime.now().toUtc(),
    );
    await _persist();
    notifyListeners();
  }

  Future<bool> deleteUnusedRow(String tableId, String rowId) async {
    await ensureLoaded();
    final idx = _tables.indexWhere((t) => t.id == tableId);
    if (idx < 0) return false;
    final tbl = _tables[idx];
    final target = tbl.rows.where((r) => r.id == rowId).firstOrNull;
    if (target == null || target.isReferenced) return false;
    final nextRows = tbl.rows.where((r) => r.id != rowId).toList();
    await saveTable(tbl.copyWith(rows: nextRows), bumpVersion: tbl.usableInCalculations);
    return true;
  }

  /// تحليل لصق البيانات الجدولية (TSV / CSV) مع دعم القيم المفقودة والصفر الصريح (§7)
  static List<OwnerTableRowDef> parseTabularPaste(
    String rawText,
    List<OwnerTableColumnDef> columns, {
    int startOrder = 1,
  }) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty)
        .toList();
    final out = <OwnerTableRowDef>[];
    for (var i = 0; i < lines.length; i++) {
      final parts = lines[i].contains('\t')
          ? lines[i].split('\t')
          : lines[i].split(',');
      final cells = <String, dynamic>{};
      for (var c = 0; c < columns.length && c < parts.length; c++) {
        final col = columns[c];
        final rawVal = parts[c].trim();
        if (rawVal.isEmpty || rawVal == '—' || rawVal == '-') {
          cells[col.columnKey] = null; // قيمة مفقودة لا تتحول إلى صفر
          continue;
        }
        if (col.dataType.isNumeric) {
          final parsed = double.tryParse(rawVal);
          cells[col.columnKey] = parsed ?? rawVal;
        } else if (col.dataType == OwnerTableColumnDataType.boolean) {
          cells[col.columnKey] = rawVal == 'نعم' || rawVal == 'true' || rawVal == '1';
        } else {
          cells[col.columnKey] = rawVal;
        }
      }
      out.add(
        OwnerTableRowDef(
          id: 'row_${DateTime.now().microsecondsSinceEpoch}_$i',
          order: startOrder + i,
          cells: cells,
        ),
      );
    }
    return out;
  }

  /// أمثلة اختبارية محدودة ومميزة بوضوح كـ [تجريبي] ومسودة غير منشورة للاعبين (§16)
  Future<void> seedExperimentalExamples() async {
    await ensureLoaded();
    if (_tables.any((t) => t.id.startsWith('exp_'))) return;
    final now = DateTime.now().toUtc();
    await saveTable(
      OwnerDynamicTableDef(
        id: 'exp_ref_info',
        name: '[تجريبي] جدول فتح الميزات حسب المستوى',
        description: 'مثال اختباري لجدول مرجعي غير قابل للحساب',
        category: 'أقسام التطوير',
        tableType: OwnerTableType.referenceInfo,
        source: 'مثال تجريبي للمالك',
        lastUpdatedUtc: now,
        status: OwnerTableStatus.draft,
        usableInCalculations: false,
        columns: const [
          OwnerTableColumnDef(
            columnKey: 'col_level',
            name: 'المستوى',
            dataType: OwnerTableColumnDataType.level,
            roleInCalculation: OwnerTableColumnCalcRole.levelOrTier,
          ),
          OwnerTableColumnDef(
            columnKey: 'col_unlock',
            name: 'العنصر المفتوح',
            dataType: OwnerTableColumnDataType.text,
          ),
        ],
        rows: const [
          OwnerTableRowDef(
            id: 'exp_r1',
            order: 1,
            cells: {'col_level': 10, 'col_unlock': 'خانة تجريبية أ'},
          ),
        ],
      ),
    );
    await saveTable(
      OwnerDynamicTableDef(
        id: 'exp_evo_multi',
        name: '[تجريبي] جدول تطوير متعدد المواد',
        description: 'مثال اختباري لجدول تكاليف قابل للتهيئة',
        category: 'أقسام التطوير',
        tableType: OwnerTableType.evolutionCost,
        source: 'مثال تجريبي للمالك',
        lastUpdatedUtc: now,
        status: OwnerTableStatus.draft,
        usableInCalculations: true,
        columns: const [
          OwnerTableColumnDef(
            columnKey: 'col_lvl',
            name: 'المستوى',
            dataType: OwnerTableColumnDataType.level,
            roleInCalculation: OwnerTableColumnCalcRole.levelOrTier,
          ),
          OwnerTableColumnDef(
            columnKey: 'col_mat1',
            name: 'مادة تجريبية',
            dataType: OwnerTableColumnDataType.integer,
            unit: 'قطعة',
            summable: true,
            calculable: true,
            roleInCalculation: OwnerTableColumnCalcRole.cost,
          ),
        ],
        rows: const [
          OwnerTableRowDef(
            id: 'exp_e1',
            order: 1,
            cells: {'col_lvl': 1, 'col_mat1': 100},
          ),
          OwnerTableRowDef(
            id: 'exp_e2',
            order: 2,
            cells: {'col_lvl': 2, 'col_mat1': null}, // قيمة مفقودة لا تصبح صفراً
          ),
        ],
        discounts: const [
          OwnerTableDiscountDef(
            id: 'exp_d1',
            name: '[تجريبي] خصم مشروط',
            affectedColumnKey: 'col_mat1',
            percentage: 10,
            conditionText: 'شرط تجريبي',
          ),
        ],
      ),
    );
  }
}
