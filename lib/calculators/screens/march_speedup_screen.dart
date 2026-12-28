import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';
import '../march_speedup_calculator_engine.dart';

/// شاشة حاسبة تسريعات المسيرة بوضعين نظيفين:
/// 1) الحالي (Forward): ضغطات 50% و25% خطوة بخطوة مع جدول التدرج الزمني.
/// 2) العكسي (Reverse): حساب الضغطات للوصول للوقت المستهدف (50% فقط / 25% فقط / الميكس الأمثل).
class MarchSpeedupScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;
  final int initialStock50;
  final int initialStock25;

  const MarchSpeedupScreen({
    super.key,
    this.onToggleTheme,
    this.isDarkMode = true,
    this.initialStock50 = 0,
    this.initialStock25 = 0,
  });

  @override
  State<MarchSpeedupScreen> createState() => _MarchSpeedupScreenState();
}

class _MarchSpeedupScreenState extends State<MarchSpeedupScreen> {
  bool _isReverseMode = false;

  final _hoursController = TextEditingController(text: '0');
  final _minutesController = TextEditingController(text: '10');
  final _secondsController = TextEditingController(text: '0');

  final _targetHoursController = TextEditingController(text: '0');
  final _targetMinutesController = TextEditingController(text: '1');
  final _targetSecondsController = TextEditingController(text: '0');

  late final TextEditingController _stock50Controller;
  late final TextEditingController _stock25Controller;

  int _forwardSeconds = 600;
  final List<MarchSpeedupStep> _forwardSteps = [];

  int _reverseCurrentSeconds = 600;
  int _reverseTargetSeconds = 60;

  MarchSpeedupSelectionMode _selectionMode = MarchSpeedupSelectionMode.mix;
  MarchMixPreference _mixPreference = MarchMixPreference.balanced;
  MarchTargetArrivalMode _arrivalMode = MarchTargetArrivalMode.nearestBelow;
  int _maxWaitSeconds = MarchReverseSolver.defaultMaxWaitSeconds;

  @override
  void initState() {
    super.initState();
    _stock50Controller = TextEditingController(
      text: widget.initialStock50 > 0 ? '${widget.initialStock50}' : '',
    );
    _stock25Controller = TextEditingController(
      text: widget.initialStock25 > 0 ? '${widget.initialStock25}' : '',
    );
    if (widget.initialStock50 == 0 && widget.initialStock25 == 0) {
      _loadStockFromProfile();
    }
  }

