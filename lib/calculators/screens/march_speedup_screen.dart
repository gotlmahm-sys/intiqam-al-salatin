import 'package:flutter/material.dart';

import '../../theme.dart';
import '../march_speedup_calculator_engine.dart';

/// شاشة حاسبة تسريعات المسيرة والوصول
class MarchSpeedupScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const MarchSpeedupScreen({
    super.key,
    this.onToggleTheme,
    this.isDarkMode = true,
  });

  @override
  State<MarchSpeedupScreen> createState() => _MarchSpeedupScreenState();
}

class _MarchSpeedupScreenState extends State<MarchSpeedupScreen> {
  final _hoursController = TextEditingController();
  final _minutesController = TextEditingController();
  final _secondsController = TextEditingController();

  // إحداثيات
  final _fromXController = TextEditingController(text: '500');
  final _fromYController = TextEditingController(text: '500');
  final _toXController = TextEditingController(text: '520');
  final _toYController = TextEditingController(text: '515');
  final _speedBonusController = TextEditingController(text: '0');

  int _currentSeconds = 0;
  int _initialSeconds = 0;
  final List<MarchSpeedupStep> _history = [];
  bool _useCoordinatesMode = false;

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    _fromXController.dispose();
    _fromYController.dispose();
    _toXController.dispose();
    _toYController.dispose();
    _speedBonusController.dispose();
    super.dispose();
  }

  void _setBaseTime() {
    final h = int.tryParse(_hoursController.text.trim()) ?? 0;
    final m = int.tryParse(_minutesController.text.trim()) ?? 0;
    final s = int.tryParse(_secondsController.text.trim()) ?? 0;

    final total = (h * 3600) + (m * 60) + s;
    setState(() {
      _initialSeconds = total;
      _currentSeconds = total;
      _history.clear();
    });
  }

  void _calculateFromCoordinates() {
    final x1 = int.tryParse(_fromXController.text.trim()) ?? 0;
    final y1 = int.tryParse(_fromYController.text.trim()) ?? 0;
    final x2 = int.tryParse(_toXController.text.trim()) ?? 0;
    final y2 = int.tryParse(_toYController.text.trim()) ?? 0;
    final bonus = double.tryParse(_speedBonusController.text.trim()) ?? 0.0;

    final result = MarchSpeedupCalculatorEngine.calculateCoordinateMarch(
      x1: x1,
      y1: y1,
      x2: x2,
      y2: y2,
      speedBonusPercent: bonus,
    );

    setState(() {
      _initialSeconds = result.marchDurationSeconds;
      _currentSeconds = result.marchDurationSeconds;
      _history.clear();

      final h = result.marchDurationSeconds ~/ 3600;
      final m = (result.marchDurationSeconds % 3600) ~/ 60;
      final s = result.marchDurationSeconds % 60;
      _hoursController.text = h.toString();
      _minutesController.text = m.toString();
      _secondsController.text = s.toString();
    });
  }

  void _applyBoost(double factor, String label) {
    if (_currentSeconds <= 0) return;
    final before = _currentSeconds;
    final after = factor == 0.25
        ? MarchSpeedupCalculatorEngine.apply25PercentBoost(before)
        : MarchSpeedupCalculatorEngine.apply50PercentBoost(before);

    final step = MarchSpeedupStep(
      label: label,
      reductionFactor: factor,
      beforeSeconds: before,
      afterSeconds: after,
      timestamp: DateTime.now().toUtc(),
    );

    setState(() {
      _currentSeconds = after;
      _history.insert(0, step);
    });
  }

  void _undoLastBoost() {
    if (_history.isEmpty) return;
    setState(() {
      final last = _history.removeAt(0);
      _currentSeconds = last.beforeSeconds;
    });
  }

  void _reset() {
    setState(() {
      _hoursController.clear();
      _minutesController.clear();
      _secondsController.clear();
      _currentSeconds = 0;
      _initialSeconds = 0;
      _history.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    final arrivalUtc = MarchSpeedupCalculatorEngine.calculateArrivalTime(
      secondsRemaining: _currentSeconds,
    );
    final arrivalLocal = arrivalUtc.toLocal();

    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة تسريعات المسيرة والوصول'),
        actions: [
          IconButton(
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
                // بطاقة التبديل بين إدخال الوقت المباشر أو حساب المسافة من الإحداثيات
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
                        child: ChoiceChip(
                          label: const Text('إدخال مدة المسيرة مباشرة'),
                          selected: !_useCoordinatesMode,
                          onSelected: (val) =>
                              setState(() => _useCoordinatesMode = !val),
                          selectedColor: AppColors.primaryBronze.withValues(
                            alpha: 0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('حساب من الإحداثيات (X, Y)'),
                          selected: _useCoordinatesMode,
                          onSelected: (val) =>
                              setState(() => _useCoordinatesMode = val),
                          selectedColor: AppColors.primaryBronze.withValues(
                            alpha: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (_useCoordinatesMode) ...[
                  // نموذج الإحداثيات
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'حساب المسافة والزمن التقديري من إحداثيات الخريطة',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _fromXController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'نقطة الانطلاق X',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _fromYController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'نقطة الانطلاق Y',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _toXController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'الهدف X',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _toYController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'الهدف Y',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _speedBonusController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'مكافأة سرعة المسيرة % (عتاد/أبحاث)',
                            hintText: 'مثال: 35',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _calculateFromCoordinates,
                          icon: const Icon(Icons.calculate_outlined, size: 16),
                          label: const Text('احتساب مدة المسيرة'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBronze,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // بطاقة إدخال مدة المسيرة الأساسية
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'مدة المسيرة الابتدائية قبل التسريع',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _hoursController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'ساعات',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _setBaseTime(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _minutesController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'دقائق',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _setBaseTime(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _secondsController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'ثواني',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _setBaseTime(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // بطاقة النتيجة الحالية والوقت المتبقي
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primaryBronze.withValues(alpha: 0.15),
                        cardBg,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primaryBronze.withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'الوقت المتبقي للوصول',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        MarchSpeedupCalculatorEngine.formatDuration(
                          _currentSeconds,
                        ),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          color: AppColors.primaryBronze,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '($_currentSeconds ثانية كاملة • البداية: ${MarchSpeedupCalculatorEngine.formatDuration(_initialSeconds)})',
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              Text(
                                'وقت الوصول (توقيت الخادم UTC)',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: textMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${arrivalUtc.hour.toString().padLeft(2, '0')}:${arrivalUtc.minute.toString().padLeft(2, '0')}:${arrivalUtc.second.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              Text(
                                'وقت الوصول (التوقيت المحلي)',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: textMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${arrivalLocal.hour.toString().padLeft(2, '0')}:${arrivalLocal.minute.toString().padLeft(2, '0')}:${arrivalLocal.second.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // أزرار ضغطات التسريع 25% و 50%
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('boost_25_btn'),
                        onPressed: _currentSeconds > 0
                            ? () => _applyBoost(0.25, 'تسريع مسيرة 25%')
                            : null,
                        icon: const Icon(Icons.flash_on, size: 18),
                        label: const Text(
                          'ضغطة 25% (-25%)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('boost_50_btn'),
                        onPressed: _currentSeconds > 0
                            ? () => _applyBoost(0.50, 'تسريع مسيرة 50%')
                            : null,
                        icon: const Icon(Icons.bolt, size: 18),
                        label: const Text(
                          'ضغطة 50% (-50%)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange.shade800,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (_history.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _undoLastBoost,
                      icon: const Icon(Icons.undo, size: 16),
                      label: const Text('تراجع عن آخر ضغطة'),
                    ),
                  ),

                const SizedBox(height: 16),

                // سجل ضغطات التسريع
                if (_history.isNotEmpty) ...[
                  Text(
                    'سجل تسريعات المسيرة (${_history.length} ضغطات)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _history.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: borderColor),
                      itemBuilder: (ctx, idx) {
                        final step = _history[idx];
                        return ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 12,
                            backgroundColor: step.reductionFactor == 0.5
                                ? Colors.orange.shade800.withValues(alpha: 0.2)
                                : Colors.amber.shade700.withValues(alpha: 0.2),
                            child: Text(
                              step.reductionFactor == 0.5 ? '50' : '25',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: step.reductionFactor == 0.5
                                    ? Colors.orange.shade800
                                    : Colors.amber.shade800,
                              ),
                            ),
                          ),
                          title: Text(
                            step.label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            'من ${MarchSpeedupCalculatorEngine.formatDuration(step.beforeSeconds)} إلى ${MarchSpeedupCalculatorEngine.formatDuration(step.afterSeconds)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                            ),
                          ),
                          trailing: Text(
                            '-${step.beforeSeconds - step.afterSeconds}ث',
                            style: const TextStyle(
                              color: AppColors.statusSuccess,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        );
                      },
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
}
