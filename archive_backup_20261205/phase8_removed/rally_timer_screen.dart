/// RallyTimerScreen — شاشة عدادات الحشود التنازلية
///
/// الواجهة الرئيسية لمتابعة حشود الخصم ولاعبي المملكة أثناء الحروب
/// مع عداد تنازلي لكل لاعب يدعم:
/// - +/- ثواني قابلة للضبط
/// - تلوين عند الاقتراب من الصفر
/// - فصل حشود الخصم عن حشود المملكة
/// - تصنيف حسب صف القلعة
library;

import 'dart:async';

import '../../theme.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intiqam_flutter/war/models/rally_timer_model.dart';
import 'package:intiqam_flutter/core/utils/input_utils.dart';

class RallyTimerScreen extends StatefulWidget {
  /// معرّف الحرب الحالية (للتمييز عند الحفظ)
  final String warId;

  /// هل هذا المنسق أو مساعد يملك صلاحية التعديل؟
  final bool canEdit;

  const RallyTimerScreen({
    super.key,
    required this.warId,
    this.canEdit = false,
  });

  @override
  State<RallyTimerScreen> createState() => _RallyTimerScreenState();
}

class _RallyTimerScreenState extends State<RallyTimerScreen>
    with SingleTickerProviderStateMixin {
  // ---- إعدادات العداد ----
  RallyTimerSettings _settings = const RallyTimerSettings();

  // ---- قائمتا العدادات ----
  final List<RallyTimer> _opponentTimers = []; // حشود الخصم
  final List<RallyTimer> _kingdomTimers = []; // حشود المملكة

  // ---- تصنيف فلتر العرض التكتيكي ----
  String _selectedFilter = 'الكل';
  static const List<String> _filterOptions = [
    'الكل',
    RallyTacticalClassification.attackPalace,
    RallyTacticalClassification.defensePalace,
    RallyTacticalClassification.lighthouse,
    RallyTacticalClassification.throne,
    RallyTacticalClassification.lion,
    RallyTacticalClassification.eagle,
  ];

  // ---- تبويبات العرض ----
  late TabController _tabController;

  // ---- Timer الخلفي لتحديث العدادات كل ثانية ----
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _startTicker();
    _addDemoData(); // سيُزال لاحقاً عند ربط قاعدة البيانات
  }

  void _startTicker() {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          for (final timer in [..._opponentTimers, ..._kingdomTimers]) {
            if (timer.state == RallyTimerState.running ||
                timer.state == RallyTimerState.warning) {
              timer.tick();
            }
          }
        });
      }
    });
  }

  /// بيانات تجريبية للعرض — مدعومة بالتصنيفات التكتيكية والمباني الرسمية
  void _addDemoData() {
    _opponentTimers.addAll([
      RallyTimer(
        playerId: 'opp_01',
        playerName: 'قلعة الخصم 1',
        classification: 'صف أول',
        castleRole: RallyTacticalClassification.defensePalace,
        defaultDurationSeconds: 300,
        warningThresholdSeconds: _settings.warningThresholdSeconds,
        assignedBuilding: RallyTacticalClassification.lighthouse,
      ),
      RallyTimer(
        playerId: 'opp_02',
        playerName: 'قلعة الخصم 2',
        classification: 'صف ثاني',
        castleRole: RallyTacticalClassification.attackPalace,
        defaultDurationSeconds: 180,
        warningThresholdSeconds: _settings.warningThresholdSeconds,
        assignedBuilding: RallyTacticalClassification.throne,
      ),
    ]);

    _kingdomTimers.addAll([
      RallyTimer(
        playerId: 'kng_01',
        playerName: 'مهاجم 1',
        classification: 'صف أول',
        castleRole: RallyTacticalClassification.attackPalace,
        defaultDurationSeconds: 300,
        warningThresholdSeconds: _settings.warningThresholdSeconds,
        assignedBuilding: RallyTacticalClassification.lion,
      ),
    ]);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  // ================================================================
  //  بناء الواجهة
  // ================================================================

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0E1A),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F1520),
          foregroundColor: Colors.white,
          title: const Text(
            'عدادات الحشود',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            if (widget.canEdit)
              IconButton(
                icon: const Icon(Icons.settings, color: Colors.white70),
                tooltip: 'إعدادات العدادات',
                onPressed: _showSettingsDialog,
              ),
            IconButton(
              icon: const Icon(Icons.person_add, color: Colors.white70),
              tooltip: 'إضافة لاعب',
              onPressed: widget.canEdit ? _showAddPlayerDialog : null,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: AppColors.statusWarning,
            labelColor: AppColors.statusWarning,
            unselectedLabelColor: Colors.white54,
            tabs: const [
              Tab(text: 'حشود الخصم'),
              Tab(text: 'حشود مملكتنا'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildTimerList(_opponentTimers, isOpponent: true),
            _buildTimerList(_kingdomTimers, isOpponent: false),
          ],
        ),
      ),
    );
  }

  Widget _buildTimerList(List<RallyTimer> timers, {required bool isOpponent}) {
    if (timers.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isOpponent ? Icons.shield_outlined : Icons.people_outline,
              color: Colors.white24,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              isOpponent ? 'لا توجد حشود خصم مسجلة' : 'لا توجد حشود مملكة',
              style: const TextStyle(color: Colors.white38, fontSize: 16),
            ),
            if (widget.canEdit) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _showAddPlayerDialog,
                icon: const Icon(Icons.add),
                label: const Text('إضافة لاعب'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.statusWarning,
                  foregroundColor: Colors.black,
                ),
              ),
            ],
          ],
        ),
      );
    }

    // فلترة حسب التصنيف التكتيكي أو المبنى المختار
    final filtered = _selectedFilter == 'الكل'
        ? timers
        : timers
              .where(
                (t) =>
                    t.castleRole == _selectedFilter ||
                    t.assignedBuilding == _selectedFilter,
              )
              .toList();

    // ترتيب حسب الوقت المتبقي
    final sorted = List<RallyTimer>.from(filtered)
      ..sort(
        (a, b) => _settings.sortAscending
            ? a.remainingSeconds.compareTo(b.remainingSeconds)
            : b.remainingSeconds.compareTo(a.remainingSeconds),
      );

    return Column(
      children: [
        // شريط الفلترة التكتيكية السريعة
        _buildFilterBar(),
        Expanded(
          child: sorted.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد حشود تطابق التصنيف "$_selectedFilter"',
                    style: const TextStyle(color: Colors.white38, fontSize: 14),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: sorted.length,
                  itemBuilder: (context, index) {
                    return _buildTimerCard(sorted[index]);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      color: const Color(0xFF0F1520),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filterOptions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (ctx, i) {
          final filter = _filterOptions[i];
          final isSelected = _selectedFilter == filter;
          return FilterChip(
            selected: isSelected,
            label: Text(filter),
            labelStyle: TextStyle(
              color: isSelected ? Colors.black : Colors.white70,
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
            backgroundColor: const Color(0xFF1A2035),
            selectedColor: AppColors.statusWarning,
            showCheckmark: false,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isSelected ? AppColors.statusWarning : Colors.white12,
              ),
            ),
            onSelected: (_) {
              setState(() => _selectedFilter = filter);
            },
          );
        },
      ),
    );
  }

  Widget _buildBuildingBadge(String building) {
    Color badgeColor;
    String prefix;
    switch (building) {
      case RallyTacticalClassification.lighthouse:
        badgeColor = AppColors.statusWarning;
        prefix = '🏛️ ';
        break;
      case RallyTacticalClassification.throne:
        badgeColor = Colors.purpleAccent;
        prefix = '👑 ';
        break;
      case RallyTacticalClassification.lion:
        badgeColor = Colors.orangeAccent;
        prefix = '🦁 ';
        break;
      case RallyTacticalClassification.eagle:
        badgeColor = Colors.cyanAccent;
        prefix = '🦅 ';
        break;
      default:
        badgeColor = Colors.lightBlueAccent;
        prefix = '🏰 ';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: badgeColor.withAlpha(40),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: badgeColor.withAlpha(100), width: 0.8),
      ),
      child: Text(
        '$prefix$building',
        style: TextStyle(
          color: badgeColor,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildTimerCard(RallyTimer timer) {
    final isWarning = timer.isInWarningZone;
    final isExpired = timer.isExpired;
    final color = timer.timerColor;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isExpired
            ? Colors.red.shade900.withAlpha(77)
            : isWarning
            ? Colors.orange.shade900.withAlpha(77)
            : const Color(0xFF1A2035),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withAlpha(128),
          width: isWarning || isExpired ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // ---- صف المعلومات الأساسية ----
            Row(
              children: [
                // أيقونة التصنيف
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withAlpha(51),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    timer.classification ?? '—',
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                // شارة تصنيف القصر التكتيكي (قصر هجوم / قصر دفاع)
                if (timer.castleRole != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color:
                          timer.castleRole ==
                              RallyTacticalClassification.attackPalace
                          ? Colors.red.withAlpha(51)
                          : Colors.teal.withAlpha(51),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color:
                            timer.castleRole ==
                                RallyTacticalClassification.attackPalace
                            ? Colors.redAccent.withAlpha(128)
                            : Colors.tealAccent.withAlpha(128),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      timer.castleRole ==
                              RallyTacticalClassification.attackPalace
                          ? '⚔️ ${timer.castleRole}'
                          : '🛡️ ${timer.castleRole}',
                      style: TextStyle(
                        color:
                            timer.castleRole ==
                                RallyTacticalClassification.attackPalace
                            ? Colors.redAccent
                            : Colors.tealAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    timer.playerName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // شارة المبنى الرسمي (المنارة، العرش، الأسد، النسر، أو مبنى مخصص)
                if (timer.assignedBuilding != null)
                  _buildBuildingBadge(timer.assignedBuilding!),
              ],
            ),

            const SizedBox(height: 12),

            // ---- صف العداد والتحكم ----
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // زر الطرح
                _buildAdjustButton(
                  icon: Icons.remove,
                  color: Colors.redAccent,
                  onPressed: widget.canEdit
                      ? () => _adjustTimer(timer, -timer.adjustmentStep)
                      : null,
                ),

                // العداد الرئيسي
                GestureDetector(
                  onTap: widget.canEdit
                      ? () => _showCustomTimeDialog(timer)
                      : null,
                  child: Column(
                    children: [
                      Text(
                        timer.formattedTime,
                        style: TextStyle(
                          color: color,
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          letterSpacing: 2,
                        ),
                      ),
                      if (isExpired)
                        const Text(
                          'انتهى الحشد',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ),

                // زر الإضافة
                _buildAdjustButton(
                  icon: Icons.add,
                  color: Colors.greenAccent,
                  onPressed: widget.canEdit
                      ? () => _adjustTimer(timer, timer.adjustmentStep)
                      : null,
                ),
              ],
            ),

            const SizedBox(height: 10),

            // ---- أزرار التحكم ----
            if (widget.canEdit)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildControlButton(
                    label:
                        timer.state == RallyTimerState.running ||
                            timer.state == RallyTimerState.warning
                        ? 'إيقاف'
                        : 'تشغيل',
                    icon:
                        timer.state == RallyTimerState.running ||
                            timer.state == RallyTimerState.warning
                        ? Icons.pause
                        : Icons.play_arrow,
                    color: AppColors.statusWarning,
                    onPressed: () {
                      setState(() {
                        if (timer.state == RallyTimerState.running ||
                            timer.state == RallyTimerState.warning) {
                          timer.pause();
                        } else {
                          timer.start();
                        }
                      });
                    },
                  ),
                  _buildControlButton(
                    label: 'إعادة',
                    icon: Icons.refresh,
                    color: Colors.blueAccent,
                    onPressed: () => setState(() => timer.reset()),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdjustButton({
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(30),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onPressed != null ? color.withAlpha(38) : Colors.transparent,
            border: Border.all(
              color: onPressed != null ? color.withAlpha(128) : Colors.white12,
            ),
          ),
          child: Icon(
            icon,
            color: onPressed != null ? color : Colors.white24,
            size: 22,
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: color, size: 18),
      label: Text(label, style: TextStyle(color: color, fontSize: 13)),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }

  // ================================================================
  //  نوافذ الحوار
  // ================================================================

  void _adjustTimer(RallyTimer timer, int delta) {
    HapticFeedback.lightImpact();
    setState(() => timer.adjustSeconds(delta));
  }

  /// نافذة تحديد وقت مخصص بالضغط على العداد
  void _showCustomTimeDialog(RallyTimer timer) {
    final controller = TextEditingController(
      text: (timer.remainingSeconds ~/ 60).toString(),
    );
    final secondsController = TextEditingController(
      text: (timer.remainingSeconds % 60).toString(),
    );

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF1A2035),
          title: Text(
            'ضبط وقت: ${timer.playerName}',
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildTimeField(
                      controller: controller,
                      label: 'الدقائق',
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      ':',
                      style: TextStyle(color: Colors.white, fontSize: 24),
                    ),
                  ),
                  Expanded(
                    child: _buildTimeField(
                      controller: secondsController,
                      label: 'الثواني',
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'إلغاء',
                style: TextStyle(color: Colors.white54),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.statusWarning),
              onPressed: () {
                final mins = InputUtils.parseIntSafe(controller.text) ?? 0;
                final secs =
                    InputUtils.parseIntSafe(secondsController.text) ?? 0;
                setState(() {
                  timer.start(customSeconds: mins * 60 + secs);
                });
                Navigator.pop(ctx);
              },
              child: const Text('بدء', style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeField({
    required TextEditingController controller,
    required String label,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white, fontSize: 22),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
        filled: true,
        fillColor: const Color(0xFF0A0E1A),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  /// نافذة إضافة لاعب جديد للعداد
  void _showAddPlayerDialog() {
    final nameController = TextEditingController();
    final minutesController = TextEditingController(text: '5');
    String selectedTab = 'خصم';
    String? selectedClassification;
    String? selectedCastleRole;
    String? selectedBuilding;

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1A2035),
            title: const Text(
              'إضافة لاعب للعداد التكتيكي',
              style: TextStyle(color: Colors.white),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // نوع اللاعب
                  Row(
                    children: [
                      _buildTabChip(
                        'خصم',
                        selectedTab,
                        (v) => setDialogState(() => selectedTab = v),
                      ),
                      const SizedBox(width: 8),
                      _buildTabChip(
                        'مملكة',
                        selectedTab,
                        (v) => setDialogState(() => selectedTab = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // اسم اللاعب
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'اسم اللاعب',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // مدة الحشد
                  TextField(
                    controller: minutesController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'مدة الحشد (بالدقائق)',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // التصنيف (صفوف الحشد)
                  DropdownButtonFormField<String>(
                    initialValue: selectedClassification,
                    decoration: const InputDecoration(
                      labelText: 'تصنيف الصف',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: const [
                      DropdownMenuItem(value: 'صف أول', child: Text('صف أول')),
                      DropdownMenuItem(
                        value: 'صف ثاني',
                        child: Text('صف ثاني'),
                      ),
                      DropdownMenuItem(
                        value: 'صف ثالث',
                        child: Text('صف ثالث'),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedClassification = v),
                  ),
                  const SizedBox(height: 10),

                  // تصنيف القصر التكتيكي (قصر هجوم / قصر دفاع)
                  DropdownButtonFormField<String>(
                    initialValue: selectedCastleRole,
                    decoration: const InputDecoration(
                      labelText: 'دور القصر التكتيكي',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('بدون تحديد')),
                      DropdownMenuItem(
                        value: RallyTacticalClassification.attackPalace,
                        child: Text('⚔️ قصر هجوم'),
                      ),
                      DropdownMenuItem(
                        value: RallyTacticalClassification.defensePalace,
                        child: Text('🛡️ قصر دفاع'),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedCastleRole = v),
                  ),
                  const SizedBox(height: 10),

                  // المبنى الحربي الرسمي (المنارة، العرش، الأسد، النسر)
                  DropdownButtonFormField<String>(
                    initialValue: selectedBuilding,
                    decoration: const InputDecoration(
                      labelText: 'المبنى الحربي المستهدف',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('بدون تحديد')),
                      DropdownMenuItem(
                        value: RallyTacticalClassification.lighthouse,
                        child: Text('🏛️ المنارة'),
                      ),
                      DropdownMenuItem(
                        value: RallyTacticalClassification.throne,
                        child: Text('👑 العرش'),
                      ),
                      DropdownMenuItem(
                        value: RallyTacticalClassification.lion,
                        child: Text('🦁 الأسد'),
                      ),
                      DropdownMenuItem(
                        value: RallyTacticalClassification.eagle,
                        child: Text('🦅 النسر'),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedBuilding = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.white54),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.statusWarning),
                onPressed: () {
                  final name = nameController.text.trim();
                  if (name.isEmpty) return;

                  final mins =
                      InputUtils.parseIntSafe(minutesController.text) ?? 5;
                  final newTimer = RallyTimer(
                    playerId: 'player_${DateTime.now().millisecondsSinceEpoch}',
                    playerName: name,
                    classification: selectedClassification,
                    castleRole: selectedCastleRole,
                    defaultDurationSeconds: mins * 60,
                    warningThresholdSeconds: _settings.warningThresholdSeconds,
                    adjustmentStep: _settings.defaultAdjustmentStep,
                    assignedBuilding: selectedBuilding,
                  );

                  setState(() {
                    if (selectedTab == 'خصم') {
                      _opponentTimers.add(newTimer);
                    } else {
                      _kingdomTimers.add(newTimer);
                    }
                  });

                  Navigator.pop(ctx);
                },
                child: const Text(
                  'إضافة',
                  style: TextStyle(color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabChip(
    String label,
    String selected,
    Function(String) onSelect,
  ) {
    final isSelected = selected == label;
    return GestureDetector(
      onTap: () => onSelect(label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.statusWarning : const Color(0xFF0A0E1A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.statusWarning.withAlpha(128)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white70,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// نافذة إعدادات العداد (للمنسق فقط)
  void _showSettingsDialog() {
    int warningThreshold = _settings.warningThresholdSeconds;
    int adjustStep = _settings.defaultAdjustmentStep;
    bool autoRenew = _settings.autoRenew;
    bool sortAscending = _settings.sortAscending;

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1A2035),
            title: const Text(
              'إعدادات العدادات',
              style: TextStyle(color: Colors.white),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSettingsRow(
                  label: 'عتبة التحذير (ثانية)',
                  value: warningThreshold,
                  min: 5,
                  max: 60,
                  onChanged: (v) => setDialogState(() => warningThreshold = v),
                ),
                const SizedBox(height: 12),
                _buildSettingsRow(
                  label: 'خطوة التعديل (ثانية)',
                  value: adjustStep,
                  min: 1,
                  max: 30,
                  onChanged: (v) => setDialogState(() => adjustStep = v),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text(
                    'تجديد تلقائي',
                    style: TextStyle(color: Colors.white),
                  ),
                  value: autoRenew,
                  activeThumbColor: AppColors.statusWarning,
                  onChanged: (v) => setDialogState(() => autoRenew = v),
                ),
                SwitchListTile(
                  title: const Text(
                    'ترتيب تصاعدي',
                    style: TextStyle(color: Colors.white),
                  ),
                  value: sortAscending,
                  activeThumbColor: AppColors.statusWarning,
                  onChanged: (v) => setDialogState(() => sortAscending = v),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.white54),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.statusWarning),
                onPressed: () {
                  setState(() {
                    _settings = _settings.copyWith(
                      warningThresholdSeconds: warningThreshold,
                      defaultAdjustmentStep: adjustStep,
                      autoRenew: autoRenew,
                      sortAscending: sortAscending,
                    );
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('حفظ', style: TextStyle(color: Colors.black)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsRow({
    required String label,
    required int value,
    required int min,
    required int max,
    required Function(int) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.remove, color: Colors.redAccent),
              onPressed: value > min ? () => onChanged(value - 1) : null,
            ),
            Text(
              '$value',
              style: const TextStyle(color: Colors.white, fontSize: 18),
            ),
            IconButton(
              icon: const Icon(Icons.add, color: Colors.greenAccent),
              onPressed: value < max ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      ],
    );
  }
}