  Future<void> _loadStockFromProfile() async {
    try {
      final stock = await LocalPlayerProfileRepository()
          .getDetailedSpeedupStock();
      if (!mounted) return;
      setState(() {
        if (_stock50Controller.text.trim().isEmpty &&
            stock.marchSpeedup50 > 0) {
          _stock50Controller.text = '${stock.marchSpeedup50}';
        }
        if (_stock25Controller.text.trim().isEmpty &&
            stock.marchSpeedup25 > 0) {
          _stock25Controller.text = '${stock.marchSpeedup25}';
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    _targetHoursController.dispose();
    _targetMinutesController.dispose();
    _targetSecondsController.dispose();
    _stock50Controller.dispose();
    _stock25Controller.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    final h = int.tryParse(_hoursController.text.trim()) ?? 0;
    final m = int.tryParse(_minutesController.text.trim()) ?? 0;
    final s = int.tryParse(_secondsController.text.trim()) ?? 0;
    final cur = (h * 3600) + (m * 60) + s;

    final th = int.tryParse(_targetHoursController.text.trim()) ?? 0;
    final tm = int.tryParse(_targetMinutesController.text.trim()) ?? 0;
    final ts = int.tryParse(_targetSecondsController.text.trim()) ?? 0;
    final tgt = (th * 3600) + (tm * 60) + ts;

    setState(() {
      _reverseCurrentSeconds = cur;
      _reverseTargetSeconds = tgt;
      if (_forwardSteps.isEmpty) {
        _forwardSeconds = cur;
      }
    });
  }

  void _applyForwardBoost(double factor) {
    if (_forwardSeconds <= 0) return;
    final before = _forwardSeconds;
    final after = factor == 0.50
        ? MarchSpeedupCalculatorEngine.apply50PercentBoost(before)
        : MarchSpeedupCalculatorEngine.apply25PercentBoost(before);
    setState(() {
      _forwardSeconds = after;
      _forwardSteps.add(
        MarchSpeedupStep(
          label: factor == 0.50 ? '50%' : '25%',
          reductionFactor: factor,
          beforeSeconds: before,
          afterSeconds: after,
          timestamp: DateTime.now().toUtc(),
        ),
      );
    });
  }

  void _undoForwardBoost() {
    if (_forwardSteps.isEmpty) return;
    setState(() {
      final last = _forwardSteps.removeLast();
      _forwardSeconds = last.beforeSeconds;
    });
  }

  void _reset() {
    setState(() {
      _hoursController.clear();
      _minutesController.clear();
      _secondsController.clear();
      _targetHoursController.clear();
      _targetMinutesController.clear();
      _targetSecondsController.clear();
      _forwardSeconds = 0;
      _forwardSteps.clear();
      _reverseCurrentSeconds = 0;
      _reverseTargetSeconds = 0;
    });
  }

  String _stockStatusLabel(int need50, int need25) {
    final hasStockInput =
        _stock50Controller.text.trim().isNotEmpty ||
        _stock25Controller.text.trim().isNotEmpty;
    if (!hasStockInput) return 'حساب نظري';
    final s50 = int.tryParse(_stock50Controller.text.trim()) ?? 0;
    final s25 = int.tryParse(_stock25Controller.text.trim()) ?? 0;
    final def50 = need50 > s50 ? need50 - s50 : 0;
    final def25 = need25 > s25 ? need25 - s25 : 0;
    if (def50 == 0 && def25 == 0) return 'يكفي المخزون';
    final parts = <String>[];
    if (def50 > 0) parts.add('نقص 50%: $def50');
    if (def25 > 0) parts.add('نقص 25%: $def25');
    return 'عجز (${parts.join('، ')})';
  }

  Future<void> _saveCurrentRecord() async {
    final nameCtrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حفظ حساب المسيرة محلياً', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'اسم السجل', isDense: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (name == null || name.isEmpty) return;

    final sol = _isReverseMode
        ? MarchReverseSolver.solve(
            currentSeconds: _reverseCurrentSeconds,
            targetSeconds: _reverseTargetSeconds,
            selectionMode: _selectionMode,
            mixPreference: _mixPreference,
            arrivalMode: _arrivalMode,
            maxWaitSeconds: _maxWaitSeconds,
          )
        : null;

    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey('march_speedup_records');
    final raw = prefs.getString(key);
    final list = raw != null ? (jsonDecode(raw) as List).cast<Map<String, dynamic>>() : <Map<String, dynamic>>[];

    list.insert(0, {
      'name': name,
      'mode': _isReverseMode ? 'reverse' : 'forward',
      'current_seconds': _isReverseMode ? _reverseCurrentSeconds : _forwardSeconds,
      'target_seconds': _reverseTargetSeconds,
      'selection_mode': _selectionMode.name,
      'mix_preference': _mixPreference.name,
      'arrival_mode': _arrivalMode.name,
      'wait_seconds': sol?.waitSeconds ?? 0,
      'final_seconds': sol?.finalSeconds ?? _forwardSeconds,
      'count_50': sol?.count50 ?? _forwardSteps.where((s) => s.reductionFactor == 0.5).length,
      'count_25': sol?.count25 ?? _forwardSteps.where((s) => s.reductionFactor == 0.25).length,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    if (list.length > 50) list.removeRange(50, list.length);
    await prefs.setString(key, jsonEncode(list));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ سجل "$name" محلياً.')),
      );
    }
  }

  Future<void> _showSavedRecordsDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey('march_speedup_records');
    final raw = prefs.getString(key);
    final list = raw != null ? (jsonDecode(raw) as List).cast<Map<String, dynamic>>() : <Map<String, dynamic>>[];
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سجلات المسيرة المحلية', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 360,
          child: list.isEmpty
              ? const Text('لا توجد سجلات محفوظة بعد.', style: TextStyle(fontSize: 13))
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final r = list[idx];
                    final cur = (r['current_seconds'] as num?)?.toInt() ?? 0;
                    final tgt = (r['target_seconds'] as num?)?.toInt() ?? 0;
                    return ListTile(
                      dense: true,
                      title: Text(r['name']?.toString() ?? 'سجل', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${MarchSpeedupCalculatorEngine.formatDuration(cur)} -> ${MarchSpeedupCalculatorEngine.formatDuration(tgt)}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      onTap: () {
                        setState(() {
                          _isReverseMode = r['mode'] == 'reverse';
                          _reverseCurrentSeconds = cur;
                          _reverseTargetSeconds = tgt;
                          _hoursController.text = '${cur ~/ 3600}';
                          _minutesController.text = '${(cur % 3600) ~/ 60}';
                          _secondsController.text = '${cur % 60}';
                          _targetHoursController.text = '${tgt ~/ 3600}';
                          _targetMinutesController.text = '${(tgt % 3600) ~/ 60}';
                          _targetSecondsController.text = '${tgt % 60}';
                          _forwardSeconds = cur;
                          _selectionMode = MarchSpeedupSelectionMode.values.firstWhere(
                            (e) => e.name == r['selection_mode'],
                            orElse: () => MarchSpeedupSelectionMode.mix,
                          );
                          _mixPreference = MarchMixPreference.values.firstWhere(
                            (e) => e.name == r['mix_preference'],
                            orElse: () => MarchMixPreference.balanced,
                          );
                          _arrivalMode = MarchTargetArrivalMode.values.firstWhere(
                            (e) => e.name == r['arrival_mode'],
                            orElse: () => MarchTargetArrivalMode.nearestBelow,
                          );
                        });
                        Navigator.of(ctx).pop();
                      },
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة ساعات المسيرة'),
        actions: [
          IconButton(
            key: const Key('march_reset_btn'),
            tooltip: 'تصفير المدخلات',
            icon: const Icon(Icons.refresh),
            onPressed: _reset,
          ),
          if (widget.onToggleTheme != null)
            IconButton(
              tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
              icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              ),
              onPressed: widget.onToggleTheme,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // التبديل بين الوضع الحالي (Forward) والوضع العكسي (Reverse)
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        key: const Key('march_mode_forward_tab'),
                        label: const Center(child: Text('الحالي (Forward)')),
                        selected: !_isReverseMode,
                        onSelected: (_) => setState(() => _isReverseMode = false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        key: const Key('march_mode_reverse_tab'),
                        label: const Center(child: Text('العكسي (Reverse)')),
                        selected: _isReverseMode,
                        onSelected: (_) => setState(() => _isReverseMode = true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                _buildTimeSection(
                  title: 'الوقت الحالي للمسيرة (ساعة : دقيقة : ثانية)',
                  hCtrl: _hoursController,
                  mCtrl: _minutesController,
                  sCtrl: _secondsController,
                  keyPrefix: 'march_current',
                  cardBg: cardBg,
                  borderColor: borderColor,
                ),
                const SizedBox(height: 12),

                if (!_isReverseMode) ...[
                  // الوضع 1: الحالي (Forward)
                  Card(
                    key: const Key('march_forward_card'),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'الوقت المتبقي الآن: ${MarchSpeedupCalculatorEngine.formatCompactArabic(_forwardSeconds)}',
                            key: const Key('march_forward_remaining_label'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBronze,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  key: const Key('march_forward_50_btn'),
                                  onPressed: _forwardSeconds > 0
                                      ? () => _applyForwardBoost(0.50)
                                      : null,
                                  icon: const Icon(Icons.bolt, size: 18),
                                  label: const Text('تسريع 50%'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  key: const Key('march_forward_25_btn'),
                                  onPressed: _forwardSeconds > 0
                                      ? () => _applyForwardBoost(0.25)
                                      : null,
                                  icon: const Icon(Icons.speed, size: 18),
                                  label: const Text('تسريع 25%'),
                                ),
                              ),
                              if (_forwardSteps.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                IconButton(
                                  key: const Key('march_forward_undo_btn'),
                                  tooltip: 'تراجع',
                                  onPressed: _undoForwardBoost,
                                  icon: const Icon(Icons.undo),
                                ),
                              ],
                            ],
                          ),
                          if (_forwardSteps.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                key: const Key('march_forward_steps_table'),
                                headingRowHeight: 34,
                                dataRowMinHeight: 34,
                                dataRowMaxHeight: 38,
                                columnSpacing: 18,
                                columns: const [
                                  DataColumn(label: Text('#')),
                                  DataColumn(label: Text('التسريع')),
                                  DataColumn(label: Text('قبل')),
                                  DataColumn(label: Text('بعد')),
                                ],
                                rows: List.generate(_forwardSteps.length, (i) {
                                  final st = _forwardSteps[i];
                                  return DataRow(
                                    cells: [
                                      DataCell(Text('${i + 1}')),
                                      DataCell(Text(st.label)),
                                      DataCell(
                                        Text(
                                          MarchSpeedupCalculatorEngine
                                              .formatCompactArabic(st.beforeSeconds),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          MarchSpeedupCalculatorEngine
                                              .formatCompactArabic(st.afterSeconds),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                }),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  // الوضع 2: العكسي (Reverse)
                  _buildTimeSection(
                    title: 'زمن الوصول المستهدف (ساعة : دقيقة : ثانية)',
                    hCtrl: _targetHoursController,
                    mCtrl: _targetMinutesController,
                    sCtrl: _targetSecondsController,
                    keyPrefix: 'march_target',
                    cardBg: cardBg,
                    borderColor: borderColor,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('march_stock_50_field'),
                            controller: _stock50Controller,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'رصيد 50% (اختياري)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            key: const Key('march_stock_25_field'),
                            controller: _stock25Controller,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'رصيد 25% (اختياري)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<MarchSpeedupSelectionMode>(
                                key: const Key('march_selection_mode_dd'),
                                initialValue: _selectionMode,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'نوع التسريع',
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: MarchSpeedupSelectionMode.only50, child: Text('50% فقط', style: TextStyle(fontSize: 12))),
                                  DropdownMenuItem(value: MarchSpeedupSelectionMode.only25, child: Text('25% فقط', style: TextStyle(fontSize: 12))),
                                  DropdownMenuItem(value: MarchSpeedupSelectionMode.mix, child: Text('مزيج (50% + 25%)', style: TextStyle(fontSize: 12))),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _selectionMode = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<MarchTargetArrivalMode>(
                                key: const Key('march_arrival_mode_dd'),
                                initialValue: _arrivalMode,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'طريقة الوصول',
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: MarchTargetArrivalMode.exact, child: Text('المطابقة التامة', style: TextStyle(fontSize: 12))),
                                  DropdownMenuItem(value: MarchTargetArrivalMode.nearestAbove, child: Text('أقرب وقت أعلى', style: TextStyle(fontSize: 12))),
                                  DropdownMenuItem(value: MarchTargetArrivalMode.nearestBelow, child: Text('أقرب وقت أقل', style: TextStyle(fontSize: 12))),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _arrivalMode = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        if (_selectionMode == MarchSpeedupSelectionMode.mix ||
                            _arrivalMode == MarchTargetArrivalMode.exact) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (_selectionMode == MarchSpeedupSelectionMode.mix)
                                Expanded(
                                  child: DropdownButtonFormField<MarchMixPreference>(
                                    key: const Key('march_mix_pref_dd'),
                                    initialValue: _mixPreference,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'تفضيل المزيج',
                                      isDense: true,
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: MarchMixPreference.prefer50, child: Text('تفضيل 50%', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: MarchMixPreference.prefer25, child: Text('تفضيل 25%', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: MarchMixPreference.balanced, child: Text('التوازن بين النوعين', style: TextStyle(fontSize: 12))),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setState(() => _mixPreference = v);
                                    },
                                  ),
                                ),
                              if (_selectionMode == MarchSpeedupSelectionMode.mix &&
                                  _arrivalMode == MarchTargetArrivalMode.exact)
                                const SizedBox(width: 8),
                              if (_arrivalMode == MarchTargetArrivalMode.exact)
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    key: const Key('march_max_wait_dd'),
                                    initialValue: _maxWaitSeconds,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'حد الانتظار',
                                      isDense: true,
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 60, child: Text('حتى 60 ثانية', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 120, child: Text('حتى 120 ثانية', style: TextStyle(fontSize: 12))),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setState(() => _maxWaitSeconds = v);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('march_save_record_btn'),
                                onPressed: _saveCurrentRecord,
                                icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                                label: const Text('حفظ باسم', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('march_open_records_btn'),
                                onPressed: _showSavedRecordsDialog,
                                icon: const Icon(Icons.history, size: 16),
                                label: const Text('السجل المحلي', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final sol = MarchReverseSolver.solve(
                        currentSeconds: _reverseCurrentSeconds,
                        targetSeconds: _reverseTargetSeconds,
                        selectionMode: _selectionMode,
                        mixPreference: _mixPreference,
                        arrivalMode: _arrivalMode,
                        maxWaitSeconds: _maxWaitSeconds,
                      );
                      return Card(
                        key: const Key('march_plan_result_card'),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'النتيجة المناسبة لاختياراتك',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      MarchSpeedupCalculatorEngine.formatDuration(sol.finalSeconds),
                                      key: const Key('march_reverse_final_time'),
                                      style: AppTheme.numericStyle(context, fontSize: 14, fontWeight: FontWeight.w400),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusDanger.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '50%: ${sol.count50}',
                                      key: const Key('march_reverse_count_50'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                        color: Color(0xFF111827),
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.lightPrimary.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '25%: ${sol.count25}',
                                      key: const Key('march_reverse_count_25'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                        color: Color(0xFF111827),
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'الإجمالي: ${sol.totalClicks} ضغطة • ${_stockStatusLabel(sol.count50, sol.count25)}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              if (sol.noteArabic != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.lightPrimarySoft,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    sol.noteArabic!,
                                    key: const Key('march_reverse_note'),
                                    style: const TextStyle(fontSize: 12, color: AppColors.lightTextPrimary),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              if (sol.found && sol.steps.isNotEmpty)
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: DataTable(
                                    key: const Key('march_reverse_plan_table'),
                                    headingRowHeight: 34,
                                    dataRowMinHeight: 36,
                                    dataRowMaxHeight: 42,
                                    columnSpacing: 16,
                                    horizontalMargin: 8,
                                    columns: const [
                                      DataColumn(label: Text('الخطوة')),
                                      DataColumn(label: Text('النوع')),
                                      DataColumn(label: Text('قبل')),
                                      DataColumn(label: Text('بعد')),
                                    ],
                                    rows: sol.steps.map((s) {
                                      final is50 = s.boostPercent == 50;
                                      return DataRow(
                                        cells: [
                                          DataCell(Text('${s.stepNumber}', style: AppTheme.numericStyle(context, fontSize: 12))),
                                          DataCell(
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: (is50 ? AppColors.statusDanger : AppColors.lightPrimary).withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                '${s.boostPercent}%',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: is50 ? AppColors.statusDanger : AppColors.lightPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Directionality(
                                              textDirection: TextDirection.ltr,
                                              child: Text(
                                                MarchSpeedupCalculatorEngine.formatDuration(s.beforeSeconds),
                                                style: AppTheme.numericStyle(context, fontSize: 12),
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Directionality(
                                              textDirection: TextDirection.ltr,
                                              child: Text(
                                                MarchSpeedupCalculatorEngine.formatDuration(s.afterSeconds),
                                                style: AppTheme.numericStyle(context, fontSize: 12),
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                                )
                              else if (sol.found)
                                const Text(
                                  'الوقت الحالي يحقق الشرط دون الحاجة لضغطات إضافية.',
                                  key: Key('march_reverse_plan_table'),
                                  style: TextStyle(fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimeSection({
    required String title,
    required TextEditingController hCtrl,
    required TextEditingController mCtrl,
    required TextEditingController sCtrl,
    required String keyPrefix,
    required Color cardBg,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: Key('${keyPrefix}_h'),
                  controller: hCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    color: Color(0xFF111827),
                    fontWeight: FontWeight.w400,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    labelText: 'ساعة',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _onInputChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('${keyPrefix}_m'),
                  controller: mCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    color: Color(0xFF111827),
                    fontWeight: FontWeight.w400,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    labelText: 'دقيقة',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _onInputChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('${keyPrefix}_s'),
                  controller: sCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    color: Color(0xFF111827),
                    fontWeight: FontWeight.w400,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    labelText: 'ثانية',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _onInputChanged(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
