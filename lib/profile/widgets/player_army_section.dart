import 'package:flutter/material.dart';

import '../../core/widgets/app_state_view.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../models/player_profile_preferences.dart';
import '../services/pending_armor_service.dart';
import '../services/player_profile_preferences_service.dart';

/// قسم الجيش الموحد:
/// - الإجراءات الأربعة: تصفير، حفظ الإعدادات، سجل الجيش، الإعدادات المحفوظة.
/// - إعادة ترتيب أنواع الجيش الأربعة (مشاة، رماة، فرسان، عربات).
/// - تحديد وإخفاء وإعادة ترتيب الأنواع الفرعية المعتمدة (مذهب، مدرع، خارق 12، خارق 11، عادي 12، عادي 11).
/// - مضاعف موحد أو مضاعف مستقل لكل إدخال داخل كل نوع جيش.
/// - سجل زمني بجدول تفصيلي لا يتأثر بتعديل الإعدادات لاحقاً.
class PlayerArmySection extends StatefulWidget {
  final CastleTroopInventory troops;
  final Future<void> Function(CastleTroopInventory updatedTroops) onSave;
  final bool isSaving;
  final String userId;
  final double initialMeteorSafe;
  final double initialMeteorUnsafe;
  final void Function(double safeMeteor, double unsafeMeteor)? onMeteorChanged;
  final Widget? footer;

  const PlayerArmySection({
    super.key,
    required this.troops,
    required this.onSave,
    this.isSaving = false,
    this.userId = 'current_player',
    this.initialMeteorSafe = 0,
    this.initialMeteorUnsafe = 0,
    this.onMeteorChanged,
    this.footer,
  });

  @override
  State<PlayerArmySection> createState() => _PlayerArmySectionState();
}

class _PlayerArmySectionState extends State<PlayerArmySection> {
  final _prefs = PlayerProfilePreferencesService.instance;

  ArmyDisplaySettings _settings = ArmyDisplaySettings.defaults();
  List<ArmyPreset> _presets = [];
  List<ArmyHistoryEntry> _history = [];
  bool _isLoading = true;

  // kind -> subtype -> controller/focus/multiplier
  final Map<String, Map<String, TextEditingController>> _ctrls = {};
  final Map<String, Map<String, TextEditingController>> _bagCtrls = {};
  final Map<String, Map<String, FocusNode>> _focusNodes = {};
  final Map<String, Map<String, int>> _fieldMultipliers = {};
  Map<String, Map<String, ({String rawInput, int multiplier})>> _savedRawEntries =
      {};
  int _defaultMultiplier = 1;
  bool _isTabularMode = false;
  late final TextEditingController _meteorSafeCtrl;
  late final TextEditingController _meteorUnsafeCtrl;
  final FocusNode _meteorSafeFocus = FocusNode();
  final FocusNode _meteorUnsafeFocus = FocusNode();

  IconData _iconForKind(String kind) {
    switch (kind) {
      case 'مشاة':
        return Icons.shield_outlined;
      case 'رماة':
        return Icons.gps_fixed;
      case 'فرسان':
        return Icons.bolt_outlined;
      case 'عربات':
        return Icons.precision_manufacturing_outlined;
      default:
        return Icons.groups_outlined;
    }
  }

  @override
  void initState() {
    super.initState();
    _meteorSafeCtrl = TextEditingController(
      text: widget.initialMeteorSafe > 0
          ? widget.initialMeteorSafe.toStringAsFixed(0)
          : '',
    );
    _meteorUnsafeCtrl = TextEditingController(
      text: widget.initialMeteorUnsafe > 0
          ? widget.initialMeteorUnsafe.toStringAsFixed(0)
          : '',
    );
    for (final kind in kApprovedArmyKinds) {
      _ctrls[kind] = {};
      _bagCtrls[kind] = {};
      _focusNodes[kind] = {};
      _fieldMultipliers[kind] = {};
      for (final sub in kApprovedArmySubtypes) {
        _ctrls[kind]![sub] = TextEditingController();
        if (sub == 'مدرع' || sub == 'مذهب') {
          _bagCtrls[kind]![sub] = TextEditingController();
        }
        _focusNodes[kind]![sub] = FocusNode();
        _fieldMultipliers[kind]![sub] = 1;
      }
    }
    _initData();
  }

