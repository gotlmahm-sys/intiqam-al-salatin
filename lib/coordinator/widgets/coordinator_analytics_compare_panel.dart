import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../theme.dart';

/// لوحة الإحصائيات والترتيب والمقارنة للمنسق خارج الحرب:
/// - إحصائيات لاعب واحد / مجموعة / المملكة
/// - مقارنة لاعبين أو مجموعتين مع التغير العددي والنسبي
/// - تمييز القيم المؤكدة والمفقودة واحترام rank_only دون تسريب القيمة
class CoordinatorAnalyticsComparePanel extends StatefulWidget {
  final int kingdomNumber;
  final List<({String userId, String name})> players;

  const CoordinatorAnalyticsComparePanel({
    super.key,
    required this.kingdomNumber,
    required this.players,
  });

  @override
  State<CoordinatorAnalyticsComparePanel> createState() =>
      _CoordinatorAnalyticsComparePanelState();
}

enum _AnalyticsScope { player, group, kingdom }

class _CoordinatorAnalyticsComparePanelState
    extends State<CoordinatorAnalyticsComparePanel> {
  final _featureService = UnifiedFeatureService.instance;
  final _tableService = DynamicWarTablesService.instance;

  _AnalyticsScope _scope = _AnalyticsScope.kingdom;
  String _selectedFeatureKey = 'combat_power';
  int _periodDays = 30; // 7, 30, 0 (all)

  String? _selectedPlayerA;
  String? _selectedPlayerB;
  String? _selectedGroupA;
  String? _selectedGroupB;


  String _fmtNum(double? val) {
    if (val == null) return 'غير مدخل';
    if ((val - val.roundToDouble()).abs() < 0.01) {
      return val.round().toString();
    }
    return val.toStringAsFixed(2);
  }

  String _fmtDeltaPct(double? a, double? b) {
    if (a == null || b == null || a == 0) return '—';
    final pct = ((b - a) / a) * 100.0;
    final sign = pct >= 0 ? '+' : '';
    return '$sign${pct.toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    final specs = UnifiedFeatureService.defaultSpecs
        .where((s) => s.supportsRanking || s.supportsStatistics)
        .toList();
    if (!specs.any((s) => s.featureKey == _selectedFeatureKey) &&
        specs.isNotEmpty) {
      _selectedFeatureKey = specs.first.featureKey;
    }

    final session = SupabaseAuthService.instance.currentSession;
    final coordId = session.userId.isNotEmpty ? session.userId : 'coordinator';
    final coordRole = ActiveKingdomService.instance.activeRole ?? session.primaryRole;
    final statuses = _featureService.getCoordinatorOverviewForFeature(
      coordinatorUserId: coordId,
      coordinatorRole: coordRole,
      kingdomNumber: widget.kingdomNumber,
      featureKey: _selectedFeatureKey,
      kingdomPlayers: widget.players,
    );
    final cutoff = _periodDays > 0
        ? DateTime.now().toUtc().subtract(Duration(days: _periodDays))
        : null;
    final filteredStatuses = statuses
        .where((s) => s.state == CoordinatorAccessState.allowed)
        .where(
          (s) =>
              cutoff == null ||
              (s.updatedAtUtc != null && s.updatedAtUtc!.isAfter(cutoff)),
        )
        .toList();

    final groups = _tableService.groups;
    final playerMap = <String, String>{
      for (final p in widget.players) p.userId: p.name,
      for (final s in filteredStatuses) s.playerUserId: s.playerName,
    };

    // تجميع مؤكد vs مفقود دون تحويل الغائب إلى صفر
    final confirmedValues = <double>[];
    var missingCount = 0;
    for (final s in filteredStatuses) {
      final numVal = s.canonicalValue;
      if (numVal == null) {
        missingCount++;
      } else {
        confirmedValues.add(numVal);
      }
    }
    final kingdomSum = confirmedValues.fold<double>(0, (s, v) => s + v);
    final kingdomAvg =
        confirmedValues.isEmpty ? null : kingdomSum / confirmedValues.length;

    double? groupSum(String? groupId) {
      if (groupId == null) return null;
      final grp = groups.where((g) => g.id == groupId).firstOrNull;
      if (grp == null) return null;
      var hasAny = false;
      var sum = 0.0;
      for (final s in filteredStatuses) {
        if (grp.memberNames.contains(s.playerName) ||
            grp.memberNames.contains(s.playerUserId)) {
          final v = s.canonicalValue;
          if (v != null) {
            hasAny = true;
            sum += v;
          }
        }
      }
      return hasAny ? sum : null;
    }

    double? playerVal(String? userId) {
      if (userId == null) return null;
      final s = filteredStatuses
          .where((e) => e.playerUserId == userId)
          .firstOrNull;
      return s?.canonicalValue;
    }

    return Card(
      key: const Key('coord_analytics_compare_panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'الإحصائيات والترتيب والمقارنة (خارج الحرب)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('analytics_scope_kingdom'),
                  label: const Text('المملكة', style: TextStyle(fontSize: 12)),
                  selected: _scope == _AnalyticsScope.kingdom,
                  onSelected: (_) =>
                      setState(() => _scope = _AnalyticsScope.kingdom),
                ),
                ChoiceChip(
                  key: const Key('analytics_scope_group'),
                  label: const Text('مقارنة مجموعات', style: TextStyle(fontSize: 12)),
                  selected: _scope == _AnalyticsScope.group,
                  onSelected: (_) =>
                      setState(() => _scope = _AnalyticsScope.group),
                ),
                ChoiceChip(
                  key: const Key('analytics_scope_player'),
                  label: const Text('مقارنة لاعبين', style: TextStyle(fontSize: 12)),
                  selected: _scope == _AnalyticsScope.player,
                  onSelected: (_) =>
                      setState(() => _scope = _AnalyticsScope.player),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    key: const Key('analytics_feature_dd'),
                    initialValue: _selectedFeatureKey,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الميزة / الحقل',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: specs
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.featureKey,
                            child: Text(s.displayName),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedFeatureKey = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    key: const Key('analytics_period_dd'),
                    initialValue: _periodDays,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الفترة',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 7, child: Text('آخر 7 أيام')),
                      DropdownMenuItem(value: 30, child: Text('آخر 30 يوماً')),
                      DropdownMenuItem(value: 0, child: Text('كل الفترات')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _periodDays = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_scope == _AnalyticsScope.kingdom)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _kpiChip('بيانات مؤكدة', '${confirmedValues.length}'),
                  _kpiChip('قيم مفقودة', '$missingCount'),
                  _kpiChip('الإجمالي المؤكد', _fmtNum(confirmedValues.isEmpty ? null : kingdomSum)),
                  _kpiChip('المتوسط', _fmtNum(kingdomAvg)),
                ],
              )
            else if (_scope == _AnalyticsScope.group)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _selectedGroupA,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'المجموعة الأولى',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: groups
                              .map(
                                (g) => DropdownMenuItem<String?>(
                                  value: g.id,
                                  child: Text(g.name),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _selectedGroupA = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _selectedGroupB,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'المجموعة الثانية',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: groups
                              .map(
                                (g) => DropdownMenuItem<String?>(
                                  value: g.id,
                                  child: Text(g.name),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _selectedGroupB = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (_) {
                      final a = groupSum(_selectedGroupA);
                      final b = groupSum(_selectedGroupB);
                      final diff = (a != null && b != null) ? (b - a) : null;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _kpiChip('المجموعة 1 (مؤكد)', _fmtNum(a)),
                          _kpiChip('المجموعة 2 (مؤكد)', _fmtNum(b)),
                          _kpiChip('الفرق العددي', _fmtNum(diff)),
                          _kpiChip('النسبة', _fmtDeltaPct(a, b)),
                        ],
                      );
                    },
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _selectedPlayerA,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'اللاعب الأول',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: playerMap.entries
                              .map(
                                (e) => DropdownMenuItem<String?>(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _selectedPlayerA = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _selectedPlayerB,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'اللاعب الثاني',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: playerMap.entries
                              .map(
                                (e) => DropdownMenuItem<String?>(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _selectedPlayerB = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (_) {
                      final a = playerVal(_selectedPlayerA);
                      final b = playerVal(_selectedPlayerB);
                      final diff = (a != null && b != null) ? (b - a) : null;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _kpiChip('اللاعب 1', _fmtNum(a)),
                          _kpiChip('اللاعب 2', _fmtNum(b)),
                          _kpiChip('الفرق العددي', _fmtNum(diff)),
                          _kpiChip('النسبة', _fmtDeltaPct(a, b)),
                        ],
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _kpiChip(String label, String value) {
    return Chip(
      label: Text(
        '$label: $value',
        style: const TextStyle(
          fontSize: 12,
          color: AppColors.lightNumericText,
        ),
      ),
    );
  }
}
