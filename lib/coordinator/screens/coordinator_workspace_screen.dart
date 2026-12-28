import '../../core/config/demo_mode_config.dart';
import '../../core/services/demo_data_seed_service.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';

import '../../auth/services/kingdom_approval_service.dart';
import '../../auth/widgets/account_switcher_dialog.dart';
import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../kingdom/screens/kingdom_owner_dashboard_screen.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../kingdom/widgets/kingdom_selector_widget.dart';
import '../../main_navigation_shell.dart';
import '../../notifications/screens/notification_center_screen.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/models/war_models.dart';
import '../../war/screens/war_management_screen.dart';
import '../../war/services/offline_first_war_repository.dart';
import '../services/data_request_repository.dart';
import '../widgets/coordinator_analytics_compare_panel.dart';
import '../widgets/coordinator_data_requests_panel.dart';
import '../widgets/coordinator_feature_overview_panel.dart';
import '../widgets/coordinator_players_groups_panel.dart';
import '../widgets/kingdom_protection_ranking_panel.dart';
import 'dynamic_table_designer_screen.dart';
import 'kingdom_stats_tables_screen.dart';

/// مساحة عمل المنسق الموحدة (Coordinator Workspace)
/// تجمع في مكان واحد:
/// 1. لوحة القيادة وقائمة الانتباه (المراجعات المعلقة، طلبات البيانات، طلبات الانضمام).
/// 2. إدارة الحروب ودورة حياتها.
/// 3. متابعة جيوش المملكة وطلبات البيانات الميدانية.
/// 4. إدارة الطاقم والدعوات والأدوات التكتيكية.
class CoordinatorWorkspaceScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final int initialIndex;

  const CoordinatorWorkspaceScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.initialIndex = 0,
  });

  @override
  State<CoordinatorWorkspaceScreen> createState() =>
      _CoordinatorWorkspaceScreenState();
}

