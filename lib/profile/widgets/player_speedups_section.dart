import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_form_fields.dart';
import '../../theme.dart';
import '../models/player_profile_preferences.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_preferences_service.dart';

/// قسم التسريعات الموحد (المرحلة الثالثة — قسمان فقط بدون سحب جانبي):
/// 1. التسريعات الأساسية: جدول واحد (الفئة | الحرة | التدريب | العلاج)
///    مع مضاعف مستقل لكل (نوع × فئة) يظهر أثناء التحرير فقط، وإجماليات أسفل كل عمود وإجماليات مركبة.
/// 2. صناديق التسريعات وأحجار المجد للعلاج (+ فئات العلاج الخاصة المعزولة تماماً).
class PlayerSpeedupsSection extends StatefulWidget {
  final DetailedSpeedupStock stock;
  final Future<void> Function(DetailedSpeedupStock updatedStock) onSave;
  final bool isSaving;
  final Widget? footer;

  const PlayerSpeedupsSection({
    super.key,
    required this.stock,
    required this.onSave,
    this.isSaving = false,
    this.footer,
  });

  @override
  State<PlayerSpeedupsSection> createState() => _PlayerSpeedupsSectionState();
}

class _PlayerSpeedupsSectionState extends State<PlayerSpeedupsSection> {
  final _prefs = PlayerProfilePreferencesService.instance;

  static const List<String> _basicTypes = ['universal', 'training', 'healing'];
  static const Map<String, String> _basicTypeLabels = {
    'universal': 'الحرة',
    'training': 'التدريب',
    'healing': 'العلاج',
  };
  static const Map<String, String> _tierShortLtr = {
    'm1': 'دقيقة',
    'm5': '5 دقائق',
    'm15': '15 دقيقة',
    'm30': '30 دقيقة',
    'h1': 'ساعة',
    'h2': 'ساعتان',
    'h8': '8 ساعات',
    'h12': '12 ساعة',
    'h24': '24 ساعة',
  };
  static const List<({String label, int mult})> _multiplierOptions = [
    (label: '×1', mult: 1),
    (label: 'ألف', mult: 1000),
    (label: '10 آلاف', mult: 10000),
    (label: '100 ألف', mult: 100000),
    (label: 'مليون', mult: 1000000),
  ];

  // 'basic' | 'boxes_glory'
  String _selectedSection = 'basic';
  bool _isLoading = true;
  bool _isDirty = false;
  bool _historyExpanded = false;
  List<SpeedupHistoryEntry> _history = [];

  // visibility & ordering
  final Set<String> _hiddenTypes = {};
  // type -> set of hidden tierKeys
  final Map<String, Set<String>> _hiddenByType = {
    'universal': <String>{},
    'training': <String>{},
    'healing': <String>{},
  };
  // actual stored value (exact count, null = empty / not entered)
  final Map<String, Map<String, double?>> _actualValues = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  // independent multiplier per (type, tierKey)
  final Map<String, Map<String, int>> _cellMultipliers = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  final Map<String, Map<String, TextEditingController>> _ctrls = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  final Map<String, Map<String, FocusNode>> _focusNodes = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  final Set<String> _dirtyCells = {};
  final Set<String> _focusedCells = {};

  // Section 2: Boxes 2H & Glory Stones & Custom Healing
  late final TextEditingController _boxes2hCtrl;
  late final FocusNode _boxes2hFocus;
  late final TextEditingController _gloryCoinsCtrl;
  late final FocusNode _gloryCoinsFocus;
  int _gloryCoinsMultiplier = 1;
  List<CustomHealingSpeedupCategory> _customHealingCategories = [];
  final Map<String, TextEditingController> _customHealingCtrls = {};

  String _cellId(String type, String tierKey) => '$type::$tierKey';

  String _multLabel(int mult) => switch (mult) {
    1000 => 'ألف',
    10000 => '10 آلاف',
    100000 => '100 ألف',
    1000000 => 'مليون',
    _ => '',
  };

