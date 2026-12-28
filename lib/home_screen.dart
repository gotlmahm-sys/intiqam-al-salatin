import 'core/services/storage_scope_resolver.dart';
import 'evolution/screens/hero_knowledge_library_screen.dart';
import 'evolution/screens/published_tables_explorer_screen.dart';
import 'evolution/screens/unified_reference_catalog_screen.dart';
import 'evolution/services/owner_dynamic_tables_service.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calculators/screens/evolution_calculator_screen.dart';
import 'calculators/screens/healing_calculator_screen.dart';
import 'calculators/screens/march_speedup_screen.dart';
import 'calculators/screens/saved_rates_manager_screen.dart';
import 'calculators/training_calculator_screen.dart';
import 'coordinator/screens/coordinator_workspace_screen.dart';
import 'coordinator/screens/kingdom_stats_tables_screen.dart';
import 'core/services/internal_smart_search_service.dart';
import 'core/services/supabase_auth_service.dart';
import 'core/widgets/app_state_view.dart';
import 'core/widgets/keyboard_accessory_bar.dart';
import 'features/screens/permission_center_screen.dart';
import 'features/screens/unified_leaderboard_screen.dart';
import 'kingdom/screens/kingdom_owner_dashboard_screen.dart';
import 'kingdom/services/active_kingdom_service.dart';
import 'notifications/screens/notification_center_screen.dart';
import 'notifications/services/notification_service.dart';
import 'owner/screens/owner_dashboard_screen.dart';
import 'profile/models/player_profile.dart';
import 'profile/screens/backup_restore_screen.dart';
import 'profile/screens/personal_progress_screen.dart';
import 'profile/services/player_profile_repository.dart';
import 'rbac/models/rbac_models.dart';
import 'theme.dart';
import 'war/screens/assistant_war_matrix_screen.dart';

