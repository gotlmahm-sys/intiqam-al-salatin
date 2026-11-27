import 'package:flutter/material.dart';

import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';
import '../models/calculation_record.dart';
import '../services/calculation_record_repository.dart';
import '../speedup_converter_engine.dart';
import 'calculation_records_screen.dart';

/// شاشة محول وموزع التسريعات التكتيكي (Speedup Converter & Allocator)
/// تدعم:
/// 1. الفئات الثلاث الواضحة للتسريعات: التسريع الحر، تسريع التدريب، تسريع العلاج + صناديق 2س.
/// 2. إدخال مخزون كل فئة ومجموعها بحقول فارغة افتراضياً.
/// 3. زر استيراد المخزون الفعلي من ملف اللاعب أو حفظه.
/// 4. اختيار الفئة المستهدفة للتوزيع (حر فقط، تدريب، علاج، أو الكل).
/// 5. التوزيع بالمدة المستهدفة، بالكمية المحددة (مثلاً 10,000 دقيقة)، أو بالنسبة المئوية (20%، 30%).
/// 6. عرض النتائج بدقة: الكمية المطلوبة، عدد القطع المستخدمة، المدة الناتجة، المتاح من المخزون، العجز أو المتبقي.
/// 7. الحساب لا يخصم من المخزون الفعلي المحفوظ.
/// 8. تفريغ الإدخالات مع تأكيد دون حذف المخزون أو التاريخ.
class SpeedupConverterScreen extends StatefulWidget {
  final PlayerProfileRepository? profileRepository;

  const SpeedupConverterScreen({super.key, this.profileRepository});

  @override
  State<SpeedupConverterScreen> createState() => _SpeedupConverterScreenState();
}

class _SpeedupConverterScreenState extends State<SpeedupConverterScreen> {
  final _recordRepo = LocalCalculationRecordRepository();
  late final PlayerProfileRepository _profileRepo;

  // اختيار فئة التوزيع: 'universal' (حر), 'training' (تدريب), 'healing' (علاج), 'all' (شامل)
  String _selectedCategory = 'all';

  // وحدات التحكم بالمخزون حسب الفئة:
  // category -> tierKey -> TextEditingController
  final Map<String, Map<String, TextEditingController>> _categoryControllers = {
    'universal': {},
    'training': {},
    'healing': {},
  };
  final TextEditingController _boxes2hController = TextEditingController();

  // Target inputs
  final _targetHoursController = TextEditingController(text: '24');
  final _targetMinutesController = TextEditingController(text: '0');

  // نمط التوزيع: 'target_time' (مدة مستهدفة), 'fixed_quantity' (كمية محددة), 'percentage' (نسبة مئوية)
  String _allocationMode = 'target_time';
  final _budgetMinutesController = TextEditingController(text: '10000');
  double _stockPercentage = 25.0;

  SpeedupBreakdown? _breakdown;
  SpeedupDistributionResult? _allocation;
  bool _isSavingRecord = false;

  final List<String> _tierOrder = [
    'h24',
    'h12',
    'h8',
    'h2',
    'h1',
    'm30',
    'm15',
    'm5',
    'm1',
  ];

  final Map<String, String> _tierLabels = {
    'h24': '24 ساعة',
    'h12': '12 ساعة',
    'h8': '8 ساعات',
    'h2': '2 ساعة',
    'h1': '1 ساعة',
    'm30': '30 دقيقة',
    'm15': '15 دقيقة',
    'm5': '5 دقائق',
    'm1': '1 دقيقة',
  };

  @override
  void initState() {
    super.initState();
    _profileRepo = widget.profileRepository ?? LocalPlayerProfileRepository();

    for (final cat in ['universal', 'training', 'healing']) {
      for (final tier in _tierOrder) {
        _categoryControllers[cat]![tier] = TextEditingController();
      }
    }

    _loadStockFromProfile();
  }

  @override
  void dispose() {
    for (final catMap in _categoryControllers.values) {
      for (final c in catMap.values) {
        c.dispose();
      }
    }
    _boxes2hController.dispose();
    _targetHoursController.dispose();
    _targetMinutesController.dispose();
    _budgetMinutesController.dispose();
    super.dispose();
  }

