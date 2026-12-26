import 'package:flutter/material.dart';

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

  @override
  void initState() {
    super.initState();
    _stock50Controller = TextEditingController(
      text: widget.initialStock50 > 0 ? '${widget.initialStock50}' : '',
    );
    _stock25Controller = TextEditingController(
      text: widget.initialStock25 > 0 ? '${widget.initialStock25}' : '',
    );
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

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final plan = MarchSpeedupCalculatorEngine.calculateOptimalPlan(
      currentSeconds: _reverseCurrentSeconds,
      targetSeconds: _reverseTargetSeconds,
    );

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
                  const SizedBox(height: 14),
                  Card(
                    key: const Key('march_plan_result_card'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'جدول الخطة المثلى للوصول للمستهدف',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              key: const Key('march_reverse_plan_table'),
                              headingRowHeight: 36,
                              dataRowMinHeight: 40,
                              dataRowMaxHeight: 48,
                              columnSpacing: 14,
                              horizontalMargin: 10,
                              columns: const [
                                DataColumn(label: Text('الخيار')),
                                DataColumn(label: Text('الضغطات')),
                                DataColumn(label: Text('الوقت المتوقع')),
                                DataColumn(label: Text('المخزون')),
                              ],
                              rows: [
                                DataRow(
                                  cells: [
                                    const DataCell(Text('50% فقط')),
                                    DataCell(
                                      Text(
                                        '${plan.clicks50Only} ضغطة',
                                        key: const Key('march_plan_50_only'),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        MarchSpeedupCalculatorEngine
                                            .formatCompactArabic(
                                          plan.finalSeconds50Only,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(_stockStatusLabel(plan.clicks50Only, 0)),
                                    ),
                                  ],
                                ),
                                DataRow(
                                  cells: [
                                    const DataCell(Text('25% فقط')),
                                    DataCell(
                                      Text(
                                        '${plan.clicks25Only} ضغطة',
                                        key: const Key('march_plan_25_only'),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        MarchSpeedupCalculatorEngine
                                            .formatCompactArabic(
                                          plan.finalSeconds25Only,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(_stockStatusLabel(0, plan.clicks25Only)),
                                    ),
                                  ],
                                ),
                                DataRow(
                                  cells: [
                                    const DataCell(
                                      Text(
                                        'الميكس الأمثل',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.statusSuccess,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${plan.mixClicks50}×50% + ${plan.mixClicks25}×25%',
                                        key: const Key('march_plan_optimal_mix'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${MarchSpeedupCalculatorEngine.formatCompactArabic(plan.mixFinalSeconds)} (فارق ${plan.mixWasteSeconds}ث)',
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        _stockStatusLabel(
                                          plan.mixClicks50,
                                          plan.mixClicks25,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
                  keyboardType: TextInputType.number,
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
                  keyboardType: TextInputType.number,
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
                  keyboardType: TextInputType.number,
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