/// الشاشة الرئيسية المبسطة للاعب في «انتقام السلاطين – انتقام جديد»
/// تحتوي فقط على:
/// 1. البحث الذكي الداخلي
/// 2. بطاقة اللاعب المختصرة (الاسم الفعلي، UID، المملكة، القلعة/الهيبة)
class HomeScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final ValueChanged<int>? onNavigateTab;

  const HomeScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.onNavigateTab,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PlayerProfile? _activeProfile;
  int _unreadNotifications = 0;
  bool _isLoading = true;

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  List<SmartSearchItem> _dynamicItems = const [];
  List<SmartSearchItem> _searchResults = const [];
  bool _hasSearched = false;

  @override
  void initState() {
    super.initState();
    LocalPlayerProfileRepository.profileVersion.addListener(_onProfileChanged);
    _loadPlayerHomeData();
  }

  void _onProfileChanged() {
    _loadPlayerHomeData();
  }

  @override
  void dispose() {
    LocalPlayerProfileRepository.profileVersion.removeListener(_onProfileChanged);
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPlayerHomeData() async {
    try {
      final session = SupabaseAuthService.instance.currentSession;
      final userId = session.userId;
      final kingdomNumber = ActiveKingdomService.instance.activeKingdomNumber;

      final profile = await LocalPlayerProfileRepository().getProfile();

      int unread = 0;
      try {
        unread = await NotificationService().getUnreadCount(
          overrideUserId: userId,
          kingdomNumber: kingdomNumber ?? profile.kingdomNumber,
        );
      } catch (_) {}

      final dynamicItems = await InternalSmartSearchService.instance
          .loadDynamicEvolutionItems();

      if (mounted) {
        setState(() {
          _activeProfile = profile;
          _unreadNotifications = unread;
          _dynamicItems = dynamicItems;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  final _search = InternalSmartSearchService.instance;
  String get _scope {
    final session = SupabaseAuthService.instance.currentSession;
    return StorageScopeResolver().buildKingdomKey(
      'search_${session.primaryRole.name}',
      kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
      overrideUserId: session.userId,
    );
  }

  // مغلقتان افتراضياً: 'recent' | 'frequent' | null
  String? _activeHistoryTab;
  List<Map<String, dynamic>> _history = [];
  String? _loadedScope;

  Future<void> _toggleHistoryTab(String tab) async {
    if (_activeHistoryTab == tab && _loadedScope == _scope) {
      setState(() => _activeHistoryTab = null);
      return;
    }
    final scope = _scope;
    final rows = await _search.getHistoryForAccount(scope, limit: 50);
    final items = await _search.loadDynamicEvolutionItems();
    if (!mounted || scope != _scope) return;
    setState(() {
      _history = rows;
      _loadedScope = scope;
      _activeHistoryTab = tab;
      _dynamicItems = items;
    });
  }

  Future<void> _reloadActiveHistory() async {
    final scope = _scope;
    final rows = await _search.getHistoryForAccount(scope, limit: 50);
    if (!mounted || scope != _scope) return;
    setState(() {
      _history = rows;
      _loadedScope = scope;
    });
  }

  Widget _historyPanel(
    AppRole role, {
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    final isRecent = _activeHistoryTab == 'recent';
    final List<Map<String, dynamic>> list = isRecent
        ? _history
        : ([..._history]
            ..sort((a, b) => ((b['count'] as int?) ?? 1)
                .compareTo((a['count'] as int?) ?? 1)));

    return Container(
      key: Key('home_history_panel_${_activeHistoryTab ?? 'none'}'),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isRecent ? 'آخر عمليات البحث' : 'الأكثر بحثًا',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (list.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      await _search.clearHistoryForAccount(_scope);
                      await _reloadActiveHistory();
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('مسح الكل', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'لا توجد عمليات بحث محفوظة لهذا اللاعب بعد.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
            )
          else
            ConstrainedBox(
              // عرض آخر 5 عمليات مبدئياً مع إمكانية التمرير لعرض المزيد
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: list.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: borderColor),
                itemBuilder: (context, idx) {
                  final e = list[idx];
                  final query = (e['query'] as String?) ?? '';
                  final openedId = e['openedItemId'] as String?;
                  final item = openedId != null
                      ? _search.resolvePublished(openedId, role, _dynamicItems)
                      : null;
                  final count = (e['count'] as int?) ?? 1;
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    leading: Icon(
                      item?.icon ?? (isRecent ? Icons.history : Icons.trending_up),
                      size: 18,
                      color: AppColors.lightPrimary,
                    ),
                    title: Text(
                      item?.title ?? query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: !isRecent
                        ? Text(
                            'التكرار: $count',
                            style: TextStyle(fontSize: 11, color: textMuted),
                          )
                        : null,
                    trailing: IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      tooltip: 'حذف',
                      onPressed: () async {
                        if (_loadedScope != _scope) return;
                        final origIdx = _history.indexOf(e);
                        if (origIdx >= 0) {
                          await _search.deleteHistoryEntry(_scope, origIdx);
                          await _reloadActiveHistory();
                        }
                      },
                    ),
                    onTap: () {
                      if (item != null) {
                        _openSearchResult(item);
                        return;
                      }
                      _searchCtrl.text = query;
                      _onSearchChanged(query, role);
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  void _onSearchChanged(String value, AppRole role) {
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _searchResults = const [];
        _hasSearched = false;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 220), () async {
      final scope = _scope;
      final items = await _search.loadDynamicEvolutionItems();
      if (!mounted || _searchCtrl.text != value || scope != _scope) return;
      _dynamicItems = items;
      if (!mounted) return;
      final results = InternalSmartSearchService.instance.search(
        value,
        role: role,
        dynamicItems: _dynamicItems,
      );
      setState(() {
        _searchResults = results;
        _hasSearched = true;
      });
    });
  }

  Future<void> _openSearchResult(SmartSearchItem item) async {
    final scope = _scope;
    final current = await _search.loadDynamicEvolutionItems();
    if (!mounted ||
        scope != _scope ||
        _search.resolvePublished(
              item.id,
              SupabaseAuthService.instance.currentSession.primaryRole,
              current,
            ) ==
            null) {
      return;
    }
    await _search.recordSearchInteraction(
      accountId: scope,
      query: _searchCtrl.text.trim().isEmpty ? item.title : _searchCtrl.text,
      openedItemId: item.id,
    );
    if (!mounted || scope != _scope) return;
    setState(() => _activeHistoryTab = null);
    FocusScope.of(context).unfocus();
    final session = SupabaseAuthService.instance.currentSession;
    final activeKd =
        ActiveKingdomService.instance.activeKingdomNumber ??
        _activeProfile?.kingdomNumber ??
        1001;

    switch (item.destinationType) {
      case SmartSearchDestinationType.navigationTab:
      case SmartSearchDestinationType.profileSection:
        if (item.tabIndex != null && widget.onNavigateTab != null) {
          widget.onNavigateTab!(item.tabIndex!);
        }
      case SmartSearchDestinationType.calculator:
        switch (item.targetKey) {
          case 'training_rates':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const SavedRatesManagerScreen(initialTabIndex: 0),
              ),
            );
          case 'healing_rates':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const SavedRatesManagerScreen(initialTabIndex: 1),
              ),
            );
          case 'training':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const TrainingCalculatorScreen(),
              ),
            );
          case 'healing':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const HealingCalculatorScreen(),
              ),
            );
          case 'march':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => MarchSpeedupScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'evolution':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EvolutionCalculatorScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          default:
            if (item.tabIndex != null) {
              widget.onNavigateTab?.call(item.tabIndex!);
            }
        }
      case SmartSearchDestinationType.evolutionTable:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EvolutionCalculatorScreen(
              onToggleTheme: widget.onToggleTheme,
              isDarkMode: widget.isDarkMode,
              initialTableId: item.targetKey,
            ),
          ),
        );
      case SmartSearchDestinationType.utilityScreen:
        switch (item.targetKey) {
          case 'owner_pub_tbl':
            final tblId = item.id.substring('owner_pub_'.length);
            final found = OwnerDynamicTablesService.instance.publishedTables
                .where((t) => t.id == tblId)
                .firstOrNull;
            if (found != null) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => OwnerDynamicTableDetailScreen(table: found),
                ),
              );
            }
            return;
          case 'hero_detail':
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    HeroKnowledgeLibraryScreen(heroId: item.id.substring(5)),
              ),
            );
            return;
          case 'ref_detail':
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    UnifiedReferenceCatalogScreen(itemId: item.id.substring(4)),
              ),
            );
            return;
          case 'permissions':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PermissionCenterScreen(
                  currentUserId: session.userId.isNotEmpty
                      ? session.userId
                      : 'current_player',
                  currentUserName: session.email.isNotEmpty
                      ? session.email.split('@').first
                      : 'اللاعب الحالي',
                  kingdomNumber: activeKd,
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'backup':
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
            );
          case 'notifications':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => NotificationCenterScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'personal_progress':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PersonalProgressScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'leaderboard':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => UnifiedLeaderboardScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'kingdom_stats':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => KingdomStatsTablesScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'ref_catalog':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => UnifiedReferenceCatalogScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'heroes':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => HeroKnowledgeLibraryScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
        }
      case SmartSearchDestinationType.rolePortal:
        switch (item.targetKey) {
          case 'coordinator':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CoordinatorWorkspaceScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'kingdom_owner':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => KingdomOwnerDashboardScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'assistant':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AssistantWarMatrixScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
          case 'owner':
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OwnerDashboardScreen(
                  onToggleTheme: widget.onToggleTheme,
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            );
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
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'الرئيسية',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const Key('home_theme_toggle_btn'),
            tooltip: widget.isDarkMode ? 'الوضع النهاري' : 'الوضع الليلي',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 21,
            ),
            onPressed: widget.onToggleTheme,
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                key: const Key('home_notifications_btn'),
                tooltip: 'مركز الإشعارات والتنبيهات',
                icon: const Icon(Icons.notifications_none_outlined, size: 22),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => NotificationCenterScreen(
                        onToggleTheme: widget.onToggleTheme,
                        isDarkMode: widget.isDarkMode,
                      ),
                    ),
                  );
                  _loadPlayerHomeData();
                },
              ),
              if (_unreadNotifications > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.statusDanger,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$_unreadNotifications',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadPlayerHomeData,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                children: [
                  // 1. البحث الذكي الداخلي
                  ValueListenableBuilder<UserSessionState>(
                    valueListenable:
                        SupabaseAuthService.instance.sessionNotifier,
                    builder: (context, session, _) {
                      return _buildSmartSearchBox(
                        role: session.primaryRole,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textMuted: textMuted,
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // 2. بطاقة اللاعب المختصرة
                  if (_isLoading)
                    const AppStateView(
                      state: AppViewState.loading,
                      title: 'جاري تحميل بيانات اللاعب...',
                    )
                  else if (_activeProfile == null)
                    AppStateView(
                      state: AppViewState.empty,
                      title: 'لم يتم العثور على بيانات اللاعب',
                      actionLabel: 'إعادة المحاولة',
                      onAction: _loadPlayerHomeData,
                    )
                  else
                    _buildCompactPlayerCard(
                      _activeProfile!,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textMuted: textMuted,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSmartSearchBox({
    required AppRole role,
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    final isRecentOpen = _activeHistoryTab == 'recent';
    final isFrequentOpen = _activeHistoryTab == 'frequent';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('home_smart_search_field'),
          controller: _searchCtrl,
          onSubmitted: (q) async {
            if (q.trim().isNotEmpty) {
              await _search.recordSearchInteraction(
                accountId: _scope,
                query: q,
              );
            }
          },
          textInputAction: TextInputAction.search,
          onChanged: (v) => _onSearchChanged(v, role),
          decoration: InputDecoration(
            hintText: 'ابحث عن حاسبة، جدول تطوير، مورد، أو قسم...',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    key: const Key('home_smart_search_clear_btn'),
                    tooltip: 'مسح البحث',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      _onSearchChanged('', role);
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('home_recent_searches_btn'),
                onPressed: () => _toggleHistoryTab('recent'),
                icon: Icon(
                  isRecentOpen ? Icons.expand_less : Icons.history,
                  size: 16,
                ),
                label: const Text(
                  'آخر عمليات البحث',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 40),
                  backgroundColor: isRecentOpen
                      ? AppColors.lightPrimary
                      : cardBg,
                  foregroundColor: isRecentOpen
                      ? Colors.white
                      : (Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary),
                  side: BorderSide(
                    color: isRecentOpen
                        ? AppColors.lightPrimary
                        : borderColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('home_frequent_searches_btn'),
                onPressed: () => _toggleHistoryTab('frequent'),
                icon: Icon(
                  isFrequentOpen ? Icons.expand_less : Icons.trending_up,
                  size: 16,
                ),
                label: const Text(
                  'الأكثر بحثًا',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 40),
                  backgroundColor: isFrequentOpen
                      ? AppColors.lightPrimary
                      : cardBg,
                  foregroundColor: isFrequentOpen
                      ? Colors.white
                      : (Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary),
                  side: BorderSide(
                    color: isFrequentOpen
                        ? AppColors.lightPrimary
                        : borderColor,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_activeHistoryTab != null &&
            _loadedScope == _scope &&
            _searchCtrl.text.isEmpty)
          _historyPanel(
            role,
            cardBg: cardBg,
            borderColor: borderColor,
            textMuted: textMuted,
          ),
        if (_hasSearched) ...[
          const SizedBox(height: 8),
          Material(
            key: const Key('home_smart_search_results'),
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: _searchResults.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'لا توجد نتائج مطابقة داخل المنصة',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: textMuted),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _searchResults.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: borderColor),
                    itemBuilder: (context, idx) {
                      final item = _searchResults[idx];
                      return ListTile(
                        key: Key('smart_search_result_${item.id}'),
                        dense: true,
                        leading: Icon(
                          item.icon,
                          size: 18,
                          color: AppColors.lightPrimary,
                        ),
                        title: Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          item.displayPath,
                          style: TextStyle(fontSize: 11, color: textMuted),
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 16),
                        onTap: () => _openSearchResult(item),
                      );
                    },
                  ),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactPlayerCard(
    PlayerProfile p, {
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    final session = SupabaseAuthService.instance.currentSession;
    final displayName = p.castleName.trim().isNotEmpty
        ? p.castleName.trim()
        : (p.playerName.trim().isNotEmpty
              ? p.playerName.trim()
              : (session.email.isNotEmpty
                    ? session.email.split('@').first
                    : 'اللاعب'));
    final uidText = p.playerUid.trim().isNotEmpty ? p.playerUid.trim() : '—';
    final hasPower = p.combatPower > 0 ||
        (p.isInitialized && p.customFields['power_entered'] == true);
    final powerText = hasPower
        ? DecimalInputParser.formatWithSeparators(p.combatPower, maxDecimals: 3)
        : '—';

    return Container(
      key: const Key('home_active_castle_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.person_outline,
                color: AppColors.lightPrimary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          'UID: ',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            uidText,
                            style: AppTheme.numericStyle(
                              context,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 3,
                child: _buildStatPair(
                  context,
                  label: 'رقم المملكة',
                  value: p.kingdomNumber > 0 ? '${p.kingdomNumber}' : '—',
                  textMuted: textMuted,
                  valueFontSize: 15,
                ),
              ),
              Container(
                width: 1,
                height: 36,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: borderColor,
              ),
              Expanded(
                flex: 6,
                child: GestureDetector(
                  key: const Key('home_combat_power_double_tap'),
                  onDoubleTap: () => _showPowerQuickMenu(p),
                  child: _buildStatPair(
                    context,
                    label: 'قوة القتال',
                    value: powerText,
                    textMuted: textMuted,
                    valueColor: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkNumericText
                        : AppColors.lightNumericText,
                    valueFontSize: 22,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<String> _powerHistoryStorageKey() async {
    return StorageScopeResolver().buildKingdomKey(
      'combat_power_history_v1',
      kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
    );
  }

  Future<List<Map<String, dynamic>>> _loadPowerHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _powerHistoryStorageKey());
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _appendPowerHistory(double value, String source) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await _loadPowerHistory();
    list.insert(0, {
      'value': value,
      'recorded_at_utc': DateTime.now().toUtc().toIso8601String(),
      'source': source,
    });
    if (list.length > 200) list.removeRange(200, list.length);
    await prefs.setString(await _powerHistoryStorageKey(), jsonEncode(list));
  }

  Future<void> _showPowerQuickMenu(PlayerProfile profile) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('home_power_update_action'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('تحديث قوة القتال'),
              onTap: () => Navigator.pop(ctx, 'update'),
            ),
            ListTile(
              key: const Key('home_power_history_action'),
              leading: const Icon(Icons.history),
              title: const Text('سجل قوة القتال'),
              onTap: () => Navigator.pop(ctx, 'history'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'update') {
      await _showUpdatePowerDialog(profile);
    } else if (choice == 'history') {
      await _showPowerHistoryDialog();
    }
  }

  Future<void> _showUpdatePowerDialog(PlayerProfile profile) async {
    final ctrl = TextEditingController();
    int factor = 1000000;
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text(
            'تحديث قوة القتال',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  key: const Key('home_power_input_field'),
                  controller: ctrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [SingleDecimalTextInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'القيمة',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: const Key('home_power_unit_dropdown'),
                initialValue: factor,
                decoration: const InputDecoration(
                  labelText: 'الوحدة',
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('واحد')),
                  DropdownMenuItem(value: 1000, child: Text('ألف')),
                  DropdownMenuItem(value: 1000000, child: Text('مليون')),
                  DropdownMenuItem(value: 1000000000, child: Text('مليار')),
                ],
                onChanged: (v) {
                  if (v != null) setDlg(() => factor = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('home_power_confirm_btn'),
              onPressed: () {
                final val = DecimalInputParser.parse(ctrl.text);
                if (val == null || val < 0) return;
                Navigator.pop(ctx, val * factor);
              },
              child: const Text('تأكيد'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final updated = profile.copyWith(
      combatPower: result,
      customFields: {
        ...profile.customFields,
        'power_entered': true,
      },
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    await LocalPlayerProfileRepository().saveProfile(updated);
    await _appendPowerHistory(result, 'home_quick_update');
    if (mounted) {
      setState(() => _activeProfile = updated);
    }
  }

  Future<void> _showPowerHistoryDialog() async {
    final history = await _loadPowerHistory();
    if (!mounted) return;
    String range = 'last2';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final now = DateTime.now().toUtc();
          final filtered = history.where((e) {
            final dt = DateTime.tryParse(e['recorded_at_utc']?.toString() ?? '');
            if (dt == null) return false;
            switch (range) {
              case '7d':
                return now.difference(dt).inDays <= 7;
              case '30d':
                return now.difference(dt).inDays <= 30;
              case 'month':
                return dt.year == now.year && dt.month == now.month;
              default:
                return true;
            }
          }).toList();
          final shown = range == 'last2'
              ? filtered.take(2).toList()
              : filtered;
          double? diff;
          if (shown.length >= 2) {
            final newest = (shown.first['value'] as num?)?.toDouble() ?? 0;
            final oldest = (shown.last['value'] as num?)?.toDouble() ?? 0;
            diff = newest - oldest;
          }
          String dateOnly(String iso) {
            final dt = DateTime.tryParse(iso)?.toLocal();
            if (dt == null) return '—';
            return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
          }

          return AlertDialog(
            title: const Text(
              'سجل قوة القتال',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: range,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'المقارنة'),
                    items: const [
                      DropdownMenuItem(value: 'last2', child: Text('آخر إدخالين')),
                      DropdownMenuItem(value: '7d', child: Text('آخر 7 أيام')),
                      DropdownMenuItem(value: '30d', child: Text('آخر 30 يومًا')),
                      DropdownMenuItem(
                        value: 'month',
                        child: Text('من بداية الشهر الحالي'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlg(() => range = v);
                    },
                  ),
                  if (diff != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'الفرق: ${diff >= 0 ? '+' : ''}${DecimalInputParser.formatWithSeparators(diff, maxDecimals: 2)}',
                      style: AppTheme.numericStyle(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    const Text(
                      'لا توجد سجلات محفوظة لهذه الفترة.',
                      style: TextStyle(fontSize: 12),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final row = shown[i];
                          final val = (row['value'] as num?)?.toDouble() ?? 0;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                DecimalInputParser.formatWithSeparators(
                                  val,
                                  maxDecimals: 2,
                                ),
                                style: AppTheme.numericStyle(
                                  context,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            trailing: Text(
                              dateOnly(row['recorded_at_utc']?.toString() ?? ''),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatPair(
    BuildContext context, {
    required String label,
    required String value,
    required Color textMuted,
    Color? valueColor,
    double valueFontSize = 14,
  }) {
    final baseStyle = AppTheme.numericStyle(
      context,
      fontSize: valueFontSize,
      fontWeight: valueColor != null ? FontWeight.w800 : FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: textMuted)),
        const SizedBox(height: 2),
        Directionality(
          textDirection: TextDirection.ltr,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: valueColor != null
                  ? baseStyle.copyWith(color: valueColor)
                  : baseStyle,
            ),
          ),
        ),
      ],
    );
  }
}