  String _formatClean(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    final s = value.toStringAsFixed(4);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  @override
  void initState() {
    super.initState();
    _boxes2hCtrl = TextEditingController();
    _boxes2hFocus = FocusNode();
    _gloryCoinsCtrl = TextEditingController();
    _gloryCoinsFocus = FocusNode();

    for (final type in _basicTypes) {
      for (final tier in kSpeedupTimeTiers) {
        _cellMultipliers[type]![tier.key] = 1;
        _actualValues[type]![tier.key] = null;
        final ctrl = TextEditingController();
        final node = FocusNode();
        final id = _cellId(type, tier.key);
        node.addListener(() => _onCellFocusChanged(type, tier.key, id, node.hasFocus));
        _ctrls[type]![tier.key] = ctrl;
        _focusNodes[type]![tier.key] = node;
      }
    }
    _initData();
  }

  @override
  void didUpdateWidget(covariant PlayerSpeedupsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stock != widget.stock) {
      _populateFromStock();
    }
  }

  @override
  void dispose() {
    _boxes2hCtrl.dispose();
    _boxes2hFocus.dispose();
    _gloryCoinsCtrl.dispose();
    _gloryCoinsFocus.dispose();
    for (final map in _ctrls.values) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    for (final map in _focusNodes.values) {
      for (final n in map.values) {
        n.dispose();
      }
    }
    for (final c in _customHealingCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onCellFocusChanged(String type, String tierKey, String id, bool hasFocus) {
    if (!mounted) return;
    final ctrl = _ctrls[type]![tierKey]!;
    final mult = _cellMultipliers[type]![tierKey] ?? 1;
    final actual = _actualValues[type]![tierKey];

    if (hasFocus) {
      _focusedCells.add(id);
      if (actual != null) {
        // عرض الرقم القابل للتحرير مقسوماً على المضاعف الحالي دون ضرب مكرر
        final scaled = actual / mult;
        final text = _formatClean(scaled);
        ctrl.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      } else {
        ctrl.clear();
      }
      setState(() {});
    } else {
      _focusedCells.remove(id);
      // عند الخروج: احفظ القيمة الفعلية مرة واحدة فقط إن كان المستخدم قد عدل الخانة
      if (_dirtyCells.contains(id)) {
        final rawText = ctrl.text.trim();
        if (rawText.isEmpty) {
          _actualValues[type]![tierKey] = null;
        } else {
          final parsed = DecimalInputParser.parse(rawText);
          if (parsed != null && parsed >= 0) {
            _actualValues[type]![tierKey] = parsed * mult;
          }
        }
      }
      final nextActual = _actualValues[type]![tierKey];
      ctrl.text = nextActual == null ? '' : formatNumberReadable(nextActual);
      setState(() {});
    }
  }

  Future<void> _initData() async {
    final hiddenLegacy = await _prefs.getHiddenSpeedupTierKeys();
    final history = await _prefs.getSpeedupHistory();
    if (!mounted) return;
    setState(() {
      for (final type in _basicTypes) {
        _hiddenByType[type] = Set<String>.from(hiddenLegacy);
      }
      _history = history;
      _isLoading = false;
    });
    _populateFromStock();
  }

  void _populateFromStock() {
    void fill(String type, Map<String, int> data) {
      for (final tier in kSpeedupTimeTiers) {
        final hasKey = data.containsKey(tier.key);
        final val = hasKey ? data[tier.key]!.toDouble() : null;
        _actualValues[type]![tier.key] = val;
        final ctrl = _ctrls[type]![tier.key]!;
        if (!_focusedCells.contains(_cellId(type, tier.key))) {
          ctrl.text = val == null ? '' : formatNumberReadable(val);
        }
      }
    }

    fill('universal', widget.stock.universal);
    fill('training', widget.stock.training);
    fill('healing', widget.stock.healing);

    _boxes2hCtrl.text =
        widget.stock.boxes2h > 0 ? widget.stock.boxes2h.toString() : '';
    _gloryCoinsCtrl.text =
        widget.stock.gloryCoins > 0 ? widget.stock.gloryCoins.toString() : '';
    _customHealingCategories =
        List<CustomHealingSpeedupCategory>.from(widget.stock.customHealingCategories);
    for (final cat in _customHealingCategories) {
      final ctrl = _customHealingCtrls.putIfAbsent(
        cat.id,
        () => TextEditingController(),
      );
      ctrl.text = cat.count > 0 ? cat.count.toString() : '';
    }
    _dirtyCells.clear();
    _isDirty = false;
  }

  double _totalHoursForType(String type) {
    double minutes = 0;
    for (final tier in kSpeedupTimeTiers) {
      final val = _actualValues[type]![tier.key];
      if (val != null && val > 0) {
        minutes += val * tier.minutes;
      }
    }
    return minutes / 60.0;
  }

  Map<String, int> _readTierCounts(String type) {
    final map = <String, int>{};
    for (final tier in kSpeedupTimeTiers) {
      final val = _actualValues[type]![tier.key];
      if (val != null) {
        map[tier.key] = val.round().clamp(0, 1 << 62);
      }
    }
    return map;
  }

  void _commitFocusedCell() {
    for (final type in _basicTypes) {
      for (final tier in kSpeedupTimeTiers) {
        final id = _cellId(type, tier.key);
        if (_focusedCells.contains(id) && _dirtyCells.contains(id)) {
          final rawText = _ctrls[type]![tier.key]!.text.trim();
          if (rawText.isEmpty) {
            _actualValues[type]![tier.key] = null;
          } else {
            final parsed = DecimalInputParser.parse(rawText);
            final mult = _cellMultipliers[type]![tier.key] ?? 1;
            if (parsed != null && parsed >= 0) {
              _actualValues[type]![tier.key] = parsed * mult;
            }
          }
        }
      }
    }
  }

  Future<void> _handleSave() async {
    _commitFocusedCell();
    final updatedCustom = _customHealingCategories.map((cat) {
      final ctrl = _customHealingCtrls[cat.id];
      final count = ctrl != null
          ? (DecimalInputParser.parse(ctrl.text)?.round() ?? 0)
          : cat.count;
      return cat.copyWith(count: count < 0 ? 0 : count);
    }).toList();

    final gloryBase = DecimalInputParser.parse(_gloryCoinsCtrl.text)?.round() ?? 0;
    final stock = DetailedSpeedupStock(
      universal: _readTierCounts('universal'),
      training: _readTierCounts('training'),
      healing: _readTierCounts('healing'),
      boxes2h: DecimalInputParser.parse(_boxes2hCtrl.text)?.round() ?? 0,
      marchSpeedup25: widget.stock.marchSpeedup25,
      marchSpeedup50: widget.stock.marchSpeedup50,
      gloryCoins: gloryBase * _gloryCoinsMultiplier,
      customHealingCategories: updatedCustom,
    );
    _customHealingCategories = updatedCustom;
    await widget.onSave(stock);

    await _prefs.addSpeedupHistoryEntry(
      SpeedupHistoryEntry(
        id: 'spd_hist_${DateTime.now().millisecondsSinceEpoch}',
        recordedAtUtc: DateTime.now().toUtc(),
        category: _selectedSection == 'basic' ? 'universal' : 'boxes2h',
        totalHours: _selectedSection == 'basic'
            ? _totalHoursForType('universal') +
                _totalHoursForType('training') +
                _totalHoursForType('healing')
            : stock.boxes2h * 2.0,
        countsByTier: _selectedSection == 'basic'
            ? stock.universal
            : {'boxes2h': stock.boxes2h, 'glory_coins': stock.gloryCoins},
      ),
    );
    final updatedHist = await _prefs.getSpeedupHistory();
    if (!mounted) return;
    setState(() {
      _history = updatedHist;
      _dirtyCells.clear();
      _isDirty = false;
    });
  }

  Future<void> _confirmReset() async {
    final ok = await UnifiedConfirmDialog.show(
      context,
      title: 'تأكيد التصفير',
      message:
          'سيتم مسح القيم الحالية من الحقول دون حذف السجل ودون الحفظ تلقائياً. هل تريد المتابعة؟',
      confirmLabel: 'تصفير',
      isDangerous: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      if (_selectedSection == 'basic') {
        for (final type in _basicTypes) {
          for (final tier in kSpeedupTimeTiers) {
            _actualValues[type]![tier.key] = null;
            _ctrls[type]![tier.key]!.clear();
          }
        }
      } else {
        _boxes2hCtrl.clear();
        _gloryCoinsCtrl.clear();
        for (final c in _customHealingCtrls.values) {
          c.clear();
        }
      }
      _isDirty = true;
    });
  }

  Future<void> _showSettingsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إعدادات التسريعات والمضاعفات'),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'إظهار/إخفاء الأعمدة',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: _basicTypes.map((type) {
                      final visible = !_hiddenTypes.contains(type);
                      return FilterChip(
                        key: Key('spd_toggle_type_$type'),
                        label: Text(_basicTypeLabels[type]!),
                        selected: visible,
                        onSelected: (v) {
                          setDlg(() {
                            if (v) {
                              _hiddenTypes.remove(type);
                            } else {
                              _hiddenTypes.add(type);
                            }
                          });
                          setState(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const Divider(height: 20),
                  const Text(
                    'المضاعف وإظهار الفئات لكل نوع (تغيير المضاعف لا يغير المخزون)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final type in _basicTypes) ...[
                    Text(
                      _basicTypeLabels[type]!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.lightPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final tier in kSpeedupTimeTiers)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Checkbox(
                              visualDensity: VisualDensity.compact,
                              value: !_hiddenByType[type]!.contains(tier.key),
                              onChanged: (v) {
                                setDlg(() {
                                  if (v == true) {
                                    _hiddenByType[type]!.remove(tier.key);
                                  } else {
                                    _hiddenByType[type]!.add(tier.key);
                                  }
                                });
                                setState(() {});
                              },
                            ),
                            Expanded(
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  _tierShortLtr[tier.key] ?? tier.key,
                                  textAlign: TextAlign.left,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                            DropdownButton<int>(
                              value: _cellMultipliers[type]![tier.key] ?? 1,
                              isDense: true,
                              items: _multiplierOptions
                                  .map(
                                    (o) => DropdownMenuItem(
                                      value: o.mult,
                                      child: Text(
                                        o.label,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (m) {
                                if (m == null) return;
                                setDlg(() {
                                  _cellMultipliers[type]![tier.key] = m;
                                });
                                // تغيير المضاعف لا يغير القيمة الفعلية المحفوظة
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    const Divider(height: 16),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddCustomHealingDialog() async {
    final nameCtrl = TextEditingController();
    final minsCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة فئة علاج خاصة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'اسم الفئة',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: minsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المدة بالدقائق لكل وحدة',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final name = nameCtrl.text.trim();
    final mins = int.tryParse(minsCtrl.text.trim()) ?? 0;
    if (name.isEmpty || mins <= 0) return;
    final id = 'custom_heal_${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _customHealingCategories.add(
        CustomHealingSpeedupCategory(id: id, name: name, minutesPerUnit: mins),
      );
      _customHealingCtrls[id] = TextEditingController();
      _isDirty = true;
    });
  }

  Widget _buildSectionTab(String key, String label) {
    final active = _selectedSection == key;
    return Expanded(
      child: InkWell(
        key: Key('speedups_section_$key'),
        onTap: () => setState(() => _selectedSection = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? AppColors.lightPrimary : AppColors.lightBorder,
                width: active ? 2.5 : 1.0,
              ),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppColors.lightPrimary : AppColors.lightTextPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineTotal(String label, double hours, {Key? key}) {
    final parts = ArabicNumberFormatter.formatHoursParts(hours);
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.lightSurfaceSubtle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.lightTextPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  parts.numberText,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.lightNumericText,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (parts.unitLabel.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(
                  parts.unitLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.lightNumericText,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBasicTable() {
    final visibleTypes =
        _basicTypes.where((t) => !_hiddenTypes.contains(t)).toList();
    if (visibleTypes.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'تم إخفاء جميع الأعمدة. يمكنك إظهارها من زر الإعدادات.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5),
          ),
        ),
      );
    }

    final visibleTiers = kSpeedupTimeTiers.where((tier) {
      // إخفاء الصف بالكامل إذا كان مخفياً في جميع الأعمدة الظاهرة
      return visibleTypes.any((t) => !_hiddenByType[t]!.contains(tier.key));
    }).toList();

    final freeH = _totalHoursForType('universal');
    final trainH = _totalHoursForType('training');
    final healH = _totalHoursForType('healing');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // رأس الجدول: الفئة | الحرة | التدريب | العلاج (من اليمين إلى اليسار)
              Container(
                color: AppColors.lightPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 72,
                      child: Text(
                        'الفئة',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final type in visibleTypes)
                      Expanded(
                        child: Text(
                          _basicTypeLabels[type]!,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (final tier in visibleTiers)
                Container(
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.lightBorder, width: 0.7),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    children: [
                      // عمود الفئة أول عمود من اليمين مع رمز زمني LTR
                      SizedBox(
                        width: 56,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            _tierShortLtr[tier.key] ?? tier.key,
                            textAlign: TextAlign.left,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.lightNumericText,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                      for (final type in visibleTypes)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: _hiddenByType[type]!.contains(tier.key)
                                ? Container(
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: AppColors.lightSurfaceSubtle,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      '—',
                                      style: TextStyle(
                                        color: AppColors.lightTextSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  )
                                : _buildEditableCell(type, tier.key),
                          ),
                        ),
                    ],
                  ),
                ),
              // صف الإجمالي الأزرق تحت كل عمود (النص والرقم باللون الأبيض)
              Container(
                color: AppColors.lightPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 72,
                      child: Text(
                        'الإجمالي',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    for (final type in visibleTypes)
                      Expanded(
                        child: _buildColumnTotalCell(
                          key: Key('spd_col_total_$type'),
                          hours: _totalHoursForType(type),
                          textColor: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // الإجماليات المركبة (الحرة لا تُحسب مرتين)
        _buildInlineTotal(
          'إجمالي الحرة والتدريب',
          freeH + trainH,
          key: const Key('spd_total_free_train'),
        ),
        const SizedBox(height: 6),
        _buildInlineTotal(
          'إجمالي الحرة والعلاج',
          freeH + healH,
          key: const Key('spd_total_free_heal'),
        ),
        const SizedBox(height: 6),
        _buildInlineTotal(
          'إجمالي الحرة والتدريب والعلاج',
          freeH + trainH + healH,
          key: const Key('spd_total_all_basic'),
        ),
      ],
    );
  }

  Widget _buildColumnTotalCell({
    Key? key,
    required double hours,
    Color textColor = AppColors.lightNumericText,
  }) {
    final parts = ArabicNumberFormatter.formatHoursParts(hours);
    return FittedBox(
      key: key,
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              parts.numberText,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: textColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (parts.unitLabel.isNotEmpty) ...[
            const SizedBox(width: 3),
            Text(
              parts.unitLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditableCell(String type, String tierKey) {
    final id = _cellId(type, tierKey);
    final isFocused = _focusedCells.contains(id);
    final isDirty = _dirtyCells.contains(id);
    final mult = _cellMultipliers[type]![tierKey] ?? 1;
    final badgeText = (isFocused && mult > 1) ? _multLabel(mult) : '';

    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: isDirty ? AppColors.lightPrimarySoft.withValues(alpha: 0.45) : AppColors.lightSurfaceSubtle,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isFocused ? AppColors.lightPrimaryActive : AppColors.lightBorder,
          width: isFocused ? 1.4 : 0.8,
        ),
      ),
      child: Row(
        children: [
          if (badgeText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                badgeText,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.lightPrimary,
                ),
              ),
            ),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: Key('spd_cell_${type}_$tierKey'),
                controller: _ctrls[type]![tierKey],
                focusNode: _focusNodes[type]![tierKey],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.lightNumericText,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                ),
                onChanged: (raw) {
                  _dirtyCells.add(id);
                  _isDirty = true;
                  final trimmed = raw.trim();
                  if (trimmed.isEmpty) {
                    _actualValues[type]![tierKey] = null;
                  } else {
                    final parsed = DecimalInputParser.parse(trimmed);
                    if (parsed != null && parsed >= 0) {
                      _actualValues[type]![tierKey] = parsed * mult;
                    }
                  }
                  setState(() {});
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoxesAndGlorySection() {
    final boxesCount = DecimalInputParser.parse(_boxes2hCtrl.text)?.round() ?? 0;
    final boxesHours = boxesCount * 2.0;
    final gloryBase = DecimalInputParser.parse(_gloryCoinsCtrl.text)?.round() ?? 0;
    final gloryTotal = gloryBase * _gloryCoinsMultiplier;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          key: const Key('speedups_boxes2h_card'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'صناديق التسريعات (ساعتين لكل صندوق)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: UnifiedDecimalField(
                        key: const Key('speedup_boxes2h_field'),
                        controller: _boxes2hCtrl,
                        focusNode: _boxes2hFocus,
                        allowDecimal: false,
                        labelText: 'عدد الصناديق',
                        onValidChanged: (_) => setState(() => _isDirty = true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildInlineTotal('إجمالي الساعات', boxesHours),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          key: const Key('speedups_glory_card'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'أحجار المجد للعلاج (مستقلة — لا تُحوّل لساعات)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                UnifiedDecimalField(
                  key: const Key('speedup_glory_coins_field'),
                  controller: _gloryCoinsCtrl,
                  focusNode: _gloryCoinsFocus,
                  allowDecimal: false,
                  onValidChanged: (_) => setState(() => _isDirty = true),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _multiplierOptions.map((m) {
                    return ChoiceChip(
                      key: Key('glory_mult_${m.mult}'),
                      label: Text(m.label, style: const TextStyle(fontSize: 11)),
                      selected: _gloryCoinsMultiplier == m.mult,
                      onSelected: (_) => setState(() => _gloryCoinsMultiplier = m.mult),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                Text(
                  'إجمالي أحجار المجد: ${formatNumberReadable(gloryTotal.toDouble())}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.lightNumericText,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          key: const Key('speedups_custom_healing_card'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'تسريعات العلاج الخاصة (معزولة عن العادي)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('add_custom_healing_btn'),
                      onPressed: _showAddCustomHealingDialog,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('إضافة', style: TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
                if (_customHealingCategories.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'لا توجد فئات علاج خاصة مضافة حالياً.',
                      style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
                    ),
                  )
                else
                  for (final cat in _customHealingCategories)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${cat.name} (${cat.minutesPerUnit} د)',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          SizedBox(
                            width: 110,
                            child: UnifiedDecimalField(
                              controller: _customHealingCtrls[cat.id]!,
                              allowDecimal: false,
                              onValidChanged: (_) => setState(() => _isDirty = true),
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInlineHistoryPanel() {
    if (_history.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'لا توجد سجلات محفوظة للتسريعات بعد.',
          style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Column(
        children: _history.take(8).map((entry) {
          final d = entry.recordedAtUtc.toLocal();
          final dateStr =
              '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          return ListTile(
            dense: true,
            title: Text(dateStr, style: const TextStyle(fontSize: 12)),
            trailing: Text(
              '${formatNumberReadable(entry.totalHours)} ساعة',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.lightNumericText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        // قسمان فقط بمؤشر سفلي أزرق ملكي بدون سحب جانبي
        Container(
          color: AppColors.lightSurface,
          child: Row(
            children: [
              _buildSectionTab('basic', 'التسريعات الأساسية'),
              _buildSectionTab('boxes_glory', 'الصناديق وأحجار المجد'),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // شريط إجراءات واحد موحد: إعدادات | تصفير | سجل
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_selectedSection == 'basic')
                      OutlinedButton.icon(
                        key: const Key('speedups_display_settings_btn'),
                        onPressed: _showSettingsDialog,
                        icon: const Icon(Icons.settings_outlined, size: 16),
                        label: const Text('إعدادات', style: TextStyle(fontSize: 12)),
                      ),
                    OutlinedButton.icon(
                      key: const Key('speedups_reset_btn'),
                      onPressed: _confirmReset,
                      icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                      label: const Text('تصفير', style: TextStyle(fontSize: 12)),
                    ),
                    OutlinedButton.icon(
                      key: const Key('speedups_history_btn'),
                      onPressed: () =>
                          setState(() => _historyExpanded = !_historyExpanded),
                      icon: Icon(
                        _historyExpanded ? Icons.expand_less : Icons.history,
                        size: 16,
                      ),
                      label: const Text('السجل', style: TextStyle(fontSize: 12)),
                    ),
                    if (_isDirty)
                      const Chip(
                        label: Text(
                          'تعديلات غير محفوظة',
                          style: TextStyle(fontSize: 10.5),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                if (_historyExpanded) _buildInlineHistoryPanel(),
                const SizedBox(height: 8),
                if (_selectedSection == 'basic')
                  _buildBasicTable()
                else
                  _buildBoxesAndGlorySection(),
                const SizedBox(height: 12),
                UnifiedSaveConfirmButton(
                  key: const Key('save_speedups_btn'),
                  label: 'حفظ',
                  isLoading: widget.isSaving,
                  fullWidth: false,
                  onPressed: widget.isSaving ? null : _handleSave,
                ),
                if (widget.footer != null) ...[
                  const SizedBox(height: 10),
                  widget.footer!,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
