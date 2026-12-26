import 'package:flutter/material.dart';

import '../../theme.dart';
import '../services/unified_feature_service.dart';

/// بطاقة لاعب موحدة داخل مساحة المنسق أو تقارير الميزة.
/// لا تعرض القيمة إذا كانت محجوبة، وتفصل بوضوح بين الحالات الخمس للوصول.
class PlayerFeatureCard extends StatelessWidget {
  final CoordinatorPlayerFeatureStatus status;
  final String featureDisplayName;
  final String? valueLabel;
  final int? rank;
  final VoidCallback? onTap;

  const PlayerFeatureCard({
    super.key,
    required this.status,
    required this.featureDisplayName,
    this.valueLabel,
    this.rank,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (badgeText, badgeColor) = switch (status.state) {
      CoordinatorAccessState.allowed => ('متاحة', AppColors.statusSuccess),
      CoordinatorAccessState.notEntered => ('غير مدخل', AppColors.statusWarning),
      CoordinatorAccessState.notAllowed => ('غير مسموح', Colors.blueGrey),
      CoordinatorAccessState.explicitDeny => ('محجوب بمنع صريح', AppColors.statusDanger),
      CoordinatorAccessState.expired => ('انتهت الصلاحية', Colors.deepOrange),
    };

    final allowedSummary = status.canonicalValue != null
        ? '${status.canonicalValue} ${status.canonicalUnit ?? ''}'.trim()
        : 'متاحة';
    final displayValue = status.state == CoordinatorAccessState.allowed
        ? (valueLabel ?? allowedSummary)
        : badgeText;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap ?? () => _showDetails(context, badgeText, badgeColor, displayValue),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: badgeColor.withValues(alpha: 0.14),
                child: Text(
                  rank != null ? '#$rank' : status.playerName.characters.first,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: badgeColor,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.playerName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$featureDisplayName • $displayValue',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF94A3B8) : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetails(
    BuildContext context,
    String badgeText,
    Color badgeColor,
    String displayValue,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status.playerName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الميزة: $featureDisplayName'),
            const SizedBox(height: 6),
            Text('حالة الوصول: $badgeText', style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            if (rank != null) Text('الترتيب المسموح: #$rank'),
            Text('البيانات المعروضة: $displayValue'),
            if (status.updatedAtUtc != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'آخر تحديث: ${status.updatedAtUtc!.toIso8601String().substring(0, 10)}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
        ],
      ),
    );
  }
}
