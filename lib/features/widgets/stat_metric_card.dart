import 'package:flutter/material.dart';

import '../../theme.dart';

/// بطاقة إحصائية قابلة للضغط تعرض:
/// - مصدر البيانات
/// - طريقة الحساب
/// - الفترة الزمنية
/// - أعداد المصرح بهم وغير المدخلين والمحجوبين دون تصفير أي خانة
class StatMetricCard extends StatelessWidget {
  final String title;
  final String primaryValue;
  final String subtitle;
  final String dataSource;
  final String calculationMethod;
  final String periodLabel;
  final int authorizedCount;
  final int notEnteredCount;
  final int deniedOrHiddenCount;
  final List<String> authorizedPlayers;
  final Color? accentColor;
  final IconData icon;

  const StatMetricCard({
    super.key,
    required this.title,
    required this.primaryValue,
    required this.subtitle,
    required this.dataSource,
    required this.calculationMethod,
    required this.periodLabel,
    this.authorizedCount = 0,
    this.notEnteredCount = 0,
    this.deniedOrHiddenCount = 0,
    this.authorizedPlayers = const [],
    this.accentColor,
    this.icon = Icons.analytics_outlined,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = accentColor ?? AppColors.primaryBronze;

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
        onTap: () => _openDetailDialog(context, color),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      primaryValue,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF94A3B8) : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.info_outline, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  void _openDetailDialog(BuildContext context, Color color) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(title)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailRow(label: 'القيمة المعروضة', value: primaryValue),
              _DetailRow(label: 'مصدر البيانات', value: dataSource),
              _DetailRow(label: 'طريقة الحساب', value: calculationMethod),
              _DetailRow(label: 'الفترة الزمنية', value: periodLabel),
              const Divider(height: 16),
              _DetailRow(label: 'بيانات مصرح بها', value: '$authorizedCount'),
              _DetailRow(label: 'غير مدخل', value: '$notEnteredCount'),
              _DetailRow(label: 'غير مسموح / محجوب / منتهي', value: '$deniedOrHiddenCount'),
              if (authorizedPlayers.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'اللاعبون المصرح بهم:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: authorizedPlayers
                      .map((p) => Chip(label: Text(p, style: const TextStyle(fontSize: 11))))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodySmall,
          children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}
