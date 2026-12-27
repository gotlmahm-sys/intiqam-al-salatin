import '../../core/widgets/unified_data_table.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../coordinator/screens/dynamic_table_designer_screen.dart';
import '../../coordinator/services/coordinator_army_repository.dart';
import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../models/war_schedule_model.dart';
import '../services/offline_first_war_repository.dart';
import '../services/unified_war_service.dart';
import '../services/war_repository.dart';
import '../widgets/war_march_countdown_widget.dart';
import '../widgets/war_sync_badge.dart';
import '../war_stats_engine.dart';
import '../widgets/live_enemy_radar_sheet.dart';
import '../widgets/opponent_tactical_alerts_card.dart';
import '../widgets/player_war_view.dart';
import '../widgets/post_war_feedback_panel.dart';
import '../widgets/war_ops_and_temporal_sheet.dart';

part 'parts/war_dialogs_part.dart';
part 'parts/war_overview_tab_part.dart';
part 'parts/war_participants_and_entries_part.dart';
part 'parts/war_objectives_and_opponents_part.dart';
part 'parts/war_analytics_and_chips_part.dart';

/// شاشة إدارة الحروب والإحصائيات التكتيكية المتكاملة
/// توفر واجهة شاملة للمنسق واللاعب:
/// 1. دورة حياة الحرب والقوالب
/// 2. المشاركون وربط الميزانيات المحجوزة
/// 3. الجداول الزمنية وحالات الإدخال (في الموعد، متأخر، موروث، تعديل منسق)
/// 4. ممالك الخصوم والمسيرات العسكرية
/// 5. محرك الإحصائيات وتحليل عنق الزجاجة (Bottleneck)
/// 6. المزامنة السحابية ورفع مرفقات المعارك (REQ-44, REQ-47)
class WarManagementScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final AppRole? overrideRole;
  final Set<AssistantPermission>? overrideAssistantPermissions;
  final WarRepository? repository;
  final CloudDataSyncService? syncService;
  final VoidCallback? onGlobalHome;
  final VoidCallback? onSectionHome;

  const WarManagementScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.overrideRole,
    this.overrideAssistantPermissions,
    this.repository,
    this.syncService,
    this.onGlobalHome,
    this.onSectionHome,
  });

  @override
  State<WarManagementScreen> createState() => _WarManagementScreenState();
}