class _CoordinatorWorkspaceScreenState
    extends State<CoordinatorWorkspaceScreen> {
  late int _currentIndex;
  bool _isLoadingSummary = true;

  int _activeWarsCount = 0;
  int _pendingReviewCount = 0;
  int _needsCorrectionCount = 0;
  int _openRequestsCount = 0;
  int _pendingJoinCount = 0;
  List<({String userId, String name})> _kingdomPlayers = const [];
  final Set<String> _delegatedAssistantPerms = {};
  bool _loadingAssistantPerms = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 3);
    _loadAttentionSummary();
    _loadAssistantDelegation();
  }

  Future<void> _loadAssistantDelegation() async {
    setState(() => _loadingAssistantPerms = true);
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      'assistant_delegated_perms_v1',
      kingdomNumber: kd,
    );
    final raw = prefs.getString(key);
    _delegatedAssistantPerms.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        for (final item in (jsonDecode(raw) as List<dynamic>)) {
          _delegatedAssistantPerms.add(item.toString());
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _loadingAssistantPerms = false);
  }

  Future<void> _toggleAssistantDelegation(
    AssistantPermission perm,
    bool enabled,
  ) async {
    final activeRole =
        ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    if (activeRole != AppRole.coordinator &&
        activeRole != AppRole.kingdomOwner) {
      return;
    }
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;
    setState(() {
      if (enabled) {
        _delegatedAssistantPerms.add(perm.apiKey);
      } else {
        _delegatedAssistantPerms.remove(perm.apiKey);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      'assistant_delegated_perms_v1',
      kingdomNumber: kd,
    );
    await prefs.setString(
      key,
      jsonEncode(_delegatedAssistantPerms.toList()),
    );
  }

  Future<void> _loadAttentionSummary() async {
    setState(() => _isLoadingSummary = true);
    try {
      final kingdomNumber =
          ActiveKingdomService.instance.activeKingdomNumber ?? 1205;
      final kingdomId = ActiveKingdomService.instance.activeKingdomId;
      final warRepo = OfflineFirstWarRepository();
      final wars = await warRepo.getWars();
      await UnifiedFeatureService.instance.hydrateFromCloud(
        kingdomNumber: kingdomNumber,
        kingdomId: kingdomId,
      );

      final loadedPlayers = <({String userId, String name})>[];
      if (DemoModeConfig.isEnabled && kingdomNumber==DemoModeConfig.demoKingdomNumber) {
        loadedPlayers.addAll(await DemoDataSeedService.roster()); await DemoDataSeedService.restoreSharing(loadedPlayers);
        await DynamicWarTablesService.instance.hydrate(warId:'',kingdomNumber:kingdomNumber);
      } else if (SupabaseConfig.isConfigured &&
          SupabaseService.client != null &&
          kingdomId != null &&
          kingdomId.isNotEmpty) {
        try {
          final rows = await SupabaseService.client!
              .from('kingdom_memberships')
              .select('user_id, profiles(display_name, castle_name)')
              .eq('kingdom_id', kingdomId)
              .eq('status', 'active')
              .limit(200);
          for (final r in List<Map<String, dynamic>>.from(rows)) {
            final uid = r['user_id']?.toString() ?? '';
            if (uid.isEmpty) continue;
            final prof = r['profiles'] as Map<String, dynamic>?;
            final name = prof?['castle_name']?.toString().trim().isNotEmpty == true
                ? prof!['castle_name'].toString().trim()
                : (prof?['display_name']?.toString().trim().isNotEmpty == true
                    ? prof!['display_name'].toString().trim()
                    : uid);
            loadedPlayers.add((userId: uid, name: name));
          }
        } catch (_) {}
      }

      int activeWars = 0;
      int pendingReviews = 0;
      int needsCorrection = 0;

      for (final war in wars) {
        if (war.status == WarStatus.active ||
            war.status == WarStatus.upcoming) {
          activeWars++;
        }
        if (war.status == WarStatus.archived) continue;
        final entries = await warRepo.getEntries(war.id);
        for (final entry in entries) {
          if (entry.reviewStatus == EntryReviewStatus.pendingReview &&
              !entry.isApproved) {
            pendingReviews++;
          } else if (entry.reviewStatus == EntryReviewStatus.needsCorrection) {
            needsCorrection++;
          }
        }
      }

      int openRequests = 0;
      try {
        final reqs = await LocalDataRequestRepository().getKingdomRequests(
          kingdomNumber: kingdomNumber,
        );
        openRequests = reqs.where((r) => r.status.name == 'active').length;
      } catch (_) {}

      int pendingJoins = 0;
      try {
        await KingdomApprovalService.instance.init();
        final joins = await KingdomApprovalService.instance
            .fetchPendingJoinRequestsForKingdom(kingdomNumber);
        pendingJoins = joins.length;
      } catch (_) {}

      if (mounted) {
        setState(() {
          _activeWarsCount = activeWars;
          _pendingReviewCount = pendingReviews;
          _needsCorrectionCount = needsCorrection;
          _openRequestsCount = openRequests;
          _pendingJoinCount = pendingJoins;
          _kingdomPlayers = loadedPlayers;
          _isLoadingSummary = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingSummary = false);
    }
  }

  void _selectTab(int index) {
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
      if (index == 0) {
        _loadAttentionSummary();
      }
    }
  }

  Future<void> _handlePopScope(bool didPop, dynamic result) async {
    if (didPop) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    if (_currentIndex != 0) {
      _selectTab(0);
      return;
    }
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الخروج من المنصة'),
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopScope,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 768;
          if (isWide) {
            return Scaffold(
              key: const Key('coordinator_workspace_scaffold'),
              body: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _currentIndex,
                    onDestinationSelected: _selectTab,
                    labelType: NavigationRailLabelType.all,
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard),
                        label: Text('الرئيسية'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.groups_outlined),
                        selectedIcon: Icon(Icons.groups),
                        label: Text('اللاعبون'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.shield_outlined),
                        selectedIcon: Icon(Icons.shield),
                        label: Text('الحروب'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.admin_panel_settings_outlined),
                        selectedIcon: Icon(Icons.admin_panel_settings),
                        label: Text('المساعدون'),
                      ),
                    ],
                  ),
                  const VerticalDivider(thickness: 1, width: 1),
                  Expanded(child: _buildBodyStack()),
                ],
              ),
            );
          }

          return Scaffold(
            key: const Key('coordinator_workspace_scaffold'),
            body: _buildBodyStack(),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: _selectTab,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'الرئيسية',
                ),
                NavigationDestination(
                  icon: Icon(Icons.groups_outlined),
                  selectedIcon: Icon(Icons.groups),
                  label: 'اللاعبون',
                ),
                NavigationDestination(
                  icon: Icon(Icons.shield_outlined),
                  selectedIcon: Icon(Icons.shield),
                  label: 'الحروب',
                ),
                NavigationDestination(
                  icon: Icon(Icons.admin_panel_settings_outlined),
                  selectedIcon: Icon(Icons.admin_panel_settings),
                  label: 'المساعدون',
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBodyStack() {
    final session = SupabaseAuthService.instance.currentSession;
    final kingdomNumber =
        ActiveKingdomService.instance.activeKingdomNumber ?? 1205;

    return IndexedStack(
      index: _currentIndex,
      children: [
        _buildWorkspaceHome(context),
        DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: PlatformTopHeader(
              title: 'اللاعبون والطلبات',
              onToggleTheme: widget.onToggleTheme,
              isDarkMode: widget.isDarkMode,
              onGlobalHome: () => _selectTab(0),
              showKingdomSelector: true,
              bottom: const TabBar(
                isScrollable: true,
                indicatorColor: AppColors.primaryBronze,
                labelColor: AppColors.primaryBronze,
                tabs: [
                  Tab(icon: Icon(Icons.table_chart_outlined), text: 'بيانات لاعبي المملكة'),
                  Tab(icon: Icon(Icons.assignment_outlined), text: 'طلبات البيانات'),
                ],
              ),
            ),
            body: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      CoordinatorPlayersGroupsPanel(
                        coordinatorUserId: session.userId.isNotEmpty
                            ? session.userId
                            : 'coordinator',
                        coordinatorRole: ActiveKingdomService.instance.activeRole ??
                            session.primaryRole,
                        kingdomNumber: kingdomNumber,
                        players: _kingdomPlayers,
                      ),
                      const SizedBox(height: 14),
                      CoordinatorAnalyticsComparePanel(
                        kingdomNumber: kingdomNumber,
                        players: _kingdomPlayers,
                      ),
                      const SizedBox(height: 14),
                      KingdomProtectionRankingPanel(
                        viewerUserId: session.userId.isNotEmpty
                            ? session.userId
                            : 'coordinator',
                        viewerRole: ActiveKingdomService.instance.activeRole ??
                            session.primaryRole,
                        kingdomNumber: kingdomNumber,
                        kingdomId: ActiveKingdomService.instance.activeKingdomId,
                      ),
                      const SizedBox(height: 14),
                      CoordinatorFeatureOverviewPanel(
                        coordinatorUserId: session.userId.isNotEmpty
                            ? session.userId
                            : 'coordinator',
                        coordinatorRole: ActiveKingdomService.instance.activeRole ??
                            session.primaryRole,
                        kingdomNumber: kingdomNumber,
                        players: _kingdomPlayers,
                      ),
                    ],
                  ),
                ),
                SingleChildScrollView(
                  child: CoordinatorDataRequestsPanel(
                    kingdomNumber: kingdomNumber,
                    coordinatorId: session.userId.isNotEmpty
                        ? session.userId
                        : 'coordinator',
                    coordinatorName: session.email.isNotEmpty
                        ? session.email.split('@').first
                        : 'المنسق',
                  ),
                ),
              ],
            ),
          ),
        ),
        WarManagementScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          onGlobalHome: () => _selectTab(0),
        ),
        _buildAssistantsPermissionsTab(context, kingdomNumber),
      ],
    );
  }

  Widget _buildAssistantsPermissionsTab(BuildContext context, int kingdomNumber) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark ? const Color(0xFF909BB0) : const Color(0xFF64748B);
    final activeRole =
        ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    final canDelegate =
        activeRole == AppRole.coordinator || activeRole == AppRole.kingdomOwner;

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'المساعدون والصلاحيات',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        onGlobalHome: () => _selectTab(0),
        showKingdomSelector: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نطاق تفويض مساعد المنسق (مملكة #$kingdomNumber)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  canDelegate
                      ? 'يمكنك تفعيل أو سحب الصلاحيات المفوضة للمساعدين هنا. المساعد لا يملك إدارة الحرب كاملة تلقائياً.'
                      : 'عرض للقراءة فقط: تفويض الصلاحيات حصري للمنسق أو قائد المملكة.',
                  style: TextStyle(fontSize: 12, color: textMuted),
                ),
                const Divider(height: 20),
                if (_loadingAssistantPerms)
                  const Center(child: CircularProgressIndicator(strokeWidth: 2))
                else
                  ...AssistantPermission.values.map(
                    (perm) => Material(type:MaterialType.transparency,child:SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      key: Key('assistant_perm_switch_${perm.apiKey}'),
                      secondary: Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        perm.titleArabic,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'المفتاح: ${perm.apiKey}',
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                      value: _delegatedAssistantPerms.contains(perm.apiKey),
                      onChanged: canDelegate
                          ? (val) => _toggleAssistantDelegation(perm, val)
                          : null,
                    )),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkspaceHome(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'مساحة عمل المنسق • القيادة',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        onGlobalHome: () => _selectTab(0),
        showKingdomSelector: true,
        extraActions: [
          IconButton(
            key: const Key('workspace_switcher_btn'),
            tooltip: 'تبديل إلى مساحة اللاعب',
            icon: const Icon(Icons.swap_horiz_rounded, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MainNavigationShell(
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'مركز الإشعارات',
            icon: const Icon(Icons.notifications_none_outlined, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NotificationCenterScreen(
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'تبديل الحساب',
            icon: const Icon(Icons.switch_account_outlined, size: 20),
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => AccountSwitcherDialog(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              );
            },
          ),
        ],
        logoutButtonKey: const Key('coordinator_workspace_logout_btn'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAttentionSummary,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 768;
            final session = SupabaseAuthService.instance.currentSession;
            final kingdomNumber =
                ActiveKingdomService.instance.activeKingdomNumber ?? 1205;
            final activeUserId = session.userId.isNotEmpty
                ? session.userId
                : 'coordinator';
            final activeUserName = session.email.isNotEmpty
                ? session.email.split('@').first
                : 'المنسق';

            void openKingdomTables() {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DynamicTableDesignerScreen(
                    warId: 'kingdom_tables_$kingdomNumber',
                    kingdomNumber: kingdomNumber,
                    currentUserId: activeUserId,
                    currentUserName: activeUserName,
                    isCoordinator: true,
                    initialTableType: DynamicTableType.kingdom,
                    kingdomPlayers: _kingdomPlayers,
                    kingdomId: ActiveKingdomService.instance.activeKingdomId,
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            }

            final attentionCards = <Widget>[
              if (_isLoadingSummary)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                )
              else ...[
                _buildPriorityItem(
                  key: const Key('coord_attention_reviews'),
                  icon: Icons.rate_review_outlined,
                  color: _pendingReviewCount > 0
                      ? AppColors.statusDanger
                      : AppColors.statusSuccess,
                  title: _pendingReviewCount > 0
                      ? 'إدخالات حرب بانتظار المراجعة ($_pendingReviewCount)'
                      : 'لا توجد إدخالات معلقة للمراجعة',
                  subtitle: _needsCorrectionCount > 0
                      ? 'يوجد $_needsCorrectionCount إدخال بانتظار تصحيح اللاعب'
                      : 'حالة مراجعات الحروب محدثة',
                  actionLabel: 'فتح الحروب',
                  onTap: () => _selectTab(2),
                  cardBg: cardBg,
                  borderColor: borderColor,
                  textMuted: textMuted,
                ),
                _buildPriorityItem(
                  key: const Key('coord_attention_requests'),
                  icon: Icons.assignment_outlined,
                  color: _openRequestsCount > 0
                      ? AppColors.primaryBronze
                      : Colors.teal,
                  title: 'طلبات البيانات النشطة ($_openRequestsCount)',
                  subtitle:
                      'متابعة استجابات اللاعبين لتشكيلات الجيش والموارد والتسريعات',
                  actionLabel: 'عرض الطلبات',
                  onTap: () => _selectTab(1),
                  cardBg: cardBg,
                  borderColor: borderColor,
                  textMuted: textMuted,
                ),
                _buildPriorityItem(
                  key: const Key('coord_attention_joins'),
                  icon: Icons.how_to_reg_outlined,
                  color: _pendingJoinCount > 0
                      ? AppColors.statusWarning
                      : AppColors.secondaryNavy,
                  title: 'طلبات الانضمام والاعتماد ($_pendingJoinCount)',
                  subtitle: 'مراجعة الحسابات المعلقة أو طلبات الانضمام للمملكة',
                  actionLabel: 'إدارة الاعتماد',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => KingdomOwnerDashboardScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                          overrideKingdomNumber: kingdomNumber,
                        ),
                      ),
                    );
                  },
                  cardBg: cardBg,
                  borderColor: borderColor,
                  textMuted: textMuted,
                ),
              ],
            ];

            final actionTiles = <Widget>[
              _buildActionTile(
                icon: Icons.shield_outlined,
                title: 'الحروب الحالية والسابقة ($_activeWarsCount نشطة)',
                subtitle: 'إنشاء حرب، الفترات، والمراجعة والتقارير',
                onTap: () => _selectTab(2),
                cardBg: cardBg,
                borderColor: borderColor,
                textMuted: textMuted,
              ),
              _buildActionTile(
                icon: Icons.groups_outlined,
                title: 'اللاعبون وبياناتهم المصرح بها',
                subtitle: 'البحث، الفلاتر، التغيرات والسجلات والمقارنات',
                onTap: () => _selectTab(1),
                cardBg: cardBg,
                borderColor: borderColor,
                textMuted: textMuted,
              ),
              _buildActionTile(
                icon: Icons.view_column_outlined,
                title: 'جداول المملكة المخصصة',
                subtitle: 'تصميم الأعمدة، الفلاتر، والإجماليات',
                onTap: openKingdomTables,
                cardBg: cardBg,
                borderColor: borderColor,
                textMuted: textMuted,
              ),
              _buildActionTile(
                icon: Icons.admin_panel_settings_outlined,
                title: 'المساعدون والصلاحيات',
                subtitle: 'إدارة نطاق تفويض المساعدين دون تجاوز الأدوار',
                onTap: () => _selectTab(3),
                cardBg: cardBg,
                borderColor: borderColor,
                textMuted: textMuted,
              ),
              _buildActionTile(
                icon: Icons.analytics_outlined,
                title: 'الإحصائيات والمقارنة',
                subtitle: 'التغيرات الزمنية ومقارنة اللاعبين والمجموعات',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => KingdomStatsTablesScreen(
                        onToggleTheme: widget.onToggleTheme,
                        isDarkMode: widget.isDarkMode,
                      ),
                    ),
                  );
                },
                cardBg: cardBg,
                borderColor: borderColor,
                textMuted: textMuted,
              ),
              _buildActionTile(
                icon: Icons.security_outlined,
                title: 'الترتيب والحماية ومضاد التجسس',
                subtitle: 'الترتيب المصرح به ومراقبة الدرع بتوقيت UTC',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => KingdomStatsTablesScreen(
                        onToggleTheme: widget.onToggleTheme,
                        isDarkMode: widget.isDarkMode,
                      ),
                    ),
                  );
                },
                cardBg: cardBg,
                borderColor: borderColor,
                textMuted: textMuted,
              ),
            ];

            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop ? 1140 : 760,
                ),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const KingdomSelectorWidget(),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          key: const Key('coord_summary_players_chip'),
                          label: Text(
                            'اللاعبون: ${_kingdomPlayers.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              fontFeatures: [FontFeature.tabularFigures()],
                              color: AppColors.lightNumericText,
                            ),
                          ),
                        ),
                        Chip(
                          key: const Key('coord_summary_groups_chip'),
                          label: Text(
                            'المجموعات: ${DynamicWarTablesService.instance.groups.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              fontFeatures: [FontFeature.tabularFigures()],
                              color: AppColors.lightNumericText,
                            ),
                          ),
                        ),
                        Chip(
                          key: const Key('coord_summary_requests_chip'),
                          label: Text(
                            'الطلبات النشطة: $_openRequestsCount',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              fontFeatures: [FontFeature.tabularFigures()],
                              color: AppColors.lightNumericText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isDesktop
                          ? 'لوحة قيادة المملكة (عرض سطح المكتب)'
                          : 'قائمة الانتباه والأولويات (عرض الهاتف)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: attentionCards,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 6,
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: actionTiles[0]),
                                    const SizedBox(width: 10),
                                    Expanded(child: actionTiles[1]),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: actionTiles[2]),
                                    const SizedBox(width: 10),
                                    Expanded(child: actionTiles[3]),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: actionTiles[4]),
                                    const SizedBox(width: 10),
                                    Expanded(child: actionTiles[5]),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      ...attentionCards,
                      const SizedBox(height: 12),
                      Text(
                        'مناطق العمل المباشرة',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...actionTiles.map(
                        (t) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: t,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      key: const Key('coordinator_open_kingdom_stats_btn'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => KingdomStatsTablesScreen(
                              onToggleTheme: widget.onToggleTheme,
                              isDarkMode: widget.isDarkMode,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                      label: const Text('جدول المملكة الموحد والإحصائيات والمجموعات'),
                    ),
                    const SizedBox(height: 12),
                    KingdomProtectionRankingPanel(
                      viewerUserId: activeUserId,
                      viewerRole: ActiveKingdomService.instance.activeRole ??
                          session.primaryRole,
                      kingdomNumber: kingdomNumber,
                      kingdomId: ActiveKingdomService.instance.activeKingdomId,
                    ),
                    const SizedBox(height: 16),
                    CoordinatorFeatureOverviewPanel(
                      coordinatorUserId: activeUserId,
                      coordinatorRole:
                          ActiveKingdomService.instance.activeRole ??
                              session.primaryRole,
                      kingdomNumber: kingdomNumber,
                      players: _kingdomPlayers,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPriorityItem({
    required Key key,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onTap,
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 0,
            child: OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: const Size(0, 32),
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(fontSize: 11),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primaryBronze, size: 24),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: textMuted),
            ),
          ],
        ),
      ),
    );
  }

}
