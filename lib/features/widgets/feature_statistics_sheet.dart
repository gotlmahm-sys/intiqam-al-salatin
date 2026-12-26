import 'package:flutter/material.dart';

import '../../profile/models/player_profile_preferences.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';
import 'feature_shell_scaffold.dart';

/// لوحة إحصائيات الميزة نفسها (تُفتح من أيقونة الإحصائيات داخل صفحة الميزة)
class FeatureStatisticsSheet extends StatefulWidget {
  final UnifiedFeatureSpec spec;
  final String viewerUserId;
  final AppRole viewerRole;
  final int kingdomNumber;
  final String ownerUserId;
  final String ownerName;

  const FeatureStatisticsSheet({
    super.key,
    required this.spec,
    required this.viewerUserId,
    required this.viewerRole,
    required this.kingdomNumber,
    required this.ownerUserId,
    required this.ownerName,
  });

  @override
  State<FeatureStatisticsSheet> createState() => _FeatureStatisticsSheetState();
}

class _FeatureStatisticsSheetState extends State<FeatureStatisticsSheet> {
  final _service = UnifiedFeatureService.instance;
  FeatureStatsPeriod _period = FeatureStatsPeriod.lastMonth;
  DateTime? _customFrom;
  DateTime? _customTo;

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (range != null && mounted) {
      setState(() {
        _period = FeatureStatsPeriod.custom;
        _customFrom = range.start.toUtc();
        _customTo = range.end.add(const Duration(days: 1)).toUtc();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _service.computeFeatureStatistics(
      viewerUserId: widget.viewerUserId,
      viewerRole: widget.viewerRole,
      viewerKingdomNumber: widget.kingdomNumber,
      ownerUserId: widget.ownerUserId,
      ownerKingdomNumber: widget.kingdomNumber,
      featureKey: widget.spec.featureKey,
      period: _period,
      customFromUtc: _customFrom,
      customToUtc: _customTo,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('إحصائيات ${widget.spec.displayName}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // اختيار الفترة الزمنية
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _periodChip('آخر أسبوع', FeatureStatsPeriod.lastWeek),
                _periodChip('آخر شهر', FeatureStatsPeriod.lastMonth),
                _periodChip('آخر 3 أشهر', FeatureStatsPeriod.last3Months),
                _periodChip('آخر 6 أشهر', FeatureStatsPeriod.last6Months),
                _periodChip('منذ البداية', FeatureStatsPeriod.sinceFirst),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ActionChip(
                    key: const Key('stats_custom_period_btn'),
                    label: const Text('فترة مخصصة'),
                    onPressed: _pickCustomRange,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // أولاً: التغير منذ آخر إدخال
          Card(
            key: const Key('stats_since_last_entry_card'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'التغير منذ آخر إدخال',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'القيمة الحالية: ${stats.currentValue == null ? 'غير مدخلة' : formatNumberReadable(stats.currentValue!)}',
                  ),
                  Text(
                    'آخر إدخال سابق: ${stats.previousValue == null ? 'غير متوفر' : formatNumberReadable(stats.previousValue!)}',
                  ),
                  if (stats.lastDelta != null)
                    Text(
                      'الفرق الصافي: ${stats.lastDelta! >= 0 ? '+' : ''}${formatNumberReadable(stats.lastDelta!)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: stats.lastDelta! >= 0
                            ? AppColors.statusSuccess
                            : AppColors.statusDanger,
                      ),
                    ),
                  const SizedBox(height: 4),
                  const Text(
                    'ملاحظة: يمثل هذا الرقم الفرق الصافي بين إدخالين وليس بالضرورة إجمالي ما تم جمعه أو استهلاكه.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // ثانياً: تحليل الزيادة والنقص والاستهلاك خلال الفترة
          Card(
            key: const Key('stats_period_analysis_card'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: stats.insufficientData
                  ? const Text(
                      'لا توجد بيانات كافية لهذه الفترة لبناء تحليل دقيق.',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تحليل الفترة الزمنية',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'بداية الفترة: ${formatNumberReadable(stats.periodStartValue ?? 0)} • نهاية الفترة: ${formatNumberReadable(stats.periodEndValue ?? 0)}',
                        ),
                        Text(
                          'الزيادة المؤكدة: +${formatNumberReadable(stats.confirmedIncrease)}',
                          style: const TextStyle(color: AppColors.statusSuccess),
                        ),
                        Text(
                          'النقص المؤكد: -${formatNumberReadable(stats.confirmedDecrease)}',
                          style: const TextStyle(color: AppColors.statusDanger),
                        ),
                        Text(
                          stats.documentedConsumption == null
                              ? 'الاستهلاك الموثق: غير قابل للحساب من أحداث موثقة'
                              : 'الاستهلاك الموثق: ${formatNumberReadable(stats.documentedConsumption!)}',
                        ),
                        Text(
                          'الفرق الصافي للفترة: ${(stats.netChange ?? 0) >= 0 ? '+' : ''}${formatNumberReadable(stats.netChange ?? 0)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),

          // ثالثاً: الرسم البياني لتطور البيانات
          if (!stats.insufficientData && stats.periodRecords.length >= 2)
            Card(
              key: const Key('stats_line_chart_card'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'الرسم البياني للتطور',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 140,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _FeatureLineChartPainter(
                          values: stats.periodRecords
                              .map((r) => r.newValue)
                              .toList(),
                          lineColor: AppColors.primaryBronze,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),

          // رابعاً: سجل الإدخالات
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'سجل الإدخالات (${stats.periodRecords.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FeatureHistoryView(
                    records: stats.periodRecords.reversed.toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodChip(String label, FeatureStatsPeriod p) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
        key: Key('stats_period_${p.name}'),
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: _period == p,
        onSelected: (_) => setState(() => _period = p),
      ),
    );
  }
}

class _FeatureLineChartPainter extends CustomPainter {
  final List<double> values;
  final Color lineColor;

  const _FeatureLineChartPainter({
    required this.values,
    required this.lineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final span = (maxV - minV) == 0 ? 1.0 : (maxV - minV);

    final gridPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * (i / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()..color = lineColor;
    final path = Path();

    for (var i = 0; i < values.length; i++) {
      final x = size.width * (i / (values.length - 1));
      final normY = (values[i] - minV) / span;
      final y = size.height - (normY * (size.height - 16)) - 8;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 3.5, dotPaint);
    }
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _FeatureLineChartPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.lineColor != lineColor;
}
