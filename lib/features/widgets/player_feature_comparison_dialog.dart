import 'package:flutter/material.dart';

import '../../profile/models/player_profile_preferences.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';

/// نافذة مقارنة لاعبين في ميزة مسجلة، مقسمة لجانبين متجاوبين،
/// مع فرض الصلاحيات على كل جانب ومنع التسريب غير المباشر.
class PlayerFeatureComparisonDialog extends StatefulWidget {
  final UnifiedFeatureSpec spec;
  final String currentUserId;
  final String currentUserName;
  final AppRole currentUserRole;
  final int kingdomNumber;

  const PlayerFeatureComparisonDialog({
    super.key,
    required this.spec,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
    required this.kingdomNumber,
  });

  @override
  State<PlayerFeatureComparisonDialog> createState() =>
      _PlayerFeatureComparisonDialogState();
}

class _PlayerFeatureComparisonDialogState
    extends State<PlayerFeatureComparisonDialog> {
  final _service = UnifiedFeatureService.instance;
  String? _targetUserId;
  String? _targetUserName;
  FeatureStatsPeriod _period = FeatureStatsPeriod.lastMonth;
  String _metricType = 'current'; // current | last_delta | period_delta | avg_increase

  @override
  Widget build(BuildContext context) {
    final authorized = _service.accessibleOwnersForFeature(
      viewerUserId: widget.currentUserId,
      viewerRole: widget.currentUserRole,
      viewerKingdomNumber: widget.kingdomNumber,
      featureKey: widget.spec.featureKey,
    );

    if (_targetUserId == null && authorized.isNotEmpty) {
      _targetUserId = authorized.first.userId;
      _targetUserName = authorized.first.name;
    }

    final comparison = _targetUserId == null
        ? null
        : _service.comparePlayersForFeature(
            viewerUserId: widget.currentUserId,
            viewerRole: widget.currentUserRole,
            viewerKingdomNumber: widget.kingdomNumber,
            leftUserId: widget.currentUserId,
            leftUserName: widget.currentUserName,
            leftKingdomNumber: widget.kingdomNumber,
            rightUserId: _targetUserId!,
            rightUserName: _targetUserName ?? _targetUserId!,
            rightKingdomNumber: widget.kingdomNumber,
            featureKey: widget.spec.featureKey,
            period: _period,
          );

    return AlertDialog(
      title: Text('مقارنة: ${widget.spec.displayName}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (authorized.isEmpty)
                const Text(
                  'لا يوجد لاعبون مصرح بمشاهدتهم للمقارنة في هذه الميزة.',
                  style: TextStyle(fontSize: 13),
                )
              else ...[
                DropdownButtonFormField<String>(
                  key: const Key('compare_target_player_dd'),
                  initialValue: _targetUserId,
                  decoration: const InputDecoration(
                    labelText: 'اللاعب المقارن به',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: authorized
                      .map((p) => DropdownMenuItem(value: p.userId, child: Text(p.name)))
                      .toList(),
                  onChanged: (val) {
                    if (val == null) return;
                    final match = authorized.firstWhere((p) => p.userId == val);
                    setState(() {
                      _targetUserId = match.userId;
                      _targetUserName = match.name;
                    });
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('القيمة الحالية', style: TextStyle(fontSize: 11)),
                      selected: _metricType == 'current',
                      onSelected: (_) => setState(() => _metricType = 'current'),
                    ),
                    ChoiceChip(
                      label: const Text('منذ آخر إدخال', style: TextStyle(fontSize: 11)),
                      selected: _metricType == 'last_delta',
                      onSelected: (_) => setState(() => _metricType = 'last_delta'),
                    ),
                    ChoiceChip(
                      label: const Text('آخر 7 أيام', style: TextStyle(fontSize: 11)),
                      selected: _metricType == 'period_delta' && _period == FeatureStatsPeriod.lastWeek,
                      onSelected: (_) => setState(() {
                        _metricType = 'period_delta';
                        _period = FeatureStatsPeriod.lastWeek;
                      }),
                    ),
                    ChoiceChip(
                      label: const Text('آخر شهر', style: TextStyle(fontSize: 11)),
                      selected: _metricType == 'period_delta' && _period == FeatureStatsPeriod.lastMonth,
                      onSelected: (_) => setState(() {
                        _metricType = 'period_delta';
                        _period = FeatureStatsPeriod.lastMonth;
                      }),
                    ),
                    ChoiceChip(
                      label: const Text('الزيادة المؤكدة', style: TextStyle(fontSize: 11)),
                      selected: _metricType == 'avg_increase',
                      onSelected: (_) => setState(() => _metricType = 'avg_increase'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (comparison != null)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildSideCard(comparison.left)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildSideCard(comparison.right)),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('إغلاق')),
      ],
    );
  }

  Widget _buildSideCard(PlayerComparisonSide side) {
    String displayValue;
    if (!side.accessAllowed) {
      displayValue = 'محجوب / غير مسموح';
    } else if (side.status == 'not_entered') {
      displayValue = 'غير مدخل';
    } else {
      final rawNum = switch (_metricType) {
        'last_delta' => side.stats?.lastDelta,
        'period_delta' => side.stats?.netChange,
        'avg_increase' => side.stats?.confirmedIncrease,
        _ => side.currentValue,
      };
      displayValue = rawNum == null
          ? 'بيانات غير كافية'
          : formatNumberReadable(rawNum.round());
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.lightSurfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            side.userName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            displayValue,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: side.accessAllowed ? AppColors.lightPrimary : AppColors.statusDanger,
            ),
          ),
        ],
      ),
    );
  }
}
