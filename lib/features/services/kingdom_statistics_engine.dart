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

  /// مقارنة حقل مشترك بين طرفين (لاعب/مجموعة/مملكة مقابل خصم/فترة) دون كشف القيم المحجوبة ودون تحويل المفقود لصفر
  ComparisonCellResult compareValues({
    required String fieldKey,
    required double? sideAValue,
    required double? sideBValue,
    bool sideAHidden = false,
    bool sideBHidden = false,
    bool isEstimated = false,
  }) {
    if (sideAHidden || sideBHidden || sideAValue == null || sideBValue == null) {
      return ComparisonCellResult(
        fieldKey: fieldKey,
        sideAValue: sideAHidden ? null : sideAValue,
        sideBValue: sideBHidden ? null : sideBValue,
        numericDiff: null,
        percentDiff: null,
        isHiddenOrMissing: true,
        isEstimated: isEstimated,
      );
    }
    final diff = sideAValue - sideBValue;
    final pct = sideBValue.abs() > 1e-9 ? (diff / sideBValue) * 100.0 : null;
    return ComparisonCellResult(
      fieldKey: fieldKey,
      sideAValue: sideAValue,
      sideBValue: sideBValue,
      numericDiff: diff,
      percentDiff: pct,
      isHiddenOrMissing: false,
      isEstimated: isEstimated,
    );
  }

  /// حساب التغير التراكمي وتغير الفترة بدقة دون خلط النسب:
  /// مثال: 100 -> 90 -> 60:
  /// - النقطة 1 (90): تراكمي 10 (10%)، فترة 10 (10%)
  /// - النقطة 2 (60): تراكمي 40 (40%)، فترة 30 (30/90 = 33.33%)
  List<CheckpointDeltaResult> computeCheckpointDeltas({
    required double baselineValue,
    required List<({String checkpointId, double? value, double hoursSincePrev, bool isEstimated})> checkpoints,
  }) {
    final results = <CheckpointDeltaResult>[];
    var prevVal = baselineValue;

    for (final cp in checkpoints) {
      if (cp.value == null) {
        results.add(
          CheckpointDeltaResult(
            checkpointId: cp.checkpointId,
            value: null,
            cumulativeDrop: null,
            cumulativeDropPercent: null,
            intervalDrop: null,
            intervalDropPercent: null,
            averagePerHour: null,
            isEstimated: cp.isEstimated,
          ),
        );
        continue;
      }

      final cur = cp.value!;
      final cumDrop = baselineValue - cur;
      final cumPct = baselineValue.abs() > 1e-9
          ? (cumDrop / baselineValue) * 100.0
          : null;
      final intDrop = prevVal - cur;
      final intPct = prevVal.abs() > 1e-9 ? (intDrop / prevVal) * 100.0 : null;
      final avgPerHr = cp.hoursSincePrev > 0
          ? (intDrop / cp.hoursSincePrev)
          : null;

      results.add(
        CheckpointDeltaResult(
          checkpointId: cp.checkpointId,
          value: cur,
          cumulativeDrop: cumDrop,
          cumulativeDropPercent: cumPct,
          intervalDrop: intDrop,
          intervalDropPercent: intPct,
          averagePerHour: avgPerHr,
          isEstimated: cp.isEstimated,
        ),
      );
      prevVal = cur;
    }

    return results;
  }
}

class ComparisonCellResult {
  final String fieldKey;
  final double? sideAValue;
  final double? sideBValue;
  final double? numericDiff;
  final double? percentDiff;
  final bool isHiddenOrMissing;
  final bool isEstimated;

  const ComparisonCellResult({
    required this.fieldKey,
    this.sideAValue,
    this.sideBValue,
    this.numericDiff,
    this.percentDiff,
    required this.isHiddenOrMissing,
    this.isEstimated = false,
  });
}

class CheckpointDeltaResult {
  final String checkpointId;
  final double? value;
  final double? cumulativeDrop;
  final double? cumulativeDropPercent;
  final double? intervalDrop;
  final double? intervalDropPercent;
  final double? averagePerHour;
  final bool isEstimated;

  const CheckpointDeltaResult({
    required this.checkpointId,
    this.value,
    this.cumulativeDrop,
    this.cumulativeDropPercent,
    this.intervalDrop,
    this.intervalDropPercent,
    this.averagePerHour,
    this.isEstimated = false,
  });
}
