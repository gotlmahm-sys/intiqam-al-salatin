/// محرك الاستعلامات الرقمية والزمنية والمقارنات والقوالب لغرفة عمليات المنسق (Phase 4)
/// - محرك نقي بدون تخزين مكرر لبيانات اللاعبين.
/// - يدعم 300+ لاعب بكفاءة عالية.
/// - يمنع احتساب اللاعب مرتين عند تداخل المجموعات.
/// - يمنع استخدام لقطات مستقبلية عند الاستعلام في وقت مرجعي تاريخي (`asOfUtc`).
/// - يميّز البيانات المفقودة (`null`) عن الصفر (`0`) والتقديرية عن المؤكدة.
library;

enum QueryAggregationOp {
  sum,
  countAvailable,
  average,
  max,
  min,
}

/// لقطة زمنية واحدة لبيانات لاعب داخل الحرب (بدون نسخ احتياطي محجوب).
class WarMetricSnapshot {
  final String playerId;
  final String playerName;
  final String? playerUid;
  final DateTime recordedAtUtc;
  final Map<String, double?> metrics; // null = مفقود وليس صفراً
  final bool isEstimated;
  final String source;
  final bool isSuperAvailable;

  const WarMetricSnapshot({
    required this.playerId,
    required this.playerName,
    this.playerUid,
    required this.recordedAtUtc,
    required this.metrics,
    this.isEstimated = false,
    this.source = 'player',
    this.isSuperAvailable = false,
  });
}

/// قالب اختيار اللاعبين (تعريفات فقط — لا يخزن مخزوناً).
class PlayerSelectionTemplate {
  final String id;
  final String name;
  final Set<String> includedGroupIds;
  final Set<String> includedPlayerIds;
  final Set<String> excludedGroupIds;
  final Set<String> excludedPlayerIds;
  final bool requireSuperAvailable;
  final double? minMarchValue;

  const PlayerSelectionTemplate({
    required this.id,
    required this.name,
    this.includedGroupIds = const {},
    this.includedPlayerIds = const {},
    this.excludedGroupIds = const {},
    this.excludedPlayerIds = const {},
    this.requireSuperAvailable = false,
    this.minMarchValue,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'included_group_ids': includedGroupIds.toList(),
        'included_player_ids': includedPlayerIds.toList(),
        'excluded_group_ids': excludedGroupIds.toList(),
        'excluded_player_ids': excludedPlayerIds.toList(),
        'require_super_available': requireSuperAvailable,
        'min_march_value': minMarchValue,
      };
}

/// قالب البيانات والأعمدة المطلوبة فقط (تحميل عند الطلب).
class DataFieldsTemplate {
  final String id;
  final String name;
  final List<String> fieldKeys;

  const DataFieldsTemplate({
    required this.id,
    required this.name,
    required this.fieldKeys,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'field_keys': fieldKeys,
      };
}

/// قالب الإحصائيات والوقت المرجعي.
class StatsQueryTemplate {
  final String id;
  final String name;
  final QueryAggregationOp operation;
  final DateTime? asOfUtc;
  final DateTime? compareFromUtc;
  final bool includeOptionalPercentage;

  const StatsQueryTemplate({
    required this.id,
    required this.name,
    this.operation = QueryAggregationOp.sum,
    this.asOfUtc,
    this.compareFromUtc,
    this.includeOptionalPercentage = false,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'operation': operation.name,
        'as_of_utc': asOfUtc?.toUtc().toIso8601String(),
        'compare_from_utc': compareFromUtc?.toUtc().toIso8601String(),
        'include_optional_pct': includeOptionalPercentage,
      };
}

/// قالب العرض (ترتيب الأعمدة، التثبيت، الفرز).
class DisplayLayoutTemplate {
  final String id;
  final String name;
  final List<String> orderedColumnKeys;
  final Set<String> hiddenColumnKeys;
  final bool pinPlayerColumn;
  final String? sortByKey;
  final bool sortDescending;

  const DisplayLayoutTemplate({
    required this.id,
    required this.name,
    this.orderedColumnKeys = const [],
    this.hiddenColumnKeys = const {},
    this.pinPlayerColumn = true,
    this.sortByKey,
    this.sortDescending = true,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'ordered_column_keys': orderedColumnKeys,
        'hidden_column_keys': hiddenColumnKeys.toList(),
        'pin_player_column': pinPlayerColumn,
        'sort_by_key': sortByKey,
        'sort_descending': sortDescending,
      };
}

/// قالب عمليات مترابط يجمع القوالب الأربعة دون نسخ بيانات اللاعبين.
class LinkedCoordinatorTemplate {
  final String id;
  final String name;
  final int version;
  final PlayerSelectionTemplate players;
  final DataFieldsTemplate data;
  final StatsQueryTemplate stats;
  final DisplayLayoutTemplate display;

