import 'package:flutter/material.dart';

import '../../coordinator/services/data_request_repository.dart';
import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_repository.dart';
import '../../core/widgets/app_state_view.dart';
import '../../features/screens/active_marches_feature_screen.dart';
import '../../features/screens/gold_count_feature_screen.dart';
import '../../features/services/unified_feature_service.dart';
import '../../features/widgets/workflow_action_menu.dart';
import '../../features/screens/unified_leaderboard_screen.dart';
import 'personal_progress_screen.dart';
import '../models/player_inventory_catalog.dart';
import '../widgets/player_army_section.dart';
import '../widgets/player_castle_section.dart';
import '../widgets/player_inventory_catalog_card.dart';
import '../widgets/player_resources_section.dart';
import '../widgets/player_speedups_section.dart';

/// شاشة «بيانات اللاعب» المعاد تنظيمها بالكامل:
/// - شريط علوي ثابت يضم 4 أقسام فقط بأيقونات متجاورة: القلعة، الموارد، التسريعات، الجيش.
/// - بدون أزرار رأس إضافية أو تسجيل خروج أو إعدادات متكررة أو اختصارات جانبية.
class PlayerProfileScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final PlayerProfileRepository? repository;
  final CloudDataSyncService? syncService;
  final DataRequestRepository? requestRepository;
  final VoidCallback? onGlobalHome;
  final VoidCallback? onSectionHome;

  const PlayerProfileScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.syncService,
    this.requestRepository,
    this.onGlobalHome,
    this.onSectionHome,
  });

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  late final PlayerProfileRepository _repository;
  late final CloudDataSyncService _syncService;

  int _activeSection = 0; // 0 = القلعة، 1 = الموارد، 2 = التسريعات، 3 = الجيش
  bool _isLoading = true;
  bool _isSaving = false;

  PlayerProfile? _profile;
  DetailedSpeedupStock _speedupStock = const DetailedSpeedupStock();
  VoidCallback? _kingdomListener;

  bool get _isAuthorized {
    final activeRole = ActiveKingdomService.instance.activeRole;
    final role = activeRole ?? SupabaseAuthService.instance.currentSession.primaryRole;
    return role != AppRole.owner;
  }

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? LocalPlayerProfileRepository();
    _syncService = widget.syncService ?? CloudDataSyncService();
    _kingdomListener = () {
      if (mounted) _loadAll();
    };
    ActiveKingdomService.instance.addListener(_kingdomListener!);
    _loadAll();
  }

  @override
  void dispose() {
    if (_kingdomListener != null) {
      ActiveKingdomService.instance.removeListener(_kingdomListener!);
    }
    super.dispose();
  }

  Future<void> _loadAll() async {
    if (!_isAuthorized) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final profile = await _repository.getProfile();
      final speedups = await _repository.getDetailedSpeedupStock();
      final activeKd = ActiveKingdomService.instance.activeKingdomNumber;
      if (activeKd != null) {
        await UnifiedFeatureService.instance.hydrateFromCloud(
          kingdomNumber: activeKd,
          kingdomId: ActiveKingdomService.instance.activeKingdomId,
        );
      }
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _speedupStock = speedups;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveCastle(PlayerProfile updated) async {
    setState(() => _isSaving = true);
    try {
      await _repository.saveProfile(updated);
      final syncOutcome = await _syncIfAllowed();
      await _syncFeatureValueToRegistry(
        featureKey: 'player_castle',
        value: updated.castleLevel.toDouble(),
        castleName: updated.castleName,
      );
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _isSaving = false;
      });
      _showSaveFeedback('بيانات القلعة', syncOutcome);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showLocalSaveError('بيانات القلعة');
    }
  }

  Future<void> _saveResources(CastleResourceInventory updated) async {
    if (_profile == null) return;
    setState(() => _isSaving = true);
    try {
      await _repository.updateResources(updated);
      final nextProfile = _profile!.copyWith(
        resources: updated,
        isInitialized: true,
        updatedAt: DateTime.now(),
      );
      await _repository.saveProfile(nextProfile);
      final syncOutcome = await _syncIfAllowed();
      await _syncFeatureValueToRegistry(
        featureKey: 'player_resources',
        value: updated.wheat.total +
            updated.wood.total +
            updated.iron.total +
            updated.silver.total,
        castleName: nextProfile.castleName,
      );
      if (!mounted) return;
      setState(() {
        _profile = nextProfile;
        _isSaving = false;
      });
      _showSaveFeedback('الموارد', syncOutcome);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showLocalSaveError('الموارد');
    }
  }

  Future<void> _saveSpeedups(DetailedSpeedupStock updatedStock) async {
    if (_profile == null) return;
    setState(() => _isSaving = true);
    try {
      await _repository.saveDetailedSpeedupStock(updatedStock);

      // مزامنة إجمالي التسريعات مع CastleSpeedupInventory للحفاظ على توافق التقارير والحاسبات
      final merged = <String, int>{};
      for (final tier in kSpeedupTimeTiers) {
        merged[tier.key] =
            (updatedStock.universal[tier.key] ?? 0) +
            (updatedStock.training[tier.key] ?? 0) +
            (updatedStock.healing[tier.key] ?? 0);
      }
      final inv = CastleSpeedupInventory(
        m1: merged['m1'] ?? 0,
        m5: merged['m5'] ?? 0,
        m15: merged['m15'] ?? 0,
        m30: merged['m30'] ?? 0,
        h1: merged['h1'] ?? 0,
        h2: merged['h2'] ?? 0,
        h8: merged['h8'] ?? 0,
        h12: merged['h12'] ?? 0,
        h24: merged['h24'] ?? 0,
        boxes2h: updatedStock.boxes2h,
      );
      await _repository.updateSpeedups(inv);
      final nextProfile = _profile!.copyWith(
        speedups: inv,
        isInitialized: true,
        updatedAt: DateTime.now(),
      );
      final syncOutcome = await _syncIfAllowed();
      await _syncFeatureValueToRegistry(
        featureKey: 'player_speedups',
        value: inv.totalMinutes.toDouble(),
        castleName: nextProfile.castleName,
      );
      if (!mounted) return;
      setState(() {
        _profile = nextProfile;
        _speedupStock = updatedStock;
        _isSaving = false;
      });
      _showSaveFeedback('التسريعات', syncOutcome);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showLocalSaveError('التسريعات');
    }
  }

  Future<void> _saveArmy(CastleTroopInventory updatedTroops) async {
    if (_profile == null) return;
    setState(() => _isSaving = true);
    try {
      await _repository.updateTroops(updatedTroops);
      final nextProfile = _profile!.copyWith(
        troops: updatedTroops,
        isInitialized: true,
        updatedAt: DateTime.now(),
      );
      final syncOutcome = await _syncIfAllowed();
      await _syncFeatureValueToRegistry(
        featureKey: 'player_troops',
        value: updatedTroops.totalTroops.toDouble(),
        castleName: nextProfile.castleName,
      );
      if (!mounted) return;
      setState(() {
        _profile = nextProfile;
        _isSaving = false;
      });
      _showSaveFeedback('بيانات الجيش', syncOutcome);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showLocalSaveError('بيانات الجيش');
    }
  }

  Future<void> _syncFeatureValueToRegistry({
    required String featureKey,
    required double value,
    required String castleName,
  }) async {
    final session = SupabaseAuthService.instance.currentSession;
    final uid = session.userId.isNotEmpty ? session.userId : 'local_player';
    final name = castleName.trim().isNotEmpty ? castleName.trim() : 'اللاعب';
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;
    final role = ActiveKingdomService.instance.activeRole ?? session.primaryRole;
    if (role == AppRole.owner) return;
    try {
      await UnifiedFeatureService.instance.upsertFeatureValue(
        actorUserId: uid,
        actorName: name,
        actorRole: role,
        actorKingdomNumber: kd,
        ownerUserId: uid,
        ownerName: name,
        ownerKingdomNumber: kd,
        featureKey: featureKey,
        rawInputValue: value,
      );
    } catch (_) {}
  }

  Future<PlayerProfileSyncOutcome> _syncIfAllowed() async {
    try {
      return await _syncService.syncCurrentPlayerProfileWithStatus();
    } catch (_) {
      // الحفظ المحلي يبقى سليماً، لكن نبلغ الواجهة بفشل المزامنة السحابية صراحةً
      return PlayerProfileSyncOutcome.failed;
    }
  }

  void _showSaveFeedback(String itemLabel, PlayerProfileSyncOutcome outcome) {
    final String message;
    switch (outcome) {
      case PlayerProfileSyncOutcome.synced:
        message = 'تم حفظ $itemLabel ومزامنتها سحابياً بنجاح.';
        break;
      case PlayerProfileSyncOutcome.localOnlyOffline:
        message =
            'تم حفظ $itemLabel محلياً، والمزامنة السحابية معلقة لحين توفر الاتصال.';
        break;
      case PlayerProfileSyncOutcome.localOnlyDisabled:
        message =
            'تم حفظ $itemLabel محلياً فقط (المزامنة السحابية غير مفعلة).';
        break;
      case PlayerProfileSyncOutcome.failed:
        message = 'تم حفظ $itemLabel محلياً، لكن تعذرت المزامنة السحابية.';
        break;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _showLocalSaveError(String itemLabel) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تعذر حفظ $itemLabel محلياً.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAuthorized) {
      return const Scaffold(
        key: Key('profile_access_denied_scaffold'),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'غير مصرح: هذه الشاشة مخصصة لبيانات اللاعب فقط.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                // شريط الأقسام الخمسة المتساوي العرض في أعلى الشاشة دون ازدحام أيقونات
                _buildTopFourTabsBar(isDark),
                const Divider(height: 1),
                Expanded(
                  child: _isLoading || _profile == null
                      ? const Center(child: CircularProgressIndicator())
                      : Column(
                          children: [
                            Expanded(child: _buildActiveSection()),
                            if (_activeSection != 4)
                              _buildFeatureFooterActions(isDark),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopFourTabsBar(bool isDark) {
    const items = <({int index, String label, IconData icon, Key key})>[
      (
        index: 0,
        label: 'القلعة',
        icon: Icons.castle_outlined,
        key: Key('profile_tab_castle'),
      ),
      (
        index: 1,
        label: 'الموارد',
        icon: Icons.inventory_2_outlined,
        key: Key('profile_tab_resources'),
      ),
      (
        index: 2,
        label: 'التسريعات',
        icon: Icons.bolt_outlined,
        key: Key('profile_tab_speedups'),
      ),
      (
        index: 3,
        label: 'الجيش',
        icon: Icons.shield_outlined,
        key: Key('profile_tab_army'),
      ),
      (
        index: 4,
        label: 'الفئات',
        icon: Icons.category_outlined,
        key: Key('profile_tab_directory'),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        children: items.map((item) {
          final isSelected = _activeSection == item.index;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: InkWell(
                key: item.key,
                onTap: () => setState(() => _activeSection = item.index),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isDark
                              ? const Color(0xFF1A2D4A)
                              : AppColors.lightPrimarySoft)
                        : (isDark
                              ? AppColors.darkSurface
                              : AppColors.lightSurface),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? (isDark
                                ? const Color(0xFF5A9DF2)
                                : AppColors.lightPrimary)
                          : (isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder),
                      width: isSelected ? 1.6 : 1.0,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        item.icon,
                        size: 18,
                        color: isSelected
                            ? (isDark
                                  ? Colors.white
                                  : AppColors.lightPrimary)
                            : (isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.lightTextPrimary),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isSelected
                              ? (isDark
                                    ? Colors.white
                                    : AppColors.lightPrimary)
                              : (isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.lightTextPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFeatureFooterActions(bool isDark) {
    final featureKey = const [
      'player_castle',
      'player_resources',
      'player_speedups',
      'player_troops',
    ][_activeSection.clamp(0, 3)];
    final uid = SupabaseAuthService.instance.currentSession.userId.isNotEmpty
        ? SupabaseAuthService.instance.currentSession.userId
        : 'local_player';
    final name = _profile?.castleName ?? 'اللاعب';
    final role =
        ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;

    return Container(
      key: const Key('profile_feature_footer_actions'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        border: Border(
          top: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.spaceEvenly,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            key: const Key('profile_leaderboard_btn'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => UnifiedLeaderboardScreen(
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.leaderboard_outlined, size: 16),
            label: const Text('الترتيب بالمملكة', style: TextStyle(fontSize: 12)),
          ),
          OutlinedButton.icon(
            key: const Key('profile_personal_progress_btn'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PersonalProgressScreen(
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.timeline, size: 16),
            label: const Text('الإحصائيات والسجل', style: TextStyle(fontSize: 12)),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              WorkflowActionMenu(
                featureKeys: [featureKey],
                viewerUserId: uid,
                viewerUserName: name,
                viewerRole: role,
                kingdomNumber: kd,
                targetOwnerUserId: uid,
                targetOwnerName: name,
              ),
              const Text(
                'المشاركة والمقارنة',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSection() {
    switch (_activeSection) {
      case 0:
        return PlayerCastleSection(
          profile: _profile!,
          onSave: _saveCastle,
          isSaving: _isSaving,
        );
      case 1:
        return PlayerResourcesSection(
          profile: _profile!,
          onSave: _saveResources,
          isSaving: _isSaving,
        );
      case 2:
        return PlayerSpeedupsSection(
          stock: _speedupStock,
          onSave: _saveSpeedups,
          isSaving: _isSaving,
        );
      case 3:
        return PlayerArmySection(
          troops: _profile!.troops,
          onSave: _saveArmy,
          isSaving: _isSaving,
        );
      case 4:
        return _buildCategoryDirectory();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCategoryDirectory() {
    final session = SupabaseAuthService.instance.currentSession;
    final uid = session.userId.isNotEmpty ? session.userId : 'local_player';
    final userName = _profile?.castleName.isNotEmpty == true
        ? _profile!.castleName
        : 'اللاعب';
    final role = ActiveKingdomService.instance.activeRole ?? session.primaryRole;
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;

    final specs = UnifiedFeatureService.defaultSpecs
        .where(
          (s) =>
              s.featureKey != 'player_castle' &&
              s.featureKey != 'player_resources' &&
              s.featureKey != 'player_speedups' &&
              s.featureKey != 'player_troops',
        )
        .toList();

    return SingleChildScrollView(
      key: const Key('player_category_directory_view'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CompactSectionHeader(
            title: 'دليل فئات بيانات اللاعب',
            subtitle: 'الوصول الموحد للحقيبة والفئات الإضافية المعتمدة',
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.monetization_on_outlined, size: 18),
                  title: const Text('عدد الذهب', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GoldCountFeatureScreen(
                        viewerUserId: uid,
                        viewerUserName: userName,
                        viewerRole: role,
                        kingdomNumber: kd,
                        onToggleTheme: widget.onToggleTheme,
                        isDarkMode: widget.isDarkMode,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.directions_run_outlined, size: 18),
                  title: const Text('المسيرات النشطة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ActiveMarchesFeatureScreen(
                        viewerUserId: uid,
                        viewerUserName: userName,
                        viewerRole: role,
                        kingdomNumber: kd,
                        onToggleTheme: widget.onToggleTheme,
                        isDarkMode: widget.isDarkMode,
                      ),
                    ),
                  ),
                ),
                for (final spec in specs.where(
                  (s) =>
                      s.featureKey != 'gold_count' &&
                      s.featureKey != 'active_marches',
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.extension_outlined, size: 18),
                    title: Text(spec.displayName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(spec.canonicalUnit, style: const TextStyle(fontSize: 11)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          const CompactSectionHeader(
            title: 'مخزون الحقيبة والعناصر المعتمدة',
            subtitle: 'الحقيبة، الأبطال، الأختام، البطاقات (بحث وفلترة وحفظ)',
          ),
          PlayerInventoryCatalogCard(
            catalog: PlayerInventoryCatalog.fromMap(
              _profile!.customFields['inventory_catalog']
                  as Map<String, dynamic>?,
            ),
            onSaveCatalog: (updatedCatalog) {
              final nextCustom = Map<String, dynamic>.from(
                _profile!.customFields,
              )..['inventory_catalog'] = updatedCatalog.toMap();
              _saveCastle(
                _profile!.copyWith(
                  customFields: nextCustom,
                  isInitialized: true,
                  updatedAt: DateTime.now(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