  @override
  void didUpdateWidget(covariant PlayerArmySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.troops != widget.troops) {
      _populateFromTroops();
    }
  }

  @override
  void dispose() {
    for (final map in _ctrls.values) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    for (final map in _bagCtrls.values) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    for (final map in _focusNodes.values) {
      for (final f in map.values) {
        f.dispose();
      }
    }
    _meteorSafeCtrl.dispose();
    _meteorUnsafeCtrl.dispose();
    _meteorSafeFocus.dispose();
    _meteorUnsafeFocus.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    final settings = await _prefs.getArmySettings();
    final presets = await _prefs.getArmyPresets();
    final history = await _prefs.getArmyHistory();
    final rawEntries = await _prefs.getArmyRawEntries();
    final defMult = await _prefs.getDefaultArmyMultiplier();
    await PendingArmorService.instance.loadForScope(userId: widget.userId);
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _presets = presets;
      _history = history;
      _savedRawEntries = rawEntries;
      _defaultMultiplier = defMult;
      _isLoading = false;
    });
    _populateFromTroops();
  }

  Map<String, int> _tierMapForKind(String kind) {
    switch (kind) {
      case 'مشاة':
        return widget.troops.infantryByTier;
      case 'رماة':
        return widget.troops.archersByTier;
      case 'فرسان':
        return widget.troops.cavalryByTier;
      case 'عربات':
        return widget.troops.chariotsByTier;
      default:
        return const {};
    }
  }

  void _populateFromTroops() {
    for (final kind in kApprovedArmyKinds) {
      final map = _tierMapForKind(kind);
      for (final sub in kApprovedArmySubtypes) {
        final rawTotal = map[sub] ?? 0;
        final saved = _savedRawEntries[kind]?[sub];
        if (saved != null && saved.rawInput.trim().isNotEmpty) {
          final parsedSaved = DecimalInputParser.parse(saved.rawInput) ?? 0.0;
          if ((parsedSaved * saved.multiplier).round() == rawTotal) {
            _ctrls[kind]![sub]!.text = saved.rawInput;
            _fieldMultipliers[kind]![sub] = saved.multiplier;
            continue;
          }
        }
        if (rawTotal > 0) {
          // بيانات قديمة بدون rawInput محفوظ: تعرض كما هي بمضاعف ×1 دون تخمين أو فقدان
          _ctrls[kind]![sub]!.text = rawTotal.toString();
          _fieldMultipliers[kind]![sub] = 1;
        } else {
          _ctrls[kind]![sub]!.clear();
          final settingMult = _settings.multiplierFor(kind, sub);
          _fieldMultipliers[kind]![sub] =
              settingMult != 1 ? settingMult : _defaultMultiplier;
        }
      }
    }
  }

  int _activeMultiplierFor(String kind, String sub) =>
      _fieldMultipliers[kind]?[sub] ?? _settings.multiplierFor(kind, sub);

  String _shortMultLabel(int mult) {
    if (mult >= 1000000) return '×${mult ~/ 1000000}M';
    if (mult >= 1000) return '×${mult ~/ 1000}K';
    return '×$mult';
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تصفير إدخالات الجيش'),
        content: const Text(
          'هل تريد تصفير أعداد الجيش الحالية؟ لن يتم حذف السجلات التاريخية أو الإعدادات المحفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('confirm_reset_army_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تصفير'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    for (final map in _ctrls.values) {
      for (final c in map.values) {
        c.clear();
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _showSaveSettingsDialog() async {
    final presetNameCtrl = TextEditingController();
    final kindOrder = List<String>.from(_settings.kindOrder);
    final subsByKind = {
      for (final k in kApprovedArmyKinds)
        k: List<String>.from(_settings.subtypesFor(k)),
    };
    bool useUnified = _settings.useUnifiedMultiplier;
    int unifiedMult = _settings.unifiedMultiplier;
    final perEntry = <String, Map<String, int>>{
      for (final k in kApprovedArmyKinds)
        k: Map<String, int>.from(_settings.perEntryMultipliers[k] ?? const {}),
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('حفظ إعدادات الجيش'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('army_preset_name_field'),
                    controller: presetNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الإعداد (اختياري للحفظ في المفضلة)',
                      hintText: 'مثال: إعداد المشاة السريع',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '1. ترتيب ظهور أنواع الجيش:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  ...kindOrder.asMap().entries.map((e) {
                    final idx = e.key;
                    final kind = e.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${idx + 1}. $kind'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: Key('army_kind_up_$kind'),
                            icon: const Icon(Icons.arrow_upward, size: 18),
                            onPressed: idx == 0
                                ? null
                                : () => setDialogState(() {
                                    final item = kindOrder.removeAt(idx);
                                    kindOrder.insert(idx - 1, item);
                                  }),
                          ),
                          IconButton(
                            key: Key('army_kind_down_$kind'),
                            icon: const Icon(Icons.arrow_downward, size: 18),
                            onPressed: idx == kindOrder.length - 1
                                ? null
                                : () => setDialogState(() {
                                    final item = kindOrder.removeAt(idx);
                                    kindOrder.insert(idx + 1, item);
                                  }),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(),
                  const Text(
                    '2. وضع المضاعف:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  RadioGroup<bool>(
                    groupValue: useUnified,
                    onChanged: (v) {
                      if (v != null) setDialogState(() => useUnified = v);
                    },
                    child: const Column(
                      children: [
                        RadioListTile<bool>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: true,
                          title: Text('مضاعف موحد لجميع الإدخالات'),
                        ),
                        RadioListTile<bool>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: false,
                          title: Text('مضاعف مستقل لكل إدخال'),
                        ),
                      ],
                    ),
                  ),
                  if (useUnified)
                    DropdownButtonFormField<int>(
                      key: const Key('army_unified_mult_dropdown'),
                      initialValue: unifiedMult,
                      decoration: const InputDecoration(
                        labelText: 'قيمة المضاعف الموحد',
                      ),
                      items: kArmyMultiplierValues
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text('×${formatNumberReadable(m)}'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => unifiedMult = v);
                      },
                    ),
                  const Divider(),
                  const Text(
                    '3. الأنواع الفرعية والترتيب والمضاعف المستقل:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  ...kindOrder.map((kind) {
                    final visibleList = subsByKind[kind]!;
                    // عرض المرئية بترتيبها ثم المخفية لاختيارها
                    final orderedAll = [
                      ...visibleList,
                      ...kApprovedArmySubtypes.where(
                        (s) => !visibleList.contains(s),
                      ),
                    ];
                    return ExpansionTile(
                      title: Text(kind),
                      children: orderedAll.map((sub) {
                        final isVisible = visibleList.contains(sub);
                        final visIdx = visibleList.indexOf(sub);
                        final currentMult = perEntry[kind]?[sub] ?? 1;
                        return Column(
                          children: [
                            Row(
                              children: [
                                Checkbox(
                                  key: Key('army_sub_chk_${kind}_$sub'),
                                  value: isVisible,
                                  onChanged: (checked) {
                                    setDialogState(() {
                                      if (checked == true) {
                                        if (!visibleList.contains(sub)) {
                                          visibleList.add(sub);
                                        }
                                      } else {
                                        visibleList.remove(sub);
                                      }
                                    });
                                  },
                                ),
                                Expanded(child: Text(sub)),
                                if (isVisible) ...[
                                  IconButton(
                                    key: Key('army_sub_up_${kind}_$sub'),
                                    icon: const Icon(
                                      Icons.arrow_upward,
                                      size: 16,
                                    ),
                                    onPressed: visIdx <= 0
                                        ? null
                                        : () => setDialogState(() {
                                            final item = visibleList.removeAt(
                                              visIdx,
                                            );
                                            visibleList.insert(
                                              visIdx - 1,
                                              item,
                                            );
                                          }),
                                  ),
                                  IconButton(
                                    key: Key('army_sub_down_${kind}_$sub'),
                                    icon: const Icon(
                                      Icons.arrow_downward,
                                      size: 16,
                                    ),
                                    onPressed: visIdx >= visibleList.length - 1
                                        ? null
                                        : () => setDialogState(() {
                                            final item = visibleList.removeAt(
                                              visIdx,
                                            );
                                            visibleList.insert(
                                              visIdx + 1,
                                              item,
                                            );
                                          }),
                                  ),
                                ],
                              ],
                            ),
                            if (!useUnified && isVisible)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  40,
                                  0,
                                  8,
                                  8,
                                ),
                                child: DropdownButtonFormField<int>(
                                  key: Key('army_sub_mult_${kind}_$sub'),
                                  initialValue: currentMult,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: 'مضاعف $sub',
                                  ),
                                  items: kArmyMultiplierValues
                                      .map(
                                        (m) => DropdownMenuItem(
                                          value: m,
                                          child: Text(
                                            '×${formatNumberReadable(m)}',
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setDialogState(() {
                                        perEntry[kind] ??= {};
                                        perEntry[kind]![sub] = v;
                                      });
                                    }
                                  },
                                ),
                              ),
                          ],
                        );
                      }).toList(),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('confirm_save_army_settings_btn'),
              onPressed: () async {
                final updatedSettings = ArmyDisplaySettings(
                  kindOrder: kindOrder,
                  visibleSubtypesByKind: subsByKind,
                  useUnifiedMultiplier: useUnified,
                  unifiedMultiplier: unifiedMult,
                  perEntryMultipliers: perEntry,
                );
                await _prefs.saveArmySettings(updatedSettings);
                if (presetNameCtrl.text.trim().isNotEmpty) {
                  await _prefs.saveArmyPreset(
                    ArmyPreset(
                      id: 'army_preset_${DateTime.now().millisecondsSinceEpoch}',
                      name: presetNameCtrl.text.trim(),
                      settings: updatedSettings,
                      createdAtUtc: DateTime.now().toUtc(),
                    ),
                  );
                }
                final updatedPresets = await _prefs.getArmyPresets();
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) {
                  setState(() {
                    _settings = updatedSettings;
                    _presets = updatedPresets;
                    for (final k in kApprovedArmyKinds) {
                      for (final s in kApprovedArmySubtypes) {
                        if (_ctrls[k]![s]!.text.trim().isEmpty) {
                          _fieldMultipliers[k]![s] =
                              updatedSettings.multiplierFor(k, s);
                        }
                      }
                    }
                  });
                }
              },
              child: const Text('حفظ وتطبيق'),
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
                      'الإعدادات المحفوظة للجيش',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final def = ArmyDisplaySettings.defaults();
                      await _prefs.saveArmySettings(def);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (mounted) setState(() => _settings = def);
                    },
                    child: const Text('الافتراضي'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_presets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد إعدادات محفوظة بعد. أدخل اسماً عند حفظ الإعدادات لإضافته هنا.',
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
                      return ListTile(
                        title: Text(p.name),
                        subtitle: Text(
                          'الترتيب: ${p.settings.kindOrder.join(' • ')}',
                        ),
                        trailing: const Icon(Icons.check_circle_outline),
                        onTap: () async {
                          await _prefs.saveArmySettings(p.settings);
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (mounted) setState(() => _settings = p.settings);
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
                'سجل الجيش الزمني',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد سجلات جيش محفوظة بعد.',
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
                        key: Key('army_history_item_${entry.id}'),
                        title: Text(timeStr),
                        subtitle: Text(
                          'الإجمالي: ${formatNumberReadable(entry.grandTotal)} جندي',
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

  void _showHistoryDetailsDialog(ArmyHistoryEntry entry) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تفاصيل سجل الجيش'),
        content: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('نوع الجيش')),
              DataColumn(label: Text('النوع الفرعي')),
              DataColumn(label: Text('العدد')),
              DataColumn(label: Text('المضاعف')),
              DataColumn(label: Text('الإجمالي')),
            ],
            rows: entry.rows
                .map(
                  (r) => DataRow(
                    cells: [
                      DataCell(Text(r.kind)),
                      DataCell(Text(r.subtype)),
                      DataCell(Text(formatNumberReadable(r.count))),
                      DataCell(Text('×${formatNumberReadable(r.multiplier)}')),
                      DataCell(Text(formatNumberReadable(r.total))),
                    ],
                  ),
                )
                .toList(),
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

  Future<void> _handleSaveArmy() async {
    final byKind = <String, Map<String, int>>{
      for (final k in kApprovedArmyKinds) k: {},
    };
    final rows = <ArmyHistoryRow>[];
    var grandTotal = 0;

    for (final kind in _settings.kindOrder) {
      final subs = _settings.subtypesFor(kind);
      for (final sub in subs) {
        final raw = _ctrls[kind]![sub]!.text;
        final parsed = DecimalInputParser.parse(raw);
        if (raw.trim().isNotEmpty && parsed == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('يرجى تصحيح القيمة غير الصالحة في ($kind - $sub)'),
              backgroundColor: AppColors.statusDanger,
            ),
          );
          return;
        }
        final count = parsed ?? 0.0;
        final mult = _activeMultiplierFor(kind, sub);
        final total = (count * mult).round();
        _savedRawEntries.putIfAbsent(kind, () => {});
        if (raw.trim().isNotEmpty && total > 0) {
          _savedRawEntries[kind]![sub] = (
            rawInput: raw.trim(),
            multiplier: mult,
          );
        } else {
          _savedRawEntries[kind]!.remove(sub);
        }
        if (total > 0) {
          byKind[kind]![sub] = total;
          grandTotal += total;
          rows.add(
            ArmyHistoryRow(
              kind: kind,
              subtype: sub,
              count: count,
              multiplier: mult,
              total: total,
            ),
          );
        }
      }
    }

    final updatedTroops = CastleTroopInventory(
      infantryByTier: byKind['مشاة']!,
      archersByTier: byKind['رماة']!,
      cavalryByTier: byKind['فرسان']!,
      chariotsByTier: byKind['عربات']!,
    );
    await _prefs.saveArmyRawEntries(_savedRawEntries);
    await widget.onSave(updatedTroops);
    await _prefs.addArmyHistoryEntry(
      ArmyHistoryEntry(
        id: 'army_hist_${DateTime.now().millisecondsSinceEpoch}',
        recordedAtUtc: DateTime.now().toUtc(),
        grandTotal: grandTotal,
        rows: rows,
      ),
    );
    final updatedHist = await _prefs.getArmyHistory();
    if (mounted) setState(() => _history = updatedHist);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final fields = <KeyboardFieldEntry>[];
    for (final kind in _settings.kindOrder) {
      for (final sub in _settings.subtypesFor(kind)) {
        fields.add(
          KeyboardFieldEntry(
            focusNode: _focusNodes[kind]![sub]!,
            controller: _ctrls[kind]![sub]!,
            onCleared: () => setState(() {}),
          ),
        );
      }
    }
    fields.addAll([
      KeyboardFieldEntry(
        focusNode: _meteorSafeFocus,
        controller: _meteorSafeCtrl,
        onCleared: () => setState(() {}),
      ),
      KeyboardFieldEntry(
        focusNode: _meteorUnsafeFocus,
        controller: _meteorUnsafeCtrl,
        onCleared: () => setState(() {}),
      ),
    ]);

    final meteorSafe = DecimalInputParser.parse(_meteorSafeCtrl.text) ?? 0;
    final meteorUnsafe = DecimalInputParser.parse(_meteorUnsafeCtrl.text) ?? 0;
    final totalMeteor = meteorSafe + meteorUnsafe;
    final armorCapacityFromMeteor = (totalMeteor / 8).floor();
    final pendingConversions = PendingArmorService.instance
        .getForUser(widget.userId)
        .where((c) => c.status == ArmorConversionStatus.pending)
        .toList();
    final pendingUnits = pendingConversions.fold<int>(
      0,
      (sum, item) => sum + item.unitsCount,
    );

    return KeyboardAwareFormScope(
      fields: fields,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. الإعدادات وشريط الإجراءات في الأعلى
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  key: const Key('army_mode_detailed_chip'),
                  label: const Text('تفصيلي', style: TextStyle(fontSize: 12)),
                  selected: !_isTabularMode,
                  onSelected: (_) => setState(() => _isTabularMode = false),
                ),
                ChoiceChip(
                  key: const Key('army_mode_table_chip'),
                  label: const Text('جدول شامل', style: TextStyle(fontSize: 12)),
                  selected: _isTabularMode,
                  onSelected: (_) => setState(() => _isTabularMode = true),
                ),
                OutlinedButton.icon(
                  key: const Key('army_save_settings_btn'),
                  onPressed: _showSaveSettingsDialog,
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('إعدادات الإدخال', style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  key: const Key('army_history_btn'),
                  onPressed: _showHistorySheet,
                  icon: const Icon(Icons.history, size: 16),
                  label: const Text('السجل', style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  key: const Key('army_saved_presets_btn'),
                  onPressed: _showSavedPresetsSheet,
                  icon: const Icon(Icons.bookmarks_outlined, size: 16),
                  label: const Text('المحفوظة', style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  key: const Key('army_reset_btn'),
                  onPressed: _confirmReset,
                  icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: const Text('تصفير', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (_isTabularMode)
              _buildTabularArmyInput(context)
            else
              ..._settings.kindOrder.map((kind) {
              final subs = _settings.subtypesFor(kind);
              if (subs.isEmpty) return const SizedBox.shrink();
              var kindTotal = 0;
              for (final sub in subs) {
                final c = DecimalInputParser.parse(_ctrls[kind]![sub]!.text) ?? 0;
                kindTotal += (c * _activeMultiplierFor(kind, sub)).round();
              }
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return Card(
                key: Key('army_kind_card_$kind'),
                color: isDark ? AppColors.darkSurface : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isDark ? AppColors.darkBorder : const Color(0xFFE2E8F0),
                  ),
                ),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _iconForKind(kind),
                            size: 20,
                            color: AppColors.primaryBronze,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              kind,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBronze.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              '${formatNumberReadable(kindTotal)} جندي',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? AppColors.darkNumericText
                                    : AppColors.lightNumericText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final cols = constraints.maxWidth >= 700
                              ? 3
                              : (constraints.maxWidth >= 280 ? 2 : 1);
                          final spacing = 10.0;
                          final itemWidth =
                              (constraints.maxWidth - (spacing * (cols - 1))) /
                              cols;
                          return Wrap(
                            spacing: spacing,
                            runSpacing: 10,
                            children: subs.map((sub) {
                              final mult = _activeMultiplierFor(kind, sub);
                              final count =
                                  DecimalInputParser.parse(
                                    _ctrls[kind]![sub]!.text,
                                  ) ??
                                  0;
                              final entryTotal = (count * mult).round();
                              final isPair = sub == 'مدرع' || sub == 'مذهب';
                              return SizedBox(
                                width: isPair ? constraints.maxWidth : itemWidth,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            sub,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (_ctrls[kind]![sub]!
                                            .text
                                            .trim()
                                            .isNotEmpty)
                                          Text(
                                            formatNumberReadable(entryTotal),
                                            key: Key(
                                              'army_output_${kind}_$sub',
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? AppColors.darkNumericText
                                                  : AppColors.lightNumericText,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    if (sub == 'مدرع' || sub == 'مذهب') ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: UnifiedDecimalField(
                                              key: Key('army_field_${kind}_$sub'),
                                              controller: _ctrls[kind]![sub]!,
                                              focusNode: _focusNodes[kind]![sub],
                                              allowDecimal: false,
                                              labelText: '$sub مباشر',
                                              suffixIcon: PopupMenuButton<int>(
                                                key: Key('army_mult_btn_${kind}_$sub'),
                                                tooltip: 'اختيار المضاعف',
                                                onSelected: (selectedMult) {
                                                  setState(() {
                                                    _fieldMultipliers[kind]![sub] =
                                                        selectedMult;
                                                  });
                                                },
                                                itemBuilder: (_) => const [
                                                  PopupMenuItem(
                                                    value: 1,
                                                    child: Text('×1 (يدوي)'),
                                                  ),
                                                  PopupMenuItem(
                                                    value: 1000,
                                                    child: Text('×1,000'),
                                                  ),
                                                  PopupMenuItem(
                                                    value: 1000000,
                                                    child: Text('×1,000,000'),
                                                  ),
                                                ],
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 8,
                                                  ),
                                                  child: Text(
                                                    _shortMultLabel(mult),
                                                    style: const TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.bold,
                                                      color: AppColors.lightNumericText,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              onValidChanged: (_) => setState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: UnifiedDecimalField(
                                              key: Key('army_bag_field_${kind}_$sub'),
                                              controller: _bagCtrls[kind]![sub]!,
                                              allowDecimal: false,
                                              labelText: '$sub مخزن',
                                              onValidChanged: (_) => setState(() {}),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ] else
                                      UnifiedDecimalField(
                                        key: Key('army_field_${kind}_$sub'),
                                        controller: _ctrls[kind]![sub]!,
                                        focusNode: _focusNodes[kind]![sub],
                                        allowDecimal: false,
                                        suffixIcon: PopupMenuButton<int>(
                                          key: Key('army_mult_btn_${kind}_$sub'),
                                          tooltip: 'اختيار المضاعف',
                                          onSelected: (selectedMult) {
                                            setState(() {
                                              _fieldMultipliers[kind]![sub] =
                                                  selectedMult;
                                            });
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(
                                              value: 1,
                                              child: Text('×1 (يدوي)'),
                                            ),
                                            PopupMenuItem(
                                              value: 1000,
                                              child: Text('×1,000'),
                                            ),
                                            PopupMenuItem(
                                              value: 1000000,
                                              child: Text('×1,000,000'),
                                            ),
                                          ],
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 10,
                                            ),
                                            child: Text(
                                              _shortMultLabel(mult),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.lightNumericText,
                                              ),
                                            ),
                                          ),
                                        ),
                                        onValidChanged: (_) => setState(() {}),
                                      ),
                                  ],
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),

            Card(
              key: const Key('army_meteor_card'),
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome_outlined,
                          size: 20,
                          color: AppColors.lightPrimary,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'النيزك والتدريع (منفصل عن إجمالي الجيش الفعلي)',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 320 ? 2 : 1;
                        final spacing = 10.0;
                        final itemWidth =
                            (constraints.maxWidth - (spacing * (cols - 1))) /
                            cols;
                        return Wrap(
                          spacing: spacing,
                          runSpacing: 10,
                          children: [
                            SizedBox(
                              width: itemWidth,
                              child: UnifiedDecimalField(
                                key: const Key('meteor_safe_field'),
                                controller: _meteorSafeCtrl,
                                focusNode: _meteorSafeFocus,
                                labelText: 'نيزك آمن (Safe)',
                                onValidChanged: (v) {
                                  setState(() {});
                                  widget.onMeteorChanged?.call(
                                    v ?? 0,
                                    meteorUnsafe,
                                  );
                                },
                              ),
                            ),
                            SizedBox(
                              width: itemWidth,
                              child: UnifiedDecimalField(
                                key: const Key('meteor_unsafe_field'),
                                controller: _meteorUnsafeCtrl,
                                focusNode: _meteorUnsafeFocus,
                                labelText: 'نيزك غير آمن (Unsafe)',
                                onValidChanged: (v) {
                                  setState(() {});
                                  widget.onMeteorChanged?.call(
                                    meteorSafe,
                                    v ?? 0,
                                  );
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          key: const Key('meteor_armor_capacity_chip'),
                          label: Text(
                            'قدرة تدريع خارق 12 (÷ 8): ${formatNumberReadable(armorCapacityFromMeteor)} وحدة',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Chip(
                          key: const Key('pending_armor_badge'),
                          backgroundColor: pendingUnits > 0
                              ? AppColors.statusWarning.withValues(alpha: 0.16)
                              : null,
                          label: Text(
                            'تدريع معلق: ${formatNumberReadable(pendingUnits)} وحدة (${pendingConversions.length} طلب)',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('army_convert_armored_btn'),
                      onPressed: _showArmoredConversionDialog,
                      icon: const Icon(Icons.swap_horiz, size: 18),
                      label: const Text('تحويل خارق 12 إلى مدرع (8 مليون نيازك / مليون)'),
                    ),
                    if (pendingConversions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ...pendingConversions.map(
                        (c) => Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.statusWarning.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${c.troopType}: ${DecimalInputParser.formatWithSeparators(c.unitsCount)} وحدة (نيزك مخصوم: ${DecimalInputParser.formatWithSeparators(c.meteorSpent)})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                key: Key('armor_conv_approve_${c.id}'),
                                onPressed: () {
                                  PendingArmorService.instance.approveConversion(
                                    conversionId: c.id,
                                    onApplyTroops: (kind, units) {
                                      final currentX12 =
                                          ((DecimalInputParser.parse(
                                                      _ctrls[kind]!['خارق 12']!.text,
                                                    ) ??
                                                    0) *
                                                _activeMultiplierFor(kind, 'خارق 12'))
                                              .round();
                                      final currentArmored =
                                          ((DecimalInputParser.parse(
                                                      _ctrls[kind]!['مدرع']!.text,
                                                    ) ??
                                                    0) *
                                                _activeMultiplierFor(kind, 'مدرع'))
                                              .round();
                                      setState(() {
                                        _fieldMultipliers[kind]!['خارق 12'] = 1;
                                        _ctrls[kind]!['خارق 12']!.text =
                                            '${(currentX12 - units).clamp(0, currentX12)}';
                                        _fieldMultipliers[kind]!['مدرع'] = 1;
                                        _ctrls[kind]!['مدرع']!.text =
                                            '${currentArmored + units}';
                                      });
                                    },
                                  );
                                },
                                child: const Text(
                                  'تأكيد الاكتمال',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('save_army_btn'),
              onPressed: widget.isSaving ? null : _handleSaveArmy,
              icon: widget.isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: const Text('حفظ بيانات الجيش'),
            ),
            const SizedBox(height: 16),

            // الملخص الإجمالي في الأسفل
            const CompactSectionHeader(
              title: 'ملخص وإجمالي الجيش الفعلي',
              subtitle: 'يشمل الجيش الفعلي داخل القلعة فقط دون احتساب المخزن في الحقيبة',
            ),
            _buildLiveArmySummaryTable(),
            if (widget.footer != null) ...[
              const SizedBox(height: 12),
              widget.footer!,
            ],
          ],
        ),
      ),
    );
  }

  void _deductMeteorOnce(double requiredMeteor) {
    if (requiredMeteor <= 0) return;
    var remaining = requiredMeteor;
    final unsafeVal = DecimalInputParser.parse(_meteorUnsafeCtrl.text) ?? 0;
    if (unsafeVal > 0) {
      final take = remaining <= unsafeVal ? remaining : unsafeVal;
      final nextUnsafe = unsafeVal - take;
      _meteorUnsafeCtrl.text =
          nextUnsafe > 0 ? DecimalInputParser.formatWithSeparators(nextUnsafe) : '0';
      remaining -= take;
    }
    if (remaining > 0) {
      final safeVal = DecimalInputParser.parse(_meteorSafeCtrl.text) ?? 0;
      if (safeVal > 0) {
        final take = remaining <= safeVal ? remaining : safeVal;
        final nextSafe = safeVal - take;
        _meteorSafeCtrl.text =
            nextSafe > 0 ? DecimalInputParser.formatWithSeparators(nextSafe) : '0';
      }
    }
  }

  Future<void> _showArmoredConversionDialog() async {
    var selectedKind = kApprovedArmyKinds.first;
    final unitsCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final units = int.tryParse(unitsCtrl.text.trim()) ?? 0;
          final requiredMeteor = units * 8;
          final currentX12 =
              ((DecimalInputParser.parse(_ctrls[selectedKind]!['خارق 12']!.text) ??
                          0) *
                      _activeMultiplierFor(selectedKind, 'خارق 12'))
                  .round();
          final reservedX12 = PendingArmorService.instance.reservedUnitsFor(
            widget.userId,
            selectedKind,
          );
          final availableUnreserved = (currentX12 - reservedX12).clamp(0, currentX12);
          final hasEnoughX12 = units > 0 && availableUnreserved >= units;

          return AlertDialog(
            title: const Text('تحويل خارق 12 إلى مدرع'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('armor_conv_kind_dd'),
                    initialValue: selectedKind,
                    decoration: const InputDecoration(
                      labelText: 'نوع الجيش',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: kApprovedArmyKinds
                        .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlg(() => selectedKind = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'المتوفر من خارق 12 ($selectedKind): ${DecimalInputParser.formatWithSeparators(currentX12)} | المحجوز: ${DecimalInputParser.formatWithSeparators(reservedX12)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('armor_conv_units_field'),
                    controller: unitsCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDlg(() {}),
                    decoration: const InputDecoration(
                      labelText: 'العدد المطلوب تحويله',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'النيازك المطلوبة (8M / 1M): ${DecimalInputParser.formatWithSeparators(requiredMeteor)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (units > 0 && !hasEnoughX12)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'العدد يتجاوز المتاح غير المحجوز من خارق 12 لهذا النوع.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.statusDanger,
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
                key: const Key('armor_conv_confirm_btn'),
                onPressed: hasEnoughX12
                    ? () {
                        PendingArmorService.instance.startPendingConversion(
                          userId: widget.userId,
                          troopType: selectedKind,
                          unitsCount: units,
                          meteorCost: requiredMeteor.toDouble(),
                          speedupHoursCost: 0,
                          availableSuper12: currentX12,
                          onDeductResources: (meteorCost, _) {
                            _deductMeteorOnce(meteorCost);
                          },
                        );
                        setState(() {});
                        Navigator.pop(ctx);
                      }
                    : null,
                child: const Text('بدء التدريع المعلق'),
              ),
            ],
          );
        },
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => unitsCtrl.dispose());
  }

  Widget _buildLiveArmySummaryTable() {
    final rows = <List<String>>[];
    var grandTotal = 0;
    for (final kind in _settings.kindOrder) {
      final subs = _settings.subtypesFor(kind);
      if (subs.isEmpty) continue;
      var kindTotal = 0;
      var hasAny = false;
      for (final sub in subs) {
        final txt = _ctrls[kind]![sub]!.text.trim();
        if (txt.isNotEmpty) hasAny = true;
        final c = DecimalInputParser.parse(txt) ?? 0;
        kindTotal += (c * _activeMultiplierFor(kind, sub)).round();
      }
      grandTotal += kindTotal;
      rows.add([
        kind,
        hasAny ? DecimalInputParser.formatWithSeparators(kindTotal) : '—',
      ]);
    }
    rows.add([
      'الإجمالي الكلي',
      grandTotal > 0 ? DecimalInputParser.formatWithSeparators(grandTotal) : '—',
    ]);

    return CompactSummaryTable(
      headers: const ['نوع الجيش', 'العدد الإجمالي'],
      rows: rows,
      highlightLastRow: true,
    );
  }

  Widget _buildTabularArmyInput(BuildContext context) {
    final visibleKinds = _settings.kindOrder
        .where((k) => _settings.subtypesFor(k).isNotEmpty)
        .toList();
    if (visibleKinds.isEmpty) {
      return const AppStateView(
        state: AppViewState.empty,
        title: 'لا توجد أنواع جيش ظاهرة',
        message: 'استخدم إعدادات الإدخال لإظهار أنواع الجيش المطلوبة.',
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final headerBg =
        isDark ? AppColors.darkSurfaceSubtle : AppColors.lightSurfaceSubtle;

    return Container(
      key: const Key('army_tabular_view'),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(headerBg),
          columnSpacing: 14,
          horizontalMargin: 12,
          columns: [
            const DataColumn(label: Text('الرتبة')),
            for (final kind in visibleKinds) DataColumn(label: Text(kind)),
          ],
          rows: kApprovedArmySubtypes.map((sub) {
            final anyVisible = visibleKinds.any(
              (k) => _settings.subtypesFor(k).contains(sub),
            );
            if (!anyVisible) return null;
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    sub,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final kind in visibleKinds)
                  DataCell(
                    _settings.subtypesFor(kind).contains(sub)
                        ? SizedBox(
                            width: 120,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: UnifiedDecimalField(
                                controller: _ctrls[kind]![sub]!,
                                focusNode: _focusNodes[kind]![sub],
                                allowDecimal: false,
                                onValidChanged: (_) => setState(() {}),
                              ),
                            ),
                          )
                        : const Text('—'),
                  ),
              ],
            );
          }).whereType<DataRow>().toList(),
        ),
      ),
    );
  }
}
