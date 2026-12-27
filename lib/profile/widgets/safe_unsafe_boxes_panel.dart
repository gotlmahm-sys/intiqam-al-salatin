import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';
import '../models/player_profile_preferences.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_repository.dart';
import '../services/resource_box_engine.dart';

/// لوحة الصناديق الآمنة وغير الآمنة (4 مضاعفات: 150K, 500K, 1.5M, 5M)
/// مع مكافئ الموارد (1, 1, 6, 24) ونسب التوزيع الإجمالية 100% بالضبط.
/// على < 600px: SegmentedButton (آمن | غير آمن | مقارنة)
/// على >= 600px: عرض متجاور 50/50 للآمن وغير الآمن.
class SafeUnsafeBoxesPanel extends StatefulWidget {
  final DetailedResourceBoxes? initialBoxes;
  final Future<void> Function(DetailedResourceBoxes updated)? onSave;

  const SafeUnsafeBoxesPanel({
    super.key,
    this.initialBoxes,
    this.onSave,
  });

  @override
  State<SafeUnsafeBoxesPanel> createState() => _SafeUnsafeBoxesPanelState();
}

class _SafeUnsafeBoxesPanelState extends State<SafeUnsafeBoxesPanel> {
  final _repo = LocalPlayerProfileRepository();

  // 'safe' | 'unsafe' | 'compare'
  String _mobileTab = 'safe';
  String _selectedResource = 'wheat';
  bool _isLoading = true;

  // safe/unsafe -> resourceKey -> tierSize -> count
  final Map<String, Map<int, int>> _safeCounts = {
    for (final r in ['wheat', 'wood', 'iron', 'silver']) r: {},
  };
  final Map<String, Map<int, int>> _unsafeCounts = {
    for (final r in ['wheat', 'wood', 'iron', 'silver']) r: {},
  };

  final Map<String, TextEditingController> _pctCtrls = {
    'wheat': TextEditingController(),
    'wood': TextEditingController(),
    'iron': TextEditingController(),
    'silver': TextEditingController(),
  };

  static const _resLabels = <String, String>{
    'wheat': 'القمح (×1)',
    'wood': 'الخشب (×1)',
    'iron': 'الحديد (×6)',
    'silver': 'الفضة (×24)',
  };

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    for (final c in _pctCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final loaded = widget.initialBoxes ?? await _repo.getDetailedBoxes();
    for (final r in ['wheat', 'wood', 'iron', 'silver']) {
      _safeCounts[r] = Map<int, int>.from(loaded.safeBoxes[r] ?? const {});
      _unsafeCounts[r] = Map<int, int>.from(loaded.unsafeBoxes[r] ?? const {});
      final pct = loaded.allocationPercentages[r];
      _pctCtrls[r]!.text = pct == null
          ? ''
          : (pct == pct.roundToDouble()
                ? pct.round().toString()
                : pct.toStringAsFixed(1));
    }
    if (mounted) setState(() => _isLoading = false);
  }

  DetailedResourceBoxes _buildModel() {
    final pcts = <String, double>{};
    for (final r in ['wheat', 'wood', 'iron', 'silver']) {
      pcts[r] = DecimalInputParser.parse(_pctCtrls[r]!.text) ?? 0.0;
    }
    return DetailedResourceBoxes(
      safeBoxes: {
        for (final e in _safeCounts.entries) e.key: Map<int, int>.from(e.value),
      },
      unsafeBoxes: {
        for (final e in _unsafeCounts.entries)
          e.key: Map<int, int>.from(e.value),
      },
      allocationPercentages: pcts,
    );
  }

  void _setEqual25() {
    for (final r in ['wheat', 'wood', 'iron', 'silver']) {
      _pctCtrls[r]!.text = '25';
    }
    setState(() {});
  }

