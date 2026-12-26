import 'package:flutter/material.dart';

import '../../rbac/models/rbac_models.dart';
import '../services/unified_feature_service.dart';
import '../widgets/feature_shell_scaffold.dart';

/// شاشة «عدد الذهب» — النموذج التطبيقي الأول على نواة المعمارية الموحدة
/// تستفيد تلقائياً من: Feature Registry، الصلاحيات، التبديل، السجل، والترتيب.
class GoldCountFeatureScreen extends StatelessWidget {
  final String viewerUserId;
  final String viewerUserName;
  final AppRole viewerRole;
  final int kingdomNumber;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const GoldCountFeatureScreen({
    super.key,
    required this.viewerUserId,
    required this.viewerUserName,
    required this.viewerRole,
    required this.kingdomNumber,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  Widget build(BuildContext context) {
    final spec = UnifiedFeatureService.instance.getSpec('gold_count')!;
    return FeatureShellScaffold(
      spec: spec,
      viewerUserId: viewerUserId,
      viewerUserName: viewerUserName,
      viewerRole: viewerRole,
      kingdomNumber: kingdomNumber,
      onToggleTheme: onToggleTheme,
      isDarkMode: isDarkMode,
    );
  }
}
