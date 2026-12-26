import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/evolution_table_models.dart';

/// إحصائيات استخدام أيقونة قسم تطوير
class EvolutionIconUsageStat {
  final String categoryId;
  final String categoryName;
  final int tapCount;
  final String lastUserId;
  final DateTime lastTappedAtUtc;

  const EvolutionIconUsageStat({
    required this.categoryId,
    required this.categoryName,
    required this.tapCount,
    required this.lastUserId,
    required this.lastTappedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'categoryId': categoryId,
    'categoryName': categoryName,
    'tapCount': tapCount,
    'lastUserId': lastUserId,
    'lastTappedAtUtc': lastTappedAtUtc.toIso8601String(),
  };

  factory EvolutionIconUsageStat.fromMap(Map<String, dynamic> map) =>
      EvolutionIconUsageStat(
        categoryId: map['categoryId']?.toString() ?? '',
        categoryName: map['categoryName']?.toString() ?? '',
        tapCount: (map['tapCount'] as num?)?.toInt() ?? 0,
        lastUserId: map['lastUserId']?.toString() ?? 'player',
        lastTappedAtUtc:
            DateTime.tryParse(map['lastTappedAtUtc']?.toString() ?? '') ??
                DateTime.now().toUtc(),
      );
}

/// متتبع استخدام أيقونات أقسام التطوير
class EvolutionIconUsageTracker extends ChangeNotifier {
  static final EvolutionIconUsageTracker instance =
      EvolutionIconUsageTracker._();
  EvolutionIconUsageTracker._();

  static const _storageKey = 'evolution_icon_usage_stats_v1';
  final Map<String, EvolutionIconUsageStat> _stats = {};

  Map<String, EvolutionIconUsageStat> get stats => Map.unmodifiable(_stats);

