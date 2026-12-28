import 'package:flutter/material.dart';

import '../../core/widgets/app_state_view.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../models/player_profile_preferences.dart';
import '../services/player_profile_preferences_service.dart';
import 'player_resource_chests_view.dart';

/// قسم الموارد الموحد (الموارد العادية + صناديق الموارد المستقلة)
class PlayerResourcesSection extends StatefulWidget {
  final PlayerProfile profile;
  final Future<void> Function(CastleResourceInventory updatedResources) onSave;
  final bool isSaving;
  final Widget? footer;

  const PlayerResourcesSection({
    super.key,
    required this.profile,
    required this.onSave,
    this.isSaving = false,
    this.footer,
  });

  @override
  State<PlayerResourcesSection> createState() => _PlayerResourcesSectionState();
}

class _PlayerResourcesSectionState extends State<PlayerResourcesSection> {
  final _prefs = PlayerProfilePreferencesService.instance;

  bool _showChests = false;
  bool _isLoadingPrefs = true;
  bool _historyExpanded = false;
  ResourceHistoryEntry? _selectedHistoryEntry;
  final Set<String> _hiddenResources = {};

  // resourceKey -> mode ('manual', '1', '10000', '100000', '1000000', '1000000000')
  Map<String, String> _activeModes = {
    for (final r in kApprovedResources) r.key: '1',
  };
  List<ResourceMultiplierPreset> _presets = [];
  List<ResourceHistoryEntry> _history = [];

  final Map<String, TextEditingController> _directCtrls = {};
  final Map<String, TextEditingController> _bagCtrls = {};
  late final TextEditingController _antidoteLegendaryCtrl;
  final Map<String, FocusNode> _directFocus = {};
  final Map<String, FocusNode> _bagFocus = {};

  @override
  void initState() {
    super.initState();
    _antidoteLegendaryCtrl = TextEditingController();
    for (final r in kApprovedResources) {
      _directCtrls[r.key] = TextEditingController();
      _bagCtrls[r.key] = TextEditingController();
      _directFocus[r.key] = FocusNode();
      _bagFocus[r.key] = FocusNode();
    }
    _initData();
  }

