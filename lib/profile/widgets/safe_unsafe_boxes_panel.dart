import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_form_fields.dart';
import '../../theme.dart';
import '../models/player_profile_preferences.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_repository.dart';

/// فئة صندوق موارد معتمدة (13 فئة قابلة للتوسع)
class ApprovedBoxTier {
  final int size;
  final String label;
  const ApprovedBoxTier(this.size, this.label);
}

const List<ApprovedBoxTier> kApprovedBoxTiers = [
  ApprovedBoxTier(1000, '1,000'),
  ApprovedBoxTier(10000, '10,000'),
  ApprovedBoxTier(50000, '50,000'),
  ApprovedBoxTier(100000, '100,000'),
  ApprovedBoxTier(150000, '150 ألف'),
  ApprovedBoxTier(500000, '500 ألف'),
  ApprovedBoxTier(1000000, 'مليون'),
  ApprovedBoxTier(1500000, '1.5 مليون'),
  ApprovedBoxTier(5000000, '5 مليون'),
  ApprovedBoxTier(15000000, '15 مليون'),
  ApprovedBoxTier(100000000, '100 مليون'),
  ApprovedBoxTier(150000000, '150 مليون'),
  ApprovedBoxTier(300000000, '300 مليون'),
];

/// لوحة الصناديق الآمنة وغير الآمنة (13 فئة معتمدة)
/// مع التوزيع اليدوي بالكميات على مكافئ القمح (1, 1, 6, 24) وحساب المتبقي لحظياً
class SafeUnsafeBoxesPanel extends StatefulWidget {
  final DetailedResourceBoxes? initialBoxes;
  final Future<void> Function(DetailedResourceBoxes updated)? onSave;

  const SafeUnsafeBoxesPanel({super.key, this.initialBoxes, this.onSave});

  @override
  State<SafeUnsafeBoxesPanel> createState() => _SafeUnsafeBoxesPanelState();
}

class _SafeUnsafeBoxesPanelState extends State<SafeUnsafeBoxesPanel> {
  final _repo = LocalPlayerProfileRepository();

  String _selectedResource = 'wheat';
  bool _isLoading = true;
  String _allocationBucket = 'all'; // 'all' | 'safe' | 'unsafe'

  // الفئات الظاهرة للآمن وغير الآمن
  final Set<int> _visibleSafeTiers = {
    for (final t in kApprovedBoxTiers) t.size,
  };
  final Set<int> _visibleUnsafeTiers = {
    for (final t in kApprovedBoxTiers) t.size,
  };

  // safe/unsafe -> resourceKey -> tierSize -> count
  final Map<String, Map<int, int>> _safeCounts = {
    for (final r in ['wheat', 'wood', 'iron', 'silver']) r: {},
  };
  final Map<String, Map<int, int>> _unsafeCounts = {
    for (final r in ['wheat', 'wood', 'iron', 'silver']) r: {},
  };

  // توزيع يدوي بالكميات الفعلية لكل مورد
  final Map<String, TextEditingController> _qtyCtrls = {
    'wheat': TextEditingController(),
    'wood': TextEditingController(),
    'iron': TextEditingController(),
    'silver': TextEditingController(),
  };
  final Map<String, ArabicQuantityUnit> _qtyUnits = {
    'wheat': ArabicQuantityUnit.million,
    'wood': ArabicQuantityUnit.million,
    'iron': ArabicQuantityUnit.million,
    'silver': ArabicQuantityUnit.million,
  };
  final Set<String> _selectedForEqualRemainder = {
    'wheat',
    'wood',
    'iron',
    'silver',
  };

  static const _resLabels = <String, String>{
    'wheat': 'القمح (×1)',
    'wood': 'الخشب (×1)',
    'iron': 'الحديد (×6)',
    'silver': 'الفضة (×24)',
  };

