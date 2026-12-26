import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../calculators/training_calculator_screen.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../rbac/models/rbac_models.dart';
import '../../rbac/services/audit_repository.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../services/offline_first_war_repository.dart';
import '../services/war_repository.dart';

/// لوحة مصفوفة الحرب المخصصة لمساعد المنسق (REQ-49)
///
/// تطبق بدقة:
/// 1. متطلبات مواصفات الدور (PROJECT_SPEC.md: §1.4, §4.1):
///    - مساعد المنسق مقيد بالمهام والقطاعات المفوضة له فقط.
///    - حظر تام لإنشاء الحروب وتجميدها (محصورة بالمنسق وصاحب المملكة).
/// 2. فحص الصلاحيات السبع مع فحص تاريخ الانتهاء الصارم (REQ-41):
///    - editWarMatrix: إدارة المشاركين ومصفوفة الجيش.
///    - reviewAndApprove: تدقيق واعتماد الإدخالات واللقطات.
///    - manageOpponentData: إدارة وتحديث بيانات الخصوم والمسيرات.
///    - inputOnBehalf: إدخال البيانات نيابة عن المتغيبين.
///    - openCloseIntervals: التحكم في فترات الإدخال.
///    - exportWarReports: تصدير تقارير الحرب.
/// 3. ميثاق الصدق في الواجهة (UI Truthfulness): توضيح الحالة المحلية (Offline-First / Pending Sync).
class AssistantWarMatrixScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final WarRepository? repository;
  final AuditRepository? auditRepository;
  final Set<AssistantPermission>? overrideAssistantPermissions;
  final Iterable<GrantedAssistantPermission>? overrideGrantedPermissions;
  final AppRole? overrideRole;

  const AssistantWarMatrixScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.auditRepository,
    this.overrideAssistantPermissions,
    this.overrideGrantedPermissions,
    this.overrideRole,
  });

  @override
  State<AssistantWarMatrixScreen> createState() =>
      _AssistantWarMatrixScreenState();
}

