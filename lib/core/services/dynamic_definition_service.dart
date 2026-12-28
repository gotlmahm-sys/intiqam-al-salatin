import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/models/unified_feature_models.dart';
import '../../features/services/unified_feature_service.dart';
import '../../rbac/models/rbac_models.dart';
import 'storage_scope_resolver.dart';

/// أنواع بيانات الحقول المعتمدة في نظام التعريفات الديناميكية (§8)
enum DynamicFieldDataType {
  integer,
  decimal,
  text,
  singleChoice,
  multiChoice,
  boolean,
  level,
  tier,
  duration,
  datetime,
  imageRef,
}

extension DynamicFieldDataTypeExt on DynamicFieldDataType {
  String get labelArabic => switch (this) {
        DynamicFieldDataType.integer => 'رقم صحيح',
        DynamicFieldDataType.decimal => 'رقم عشري',
        DynamicFieldDataType.text => 'نص',
        DynamicFieldDataType.singleChoice => 'اختيار واحد',
        DynamicFieldDataType.multiChoice => 'اختيارات متعددة',
        DynamicFieldDataType.boolean => 'نعم / لا',
        DynamicFieldDataType.level => 'مستوى',
        DynamicFieldDataType.tier => 'رتبة',
        DynamicFieldDataType.duration => 'مدة زمنية',
        DynamicFieldDataType.datetime => 'تاريخ ووقت',
        DynamicFieldDataType.imageRef => 'صورة / مرجع صورة',
      };

  bool get supportsMultiplier =>
      this == DynamicFieldDataType.integer ||
      this == DynamicFieldDataType.decimal;

  FeatureDataType toFeatureDataType() => switch (this) {
        DynamicFieldDataType.integer ||
        DynamicFieldDataType.level ||
        DynamicFieldDataType.tier => FeatureDataType.integer,
        DynamicFieldDataType.decimal => FeatureDataType.numeric,
        DynamicFieldDataType.boolean => FeatureDataType.boolean,
        DynamicFieldDataType.singleChoice => FeatureDataType.enumType,
        DynamicFieldDataType.multiChoice => FeatureDataType.listType,
        DynamicFieldDataType.duration ||
        DynamicFieldDataType.datetime => FeatureDataType.timer,
        DynamicFieldDataType.text ||
        DynamicFieldDataType.imageRef => FeatureDataType.text,
      };
}

/// تعريف فئة بيانات لاعب قابلة للإنشاء والتعديل والتعطيل من المالك (§7)
class DynamicCategoryDef {
  final String id;
  final String name;
  final int iconCodePoint;
  final int order;
  final String description;
  final bool isEnabled;
  final List<String> subcategories;

  const DynamicCategoryDef({
    required this.id,
    required this.name,
    this.iconCodePoint = 0xe148, // Icons.category_outlined
    this.order = 100,
    this.description = '',
    this.isEnabled = true,
    this.subcategories = const [],
  });

  DynamicCategoryDef copyWith({
    String? name,
    int? iconCodePoint,
    int? order,
    String? description,
    bool? isEnabled,
    List<String>? subcategories,
  }) =>
      DynamicCategoryDef(
        id: id,
        name: name ?? this.name,
        iconCodePoint: iconCodePoint ?? this.iconCodePoint,
        order: order ?? this.order,
        description: description ?? this.description,
        isEnabled: isEnabled ?? this.isEnabled,
        subcategories: subcategories ?? this.subcategories,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'icon_code_point': iconCodePoint,
        'order': order,
        'description': description,
        'is_enabled': isEnabled,
        'subcategories': subcategories,
      };