  static double _wheatFactorFor(String res) =>
      ResourceConversionRates.getFactor(res) > 0
          ? ResourceConversionRates.getFactor(res)
          : 1.0;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    for (final c in _qtyCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final loaded = widget.initialBoxes ?? await _repo.getDetailedBoxes();
    for (final r in ['wheat', 'wood', 'iron', 'silver']) {
      _safeCounts[r] = Map<int, int>.from(loaded.safeBoxes[r] ?? const {});
      _unsafeCounts[r] = Map<int, int>.from(loaded.unsafeBoxes[r] ?? const {});
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  double _bucketWheatEq(Map<String, Map<int, int>> bucket) {
    double sum = 0.0;
    for (final res in ['wheat', 'wood', 'iron', 'silver']) {
      final factor = _wheatFactorFor(res);
      final tiers = bucket[res] ?? const <int, int>{};
      for (final e in tiers.entries) {
        sum += e.key * e.value * factor;
      }
    }
    return sum;
  }

  double get _safeWheatEq => _bucketWheatEq(_safeCounts);
  double get _unsafeWheatEq => _bucketWheatEq(_unsafeCounts);
  double get _totalWheatEq => _safeWheatEq + _unsafeWheatEq;

  double get _activePoolWheatEq {
    switch (_allocationBucket) {
      case 'safe':
        return _safeWheatEq;
      case 'unsafe':
        return _unsafeWheatEq;
      default:
        return _totalWheatEq;
    }
  }

  double _enteredQty(String res) {
    final raw = DecimalInputParser.parse(_qtyCtrls[res]!.text) ?? 0.0;
    return raw * (_qtyUnits[res]?.factor ?? 1);
  }

  double get _usedWheatEq {
    double sum = 0.0;
    for (final res in ['wheat', 'wood', 'iron', 'silver']) {
      sum += _enteredQty(res) * _wheatFactorFor(res);
    }
    return sum;
  }

  double get _remainingWheatEq => _activePoolWheatEq - _usedWheatEq;

  void _distributeRemainderEqually() {
    if (_selectedForEqualRemainder.isEmpty) return;
    final rem = _remainingWheatEq;
    if (rem <= 0) return;
    final shareWheatEq = rem / _selectedForEqualRemainder.length;
    setState(() {
      for (final res in _selectedForEqualRemainder) {
        final factor = _wheatFactorFor(res);
        final currentQty = _enteredQty(res);
        final nextQty = currentQty + (shareWheatEq / factor);
        final unitFactor = _qtyUnits[res]?.factor ?? 1;
        final scaled = nextQty / unitFactor;
        _qtyCtrls[res]!.text = _formatClean(scaled);
      }
    });
  }

  String _formatClean(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-6) {
      return v.round().toString();
    }
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  Future<void> _openTiersSettingsDialog() async {
    final safeDraft = Set<int>.from(_visibleSafeTiers);
    final unsafeDraft = Set<int>.from(_visibleUnsafeTiers);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text(
            'إعدادات فئات الصناديق الظاهرة',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: kApprovedBoxTiers.map((tier) {
                  return Row(
                    children: [
                      Expanded(
                        child: Text(
                          tier.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Checkbox(
                        value: safeDraft.contains(tier.size),
                        onChanged: (v) => setDlg(() {
                          if (v == true) {
                            safeDraft.add(tier.size);
                          } else {
                            safeDraft.remove(tier.size);
                          }
                        }),
                      ),
                      const Text('آمن', style: TextStyle(fontSize: 11)),
                      const SizedBox(width: 6),
                      Checkbox(
                        value: unsafeDraft.contains(tier.size),
                        onChanged: (v) => setDlg(() {
                          if (v == true) {
                            unsafeDraft.add(tier.size);
                          } else {
                            unsafeDraft.remove(tier.size);
                          }
                        }),
                      ),
                      const Text('غير آمن', style: TextStyle(fontSize: 11)),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _visibleSafeTiers
          ..clear()
          ..addAll(safeDraft);
        _visibleUnsafeTiers
          ..clear()
          ..addAll(unsafeDraft);
      });
    }
  }

  DetailedResourceBoxes _buildModel() {
    final pool = _activePoolWheatEq;
    final pcts = <String, double>{};
    if (pool > 0) {
      for (final r in ['wheat', 'wood', 'iron', 'silver']) {
        final wEq = _enteredQty(r) * _wheatFactorFor(r);
        pcts[r] = (wEq / pool) * 100.0;
      }
    } else {
      for (final r in ['wheat', 'wood', 'iron', 'silver']) {
        pcts[r] = 25.0;
      }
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

  Future<void> _save() async {
    if (_remainingWheatEq < -1e-6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يمكن تجاوز الرصيد المتاح للصناديق.'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
      return;
    }
    final model = _buildModel();
    await _repo.saveDetailedBoxes(model);
    await widget.onSave?.call(model);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ الصناديق والتخصيص اليدوي.'),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final safeEq = _safeWheatEq;
    final unsafeEq = _unsafeWheatEq;
    final totalEq = _totalWheatEq;
    final poolEq = _activePoolWheatEq;
    final usedEq = _usedWheatEq;
    final remEq = _remainingWheatEq;
    final isExceeded = remEq < -1e-6;

    final visibleTiers = kApprovedBoxTiers
        .where(
          (t) =>
              _visibleSafeTiers.contains(t.size) ||
              _visibleUnsafeTiers.contains(t.size),
        )
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Card(
        key: const Key('safe_unsafe_boxes_panel'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'صناديق الموارد (آمن / غير آمن)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('boxes_tiers_settings_btn'),
                    onPressed: _openTiersSettingsDialog,
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('إعدادات', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    key: const Key('safe_boxes_total_chip'),
                    label: Text('الآمن: ${formatNumberReadable(safeEq)}'),
                  ),
                  Chip(
                    key: const Key('unsafe_boxes_total_chip'),
                    label: Text('غير الآمن: ${formatNumberReadable(unsafeEq)}'),
                  ),
                  Chip(
                    key: const Key('grand_boxes_total_chip'),
                    label: Text(
                      'الإجمالي (مكافئ القمح): ${formatNumberReadable(totalEq)}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _resLabels.entries.map((e) {
                  return ChoiceChip(
                    key: Key('box_res_tab_${e.key}'),
                    label: Text(e.value),
                    selected: _selectedResource == e.key,
                    onSelected: (_) =>
                        setState(() => _selectedResource = e.key),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              // جدول الفئات: الفئة | آمن | غير آمن جنباً إلى جنب
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      color: AppColors.lightSurfaceSubtle,
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              'الفئة',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'آمن',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'غير آمن',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final tier in visibleTiers) ...[
                      Divider(height: 1, color: border),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(
                                tier.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: _visibleSafeTiers.contains(tier.size)
                                  ? _buildBoxCountField(
                                      key: Key(
                                        'safe_input_${_selectedResource}_${tier.size}',
                                      ),
                                      value:
                                          _safeCounts[_selectedResource]![tier
                                              .size] ??
                                          0,
                                      onChanged: (v) => setState(() {
                                        _safeCounts[_selectedResource]![tier
                                                .size] =
                                            v;
                                      }),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              flex: 3,
                              child: _visibleUnsafeTiers.contains(tier.size)
                                  ? _buildBoxCountField(
                                      key: Key(
                                        'unsafe_input_${_selectedResource}_${tier.size}',
                                      ),
                                      value:
                                          _unsafeCounts[_selectedResource]![tier
                                              .size] ??
                                          0,
                                      onChanged: (v) => setState(() {
                                        _unsafeCounts[_selectedResource]![tier
                                                .size] =
                                            v;
                                      }),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 24),
              const Text(
                'تحويل وتوزيع صناديق الموارد (يدوي بالكميات — مكافئ القمح)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'الرصيد المتاح: ${formatNumberReadable(poolEq)} | المستخدم: ${formatNumberReadable(usedEq)} | المتبقي: ${formatNumberReadable(remEq)}',
                key: const Key('boxes_manual_allocation_summary'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isExceeded
                      ? AppColors.statusDanger
                      : AppColors.lightNumericText,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('الكل'),
                    selected: _allocationBucket == 'all',
                    onSelected: (_) =>
                        setState(() => _allocationBucket = 'all'),
                  ),
                  ChoiceChip(
                    label: const Text('الآمن فقط'),
                    selected: _allocationBucket == 'safe',
                    onSelected: (_) =>
                        setState(() => _allocationBucket = 'safe'),
                  ),
                  ChoiceChip(
                    label: const Text('غير الآمن فقط'),
                    selected: _allocationBucket == 'unsafe',
                    onSelected: (_) =>
                        setState(() => _allocationBucket = 'unsafe'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final res in ['wheat', 'wood', 'iron', 'silver']) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _selectedForEqualRemainder.contains(res),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _selectedForEqualRemainder.add(res);
                          } else {
                            _selectedForEqualRemainder.remove(res);
                          }
                        }),
                      ),
                      Expanded(
                        child: TextFormField(
                          key: Key('box_qty_$res'),
                          controller: _qtyCtrls[res],
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [SingleDecimalTextInputFormatter()],
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: _resLabels[res],
                            isDense: true,
                            suffixIcon: PopupMenuButton<ArabicQuantityUnit>(
                              initialValue: _qtyUnits[res],
                              onSelected: (u) =>
                                  setState(() => _qtyUnits[res] = u),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: ArabicQuantityUnit.one,
                                  child: Text('×1'),
                                ),
                                PopupMenuItem(
                                  value: ArabicQuantityUnit.thousand,
                                  child: Text('ألف'),
                                ),
                                PopupMenuItem(
                                  value: ArabicQuantityUnit.million,
                                  child: Text('مليون'),
                                ),
                              ],
                              child: Container(
                                margin: const EdgeInsets.all(4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AppColors.lightBorder,
                                  ),
                                ),
                                child: Text(
                                  _qtyUnits[res]?.label ?? 'مليون',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.lightNumericText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('boxes_distribute_remainder_btn'),
                      onPressed: remEq > 0 ? _distributeRemainderEqually : null,
                      child: const Text(
                        'توزيع المتبقي بالتساوي على المختارة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              UnifiedSaveConfirmButton(
                key: const Key('save_safe_unsafe_boxes_btn'),
                label: 'حفظ الصناديق والتوزيع',
                fullWidth: true,
                onPressed: !isExceeded ? _save : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  final Map<String, int> _boxFieldMult = {};

  Widget _buildBoxCountField({
    required Key key,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    final kStr = key.toString();
    final mult = _boxFieldMult[kStr] ?? 1;
    final multLabel = mult == 1
        ? '×1'
        : mult == 1000
        ? 'ألف'
        : 'مليون';
    final displayStr = value > 0
        ? (mult == 1
            ? '$value'
            : (value / mult).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), ''))
        : '';

    return TextFormField(
      key: key,
      initialValue: displayStr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      inputFormatters: [SingleDecimalTextInputFormatter()],
      style: AppTheme.numericStyle(context, fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        suffixIcon: PopupMenuButton<int>(
          tooltip: 'المضاعف',
          initialValue: mult,
          onSelected: (m) => setState(() => _boxFieldMult[kStr] = m),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 1, child: Text('×1')),
            PopupMenuItem(value: 1000, child: Text('ألف')),
            PopupMenuItem(value: 1000000, child: Text('مليون')),
          ],
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.lightBorder),
            ),
            child: Text(
              multLabel,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.lightNumericText,
              ),
            ),
          ),
        ),
        suffixIconConstraints: const BoxConstraints(minHeight: 28),
      ),
      onChanged: (v) {
        final parsed = DecimalInputParser.parse(v.trim()) ?? 0.0;
        final actual = (parsed * mult).round();
        onChanged(actual < 0 ? 0 : actual);
      },
    );
  }
}
