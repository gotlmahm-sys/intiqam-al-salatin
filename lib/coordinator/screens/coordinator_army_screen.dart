import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../calculators/training_calculator_screen.dart';
import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_coordinator_sharing_service.dart';
import '../../profile/widgets/coordinator_player_detail_sheet.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/screens/war_management_screen.dart';
import '../models/coordinator_army_models.dart';
import '../services/coordinator_army_repository.dart';
import 'coordinator_admin_panel.dart';
import 'coordinator_data_requests_screen.dart';

/// شاشة متابعة جيش المملكة للمنسق (Coordinator Army Screen)
/// تدعم:
/// 1. جدول متابعة جيوش المملكة المتجاوب بالكامل في الاتجاه العربي (RTL).
/// 2. تثبيت عمودي الـ UID واسم القلعة أفقياً (Sticky Columns) أثناء التمرير العرضي.
/// 3. أداة تخصيص إظهار/إخفاء الأعمدة وحفظ التفضيلات محلياً.
/// 4. الفلاتر الزمنية الأربعة: `latest`, `last5`, `after_dt`, `range`.
/// 5. تصحيح بيانات الجيش بنسخة جديدة غير مدمرة مع توثيق اسم المعدل والوقت.
/// 6. كروت إحصائيات جيش المملكة (الإجمالي، القوة القتالية، وتوزيع التشكيلات).
/// 7. مزامنة سجلات الجيش مع السحابة (REQ-44).
class CoordinatorArmyScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final CoordinatorArmyRepository? repository;
  final CloudDataSyncService? syncService;
  final AppRole? overrideRole;

  const CoordinatorArmyScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.syncService,
    this.overrideRole,
  });

  @override
  State<CoordinatorArmyScreen> createState() => _CoordinatorArmyScreenState();
}

class _CoordinatorArmyScreenState extends State<CoordinatorArmyScreen> {
  late final CoordinatorArmyRepository _repo;
  late final CloudDataSyncService _syncService;

  ArmyTimeFilterType _selectedFilter = ArmyTimeFilterType.latest;
  DateTime? _afterDt;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;

  List<CoordinatorArmyRecord> _records = [];
  KingdomArmySummary _summary = const KingdomArmySummary();
  CoordinatorColumnPreferences _colPrefs = const CoordinatorColumnPreferences();
  bool _isLoading = true;
  bool _isSyncing = false;