  const LinkedCoordinatorTemplate({
    required this.id,
    required this.name,
    this.version = 1,
    required this.players,
    required this.data,
    required this.stats,
    required this.display,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'version': version,
        'players': players.toMap(),
        'data': data.toMap(),
        'stats': stats.toMap(),
        'display': display.toMap(),
      };
}

/// نتيجة تجميع حقل واحد (مع عدد المتوفرين والمفقودين دون تصفير المفقود).
class FieldAggregationResult {
  final String fieldKey;
  final double? sum;
  final double? average;
  final double? max;
  final double? min;
  final int availableCount;
  final int missingCount;

  const FieldAggregationResult({
    required this.fieldKey,
    required this.sum,
    required this.average,
    required this.max,
    required this.min,
    required this.availableCount,
    required this.missingCount,
  });
}

/// صف مقارنة مشترك بين طرفين (لاعب↔خصم، لاعب↔لاعب، مجموعة↔مجموعة).
class ComparisonFieldRow {
  final String fieldKey;
  final double? leftValue; // null -> يعرض '—'
  final double? rightValue;
  final double? numericDelta; // left - right إن توفرت القيمتان
  final double? optionalPctDelta; // فقط عند الطلب ووجود خط أساس > 0
  final bool leftEstimated;
  final bool rightEstimated;
  final DateTime? leftObservedAtUtc;
  final DateTime? rightObservedAtUtc;

  const ComparisonFieldRow({
    required this.fieldKey,
    this.leftValue,
    this.rightValue,
    this.numericDelta,
    this.optionalPctDelta,
    this.leftEstimated = false,
    this.rightEstimated = false,
    this.leftObservedAtUtc,
    this.rightObservedAtUtc,
  });
}

/// نتيجة استعلام زمني ورقمي مجمّع.
class CoordinatorQueryResult {
  final List<WarMetricSnapshot> resolvedPlayers; // بدون تكرار أي لاعب
  final Map<String, FieldAggregationResult> aggregations;
  final int totalMatchedPlayers;
  final int playersWithMissingSnapshot;
  final int elapsedMicroseconds;

  const CoordinatorQueryResult({
    required this.resolvedPlayers,
    required this.aggregations,
    required this.totalMatchedPlayers,
    required this.playersWithMissingSnapshot,
    required this.elapsedMicroseconds,
  });
}

class CoordinatorQueryEngine {
  CoordinatorQueryEngine._();

  /// إرجاع أحدث لقطة لكل لاعب **حتى** الوقت المرجعي `asOfUtc` (لا تُستخدم لقطات مستقبلية أبداً).
  static Map<String, WarMetricSnapshot> resolveAsOfSnapshots({
    required List<WarMetricSnapshot> allSnapshots,
    DateTime? asOfUtc,
  }) {
    final cutoff = asOfUtc?.toUtc();
    final latestByPlayer = <String, WarMetricSnapshot>{};

    for (final s in allSnapshots) {
      final ts = s.recordedAtUtc.toUtc();
      if (cutoff != null && ts.isAfter(cutoff)) {
        // منع صارم لاستخدام أي بيانات مستقبلية
        continue;
      }
      final prev = latestByPlayer[s.playerId];
      if (prev == null || ts.isAfter(prev.recordedAtUtc.toUtc())) {
        latestByPlayer[s.playerId] = s;
      }
    }
    return latestByPlayer;
  }

  /// استخراج قائمة اللاعبين النهائية بعد دمج المجموعات والاستبعادات **دون تكرار أي لاعب**.
  static Set<String> resolveUniquePlayerIds({
    required Set<String> allAuthorizedPlayerIds,
    required Map<String, Set<String>> groupMembers,
    required PlayerSelectionTemplate selection,
  }) {
    final included = <String>{};
    final hasExplicitInclude = selection.includedGroupIds.isNotEmpty ||
        selection.includedPlayerIds.isNotEmpty;

    if (!hasExplicitInclude) {
      included.addAll(allAuthorizedPlayerIds);
    } else {
      for (final gid in selection.includedGroupIds) {
        final members = groupMembers[gid];
        if (members != null) {
          included.addAll(members.where(allAuthorizedPlayerIds.contains));
        }
      }
      included.addAll(
        selection.includedPlayerIds.where(allAuthorizedPlayerIds.contains),
      );
    }

    for (final gid in selection.excludedGroupIds) {
      final members = groupMembers[gid];
      if (members != null) {
        included.removeAll(members);
      }
    }
    included.removeAll(selection.excludedPlayerIds);
    return included;
  }