  Future<void> _loadStockFromProfile() async {
    final stock = await _profileRepo.getDetailedSpeedupStock();
    if (!mounted) return;

    setState(() {
      for (final tier in _tierOrder) {
        final u = stock.universal[tier] ?? 0;
        final t = stock.training[tier] ?? 0;
        final h = stock.healing[tier] ?? 0;

        _categoryControllers['universal']![tier]!.text = u > 0
            ? u.toString()
            : '';
        _categoryControllers['training']![tier]!.text = t > 0
            ? t.toString()
            : '';
        _categoryControllers['healing']![tier]!.text = h > 0
            ? h.toString()
            : '';
      }
      _boxes2hController.text = stock.boxes2h > 0
          ? stock.boxes2h.toString()
          : '';
      _recalculate();
    });
  }

  int _getInt(TextEditingController ctrl) {
    final t = ctrl.text.trim();
    if (t.isEmpty) return 0;
    final val = int.tryParse(t);
    return (val != null && val >= 0) ? val : 0;
  }

  Map<String, int> _getInventoryForCategory(String cat) {
    final inv = <String, int>{};
    if (cat == 'universal') {
      for (final tier in _tierOrder) {
        inv[tier] = _getInt(_categoryControllers['universal']![tier]!);
      }
      inv['boxes2h'] = _getInt(_boxes2hController);
    } else if (cat == 'training') {
      for (final tier in _tierOrder) {
        inv[tier] = _getInt(_categoryControllers['training']![tier]!);
      }
      inv['boxes2h'] = _getInt(_boxes2hController);
    } else if (cat == 'healing') {
      for (final tier in _tierOrder) {
        inv[tier] = _getInt(_categoryControllers['healing']![tier]!);
      }
      inv['boxes2h'] = _getInt(_boxes2hController);
    } else {
      // all: مجموع الفئات الثلاث + صناديق 2س
      for (final tier in _tierOrder) {
        final u = _getInt(_categoryControllers['universal']![tier]!);
        final t = _getInt(_categoryControllers['training']![tier]!);
        final h = _getInt(_categoryControllers['healing']![tier]!);
        inv[tier] = u + t + h;
      }
      inv['boxes2h'] = _getInt(_boxes2hController);
    }
    return inv;
  }

  void _recalculate() {
    final inv = _getInventoryForCategory(_selectedCategory);
    final bd = SpeedupConverterEngine.computeTotalBreakdown(inv);

    SpeedupDistributionResult alloc;
    if (_allocationMode == 'percentage') {
      alloc = SpeedupConverterEngine.allocateByStockBudget(
        availablePieces: inv,
        percentage: _stockPercentage,
      );
    } else if (_allocationMode == 'fixed_quantity') {
      final fixedMin = _getInt(_budgetMinutesController);
      alloc = SpeedupConverterEngine.allocateByStockBudget(
        availablePieces: inv,
        fixedMinutesBudget: fixedMin,
      );
    } else {
      final targetH = _getInt(_targetHoursController);
      final targetM = _getInt(_targetMinutesController);
      final totalTargetMin = (targetH * 60) + targetM;
      alloc = SpeedupConverterEngine.allocateOptimalSpeedups(
        targetMinutes: totalTargetMin,
        availablePieces: inv,
      );
    }

    setState(() {
      _breakdown = bd;
      _allocation = alloc;
    });
  }