  factory DynamicCategoryDef.fromMap(Map<String, dynamic> map) =>
      DynamicCategoryDef(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        iconCodePoint: (map['icon_code_point'] as num?)?.toInt() ?? 0xe148,
        order: (map['order'] as num?)?.toInt() ?? 100,
        description: map['description']?.toString() ?? '',
        isEnabled: map['is_enabled'] as bool? ?? true,
        subcategories: (map['subcategories'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

/// تعريف حقل ديناميكي موحد يديره المالك (§8)
class DynamicFieldDef {
  final String fieldKey; // معرف داخلي ثابت
  final String name;
  final String categoryId;
  final DynamicFieldDataType dataType;
  final String unit;
  final List<int> multipliers;
  final double? minValue;
  final double? maxValue;
  final bool allowDecimal;
  final List<String> options;
  final String conditionNote;
  final int order;
  final bool isVisible;
  final bool isRequired;
  final bool isShareable;
  final bool usableInTables;
  final bool usableInStats;
  final bool usableInComparison;
  final bool usableInRanking;
  final bool usableInWar;
  final bool linkableToInventoryOrCalc;
  final bool isEnabled;

  const DynamicFieldDef({
    required this.fieldKey,
    required this.name,
    required this.categoryId,
    required this.dataType,
    this.unit = '',
    this.multipliers = const [1],
    this.minValue,
    this.maxValue,
    this.allowDecimal = false,
    this.options = const [],
    this.conditionNote = '',
    this.order = 100,
    this.isVisible = true,
    this.isRequired = false,
    this.isShareable = true,
    this.usableInTables = true,
    this.usableInStats = false,
    this.usableInComparison = false,
    this.usableInRanking = false,
    this.usableInWar = false,
    this.linkableToInventoryOrCalc = false,
    this.isEnabled = true,
  });

  UnifiedFeatureSpec toUnifiedSpec() => UnifiedFeatureSpec(
        featureKey: fieldKey,
        displayName: name,
        displayNameEn: fieldKey,
        category: categoryId,
        dataType: dataType.toFeatureDataType(),
        canonicalUnit: unit,
        allowedMultipliers:
            dataType.supportsMultiplier ? multipliers : const [1],
        storageAdapter: FeatureStorageAdapter.unifiedValues,
        storageMode: FeatureStorageMode.latestOnly,
        supportsComparison: usableInComparison,
        supportsHistory: true,
        supportsStatistics: usableInStats,
        supportsRanking: usableInRanking,
        supportsRankOnlyPrivacy: usableInRanking,
        supportsSharing: isShareable,
        visibleToCoordinator: isShareable,
        supportsWarStatistics: usableInWar,
        usageModes: [
          if (usableInTables || usableInWar) 'table_column',
          if (usableInStats) 'statistics',
          if (usableInComparison) 'comparison',
          if (usableInRanking) 'ranking',
          if (isShareable) 'sharing',
        ],
        compatibleWarTypes: usableInWar
            ? const ['kingdom_war', 'palace_war', 'pyramid_war']
            : const [],
        isGloballyEnabled: isEnabled && isVisible,
      );

  Map<String, dynamic> toMap() => {
        'field_key': fieldKey,
        'name': name,
        'category_id': categoryId,
        'data_type': dataType.name,
        'unit': unit,
        'multipliers': multipliers,
        'min_value': minValue,
        'max_value': maxValue,
        'allow_decimal': allowDecimal,
        'options': options,
        'condition_note': conditionNote,
        'order': order,
        'is_visible': isVisible,
        'is_required': isRequired,
        'is_shareable': isShareable,
        'usable_in_tables': usableInTables,
        'usable_in_stats': usableInStats,
        'usable_in_comparison': usableInComparison,
        'usable_in_ranking': usableInRanking,
        'usable_in_war': usableInWar,
        'linkable': linkableToInventoryOrCalc,
        'is_enabled': isEnabled,
      };

  factory DynamicFieldDef.fromMap(Map<String, dynamic> map) {
    final dtName = map['data_type']?.toString() ?? 'integer';
    final dt = DynamicFieldDataType.values.firstWhere(
      (e) => e.name == dtName,
      orElse: () => DynamicFieldDataType.integer,
    );
    return DynamicFieldDef(
      fieldKey: map['field_key']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      categoryId: map['category_id']?.toString() ?? '',
      dataType: dt,
      unit: map['unit']?.toString() ?? '',
      multipliers: (map['multipliers'] as List<dynamic>? ?? const [1])
          .map((e) => (e as num).toInt())
          .toList(),
      minValue: (map['min_value'] as num?)?.toDouble(),
      maxValue: (map['max_value'] as num?)?.toDouble(),
      allowDecimal: map['allow_decimal'] as bool? ?? false,
      options: (map['options'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      conditionNote: map['condition_note']?.toString() ?? '',
      order: (map['order'] as num?)?.toInt() ?? 100,
      isVisible: map['is_visible'] as bool? ?? true,
      isRequired: map['is_required'] as bool? ?? false,
      isShareable: map['is_shareable'] as bool? ?? true,
      usableInTables: map['usable_in_tables'] as bool? ?? true,
      usableInStats: map['usable_in_stats'] as bool? ?? false,
      usableInComparison: map['usable_in_comparison'] as bool? ?? false,
      usableInRanking: map['usable_in_ranking'] as bool? ?? false,
      usableInWar: map['usable_in_war'] as bool? ?? false,
      linkableToInventoryOrCalc: map['linkable'] as bool? ?? false,
      isEnabled: map['is_enabled'] as bool? ?? true,
    );
  }
}

/// خدمة إدارة التعريفات الديناميكية للفئات والحقول وقيم اللاعبين المعزولة
class DynamicDefinitionService extends ChangeNotifier {
  static final DynamicDefinitionService instance = DynamicDefinitionService._();
  DynamicDefinitionService._();

  static const _catsKey = 'owner_dynamic_categories_v1';
  static const _fieldsKey = 'owner_dynamic_fields_v1';
  static const _playerValuesBaseKey = 'player_dynamic_field_values_v1';

  final List<DynamicCategoryDef> _categories = [];
  final List<DynamicFieldDef> _fields = [];
  bool _loaded = false;

  List<DynamicCategoryDef> get categories => List.unmodifiable(_categories);
  List<DynamicFieldDef> get fields => List.unmodifiable(_fields);

  void clearForTesting() {
    _categories.clear();
    _fields.clear();
    _loaded = false;
  }

  Future<void> ensureLoaded({bool forceReload = false}) async {
    if (_loaded && !forceReload) return;
    final prefs = await SharedPreferences.getInstance();
    _categories.clear();
    _fields.clear();

    final rawCats = prefs.getString(_catsKey);
    if (rawCats != null && rawCats.isNotEmpty) {
      try {
        for (final item in (jsonDecode(rawCats) as List<dynamic>)) {
          _categories.add(
            DynamicCategoryDef.fromMap(Map<String, dynamic>.from(item as Map)),
          );
        }
      } catch (_) {}
    }

    final rawFields = prefs.getString(_fieldsKey);
    if (rawFields != null && rawFields.isNotEmpty) {
      try {
        for (final item in (jsonDecode(rawFields) as List<dynamic>)) {
          final f = DynamicFieldDef.fromMap(
            Map<String, dynamic>.from(item as Map),
          );
          _fields.add(f);
          UnifiedFeatureService.instance.registerDynamicSpec(f.toUnifiedSpec());
        }
      } catch (_) {}
    }

    _categories.sort((a, b) => a.order.compareTo(b.order));
    _fields.sort((a, b) => a.order.compareTo(b.order));
    _loaded = true;
  }

  Future<void> saveCategory(DynamicCategoryDef category) async {
    await ensureLoaded();
    final idx = _categories.indexWhere((c) => c.id == category.id);
    if (idx >= 0) {
      _categories[idx] = category;
    } else {
      _categories.add(category);
    }
    _categories.sort((a, b) => a.order.compareTo(b.order));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _catsKey,
      jsonEncode(_categories.map((e) => e.toMap()).toList()),
    );
    notifyListeners();
  }

  Future<void> saveField(DynamicFieldDef field) async {
    await ensureLoaded();
    final idx = _fields.indexWhere((f) => f.fieldKey == field.fieldKey);
    if (idx >= 0) {
      _fields[idx] = field;
    } else {
      _fields.add(field);
    }
    _fields.sort((a, b) => a.order.compareTo(b.order));
    UnifiedFeatureService.instance.registerDynamicSpec(field.toUnifiedSpec());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _fieldsKey,
      jsonEncode(_fields.map((e) => e.toMap()).toList()),
    );
    notifyListeners();
  }

  List<DynamicFieldDef> fieldsForCategory(String categoryId) => _fields
      .where((f) => f.categoryId == categoryId && f.isEnabled && f.isVisible)
      .toList();

  Future<Map<String, dynamic>> getPlayerValues({
    required String userId,
    required int kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      _playerValuesBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> savePlayerValues({
    required String userId,
    required String userName,
    required int kingdomNumber,
    required Map<String, dynamic> values,
  }) async {
    await ensureLoaded();
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      _playerValuesBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    final current = await getPlayerValues(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    current.addAll(values);
    final ok = await prefs.setString(key, jsonEncode(current));
    if (!ok) {
      throw StateError('فشل حفظ قيم الحقول الديناميكية.');
    }

    // مزامنة القيم مع UnifiedFeatureService لدعم المشاركة والجداول والإحصائيات
    for (final entry in values.entries) {
      final f = _fields.where((e) => e.fieldKey == entry.key).firstOrNull;
      if (f == null) continue;
      final val = entry.value;
      final double? numericInput = val is num
          ? val.toDouble()
          : (val is bool ? (val ? 1.0 : 0.0) : null);
      if (numericInput != null) {
        await UnifiedFeatureService.instance.upsertFeatureValue(
          actorUserId: userId,
          actorName: userName,
          actorRole: AppRole.player,
          actorKingdomNumber: kingdomNumber,
          ownerUserId: userId,
          ownerName: userName,
          ownerKingdomNumber: kingdomNumber,
          featureKey: f.fieldKey,
          rawInputValue: numericInput,
        );
      }
    }
  }
}