class _AssistantWarMatrixScreenState extends State<AssistantWarMatrixScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final WarRepository _repository;
  late final AuditRepository _auditRepo;
  bool _createdRepositoryLocally = false;

  AppRole _currentRole = AppRole.assistantCoordinator;
  Set<AssistantPermission> _assistantPermissions = {};
  List<GrantedAssistantPermission> _grantedPermissionsList = [];

  bool _isLoading = true;
  WarEntity? _selectedWar;
  List<WarParticipant> _participants = [];
  List<WarEntry> _entries = [];
  List<WarOpponentKingdom> _opponents = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    if (widget.repository == null) {
      _repository = OfflineFirstWarRepository();
      _createdRepositoryLocally = true;
    } else {
      _repository = widget.repository!;
    }
    _auditRepo = widget.auditRepository ?? LocalAuditRepository();

    _initPermissions();
    _loadWarData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    final repo = _repository;
    if (_createdRepositoryLocally && repo is OfflineFirstWarRepository) {
      repo.dispose();
    }
    super.dispose();
  }

  void _initPermissions() {
    final session = SupabaseAuthService.instance.currentSession;
    _currentRole =
        widget.overrideRole ??
        (session.userId.isNotEmpty ? session.primaryRole : AppRole.player);

    if (widget.overrideGrantedPermissions != null) {
      _grantedPermissionsList = widget.overrideGrantedPermissions!.toList();
      _assistantPermissions = _grantedPermissionsList
          .where((g) => g.isGranted && !g.isExpired)
          .map((g) => g.permission)
          .toSet();
      return;
    }

    if (widget.overrideAssistantPermissions != null) {
      _assistantPermissions = widget.overrideAssistantPermissions!;
      _grantedPermissionsList = _assistantPermissions
          .map(
            (p) => GrantedAssistantPermission(
              permission: p,
              isGranted: true,
              grantedAt: DateTime.now(),
            ),
          )
          .toList();
      return;
    }

    // القراءة من الجلسة الموثقة
    final perms = <AssistantPermission>{};
    for (final r in session.rawRoles) {
      final p = AssistantPermissionExtension.fromKey(r);
      if (p != null) perms.add(p);
    }
    _assistantPermissions = perms;
    _grantedPermissionsList = perms
        .map(
          (p) => GrantedAssistantPermission(
            permission: p,
            isGranted: true,
            grantedAt: DateTime.now(),
          ),
        )
        .toList();
  }

  bool _hasPermission(AssistantPermission permission) {
    if (_currentRole == AppRole.coordinator ||
        _currentRole == AppRole.kingdomOwner) {
      return true;
    }
    if (_currentRole != AppRole.assistantCoordinator) {
      return false;
    }

    if (_grantedPermissionsList.isNotEmpty) {
      return RBACAuthorityManager.hasAssistantPermissionWithExpiry(
        role: _currentRole,
        grantedPermissions: _grantedPermissionsList,
        requiredPermission: permission,
      );
    }

    return RBACAuthorityManager.hasAssistantPermission(
      role: _currentRole,
      grantedPermissions: _assistantPermissions,
      requiredPermission: permission,
    );
  }

  Future<void> _loadWarData() async {
    setState(() => _isLoading = true);
    try {
      final repo = _repository;
      if (repo is OfflineFirstWarRepository) {
        try {
          await repo.syncAll();
        } catch (_) {}
      }
      final wars = await _repository.getWars();
      WarEntity? current = _selectedWar;

      if (wars.isEmpty) {
        _selectedWar = null;
        if (mounted) {
          setState(() {
            _participants = [];
            _entries = [];
            _opponents = [];
          });
        }
        return;
      }

      current = current != null
          ? wars.firstWhere(
              (w) => w.id == current!.id,
              orElse: () => wars.first,
            )
          : wars.first;

      _selectedWar = current;
      await _loadDetailsForWar(current.id);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadDetailsForWar(String warId) async {
    final parts = await _repository.getParticipants(warId);
    final entries = await _repository.getEntries(warId);
    final opps = await _repository.getOpponents(warId);

    if (mounted) {
      setState(() {
        _participants = parts;
        _entries = entries;
        _opponents = opps;
      });
    }
  }

  void _showAddParticipantDialog() {
    if (_selectedWar == null) return;
    if (!_hasPermission(AssistantPermission.editWarMatrix)) {
      _showPermissionDeniedSnackBar('تعديل مصفوفة المشاركين (edit_war_matrix)');
      return;
    }

    final nameController = TextEditingController();
    final armyController = TextEditingController(text: '500000');
    final budgetController = TextEditingController(text: '50');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.person_add_alt, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('إضافة مشارك للمصفوفة'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('participant_name_input'),
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'اسم اللاعب',
                    hintText: 'مثال: أسد الصحراء',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('participant_army_input'),
                  controller: armyController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الجيش الأساسي المعتمد',
                    hintText: '500000',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('participant_budget_input'),
                  controller: budgetController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'نسبة ميزانية المشاركة (%)',
                    hintText: '50',
                  ),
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
              key: const Key('confirm_add_participant_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (!_hasPermission(AssistantPermission.editWarMatrix)) {
                  _showPermissionDeniedSnackBar(
                    'تعديل مصفوفة المشاركين (edit_war_matrix)',
                  );
                  return;
                }

                final name = nameController.text.trim();
                final army = int.tryParse(armyController.text.trim()) ?? 0;
                final budget =
                    double.tryParse(budgetController.text.trim()) ?? 50.0;

                if (name.isEmpty || army <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'يرجى إدخال اسم صحيح وحجم جيش أكبر من الصفر.',
                      ),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                  return;
                }

                if (_selectedWar == null) return;

                final newPart = WarParticipant(
                  id: 'part-${DateTime.now().millisecondsSinceEpoch}',
                  warId: _selectedWar!.id,
                  playerId: 'usr-${DateTime.now().millisecondsSinceEpoch}',
                  playerName: name,
                  baselineArmy: army,
                  participationBudgetPct: budget,
                  lockedBaselineSpeedups: 50.0,
                  lockedBaselineCoins: 1000.0,
                );

                await _repository.saveParticipant(newPart);
                await _auditRepo.appendLog(
                  AuditLogEntry(
                    id: 'log-${DateTime.now().millisecondsSinceEpoch}',
                    timestamp: DateTime.now(),
                    actorId: 'assistant-coordinator',
                    actorRole: AppRole.assistantCoordinator,
                    actionType: 'add_war_participant',
                    targetEntity: newPart.id,
                    details: 'إضافة المشارك $name لمصفوفة الحرب بواسطة المساعد',
                  ),
                );

                if (ctx.mounted) Navigator.of(ctx).pop();
                if (!mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تمت إضافة $name للمصفوفة بنجاح (محلياً - بانتظار المزامنة)',
                    ),
                    backgroundColor: AppColors.statusSuccess,
                  ),
                );
                await _loadDetailsForWar(_selectedWar!.id);
              },
              child: const Text('إضافة للمصفوفة'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _approveEntry(WarEntry entry) async {
    if (!_hasPermission(AssistantPermission.reviewAndApprove)) {
      _showPermissionDeniedSnackBar(
        'تدقيق واعتماد اللقطات (review_and_approve)',
      );
      return;
    }

    if (entry.overrideReason != null &&
        entry.overrideReason!.contains('تم التدقيق والاعتماد')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تدقيق هذا الإدخال واعتماده مسبقاً.'),
          backgroundColor: AppColors.statusWarning,
        ),
      );
      return;
    }

    final updated = WarEntry(
      id: entry.id,
      warId: entry.warId,
      intervalId: entry.intervalId,
      segmentId: entry.segmentId,
      playerId: entry.playerId,
      intervalNumber: entry.intervalNumber,
      recordedAt: entry.recordedAt,
      entrySource: EntrySource.onTime,
      armyLost: entry.armyLost,
      armyHealed: entry.armyHealed,
      armyAdded: entry.armyAdded,
      speedupsUsed: entry.speedupsUsed,
      coinsUsed: entry.coinsUsed,
      resourcesUsed: entry.resourcesUsed,
      overrideReason: 'تم التدقيق والاعتماد بواسطة مساعد المنسق',
      coordinatorId: 'assistant-reviewer',
    );

    await _repository.saveEntry(updated);
    await _auditRepo.appendLog(
      AuditLogEntry(
        id: 'log-${DateTime.now().millisecondsSinceEpoch}',
        timestamp: DateTime.now(),
        actorId: 'assistant-coordinator',
        actorRole: AppRole.assistantCoordinator,
        actionType: 'review_and_approve_entry',
        targetEntity: entry.id,
        details:
            'اعتماد وتدقيق إدخال الفترة #${entry.intervalNumber} للاعب ${entry.playerId}',
      ),
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم تدقيق واعتماد الإدخال بنجاح (محلياً - بانتظار المزامنة)',
        ),
        backgroundColor: AppColors.statusSuccess,
      ),
    );
    await _loadDetailsForWar(entry.warId);
  }

  void _showEditOpponentDialog(WarOpponentKingdom opponent) {
    if (!_hasPermission(AssistantPermission.manageOpponentData)) {
      _showPermissionDeniedSnackBar(
        'إدارة بيانات الخصوم (manage_opponent_data)',
      );
      return;
    }

    final notesController = TextEditingController(
      text: opponent.coordinatorNotes,
    );

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.military_tech_outlined,
                color: AppColors.primaryBronze,
              ),
              const SizedBox(width: 8),
              Text('تحديث بيانات الخصم #${opponent.kingdomNumber}'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'القائد: ${opponent.leaderName} — الحالة الحالية: ${opponent.marchStatus.label}',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('opponent_notes_input'),
                  controller: notesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات المنسق والمساعد التكتيكية',
                    hintText: 'تحديث توقيت المسيرة أو تشكيلة الخصم...',
                  ),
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
              key: Key('confirm_edit_opponent_${opponent.id}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (!_hasPermission(AssistantPermission.manageOpponentData)) {
                  _showPermissionDeniedSnackBar(
                    'إدارة بيانات الخصوم (manage_opponent_data)',
                  );
                  return;
                }

                final updated = WarOpponentKingdom(
                  id: opponent.id,
                  warId: opponent.warId,
                  kingdomNumber: opponent.kingdomNumber,
                  leaderName: opponent.leaderName,
                  marchStatus: opponent.marchStatus,
                  currentTraits: opponent.currentTraits,
                  coordinatorNotes: notesController.text.trim(),
                );

                await _repository.saveOpponent(updated);
                await _auditRepo.appendLog(
                  AuditLogEntry(
                    id: 'log-${DateTime.now().millisecondsSinceEpoch}',
                    timestamp: DateTime.now(),
                    actorId: 'assistant-coordinator',
                    actorRole: AppRole.assistantCoordinator,
                    actionType: 'update_opponent_data',
                    targetEntity: opponent.id,
                    details:
                        'تحديث بيانات وملاحظات الخصم #${opponent.kingdomNumber} بواسطة المساعد',
                  ),
                );

                if (ctx.mounted) Navigator.of(ctx).pop();
                if (!mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'تم تحديث بيانات الخصم بنجاح (محلياً - بانتظار المزامنة)',
                    ),
                    backgroundColor: AppColors.statusSuccess,
                  ),
                );
                await _loadDetailsForWar(opponent.warId);
              },
              child: const Text('حفظ التعديل'),
            ),
          ],
        );
      },
    );
  }

  void _showPermissionDeniedSnackBar(String permName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('العملية محجوبة: لا تملك صلاحية $permName المطلوبة.'),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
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
    if (_currentRole == AppRole.player) {
      return Scaffold(
        key: const Key('assistant_access_denied_scaffold'),
        appBar: AppBar(
          title: const Text('غير مصرح'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.gavel, size: 64, color: Colors.redAccent),
                const SizedBox(height: 16),
                const Text(
                  'الوصول محجوب: هذه اللوحة مخصصة لمساعد المنسق والمنسقين فقط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'لا يملك حساب اللاعب صلاحية الوصول إلى مصفوفة الحرب التكتيكية.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('العودة للرئيسية'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopScope,
      child: Scaffold(
        key: const Key('assistant_matrix_screen'),
        appBar: PlatformTopHeader(
          title: 'لوحة مصفوفة الحرب للمساعد',
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          showKingdomSelector: true,
          showSyncBadge: false,
          showLogout: true,
          logoutButtonKey: const Key('assistant_logout_btn'),
          onBackStep: Navigator.canPop(context)
              ? () => Navigator.of(context).pop()
              : null,
          extraActions: [
            IconButton(
              key: const Key('assistant_open_calculators_btn'),
              tooltip: 'حاسبات المعركة والتطوير',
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
              tooltip: 'تحديث البيانات',
              icon: const Icon(Icons.refresh),
              onPressed: _loadWarData,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: AppColors.primaryBronze,
            labelColor: AppColors.primaryBronze,
            unselectedLabelColor: textMuted,
            tabs: [
              Tab(
                icon: const Icon(Icons.groups_outlined),
                text: 'مصفوفة المشاركين (${_participants.length})',
              ),
              Tab(
                icon: const Icon(Icons.fact_check_outlined),
                text: 'تدقيق الإدخالات (${_entries.length})',
              ),
              Tab(
                icon: const Icon(Icons.military_tech_outlined),
                text: 'الخصوم والمسيرات (${_opponents.length})',
              ),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  // 1. شريط حراسة دور المساعد الصارم (Assistant Role Guard Banner)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    color: Colors.blueGrey.withValues(alpha: 0.12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.gavel,
                          color: AppColors.primaryBronze,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'حراسة دور مساعد المنسق (PROJECT_SPEC.md: §1.4): العمليات محصورة بالمهام المفوضة لك فقط. إنشاء الحروب أو تجميدها محظور برمجياً.',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.blueGrey.shade200
                                  : Colors.blueGrey.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. شريط الصلاحيات المفوضة للمساعد (Assistant Permissions Bar)
                  _buildPermissionsBar(cardBg, textMuted),

                  // 3. محدد الحرب النشطة
                  if (_selectedWar != null) _buildWarSelectorHeader(cardBg),

                  // 4. محتوى التبويبات الثلاثة أو الحالة الفارغة عند عدم وجود حروب
                  Expanded(
                    child: _selectedWar == null
                        ? Center(
                            key: const Key('assistant_no_wars_empty_state'),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.shield_outlined,
                                    size: 52,
                                    color: textMuted,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'لا توجد حروب نشطة حالياً في مملكتك',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'بانتظار قيام المنسق أو صاحب المملكة بإنشاء حرب وتفويضك لمتابعتها.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                    onPressed: _loadWarData,
                                    icon: const Icon(Icons.refresh, size: 18),
                                    label: const Text('تحديث الحروب'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : TabBarView(
                      physics: const NeverScrollableScrollPhysics(),
                      controller: _tabController,
                      children: [
                        _buildParticipantsMatrixTab(cardBg, textMuted),
                        _buildEntriesReviewTab(cardBg, textMuted),
                        _buildOpponentsTab(cardBg, textMuted),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // شريط استعراض الصلاحيات السبع
  Widget _buildPermissionsBar(Color cardBg, Color textMuted) {
    return Container(
      key: const Key('assistant_permissions_bar'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border(
          bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'حالة الصلاحيات المفوضة:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'محلي (Offline-First)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: AssistantPermission.values.map((perm) {
                final isGranted = _hasPermission(perm);
                final chipColor = isGranted
                    ? AppColors.statusSuccess
                    : Colors.grey.shade600;

                return Container(
                  key: Key('perm_chip_${perm.name}'),
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: chipColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: chipColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isGranted ? Icons.check_circle : Icons.lock_outline,
                        size: 12,
                        color: chipColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        perm.name,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: chipColor,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarSelectorHeader(Color cardBg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.primaryBronze.withValues(alpha: 0.08),
      child: Row(
        children: [
          const Icon(
            Icons.military_tech,
            color: AppColors.primaryBronze,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _selectedWar!.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'الحالة: ${_selectedWar!.status.label} | الخصم: مملكة #${_selectedWar!.opponentKingdomNumber}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // التبويب 1: مصفوفة المشاركين
  Widget _buildParticipantsMatrixTab(Color cardBg, Color textMuted) {
    final canEdit = _hasPermission(AssistantPermission.editWarMatrix);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            const Text(
              'مصفوفة المشاركين والقطاعات التكتيكية',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            ElevatedButton.icon(
              key: const Key('add_participant_matrix_btn'),
              icon: Icon(canEdit ? Icons.add : Icons.lock, size: 16),
              label: const Text('إضافة مشارك للمصفوفة'),
              style: ElevatedButton.styleFrom(
                backgroundColor: canEdit
                    ? AppColors.primaryBronze
                    : Colors.grey.shade600,
                foregroundColor: Colors.white,
              ),
              onPressed: canEdit ? _showAddParticipantDialog : null,
            ),
          ],
        ),
        if (!canEdit) ...[
          const SizedBox(height: 6),
          Text(
            '⚠️ ميزة التعديل مقفلة: تتطلب صلاحية edit_war_matrix.',
            style: TextStyle(fontSize: 11, color: Colors.orange.shade700),
          ),
        ],
        const SizedBox(height: 12),
        ..._participants.map((p) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.primaryBronze.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primaryBronze.withValues(
                    alpha: 0.15,
                  ),
                  child: const Icon(
                    Icons.person,
                    color: AppColors.primaryBronze,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.playerName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'مشارك معتمد في الحرب',
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // التبويب 2: تدقيق واعتماد الإدخالات
  Widget _buildEntriesReviewTab(Color cardBg, Color textMuted) {
    final canReview = _hasPermission(AssistantPermission.reviewAndApprove);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            const Text(
              'سجل إدخالات اللاعبين التكتيكية',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: canReview
                    ? AppColors.statusSuccess.withValues(alpha: 0.15)
                    : Colors.grey.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                canReview ? 'صلاحية التدقيق مفعلة' : 'قراءة فقط',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: canReview ? AppColors.statusSuccess : Colors.grey,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_entries.isEmpty)
          Center(
            child: Text(
              'لا توجد إدخالات مسجلة حالياً.',
              style: TextStyle(fontSize: 12, color: textMuted),
            ),
          ),
        ..._entries.map((e) {
          final isApproved = e.overrideReason?.contains('مساعد') ?? false;

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isApproved
                    ? AppColors.statusSuccess.withValues(alpha: 0.4)
                    : AppColors.statusWarning.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'إدخال الفترة #${e.intervalNumber} — اللاعب: ${e.playerId}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isApproved
                            ? AppColors.statusSuccess.withValues(alpha: 0.15)
                            : AppColors.statusWarning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isApproved ? 'معتمد ومحقق' : 'بانتظار التدقيق',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isApproved
                              ? AppColors.statusSuccess
                              : AppColors.statusWarning,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'الخسائر: ${e.armyLost} | المعالجون: ${e.armyHealed} | التسريعات: ${e.speedupsUsed} س',
                  style: TextStyle(fontSize: 12, color: textMuted),
                ),
                if (e.overrideReason != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'ملاحظة: ${e.overrideReason}',
                    style: TextStyle(
                      fontSize: 11,
                      color: isApproved ? AppColors.statusSuccess : textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton.icon(
                    key: Key('approve_entry_btn_${e.id}'),
                    icon: Icon(
                      isApproved
                          ? Icons.check
                          : (canReview ? Icons.done_all : Icons.lock),
                      size: 16,
                    ),
                    label: Text(
                      isApproved ? 'تم التدقيق' : 'تدقيق واعتماد اللقطة',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isApproved
                          ? Colors.grey.shade400
                          : (canReview
                                ? AppColors.statusSuccess
                                : Colors.grey.shade600),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: (!isApproved && canReview)
                        ? () => _approveEntry(e)
                        : null,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // التبويب 3: الخصوم والمسيرات
  Widget _buildOpponentsTab(Color cardBg, Color textMuted) {
    final canManage = _hasPermission(AssistantPermission.manageOpponentData);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            const Text(
              'ممالك الخصوم والمسيرات العسكرية',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: canManage
                    ? AppColors.primaryBronze.withValues(alpha: 0.15)
                    : Colors.grey.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                canManage ? 'تعديل الخصوم مفعل' : 'قراءة فقط',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: canManage ? AppColors.primaryBronze : Colors.grey,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._opponents.map((o) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'مملكة #${o.kingdomNumber} (${o.leaderName})',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        o.marchStatus.label,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'السمات: مشاة ${o.currentTraits.infantry}/5 | رماة ${o.currentTraits.archers}/5 | فرسان ${o.currentTraits.cavalry}/5',
                  style: TextStyle(fontSize: 12, color: textMuted),
                ),
                if (o.coordinatorNotes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'ملاحظة المنسق: ${o.coordinatorNotes}',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton.icon(
                    key: Key('edit_opponent_btn_${o.id}'),
                    icon: Icon(
                      canManage ? Icons.edit_note : Icons.lock,
                      size: 16,
                    ),
                    label: const Text('تحديث بيانات وملاحظات الخصم'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: canManage
                          ? AppColors.primaryBronze
                          : Colors.grey.shade600,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: canManage
                        ? () => _showEditOpponentDialog(o)
                        : null,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