  void _confirmClearInputs() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد تفريغ إدخالات الصفحة'),
          content: const Text(
            'هل أنت متأكد من رغبتك في تفريغ حقول الإدخال الحالية في موزع التسريعات؟\n'
            'لن يتم مسح أي سجلات تاريخية أو بيانات مخزون اللاعب المحفوظة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() {
                  for (final catMap in _categoryControllers.values) {
                    for (final c in catMap.values) {
                      c.clear();
                    }
                  }
                  _boxes2hController.clear();
                  _targetHoursController.clear();
                  _targetMinutesController.clear();
                  _budgetMinutesController.clear();
                  _recalculate();
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم تفريغ حقول الإدخال بنجاح.')),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
              ),
              child: const Text('تأكيد المسح'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveRecord() async {
    if (_breakdown == null || _allocation == null || _isSavingRecord) return;
    setState(() => _isSavingRecord = true);

    try {
      final totalTargetMin = _allocation!.totalMinutesProvided;

      final record = CalculationRecord(
        id: 'spd_${DateTime.now().millisecondsSinceEpoch}',
        calculatorType: 'speedup_converter',
        engineVersion: 'v1.2.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {
          'category': _selectedCategory,
          'allocation_mode': _allocationMode,
          'stock_percentage': _stockPercentage,
          'target_minutes': totalTargetMin,
          'target_hours': totalTargetMin / 60.0,
          'inventory': _getInventoryForCategory(_selectedCategory),
        },
        outputs: {
          'total_available_minutes': _breakdown!.totalMinutes,
          'total_available_hours': _breakdown!.totalHours,
          'days': _breakdown!.days,
          'hours': _breakdown!.hours,
          'minutes': _breakdown!.minutes,
          'minutes_provided': _allocation!.totalMinutesProvided,
          'excess_minutes': _allocation!.excessMinutes,
          'is_target_fully_met': _allocation!.isTargetFullyMet,
          'pieces_used': _allocation!.piecesUsed,
        },
      );

      await _recordRepo.saveRecord(record);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ توزيع التسريعات في السجل المحلي بنجاح.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingRecord = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('محول وموزع التسريعات'),
        actions: [
          IconButton(
            key: const Key('speedup_pull_from_castle_btn'),
            tooltip: 'تحديث الأرصدة من القلعة',
            icon: const Icon(Icons.download_rounded, size: 21),
            onPressed: () async {
              await _loadStockFromProfile();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('تم استرجاع أرصدة التسريعات من القلعة بنجاح.'),
                  backgroundColor: AppColors.statusSuccess,
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'مسح إدخالات الصفحة',
            icon: const Icon(Icons.refresh_outlined, size: 21),
            onPressed: _confirmClearInputs,
          ),
          IconButton(
            tooltip: 'استعراض السجلات المحفوظة',
            icon: const Icon(Icons.history_outlined, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const CalculationRecordsScreen(
                    calculatorType: 'speedup_converter',
                    calculatorTitle: 'محول التسريعات',
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              key: const Key('speedup_converter_main_list'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              children: [
                // 1. بطاقة إجمالي الوقت المتاح
                if (_breakdown != null)
                  _buildTotalSummaryCard(cardBg, borderColor, textMuted),

                const SizedBox(height: 16),

                // 2. الفئات الثلاث الواضحة للتسريعات
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    const Text(
                      '1. إدخال المخزون الفعلي للتسريعات',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _loadStockFromProfile,
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: const Text(
                        'استيراد من الملف',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _buildThreeCategoriesStockCard(cardBg, borderColor, textMuted),

                const SizedBox(height: 20),

                // 3. آلية توزيع التسريعات وتحديد الاستهلاك
                const Text(
                  '2. موزع التسريعات وتحديد الاستهلاك',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'اختر الفئة المستهدفة ونمط التوزيع (لا يخصم الحساب من المخزون الفعلي).',
                  style: TextStyle(fontSize: 12, color: textMuted),
                ),
                const SizedBox(height: 10),

                // اختيار فئة التوزيع
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('شامل الكل')),
                    ButtonSegment(
                      value: 'universal',
                      label: Text('التسريع الحر'),
                    ),
                    ButtonSegment(value: 'training', label: Text('التدريب')),
                    ButtonSegment(value: 'healing', label: Text('العلاج')),
                  ],
                  selected: {_selectedCategory},
                  onSelectionChanged: (val) {
                    setState(() {
                      _selectedCategory = val.first;
                      _recalculate();
                    });
                  },
                ),
                const SizedBox(height: 12),

                // اختيار نمط التوزيع
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'target_time',
                      label: Text('مدة مستهدفة'),
                      icon: Icon(Icons.timer_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: 'fixed_quantity',
                      label: Text('كمية محددة'),
                      icon: Icon(Icons.pin_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: 'percentage',
                      label: Text('نسبة مئوية'),
                      icon: Icon(Icons.percent_outlined, size: 16),
                    ),
                  ],
                  selected: {_allocationMode},
                  onSelectionChanged: (val) {
                    setState(() {
                      _allocationMode = val.first;
                      _recalculate();
                    });
                  },
                ),
                const SizedBox(height: 14),

                if (_allocationMode == 'target_time')
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('target_hours_input'),
                          controller: _targetHoursController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _recalculate(),
                          decoration: const InputDecoration(
                            labelText: 'ساعات مستهدفة',
                            hintText: '0',
                            border: OutlineInputBorder(),
                            isDense: true,
                            prefixIcon: Icon(Icons.hourglass_top_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: const Key('target_minutes_input'),
                          controller: _targetMinutesController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _recalculate(),
                          decoration: const InputDecoration(
                            labelText: 'دقائق إضافية',
                            hintText: '0',
                            border: OutlineInputBorder(),
                            isDense: true,
                            prefixIcon: Icon(Icons.timer_outlined),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (_allocationMode == 'fixed_quantity')
                  TextFormField(
                    controller: _budgetMinutesController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _recalculate(),
                    decoration: const InputDecoration(
                      labelText: 'كمية الدقائق المستهدفة (مثلاً 10,000 دقيقة)',
                      hintText: '10000',
                      border: OutlineInputBorder(),
                      isDense: true,
                      prefixIcon: Icon(Icons.speed_outlined),
                    ),
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('النسبة المراد استهلاكها من المخزون:'),
                          Text(
                            '${_stockPercentage.round()}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBronze,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _stockPercentage,
                        min: 5,
                        max: 100,
                        divisions: 19,
                        label: '${_stockPercentage.round()}%',
                        onChanged: (v) {
                          setState(() {
                            _stockPercentage = v;
                            _recalculate();
                          });
                        },
                      ),
                    ],
                  ),

                const SizedBox(height: 20),

                // 4. بطاقة نتائج التوزيع الأمثل
                if (_allocation != null)
                  _buildAllocationCard(cardBg, borderColor, textMuted),

                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTotalSummaryCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final bd = _breakdown!;
    final catName = _selectedCategory == 'universal'
        ? 'التسريع الحر'
        : _selectedCategory == 'training'
        ? 'تسريع التدريب'
        : _selectedCategory == 'healing'
        ? 'تسريع العلاج'
        : 'شامل الفئات';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  _selectedCategory == 'all'
                      ? 'إجمالي رصيد التسريع المتاح'
                      : 'إجمالي رصيد $catName المتاح',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${bd.totalHours.toStringAsFixed(1)} ساعة',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryBronze,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildTimePill('أيام', '${bd.days}'),
              _buildTimePill('ساعات', '${bd.hours}'),
              _buildTimePill('دقائق', '${bd.minutes}'),
              _buildTimePill('إجمالي الدقائق', '${bd.totalMinutes}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimePill(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF909BB0)),
        ),
      ],
    );
  }

  Widget _buildThreeCategoriesStockCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return DefaultTabController(
      length: 3,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            const TabBar(
              indicatorColor: AppColors.primaryBronze,
              labelColor: AppColors.primaryBronze,
              tabs: [
                Tab(text: 'التسريع الحر'),
                Tab(text: 'تسريع التدريب'),
                Tab(text: 'تسريع العلاج'),
              ],
            ),
            SizedBox(
              height: 240,
              child: TabBarView(
                children: [
                  _buildCategoryGrid('universal'),
                  _buildCategoryGrid('training'),
                  _buildCategoryGrid('healing'),
                ],
              ),
            ),
            // صف صناديق 2س المشتركة
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'صناديق الساعتين (صندوق 2س):',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 120,
                    height: 38,
                    child: TextFormField(
                      key: const Key('speedup_tier_boxes2h'),
                      controller: _boxes2hController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      onChanged: (_) => _recalculate(),
                      decoration: const InputDecoration(
                        hintText: '',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryGrid(String catKey) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _tierOrder.map((tier) {
          return SizedBox(
            width: 120,
            child: TextFormField(
              key: Key('spd_${catKey}_$tier'),
              controller: _categoryControllers[catKey]![tier],
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              onChanged: (_) => _recalculate(),
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                labelText: _tierLabels[tier],
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAllocationCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final alloc = _allocation!;
    final isMet = alloc.isTargetFullyMet;
    final targetH = _getInt(_targetHoursController);
    final targetM = _getInt(_targetMinutesController);
    final totalTargetMin =
        _allocationMode == 'percentage' || _allocationMode == 'fixed_quantity'
        ? alloc.totalMinutesProvided
        : (targetH * 60) + targetM;
    final remainingMin = isMet
        ? 0
        : (totalTargetMin - alloc.totalMinutesProvided);

    final inv = _getInventoryForCategory(_selectedCategory);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMet ? AppColors.statusSuccess : AppColors.statusWarning,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'نتيجة التوزيع الأمثل (أقل هدر وفائض)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isMet
                        ? AppColors.statusSuccess
                        : AppColors.statusWarning,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isMet
                      ? AppColors.statusSuccess.withValues(alpha: 0.15)
                      : AppColors.statusWarning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isMet ? 'تمت التغطية بالكامل' : 'عجز في التسريع',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isMet
                        ? AppColors.statusSuccess
                        : AppColors.statusWarning,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18),

          _buildStatRow(
            'الكمية المطلوبة (الهدف):',
            '$totalTargetMin دقيقة (${(totalTargetMin / 60).toStringAsFixed(1)} ساعة)',
            textMuted,
          ),
          _buildStatRow(
            'المدة الناتجة والمغطاة:',
            '${alloc.totalMinutesProvided} دقيقة (${(alloc.totalMinutesProvided / 60).toStringAsFixed(1)} ساعة)',
            textMuted,
            isBold: true,
            color: isMet ? AppColors.statusSuccess : AppColors.primaryBronze,
          ),
          if (alloc.excessMinutes > 0)
            _buildStatRow(
              'الوقت الزائد (الهدر الفائض):',
              '+${alloc.excessMinutes} دقيقة',
              textMuted,
              color: AppColors.statusWarning,
            ),
          if (!isMet)
            _buildStatRow(
              'العجز المتبقي غير المغطى:',
              '$remainingMin دقيقة',
              textMuted,
              color: AppColors.statusDanger,
            ),

          const SizedBox(height: 12),
          const Text(
            'تفاصيل القطع المستخدمة مقارنة بالمخزون المتاح والمتبقي:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),

          if (alloc.piecesUsed.isEmpty)
            Text(
              'لم يتم استهلاك أي تسريعات.',
              style: TextStyle(fontSize: 12, color: textMuted),
            )
          else
            ...alloc.piecesUsed.entries.map((e) {
              final tier = e.key;
              final used = e.value;
              final avail = inv[tier] ?? 0;
              final remainingPieces = (avail - used).clamp(0, avail);

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.secondaryNavy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _getTierLabel(tier),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'مستخدم: $used | متاح: $avail | متبقٍ: $remainingPieces',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('save_speedup_record_btn'),
              onPressed: _isSavingRecord ? null : _saveRecord,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: const Color(0xFF1A1408),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: _isSavingRecord
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF1A1408),
                      ),
                    )
                  : const Icon(Icons.bookmark_add_outlined, size: 19),
              label: Text(
                _isSavingRecord
                    ? 'جارٍ الحفظ...'
                    : 'حفظ نتيجة التوزيع في السجل المحلي',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(
    String label,
    String value,
    Color textMuted, {
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: textMuted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _getTierLabel(String key) {
    if (key == 'boxes2h') return 'صندوق 2س';
    return _tierLabels[key] ?? key;
  }
}
