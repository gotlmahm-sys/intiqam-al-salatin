import 'package:flutter/material.dart';

import '../../rbac/models/rbac_models.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';
import 'feature_shell_scaffold.dart';
import 'feature_statistics_sheet.dart';
import 'player_feature_comparison_dialog.dart';

/// زر Workflow موحد يعتمد على Feature Registry:
/// - يختفي تلقائياً في الشاشات غير المدعومة أو الميزات التعريفية (مثل UUID).
/// - يحدد الميزة تلقائياً إذا كانت واحدة، أو يعرض اختيار الميزة إذا كانت متعددة.
/// - يعرض فقط العمليات التي تدعمها الميزة.
class WorkflowActionMenu extends StatelessWidget {
  final List<String> featureKeys;
  final String viewerUserId;
  final String viewerUserName;
  final AppRole viewerRole;
  final int kingdomNumber;
  final String targetOwnerUserId;
  final String targetOwnerName;
  final void Function(String featureKey, String ownerUserId, String ownerName, bool canEdit)?
      onSwitchPlayer;

  const WorkflowActionMenu({
    super.key,
    required this.featureKeys,
    required this.viewerUserId,
    required this.viewerUserName,
    required this.viewerRole,
    required this.kingdomNumber,
    required this.targetOwnerUserId,
    required this.targetOwnerName,
    this.onSwitchPlayer,
  });

  @override
  Widget build(BuildContext context) {
    final svc = UnifiedFeatureService.instance;
    final supportedSpecs = featureKeys
        .map(svc.getSpec)
        .whereType<UnifiedFeatureSpec>()
        .where((s) => s.supportsWorkflowMenu)
        .toList();

    if (supportedSpecs.isEmpty) {
      return const SizedBox.shrink();
    }

    return PopupMenuButton<String>(
      key: const Key('unified_workflow_action_menu_btn'),
      tooltip: 'إجراءات الميزة الموحدة',
      icon: const Icon(Icons.bolt_outlined),
      onSelected: (action) async {
        final spec = supportedSpecs.length == 1
            ? supportedSpecs.first
            : await _pickFeature(context, supportedSpecs);
        if (spec == null || !context.mounted) return;
        await _runAction(context, action, spec);
      },
      itemBuilder: (_) {
        final anyShare = supportedSpecs.any((s) => s.supportsShareOp);
        final anyStats = supportedSpecs.any((s) => s.supportsStatsOp);
        final anyRank = supportedSpecs.any((s) => s.supportsRankingOp);
        final anyCompare = supportedSpecs.any((s) => s.supportsCompareOp);
        return [
          if (anyShare)
            const PopupMenuItem(
              value: 'switch_player',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.switch_account_outlined, size: 18),
                title: Text('تبديل واجهة لاعب آخر'),
              ),
            ),
          if (anyStats)
            const PopupMenuItem(
              value: 'stats',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.insights_outlined, size: 18),
                title: Text('التطورات والتغيرات'),
              ),
            ),
          if (anyRank)
            const PopupMenuItem(
              value: 'ranking',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.leaderboard_outlined, size: 18),
                title: Text('الترتيب داخل المملكة'),
              ),
            ),
          if (anyCompare)
            const PopupMenuItem(
              value: 'compare',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.compare_arrows_outlined, size: 18),
                title: Text('مقارنة بلاعب آخر'),
              ),
            ),
        ];
      },
    );
  }

  Future<UnifiedFeatureSpec?> _pickFeature(
    BuildContext context,
    List<UnifiedFeatureSpec> specs,
  ) {
    return showDialog<UnifiedFeatureSpec>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختر الميزة'),
        children: specs
            .map(
              (s) => SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(s),
                child: Text(s.displayName),
              ),
            )
            .toList(),
      ),
    );
  }

  Future<void> _runAction(
    BuildContext context,
    String action,
    UnifiedFeatureSpec spec,
  ) async {
    final svc = UnifiedFeatureService.instance;
    if (action == 'stats' && spec.supportsStatsOp) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => FractionallySizedBox(
          heightFactor: 0.85,
          child: FeatureStatisticsSheet(
            spec: spec,
            viewerUserId: viewerUserId,
            viewerRole: viewerRole,
            kingdomNumber: kingdomNumber,
            ownerUserId: targetOwnerUserId,
            ownerName: targetOwnerName,
          ),
        ),
      );
      return;
    }
    if (action == 'ranking' && spec.supportsRankingOp) {
      final entries = svc.getRanking(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        kingdomNumber: kingdomNumber,
        featureKey: spec.featureKey,
      );
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('ترتيب: ${spec.displayName}'),
          content: SizedBox(
            width: 420,
            height: 360,
            child: FeatureRankingView(entries: entries),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
          ],
        ),
      );
      return;
    }
    if (action == 'compare' && spec.supportsCompareOp) {
      await showDialog<void>(
        context: context,
        builder: (_) => PlayerFeatureComparisonDialog(
          spec: spec,
          currentUserId: viewerUserId,
          currentUserName: viewerUserName,
          currentUserRole: viewerRole,
          kingdomNumber: kingdomNumber,
        ),
      );
      return;
    }
    if (action == 'switch_player' && spec.supportsShareOp) {
      final owners = svc.accessibleOwnersForFeature(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: kingdomNumber,
        featureKey: spec.featureKey,
      );
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('تبديل واجهة لاعب • ${spec.displayName}'),
          children: [
            SimpleDialogOption(
              onPressed: () {
                Navigator.of(ctx).pop();
                onSwitchPlayer?.call(spec.featureKey, viewerUserId, viewerUserName, true);
              },
              child: Text('$viewerUserName (بياناتي)'),
            ),
            if (owners.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا يوجد لاعبون مصرح بمشاهدتهم لهذه الميزة.'),
              )
            else
              ...owners.map(
                (o) => SimpleDialogOption(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    onSwitchPlayer?.call(spec.featureKey, o.userId, o.name, o.canEdit);
                  },
                  child: Text('${o.name} (${o.canEdit ? "مشاهدة وتعديل" : "مشاهدة فقط"})'),
                ),
              ),
          ],
        ),
      );
    }
  }
}
