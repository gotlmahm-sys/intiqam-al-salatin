import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../models/opponent_report_models.dart';
import '../models/war_models.dart';
import '../services/opponent_analysis_engine.dart';

/// شاشة تحليل تقرير الخصم واقتراح التشكيلة العسكرية المثلى
class OpponentFormationAdvisorScreen extends StatefulWidget {
  final String warId;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const OpponentFormationAdvisorScreen({
    super.key,
    required this.warId,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<OpponentFormationAdvisorScreen> createState() =>
      _OpponentFormationAdvisorScreenState();
}

class _OpponentFormationAdvisorScreenState
    extends State<OpponentFormationAdvisorScreen> {
  final _engine = OpponentAnalysisEngine();
  Uint8List? _reportImageBytes;
  final String _imageFileName = 'scout_report_k808.png';
  bool _isAnalyzing = false;

  OpponentCombatReport? _report;
  List<FormationRecommendation> _recommendations = [];

  final _kdNumberController = TextEditingController(text: '808');
  final _leaderController = TextEditingController(text: 'سفاح الممالك');
  int _infantryTrait = 4;
  int _archersTrait = 5;
  int _cavalryTrait = 2;

  @override
  void initState() {
    super.initState();
    _reportImageBytes = Uint8List.fromList(
      List.generate(1024 * 12, (i) => (i * 3) % 256),
    );
    _analyzeReport();
  }

  @override
  void dispose() {
    _kdNumberController.dispose();
    _leaderController.dispose();
    super.dispose();
  }

  Future<void> _analyzeReport() async {
    if (_reportImageBytes == null) return;
    setState(() => _isAnalyzing = true);

    final rep = await _engine.extractReportFromImage(
      imageBytes: _reportImageBytes!,
      fileName: _imageFileName,
      warId: widget.warId,
      fallbackKingdomNumber: int.tryParse(_kdNumberController.text),
      fallbackLeaderName: _leaderController.text,
    );

    final recs = _engine.recommendFormations(report: rep);

    if (mounted) {
      setState(() {
        _report = rep;
        _recommendations = recs;
        _infantryTrait = rep.traits.infantry;
        _archersTrait = rep.traits.archers;
        _cavalryTrait = rep.traits.cavalry;
        _isAnalyzing = false;
      });
    }
  }

  void _recalculate() {
    if (_report == null) return;
    final updatedReport = _report!.copyWith(
      opponentKingdomNumber: int.tryParse(_kdNumberController.text) ?? 808,
      opponentName: _leaderController.text,
      traits: OpponentTraits(
        infantry: _infantryTrait,
        archers: _archersTrait,
        cavalry: _cavalryTrait,
      ),
    );

    final recs = _engine.recommendFormations(report: updatedReport);
    setState(() {
      _report = updatedReport;
      _recommendations = recs;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('مستشار التشكيلات العسكرية للخصم'),
        actions: [
          IconButton(
            tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isAnalyzing) const LinearProgressIndicator(),
            // بطاقة التقرير المرفوع والمصدر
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
                          '1. تقرير استطلاع العدو',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Chip(
                          avatar: const Icon(
                            Icons.verified,
                            size: 16,
                            color: Colors.green,
                          ),
                          label: Text(
                            _imageFileName,
                            style: const TextStyle(fontSize: 11),
                          ),
                          backgroundColor: Colors.green.withValues(alpha: 0.1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('opp_kingdom_input'),
                            controller: _kdNumberController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'مملكة الخصم',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => _recalculate(),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            key: const Key('opp_leader_input'),
                            controller: _leaderController,
                            decoration: const InputDecoration(
                              labelText: 'اسم قائد الخصم',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => _recalculate(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'خصائص الخصم المستخرجة (0 إلى 5):',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildTraitSelector('مشاة', _infantryTrait, (val) {
                          setState(() => _infantryTrait = val);
                          _recalculate();
                        }),
                        _buildTraitSelector('رماة', _archersTrait, (val) {
                          setState(() => _archersTrait = val);
                          _recalculate();
                        }),
                        _buildTraitSelector('فرسان', _cavalryTrait, (val) {
                          setState(() => _cavalryTrait = val);
                          _recalculate();
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // قائمة التشكيلات المقترحة
            if (_recommendations.isNotEmpty) ...[
              const Text(
                '2. التشكيلات المقترحة ونقاط التفوق التكتيكي',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              // التشكيلة الأساسية
              _buildFormationCard(
                _recommendations.first,
                isPrimary: true,
                cardBg: cardBg,
                borderColor: borderColor,
              ),
              const SizedBox(height: 12),

              // التشكيلات البديلة
              if (_recommendations.length > 1) ...[
                const Text(
                  'تشكيلات بديلة:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                ..._recommendations
                    .skip(1)
                    .map(
                      (rec) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildFormationCard(
                          rec,
                          isPrimary: false,
                          cardBg: cardBg,
                          borderColor: borderColor,
                        ),
                      ),
                    ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTraitSelector(
    String label,
    int value,
    ValueChanged<int> onChanged,
  ) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        DropdownButton<int>(
          value: value,
          items: List.generate(
            6,
            (i) => DropdownMenuItem(value: i, child: Text('$i / 5')),
          ),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _buildFormationCard(
    FormationRecommendation rec, {
    required bool isPrimary,
    required Color cardBg,
    required Color borderColor,
  }) {
    return Card(
      color: isPrimary
          ? (widget.isDarkMode
                ? const Color(0xFF1E293B)
                : const Color(0xFFF0FDF4))
          : cardBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: isPrimary ? Colors.green : borderColor,
          width: isPrimary ? 2 : 1,
        ),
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
                Row(
                  children: [
                    Icon(
                      isPrimary ? Icons.star : Icons.shield,
                      color: isPrimary ? Colors.amber : Colors.blueGrey,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      rec.formationTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isPrimary ? Colors.green[800] : null,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'أفضلية: ${rec.tacticalAdvantageScore.toInt()}%',
                    style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // شريط نسب التشكيلة
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 22,
                child: Row(
                  children: [
                    if (rec.infantryRatio > 0)
                      Expanded(
                        flex: (rec.infantryRatio * 100).toInt(),
                        child: Container(
                          color: Colors.blue[700],
                          alignment: Alignment.center,
                          child: Text(
                            'مشاة ${rec.infantryPercent}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    if (rec.cavalryRatio > 0)
                      Expanded(
                        flex: (rec.cavalryRatio * 100).toInt(),
                        child: Container(
                          color: Colors.amber[800],
                          alignment: Alignment.center,
                          child: Text(
                            'فرسان ${rec.cavalryPercent}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    if (rec.archerRatio > 0)
                      Expanded(
                        flex: (rec.archerRatio * 100).toInt(),
                        child: Container(
                          color: Colors.red[700],
                          alignment: Alignment.center,
                          child: Text(
                            'رماة ${rec.archerPercent}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // نقاط القوة التكتيكية
            ...rec.keyStrengths.map(
              (s) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 16,
                      color: Colors.green,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(s, style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),

            // الأسباب
            if (rec.tacticalReasons.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...rec.tacticalReasons.map(
                (r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lightbulb_outline,
                        size: 16,
                        color: AppColors.primaryBronze,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          r,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // تحذير البيانات الناقصة إن وُجدت
            if (rec.isPartialData && rec.riskWarnings.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...rec.riskWarnings.map(
                (w) => Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: Colors.amber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          w,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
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
    );
  }
}