  final ScrollController _horizontalHeaderController = ScrollController();
  final ScrollController _horizontalDataController = ScrollController();

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalCoordinatorArmyRepository();
    _syncService = widget.syncService ?? CloudDataSyncService();
    _horizontalDataController.addListener(() {
      if (_horizontalHeaderController.hasClients &&
          _horizontalHeaderController.offset !=
              _horizontalDataController.offset) {
        _horizontalHeaderController.jumpTo(_horizontalDataController.offset);
      }
    });
    _loadAll();
  }

  @override
  void dispose() {
    _horizontalHeaderController.dispose();
    _horizontalDataController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final prefs = await _repo.getColumnPreferences();
    final filtered = await _repo.getFilteredRecords(
      filterType: _selectedFilter,
      afterDt: _afterDt,
      rangeStart: _rangeStart,
      rangeEnd: _rangeEnd,
    );
    final sum = await _repo.calculateSummary(filtered);

    if (mounted) {
      setState(() {
        _colPrefs = prefs;
        _records = filtered;
        _summary = sum;
        _isLoading = false;
      });
    }
  }

  Future<void> _syncArmyWithCloud() async {
    setState(() => _isSyncing = true);
    try {
      final count = await _syncService.syncCoordinatorArmy();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _syncService.isCloudAvailable
                  ? 'تمت مزامنة $count سجلاً للجيش مع السحابة بنجاح.'
                  : 'تم حفظ $count سجلاً محلياً (وضع عدم الاتصال).',
            ),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  String _formatNumber(num value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    } else if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return value.toString();
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _handlePopScope(bool didPop, dynamic result) async {
    if (didPop) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.exit_to_app, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('الخروج من المنصة'),
            ],
          ),
          content: const Text('هل ترغب في إغلاق المنصة والخروج؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('تأكيد الخروج'),
            ),
          ],
        ),
      ),
    );
    if (shouldExit == true && mounted) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SupabaseAuthService.instance.currentSession;
    final effectiveRole = widget.overrideRole ?? session.primaryRole;
    final isExplicitlyDenied =
        (widget.overrideRole != null &&
            (widget.overrideRole == AppRole.player ||
                widget.overrideRole == AppRole.temporaryPlayer ||
                widget.overrideRole == AppRole.externalPlayer ||
                widget.overrideRole == AppRole.temporaryExternal ||
                widget.overrideRole == AppRole.assistantCoordinator)) ||
        (session.isAuthenticated &&
            (effectiveRole == AppRole.player ||
                effectiveRole == AppRole.temporaryPlayer ||
                effectiveRole == AppRole.externalPlayer ||
                effectiveRole == AppRole.temporaryExternal ||
                effectiveRole == AppRole.assistantCoordinator));

    if (isExplicitlyDenied) {
      return _buildAccessDeniedScaffold(context);
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopScope,
      child: Scaffold(
        appBar: PlatformTopHeader(
          title: 'متابعة جيوش المملكة (المنسق)',
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          showKingdomSelector: true,
          showSyncBadge: true,
          showLogout: true,
          logoutButtonKey: const Key('coordinator_logout_btn'),
          onBackStep: Navigator.canPop(context)
              ? () => Navigator.of(context).pop()
              : null,
          extraActions: [
            IconButton(
              key: const Key('coordinator_cloud_sync_btn'),
              tooltip: 'مزامنة سجلات الجيش مع السحابة',
              icon: _isSyncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined),
              onPressed: _isSyncing ? null : _syncArmyWithCloud,
            ),
            IconButton(
              key: const Key('coordinator_data_requests_btn'),
              tooltip: 'طلبات البيانات الميدانية',
              icon: const Icon(Icons.assignment_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CoordinatorDataRequestsScreen(
                      onToggleTheme: widget.onToggleTheme,
                      isDarkMode: widget.isDarkMode,
                    ),
                  ),
                );
              },
            ),
            IconButton(
              key: const Key('coordinator_admin_panel_btn'),
              tooltip: 'إدارة الطاقم والدعوات',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CoordinatorAdminPanel(
                      onToggleTheme: widget.onToggleTheme,
                      isDarkMode: widget.isDarkMode,
                    ),
                  ),
                );
              },
            ),
            IconButton(
              key: const Key('coordinator_open_wars_btn'),
              tooltip: 'إدارة الحروب',
              icon: const Icon(Icons.shield_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WarManagementScreen(
                      onToggleTheme: widget.onToggleTheme,
                      isDarkMode: widget.isDarkMode,
                    ),
                  ),
                );
              },
            ),
            IconButton(
              key: const Key('coordinator_open_calculators_btn'),
              tooltip: 'حاسبة التدريب والتطوير',
              icon: const Icon(Icons.calculate_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TrainingCalculatorScreen(),
                  ),
                );
              },
            ),
            IconButton(
              key: const Key('column_customizer_btn'),
              tooltip: 'تخصيص الأعمدة',
              icon: const Icon(Icons.view_column_outlined),
              onPressed: _showColumnCustomizerDialog,
            ),
            IconButton(
              tooltip: 'تحديث البيانات',
              icon: const Icon(Icons.refresh),
              onPressed: _loadAll,
            ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(
                child: RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    children: [
                      // لوحة الاختصارات والمهام اليومية للمنسق
                      _buildCoordinatorQuickWorkflowsCard(cardBg, borderColor, textMuted),
                      const SizedBox(height: 16),

                      // كروت إحصائيات المملكة
                      _buildKingdomStatsSection(cardBg, borderColor, textMuted),
                      const SizedBox(height: 16),

                      // شريط الفلاتر الزمنية الأربعة
                      _buildTimeFilterBar(cardBg, borderColor, textMuted),
                      const SizedBox(height: 16),

                      // جدول متابعة الجيش مع تثبيت UID واسم القلعة
                      _buildArmyTableCard(cardBg, borderColor, textMuted),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

    Widget _buildCoordinatorQuickWorkflowsCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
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
          Row(
            children: [
              const Icon(
                Icons.dashboard_customize_outlined,
                color: AppColors.primaryBronze,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'المهام والاختصارات اليومية للمنسق',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.statusSuccess.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'بيانات المشتركين (محمية)',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.statusSuccess,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 600;
              final itemWidth = isNarrow ? (constraints.maxWidth - 10) / 2 : (constraints.maxWidth - 30) / 4;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _buildWorkflowTile(
                    width: itemWidth,
                    key: const Key('coordinator_workflow_wars_btn'),
                    title: 'إدارة الحروب',
                    subtitle: 'المصفوفة والتكتيك',
                    icon: Icons.military_tech_outlined,
                    color: const Color(0xFFE5A93C),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WarManagementScreen(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      );
                    },
                  ),
                  _buildWorkflowTile(
                    width: itemWidth,
                    key: const Key('coordinator_workflow_requests_btn'),
                    title: 'طلبات البيانات',
                    subtitle: 'استلام التحديثات',
                    icon: Icons.assignment_outlined,
                    color: Colors.blueAccent,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CoordinatorDataRequestsScreen(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      );
                    },
                  ),
                  _buildWorkflowTile(
                    width: itemWidth,
                    key: const Key('coordinator_workflow_admin_btn'),
                    title: 'إدارة الطاقم',
                    subtitle: 'المساعدون والدعوات',
                    icon: Icons.badge_outlined,
                    color: Colors.purpleAccent,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CoordinatorAdminPanel(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      );
                    },
                  ),
                  _buildWorkflowTile(
                    width: itemWidth,
                    key: const Key('coordinator_workflow_calc_btn'),
                    title: 'حاسبة التدريب',
                    subtitle: 'حسابات الجنود',
                    icon: Icons.calculate_outlined,
                    color: AppColors.primaryBronze,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TrainingCalculatorScreen(),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWorkflowTile({
    required double width,
    required Key key,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = widget.isDarkMode;
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.12 : 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: isDark ? const Color(0xFF909BB0) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

Widget _buildKingdomStatsSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                color: AppColors.primaryBronze,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'إحصائيات جيش المملكة الإجمالية',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_summary.castleCount} قلاع مسجلة',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryBronze,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildStatTile(
                  title: 'إجمالي الجنود',
                  value: _formatNumber(_summary.totalTroops),
                  icon: Icons.groups_outlined,
                  color: AppColors.primaryBronze,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildStatTile(
                  title: 'القوة القتالية',
                  value: _formatNumber(_summary.totalCombatPower),
                  icon: Icons.bolt,
                  color: const Color(0xFFE5A93C),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildStatTile(
                  title: 'المدققة / المصححة',
                  value: '${_summary.verifiedCount}',
                  icon: Icons.verified_outlined,
                  color: AppColors.statusSuccess,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // تفصيل التشكيلات
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _buildTroopKindBadge(
                'مشاة: ${_formatNumber(_summary.totalInfantry)}',
                const Color(0xFF3B82F6),
              ),
              _buildTroopKindBadge(
                'رماة: ${_formatNumber(_summary.totalArchers)}',
                const Color(0xFF10B981),
              ),
              _buildTroopKindBadge(
                'فرسان: ${_formatNumber(_summary.totalCavalry)}',
                const Color(0xFFF59E0B),
              ),
              _buildTroopKindBadge(
                'عربات: ${_formatNumber(_summary.totalChariots)}',
                const Color(0xFF8B5CF6),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceSubtle
            : AppColors.lightSurfaceSubtle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? const Color(0xFF909BB0)
                        : const Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTroopKindBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildTimeFilterBar(Color cardBg, Color borderColor, Color textMuted) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.filter_list,
                size: 16,
                color: AppColors.primaryBronze,
              ),
              const SizedBox(width: 6),
              const Text(
                'الفلاتر الزمنية للسجلات:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip(
                  key: const Key('filter_latest_chip'),
                  label: 'أحدث لقطة لكل قلعة',
                  type: ArmyTimeFilterType.latest,
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  key: const Key('filter_last5_chip'),
                  label: 'آخر 5 لقطات مسجلة',
                  type: ArmyTimeFilterType.last5,
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  key: const Key('filter_after_dt_chip'),
                  label: _afterDt == null
                      ? 'بعد تاريخ محدد'
                      : 'بعد: ${_formatDateTime(_afterDt!)}',
                  type: ArmyTimeFilterType.afterDt,
                  onSelectExtra: _pickAfterDt,
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  key: const Key('filter_range_chip'),
                  label: _rangeStart == null
                      ? 'نطاق زمني محدد'
                      : 'نطاق: ${_rangeStart!.month}/${_rangeStart!.day} - ${_rangeEnd?.day}',
                  type: ArmyTimeFilterType.range,
                  onSelectExtra: _pickRange,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required Key key,
    required String label,
    required ArmyTimeFilterType type,
    VoidCallback? onSelectExtra,
  }) {
    final isSelected = _selectedFilter == type;
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: isSelected,
      onSelected: (val) async {
        if (val) {
          setState(() => _selectedFilter = type);
          if (onSelectExtra != null) {
            onSelectExtra();
          } else {
            _loadAll();
          }
        }
      },
      selectedColor: AppColors.primaryBronze.withValues(alpha: 0.25),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        color: isSelected ? AppColors.primaryBronze : null,
      ),
    );
  }

  Future<void> _pickAfterDt() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _afterDt ?? now.subtract(const Duration(days: 1)),
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      _afterDt = picked;
      _loadAll();
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
      initialDateRange: _rangeStart != null && _rangeEnd != null
          ? DateTimeRange(start: _rangeStart!, end: _rangeEnd!)
          : DateTimeRange(
              start: now.subtract(const Duration(days: 2)),
              end: now,
            ),
    );
    if (pickedRange != null) {
      _rangeStart = pickedRange.start;
      _rangeEnd = pickedRange.end.add(const Duration(hours: 23, minutes: 59));
      _loadAll();
    }
  }

  Widget _buildArmyTableCard(Color cardBg, Color borderColor, Color textMuted) {
    if (_records.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: const Center(
          child: Text(
            'لا توجد سجلات مطابقة للفلتر المحدد.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.table_chart_outlined,
                  size: 18,
                  color: AppColors.primaryBronze,
                ),
                const SizedBox(width: 8),
                Text(
                  'جدول القلاع والتشكيلات (${_records.length} سجل)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                const Text(
                  'UID واسم القلعة مثبتان',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // الجدول ثنائي التقسيم لتحقيق التثبيت (Sticky UID & Name) مع RTL
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // العمودان المثبتان (Sticky Section): UID + اسم القلعة + إجراء التصحيح
              _buildStickyColumns(borderColor, textMuted),
              const VerticalDivider(width: 1, thickness: 1),

              // الأعمدة القابلة للتمرير الأفقي (Scrollable Troops Data)
              Expanded(child: _buildScrollableColumns(borderColor, textMuted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStickyColumns(Color borderColor, Color textMuted) {
    const fixedWidth = 260.0;
    return SizedBox(
      width: fixedWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس العمودين المثبتين
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: widget.isDarkMode
                ? AppColors.darkSurfaceSubtle
                : AppColors.lightSurfaceSubtle,
            alignment: Alignment.centerRight,
            child: const Row(
              children: [
                SizedBox(
                  width: 75,
                  child: Text(
                    'UID',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Text(
                    'اسم القلعة',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                SizedBox(width: 32),
              ],
            ),
          ),
          const Divider(height: 1),

          // صفوف البيانات المثبتة (قابلة للنقر لاستعراض سجل اللاعب التاريخي)
          ..._records.map((r) {
            return InkWell(
              key: Key('player_row_${r.playerUid}'),
              onTap: () => _showPlayerHistoryDialog(r),
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: borderColor, width: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 75,
                      child: Text(
                        r.playerUid.isNotEmpty ? r.playerUid : '—',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.castleName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (r.isCorrection)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.statusSuccess.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'v${r.revisionVersion}',
                                    style: const TextStyle(
                                      fontSize: 9,
                                      color: AppColors.statusSuccess,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            '[${r.allianceTag}] م#${r.kingdomNumber}',
                            style: TextStyle(fontSize: 10, color: textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: Key('open_player_shared_profile_${r.playerUid}'),
                      icon: const Icon(
                        Icons.person_search_outlined,
                        size: 16,
                        color: AppColors.primaryBronze,
                      ),
                      tooltip: 'استعراض البيانات المشتركة',
                      onPressed: () => _openPlayerDetailSheet(r),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildScrollableColumns(Color borderColor, Color textMuted) {
    // تحديد الأعمدة المرئية وفق التفضيلات
    final columns = <_TableColumnInfo>[];

    if (_colPrefs.showGrandTotal) {
      columns.add(
        _TableColumnInfo(
          title: 'إجمالي الجيش',
          getValue: (r) => _formatNumber(r.troops.totalTroops),
          isHighlighted: true,
        ),
      );
    }
    if (_colPrefs.showCombatPower) {
      columns.add(
        _TableColumnInfo(
          title: 'القوة القتالية',
          getValue: (r) => _formatNumber(r.combatPower),
        ),
      );
    }
    if (_colPrefs.showInfantry) {
      columns.add(
        _TableColumnInfo(
          title: 'إجمالي المشاة',
          getValue: (r) => _formatNumber(r.troops.totalInfantry),
        ),
      );
    }
    if (_colPrefs.showArchers) {
      columns.add(
        _TableColumnInfo(
          title: 'إجمالي الرماة',
          getValue: (r) => _formatNumber(r.troops.totalArchers),
        ),
      );
    }
    if (_colPrefs.showCavalry) {
      columns.add(
        _TableColumnInfo(
          title: 'إجمالي الفرسان',
          getValue: (r) => _formatNumber(r.troops.totalCavalry),
        ),
      );
    }
    if (_colPrefs.showChariots) {
      columns.add(
        _TableColumnInfo(
          title: 'إجمالي العربات',
          getValue: (r) => _formatNumber(r.troops.totalChariots),
        ),
      );
    }
    if (_colPrefs.showGold) {
      columns.add(
        _TableColumnInfo(
          title: 'المذهب (T13)',
          getValue: (r) => _formatNumber(
            (r.troops.infantryByTier['مذهب'] ?? 0) +
                (r.troops.archersByTier['مذهب'] ?? 0) +
                (r.troops.cavalryByTier['مذهب'] ?? 0) +
                (r.troops.chariotsByTier['مذهب'] ?? 0),
          ),
        ),
      );
    }
    if (_colPrefs.showArmored) {
      columns.add(
        _TableColumnInfo(
          title: 'المدرع',
          getValue: (r) => _formatNumber(
            (r.troops.infantryByTier['مدرع'] ?? 0) +
                (r.troops.archersByTier['مدرع'] ?? 0) +
                (r.troops.cavalryByTier['مدرع'] ?? 0) +
                (r.troops.chariotsByTier['مدرع'] ?? 0),
          ),
        ),
      );
    }
    if (_colPrefs.showSuper12) {
      columns.add(
        _TableColumnInfo(
          title: 'خارق 12',
          getValue: (r) => _formatNumber(
            (r.troops.infantryByTier['خارق 12'] ?? 0) +
                (r.troops.archersByTier['خارق 12'] ?? 0) +
                (r.troops.cavalryByTier['خارق 12'] ?? 0) +
                (r.troops.chariotsByTier['خارق 12'] ?? 0),
          ),
        ),
      );
    }

    // عمود تاريخ اللقطة والتصحيح
    columns.add(
      _TableColumnInfo(
        title: 'وقت اللقطة',
        width: 140,
        getValue: (r) => _formatDateTime(r.recordedAt),
      ),
    );

    // عمود الإجراءات (زر التصحيح غير المدمر)
    columns.add(
      _TableColumnInfo(
        title: 'إجراء',
        width: 90,
        customWidget: (r) => TextButton(
          key: Key('correct_btn_${r.id}'),
          onPressed: () => _showCorrectionDialog(r),
          child: const Text('تصحيح', style: TextStyle(fontSize: 12)),
        ),
      ),
    );

    return SingleChildScrollView(
      controller: _horizontalDataController,
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // رأس الأعمدة القابلة للتمرير
          Container(
            height: 48,
            color: widget.isDarkMode
                ? AppColors.darkSurfaceSubtle
                : AppColors.lightSurfaceSubtle,
            child: Row(
              children: columns.map((col) {
                return Container(
                  width: col.width,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  child: Text(
                    col.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),

          // صفوف البيانات
          ..._records.map((r) {
            return Container(
              height: 56,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: borderColor, width: 0.5),
                ),
              ),
              child: Row(
                children: columns.map((col) {
                  return Container(
                    width: col.width,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    child: col.customWidget != null
                        ? col.customWidget!(r)
                        : Text(
                            col.getValue!(r),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: col.isHighlighted
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: col.isHighlighted
                                  ? AppColors.primaryBronze
                                  : null,
                            ),
                          ),
                  );
                }).toList(),
              ),
            );
          }),
        ],
      ),
    );
  }

  void _showColumnCustomizerDialog() {
    var tempPrefs = _colPrefs;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Row(
                  children: [
                    Icon(
                      Icons.view_column_outlined,
                      color: AppColors.primaryBronze,
                    ),
                    SizedBox(width: 8),
                    Text('تخصيص أعمدة الجيش'),
                  ],
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CheckboxListTile(
                        title: const Text('إجمالي الجيش'),
                        value: tempPrefs.showGrandTotal,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showGrandTotal: v);
                        }),
                      ),
                      CheckboxListTile(
                        title: const Text('القوة القتالية'),
                        value: tempPrefs.showCombatPower,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showCombatPower: v);
                        }),
                      ),
                      const Divider(),
                      CheckboxListTile(
                        title: const Text('المشاة'),
                        value: tempPrefs.showInfantry,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showInfantry: v);
                        }),
                      ),
                      CheckboxListTile(
                        title: const Text('الرماة'),
                        value: tempPrefs.showArchers,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showArchers: v);
                        }),
                      ),
                      CheckboxListTile(
                        title: const Text('الفرسان'),
                        value: tempPrefs.showCavalry,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showCavalry: v);
                        }),
                      ),
                      CheckboxListTile(
                        title: const Text('العربات'),
                        value: tempPrefs.showChariots,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showChariots: v);
                        }),
                      ),
                      const Divider(),
                      CheckboxListTile(
                        title: const Text('رتبة المذهب (T13)'),
                        value: tempPrefs.showGold,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showGold: v);
                        }),
                      ),
                      CheckboxListTile(
                        title: const Text('رتبة المدرع'),
                        value: tempPrefs.showArmored,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showArmored: v);
                        }),
                      ),
                      CheckboxListTile(
                        title: const Text('رتبة خارق 12'),
                        value: tempPrefs.showSuper12,
                        onChanged: (v) => setDialogState(() {
                          tempPrefs = tempPrefs.copyWith(showSuper12: v);
                        }),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    key: const Key('save_column_prefs_btn'),
                    onPressed: () async {
                      await _repo.saveColumnPreferences(tempPrefs);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      _loadAll();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBronze,
                      foregroundColor: const Color(0xFF1A1408),
                    ),
                    child: const Text('حفظ التفضيلات'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showCorrectionDialog(CoordinatorArmyRecord record) {
    final infController = TextEditingController(
      text: '${record.troops.totalInfantry}',
    );
    final arcController = TextEditingController(
      text: '${record.troops.totalArchers}',
    );
    final cavController = TextEditingController(
      text: '${record.troops.totalCavalry}',
    );
    final chaController = TextEditingController(
      text: '${record.troops.totalChariots}',
    );
    final powerController = TextEditingController(
      text: '${record.combatPower.toInt()}',
    );
    final reasonController = TextEditingController(text: 'تدقيق منسق ميداني');

    showDialog(
      context: context,
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(
              'تصحيح أرقام ${record.castleName} (v${record.revisionVersion + 1})',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBronze.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'ملاحظة هامة: هذا التصحيح ينشئ نسخة جديدة ولن يمحو السجل السابق إطلاقاً.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('correct_inf_input'),
                    controller: infController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'إجمالي المشاة',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('correct_arc_input'),
                    controller: arcController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'إجمالي الرماة',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('correct_cav_input'),
                    controller: cavController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'إجمالي الفرسان',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('correct_cha_input'),
                    controller: chaController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'إجمالي العربات',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('correct_power_input'),
                    controller: powerController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'القوة القتالية',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('correct_reason_input'),
                    controller: reasonController,
                    decoration: const InputDecoration(labelText: 'سبب التصحيح'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                key: const Key('confirm_correction_btn'),
                onPressed: () async {
                  final newInf = int.tryParse(infController.text.trim()) ?? 0;
                  final newArc = int.tryParse(arcController.text.trim()) ?? 0;
                  final newCav = int.tryParse(cavController.text.trim()) ?? 0;
                  final newCha = int.tryParse(chaController.text.trim()) ?? 0;
                  final newPower =
                      double.tryParse(powerController.text.trim()) ??
                      record.combatPower;

                  final updatedTroops = CastleTroopInventory(
                    infantryByTier: {'مذهب': newInf},
                    archersByTier: {'مذهب': newArc},
                    cavalryByTier: {'مذهب': newCav},
                    chariotsByTier: {'مذهب': newCha},
                  );

                  await _repo.createCorrectionRecord(
                    originalRecord: record,
                    newTroops: updatedTroops,
                    newCombatPower: newPower,
                    correctedBy: 'منسق المعركة',
                    reason: reasonController.text.trim(),
                  );

                  if (ctx.mounted) Navigator.of(ctx).pop();
                  _loadAll();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: const Color(0xFF1A1408),
                ),
                child: const Text('حفظ النسخة التصحيحية'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showPlayerHistoryDialog(CoordinatorArmyRecord record) async {
    final last5Records = await _repo.getPlayerLast5(record.playerUid);
    final allHistory = await _repo.getPlayerHistory(record.playerUid);
    var showAll = false;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final displayList = showAll ? allHistory : last5Records;

            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: Row(
                  children: [
                    const Icon(Icons.history, color: AppColors.primaryBronze),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'سجل لقطات ${record.castleName} (${record.playerUid})',
                        style: const TextStyle(fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              showAll
                                  ? 'كامل السجل الزمني (${allHistory.length} لقطة)'
                                  : 'آخر 5 لقطات مسجلة للقلعة (last5)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setDialogState(() {
                                  showAll = !showAll;
                                });
                              },
                              child: Text(
                                showAll ? 'عرض آخر 5 فقط' : 'عرض كامل التاريخ',
                              ),
                            ),
                          ],
                        ),
                        const Divider(),
                        ...displayList.map((snap) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: snap.isCorrection
                                    ? AppColors.statusSuccess.withValues(
                                        alpha: 0.5,
                                      )
                                    : Theme.of(context).dividerColor
                                          .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          _formatDateTime(snap.recordedAt),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                        if (snap.isCorrection) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.statusSuccess
                                                  .withValues(alpha: 0.2),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              'تصحيح v${snap.revisionVersion}',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: AppColors.statusSuccess,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      'إجمالي الجيش: ${_formatNumber(snap.troops.totalTroops)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryBronze,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'مشاة: ${_formatNumber(snap.troops.totalInfantry)} | رماة: ${_formatNumber(snap.troops.totalArchers)} | فرسان: ${_formatNumber(snap.troops.totalCavalry)} | عربات: ${_formatNumber(snap.troops.totalChariots)}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                if (snap.correctionReason != null &&
                                    snap.correctionReason!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'السبب: ${snap.correctionReason} (بواسطة ${snap.correctedBy ?? "المنسق"})',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: AppColors.statusWarning,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton.icon(
                    key: const Key('view_player_shared_profile_dialog_btn'),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openPlayerDetailSheet(record);
                    },
                    icon: const Icon(Icons.person_search_outlined, size: 16),
                    label: const Text('البيانات المشتركة'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openPlayerDetailSheet(CoordinatorArmyRecord record) {
    CoordinatorPlayerDetailSheet.show(
      context,
      record: record,
      sharingService: PlayerCoordinatorSharingService(),
      onRequestUpdate: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CoordinatorDataRequestsScreen(
              isDarkMode: widget.isDarkMode,
              onToggleTheme: widget.onToggleTheme,
            ),
          ),
        );
      },
    );
  }

  Widget _buildAccessDeniedScaffold(BuildContext context) {
    return Scaffold(
      key: const Key('coordinator_access_denied_scaffold'),
      appBar: AppBar(
        title: const Text('غير مصرح'),
        leading: Navigator.canPop(context) ? const BackButton() : null,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock_person, size: 64, color: Colors.redAccent),
              const SizedBox(height: 16),
              const Text(
                'الوصول محجوب: هذه الشاشة مخصصة لمنسق المملكة وصاحب المملكة فقط.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'يجب تسجيل الدخول بحساب نشط يحمل دور صاحب المملكة أو منسق معتمد. لا تملك صلاحية الاطلاع على جيوش وتشكيلات المملكة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                key: const Key('coordinator_access_denied_back_btn'),
                onPressed: () {
                  if (Navigator.canPop(context)) {
                    Navigator.of(context).pop();
                  }
                },
                child: const Text('العودة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TableColumnInfo {
  final String title;
  final double width;
  final String Function(CoordinatorArmyRecord)? getValue;
  final Widget Function(CoordinatorArmyRecord)? customWidget;
  final bool isHighlighted;

  _TableColumnInfo({
    required this.title,
    this.width = 110,
    this.getValue,
    this.customWidget,
    this.isHighlighted = false,
  });
}
