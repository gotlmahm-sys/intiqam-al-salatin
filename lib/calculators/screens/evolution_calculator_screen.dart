import 'package:flutter/material.dart';
import '../../theme.dart';
import '../models/evolution_models.dart';
import '../services/evolution_lookup_service.dart';

/// شاشة حاسبة التطور والأبحاث للاعبين والمنسقين
class EvolutionCalculatorScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const EvolutionCalculatorScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<EvolutionCalculatorScreen> createState() => _EvolutionCalculatorScreenState();
}

class _EvolutionCalculatorScreenState extends State<EvolutionCalculatorScreen> {
  final _lookupService = EvolutionLookupService();
  EvolutionType _selectedType = EvolutionType.infantryDefense;
  int _fromLevel = 1;
  int _toLevel = 5;

  EvolutionCalculationResult? _result;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _calculate();
  }

  Future<void> _calculate() async {
    setState(() => _isLoading = true);
    final res = await _lookupService.calculateCost(
      type: _selectedType,
      fromLevel: _fromLevel,
      toLevel: _toLevel,
    );
    if (mounted) {
      setState(() {
        _result = res;
        _isLoading = false;
      });
    }
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(1)}K';
    }
    return number.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context)
            ? const BackButton()
            : null,
        title: const Text('حاسبة مراحل التطور والأبحاث'),
        actions: [
          IconButton(
            tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isLoading) const LinearProgressIndicator(),
            // بطاقة خيارات الحساب
            Card(
              color: cardBg,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: borderColor),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تحديد مسار البحث والمستويات',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<EvolutionType>(
                      initialValue: _selectedType,
                      decoration: const InputDecoration(
                        labelText: 'مسار التطور',
                        border: OutlineInputBorder(),
                      ),
                      items: EvolutionType.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedType = val);
                          _calculate();
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _fromLevel,
                            decoration: const InputDecoration(
                              labelText: 'المستوى الحالي',
                              border: OutlineInputBorder(),
                            ),
                            items: List.generate(20, (i) => i + 1)
                                .map((lvl) => DropdownMenuItem(value: lvl, child: Text('مستوى $lvl')))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _fromLevel = val;
                                  if (_toLevel <= _fromLevel) _toLevel = _fromLevel + 1;
                                });
                                _calculate();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _toLevel,
                            decoration: const InputDecoration(
                              labelText: 'المستوى المستهدف',
                              border: OutlineInputBorder(),
                            ),
                            items: List.generate(25, (i) => i + 1)
                                .where((lvl) => lvl > _fromLevel)
                                .map((lvl) => DropdownMenuItem(value: lvl, child: Text('مستوى $lvl')))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _toLevel = val);
                                _calculate();
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // تنبيه البيانات الناقصة إن وُجدت
            if (_result?.hasMissingData == true) ...[
              Card(
                color: Colors.amber.withValues(alpha: 0.15),
                shape: RoundedRectangleBorder(
                  side: const BorderSide(color: Colors.amber),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'تنبيه: المستويات (${_result!.missingLevels.join(', ')}) غير مؤكدة أو تحتاج اعتماداً من المالك. تم حساب المستويات المؤكدة فقط.',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // بطاقة النتائج
            if (_result != null) ...[
              Card(
                color: cardBg,
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: borderColor),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'الموارد والوقت المطلوب',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBronze.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '+${_result!.totalBonusGained.toStringAsFixed(1)}% مكافأة',
                              style: const TextStyle(
                                color: AppColors.primaryBronze,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      _buildResourceRow('الخشب', _result!.totalWood, Icons.forest, Colors.brown),
                      _buildResourceRow('الحجر', _result!.totalStone, Icons.terrain, Colors.grey),
                      _buildResourceRow('الحديد', _result!.totalIron, Icons.hardware, Colors.blueGrey),
                      _buildResourceRow('الذهب', _result!.totalGold, Icons.monetization_on, Colors.amber),
                      const Divider(height: 24),
                      Row(
                        children: [
                          const Icon(Icons.timer, color: AppColors.primaryBronze, size: 22),
                          const SizedBox(width: 8),
                          const Text('إجمالي مدة البحث:', style: TextStyle(fontWeight: FontWeight.bold)),
                          const Spacer(),
                          Text(
                            _result!.formattedDuration,
                            style: const TextStyle(
                              color: AppColors.primaryBronze,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResourceRow(String label, int amount, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Text(label),
          const Spacer(),
          Text(
            _formatNumber(amount),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(width: 4),
          Text(
            '($amount)',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
