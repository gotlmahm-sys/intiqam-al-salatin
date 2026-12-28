import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';
import '../models/player_profile_preferences.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_preferences_service.dart';
import 'safe_unsafe_boxes_panel.dart';

/// إدارة صناديق الموارد المخصصة داخل قسم الموارد
/// تحتوي على الإجراءات الأربعة: تصفير، حفظ المضاعف، السجل، الإعدادات المحفوظة
class PlayerResourceChestsView extends StatefulWidget {
  const PlayerResourceChestsView({super.key});

  @override
  State<PlayerResourceChestsView> createState() =>
      _PlayerResourceChestsViewState();
}

class _PlayerResourceChestsViewState extends State<PlayerResourceChestsView> {
  final _prefs = PlayerProfilePreferencesService.instance;

  List<CustomChestDefinition> _chests = [];
  List<ChestMultiplierPreset> _presets = [];
  List<ChestHistoryEntry> _history = [];
  final Map<String, TextEditingController> _countControllers = {};
  final Map<String, FocusNode> _focusNodes = {};
  final _distWheatCtrl = TextEditingController(text: '25');
  final _distWoodCtrl = TextEditingController(text: '25');
  final _distIronCtrl = TextEditingController(text: '25');
  final _distSilverCtrl = TextEditingController(text: '25');
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _distWheatCtrl.dispose();
    _distWoodCtrl.dispose();
    _distIronCtrl.dispose();
    _distSilverCtrl.dispose();
    for (final c in _countControllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    final chests = await _prefs.getCustomChests();
    final counts = await _prefs.getCustomChestCounts();
    final presets = await _prefs.getChestPresets();
    final history = await _prefs.getChestHistory();
    if (!mounted) return;

    for (final chest in chests) {
      _ensureControllers(chest.id, initialCount: counts[chest.id]);
    }

    setState(() {
      _chests = chests;
      _presets = presets;
      _history = history;
      _isLoading = false;
    });
  }

  void _ensureControllers(String chestId, {double? initialCount}) {
    _countControllers.putIfAbsent(
      chestId,
      () => TextEditingController(
        text: (initialCount != null && initialCount > 0)
            ? formatNumberReadable(initialCount).replaceAll(',', '')
            : '',
      ),
    );
    _focusNodes.putIfAbsent(chestId, () => FocusNode());
  }

  Future<void> _confirmResetCounts() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تصفير أعداد الصناديق'),
        content: const Text(
          'سيتم تصفير أعداد الصناديق الحالية فقط، دون حذف السجلات التاريخية أو الإعدادات المحفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تصفير'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    for (final ctrl in _countControllers.values) {
      ctrl.clear();
    }
    await _prefs.saveCustomChestCounts({});
    if (mounted) setState(() {});
  }

