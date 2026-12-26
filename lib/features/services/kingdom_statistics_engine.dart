import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';

/// سجل بيانات لاعب مصرح بها لحساب الإحصائيات وجدول المملكة (القيمة غير المصرح بها أو المفقودة تكون null)
class KingdomPlayerStatRecord {
  final String playerId;
  final String playerName;
  final String playerUid;
  final String? allianceName;
  final DateTime? lastUpdatedUtc;
  final Set<String> groupIds;
  final Map<String, double?> authorizedValues; // field_key -> value (null = مفقود أو محجوب)
  final Set<String> hiddenFieldKeys; // حقول محجوبة عن العارض (لا تُجمع في الإجمالي!)

  const KingdomPlayerStatRecord({
    required this.playerId,
    required this.playerName,
    required this.playerUid,
    this.allianceName,
    this.lastUpdatedUtc,
    this.groupIds = const {},
    this.authorizedValues = const {},
    this.hiddenFieldKeys = const {},
  });
}

/// نتيجة إحصائية لميزة واحدة على نطاق (لاعب / مجموعة / مملكة)
class FeatureAggregateStats {
  final String fieldKey;
  final int availableCount;
  final int missingOrHiddenCount;
  final double? sum;
  final double? average;
  final double? min;
  final double? max;

  const FeatureAggregateStats({
    required this.fieldKey,
    required this.availableCount,
    required this.missingOrHiddenCount,
    this.sum,
    this.average,
    this.min,
    this.max,
  });
}

/// قالب جدول وإحصائيات موحد مرتبط بـ field_key ثابتة (لا يعتمد على أسماء العرض العربية كمفاتيح تخزين)
class KingdomTableTemplate {
  final String id;
  final String nameArabic;
  final List<String> selectedFieldKeys;
  final String? groupId; // null = جميع لاعبي المملكة
  final String? sortByFieldKey;
  final bool sortDescending;
  final DateTime updatedAtUtc;

  const KingdomTableTemplate({
    required this.id,
    required this.nameArabic,
    required this.selectedFieldKeys,
    this.groupId,
    this.sortByFieldKey,
    this.sortDescending = true,
    required this.updatedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name_arabic': nameArabic,
    'selected_field_keys': selectedFieldKeys,
    'group_id': groupId,
    'sort_by_field_key': sortByFieldKey,
    'sort_descending': sortDescending,
    'updated_at_utc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory KingdomTableTemplate.fromMap(Map<String, dynamic> map) =>
      KingdomTableTemplate(
        id: map['id']?.toString() ?? '',
        nameArabic: map['name_arabic']?.toString() ?? '',
        selectedFieldKeys: (map['selected_field_keys'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        groupId: map['group_id']?.toString(),
        sortByFieldKey: map['sort_by_field_key']?.toString(),
        sortDescending: map['sort_descending'] as bool? ?? true,
        updatedAtUtc:
            DateTime.tryParse(map['updated_at_utc']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc(),
      );
}

/// محرك الإحصائيات وقوالب الجداول الموحدة (مشترك بين اللاعب والمنسق وقابل للتوسع للحروب في 3B)
class KingdomStatisticsEngine {
  KingdomStatisticsEngine._();
  static final KingdomStatisticsEngine instance = KingdomStatisticsEngine._();

  static const String _templatesKey = 'kingdom_table_templates_v1';

  static const Map<String, ({String label, String group, String unit})>
  availableColumns = {
    'combat_power': (label: 'قوة القتال', group: 'الأساسية', unit: 'قوة'),
    'total_troops': (label: 'إجمالي الجيش', group: 'الجيش', unit: 'جندي'),
    'wheat': (label: 'القمح', group: 'الموارد', unit: 'قمح'),
    'wood': (label: 'الخشب', group: 'الموارد', unit: 'خشب'),
    'iron': (label: 'الحديد', group: 'الموارد', unit: 'حديد'),
    'silver': (label: 'الفضة', group: 'الموارد', unit: 'فضة'),
    'universal_speedup_hours': (
      label: 'التسريعات الحرة',
      group: 'التسريعات',
      unit: 'ساعة',
    ),
    'training_speedup_hours': (
      label: 'تسريعات التدريب',
      group: 'التسريعات',
      unit: 'ساعة',
    ),
    'healing_speedup_hours': (
      label: 'تسريعات العلاج',
      group: 'التسريعات',
      unit: 'ساعة',
    ),
  };

  /// حساب إحصائيات ميزة واحدة فقط من القيم المصرح بها والمتجانسة (لا يجمع قيماً محجوبة أو مفقودة)
  FeatureAggregateStats computeFeatureStats({
    required String fieldKey,
    required List<KingdomPlayerStatRecord> records,
  }) {
    var available = 0;
    var missingOrHidden = 0;
    var sum = 0.0;
    double? minVal;
    double? maxVal;

    for (final rec in records) {
      if (rec.hiddenFieldKeys.contains(fieldKey)) {
        missingOrHidden++;
        continue;
      }
      final val = rec.authorizedValues[fieldKey];
      if (val == null) {
        missingOrHidden++;
        continue;
      }
      available++;
      sum += val;
      minVal = minVal == null ? val : math.min(minVal, val);
      maxVal = maxVal == null ? val : math.max(maxVal, val);
    }

    return FeatureAggregateStats(
      fieldKey: fieldKey,
      availableCount: available,
      missingOrHiddenCount: missingOrHidden,
      sum: available > 0 ? sum : null,
      average: available > 0 ? (sum / available) : null,
      min: minVal,
      max: maxVal,
    );
  }

  Future<List<KingdomTableTemplate>> loadTemplates({
    required int kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedKingdomKey(
      _templatesKey,
      kingdomNumber,
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map((e) => KingdomTableTemplate.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveTemplate({
    required int kingdomNumber,
    required KingdomTableTemplate template,
  }) async {
    final list = await loadTemplates(kingdomNumber: kingdomNumber);
    final idx = list.indexWhere((t) => t.id == template.id);
    if (idx >= 0) {
      list[idx] = template;
    } else {
      list.add(template);
    }
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedKingdomKey(
      _templatesKey,
      kingdomNumber,
    );
    await prefs.setString(
      key,
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  Future<void> deleteTemplate({
    required int kingdomNumber,
    required String templateId,
  }) async {
    final list = await loadTemplates(kingdomNumber: kingdomNumber);
    list.removeWhere((t) => t.id == templateId);
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedKingdomKey(
      _templatesKey,
      kingdomNumber,
    );
    await prefs.setString(
      key,
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }
}
