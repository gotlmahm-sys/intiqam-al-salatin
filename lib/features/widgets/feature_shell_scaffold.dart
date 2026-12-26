import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../profile/models/player_profile_preferences.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';
import 'feature_statistics_sheet.dart';
import 'workflow_action_menu.dart';

/// مكون شارة حالة الصلاحية الحالية داخل أي ميزة موحدة
class FeaturePermissionStatus extends StatelessWidget {
  final bool isOwnData;
  final bool canEdit;

  const FeaturePermissionStatus({
    super.key,
    required this.isOwnData,
    required this.canEdit,
  });

  @override
  Widget build(BuildContext context) {
    final label = isOwnData
        ? 'بياناتي الخاصة'
        : (canEdit ? 'مشاهدة وتعديل مفوّض' : 'عرض فقط');
    final color = isOwnData
        ? AppColors.primaryBronze
        : (canEdit ? AppColors.statusSuccess : AppColors.statusWarning);
    return Container(
      key: const Key('feature_permission_status_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

/// زر التبديل بين بيانات اللاعبين لنفس الميزة تحديداً (لا يعرض لاعبين لميزة أخرى)
class FeatureOwnerSwitcher extends StatelessWidget {
  final String currentOwnerId;
  final String selfUserId;
  final String selfUserName;
  final List<({String userId, String name, bool canEdit})> availableOwners;
  final ValueChanged<({String userId, String name})> onSelectOwner;

  const FeatureOwnerSwitcher({
    super.key,
    required this.currentOwnerId,
    required this.selfUserId,
    required this.selfUserName,
    required this.availableOwners,
    required this.onSelectOwner,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: const Key('feature_owner_switcher_btn'),
      icon: const Icon(Icons.swap_horiz, size: 18),
      label: Text(
        currentOwnerId == selfUserId ? 'التبديل' : 'العودة لبياناتي / التبديل',
      ),
      onPressed: () {
        showModalBottomSheet<void>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'التبديل بين اللاعبين المصرح بهم لهذه الميزة',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    key: Key('switch_owner_$selfUserId'),
                    leading: const Icon(Icons.person),
                    title: Text('$selfUserName (بياناتي)'),
                    trailing: currentOwnerId == selfUserId
                        ? const Icon(Icons.check, color: AppColors.statusSuccess)
                        : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      onSelectOwner((userId: selfUserId, name: selfUserName));
                    },
                  ),
                  if (availableOwners.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'لا يوجد لاعبون آخرون منحوك صلاحية لهذه الميزة حالياً.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    )
                  else
                    ...availableOwners.map(
                      (o) => ListTile(
                        key: Key('switch_owner_${o.userId}'),
                        leading: Icon(
                          o.canEdit ? Icons.edit_note : Icons.visibility_outlined,
                        ),
                        title: Text(o.name),
                        subtitle: Text(o.canEdit ? 'مشاهدة وتعديل' : 'عرض فقط'),
                        trailing: currentOwnerId == o.userId
                            ? const Icon(
                                Icons.check,
                                color: AppColors.statusSuccess,
                              )
                            : null,
                        onTap: () {
                          Navigator.pop(ctx);
                          onSelectOwner((userId: o.userId, name: o.name));
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// عارض السجل الزمني الموحد للميزة (مع فصل العام عن الحرب وعرض هوية المعدّل)
class FeatureHistoryView extends StatelessWidget {
  final List<FeatureAuditRecord> records;

  const FeatureHistoryView({super.key, required this.records});

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text('لا توجد سجلات تعديل مسجلة بعد.', textAlign: TextAlign.center),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: records.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, idx) {
        final r = records[idx];
        final dt = r.recordedAtUtc;
        final timeStr =
            '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} GMT';
        final deltaPrefix = r.delta >= 0 ? '+' : '';
        return ListTile(
          key: Key('feature_history_row_${r.id}'),
          dense: true,
          title: Text(
            '${formatNumberReadable(r.newValue)} (${r.previousValue == null ? 'بداية' : '$deltaPrefix${formatNumberReadable(r.delta)}'})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            'المعدّل: ${r.actorName} • السياق: ${r.contextType == FeatureContextType.war ? 'حرب' : 'عام'} • $timeStr',
            style: const TextStyle(fontSize: 12),
          ),
        );
      },
    );
  }
}

/// عارض الترتيب والمقارنة مع احترام الخصوصية
class FeatureRankingView extends StatelessWidget {
  final List<FeatureRankingEntry> entries;
  final bool byDelta;

  const FeatureRankingView({
    super.key,
    required this.entries,
    this.byDelta = false,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'لا توجد بيانات متاحة للترتيب حالياً.',
          textAlign: TextAlign.center,
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, idx) {
        final e = entries[idx];
        final val = byDelta ? e.periodDelta : e.currentValue;
        return ListTile(
          key: Key('feature_rank_row_${e.ownerUserId}'),
          leading: CircleAvatar(
            radius: 14,
            child: Text('${e.rank}', style: const TextStyle(fontSize: 12)),
          ),
          title: Text(e.ownerName),
          trailing: Text(
            e.isHiddenByPrivacy || val == null
                ? 'محجوب للخصوصية'
                : formatNumberReadable(val),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: e.isHiddenByPrivacy
                  ? Colors.grey
                  : AppColors.primaryBronze,
            ),
          ),
        );
      },
    );
  }
}

/// الغلاف الموحد لأي ميزة بسيطة تدعم: عرض/تعديل، تبديل اللاعب، السجل، الترتيب، وحالة الصلاحية
class FeatureShellScaffold extends StatefulWidget {
  final UnifiedFeatureSpec spec;
  final String viewerUserId;
  final String viewerUserName;
  final AppRole viewerRole;
  final int kingdomNumber;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const FeatureShellScaffold({
    super.key,
    required this.spec,
    required this.viewerUserId,
    required this.viewerUserName,
    required this.viewerRole,
    required this.kingdomNumber,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<FeatureShellScaffold> createState() => _FeatureShellScaffoldState();
}

class _FeatureShellScaffoldState extends State<FeatureShellScaffold> {
  final _service = UnifiedFeatureService.instance;
  final _inputCtrl = TextEditingController();
  final _inputFocus = FocusNode();

  late String _activeOwnerId;
  late String _activeOwnerName;
  bool _isEditing = false;
  bool _showRanking = false;
  bool _rankByDelta = false;
  double _selectedMultiplier = 1.0;

  @override
  void initState() {
    super.initState();
    _activeOwnerId = widget.viewerUserId;
    _activeOwnerName = widget.viewerUserName;
    if (widget.spec.allowedMultipliers.isNotEmpty) {
      _selectedMultiplier = widget.spec.allowedMultipliers.first.toDouble();
    }
    _service.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    _inputCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _handleSave() async {
    final raw = DecimalInputParser.parse(_inputCtrl.text) ?? 0.0;
    try {
      await _service.upsertFeatureValue(
        actorUserId: widget.viewerUserId,
        actorName: widget.viewerUserName,
        actorRole: widget.viewerRole,
        actorKingdomNumber: widget.kingdomNumber,
        ownerUserId: _activeOwnerId,
        ownerName: _activeOwnerName,
        ownerKingdomNumber: widget.kingdomNumber,
        featureKey: widget.spec.featureKey,
        rawInputValue: raw,
        appliedMultiplier: _selectedMultiplier,
      );
      if (mounted) {
        setState(() => _isEditing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ القيمة بنجاح.'),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: AppColors.statusDanger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = _service.resolveAccess(
      viewerUserId: widget.viewerUserId,
      viewerRole: widget.viewerRole,
      viewerKingdomNumber: widget.kingdomNumber,
      ownerUserId: _activeOwnerId,
      ownerKingdomNumber: widget.kingdomNumber,
      featureKey: widget.spec.featureKey,
    );

    final current = access.canView
        ? _service.getCurrentValue(
            viewerUserId: widget.viewerUserId,
            viewerRole: widget.viewerRole,
            viewerKingdomNumber: widget.kingdomNumber,
            ownerUserId: _activeOwnerId,
            ownerKingdomNumber: widget.kingdomNumber,
            featureKey: widget.spec.featureKey,
          )
        : null;

    final history = access.canView
        ? _service.getHistory(
            viewerUserId: widget.viewerUserId,
            viewerRole: widget.viewerRole,
            viewerKingdomNumber: widget.kingdomNumber,
            ownerUserId: _activeOwnerId,
            ownerKingdomNumber: widget.kingdomNumber,
            featureKey: widget.spec.featureKey,
            contextType: FeatureContextType.general,
          )
        : const <FeatureAuditRecord>[];

    final availableOwners = _service.accessibleOwnersForFeature(
      viewerUserId: widget.viewerUserId,
      viewerRole: widget.viewerRole,
      viewerKingdomNumber: widget.kingdomNumber,
      featureKey: widget.spec.featureKey,
    );

    final ranking = _service.getRanking(
      viewerUserId: widget.viewerUserId,
      viewerRole: widget.viewerRole,
      kingdomNumber: widget.kingdomNumber,
      featureKey: widget.spec.featureKey,
      byDelta: _rankByDelta,
    );

    return Scaffold(
      appBar: PlatformTopHeader(
        title: widget.spec.displayName,
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        extraActions: [
          WorkflowActionMenu(
            featureKeys: [widget.spec.featureKey],
            viewerUserId: widget.viewerUserId,
            viewerUserName: widget.viewerUserName,
            viewerRole: widget.viewerRole,
            kingdomNumber: widget.kingdomNumber,
            targetOwnerUserId: _activeOwnerId,
            targetOwnerName: _activeOwnerName,
            onSwitchPlayer: (_, ownerId, ownerName, _) {
              setState(() {
                _activeOwnerId = ownerId;
                _activeOwnerName = ownerName;
                _isEditing = false;
              });
            },
          ),
        ],
      ),
      body: KeyboardAwareFormScope(
        fields: [
          KeyboardFieldEntry(
            focusNode: _inputFocus,
            controller: _inputCtrl,
            onCleared: () => setState(() {}),
          ),
        ],
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FeaturePermissionStatus(
                  isOwnData: _activeOwnerId == widget.viewerUserId,
                  canEdit: access.canEdit,
                ),
                FeatureOwnerSwitcher(
                  currentOwnerId: _activeOwnerId,
                  selfUserId: widget.viewerUserId,
                  selfUserName: widget.viewerUserName,
                  availableOwners: availableOwners,
                  onSelectOwner: (selected) {
                    setState(() {
                      _activeOwnerId = selected.userId;
                      _activeOwnerName = selected.name;
                      _isEditing = false;
                    });
                  },
                ),
                OutlinedButton.icon(
                  key: const Key('feature_stats_btn'),
                  icon: const Icon(Icons.query_stats, size: 18),
                  label: const Text('الإحصائيات'),
                  onPressed: access.canView
                      ? () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => FeatureStatisticsSheet(
                                spec: widget.spec,
                                viewerUserId: widget.viewerUserId,
                                viewerRole: widget.viewerRole,
                                kingdomNumber: widget.kingdomNumber,
                                ownerUserId: _activeOwnerId,
                                ownerName: _activeOwnerName,
                              ),
                            ),
                          );
                        }
                      : null,
                ),
                OutlinedButton.icon(
                  key: const Key('feature_ranking_toggle_btn'),
                  icon: const Icon(Icons.leaderboard_outlined, size: 18),
                  label: Text(_showRanking ? 'إخفاء الترتيب' : 'ترتيبي'),
                  onPressed: () => setState(() => _showRanking = !_showRanking),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'صاحب البيانات: $_activeOwnerName',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    if (!access.canView)
                      const Text(
                        'لا تملك صلاحية عرض هذه البيانات.',
                        style: TextStyle(color: AppColors.statusDanger),
                      )
                    else if (!_isEditing) ...[
                      Text(
                        current != null
                            ? formatNumberReadable(current.canonicalValue)
                            : 'لا توجد قيمة مسجلة بعد',
                        key: const Key('feature_current_value_text'),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryBronze,
                        ),
                      ),
                      if (current != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'آخر تعديل بواسطة: ${current.lastActorName}',
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (access.canEdit)
                        FilledButton.icon(
                          key: const Key('feature_edit_btn'),
                          onPressed: () {
                            _inputCtrl.text = current != null
                                ? current.rawInputValue.toStringAsFixed(0)
                                : '';
                            setState(() => _isEditing = true);
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('تعديل'),
                        ),
                    ] else ...[
                      UnifiedDecimalField(
                        key: const Key('feature_value_input'),
                        controller: _inputCtrl,
                        focusNode: _inputFocus,
                        labelText: widget.spec.displayName,
                        hintText: '0',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          FilledButton.icon(
                            key: const Key('feature_save_btn'),
                            onPressed: _handleSave,
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text('حفظ'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => setState(() => _isEditing = false),
                            child: const Text('إلغاء'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_showRanking) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'ترتيب اللاعبين',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          ChoiceChip(
                            label: const Text('القيمة الحالية'),
                            selected: !_rankByDelta,
                            onSelected: (_) =>
                                setState(() => _rankByDelta = false),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: const Text('الزيادة'),
                            selected: _rankByDelta,
                            onSelected: (_) =>
                                setState(() => _rankByDelta = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FeatureRankingView(entries: ranking, byDelta: _rankByDelta),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'سجل التعديلات (خارج الحرب)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    FeatureHistoryView(records: history),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
