import 'package:flutter/material.dart';

import '../../core/widgets/app_state_view.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';
import '../models/player_profile_preferences.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_preferences_service.dart';

/// قسم التسريعات الموحد (الحرة [افتراضي]، التدريب، العلاج، صناديق الساعتين)
/// يستخدم مكون جدول واحد قابل لإعادة الاستخدام للأنواع الثلاثة الأولى، وحقلاً واحداً فقط لصناديق الساعتين.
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

  // 'universal' (الافتراضي) | 'training' | 'healing' | 'boxes2h'
  String _selectedType = 'universal';
  Set<String> _hiddenTierKeys = {};
  List<SpeedupHistoryEntry> _history = [];
  bool _isLoading = true;

  // type -> tierKey -> controller/focus
  final Map<String, Map<String, TextEditingController>> _tierCtrls = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  final Map<String, Map<String, FocusNode>> _tierFocus = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  late final TextEditingController _boxes2hCtrl;
  late final FocusNode _boxes2hFocus;
  late final TextEditingController _march25Ctrl;
  late final FocusNode _march25Focus;
  late final TextEditingController _march50Ctrl;
  late final FocusNode _march50Focus;
  late final TextEditingController _gloryCoinsCtrl;
  late final FocusNode _gloryCoinsFocus;
  int _gloryCoinsMultiplier = 1;
  final List<({String typeKey, String label, int count, int multiplier})>
      _extraMarchSpeedups = [];

  static const List<({String key, String label})> _marchExtraTypes = [
    (key: 'legendary', label: 'الأسطوري'),
    (key: 'cloud', label: 'السحاب'),
    (key: 'mysterious_cloud', label: 'السحابة الغامضة'),
    (key: 'pyramid', label: 'الهرم'),
    (key: 'ruins', label: 'الأطلال'),
  ];

  static const _typeLabels = <String, String>{
    'universal': 'حرة',
    'training': 'تدريب',
    'healing': 'علاج',
    'boxes2h': 'صناديق ساعتين',
    'march_glory': 'أحجار المجد',
  };

  bool _historyExpanded = false;
  SpeedupHistoryEntry? _selectedHistoryEntry;

  @override
  void initState() {
    super.initState();
    _boxes2hCtrl = TextEditingController();
    _boxes2hFocus = FocusNode();
    _march25Ctrl = TextEditingController();
    _march25Focus = FocusNode();
    _march50Ctrl = TextEditingController();
    _march50Focus = FocusNode();
    _gloryCoinsCtrl = TextEditingController();
    _gloryCoinsFocus = FocusNode();
    for (final type in ['universal', 'training', 'healing']) {
      for (final tier in kSpeedupTimeTiers) {
        _tierCtrls[type]![tier.key] = TextEditingController();
        _tierFocus[type]![tier.key] = FocusNode();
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
    _march25Ctrl.dispose();
    _march25Focus.dispose();
    _march50Ctrl.dispose();
    _march50Focus.dispose();
    _gloryCoinsCtrl.dispose();
    _gloryCoinsFocus.dispose();
    for (final map in _tierCtrls.values) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    for (final map in _tierFocus.values) {
      for (final f in map.values) {
        f.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _initData() async {
    final hidden = await _prefs.getHiddenSpeedupTierKeys();
    final history = await _prefs.getSpeedupHistory();
    if (!mounted) return;
    setState(() {
      _hiddenTierKeys = hidden;
      _history = history;
      _isLoading = false;
    });
    _populateFromStock();
  }

  void _populateFromStock() {
    void fill(String type, Map<String, int> data) {
      for (final tier in kSpeedupTimeTiers) {
        if (data.containsKey(tier.key)) {
          _tierCtrls[type]![tier.key]!.text = data[tier.key].toString();
        } else {
          _tierCtrls[type]![tier.key]!.text = '';
        }
      }
    }

    fill('universal', widget.stock.universal);
    fill('training', widget.stock.training);
    fill('healing', widget.stock.healing);
    _boxes2hCtrl.text =
        widget.stock.boxes2h > 0 ? widget.stock.boxes2h.toString() : '';
    _march25Ctrl.text = widget.stock.marchSpeedup25 > 0
        ? widget.stock.marchSpeedup25.toString()
        : '';
    _march50Ctrl.text = widget.stock.marchSpeedup50 > 0
        ? widget.stock.marchSpeedup50.toString()
        : '';
    _gloryCoinsCtrl.text =
        widget.stock.gloryCoins > 0 ? widget.stock.gloryCoins.toString() : '';
    _gloryCoinsMultiplier = 1;
  }

  Map<String, int> _readTierCounts(String type) {
    final map = <String, int>{};
    for (final tier in kSpeedupTimeTiers) {
      final raw = _tierCtrls[type]![tier.key]!.text.trim();
      if (raw.isEmpty) continue;
      final parsed = DecimalInputParser.parse(raw);
      if (parsed == null) continue;
      final v = parsed.round();
      if (v >= 0) map[tier.key] = v;
    }
    return map;
  }

  double _currentTotalHoursFor(String type) {
    if (type == 'boxes2h') {
      final count =
          DecimalInputParser.parse(_boxes2hCtrl.text)?.round() ?? 0;
      return count * 2.0;
    }
    if (type == 'march_glory') {
      return 0.0;
    }
    return DetailedSpeedupStock.calculateHours(_readTierCounts(type));
  }

  Future<void> _confirmResetCurrent() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تصفير التسريعات الحالية'),
        content: Text(
          'هل تريد تصفير حقول (${_typeLabels[_selectedType]}) الحالية؟ لن يتم حذف السجلات التاريخية.',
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
    if (_selectedType == 'boxes2h') {
      _boxes2hCtrl.clear();
    } else if (_selectedType == 'march_glory') {
      _march25Ctrl.clear();
      _march50Ctrl.clear();
      _gloryCoinsCtrl.clear();
    } else {
      for (final c in _tierCtrls[_selectedType]!.values) {
        c.clear();
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _showDisplaySettingsDialog() async {
    final draftHidden = Set<String>.from(_hiddenTierKeys);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إظهار وإخفاء فئات التسريعات'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'إخفاء أي فئة (مثل 24 ساعة / 1D) يخفيها من العرض فقط دون حذف أي بيانات تاريخية محفوظة.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                ...kSpeedupTimeTiers.map((tier) {
                  final visible = !draftHidden.contains(tier.key);
                  final displayLabel = tier.key == 'h24'
                      ? '${tier.label} (1D)'
                      : tier.label;
                  return CheckboxListTile(
                    key: Key('speedup_tier_toggle_${tier.key}'),
                    value: visible,
                    title: Text(displayLabel),
                    onChanged: (val) {
                      setDialogState(() {
                        if (val == true) {
                          draftHidden.remove(tier.key);
                        } else {
                          draftHidden.add(tier.key);
                        }
                      });
                    },
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('save_speedup_display_settings_btn'),
              onPressed: () async {
                await _prefs.saveHiddenSpeedupTierKeys(draftHidden);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) setState(() => _hiddenTierKeys = draftHidden);
              },
              child: const Text('حفظ'),
            ),
          ],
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
                'سجل التسريعات الزمني',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'لا توجد سجلات تسريعات محفوظة بعد.',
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
                      final prevSame = _history
                          .skip(idx + 1)
                          .where((e) => e.category == entry.category)
                          .firstOrNull;
                      final prevStr = prevSame != null
                          ? 'السابق: ${formatNumberReadable(prevSame.totalHours)} س • '
                          : '';
                      final delta = prevSame != null
                          ? entry.totalHours - prevSame.totalHours
                          : null;
                      final deltaStr = delta != null
                          ? ' (${delta >= 0 ? '+' : ''}${formatNumberReadable(delta)} س)'
                          : '';
                      return ListTile(
                        key: Key('speedup_history_item_${entry.id}'),
                        title: Text(
                          '${_typeLabels[entry.category] ?? entry.category} • $timeStr',
                        ),
                        subtitle: Text(
                          '$prevStrالإجمالي: ${formatNumberReadable(entry.totalHours)} ساعة$deltaStr',
                        ),
                        trailing: const Icon(Icons.table_chart_outlined),
                        onTap: () => _showHistoryDetailTable(entry),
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

  void _showHistoryDetailTable(SpeedupHistoryEntry entry) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'تفاصيل ${_typeLabels[entry.category] ?? entry.category}',
        ),
        content: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: entry.category == 'boxes2h'
              ? DataTable(
                  columns: const [
                    DataColumn(label: Text('الفئة')),
                    DataColumn(label: Text('العدد')),
                    DataColumn(label: Text('الساعات')),
                  ],
                  rows: [
                    DataRow(
                      cells: [
                        const DataCell(Text('صناديق 2 ساعة')),
                        DataCell(
                          Text('${entry.countsByTier['boxes2h'] ?? 0}'),
                        ),
                        DataCell(Text(formatNumberReadable(entry.totalHours))),
                      ],
                    ),
                  ],
                )
              : DataTable(
                  columns: const [
                    DataColumn(label: Text('الفئة')),
                    DataColumn(label: Text('العدد')),
                    DataColumn(label: Text('الساعات')),
                  ],
                  rows: kSpeedupTimeTiers.map((t) {
                    final count = entry.countsByTier[t.key] ?? 0;
                    final hours = (count * t.minutes) / 60.0;
                    return DataRow(
                      cells: [
                        DataCell(Text(t.label)),
                        DataCell(Text('$count')),
                        DataCell(Text(formatNumberReadable(hours))),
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

  int _effectiveGloryCoins() {
    final base = DecimalInputParser.parse(_gloryCoinsCtrl.text)?.round() ?? 0;
    return base * _gloryCoinsMultiplier;
  }

  Future<void> _handleSaveSpeedups() async {
    final stock = DetailedSpeedupStock(
      universal: _readTierCounts('universal'),
      training: _readTierCounts('training'),
      healing: _readTierCounts('healing'),
      boxes2h: DecimalInputParser.parse(_boxes2hCtrl.text)?.round() ?? 0,
      marchSpeedup25: DecimalInputParser.parse(_march25Ctrl.text)?.round() ?? 0,
      marchSpeedup50: DecimalInputParser.parse(_march50Ctrl.text)?.round() ?? 0,
      gloryCoins: _effectiveGloryCoins(),
    );
    await widget.onSave(stock);

    final counts = _selectedType == 'boxes2h'
        ? {'boxes2h': stock.boxes2h}
        : _selectedType == 'march_glory'
        ? {
            'march25': stock.marchSpeedup25,
            'march50': stock.marchSpeedup50,
            'glory_coins': stock.gloryCoins,
          }
        : _readTierCounts(_selectedType);
    await _prefs.addSpeedupHistoryEntry(
      SpeedupHistoryEntry(
        id: 'spd_hist_${DateTime.now().millisecondsSinceEpoch}',
        recordedAtUtc: DateTime.now().toUtc(),
        category: _selectedType,
        totalHours: _currentTotalHoursFor(_selectedType),
        countsByTier: counts,
      ),
    );
    final updatedHist = await _prefs.getSpeedupHistory();
    if (mounted) setState(() => _history = updatedHist);
  }

  Future<void> _showAddExtraMarchDialog() async {
    var selectedType = _marchExtraTypes.first;
    final qtyCtrl = TextEditingController();
    var mult = 1;
    final added = await showDialog<({String typeKey, String label, int count, int multiplier})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إضافة تسريع مسيرة من القائمة المرجعية'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<({String key, String label})>(
                key: const Key('extra_march_type_dd'),
                initialValue: selectedType,
                decoration: const InputDecoration(
                  labelText: 'نوع تسريع المسيرة',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: _marchExtraTypes
                    .map(
                      (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selectedType = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('extra_march_qty_field'),
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الكمية',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final m in const [1, 10, 100, 1000])
                    ChoiceChip(
                      label: Text('×$m', style: const TextStyle(fontSize: 11)),
                      selected: mult == m,
                      onSelected: (_) => setDlg(() => mult = m),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('extra_march_confirm_btn'),
              onPressed: () {
                final q = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                if (q <= 0) return;
                Navigator.pop(ctx, (
                  typeKey: selectedType.key,
                  label: selectedType.label,
                  count: q,
                  multiplier: mult,
                ));
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => qtyCtrl.dispose());
    if (added != null && mounted) {
      setState(() {
        _extraMarchSpeedups.removeWhere((e) => e.typeKey == added.typeKey);
        _extraMarchSpeedups.add(added);
      });
    }
  }

  Widget _buildLiveSummaryBoxes(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = <({String key, String label, String value})>[
      (
        key: 'universal',
        label: 'التسريعات الحرة',
        value:
            '${DecimalInputParser.formatWithSeparators(_currentTotalHoursFor('universal'))} س',
      ),
      (
        key: 'training',
        label: 'تسريعات التدريب',
        value:
            '${DecimalInputParser.formatWithSeparators(_currentTotalHoursFor('training'))} س',
      ),
      (
        key: 'healing',
        label: 'تسريعات العلاج',
        value:
            '${DecimalInputParser.formatWithSeparators(_currentTotalHoursFor('healing'))} س',
      ),
      (
        key: 'boxes2h',
        label: 'صناديق الساعتين',
        value:
            '${DecimalInputParser.formatWithSeparators(_currentTotalHoursFor('boxes2h'))} س',
      ),
      (
        key: 'march',
        label: 'عدد المسيرة',
        value:
            '${(int.tryParse(_march25Ctrl.text.trim()) ?? 0) + (int.tryParse(_march50Ctrl.text.trim()) ?? 0) + _extraMarchSpeedups.fold<int>(0, (s, e) => s + e.count * e.multiplier)} بطاقة',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 520 ? 3 : 2;
        const spacing = 8.0;
        final w = (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          key: const Key('speedups_summary_boxes'),
          spacing: spacing,
          runSpacing: spacing,
          children: items.map((item) {
            return Container(
              width: w,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      item.value,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        fontFeatures: [FontFeature.tabularFigures()],
                        color: Color(0xFF111827),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final visibleTiers = kSpeedupTimeTiers
        .where((t) => !_hiddenTierKeys.contains(t.key))
        .toList();

    final fields = _selectedType == 'boxes2h'
        ? [
            KeyboardFieldEntry(
              focusNode: _boxes2hFocus,
              controller: _boxes2hCtrl,
              onCleared: () => setState(() {}),
            ),
          ]
        : _selectedType == 'march_glory'
        ? [
            KeyboardFieldEntry(
              focusNode: _march25Focus,
              controller: _march25Ctrl,
              onCleared: () => setState(() {}),
            ),
            KeyboardFieldEntry(
              focusNode: _march50Focus,
              controller: _march50Ctrl,
              onCleared: () => setState(() {}),
            ),
            KeyboardFieldEntry(
              focusNode: _gloryCoinsFocus,
              controller: _gloryCoinsCtrl,
              onCleared: () => setState(() {}),
            ),
          ]
        : visibleTiers
              .map(
                (t) => KeyboardFieldEntry(
                  focusNode: _tierFocus[_selectedType]![t.key]!,
                  controller: _tierCtrls[_selectedType]![t.key]!,
                  onCleared: () => setState(() {}),
                ),
              )
              .toList();

    return Column(
      children: [
        // شريط أنواع التسريعات الخمسة أفقياً مع الإجمالي أسفل كل نوع
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
          child: Row(
            children: _typeLabels.entries.map((entry) {
              final selected = _selectedType == entry.key;
              final String totalText;
              if (entry.key == 'boxes2h') {
                final count =
                    DecimalInputParser.parse(_boxes2hCtrl.text)?.round() ?? 0;
                totalText = count > 0
                    ? '${DecimalInputParser.formatWithSeparators(count)} صندوق'
                    : '—';
              } else if (entry.key == 'march_glory') {
                final coins = _effectiveGloryCoins();
                totalText = coins > 0
                    ? DecimalInputParser.formatWithSeparators(coins)
                    : '—';
              } else {
                final hrs = _currentTotalHoursFor(entry.key);
                totalText = hrs > 0
                    ? '${formatNumberReadable(hrs)} ساعة'
                    : '—';
              }
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    key: Key('speedup_type_${entry.key}'),
                    onTap: () => setState(() => _selectedType = entry.key),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.lightPrimarySoft
                            : AppColors.lightSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: selected
                              ? AppColors.lightPrimary
                              : AppColors.lightBorder,
                          width: selected ? 1.5 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            entry.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? AppColors.lightPrimary
                                  : AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              totalText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.lightNumericText,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: KeyboardAwareFormScope(
            fields: fields,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_selectedType != 'boxes2h' &&
                          _selectedType != 'march_glory')
                        OutlinedButton.icon(
                          key: const Key('speedups_display_settings_btn'),
                          onPressed: _showDisplaySettingsDialog,
                          icon: const Icon(Icons.settings_outlined, size: 16),
                          label: const Text('إعدادات الإدخال', style: TextStyle(fontSize: 12)),
                        ),
                      OutlinedButton.icon(
                        key: const Key('speedups_history_btn'),
                        onPressed: () {
                          setState(() {
                            _historyExpanded = !_historyExpanded;
                            if (!_historyExpanded) {
                              _selectedHistoryEntry = null;
                            }
                          });
                        },
                        icon: Icon(
                          _historyExpanded ? Icons.expand_less : Icons.history,
                          size: 16,
                        ),
                        label: const Text('السجل', style: TextStyle(fontSize: 12)),
                      ),
                      OutlinedButton.icon(
                        key: const Key('speedups_reset_btn'),
                        onPressed: _confirmResetCurrent,
                        icon: const Icon(
                          Icons.cleaning_services_outlined,
                          size: 16,
                        ),
                        label: const Text('التصفير', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (_historyExpanded) _buildInlineHistoryPanel(),
                  if (_historyExpanded && _selectedHistoryEntry != null)
                    _buildHistoricalSummaryBanner(_selectedHistoryEntry!),
                  const SizedBox(height: 10),

                  if (_selectedType == 'boxes2h')
                    // صناديق الساعتين: حقل واحد فقط دون جدول فئات التسريعات
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: UnifiedDecimalField(
                          key: const Key('speedup_boxes2h_field'),
                          controller: _boxes2hCtrl,
                          focusNode: _boxes2hFocus,
                          allowDecimal: false,
                          labelText: 'عدد صناديق الساعتين',
                          onValidChanged: (_) => setState(() {}),
                        ),
                      ),
                    )
                  else if (_selectedType == 'march_glory')
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'أحجار المجد',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            UnifiedDecimalField(
                              key: const Key('speedup_glory_coins_field'),
                              controller: _gloryCoinsCtrl,
                              focusNode: _gloryCoinsFocus,
                              allowDecimal: false,
                              onValidChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final m in const [
                                  (label: '×1', mult: 1),
                                  (label: 'ألف', mult: 1000),
                                  (label: '10 آلاف', mult: 10000),
                                  (label: '100 ألف', mult: 100000),
                                  (label: 'مليون', mult: 1000000),
                                ])
                                  ChoiceChip(
                                    key: Key('glory_mult_${m.mult}'),
                                    label: Text(
                                      m.label,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _gloryCoinsMultiplier == m.mult,
                                    onSelected: (_) => setState(
                                      () => _gloryCoinsMultiplier = m.mult,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'الإجمالي: ${formatNumberReadable(_effectiveGloryCoins().toDouble())}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                                color: Color(0xFF111827),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    // مكون جدول واحد قابل لإعادة الاستخدام للأنواع الثلاثة (حرة / تدريب / علاج)
                    _buildReusableTierGrid(visibleTiers),

                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const Key('save_speedups_btn'),
                    onPressed: widget.isSaving ? null : _handleSaveSpeedups,
                    icon: widget.isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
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
      key: const Key('speedups_inline_history_panel'),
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
                'لا توجد سجلات تسريعات محفوظة بعد.',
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
                  final dt = entry.recordedAtUtc.toLocal();
                  final dateLabel =
                      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                  return ListTile(
                    dense: true,
                    selected: _selectedHistoryEntry?.id == entry.id,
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

  Widget _buildHistoricalSummaryBanner(SpeedupHistoryEntry entry) {
    final dt = entry.recordedAtUtc.toLocal();
    final dateLabel =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final catLabel = _typeLabels[entry.category] ?? entry.category;
    final rows = [
      [catLabel, '${DecimalInputParser.formatWithSeparators(entry.totalHours)} س'],
    ];
    return Container(
      key: const Key('speedups_historical_summary_banner'),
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
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => setState(() => _selectedHistoryEntry = null),
              ),
            ],
          ),
          CompactSummaryTable(
            headers: const ['الفئة', 'الإجمالي'],
            rows: rows,
          ),
        ],
      ),
    );
  }

  /// مكون واحد يستقبل نوع التسريع المحدد ويعرض الفئات بشكل مرن متجاور دون قص
  Widget _buildReusableTierGrid(List<SpeedupTimeTier> visibleTiers) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 540
            ? 3
            : (width >= 320 ? 3 : 2);
        const spacing = 8.0;
        final itemWidth = (width - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: visibleTiers.map((tier) {
            return SizedBox(
              width: itemWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tier.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  UnifiedDecimalField(
                    key: Key('speedup_tier_${_selectedType}_${tier.key}'),
                    controller: _tierCtrls[_selectedType]![tier.key]!,
                    focusNode: _tierFocus[_selectedType]![tier.key],
                    allowDecimal: false,
                    onValidChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
