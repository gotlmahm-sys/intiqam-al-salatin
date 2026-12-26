import 'package:flutter/material.dart';

import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/kingdom_models.dart';
import '../services/active_kingdom_service.dart';

/// ويدجت محدد ومبدل المملكة النشطة في الـ AppBar والواجهات الرئيسية (REQ-50)
/// يعرض حصراً الممالك المصرح للمستخدم بالدخول إليها مع إظهار دوره وصلاحياته في كل مملكة
class KingdomSelectorWidget extends StatelessWidget {
  final ActiveKingdomService? service;
  final bool isCompact;

  const KingdomSelectorWidget({
    super.key,
    this.service,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final activeService = service ?? ActiveKingdomService.instance;

    return ListenableBuilder(
      listenable: activeService,
      builder: (context, _) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        // حالة التحميل
        if (activeService.isLoading) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                key: Key('kingdom_selector_loading'),
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        final memberships = activeService.availableMemberships
            .where((m) => m.isActive)
            .toList();

        // حالة عدم وجود عضويات أو ممالك مصرح بها
        if (memberships.isEmpty) {
          return InkWell(
            key: const Key('kingdom_selector_empty'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _showNoKingdomsDialog(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[850] : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? Colors.grey[700]! : const Color(0xFF94A3B8),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 13,
                    color: isDark ? Colors.grey[300] : const Color(0xFF1E293B),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'بلا مملكة',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.grey[200] : const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final current = activeService.currentMembership;
        final currentNum = current?.kingdomNumber ?? 0;
        final currentRole = current?.roleInKingdom ?? AppRole.player;

        return InkWell(
          key: const Key('kingdom_selector_btn'),
          borderRadius: BorderRadius.circular(8),
          onTap: memberships.length > 1
              ? () => _showKingdomSelectionDialog(
                  context,
                  activeService,
                  memberships,
                )
              : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.primaryBronze.withValues(alpha: 0.18)
                  : AppColors.primaryGold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.primaryBronze.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.castle_outlined,
                  size: 16,
                  color: AppColors.primaryBronze,
                ),
                const SizedBox(width: 6),
                Text(
                  '#$currentNum',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryBronze,
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _getRoleBadgeColor(currentRole)
                          .withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      currentRole.titleArabic,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _getRoleBadgeColor(currentRole),
                      ),
                    ),
                  ),
                ],
                if (memberships.length > 1) ...[
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 18,
                    color: AppColors.primaryBronze,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getRoleBadgeColor(AppRole role) {
    switch (role) {
      case AppRole.owner:
      case AppRole.kingdomOwner:
        return AppColors.statusDanger;
      case AppRole.coordinator:
        return AppColors.statusSuccess;
      case AppRole.assistantCoordinator:
      case AppRole.assistantKingdom:
        return AppColors.statusInfo;
      case AppRole.player:
      case AppRole.temporaryPlayer:
      case AppRole.externalPlayer:
      case AppRole.temporaryExternal:
        return AppColors.primaryBronze;
    }
  }

  void _showNoKingdomsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.statusWarning),
              SizedBox(width: 8),
              Text('لا توجد ممالك نشطة'),
            ],
          ),
          content: const Text(
            'حسابك الحالي لا ينتمي إلى أي مملكة بعد.\n\nوفقاً لمعايير الأمان (REQ-50)، لا يمكن منحك وصولاً عشوائياً أو افتراضياً دون عضوية صريحة معتمدة من منسق أو صاحب المملكة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('حسناً'),
            ),
          ],
        ),
      ),
    );
  }

  void _showKingdomSelectionDialog(
    BuildContext context,
    ActiveKingdomService activeService,
    List<KingdomMembership> memberships,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        final currentNumber = activeService.currentMembership?.kingdomNumber;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.castle, color: AppColors.primaryBronze),
                SizedBox(width: 8),
                Text('اختر المملكة النشطة'),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: memberships.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final m = memberships[index];
                  final isSelected = m.kingdomNumber == currentNumber;

                  return ListTile(
                    key: Key('kingdom_option_${m.kingdomNumber}'),
                    leading: CircleAvatar(
                      backgroundColor: isSelected
                          ? AppColors.primaryBronze
                          : AppColors.primaryBronze.withValues(alpha: 0.15),
                      child: Text(
                        '#${m.kingdomNumber}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isSelected
                              ? Colors.white
                              : AppColors.primaryBronze,
                        ),
                      ),
                    ),
                    title: Text(
                      m.kingdomName.isNotEmpty
                          ? m.kingdomName
                          : 'مملكة #${m.kingdomNumber}',
                      style: TextStyle(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      'الدور: ${m.roleInKingdom.titleArabic}',
                      style: TextStyle(
                        fontSize: 12,
                        color: _getRoleBadgeColor(m.roleInKingdom),
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppColors.statusSuccess,
                          )
                        : null,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      try {
                        await activeService.switchActiveKingdom(
                          m.kingdomNumber,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم التبديل إلى المملكة #${m.kingdomNumber} بنجاح بدور (${m.roleInKingdom.titleArabic}).',
                              ),
                              backgroundColor: AppColors.statusSuccess,
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('فشل تبديل المملكة: $e'),
                              backgroundColor: AppColors.statusDanger,
                            ),
                          );
                        }
                      }
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إغلاق'),
              ),
            ],
          ),
        );
      },
    );
  }
}