  /// تنفيذ الاستعلام الكامل (قالب + وقت مرجعي + تجميع مستقل لكل نوع/رتبة/حقل).
  static CoordinatorQueryResult executeQuery({
    required Set<String> allAuthorizedPlayerIds,
    required Map<String, Set<String>> groupMembers,
    required List<WarMetricSnapshot> allSnapshots,
    required LinkedCoordinatorTemplate template,
  }) {
    final sw = Stopwatch()..start();

    final targetIds = resolveUniquePlayerIds(
      allAuthorizedPlayerIds: allAuthorizedPlayerIds,
      groupMembers: groupMembers,
      selection: template.players,
    );
    final asOfMap = resolveAsOfSnapshots(
      allSnapshots: allSnapshots,
      asOfUtc: template.stats.asOfUtc,
    );

    final matched = <WarMetricSnapshot>[];
    var missingSnap = 0;

    for (final pid in targetIds) {
      final snap = asOfMap[pid];
      if (snap == null) {
        missingSnap++;
        continue;
      }
      if (template.players.requireSuperAvailable && !snap.isSuperAvailable) {
        continue;
      }
      final minMarch = template.players.minMarchValue;
      if (minMarch != null) {
        final marchVal = snap.metrics['march'];
        if (marchVal == null || marchVal < minMarch) continue;
      }
      // تحميل الحقول المطلوبة فقط داخل الإسقاط
      final projected = <String, double?>{};
      for (final fk in template.data.fieldKeys) {
        projected[fk] = snap.metrics[fk];
      }
      matched.add(
        WarMetricSnapshot(
          playerId: snap.playerId,
          playerName: snap.playerName,
          playerUid: snap.playerUid,
          recordedAtUtc: snap.recordedAtUtc,
          metrics: projected,
          isEstimated: snap.isEstimated,
          source: snap.source,
          isSuperAvailable: snap.isSuperAvailable,
        ),
      );
    }

    // الفرز
    final sortKey = template.display.sortByKey;
    if (sortKey != null) {
      matched.sort((a, b) {
        final va = a.metrics[sortKey];
        final vb = b.metrics[sortKey];
        if (va == null && vb == null) return 0;
        if (va == null) return 1; // المفقود في الأسفل دائماً
        if (vb == null) return -1;
        return template.display.sortDescending
            ? vb.compareTo(va)
            : va.compareTo(vb);
      });
    }

    // التجميع المستقل لكل حقل (كل نوع/رتبة قيمة مستقلة تماماً)
    final aggs = <String, FieldAggregationResult>{};
    for (final fk in template.data.fieldKeys) {
      double sum = 0;
      double? maxV;
      double? minV;
      var avail = 0;
      var missing = 0;
      for (final s in matched) {
        final v = s.metrics[fk];
        if (v == null) {
          missing++;
          continue;
        }
        avail++;
        sum += v;
        if (maxV == null || v > maxV) maxV = v;
        if (minV == null || v < minV) minV = v;
      }
      aggs[fk] = FieldAggregationResult(
        fieldKey: fk,
        sum: avail > 0 ? sum : null,
        average: avail > 0 ? sum / avail : null,
        max: maxV,
        min: minV,
        availableCount: avail,
        missingCount: missing,
      );
    }

    sw.stop();
    return CoordinatorQueryResult(
      resolvedPlayers: matched,
      aggregations: aggs,
      totalMatchedPlayers: matched.length,
      playersWithMissingSnapshot: missingSnap,
      elapsedMicroseconds: sw.elapsedMicroseconds,
    );
  }

  /// مقارنة طرفين (لاعب↔خصم أو مجموعة↔مجموعة) مع تمييز التقدير والوقت والمفقود.
  static List<ComparisonFieldRow> compareMetrics({
    required List<String> fieldKeys,
    required Map<String, double?> leftMetrics,
    required Map<String, double?> rightMetrics,
    bool leftEstimated = false,
    bool rightEstimated = false,
    DateTime? leftObservedAtUtc,
    DateTime? rightObservedAtUtc,
    bool includeOptionalPct = false,
  }) {
    final rows = <ComparisonFieldRow>[];
    for (final key in fieldKeys) {
      final l = leftMetrics[key];
      final r = rightMetrics[key];
      final delta = (l != null && r != null) ? (l - r) : null;
      final pct = (includeOptionalPct && delta != null && r != null && r != 0)
          ? (delta / r.abs()) * 100.0
          : null;
      rows.add(
        ComparisonFieldRow(
          fieldKey: key,
          leftValue: l,
          rightValue: r,
          numericDelta: delta,
          optionalPctDelta: pct,
          leftEstimated: leftEstimated,
          rightEstimated: rightEstimated,
          leftObservedAtUtc: leftObservedAtUtc,
          rightObservedAtUtc: rightObservedAtUtc,
        ),
      );
    }
    return rows;
  }
}
