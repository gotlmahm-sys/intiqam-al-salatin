import 'package:flutter/material.dart';

import '../../kingdom/services/active_kingdom_service.dart';
import '../../kingdom/widgets/kingdom_selector_widget.dart';
import '../../theme.dart';
import '../models/monthly_report_model.dart';
import '../services/monthly_report_service.dart';

/// شاشة التقارير الشهرية المجمعة للمملكة [REQ-54]
class MonthlyReportsScreen extends StatefulWidget {
  final MonthlyReportService? reportService;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const MonthlyReportsScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.reportService,
  });

  @override
  State<MonthlyReportsScreen> createState() => _MonthlyReportsScreenState();
}

class _MonthlyReportsScreenState extends State<MonthlyReportsScreen> {
  late final MonthlyReportService _service;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  MonthlyKingdomReport? _report;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.reportService ?? MonthlyReportService();
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    final kingdomId = ActiveKingdomService.instance.activeKingdomId ?? '1001';
    final report = await _service.generateReport(
      kingdomId: kingdomId,
      year: _selectedYear,
      month: _selectedMonth,
    );
    if (mounted) {
      setState(() {
        _report = report;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.darkBackground,
        appBar: AppBar(
          title: const Text('التقارير الشهرية المجمعة'),
          backgroundColor: AppColors.darkSurface,
          actions: [
            const KingdomSelectorWidget(),
            IconButton(
              key: const Key('refresh_monthly_report_btn'),
              tooltip: 'تحديث التقرير',
              icon: const Icon(Icons.refresh),
              onPressed: _loadReport,
            ),
            IconButton(
              tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
              icon: Icon(
                widget.isDarkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                size: 20,
              ),
              onPressed: widget.onToggleTheme,
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPeriodSelector(),
              const SizedBox(height: 16),
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40.0),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_report == null || !_report!.hasActivity)
                _buildEmptyState()
              else
                _buildReportContent(_report!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  color: AppColors.primaryGold,
                ),
                SizedBox(width: 8),
                Text(
                  'فترة التقرير:',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                DropdownButton<int>(
                  value: _selectedMonth,
                  dropdownColor: AppColors.darkSurfaceSubtle,
                  style: const TextStyle(color: Colors.white),
                  underline: const SizedBox(),
                  items: List.generate(12, (i) => i + 1).map((m) {
                    return DropdownMenuItem(value: m, child: Text('شهر $m'));
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedMonth = val);
                      _loadReport();
                    }
                  },
                ),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: _selectedYear,
                  dropdownColor: AppColors.darkSurfaceSubtle,
                  style: const TextStyle(color: Colors.white),
                  underline: const SizedBox(),
                  items: [2025, 2026, 2027].map((y) {
                    return DropdownMenuItem(value: y, child: Text('$y'));
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedYear = val);
                      _loadReport();
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40.0),
        child: Column(
          children: [
            const Icon(
              Icons.assessment_outlined,
              size: 64,
              color: Colors.white24,
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد معارك مسجلة لشهر $_selectedMonth / $_selectedYear',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'سيتم احتساب وتجميع الخسائر ومعدل البقاء واستهلاك الموارد تلقائياً فور تسجيل معارك في هذه الفترة.',
              style: TextStyle(color: Colors.white38, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportContent(MonthlyKingdomReport report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // بطاقات المؤشرات الأساسية
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.6,
          children: [
            _buildKpiCard(
              'إجمالي المعارك',
              '${report.totalWarsCount}',
              Icons.military_tech_outlined,
              Colors.orangeAccent,
            ),
            _buildKpiCard(
              'المشاركون الفاعلون',
              '${report.uniqueParticipantsCount} مقاتلاً',
              Icons.people_outline,
              Colors.blueAccent,
            ),
            _buildKpiCard(
              'إجمالي الخسائر',
              '${report.totalTroopsLost} جندي',
              Icons.remove_circle_outline,
              Colors.redAccent,
            ),
            _buildKpiCard(
              'نسبة البقاء والاستعادة',
              '${report.survivalRatePercentage.toStringAsFixed(1)}%',
              Icons.health_and_safety_outlined,
              Colors.greenAccent,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (report.totalSpeedupHoursConsumed > 0)
          Card(
            color: AppColors.darkSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: const Icon(Icons.speed, color: AppColors.primaryGold),
              title: const Text(
                'استهلاك التسريعات الشهري بالمعارك',
                style: TextStyle(color: Colors.white),
              ),
              trailing: Text(
                '${report.totalSpeedupHoursConsumed.toStringAsFixed(1)} ساعة',
                style: const TextStyle(
                  color: AppColors.primaryGold,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildKpiCard(String title, String value, IconData icon, Color color) {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: color, size: 20),
              ],
            ),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
