import 'package:flutter/material.dart';

import '../../theme.dart';
import '../monster_energy_calculator_engine.dart';

/// شاشة حاسبة طاقة الوحوش والخبرة والجرعات
class MonsterEnergyScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const MonsterEnergyScreen({
    super.key,
    this.onToggleTheme,
    this.isDarkMode = true,
  });

  @override
  State<MonsterEnergyScreen> createState() => _MonsterEnergyScreenState();
}

class _MonsterEnergyScreenState extends State<MonsterEnergyScreen> {
  int _monsterLevel = 20;
  final _currentStaminaController = TextEditingController(text: '120');
  final _staminaReductionController = TextEditingController(text: '0');
  final _potion10Controller = TextEditingController(text: '0');
  final _potion50Controller = TextEditingController(text: '0');
  final _potion100Controller = TextEditingController(text: '0');
  final _targetXpController = TextEditingController(text: '0');

  MonsterEnergyResult? _result;

  @override
  void initState() {
    super.initState();
    _recalculate();
  }

  @override
  void dispose() {
    _currentStaminaController.dispose();
    _staminaReductionController.dispose();
    _potion10Controller.dispose();
    _potion50Controller.dispose();
    _potion100Controller.dispose();
    _targetXpController.dispose();
    super.dispose();
  }

  void _recalculate() {
    final curStamina =
        int.tryParse(_currentStaminaController.text.trim()) ?? 120;
    final reduction =
        int.tryParse(_staminaReductionController.text.trim()) ?? 0;
    final p10 = int.tryParse(_potion10Controller.text.trim()) ?? 0;
    final p50 = int.tryParse(_potion50Controller.text.trim()) ?? 0;
    final p100 = int.tryParse(_potion100Controller.text.trim()) ?? 0;
    final targetXp = int.tryParse(_targetXpController.text.trim()) ?? 0;

    final res = MonsterEnergyCalculatorEngine.calculate(
      monsterLevel: _monsterLevel,
      currentStamina: curStamina,
      staminaReductionPercent: reduction,
      potion10Count: p10,
      potion50Count: p50,
      potion100Count: p100,
      targetXp: targetXp,
    );

    setState(() {
      _result = res;
    });
  }

  void _reset() {
    setState(() {
      _monsterLevel = 20;
      _currentStaminaController.text = '120';
      _staminaReductionController.text = '0';
      _potion10Controller.text = '0';
      _potion50Controller.text = '0';
      _potion100Controller.text = '0';
      _targetXpController.text = '0';
    });
    _recalculate();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    final res = _result;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حاسبة طاقة الوحوش والخبرة'),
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
                // بطاقة مستوى الوحش وتكلفة الضربة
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'مستوى الوحش المستهدف',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBronze.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'المستوى $_monsterLevel',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryBronze,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _monsterLevel.toDouble(),
                        min: 1,
                        max: 35,
                        divisions: 34,
                        label: 'مستوى $_monsterLevel',
                        activeColor: AppColors.primaryBronze,
                        onChanged: (val) {
                          setState(() => _monsterLevel = val.round());
                          _recalculate();
                        },
                      ),
                      if (res != null) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'تكلفة الضربة: ${res.effectiveStaminaPerMonster} طاقة (أساسي: ${res.baseStaminaPerMonster})',
                              style: TextStyle(fontSize: 11, color: textMuted),
                            ),
                            Text(
                              'الخبرة التقريبية: ${res.xpPerMonster} XP',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.statusSuccess,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // بطاقة مخزون الطاقة الحالي والتخفيض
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
                        'بيانات الطاقة والخصومات',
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
                              controller: _currentStaminaController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'رصيد الطاقة الحالي',
                                hintText: 'مثال: 120',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _recalculate(),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _staminaReductionController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'نسبة تخفيض استهلاك الطاقة %',
                                hintText: 'مثال: 15',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _recalculate(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'جرعات الطاقة في الحقيبة (Stamina Potions)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _potion10Controller,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'جرعة 10 طاقة',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _recalculate(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _potion50Controller,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'جرعة 50 طاقة',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _recalculate(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _potion100Controller,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'جرعة 100 طاقة',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => _recalculate(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _targetXpController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الخبرة المستهدفة XP للترقية (اختياري)',
                          hintText: 'مثال: 50000',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _recalculate(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // بطاقة النتائج الحسابية
                if (res != null) ...[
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'إجمالي الطاقة المتاحة مع الجرعات',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: textMuted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${res.totalStaminaAvailable} نقطة',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryBronze,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'عدد الهجمات الممكنة فوراً',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: textMuted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${res.possibleAttacks} هجمة',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.statusSuccess,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'الطاقة الفائضة بعد الهجمات:',
                              style: TextStyle(fontSize: 12, color: textMuted),
                            ),
                            Text(
                              '${res.remainingStaminaAfterAttacks} طاقة',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'الوقت المتبقي حتى امتلاء الطاقة (120/120):',
                              style: TextStyle(fontSize: 12, color: textMuted),
                            ),
                            Text(
                              '${res.timeToFullRecovery.inHours}س ${res.timeToFullRecovery.inMinutes % 60}د',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        if (res.targetXp > 0) ...[
                          const Divider(height: 20),
                          const Text(
                            'متطلبات تحقيق هدف الخبرة:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppColors.primaryBronze,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'عدد الوحوش المطلوب هزيمتها:',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                ),
                              ),
                              Text(
                                '${res.attacksNeededForTargetXp} وحش',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'إجمالي الطاقة المطلوبة للهدف:',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                ),
                              ),
                              Text(
                                '${res.staminaNeededForTargetXp} طاقة',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          if (res.additionalStaminaDeficit > 0) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'عجز الطاقة:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.statusDanger,
                                  ),
                                ),
                                Text(
                                  '${res.additionalStaminaDeficit} طاقة',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.statusDanger,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'الجرعات الإضافية المقدرة (50 طاقة):',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textMuted,
                                  ),
                                ),
                                Text(
                                  'حوالي ${res.potionsNeeded} جرعة',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.orange,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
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