  EvolutionIconUsageStat? get mostUsedCategory {
    if (_stats.isEmpty) return null;
    final list = _stats.values.toList()
      ..sort((a, b) => b.tapCount.compareTo(a.tapCount));
    return list.first;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _stats.clear();
      for (final e in decoded.entries) {
        if (e.value is Map<String, dynamic>) {
          _stats[e.key] = EvolutionIconUsageStat.fromMap(
            e.value as Map<String, dynamic>,
          );
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> recordTap({
    required String categoryId,
    required String categoryName,
    required String userId,
  }) async {
    final prev = _stats[categoryId];
    _stats[categoryId] = EvolutionIconUsageStat(
      categoryId: categoryId,
      categoryName: categoryName,
      tapCount: (prev?.tapCount ?? 0) + 1,
      lastUserId: userId.isEmpty ? 'local_player' : userId,
      lastTappedAtUtc: DateTime.now().toUtc(),
    );
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = _stats.map((k, v) => MapEntry(k, v.toMap()));
      await prefs.setString(_storageKey, jsonEncode(map));
    } catch (_) {}
  }

  void clearForTesting() {
    _stats.clear();
    notifyListeners();
  }
}

/// قاعدة تخفيض مرنة حسب نطاق المستويات (مثال: 1–10 بتخفيض 50%، 11–100 بتخفيض 20%)
class TieredDiscountRule {
  final int fromLevel;
  final int toLevel;
  final double discountPercent;

  const TieredDiscountRule({
    required this.fromLevel,
    required this.toLevel,
    required this.discountPercent,
  });

  bool matchesLevel(int targetLevel) =>
      targetLevel >= fromLevel && targetLevel <= toLevel;
}

/// صف انتقال مستوى واحد (مثل 1 -> 2)
class EvolutionLevelTransitionRow {
  final int fromLevel;
  final int toLevel;
  final Map<String, double> baseCosts;
  final double appliedDiscountPercent;
  final Map<String, double> finalCosts;

  const EvolutionLevelTransitionRow({
    required this.fromLevel,
    required this.toLevel,
    required this.baseCosts,
    required this.appliedDiscountPercent,
    required this.finalCosts,
  });
}

/// ملخص تخطيط جدول التطوير: الصفوف المتدرجة + المقارنة برصيد اللاعب + أقصى مستوى ممكن
class EvolutionTieredPlanSummary {
  final int startLevel;
  final int targetLevel;
  final List<EvolutionLevelTransitionRow> rows;
  final Map<String, double> totalRequiredByResource;
  final Map<String, double> availableByResource;
  final Map<String, double> deficitByResource;
  final int maxReachableLevel;

  const EvolutionTieredPlanSummary({
    required this.startLevel,
    required this.targetLevel,
    required this.rows,
    required this.totalRequiredByResource,
    required this.availableByResource,
    required this.deficitByResource,
    required this.maxReachableLevel,
  });
}

/// محرك حساب التخفيض المتدرج ومقارنة رصيد اللاعب وحساب أقصى مستوى ممكن
class EvolutionTieredPlanner {
  static EvolutionTieredPlanSummary compute({
    required EvolutionTable table,
    required int fromLevel,
    required int toLevel,
    required List<TieredDiscountRule> rules,
    double fallbackUniformDiscountPercent = 0.0,
    Map<String, double> playerBalances = const {},
  }) {
    final safeFrom = fromLevel < 1 ? 1 : fromLevel;
    final safeTo = toLevel < safeFrom ? safeFrom : toLevel;

    final sortedLevels = [...table.rows]
      ..sort((a, b) => a.level.compareTo(b.level));

    final rows = <EvolutionLevelTransitionRow>[];
    final totals = <String, double>{};

    // حساب كل خطوة انتقال: (lvl - 1) -> lvl للمستويات ضمن النطاق (safeFrom + 1 .. safeTo)
    for (final entry in sortedLevels) {
      if (entry.level <= safeFrom || entry.level > safeTo) continue;

      double discount = fallbackUniformDiscountPercent;
      for (final r in rules) {
        if (r.matchesLevel(entry.level)) {
          discount = r.discountPercent;
          break;
        }
      }
      final clampedDisc = discount.clamp(0.0, 99.0);
      final factor = 1.0 - (clampedDisc / 100.0);

      final finalCosts = <String, double>{};
      for (final costEntry in entry.costs.entries) {
        final finalVal = (costEntry.value.toDouble() * factor).roundToDouble();
        finalCosts[costEntry.key] = finalVal;
        totals[costEntry.key] = (totals[costEntry.key] ?? 0.0) + finalVal;
      }

      rows.add(
        EvolutionLevelTransitionRow(
          fromLevel: entry.level - 1,
          toLevel: entry.level,
          baseCosts: entry.costs.map((k, v) => MapEntry(k, v.toDouble())),
          appliedDiscountPercent: clampedDisc,
          finalCosts: finalCosts,
        ),
      );
    }

    // حساب العجز وأقصى مستوى ممكن بالرصيد المتوفر
    final available = <String, double>{};
    final deficit = <String, double>{};
    for (final e in totals.entries) {
      final avail = playerBalances[e.key] ?? 0.0;
      available[e.key] = avail;
      deficit[e.key] = e.value > avail ? (e.value - avail) : 0.0;
    }

    var reachable = safeFrom;
    final runningRemaining = <String, double>{
      for (final k in totals.keys) k: playerBalances[k] ?? 0.0,
    };
    if (totals.isNotEmpty) {
      for (final row in rows) {
        var canAfford = true;
        for (final c in row.finalCosts.entries) {
          if ((runningRemaining[c.key] ?? 0.0) < c.value) {
            canAfford = false;
            break;
          }
        }
        if (!canAfford) break;
        for (final c in row.finalCosts.entries) {
          runningRemaining[c.key] = (runningRemaining[c.key] ?? 0.0) - c.value;
        }
        reachable = row.toLevel;
      }
    }

    return EvolutionTieredPlanSummary(
      startLevel: safeFrom,
      targetLevel: safeTo,
      rows: rows,
      totalRequiredByResource: totals,
      availableByResource: available,
      deficitByResource: deficit,
      maxReachableLevel: reachable,
    );
  }
}