  @override
  void didUpdateWidget(covariant PlayerResourcesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.profile.updatedAt != widget.profile.updatedAt) {
      _populateFromProfile();
    }
  }

  @override
  void dispose() {
    _antidoteLegendaryCtrl.dispose();
    for (final c in _directCtrls.values) {
      c.dispose();
    }
    for (final c in _bagCtrls.values) {
      c.dispose();
    }
    for (final f in _directFocus.values) {
      f.dispose();
    }
    for (final f in _bagFocus.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _initData() async {
    final modes = await _prefs.getActiveResourceModes();
    final presets = await _prefs.getResourcePresets();
    final history = await _prefs.getResourceHistory();
    if (!mounted) return;
    setState(() {
      _activeModes = modes;
      _presets = presets;
      _history = history;
      _isLoadingPrefs = false;
    });
    _populateFromProfile();
  }

  void _populateFromProfile() {
    final inv = widget.profile.resources;
    final map = <String, ResourceBalance>{
      'wheat': inv.wheat,
      'wood': inv.wood,
      'iron': inv.iron,
      'silver': inv.silver,
      'crystal': inv.crystal,
      'meteor': inv.meteor,
      'antidote': inv.antidote,
    };
    for (final r in kApprovedResources) {
      final bal = map[r.key] ?? const ResourceBalance();
      final factor = ResourceMultiplierPreset.factorForMode(
        _activeModes[r.key],
      );
      _directCtrls[r.key]!.text = (bal.directSet || bal.direct > 0)
          ? _formatInputValue(bal.direct / factor)
          : '';
      _bagCtrls[r.key]!.text = (bal.bagSet || bal.bag > 0)
          ? _formatInputValue(bal.bag / factor)
          : '';
    }
  }

  void _applyNewActiveModes(Map<String, String> nextModes) {
    for (final r in kApprovedResources) {
      final oldFactor = ResourceMultiplierPreset.factorForMode(
        _activeModes[r.key],
      ).toDouble();
      final newFactor = ResourceMultiplierPreset.factorForMode(nextModes[r.key])
          .toDouble();
      if (oldFactor != newFactor && newFactor > 0) {
        final dRaw = _directCtrls[r.key]!.text.trim();
        if (dRaw.isNotEmpty) {
          final parsed = DecimalInputParser.parse(dRaw);
          if (parsed != null) {
            _directCtrls[r.key]!.text = _formatInputValue(
              (parsed * oldFactor) / newFactor,
            );
          }
        }
        final bRaw = _bagCtrls[r.key]!.text.trim();
        if (bRaw.isNotEmpty) {
          final parsed = DecimalInputParser.parse(bRaw);
          if (parsed != null) {
            _bagCtrls[r.key]!.text = _formatInputValue(
              (parsed * oldFactor) / newFactor,
            );
          }
        }
      }
    }
    setState(() => _activeModes = nextModes);
  }

  Future<void> _showSingleResourceMultiplierDialog(
    ApprovedResourceDef res,
  ) async {
    var selected = _activeModes[res.key] ?? '1';
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('وحدة عرض (${res.label})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: kResourceMultiplierOptions
                .map(
                  (opt) => ListTile(
                    dense: true,
                    leading: Icon(
                      selected == opt.key
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected == opt.key
                          ? Theme.of(context).colorScheme.primary
                          : null,
                      size: 20,
                    ),
                    title: Text(opt.label),
                    onTap: () => setDialogState(() => selected = opt.key),
                  ),
                )
                .toList(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, selected),
              child: const Text('تطبيق'),
            ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _activeModes[res.key]) return;
    final nextModes = Map<String, String>.from(_activeModes)
      ..[res.key] = picked;
    await _prefs.saveActiveResourceModes(nextModes);
    if (mounted) _applyNewActiveModes(nextModes);
  }

  String _formatInputValue(double v) {
    if (v == v.roundToDouble()) return v.round().toString();
    final text = v.toString();
    if (!text.contains('e-')) return text;
    final parts = text.split('e-');
    return '0.${'0' * (int.parse(parts.last) - 1)}${parts.first.replaceAll('.', '')}';
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تصفير إدخالات الموارد'),
        content: const Text(
          'هل تريد تصفير قيم إدخالات الموارد الحالية؟ لن يتم حذف السجلات التاريخية أو الإعدادات المحفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('confirm_reset_resources_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تصفير'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    for (final r in kApprovedResources) {
      _directCtrls[r.key]!.clear();
      _bagCtrls[r.key]!.clear();
    }
    _antidoteLegendaryCtrl.clear();
    if (mounted) setState(() {});
  }

  Future<void> _showSaveMultiplierDialog() async {
    final nameCtrl = TextEditingController();
    final draftModes = Map<String, String>.from(_activeModes);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('حفظ مضاعف الموارد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('res_preset_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الإعداد',
                    hintText: 'مثال: إعداد الحصاد',
                  ),
                ),
                const SizedBox(height: 12),
                ...kApprovedResources.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DropdownButtonFormField<String>(
                      key: Key('res_mult_dropdown_${r.key}'),
                      initialValue: draftModes[r.key] ?? '1',
                      decoration: InputDecoration(labelText: r.label),
                      items: kResourceMultiplierOptions
                          .map(
                            (opt) => DropdownMenuItem(
                              value: opt.key,
                              child: Text(opt.label),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => draftModes[r.key] = val);
                        }
                      },
                    ),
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
              key: const Key('confirm_save_res_preset_btn'),
              onPressed: () async {
                final preset = ResourceMultiplierPreset(
                  id: 'res_preset_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim().isEmpty
                      ? 'إعداد مضاعفات ${_presets.length + 1}'
                      : nameCtrl.text.trim(),
                  modeByResource: draftModes,
                  createdAtUtc: DateTime.now().toUtc(),
                );
                await _prefs.saveResourcePreset(preset);
                final updated = await _prefs.getResourcePresets();
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) {
                  setState(() => _presets = updated);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'تم حفظ الإعداد في قائمة الإعدادات المحفوظة.',
                      ),
                    ),
                  );
                }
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
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'الإعدادات المحفوظة للمضاعفات',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('reset_all_res_multipliers_btn'),
                    onPressed: () async {
                      await _prefs.resetActiveResourceModesTo1x();
                      final resetModes = await _prefs.getActiveResourceModes();
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (mounted) {
                        _applyNewActiveModes(resetModes);
                      }
                    },
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('إعادة إلى ×1'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_presets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد إعدادات مضاعفات محفوظة بعد.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _presets.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final p = _presets[idx];
                      final summary = kApprovedResources
                          .map(
                            (r) =>
                                '${r.label}: ${ResourceMultiplierPreset.labelForMode(p.modeByResource[r.key])}',
                          )
                          .join(' | ');
                      return ListTile(
                        key: Key('apply_res_preset_${p.id}'),
                        title: Text(p.name),
                        subtitle: Text(summary),
                        trailing: const Icon(Icons.check_circle_outline),
                        onTap: () async {
                          final applied = Map<String, String>.from(
                            p.modeByResource,
                          );
                          await _prefs.saveActiveResourceModes(applied);
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (mounted) {
                            _applyNewActiveModes(applied);
                          }
                        },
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
                'سجل الموارد الزمني',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد سجلات موارد محفوظة بعد.',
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
                        key: Key('res_history_item_${entry.id}'),
                        title: Text(timeStr),
                        subtitle: Text(
                          'إجمالي الموارد: ${formatNumberReadable(entry.totalAvailable)}',
                        ),
                        trailing: const Icon(Icons.table_chart_outlined),
                        onTap: () => _showHistoryDetailsTable(entry),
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

  Future<void> _showCompareTwoSnapshotsDialog() async {
    if (_history.length < 2) return;
    int firstIdx = 1;
    int secondIdx = 0;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final first = _history[firstIdx];
          final second = _history[secondIdx];
          final diff = second.totalAvailable - first.totalAvailable;
          final diffLabel = diff == 0
              ? 'لا يوجد تغير (0)'
              : (diff > 0
                    ? 'زيادة +${formatNumberReadable(diff)}'
                    : 'نقص ${formatNumberReadable(diff)}');
          return AlertDialog(
            title: const Text('مقارنة سجلين للموارد'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: firstIdx,
                  decoration: const InputDecoration(labelText: 'السجل الأول'),
                  items: List.generate(
                    _history.length,
                    (i) => DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${_history[i].recordedAtUtc.toIso8601String().substring(0, 16)} (${formatNumberReadable(_history[i].totalAvailable)})',
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => firstIdx = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: secondIdx,
                  decoration: const InputDecoration(labelText: 'السجل الثاني'),
                  items: List.generate(
                    _history.length,
                    (i) => DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${_history[i].recordedAtUtc.toIso8601String().substring(0, 16)} (${formatNumberReadable(_history[i].totalAvailable)})',
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => secondIdx = v);
                  },
                ),
                const Divider(height: 20),
                Text(
                  'إجمالي السجل الأول: ${formatNumberReadable(first.totalAvailable)}',
                ),
                Text(
                  'إجمالي السجل الثاني: ${formatNumberReadable(second.totalAvailable)}',
                ),
                const SizedBox(height: 6),
                Text(
                  'الفرق: $diffLabel',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showHistoryDetailsTable(ResourceHistoryEntry entry) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('جدول تفاصيل الموارد'),
        content: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('المورد')),
              DataColumn(label: Text('مباشر')),
              DataColumn(label: Text('الحقيبة')),
              DataColumn(label: Text('الإجمالي')),
            ],
            rows: kApprovedResources.map((r) {
              final direct = entry.directValueOrNull(r.key);
              final bag = entry.bagValueOrNull(r.key);
              final total = entry.totalValueOrNull(r.key);
              return DataRow(
                cells: [
                  DataCell(Text(r.label)),
                  DataCell(
                    Text(direct == null ? '—' : formatNumberReadable(direct)),
                  ),
                  DataCell(Text(bag == null ? '—' : formatNumberReadable(bag))),
                  DataCell(
                    Text(total == null ? '—' : formatNumberReadable(total)),
                  ),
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

  Future<void> _handleSaveResources() async {
    final balances = <String, ResourceBalance>{};
    final perResMap = <String, Map<String, double>>{};
    final perResPresence = <String, Map<String, bool>>{};
    var totalAvailable = 0.0;

    for (final r in kApprovedResources) {
      final rawDirect = _directCtrls[r.key]!.text;
      final rawBag = _bagCtrls[r.key]!.text;
      final parsedDirect = DecimalInputParser.parse(rawDirect);
      final parsedBag = DecimalInputParser.parse(rawBag);

      if ((rawDirect.trim().isNotEmpty && parsedDirect == null) ||
          (rawBag.trim().isNotEmpty && parsedBag == null)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('يرجى تصحيح القيمة غير الصالحة في مورد (${r.label})'),
            backgroundColor: AppColors.statusDanger,
          ),
        );
        return;
      }

      final factor = ResourceMultiplierPreset.factorForMode(_activeModes[r.key])
          .toDouble();
      final directVal = (parsedDirect ?? 0.0) * factor;
      if (directVal > 2000000000.0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'الحد الأعلى للشريط العلوي لمورد (${r.label}) هو 2 مليار.',
            ),
            backgroundColor: AppColors.statusDanger,
          ),
        );
        return;
      }
      final bagVal = (parsedBag ?? 0.0) * factor;
      final existingMap = <String, ResourceBalance>{
        'wheat': widget.profile.resources.wheat,
        'wood': widget.profile.resources.wood,
        'iron': widget.profile.resources.iron,
        'silver': widget.profile.resources.silver,
        'crystal': widget.profile.resources.crystal,
        'meteor': widget.profile.resources.meteor,
        'antidote': widget.profile.resources.antidote,
      };
      final existing = existingMap[r.key] ?? const ResourceBalance();
      totalAvailable += directVal + bagVal;
      balances[r.key] = ResourceBalance(
        direct: directVal,
        bag: bagVal,
        boxes: existing.boxes,
        directSet: rawDirect.trim().isNotEmpty,
        bagSet: rawBag.trim().isNotEmpty,
        boxesSet: existing.boxesSet,
      );
      perResMap[r.key] = {'direct': directVal, 'bag': bagVal};
      perResPresence[r.key] = {
        'direct': rawDirect.trim().isNotEmpty,
        'bag': rawBag.trim().isNotEmpty,
      };
    }

    final updatedInventory = CastleResourceInventory(
      wheat: balances['wheat']!,
      wood: balances['wood']!,
      iron: balances['iron']!,
      silver: balances['silver']!,
      crystal: balances['crystal']!,
      meteor: balances['meteor']!,
      antidote: balances['antidote']!,
    );

    await widget.onSave(updatedInventory);
    await _prefs.addResourceHistoryEntry(
      ResourceHistoryEntry(
        id: 'res_hist_${DateTime.now().millisecondsSinceEpoch}',
        recordedAtUtc: DateTime.now().toUtc(),
        isWarMeasurement: false,
        totalAvailable: totalAvailable,
        perResourceValues: perResMap,
        perResourcePresence: perResPresence,
      ),
    );
    final updatedHistory = await _prefs.getResourceHistory();
    if (mounted) {
      setState(() => _history = updatedHistory);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingPrefs) {
      return const Center(child: CircularProgressIndicator());
    }

    final fields = <KeyboardFieldEntry>[];
    for (final r in kApprovedResources) {
      fields.add(
        KeyboardFieldEntry(
          focusNode: _directFocus[r.key]!,
          controller: _directCtrls[r.key]!,
          onCleared: () => setState(() {}),
        ),
      );
      fields.add(
        KeyboardFieldEntry(
          focusNode: _bagFocus[r.key]!,
          controller: _bagCtrls[r.key]!,
          onCleared: () => setState(() {}),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  key: const Key('resources_regular_mode_chip'),
                  label: const Center(child: Text('الموارد')),
                  selected: !_showChests,
                  selectedColor: context.appColors.primarySoft,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: !_showChests
                        ? context.appColors.textPrimary
                        : Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                  onSelected: (_) => setState(() => _showChests = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  key: const Key('resources_chests_mode_chip'),
                  label: const Center(child: Text('صناديق الموارد')),
                  selected: _showChests,
                  selectedColor: context.appColors.primarySoft,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _showChests
                        ? context.appColors.textPrimary
                        : Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                  onSelected: (_) => setState(() => _showChests = true),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _showChests
              ? const PlayerResourceChestsView()
              : KeyboardAwareFormScope(
                  fields: fields,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. أعلى الشاشة: إعدادات | السجل | مسح الإدخالات
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: const Key('resources_input_settings_btn'),
                              onPressed: _showInputSettingsSheet,
                              icon: const Icon(
                                Icons.settings_outlined,
                                size: 16,
                              ),
                              label: const Text(
                                'إعدادات التخصيص',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            OutlinedButton.icon(
                              key: const Key('resources_history_btn'),
                              onPressed: () {
                                setState(() {
                                  _historyExpanded = !_historyExpanded;
                                  if (!_historyExpanded) {
                                    _selectedHistoryEntry = null;
                                  }
                                });
                              },
                              icon: Icon(
                                _historyExpanded
                                    ? Icons.expand_less
                                    : Icons.history,
                                size: 16,
                              ),
                              label: const Text(
                                'السجل',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            OutlinedButton.icon(
                              key: const Key('resources_reset_btn'),
                              onPressed: _confirmReset,
                              icon: const Icon(
                                Icons.cleaning_services_outlined,
                                size: 16,
                              ),
                              label: const Text(
                                'التصفير',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        if (_historyExpanded) _buildInlineHistoryPanel(),
                        if (_historyExpanded && _selectedHistoryEntry != null)
                          _buildHistoricalSummaryBanner(_selectedHistoryEntry!),
                        const SizedBox(height: 10),

                        // 2. إدخالات الموارد في بطاقات منفصلة بوضوح
                        _buildCompactResourcesInputTable(context),
                        const SizedBox(height: 12),

                        // 3. ملخص الموارد في موضعه المعتمد أسفل المدخلات
                        const CompactSectionHeader(
                          title: 'ملخص الموارد',
                        ),
                        _buildLiveResourcesSummaryTable(),
                        const SizedBox(height: 12),

                        // 4. زر الحفظ في آخر القسم
                        FilledButton.icon(
                          key: const Key('save_resources_btn'),
                          onPressed: widget.isSaving
                              ? null
                              : _handleSaveResources,
                          icon: widget.isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined, size: 18),
                          label: const Text('حفظ'),
                        ),
                        if (widget.footer != null) ...[
                          const SizedBox(height: 12),
                          widget.footer!,
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildInlineHistoryPanel() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    return Container(
      key: const Key('resources_inline_history_panel'),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: _history.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'لا توجد سجلات موارد محفوظة بعد.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _history.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: border),
                itemBuilder: (_, idx) {
                  final entry = _history[idx];
                  final selected = _selectedHistoryEntry?.id == entry.id;
                  final dt = entry.recordedAtUtc.toLocal();
                  final dateLabel =
                      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                  return ListTile(
                    dense: true,
                    selected: selected,
                    leading: const Icon(Icons.history, size: 16),
                    title: Text(
                      dateLabel,
                      textDirection: TextDirection.ltr,
                      style: AppTheme.numericStyle(context, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.visibility_outlined, size: 16),
                    onTap: () => setState(() => _selectedHistoryEntry = entry),
                  );
                },
              ),
            ),
    );
  }

  Widget _buildHistoricalSummaryBanner(ResourceHistoryEntry entry) {
    final dt = entry.recordedAtUtc.toLocal();
    final dateLabel =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final rows = <List<String>>[];
    for (final r in kApprovedResources) {
      final resMap = entry.perResourceValues[r.key];
      final presence = entry.perResourcePresence?[r.key];
      final hasD = presence?['direct'] ?? (resMap?['direct'] != null);
      final hasB = presence?['bag'] ?? (resMap?['bag'] != null);
      if (!hasD && !hasB) {
        rows.add([r.label, '—', '—', '—']);
      } else {
        final dv = resMap?['direct'] ?? 0.0;
        final bv = resMap?['bag'] ?? 0.0;
        rows.add([
          r.label,
          hasD ? DecimalInputParser.formatWithSeparators(dv) : '—',
          hasB ? DecimalInputParser.formatWithSeparators(bv) : '—',
          DecimalInputParser.formatWithSeparators(dv + bv),
        ]);
      }
    }
    return Container(
      key: const Key('resources_historical_summary_banner'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.lightPrimarySoft.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.lightPrimary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'ملخص تاريخي ($dateLabel) — عرض فقط دون تعديل الحالي',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => setState(() => _selectedHistoryEntry = null),
              ),
            ],
          ),
          CompactSummaryTable(
            headers: const ['المورد', 'الشريط العلوي', 'الحقيبة', 'الإجمالي'],
            rows: rows,
          ),
        ],
      ),
    );
  }

  Widget _buildLiveResourcesSummaryTable() {
    final rows = <List<String>>[];
    for (final r in kApprovedResources) {
      final modeKey = _activeModes[r.key] ?? '1';
      final factor = ResourceMultiplierPreset.factorForMode(modeKey);
      final hasDirect = _directCtrls[r.key]!.text.trim().isNotEmpty;
      final hasBag = _bagCtrls[r.key]!.text.trim().isNotEmpty;
      final dVal = DecimalInputParser.parse(_directCtrls[r.key]!.text) ?? 0.0;
      final bVal = DecimalInputParser.parse(_bagCtrls[r.key]!.text) ?? 0.0;
      final directActual = dVal * factor;
      final bagActual = bVal * factor;
      final totalActual = directActual + bagActual;

      rows.add([
        r.label,
        hasDirect ? DecimalInputParser.formatWithSeparators(directActual) : '—',
        hasBag ? DecimalInputParser.formatWithSeparators(bagActual) : '—',
        (hasDirect || hasBag)
            ? DecimalInputParser.formatWithSeparators(totalActual)
            : '—',
      ]);
      if (r.key == 'antidote') {
        final hasLeg = _antidoteLegendaryCtrl.text.trim().isNotEmpty;
        final legActual =
            (DecimalInputParser.parse(_antidoteLegendaryCtrl.text) ?? 0.0) *
                factor;
        rows.add([
          'ترياق أسطوري',
          '—',
          '—',
          hasLeg ? DecimalInputParser.formatWithSeparators(legActual) : '—',
        ]);
      }
    }
    return CompactSummaryTable(
      headers: const ['المورد', 'الشريط العلوي', 'الحقيبة', 'الإجمالي'],
      rows: rows,
    );
  }

  Widget _buildCompactResourcesInputTable(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final numColor = isDark
        ? AppColors.darkNumericText
        : AppColors.lightNumericText;
    final visibleResources = kApprovedResources
        .where((r) => !_hiddenResources.contains(r.key))
        .toList();

    Widget buildMultChip(ApprovedResourceDef r, String multLabel) {
      return InkWell(
        key: Key('res_mult_label_${r.key}'),
        onTap: () => _showSingleResourceMultiplierDialog(r),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border),
          ),
          child: Text(
            multLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: numColor,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in visibleResources)
          Builder(
            builder: (_) {
              final modeKey = _activeModes[r.key] ?? '1';
              final factor = ResourceMultiplierPreset.factorForMode(modeKey);
              final multLabel = ResourceMultiplierPreset.labelForMode(modeKey);
              final dVal =
                  DecimalInputParser.parse(_directCtrls[r.key]!.text) ?? 0.0;
              final bVal =
                  DecimalInputParser.parse(_bagCtrls[r.key]!.text) ?? 0.0;
              final hasAny =
                  _directCtrls[r.key]!.text.trim().isNotEmpty ||
                  _bagCtrls[r.key]!.text.trim().isNotEmpty;
              final rowTotal = (dVal + bVal) * factor;
              final rowTotalStr = hasAny
                  ? DecimalInputParser.formatWithSeparators(rowTotal)
                  : '—';

              final isAntidote = r.key == 'antidote';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // [ اسم المورد | المضاعف المستخدم | الإجمالي اللحظي ]
                      Row(
                        children: [
                          Text(
                            r.label,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          buildMultChip(r, multLabel),
                          const Spacer(),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              rowTotalStr,
                              key: Key('res_row_total_${r.key}'),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: numColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (isAntidote)
                        // الترياق: 3 خانات متجاورة (مباشر | حقيبة | أسطوري)
                        Row(
                          children: [
                            Expanded(
                              child: UnifiedDecimalField(
                                key: Key('res_direct_${r.key}'),
                                labelText: 'مباشر',
                                controller: _directCtrls[r.key]!,
                                focusNode: _directFocus[r.key],
                                onValidChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: UnifiedDecimalField(
                                key: Key('res_bag_${r.key}'),
                                labelText: 'حقيبة',
                                controller: _bagCtrls[r.key]!,
                                focusNode: _bagFocus[r.key],
                                onValidChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: UnifiedDecimalField(
                                key: const Key('res_antidote_legendary'),
                                labelText: 'أسطوري',
                                controller: _antidoteLegendaryCtrl,
                                onValidChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        )
                      else
                        // بقية الموارد: [ المباشر | الحقيبة ] أفقياً
                        Row(
                          children: [
                            Expanded(
                              child: UnifiedDecimalField(
                                key: Key('res_direct_${r.key}'),
                                labelText: 'المباشر',
                                controller: _directCtrls[r.key]!,
                                focusNode: _directFocus[r.key],
                                onValidChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: UnifiedDecimalField(
                                key: Key('res_bag_${r.key}'),
                                labelText: 'الحقيبة',
                                controller: _bagCtrls[r.key]!,
                                focusNode: _bagFocus[r.key],
                                onValidChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  void _showInputSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CompactSectionHeader(
                title: 'إعدادات إدخال الموارد',
                subtitle: 'تُطبق على عرض الإدخال دون تغيير البيانات المحفوظة',
              ),
              const SizedBox(height: 8),
              PopupMenuButton<String>(
                key: const Key('resources_unify_unit_btn'),
                onSelected: (mode) async {
                  Navigator.pop(ctx);
                  final unified = {
                    for (final r in kApprovedResources) r.key: mode,
                  };
                  await _prefs.saveActiveResourceModes(unified);
                  if (mounted) setState(() => _activeModes = unified);
                },
                itemBuilder: (_) => kResourceMultiplierOptions
                    .map(
                      (opt) => PopupMenuItem(
                        value: opt.key,
                        child: Text('توحيد: ${opt.label}'),
                      ),
                    )
                    .toList(),
                child: const ListTile(
                  leading: Icon(Icons.straighten, size: 18),
                  title: Text('توحيد وحدة الحساب للموارد'),
                  trailing: Icon(Icons.chevron_right),
                ),
              ),
              ListTile(
                key: const Key('resources_save_mult_btn'),
                leading: const Icon(Icons.tune, size: 18),
                title: const Text('تخصيص وحفظ إعداد المضاعفات'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSaveMultiplierDialog();
                },
              ),
              ListTile(
                key: const Key('resources_saved_presets_btn'),
                leading: const Icon(Icons.bookmarks_outlined, size: 18),
                title: const Text('الإعدادات المحفوظة'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSavedPresetsSheet();
                },
              ),
              ListTile(
                key: const Key('resources_compare_btn'),
                enabled: _history.length >= 2,
                leading: const Icon(Icons.compare_arrows, size: 18),
                title: const Text('مقارنة سجلين'),
                onTap: _history.length >= 2
                    ? () {
                        Navigator.pop(ctx);
                        _showCompareTwoSnapshotsDialog();
                      }
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