  Future<void> _showAddChestDialog({CustomChestDefinition? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final multCtrl = TextEditingController(
      text: existing != null ? existing.multiplier.toString() : '',
    );
    String baseFormula = existing?.baseFormula ?? 'wheat';
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة صندوق مخصص' : 'تعديل صندوق مخصص'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('new_chest_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الصندوق',
                    hintText: 'مثال: صندوق موارد 15K',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('new_chest_multiplier_field'),
                  controller: multCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [SingleDecimalTextInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'مضاعف الصندوق',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('new_chest_formula_dropdown'),
                  initialValue: baseFormula,
                  decoration: const InputDecoration(
                    labelText: 'أساس المعادلة',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'wheat',
                      child: Text('ما يعادل القمح'),
                    ),
                    DropdownMenuItem(
                      value: 'wood',
                      child: Text('ما يعادل خشب'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => baseFormula = v);
                  },
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: const TextStyle(
                      color: AppColors.statusDanger,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('confirm_add_chest_btn'),
              onPressed: () async {
                final mult = DecimalInputParser.parse(multCtrl.text);
                if (mult == null || mult <= 0) {
                  setDialogState(() {
                    errorMsg = 'يرجى إدخال مضاعف رقمي صحيح أكبر من صفر.';
                  });
                  return;
                }
                final chest = CustomChestDefinition(
                  id: existing?.id ?? 'chest_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim().isEmpty
                      ? 'صندوق ${formatNumberReadable(mult)}'
                      : nameCtrl.text.trim(),
                  multiplier: mult,
                  baseFormula: baseFormula,
                );
                _ensureControllers(chest.id);
                final updated = existing == null
                    ? [..._chests, chest]
                    : _chests.map((c) => c.id == chest.id ? chest : c).toList();
                await _prefs.saveCustomChests(updated);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) setState(() => _chests = updated);
              },
              child: const Text('حفظ وإضافة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSaveMultiplierPresetDialog() async {
    if (_chests.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف صندوقاً أولاً لحفظ إعداد المضاعفات.')),
      );
      return;
    }

    final presetNameCtrl = TextEditingController();
    final tempMultCtrls = <String, TextEditingController>{
      for (final c in _chests)
        c.id: TextEditingController(
          text: formatNumberReadable(c.multiplier).replaceAll(',', ''),
        ),
    };
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('حفظ مضاعف الصناديق'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: presetNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الإعداد',
                    hintText: 'مثال: إعداد الصناديق الأساسي',
                  ),
                ),
                const SizedBox(height: 12),
                ..._chests.map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: tempMultCtrls[c.id],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [SingleDecimalTextInputFormatter()],
                      decoration: InputDecoration(
                        labelText: c.name,
                      ),
                    ),
                  ),
                ),
                if (errorMsg != null)
                  Text(
                    errorMsg!,
                    style: const TextStyle(
                      color: AppColors.statusDanger,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final map = <String, double>{};
                for (final c in _chests) {
                  final val = DecimalInputParser.parse(
                    tempMultCtrls[c.id]!.text,
                  );
                  if (val == null || val <= 0) {
                    setDialogState(() {
                      errorMsg = 'تأكد من صحة مضاعف (${c.name})';
                    });
                    return;
                  }
                  map[c.id] = val;
                }
                final preset = ChestMultiplierPreset(
                  id: 'chest_preset_${DateTime.now().millisecondsSinceEpoch}',
                  name: presetNameCtrl.text.trim().isEmpty
                      ? 'إعداد صناديق ${_presets.length + 1}'
                      : presetNameCtrl.text.trim(),
                  multiplierByChestId: map,
                  createdAtUtc: DateTime.now().toUtc(),
                );
                await _prefs.saveChestPreset(preset);
                final presets = await _prefs.getChestPresets();
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) setState(() => _presets = presets);
              },
              child: const Text('تأكيد'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSavedPresetsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الإعدادات المحفوظة لمضاعفات الصناديق',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_presets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد إعدادات محفوظة بعد.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ..._presets.map(
                  (p) => ListTile(
                    title: Text(p.name),
                    subtitle: Text(
                      p.multiplierByChestId.entries
                          .map((e) {
                            final chest = _chests.where((c) => c.id == e.key);
                            final label =
                                chest.isNotEmpty ? chest.first.name : e.key;
                            return '$label: ×${formatNumberReadable(e.value)}';
                          })
                          .join(' | '),
                    ),
                    trailing: const Icon(Icons.check_circle_outline),
                    onTap: () async {
                      final updatedChests = _chests.map((c) {
                        final m = p.multiplierByChestId[c.id];
                        return m != null ? c.copyWith(multiplier: m) : c;
                      }).toList();
                      await _prefs.saveCustomChests(updatedChests);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (mounted) setState(() => _chests = updatedChests);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showHistorySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'سجل الصناديق الزمني',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد سجلات محفوظة للصناديق بعد.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _history.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final entry = _history[idx];
                      final dt = entry.recordedAtUtc.toLocal();
                      final timeStr =
                          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                      return ListTile(
                        title: Text(timeStr),
                        subtitle: Text(
                          'الإجمالي: ${formatNumberReadable(entry.grandTotal)} | '
                          'مكافئ القمح: ${formatNumberReadable(entry.totalWheatEquivalent)} | '
                          'مكافئ خشب: ${formatNumberReadable(entry.totalWoodEquivalent)}',
                        ),
                        trailing: const Icon(Icons.table_chart_outlined),
                        onTap: () => _showHistoryDetailsDialog(entry),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showHistoryDetailsDialog(ChestHistoryEntry entry) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تفاصيل سجل الصناديق'),
        content: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('الصندوق')),
              DataColumn(label: Text('العدد')),
              DataColumn(label: Text('المضاعف')),
              DataColumn(label: Text('الناتج')),
              DataColumn(label: Text('المكافئ المعتمد')),
            ],
            rows: entry.rows.map((r) {
              final eqLabel = r.baseFormula == 'wood'
                  ? 'خشب: ${formatNumberReadable(r.woodEquivalent)}'
                  : 'القمح: ${formatNumberReadable(r.wheatEquivalent)}';
              return DataRow(
                cells: [
                  DataCell(Text(r.chestName)),
                  DataCell(Text(formatNumberReadable(r.count))),
                  DataCell(Text('×${formatNumberReadable(r.multiplier)}')),
                  DataCell(Text(formatNumberReadable(r.total))),
                  DataCell(Text(eqLabel)),
                ],
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveChestsAndRecord() async {
    final counts = <String, double>{};
    final rows = <ChestHistoryRow>[];
    var grandTotal = 0.0;
    var totalWheatEq = 0.0;
    var totalWoodEq = 0.0;

    for (final chest in _chests) {
      final raw = _countControllers[chest.id]?.text ?? '';
      final parsed = DecimalInputParser.parse(raw);
      if (raw.trim().isNotEmpty && parsed == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('قيمة غير صالحة في ${chest.name}')),
        );
        return;
      }
      final count = parsed ?? 0.0;
      counts[chest.id] = count;
      final total = count * chest.multiplier;
      grandTotal += total;
      // المعادلات المعتمدة في المشروع: القمح = 1x، الخشب = 1x
      final wheatEq = chest.baseFormula == 'wheat'
          ? total * ResourceConversionRates.wheatToWheat
          : 0.0;
      final woodEq = chest.baseFormula == 'wood'
          ? total * ResourceConversionRates.woodToWheat
          : 0.0;
      totalWheatEq += wheatEq;
      totalWoodEq += woodEq;

      rows.add(
        ChestHistoryRow(
          chestName: chest.name,
          count: count,
          multiplier: chest.multiplier,
          total: total,
          baseFormula: chest.baseFormula,
          wheatEquivalent: wheatEq,
          woodEquivalent: woodEq,
        ),
      );
    }

    await _prefs.saveCustomChestCounts(counts);
    final entry = ChestHistoryEntry(
      id: 'chest_hist_${DateTime.now().millisecondsSinceEpoch}',
      recordedAtUtc: DateTime.now().toUtc(),
      grandTotal: grandTotal,
      totalWheatEquivalent: totalWheatEq,
      totalWoodEquivalent: totalWoodEq,
      rows: rows,
    );
    await _prefs.addChestHistoryEntry(entry);
    final updatedHistory = await _prefs.getChestHistory();
    if (!mounted) return;
    setState(() => _history = updatedHistory);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ الصناديق وتسجيلها في السجل.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final fields = _chests
        .map(
          (c) => KeyboardFieldEntry(
            focusNode: _focusNodes[c.id]!,
            controller: _countControllers[c.id]!,
            onCleared: () => setState(() {}),
          ),
        )
        .toList();

    var totalWheatEq = 0.0;
    var totalWoodEq = 0.0;
    for (final c in _chests) {
      final count =
          DecimalInputParser.parse(_countControllers[c.id]?.text ?? '') ?? 0.0;
      final out = count * c.multiplier;
      if (c.baseFormula == 'wood') {
        totalWoodEq += out * ResourceConversionRates.woodToWheat;
      } else {
        totalWheatEq += out * ResourceConversionRates.wheatToWheat;
      }
    }

    return KeyboardAwareFormScope(
      fields: fields,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الإجراءات الأربعة الثابتة للصناديق
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('chests_reset_btn'),
                  onPressed: _confirmResetCounts,
                  icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: const Text('تصفير'),
                ),
                OutlinedButton.icon(
                  key: const Key('chests_save_mult_btn'),
                  onPressed: _showSaveMultiplierPresetDialog,
                  icon: const Icon(Icons.tune, size: 16),
                  label: const Text('حفظ المضاعف'),
                ),
                OutlinedButton.icon(
                  key: const Key('chests_history_btn'),
                  onPressed: _showHistorySheet,
                  icon: const Icon(Icons.history, size: 16),
                  label: const Text('السجل'),
                ),
                OutlinedButton.icon(
                  key: const Key('chests_saved_presets_btn'),
                  onPressed: _showSavedPresetsSheet,
                  icon: const Icon(Icons.bookmarks_outlined, size: 16),
                  label: const Text('الإعدادات المحفوظة'),
                ),
                FilledButton.tonalIcon(
                  key: const Key('chests_add_new_btn'),
                  onPressed: () => _showAddChestDialog(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('إضافة/تعديل صندوق مخصص'),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ملخص المعادلات المعتمدة
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Text(
                      'إجمالي مكافئ القمح: ${formatNumberReadable(totalWheatEq)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'إجمالي مكافئ الخشب: ${formatNumberReadable(totalWoodEq)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (_chests.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  'لا توجد صناديق مضافة بعد. اضغط «إضافة صندوق» لتعريف صندوق بمضاعفه.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._chests.map((chest) {
                final count =
                    DecimalInputParser.parse(
                      _countControllers[chest.id]?.text ?? '',
                    ) ??
                    0.0;
                final output = count * chest.multiplier;
                final formulaText = chest.baseFormula == 'wood'
                    ? 'ما يعادل خشب'
                    : 'ما يعادل القمح';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                chest.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            IconButton(
                              key: Key('chest_edit_btn_${chest.id}'),
                              tooltip: 'تعديل الصندوق',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _showAddChestDialog(existing: chest),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: context.appColors.primarySoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '×${formatNumberReadable(chest.multiplier)} • $formulaText',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: context.appColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        UnifiedDecimalField(
                          key: Key('chest_count_field_${chest.id}'),
                          controller: _countControllers[chest.id]!,
                          focusNode: _focusNodes[chest.id],
                          labelText: 'عدد الصناديق',
                          onValidChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'الناتج: ${formatNumberReadable(output)} ($formulaText)',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.lightNumericText,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 12),
            _buildDistributionCard(totalWheatEq),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('save_chests_btn'),
              onPressed: _chests.isEmpty ? null : _saveChestsAndRecord,
              icon: const Icon(Icons.check),
              label: const Text('حفظ الصناديق'),
            ),
            const SizedBox(height: 18),
            const SafeUnsafeBoxesPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildDistributionCard(double totalWheatEq) {
    final pW = double.tryParse(_distWheatCtrl.text.trim()) ?? 0;
    final pWo = double.tryParse(_distWoodCtrl.text.trim()) ?? 0;
    final pI = double.tryParse(_distIronCtrl.text.trim()) ?? 0;
    final pS = double.tryParse(_distSilverCtrl.text.trim()) ?? 0;
    final sumPct = pW + pWo + pI + pS;
    final isOverLimit = sumPct > 100.01;
    final remainingPct = (100.0 - sumPct).clamp(0.0, 100.0);

    return Card(
      key: const Key('chests_distribution_card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'توزيع الصناديق المخصص على الموارد (%)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  'المخصص: ${sumPct.toStringAsFixed(0)}%',
                  key: const Key('chests_dist_sum_text'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isOverLimit
                        ? AppColors.statusDanger
                        : AppColors.statusSuccess,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: UnifiedDecimalField(
                    key: const Key('chest_dist_wheat'),
                    controller: _distWheatCtrl,
                    labelText: 'قمح %',
                    onValidChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: UnifiedDecimalField(
                    key: const Key('chest_dist_wood'),
                    controller: _distWoodCtrl,
                    labelText: 'خشب %',
                    onValidChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: UnifiedDecimalField(
                    key: const Key('chest_dist_iron'),
                    controller: _distIronCtrl,
                    labelText: 'حديد %',
                    onValidChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: UnifiedDecimalField(
                    key: const Key('chest_dist_silver'),
                    controller: _distSilverCtrl,
                    labelText: 'فضة %',
                    onValidChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isOverLimit)
              const Text(
                'تنبيه: لا يجوز أن يتجاوز إجمالي نسب التوزيع 100%.',
                style: TextStyle(fontSize: 11.5, color: AppColors.statusDanger),
              )
            else if (totalWheatEq > 0)
              Text(
                'التوزيع المخصص (${sumPct.toStringAsFixed(0)}% من إجمالي الصناديق): قمح ${formatNumberReadable(totalWheatEq * pW / 100)} • خشب ${formatNumberReadable(totalWheatEq * pWo / 100)} • حديد ${formatNumberReadable(totalWheatEq * pI / 100)} • فضة ${formatNumberReadable(totalWheatEq * pS / 100)}${remainingPct > 0 ? ' • غير مخصص بالمخزون: ${remainingPct.toStringAsFixed(0)}%' : ''}',
                style: const TextStyle(fontSize: 11.5),
              ),
          ],
        ),
      ),
    );
  }
}
