import '../../core/widgets/unified_arabic_number.dart';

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
  final Map<String, dynamic> stored;
  final Future<void> Function(CastleTroopInventory, Map<String, dynamic>)?
  onSaveWithStored;
  final CastleTroopInventory troops;
  final Future<void> Function(CastleTroopInventory updatedTroops) onSave;
  final bool isSaving;
  final String userId;
  final int kingdomNumber;
  final double initialMeteorSafe;
  final double initialMeteorUnsafe;
  final void Function(double safeMeteor, double unsafeMeteor)? onMeteorChanged;
  final Future<void> Function(double safeMeteor, double unsafeMeteor)?
  onCommitMeteor;
  final Widget? footer;

  const PlayerArmySection({
    super.key,
    required this.troops,
    this.stored = const {},
    this.onSaveWithStored,
    required this.onSave,
    this.isSaving = false,
    this.userId = 'current_player',
    this.kingdomNumber = 0,
    this.initialMeteorSafe = 0,
    this.initialMeteorUnsafe = 0,
    this.onMeteorChanged,
    this.onCommitMeteor,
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
  Map<String, Map<String, ({String rawInput, int multiplier})>>
  _savedRawEntries = {};
  int _defaultMultiplier = 1;
  bool _isTabularMode = true; // الجدول الشامل فقط وفق مراجعة المستخدم
  String _totalScope = 'castle'; // 'castle' | 'castle_storage' | 'all'
  final List<({String id, String category, String kind, int count})> _storageEntries = [];
  final List<({String id, String kind, String rank, int count})> _tentEntries = [];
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
      for (final sub in kAllArmySubtypes) {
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
    if (oldWidget.initialMeteorSafe != widget.initialMeteorSafe) {
      _meteorSafeCtrl.text = widget.initialMeteorSafe > 0
          ? widget.initialMeteorSafe.toStringAsFixed(0)
          : '';
    }
    if (oldWidget.initialMeteorUnsafe != widget.initialMeteorUnsafe) {
      _meteorUnsafeCtrl.text = widget.initialMeteorUnsafe > 0
          ? widget.initialMeteorUnsafe.toStringAsFixed(0)
          : '';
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
    await PendingArmorService.instance.loadForScope(
      userId: widget.userId,
      kingdomNumber: widget.kingdomNumber > 0 ? widget.kingdomNumber : null,
      forceReload: true,
    );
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

  static const _aliases = {
    'مذهب': 'golden',
    'مدرع': 'armored',
    'خارق 12': 'super12',
    'خارق 11': 'super11',
    'عادي 12': 't12',
    'عادي 11': 't11',
    'عادي 10': 't10',
    'عادي 9': 't9',
    'عادي 8': 't8',
    'عادي 7': 't7',
    'عادي 6': 't6',
    'عادي 5': 't5',
    'عادي 4': 't4',
    'عادي 3': 't3',
    'عادي 2': 't2',
    'عادي 1': 't1',
  };
  String _storageTier(String kind, String sub) {
    final map = _tierMapForKind(kind);
    final alias = _aliases[sub];
    return alias != null && !map.containsKey(sub) && map.containsKey(alias)
        ? alias
        : sub;
  }

  Map<String, int> _preserved(String kind, Iterable<String> subs) {
    final copy = Map<String, int>.from(_tierMapForKind(kind));
    for (final sub in subs) {
      copy.remove(_storageTier(kind, sub));
    }
    return copy;
  }

  int _otherTotal(String kind, Iterable<String> subs) => _preserved(kind, subs)
      .entries
      .where((e) => !e.key.contains('مخزن') && !e.key.contains('stored'))
      .fold(0, (sum, e) => sum + e.value);
  void _populateFromTroops() {
    for (final kind in kApprovedArmyKinds) {
      for (final sub in ['مدرع', 'مذهب']) {
        final v = widget.stored['$kind/$sub'];
        _bagCtrls[kind]![sub]!.text = v?.toString() ?? '';
      }
    }
    for (final kind in kApprovedArmyKinds) {
      final map = _tierMapForKind(kind);
      for (final sub in kAllArmySubtypes) {
        final tier = _storageTier(kind, sub);
        final rawTotal = map[tier] ?? 0;
        final saved = _savedRawEntries[kind]?[sub];
        if (map.containsKey(tier) &&
            saved != null &&
            saved.rawInput.trim().isNotEmpty) {
          final parsedSaved = DecimalInputParser.parse(saved.rawInput) ?? 0.0;
          if ((parsedSaved * saved.multiplier).round() == rawTotal) {
            _ctrls[kind]![sub]!.text = saved.rawInput;
            _fieldMultipliers[kind]![sub] = saved.multiplier;
            continue;
          }
        }
        if (map.containsKey(tier)) {
          // بيانات قديمة بدون rawInput محفوظ: تعرض كما هي بمضاعف ×1 دون تخمين أو فقدان
          _ctrls[kind]![sub]!.text = rawTotal.toString();
          _fieldMultipliers[kind]![sub] = 1;
        } else {
          _ctrls[kind]![sub]!.clear();
          final settingMult = _settings.multiplierFor(kind, sub);
          _fieldMultipliers[kind]![sub] = settingMult != 1
              ? settingMult
              : _defaultMultiplier;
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
                                padding: const EdgeInsets.fromLTRB(40, 0, 8, 8),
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
                          _fieldMultipliers[k]![s] = updatedSettings
                              .multiplierFor(k, s);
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
      for (final k in kApprovedArmyKinds) k: {..._tierMapForKind(k)},
    };
    final rows = <ArmyHistoryRow>[];
    var grandTotal = 0;

    for (final kind in _settings.kindOrder) {
      final subs = _settings.subtypesFor(kind);
      byKind[kind] = _preserved(kind, subs);
      grandTotal += _otherTotal(kind, subs);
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
        if (raw.trim().isNotEmpty) {
          _savedRawEntries[kind]![sub] = (
            rawInput: raw.trim(),
            multiplier: mult,
          );
        } else {
          _savedRawEntries[kind]!.remove(sub);
        }
        if (parsed != null) {
          byKind[kind]![_storageTier(kind, sub)] = total;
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

    for (final kind in _settings.kindOrder) {
      final reserved = PendingArmorService.instance.reservedUnitsFor(
        widget.userId,
        kind,
        kingdomNumber: widget.kingdomNumber > 0 ? widget.kingdomNumber : null,
      );
      final currentX12 = byKind[kind]?[_storageTier(kind, 'خارق 12')] ?? 0;
      if (reserved > 0 && currentX12 < reserved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'لا يمكن خفض خارق 12 ($kind) أقل من الكمية المحجوزة للتدريع المعلق (${DecimalInputParser.formatWithSeparators(reserved)}).',
            ),
            backgroundColor: AppColors.statusDanger,
          ),
        );
        return;
      }
    }

    final updatedTroops = CastleTroopInventory(
      infantryByTier: byKind['مشاة']!,
      archersByTier: byKind['رماة']!,
      cavalryByTier: byKind['فرسان']!,
      chariotsByTier: byKind['عربات']!,
    );
    final stored = {...widget.stored};
    for (final k in kApprovedArmyKinds) {
      for (final sub in ['مدرع', 'مذهب']) {
        final raw = _bagCtrls[k]![sub]!.text;
        if (raw.isEmpty) {
          stored.remove('$k/$sub');
          continue;
        }
        final value = int.tryParse(raw);
        if (value == null || value < 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('أدخل عددًا صحيحًا للمخزن')),
          );
          return;
        }
        stored['$k/$sub'] = value;
      }
    }
    if (widget.onSaveWithStored == null) {
      await widget.onSave(updatedTroops);
    } else {
      await widget.onSaveWithStored!(updatedTroops, stored);
    }
    await _prefs.saveArmyRawEntries(_savedRawEntries);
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
        .getForUser(
          widget.userId,
          kingdomNumber: widget.kingdomNumber > 0 ? widget.kingdomNumber : null,
        )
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
            // 1. الإعدادات وشريط الإجراءات في الأعلى (الجدول الشامل فقط)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const Key('army_save_settings_btn'),
                  onPressed: _showSaveSettingsDialog,
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text(
                    'إعدادات الإدخال',
                    style: TextStyle(fontSize: 12),
                  ),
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
                  label: const Text('التصفير', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 10),

            _buildTabularArmyInput(context),
            const SizedBox(height: 12),
            // قسم المخزن المستقل (مذهب / مدرع)
            _buildStorageSection(),
            const SizedBox(height: 10),
            // قسم الخيم المستقل (المصابون / قيد العلاج)
            _buildTentsSection(),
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

            // الملخص الإجمالي ونطاق الاحتساب
            const CompactSectionHeader(
              title: 'ملخص الجيش',
            ),
            _buildArmyTotalScopeBar(),
            const SizedBox(height: 8),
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

  Widget _buildStorageSection() {
    return Card(
      key: const Key('army_storage_section'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.inventory_2_outlined, size: 17, color: AppColors.lightPrimary),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('المخزن', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
                OutlinedButton.icon(
                  key: const Key('army_storage_add_btn'),
                  onPressed: _showAddStorageDialog,
                  icon: const Icon(Icons.add, size: 15),
                  label: const Text('إضافة نوع جيش', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
            if (_storageEntries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('لا توجد قوات مسجلة في المخزن.', style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary)),
              )
            else
              ..._storageEntries.map((item) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('\ – ', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            DecimalInputParser.formatWithSeparators(item.count.toDouble(), maxDecimals: 0),
                            style: AppTheme.numericStyle(context, fontSize: 12.5),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 17),
                          onPressed: () => setState(() => _storageEntries.removeWhere((e) => e.id == item.id)),
                        ),
                      ],
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildTentsSection() {
    return Card(
      key: const Key('army_tents_section'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.local_hospital_outlined, size: 17, color: AppColors.lightPrimary),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('الخيم', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
                OutlinedButton.icon(
                  key: const Key('army_tents_add_btn'),
                  onPressed: _showAddTentDialog,
                  icon: const Icon(Icons.add, size: 15),
                  label: const Text('إضافة نوع جيش', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
            if (_tentEntries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('لا توجد قوات مسجلة في الخيم.', style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary)),
              )
            else
              ..._tentEntries.map((item) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('\ – ', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            DecimalInputParser.formatWithSeparators(item.count.toDouble(), maxDecimals: 0),
                            style: AppTheme.numericStyle(context, fontSize: 12.5),
                          ),
                        ),
                        IconButton(
                          tooltip: 'علاج ونقل للقلعة',
                          icon: const Icon(Icons.healing_outlined, size: 17),
                          onPressed: () => _healAndMoveFromTent(item),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 17),
                          onPressed: () => setState(() => _tentEntries.removeWhere((e) => e.id == item.id)),
                        ),
                      ],
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildArmyTotalScopeBar() {
    final storageSum = _storageEntries.fold<int>(0, (s, e) => s + e.count);
    final tentsSum = _tentEntries.fold<int>(0, (s, e) => s + e.count);
    int castleSum = 0;
    for (final kind in _settings.kindOrder) {
      for (final sub in _settings.subtypesFor(kind)) {
        final v = DecimalInputParser.parse(_ctrls[kind]![sub]!.text) ?? 0;
        castleSum += (v * _activeMultiplierFor(kind, sub)).round();
      }
    }
    final scopeTotal = switch (_totalScope) {
      'castle_storage' => castleSum + storageSum,
      'all' => castleSum + storageSum + tentsSum,
      _ => castleSum,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            ChoiceChip(
              key: const Key('army_scope_castle'),
              label: const Text('القلعة فقط', style: TextStyle(fontSize: 11.5)),
              selected: _totalScope == 'castle',
              onSelected: (_) => setState(() => _totalScope = 'castle'),
            ),
            ChoiceChip(
              key: const Key('army_scope_castle_storage'),
              label: const Text('القلعة والمخزن', style: TextStyle(fontSize: 11.5)),
              selected: _totalScope == 'castle_storage',
              onSelected: (_) => setState(() => _totalScope = 'castle_storage'),
            ),
            ChoiceChip(
              key: const Key('army_scope_all'),
              label: const Text('القلعة والمخزن والخيم', style: TextStyle(fontSize: 11.5)),
              selected: _totalScope == 'all',
              onSelected: (_) => setState(() => _totalScope = 'all'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'إجمالي النطاق المختار: ',
          key: const Key('army_scoped_total_text'),
          style: AppTheme.numericStyle(context, fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Future<void> _showAddStorageDialog() async {
    String category = 'مذهب';
    String kind = 'مشاة';
    int mult = 1000000;
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إضافة للمخزن', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'الفئة', isDense: true),
                items: const [
                  DropdownMenuItem(value: 'مذهب', child: Text('مذهب')),
                  DropdownMenuItem(value: 'مدرع', child: Text('مدرع')),
                ],
                onChanged: (v) => setDlg(() => category = v ?? category),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'نوع الجيش', isDense: true),
                items: kApprovedArmyKinds.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                onChanged: (v) => setDlg(() => kind = v ?? kind),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: ctrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [SingleDecimalTextInputFormatter()],
                        decoration: const InputDecoration(labelText: 'العدد', isDense: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<int>(
                    value: mult,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('×1')),
                      DropdownMenuItem(value: 1000, child: Text('×1,000')),
                      DropdownMenuItem(value: 1000000, child: Text('×1,000,000')),
                    ],
                    onChanged: (v) => setDlg(() => mult = v ?? mult),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final val = DecimalInputParser.parse(ctrl.text);
                if (val == null || val <= 0) return;
                final finalCount = (val * mult).round();
                final id = '\_';
                setState(() {
                  _storageEntries.removeWhere((e) => e.id == id);
                  _storageEntries.add((id: id, category: category, kind: kind, count: finalCount));
                });
                Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddTentDialog() async {
    String kind = 'مشاة';
    String rank = 'مذهب';
    int mult = 1000000;
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إضافة للخيم', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'نوع الجيش', isDense: true),
                items: kApprovedArmyKinds.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                onChanged: (v) => setDlg(() => kind = v ?? kind),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: rank,
                decoration: const InputDecoration(labelText: 'الرتبة / الفئة', isDense: true),
                items: kApprovedArmySubtypes.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                onChanged: (v) => setDlg(() => rank = v ?? rank),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: ctrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [SingleDecimalTextInputFormatter()],
                        decoration: const InputDecoration(labelText: 'العدد', isDense: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<int>(
                    value: mult,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('×1')),
                      DropdownMenuItem(value: 1000, child: Text('×1,000')),
                      DropdownMenuItem(value: 1000000, child: Text('×1,000,000')),
                    ],
                    onChanged: (v) => setDlg(() => mult = v ?? mult),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final val = DecimalInputParser.parse(ctrl.text);
                if (val == null || val <= 0) return;
                final finalCount = (val * mult).round();
                final id = '\_';
                setState(() {
                  _tentEntries.removeWhere((e) => e.id == id);
                  _tentEntries.add((id: id, kind: kind, rank: rank, count: finalCount));
                });
                Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _healAndMoveFromTent(({String id, String kind, String rank, int count}) item) async {
    final ctrl = TextEditingController();
    final healed = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('علاج ونقل إلى القلعة (\ – \)', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        content: Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            inputFormatters: [SingleDecimalTextInputFormatter(allowDecimal: false)],
            decoration: const InputDecoration(labelText: 'العدد المعالج', isDense: true),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final v = DecimalInputParser.parse(ctrl.text)?.round() ?? 0;
              if (v <= 0 || v > item.count) return;
              Navigator.pop(ctx, v);
            },
            child: const Text('تأكيد النقل'),
          ),
        ],
      ),
    );
    if (healed == null || !mounted) return;
    // نقل ذري (Atomic): يُنقص من الخيم ويُضاف للقلعة بنفس اللحظة دون ازدواج
    setState(() {
      final rem = item.count - healed;
      _tentEntries.removeWhere((e) => e.id == item.id);
      if (rem > 0) {
        _tentEntries.add((id: item.id, kind: item.kind, rank: item.rank, count: rem));
      }
      final targetCtrl = _ctrls[item.kind]?[item.rank];
      if (targetCtrl != null) {
        final cur = (DecimalInputParser.parse(targetCtrl.text) ?? 0) * _activeMultiplierFor(item.kind, item.rank);
        final nextTotal = cur.round() + healed;
        targetCtrl.text = DecimalInputParser.formatWithSeparators(nextTotal.toDouble(), maxDecimals: 0);
      }
    });
  }

  void _deductMeteorOnce(double requiredMeteor) {
    if (requiredMeteor <= 0) return;
    var remaining = requiredMeteor;
    final unsafeVal = DecimalInputParser.parse(_meteorUnsafeCtrl.text) ?? 0;
    if (unsafeVal > 0) {
      final take = remaining <= unsafeVal ? remaining : unsafeVal;
      final nextUnsafe = unsafeVal - take;
      _meteorUnsafeCtrl.text = nextUnsafe > 0
          ? DecimalInputParser.formatWithSeparators(nextUnsafe)
          : '0';
      remaining -= take;
    }
    if (remaining > 0) {
      final safeVal = DecimalInputParser.parse(_meteorSafeCtrl.text) ?? 0;
      if (safeVal > 0) {
        final take = remaining <= safeVal ? remaining : safeVal;
        final nextSafe = safeVal - take;
        _meteorSafeCtrl.text = nextSafe > 0
            ? DecimalInputParser.formatWithSeparators(nextSafe)
            : '0';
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
          final requiredMeteor = units * 8.0;
          final currentX12 =
              ((DecimalInputParser.parse(
                            _ctrls[selectedKind]!['خارق 12']!.text,
                          ) ??
                          0) *
                      _activeMultiplierFor(selectedKind, 'خارق 12'))
                  .round();
          final reservedX12 = PendingArmorService.instance.reservedUnitsFor(
            widget.userId,
            selectedKind,
            kingdomNumber: widget.kingdomNumber > 0
                ? widget.kingdomNumber
                : null,
          );
          final availableUnreserved = (currentX12 - reservedX12).clamp(
            0,
            currentX12,
          );
          final hasEnoughX12 = units > 0 && availableUnreserved >= units;
          final availableMeteorSafe =
              DecimalInputParser.parse(_meteorSafeCtrl.text) ?? 0;
          final availableMeteorUnsafe =
              DecimalInputParser.parse(_meteorUnsafeCtrl.text) ?? 0;
          final totalMeteorAvailable =
              availableMeteorSafe + availableMeteorUnsafe;
          final hasEnoughMeteor =
              units > 0 && totalMeteorAvailable >= requiredMeteor;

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
                  const SizedBox(height: 4),
                  Text(
                    'النيزك المتاح: ${DecimalInputParser.formatWithSeparators(totalMeteorAvailable)}',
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
                  if (units > 0 && !hasEnoughMeteor)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'رصيد النيزك غير كافٍ: المطلوب ${DecimalInputParser.formatWithSeparators(requiredMeteor)} والمتاح ${DecimalInputParser.formatWithSeparators(totalMeteorAvailable)}.',
                        style: const TextStyle(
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
                onPressed: (hasEnoughX12 && hasEnoughMeteor)
                    ? () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final nav = Navigator.of(ctx);
                        final prevSafeText = _meteorSafeCtrl.text;
                        final prevUnsafeText = _meteorUnsafeCtrl.text;
                        final opKey =
                            'armor_${widget.userId}_${widget.kingdomNumber}_${selectedKind}_${units}_${DateTime.now().microsecondsSinceEpoch}';
                        try {
                          await PendingArmorService.instance
                              .startPendingConversionAtomic(
                                userId: widget.userId,
                                kingdomNumber: widget.kingdomNumber,
                                troopType: selectedKind,
                                unitsCount: units,
                                meteorCost: requiredMeteor,
                                speedupHoursCost: 0,
                                availableSuper12: currentX12,
                                availableMeteor: totalMeteorAvailable,
                                idempotencyKey: opKey,
                                onCommitDeduction: () async {
                                  _deductMeteorOnce(requiredMeteor);
                                  final nextSafe =
                                      DecimalInputParser.parse(
                                        _meteorSafeCtrl.text,
                                      ) ??
                                      0;
                                  final nextUnsafe =
                                      DecimalInputParser.parse(
                                        _meteorUnsafeCtrl.text,
                                      ) ??
                                      0;
                                  widget.onMeteorChanged?.call(
                                    nextSafe,
                                    nextUnsafe,
                                  );
                                  await widget.onCommitMeteor?.call(
                                    nextSafe,
                                    nextUnsafe,
                                  );
                                },
                                onRollbackDeduction: () async {
                                  _meteorSafeCtrl.text = prevSafeText;
                                  _meteorUnsafeCtrl.text = prevUnsafeText;
                                  final prevSafe =
                                      DecimalInputParser.parse(prevSafeText) ??
                                      0;
                                  final prevUnsafe =
                                      DecimalInputParser.parse(
                                        prevUnsafeText,
                                      ) ??
                                      0;
                                  widget.onMeteorChanged?.call(
                                    prevSafe,
                                    prevUnsafe,
                                  );
                                },
                              );
                          if (mounted) setState(() {});
                          if (nav.mounted) nav.pop();
                        } catch (e) {
                          if (mounted) setState(() {});
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('$e'),
                              backgroundColor: AppColors.statusDanger,
                            ),
                          );
                        }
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
      var kindTotal = _otherTotal(kind, subs);
      var hasAny = kindTotal > 0;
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
      rows.any((r) => r.last != '—')
          ? DecimalInputParser.formatWithSeparators(grandTotal)
          : '—',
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
    final headerBg = isDark
        ? AppColors.darkSurfaceSubtle
        : AppColors.lightSurfaceSubtle;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useFullWidth = visibleKinds.length <= 2;
        final visibleSubs = kApprovedArmySubtypes
            .where(
              (sub) => visibleKinds.any(
                (k) => _settings.subtypesFor(k).contains(sub),
              ),
            )
            .toList();

        Widget buildCellInput(String kind, String sub) {
          if (!_settings.subtypesFor(kind).contains(sub)) {
            return const Center(child: Text('—'));
          }
          final mult = _activeMultiplierFor(kind, sub);
          return UnifiedDecimalField(
            controller: _ctrls[kind]![sub]!,
            focusNode: _focusNodes[kind]![sub],
            allowDecimal: false,
            suffixIcon: PopupMenuButton<int>(
              tooltip: 'اختيار المضاعف',
              onSelected: (selectedMult) {
                setState(() {
                  _fieldMultipliers[kind]![sub] = selectedMult;
                });
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 1, child: Text('×1 (يدوي)')),
                PopupMenuItem(value: 1000, child: Text('×1,000')),
                PopupMenuItem(value: 1000000, child: Text('×1,000,000')),
              ],
              child: Container(
                margin: const EdgeInsets.all(3),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: border),
                ),
                child: Text(
                  _shortMultLabel(mult),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.darkNumericText
                        : AppColors.lightNumericText,
                  ),
                ),
              ),
            ),
            onValidChanged: (_) => setState(() {}),
          );
        }

        if (useFullWidth) {
          return Container(
            key: const Key('army_tabular_view'),
            width: constraints.maxWidth,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Table(
              columnWidths: {
                0: const FlexColumnWidth(0.9),
                for (var i = 0; i < visibleKinds.length; i++)
                  i + 1: const FlexColumnWidth(1.5),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  decoration: BoxDecoration(color: headerBg),
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        'الرتبة',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final kind in visibleKinds)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          kind,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final sub in visibleSubs)
                  TableRow(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: border)),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Text(
                          sub,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      for (final kind in visibleKinds)
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: buildCellInput(kind, sub),
                        ),
                    ],
                  ),
              ],
            ),
          );
        }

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
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowColor: WidgetStatePropertyAll(headerBg),
                columnSpacing: 14,
                horizontalMargin: 12,
                columns: [
                  const DataColumn(label: Text('الرتبة')),
                  for (final kind in visibleKinds) DataColumn(label: Text(kind)),
                ],
                rows: visibleSubs
                    .map(
                      (sub) => DataRow(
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
                              SizedBox(
                                width: 130,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: buildCellInput(kind, sub),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        );
      },
    );
  }
}