class _WarManagementScreenState extends State<WarManagementScreen>
    with SingleTickerProviderStateMixin {
  late final WarRepository _repository;
  late final CloudDataSyncService _syncService;
  late TabController _tabController;

  List<WarEntity> _wars = [];
  WarEntity? _selectedWar;
  List<WarTemplate> _templates = [];
  List<WarParticipant> _participants = [];
  List<WarInterval> _intervals = [];
  List<WarEntry> _entries = [];
  List<WarOpponentKingdom> _opponents = [];
  List<CoordinatorAuditLog> _auditLogs = [];
  List<KingdomWarSchedule> _schedules = [];
  List<WarBuildingObjective> _objectives = [];
  List<PlayerObjectiveAssignment> _assignments = [];

  AppRole _currentRole = AppRole.player;
  Set<AssistantPermission> _assistantPermissions = {};
  final bool _showAdvancedCoordinatorViewForPlayer = false;

  bool get _canCreateWar => RBACAuthorityManager.canCreateWar(_currentRole);
  bool get _canFreezeWar => RBACAuthorityManager.canFreezeWar(_currentRole);
  bool get _canManageOpponents => RBACAuthorityManager.canManageOpponents(
    role: _currentRole,
    assistantPermissions: _assistantPermissions,
  );
  bool get _canManageParticipants => RBACAuthorityManager.canManageParticipants(
    role: _currentRole,
    assistantPermissions: _assistantPermissions,
  );
  bool get _canReviewAndApprove => RBACAuthorityManager.canReviewAndApprove(
    role: _currentRole,
    assistantPermissions: _assistantPermissions,
  );

  bool _isLoading = true;
  bool _isSyncing = false;
  bool _createdRepositoryLocally = false;
  String _activeHubSection = 'hub';
  String _settingsWarId = '';
  String _entrySearchQuery = '';
  String _entryStatusFilter = 'all'; // all | noData | pending | approved
  Set<String> _draftAllowedRoles = {};
  int _draftDefaultMin = 5;
  Timer? _countdownTimer;
  VoidCallback? _kingdomListener;

  @override
  void initState() {
    super.initState();
    if (widget.repository == null) {
      _repository = OfflineFirstWarRepository();
      _createdRepositoryLocally = true;
    } else {
      _repository = widget.repository!;
    }
    _syncService =
        widget.syncService ?? CloudDataSyncService(warRepo: _repository);
    _tabController = TabController(length: 6, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _initUserRole();
    _loadAllData();
    _startMarchTicker();

    _kingdomListener = () {
      if (mounted) {
        _initUserRole();
        _loadAllData();
      }
    };
    ActiveKingdomService.instance.addListener(_kingdomListener!);
  }

  Future<void> _initUserRole() async {
    if (widget.overrideRole != null) {
      if (mounted) {
        setState(() {
          _currentRole = widget.overrideRole!;
          _assistantPermissions = widget.overrideAssistantPermissions ?? {};
        });
      }
      return;
    }
    final kingdomService = ActiveKingdomService.instance;
    final role = kingdomService.hasActiveKingdom
        ? (kingdomService.activeRole ?? AppRole.player)
        : await SupabaseAuthService.instance.getEffectiveRole();

    final session = SupabaseAuthService.instance.currentSession;
    final perms = <AssistantPermission>{};
    if (kingdomService.hasActiveKingdom) {
      perms.addAll(kingdomService.activePermissions);
    } else {
      for (final r in session.rawRoles) {
        final p = AssistantPermissionExtension.fromKey(r);
        if (p != null) perms.add(p);
      }
    }
    if (mounted) {
      setState(() {
        _currentRole = role;
        _assistantPermissions = perms;
      });
    }
  }

  @override
  void dispose() {
    if (_kingdomListener != null) {
      ActiveKingdomService.instance.removeListener(_kingdomListener!);
      _kingdomListener = null;
    }
    _tabController.dispose();
    _countdownTimer?.cancel();
    if (_createdRepositoryLocally && _repository is OfflineFirstWarRepository) {
      _repository.dispose();
    }
    super.dispose();
  }

  void _startMarchTicker() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          _opponents.any((o) => o.marchStatus == MarchStatus.marching)) {
        setState(() {}); // refresh countdown
      }
    });
  }

  int? get _effectiveKingdomNumber =>
      ActiveKingdomService.instance.activeKingdomNumber;

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final kNum = _effectiveKingdomNumber;
    final wars = await _repository.getWars(kingdomNumber: kNum);
    final templates = await _repository.getTemplates();
    final schedules = await _repository.getWarSchedules();

    WarEntity? current = _selectedWar;
    if (current != null) {
      current = wars.firstWhere(
        (w) => w.id == current!.id,
        orElse: () => wars.isNotEmpty ? wars.first : current!,
      );
    } else if (wars.isNotEmpty) {
      current = wars.first;
    }

    if (mounted) {
      setState(() {
        _wars = wars;
        _templates = templates;
        _schedules = schedules;
        _selectedWar = current;
      });
      if (current != null) {
        await _loadWarDetails(current.id);
      } else {
        setState(() {
          _participants = [];
          _intervals = [];
          _entries = [];
          _opponents = [];
          _auditLogs = [];
          _objectives = [];
          _assignments = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadWarDetails(String warId) async {
    final kNum = _effectiveKingdomNumber;
    final parts = await _repository.getParticipants(warId, kingdomNumber: kNum);
    final intervals = await _repository.getIntervals(
      warId,
      kingdomNumber: kNum,
    );
    final entries = await _repository.getEntries(warId, kingdomNumber: kNum);
    final opps = await _repository.getOpponents(warId, kingdomNumber: kNum);
    final logs = _currentRole == AppRole.player
        ? <CoordinatorAuditLog>[]
        : await _repository.getAuditLogs(warId, kingdomNumber: kNum);
    final objs = await _repository.getObjectives(warId, kingdomNumber: kNum);
    final assigns = await _repository.getObjectiveAssignments(
      warId,
      kingdomNumber: kNum,
    );

    // حماية الخصوصية: إخفاء مسودات اللاعبين الآخرين غير المعتمدة عن اللاعب العادي
    final filteredEntries = _currentRole == AppRole.player
        ? entries.where((e) {
            final myUid = SupabaseAuthService.instance.currentSession.userId;
            if (e.playerId == myUid) return true;
            return e.isApproved ||
                e.syncStatus == EntrySyncStatus.authoritativeApproved;
          }).toList()
        : entries;

    if (mounted) {
      setState(() {
        _participants = parts;
        _intervals = intervals;
        _entries = filteredEntries;
        _opponents = opps;
        _auditLogs = logs;
        _objectives = objs;
        _assignments = assigns;
        _isLoading = false;
      });
    }
  }

  // ------------------------- Cloud Sync & Attachment Actions (REQ-44, REQ-47) -------------------------

  Future<void> _syncWarsWithCloud() async {
    setState(() => _isSyncing = true);
    try {
      if (_repository is OfflineFirstWarRepository) {
        final res = await _repository.syncAll();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                res.success
                    ? (res.pushedWarsCount > 0 || res.pulledWarsCount > 0
                          ? 'تمت مزامنة المعارك بنجاح (${res.pushedWarsCount} رفع، ${res.pulledWarsCount} جلب).'
                          : res.message)
                    : res.message,
              ),
              backgroundColor: res.success
                  ? AppColors.statusSuccess
                  : Colors.redAccent,
            ),
          );
        }
      } else {
        final count = await _syncService.syncWars();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _syncService.isCloudAvailable
                    ? 'تمت مزامنة $count معركة بنجاح مع السحابة.'
                    : 'تم حفظ $count معركة محلياً (وضع عدم الاتصال).',
              ),
              backgroundColor: AppColors.statusSuccess,
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        await _loadAllData();
        setState(() => _isSyncing = false);
      }
    }
  }

  void _rebuild(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  // ------------------------- Build Views -------------------------

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: PlatformTopHeader(
          title: 'الحروب',
          onBackStep: _selectedWar != null
              ? () => setState(() => _selectedWar = null)
              : (Navigator.canPop(context)
                    ? () => Navigator.of(context).pop()
                    : null),
          onSectionHome: (_selectedWar != null || _tabController.index != 0)
              ? () {
                  setState(() => _selectedWar = null);
                  _tabController.animateTo(0);
                  widget.onSectionHome?.call();
                }
              : widget.onSectionHome,
          onGlobalHome: widget.onGlobalHome,
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          showKingdomSelector: true,
          showLogout: true,
          logoutButtonKey: const Key('war_top_logout_btn'),
          extraActions: [
            if (_selectedWar != null)
              IconButton(
                key: const Key('open_war_ops_temporal_btn'),
                tooltip: 'غرفة العمليات والتخصيص الزمني',
                icon: const Icon(
                  Icons.analytics_outlined,
                  color: AppColors.lightPrimary,
                ),
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => WarOpsAndTemporalSheet(
                      war: _selectedWar!,
                      participants: _participants,
                      entries: _entries,
                      canManageWar: _canManageOpponents,
                    ),
                  );
                },
              ),
            IconButton(
              key: const Key('open_war_schedule_btn'),
              tooltip: 'جدول مواعيد حروب المملكة',
              icon: const Icon(
                Icons.calendar_month_outlined,
                color: AppColors.lightPrimary,
              ),
              onPressed: _showWarScheduleDialog,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadAllData,
            ),
          ],
          bottom: null,
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  _buildWarSelectorHeader(),
                  if (_selectedWar != null &&
                      _selectedWar!.id.startsWith('war_demo_'))
                    _buildDemoWarBanner(),
                  if (_selectedWar != null &&
                      !(_currentRole == AppRole.player &&
                          !_showAdvancedCoordinatorViewForPlayer &&
                          _wars.isNotEmpty))
                    _buildStageGuidanceBanner(_selectedWar!),
                  Expanded(
                    child:
                        (_currentRole == AppRole.player &&
                            !_showAdvancedCoordinatorViewForPlayer &&
                            _wars.isNotEmpty)
                        ? PlayerWarView(
                            wars: _wars,
                            selectedWar: _selectedWar,
                            intervals: _intervals,
                            participants: _participants,
                            entries: _entries,
                            onSelectWar: (war) {
                              setState(() => _selectedWar = war);
                              _loadWarDetails(war.id);
                            },
                            onSaveEntry: (entry) async {
                              await _repository.submitPlayerUpdate(entry);
                              if (_selectedWar != null) {
                                await _loadWarDetails(_selectedWar!.id);
                              }
                            },
                            onRefresh: () async {
                              await _loadAllData();
                            },
                            onBackToWarsList: () {
                              setState(() => _selectedWar = null);
                            },
                            isDarkMode: widget.isDarkMode,
                          )
                        : Column(
                            children: [
                              if (_tabController.index != 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      TextButton.icon(
                                        key: const Key('war_back_to_hub_btn'),
                                        onPressed: () => setState(
                                          () => _tabController.animateTo(0),
                                        ),
                                        icon: const Icon(
                                          Icons.arrow_back,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'العودة للأيقونات الثلاث',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (_tabController.index == 5)
                                        const Text(
                                          'تفصيل وإحصائيات',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              Expanded(
                                child: TabBarView(
                                  physics: const NeverScrollableScrollPhysics(),
                                  controller: _tabController,
                                  children: [
                                    _buildOverviewTab(),
                                    _buildParticipantsTab(),
                                    _buildEntriesGridTab(),
                                    _buildObjectivesTab(),
                                    _buildOpponentsTab(),
                                    _buildAnalyticsTab(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
        floatingActionButton: _buildFloatingActionButton(),
      ),
    );
  }

  Widget? _buildFloatingActionButton() {
    if (_tabController.index == 1 &&
        _canManageParticipants &&
        _selectedWar != null) {
      return FloatingActionButton(
        key: const Key('add_participant_fab'),
        onPressed: _showAddParticipantDialog,
        tooltip: 'إضافة مشارك',
        child: const Icon(Icons.person_add),
      );
    } else if (_tabController.index == 3 &&
        _canManageOpponents &&
        _selectedWar != null) {
      return FloatingActionButton.extended(
        key: const Key('add_objective_fab'),
        onPressed: _showAddObjectiveDialog,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('إضافة مبنى / هدف'),
      );
    }
    return null;
  }
}