  void _distributeRemainder() {
    final model = _buildModel();
    final diff = 100.0 - model.allocationSum;
    final currWheat = DecimalInputParser.parse(_pctCtrls['wheat']!.text) ?? 0.0;
    final nextWheat = (currWheat + diff).clamp(0.0, 100.0);
    _pctCtrls['wheat']!.text = nextWheat == nextWheat.roundToDouble()
        ? nextWheat.round().toString()
        : nextWheat.toStringAsFixed(2);
    setState(() {});
  }

  Future<void> _save() async {
    final model = _buildModel();
    if (!model.isAllocationValid) return;
    await _repo.saveDetailedBoxes(model);
    await widget.onSave?.call(model);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ الصناديق الآمنة وغير الآمنة ونسب التوزيع.'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final model = _buildModel();
    final pctSum = model.allocationSum;
    final pctValid = model.isAllocationValid;
    final pctDiff = 100.0 - pctSum;

    return Card(
      key: const Key('safe_unsafe_boxes_panel'),
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'صناديق الموارد الآمنة وغير الآمنة (منفصلة عن المباشر والحقيبة)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            // ملخص دائم للإجماليات
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(
                  key: const Key('safe_boxes_total_chip'),
                  label: Text(
                    'الآمن: ${formatNumberReadable(model.safeWheatEquivalent)}',
                  ),
                ),
                Chip(
                  key: const Key('unsafe_boxes_total_chip'),
                  label: Text(
                    'غير الآمن: ${formatNumberReadable(model.unsafeWheatEquivalent)}',
                  ),
                ),
                Chip(
                  key: const Key('grand_boxes_total_chip'),
                  label: Text(
                    'الإجمالي (مكافئ القمح): ${formatNumberReadable(model.totalWheatEquivalent)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // اختيار المورد لإدخال الصناديق
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _resLabels.entries.map((e) {
                return ChoiceChip(
                  key: Key('box_res_tab_${e.key}'),
                  label: Text(e.value),
                  selected: _selectedResource == e.key,
                  onSelected: (_) => setState(() => _selectedResource = e.key),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 600) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<String>(
                        key: const Key('boxes_mobile_segment'),
                        segments: const [
                          ButtonSegment(value: 'safe', label: Text('آمن')),
                          ButtonSegment(
                            value: 'unsafe',
                            label: Text('غير آمن'),
                          ),
                          ButtonSegment(
                            value: 'compare',
                            label: Text('مقارنة'),
                          ),
                        ],
                        selected: {_mobileTab},
                        onSelectionChanged: (v) =>
                            setState(() => _mobileTab = v.first),
                      ),
                      const SizedBox(height: 10),
                      if (_mobileTab == 'safe')
                        _buildBucketColumn(
                          title: 'الصناديق الآمنة',
                          targetMap: _safeCounts,
                          prefix: 'safe',
                        )
                      else if (_mobileTab == 'unsafe')
                        _buildBucketColumn(
                          title: 'الصناديق غير الآمنة',
                          targetMap: _unsafeCounts,
                          prefix: 'unsafe',
                        )
                      else
                        _buildCompareCard(model),
                    ],
                  );
                }

                // >= 600px: تقسيم 50/50 متجاور
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildBucketColumn(
                        title: 'الصناديق الآمنة',
                        targetMap: _safeCounts,
                        prefix: 'safe',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildBucketColumn(
                        title: 'الصناديق غير الآمنة',
                        targetMap: _unsafeCounts,
                        prefix: 'unsafe',
                      ),
                    ),
                  ],
                );
              },
            ),
            const Divider(height: 22),
            // توزيع النسب المئوية (100% بالضبط)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'توزيع الإجمالي على الموارد (يجب أن يساوي 100%)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                TextButton(
                  key: const Key('boxes_equal_25_btn'),
                  onPressed: _setEqual25,
                  child: const Text('توزيع متساوٍ 25%'),
                ),
                if (!pctValid)
                  TextButton(
                    key: const Key('boxes_fix_remainder_btn'),
                    onPressed: _distributeRemainder,
                    child: const Text('توزيع الباقي'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ['wheat', 'wood', 'iron', 'silver'].map((res) {
                final allocated = model.allocatedAmountFor(res);
                return SizedBox(
                  width: 155,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        key: Key('box_pct_$res'),
                        controller: _pctCtrls[res],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: '${_resLabels[res]} %',
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'الناتج: ${formatNumberReadable(allocated)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBronze,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Text(
              pctValid
                  ? 'مجموع النسب: 100% ✓ جاهز للحفظ'
                  : 'مجموع النسب: ${pctSum.toStringAsFixed(1)}% (${pctDiff > 0 ? 'نقص ${pctDiff.toStringAsFixed(1)}%' : 'زيادة ${(-pctDiff).toStringAsFixed(1)}%'})',
              key: const Key('boxes_pct_status_text'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: pctValid
                    ? AppColors.statusSuccess
                    : AppColors.statusDanger,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('save_safe_unsafe_boxes_btn'),
              onPressed: pctValid ? _save : null,
              icon: const Icon(Icons.check),
              label: const Text('حفظ الصناديق والتوزيع'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBucketColumn({
    required String title,
    required Map<String, Map<int, int>> targetMap,
    required String prefix,
  }) {
    final resMap = targetMap[_selectedResource]!;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...kFourCoreBoxTiers.map((tier) {
            final count = resMap[tier.size] ?? 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tier.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton(
                    key: Key('${prefix}_dec_${_selectedResource}_${tier.size}'),
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    onPressed: count > 0
                        ? () => setState(() => resMap[tier.size] = count - 1)
                        : null,
                  ),
                  SizedBox(
                    width: 64,
                    child: TextFormField(
                      key: Key(
                        '${prefix}_input_${_selectedResource}_${tier.size}',
                      ),
                      initialValue: count > 0 ? '$count' : '',
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                      ),
                      onChanged: (v) {
                        final parsed =
                            DecimalInputParser.parse(v)?.round() ?? 0;
                        setState(() {
                          resMap[tier.size] = parsed < 0 ? 0 : parsed;
                        });
                      },
                    ),
                  ),
                  IconButton(
                    key: Key('${prefix}_inc_${_selectedResource}_${tier.size}'),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    onPressed: () =>
                        setState(() => resMap[tier.size] = count + 1),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCompareCard(DetailedResourceBoxes model) {
    final pool = ResourceBoxEngine.buildPoolFromDetailedBoxes(model);
    final totalPoolBoxes = pool.fold<int>(
      0,
      (sum, item) => sum + item.availableCount,
    );
    final allocResult = totalPoolBoxes > 0
        ? ResourceBoxEngine.allocateHomogeneousByPercentage(
            totalBoxes: totalPoolBoxes,
            category: const BoxCategorySpec(
              id: 'summary_pool',
              labelArabic: 'إجمالي الصناديق',
              isSafe: true,
              options: [
                BoxConversionOption(resourceKey: 'wheat', amountPerBox: 1),
                BoxConversionOption(resourceKey: 'wood', amountPerBox: 1),
                BoxConversionOption(resourceKey: 'iron', amountPerBox: 1 / 6),
                BoxConversionOption(resourceKey: 'silver', amountPerBox: 1 / 24),
              ],
            ),
            percentages: model.allocationPercentages,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...['wheat', 'wood', 'iron', 'silver'].map((res) {
          return ListTile(
            dense: true,
            title: Text(_resLabels[res]!),
            subtitle: Text(
              'آمن: ${formatNumberReadable(model.safeTotalFor(res))} • غير آمن: ${formatNumberReadable(model.unsafeTotalFor(res))}',
            ),
            trailing: Text(
              formatNumberReadable(model.totalValueFor(res)),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          );
        }),
        if (allocResult != null && allocResult.isValid)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.lightPrimarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'توزيع الصناديق الصحيح (Largest Remainder): ${allocResult.allocatedBoxesByResource.entries.map((e) => "${_resLabels[e.key] ?? e.key}: ${e.value} صندوق").join(" • ")}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}
