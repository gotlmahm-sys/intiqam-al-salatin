import 'package:flutter/material.dart';

import '../../rbac/models/rbac_models.dart';
import '../../features/models/unified_feature_models.dart';
import '../../features/services/unified_feature_service.dart';
import '../../features/widgets/player_feature_card.dart';
import '../../features/widgets/stat_metric_card.dart';
import '../../theme.dart';

/// لوحة المنسق لمراقبة حالة الميزات المسجلة عبر لاعبي المملكة
/// تعرض الحالات الصريحة دون تصفير أي خانة غير مدخلة أو محجوبة أو منتهية،
/// ولا تحتوي على أي نماذج إدخال شخصية للاعبين.
class CoordinatorFeatureOverviewPanel extends StatefulWidget {
  final String coordinatorUserId;
  final AppRole coordinatorRole;
  final int kingdomNumber;
  final List<({String userId, String name})> players;

  const CoordinatorFeatureOverviewPanel({
    super.key,
    required this.coordinatorUserId,
    required this.coordinatorRole,
    required this.kingdomNumber,
    this.players = const [],
  });

  @override
  State<CoordinatorFeatureOverviewPanel> createState() =>
      _CoordinatorFeatureOverviewPanelState();
}

class _CoordinatorFeatureOverviewPanelState
    extends State<CoordinatorFeatureOverviewPanel> {
  final _service = UnifiedFeatureService.instance;
  late String _selectedFeatureKey;

  @override
  void initState() {
    super.initState();
    _selectedFeatureKey = UnifiedFeatureService.defaultSpecs.first.featureKey;
    _service.addListener(_onChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final spec = _service.getSpec(_selectedFeatureKey) ??
        UnifiedFeatureService.defaultSpecs.first;

    final effectivePlayers = widget.players.isNotEmpty
        ? widget.players
        : <({String userId, String name})>[];

    final statuses = _service.getCoordinatorOverviewForFeature(
      coordinatorUserId: widget.coordinatorUserId,
      coordinatorRole: widget.coordinatorRole,
      kingdomNumber: widget.kingdomNumber,
      featureKey: spec.featureKey,
      kingdomPlayers: effectivePlayers,
    );

    final allowed = statuses
        .where((s) => s.state == CoordinatorAccessState.allowed)
        .toList();
    final notEntered = statuses
        .where((s) => s.state == CoordinatorAccessState.notEntered)
        .length;
    final deniedOrHidden = statuses.length - allowed.length - notEntered;

    final ranking = _service.getRanking(
      viewerUserId: widget.coordinatorUserId,
      viewerRole: widget.coordinatorRole,
      kingdomNumber: widget.kingdomNumber,
      featureKey: spec.featureKey,
    );
    final rankByUserId = {for (final r in ranking) r.ownerUserId: r.rank};

    return Container(
      key: const Key('coordinator_feature_overview_panel'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBorder
              : AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.visibility_outlined,
                  color: AppColors.primaryBronze, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'نظرة المنسق على ميزات اللاعبين (قراءة وصلاحيات فقط)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              Flexible(
                child: DropdownButton<String>(
                  key: const Key('coord_feature_selector'),
                  value: spec.featureKey,
                  isDense: true,
                  isExpanded: true,
                  onChanged: (next) {
                    if (next != null) {
                      setState(() => _selectedFeatureKey = next);
                    }
                  },
                  items: _service.specs
                      .map(
                        (s) => DropdownMenuItem(
                          value: s.featureKey,
                          child: Text(
                            s.displayName,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const Key('coord_add_input_type_btn'),
              onPressed: () => _showAddInputTypeDialog(context),
              icon: const Icon(Icons.add_circle_outline, size: 16),
              label: const Text('إضافة نوع إدخال جديد',
                  style: TextStyle(fontSize: 12)),
            ),
          ),
          const SizedBox(height: 10),
          StatMetricCard(
            key: const Key('coord_feature_stat_card'),
            title: 'ملخص توفر بيانات: ${spec.displayName}',
            primaryValue: '${allowed.length} متاحة من ${statuses.length}',
            subtitle:
                'غير مدخل: $notEntered • غير مسموح/محجوب/منتهي: $deniedOrHidden (دون تصفير)',
            dataSource: 'سجل الميزات (${spec.featureKey}) + صلاحيات اللاعبين',
            calculationMethod:
                'عدّ اللاعبين ذوي الصلاحية السارية غير المحجوبة بالمنع الصريح',
            periodLabel: 'الحالة الحالية للمملكة #${widget.kingdomNumber}',
            authorizedCount: allowed.length,
            notEnteredCount: notEntered,
            deniedOrHiddenCount: deniedOrHidden,
            authorizedPlayers: allowed.map((a) => a.playerName).toList(),
          ),
          if (statuses.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'لا يوجد لاعبون مرتبطون بهذه المملكة حاليًا.',
                style: TextStyle(fontSize: 12),
              ),
            )
          else
            ...statuses.map(
              (status) => PlayerFeatureCard(
                key: Key('coord_player_card_${status.playerUserId}'),
                status: status,
                featureDisplayName: spec.displayName,
                rank: rankByUserId[status.playerUserId],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showAddInputTypeDialog(BuildContext context) async {
    final keyCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final unitCtrl = TextEditingController(text: 'عدد');

    final createdKey = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إضافة نوع إدخال جديد (سجل الميزات)',
              style: TextStyle(fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('new_input_type_key_field'),
                controller: keyCtrl,
                decoration: const InputDecoration(
                  labelText: 'المعرّف البرمجي (مثل: dragon_essence)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('new_input_type_name_field'),
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'الاسم الظاهر للاعبين',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('new_input_type_unit_field'),
                controller: unitCtrl,
                decoration: const InputDecoration(
                  labelText: 'وحدة القياس',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_add_input_type_btn'),
              onPressed: () async {
                final k = keyCtrl.text.trim();
                final n = nameCtrl.text.trim();
                if (k.isEmpty || n.isEmpty) return;
                if (_service.getSpec(k) == null) {
                  _service.registerFeature(
                    UnifiedFeatureSpec(
                      featureKey: k,
                      displayName: n,
                      displayNameEn: n,
                      category: 'player_data',
                      dataType: FeatureDataType.numeric,
                      canonicalUnit: unitCtrl.text.trim().isEmpty
                          ? 'عدد'
                          : unitCtrl.text.trim(),
                    ),
                  );
                }
                await _service.setKingdomFeatureEnabled(
                  kingdomNumber: widget.kingdomNumber,
                  featureKey: k,
                  enabled: true,
                );
                if (ctx.mounted) Navigator.of(ctx).pop(k);
              },
              child: const Text('تفعيل وإتاحة للاعبين'),
            ),
          ],
        ),
      ),
    );
    if (createdKey != null && mounted) {
      setState(() => _selectedFeatureKey = createdKey);
    }
  }
}
