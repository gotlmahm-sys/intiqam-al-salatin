import 'package:flutter/material.dart';

import '../../core/widgets/unified_arabic_number.dart';
import '../../theme.dart';
import '../calculator_discount_helper.dart';

/// نافذة توزيع المخزون المشترك على عدة معدلات (تدريب أو علاج) عبر MultiRatePoolEngine
/// تضمن عدم استخدام نفس الموارد والتسريعات مرتين، وتمنع تجاوز 100% عند التوزيع النسبي.
class MultiRatePoolSheet extends StatefulWidget {
  final String title;
  final List<MultiRateAllocationInput> defaultRates;
  final Map<String, double> initialResources;
  final double initialSpeedupSeconds;

  const MultiRatePoolSheet({
    super.key,
    required this.title,
    required this.defaultRates,
    required this.initialResources,
    required this.initialSpeedupSeconds,
  });

  @override
  State<MultiRatePoolSheet> createState() => _MultiRatePoolSheetState();
}

class _MultiRatePoolSheetState extends State<MultiRatePoolSheet> {
  bool _byPercentage = true;
  late final Map<String, TextEditingController> _pctCtrls;
  late final Map<String, TextEditingController> _countCtrls;

  @override
  void initState() {
    super.initState();
    _pctCtrls = {
      for (int i = 0; i < widget.defaultRates.length; i++)
        widget.defaultRates[i].rateId: TextEditingController(
          text: i == 0 ? '60' : (i == 1 ? '40' : ''),
        ),
    };
    _countCtrls = {
      for (final r in widget.defaultRates)
        r.rateId: TextEditingController(text: ''),
    };
  }

  @override
  void dispose() {
    for (final c in _pctCtrls.values) {
      c.dispose();
    }
    for (final c in _countCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  MultiRateBatchResult _compute() {
    if (_byPercentage) {
      final inputs = widget.defaultRates.map((r) {
        final pct =
            double.tryParse(_pctCtrls[r.rateId]?.text.trim() ?? '') ?? 0.0;
        return MultiRateAllocationInput(
          rateId: r.rateId,
          label: r.label,
          budgetPercentage: pct,
          secondsPerTroop: r.secondsPerTroop,
          powerPerTroop: r.powerPerTroop,
          resourceCostPerTroop: r.resourceCostPerTroop,
        );
      }).toList();
      return MultiRatePoolEngine.allocateBudgetByPercentages(
        items: inputs,
        availableResources: widget.initialResources,
        availableSpeedupSeconds: widget.initialSpeedupSeconds,
      );
    } else {
      final inputs = widget.defaultRates.map((r) {
        final cnt =
            int.tryParse(_countCtrls[r.rateId]?.text.trim() ?? '') ?? 0;
        return MultiRateAllocationInput(
          rateId: r.rateId,
          label: r.label,
          explicitTroopCount: cnt,
          secondsPerTroop: r.secondsPerTroop,
          powerPerTroop: r.powerPerTroop,
          resourceCostPerTroop: r.resourceCostPerTroop,
        );
      }).toList();
      return MultiRatePoolEngine.calculateByExplicitCounts(
        items: inputs,
        availableResources: widget.initialResources,
        availableSpeedupSeconds: widget.initialSpeedupSeconds,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _compute();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final numColor = isDark ? Colors.white : AppColors.lightNumericText;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        minChildSize: 0.45,
        expand: false,
        builder: (ctx, scrollCtrl) {
          return Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.pie_chart_outline,
                      color: AppColors.lightPrimary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: Text('توزيع بالنسب (≤ 100%)'),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text('أعداد محددة'),
                    ),
                  ],
                  selected: {_byPercentage},
                  onSelectionChanged: (s) {
                    setState(() => _byPercentage = s.first);
                  },
                ),
                const SizedBox(height: 12),
                ...widget.defaultRates.map((rate) {
                  final ctrl = _byPercentage
                      ? _pctCtrls[rate.rateId]!
                      : _countCtrls[rate.rateId]!;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            rate.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 36,
                            child: TextField(
                              controller: ctrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                suffixText: _byPercentage ? '%' : 'جندي',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 10),
                if (!result.isValid && result.errorMessage != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.statusDanger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      result.errorMessage!,
                      style: const TextStyle(
                        color: AppColors.statusDanger,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark
                            ? AppColors.darkBorder
                            : AppColors.lightBorder,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'إجمالي الجنود',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            UnifiedQuantityDisplay(
                              value: result.totalTroops.toDouble(),
                              numberFontSize: 15,
                              numberFontWeight: FontWeight.w800,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ...result.rows.map(
                          (row) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  row.label,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                Text(
                                  '${ArabicNumberFormatter.formatParts(row.troopCount.toDouble()).numberText} ${ArabicNumberFormatter.formatParts(row.troopCount.toDouble()).unitLabel} • ${(row.totalSeconds / 3600).toStringAsFixed(1)} س',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: numColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 14),
                        Text(
                          'التسريع المتبقي: ${(result.remainingSpeedupSeconds / 3600).toStringAsFixed(1)} ساعة',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: numColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
