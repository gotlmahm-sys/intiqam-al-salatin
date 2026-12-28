import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_form_fields.dart';

import 'package:flutter/material.dart';

import '../../coordinator/services/data_request_repository.dart';
import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/dynamic_definition_service.dart';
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
import '../models/dynamic_inventory_engine.dart';
import '../models/player_inventory_catalog.dart';
import '../services/dynamic_inventory_repository.dart';
import '../widgets/player_army_section.dart';
import '../widgets/player_castle_section.dart';
import '../widgets/player_inventory_catalog_card.dart';
import '../widgets/player_others_section.dart';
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
    final role =
        activeRole ?? SupabaseAuthService.instance.currentSession.primaryRole;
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
        value:
            updated.wheat.total +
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

  Future<void> _saveArmy(
    CastleTroopInventory updatedTroops, [
    Map<String, dynamic>? stored,
  ]) async {
    if (_profile == null) return;
    setState(() => _isSaving = true);
    try {
      final current = await _repository.getProfile();
      final nextProfile = current.copyWith(
        customFields: {...current.customFields, 'stored_army': ?stored},
        troops: updatedTroops,
        isInitialized: true,
        updatedAt: DateTime.now(),
      );
      await _repository.saveProfile(nextProfile);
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
    final role =
        ActiveKingdomService.instance.activeRole ?? session.primaryRole;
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
        message = 'تم حفظ $itemLabel محلياً فقط (المزامنة السحابية غير مفعلة).';
        break;
      case PlayerProfileSyncOutcome.failed:
        message = 'تم حفظ $itemLabel محلياً، لكن تعذرت المزامنة السحابية.';
        break;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showLocalSaveError(String itemLabel) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('تعذر حفظ $itemLabel محلياً.')));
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
                if (_profile != null) _buildCompactIdentityStrip(isDark),
                // شريط الأقسام الخمسة المتساوي العرض في أعلى الشاشة دون شريط سفلي ثابت
                _buildTopFourTabsBar(isDark),
                const Divider(height: 1),
                Expanded(
                  child: _isLoading || _profile == null
                      ? const Center(child: CircularProgressIndicator())
                      : _buildActiveSection(isDark),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactIdentityStrip(bool isDark) {
    final p = _profile!;
    final castle =
        p.castleName.trim().isNotEmpty ? p.castleName.trim() : 'القلعة';
    final uid = p.playerUid.trim().isNotEmpty ? p.playerUid.trim() : '—';
    final kd = p.kingdomNumber > 0 ? '#${p.kingdomNumber}' : '—';
    return Container(
      key: const Key('player_identity_strip'),
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              castle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              'UID: $uid',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.lightNumericText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              kd,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.lightNumericText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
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
        label: 'أخرى',
        icon: Icons.grid_view_outlined,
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
                            ? (isDark ? Colors.white : AppColors.lightPrimary)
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
                              ? (isDark ? Colors.white : AppColors.lightPrimary)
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
      'player_other',
    ][_activeSection.clamp(0, 4)];
    final uid = SupabaseAuthService.instance.currentSession.userId.isNotEmpty
        ? SupabaseAuthService.instance.currentSession.userId
        : 'local_player';
    final name = _profile?.castleName ?? 'اللاعب';
    final role =
        ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;

    final contextFieldKey = const [
      'combat_power',
      'wheat',
      'universal_speedup_hours',
      'total_troops',
      'other',
    ][_activeSection.clamp(0, 4)];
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
      child: UnifiedSectionActionsBar(
        rankingLabel: 'ترتيب المملكة',
        statsLabel: 'الإحصائيات',
        sharingLabel: 'المشاركة والصلاحيات',
        onRanking: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => UnifiedLeaderboardScreen(
                initialFeatureKey: contextFieldKey,
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        },
        onStats: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PersonalProgressScreen(
                initialFieldKey: contextFieldKey,
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        },
        onSharing: () {
          showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (_) => Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'المشاركة والصلاحيات',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: WorkflowActionMenu(
                          featureKeys: [featureKey],
                          viewerUserId: uid,
                          viewerUserName: name,
                          viewerRole: role,
                          kingdomNumber: kd,
                          targetOwnerUserId: uid,
                          targetOwnerName: name,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildActiveSection(bool isDark) {
    final footer = _buildFeatureFooterActions(isDark);
    switch (_activeSection) {
      case 0:
        return PlayerCastleSection(
          profile: _profile!,
          onSave: _saveCastle,
          isSaving: _isSaving,
          footer: footer,
        );
      case 1:
        return PlayerResourcesSection(
          profile: _profile!,
          onSave: _saveResources,
          isSaving: _isSaving,
          footer: footer,
        );
      case 2:
        return PlayerSpeedupsSection(
          stock: _speedupStock,
          onSave: _saveSpeedups,
          isSaving: _isSaving,
          footer: footer,
        );
      case 3:
        return PlayerArmySection(
          troops: _profile!.troops,
          userId: _profile!.id,
          kingdomNumber: _profile!.kingdomNumber,
          initialMeteorSafe: _profile!.resources.meteor.direct,
          initialMeteorUnsafe: _profile!.resources.meteor.bag,
          onCommitMeteor: (safeMeteor, unsafeMeteor) async {
            final current = _profile;
            if (current == null) return;
            final r = current.resources;
            final updatedResources = CastleResourceInventory(
              wheat: r.wheat,
              wood: r.wood,
              iron: r.iron,
              silver: r.silver,
              crystal: r.crystal,
              meteor: r.meteor.copyWith(
                direct: safeMeteor,
                bag: unsafeMeteor,
                directSet: true,
                bagSet: true,
              ),
              antidote: r.antidote,
            );
            await _repository.updateResources(updatedResources);
            if (!mounted) return;
            setState(() {
              _profile = current.copyWith(
                resources: updatedResources,
                isInitialized: true,
                updatedAt: DateTime.now(),
              );
            });
          },
          stored: Map<String, dynamic>.from(
            _profile!.customFields['stored_army'] as Map? ?? const {},
          ),
          onSaveWithStored: _saveArmy,
          onSave: _saveArmy,
          isSaving: _isSaving,
          footer: footer,
        );
      case 4:
        return PlayerOthersSection(
          profile: _profile!,
          onSaveProfile: (updated) async {
            await _repository.saveProfile(updated);
            if (!mounted) return;
            setState(() => _profile = updated);
          },
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        );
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
    final role =
        ActiveKingdomService.instance.activeRole ?? session.primaryRole;
    final kd = ActiveKingdomService.instance.activeKingdomNumber ?? 1205;

    return SingleChildScrollView(
      key: const Key('player_category_directory_view'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CompactSectionHeader(
            title: 'دليل فئات بيانات اللاعب',
            subtitle: 'اختر الفئة لفتح شاشتها المستقلة',
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final tileW = (constraints.maxWidth - 8) / 2;
              final tiles = <({String label, IconData icon, Key? key, VoidCallback onTap})>[
                (
                  label: 'القلعة',
                  icon: Icons.castle_outlined,
                  key: null,
                  onTap: () => setState(() => _activeSection = 0),
                ),
                (
                  label: 'الموارد',
                  icon: Icons.inventory_2_outlined,
                  key: null,
                  onTap: () => setState(() => _activeSection = 1),
                ),
                (
                  label: 'التسريعات',
                  icon: Icons.bolt_outlined,
                  key: null,
                  onTap: () => setState(() => _activeSection = 2),
                ),
                (
                  label: 'الجيش',
                  icon: Icons.shield_outlined,
                  key: null,
                  onTap: () => setState(() => _activeSection = 3),
                ),
                (
                  label: 'السمات',
                  icon: Icons.auto_awesome_outlined,
                  key: const Key('cat_traits_tile'),
                  onTap: _openTraitsDialog,
                ),
                (
                  label: 'الحشود والخوارق',
                  icon: Icons.groups_outlined,
                  key: const Key('cat_rallies_supers_tile'),
                  onTap: _openRalliesAndSupersDialog,
                ),
                (
                  label: 'الطاقة والخبرة',
                  icon: Icons.battery_charging_full_outlined,
                  key: const Key('cat_energy_xp_tile'),
                  onTap: _openEnergyXpDialog,
                ),
                (
                  label: 'عدد الذهب',
                  icon: Icons.monetization_on_outlined,
                  key: null,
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
              ];
              return Wrap(
                key: const Key('player_categories_grid'),
                spacing: 8,
                runSpacing: 8,
                children: tiles
                    .map(
                      (t) => SizedBox(
                        width: tileW,
                        child: InkWell(
                          key: t.key,
                          onTap: t.onTap,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.lightSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.lightBorder),
                            ),
                            child: Row(
                              children: [
                                Icon(t.icon, size: 18, color: AppColors.lightPrimary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.directions_run_outlined, size: 18),
                  title: const Text('المسيرات النشطة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_left, size: 18),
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
                for (final group
                    in kApprovedInventoryCategories
                        .map((e) => e.groupArabic)
                        .toSet()) ...[
                  const Divider(height: 1),
                  ListTile(
                    dense: true,
                    title: Text(group, style: const TextStyle(fontSize: 13)),
                    trailing: const Icon(Icons.chevron_left, size: 18),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (ctx) => Scaffold(
                          appBar: AppBar(title: Text(group)),
                          body: ListView(
                            padding: const EdgeInsets.all(12),
                            children: [_catalog(group)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          const CompactSectionHeader(
            title: 'فئات وحقول المالك الديناميكية',
            subtitle: 'تظهر تلقائياً عند إضافتها من لوحة المالك وتحفظ لكل لاعب',
          ),
          FutureBuilder<void>(
            future: DynamicDefinitionService.instance.ensureLoaded(),
            builder: (context, snap) {
              final cats = DynamicDefinitionService.instance.categories
                  .where((c) => c.isEnabled)
                  .toList();
              if (cats.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'لا توجد فئات ديناميكية منشورة من المالك حالياً.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                );
              }
              return Card(
                key: const Key('player_dynamic_categories_card'),
                child: Column(
                  children: [
                    for (var i = 0; i < cats.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (_) {
                          final cat = cats[i];
                          final fields = DynamicDefinitionService.instance
                              .fieldsForCategory(cat.id);
                          return ListTile(
                            dense: true,
                            key: Key('player_dyn_cat_${cat.id}'),
                            leading: const Icon(Icons.category_outlined, size: 18),
                            title: Text(
                              cat.name,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              cat.description.isNotEmpty
                                  ? '${cat.description} • ${fields.length} حقل'
                                  : '${fields.length} حقل',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: const Icon(Icons.chevron_left, size: 18),
                            onTap: () => _openDynamicCategoryDialog(
                              cat,
                              fields,
                              uid,
                              userName,
                              kd,
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          const CompactSectionHeader(
            title: 'الحقيبة الديناميكية (عناصر قابلة للتوسع)',
            subtitle: 'عرض وتعديل وحفظ أرصدة العناصر المنشورة',
          ),
          FutureBuilder<
            (
              List<DynamicInventoryItemDef>,
              Map<String, PlayerDynamicInventoryRecord>,
            )
          >(
            future: () async {
              final repo = DynamicInventoryRepository();
              final defs = await repo.getPublishedItems();
              final recs = await repo.getAllRecords(
                userId: uid,
                kingdomNumber: kd,
              );
              return (defs, recs);
            }(),
            builder: (context, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              final defs = snap.data!.$1;
              final recs = snap.data!.$2;
              return Card(
                key: const Key('dynamic_inventory_directory_card'),
                child: Column(
                  children: [
                    for (var i = 0; i < defs.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (ctx) {
                          final def = defs[i];
                          final rec =
                              recs[def.itemKey] ??
                              PlayerDynamicInventoryRecord(
                                itemKey: def.itemKey,
                              );
                          final totalVal = rec.computeTotalValue(def);
                          final totalCount = rec.computeTotalCount(def);
                          final summary = totalVal != null
                              ? '${totalVal.toStringAsFixed(0)} ${def.unitArabic}'
                              : (totalCount != null
                                    ? '$totalCount ${def.unitArabic}'
                                    : 'غير مدخل');
                          return ListTile(
                            dense: true,
                            key: Key('dyn_inv_item_${def.itemKey}'),
                            leading: const Icon(
                              Icons.inventory_2_outlined,
                              size: 18,
                            ),
                            title: Text(
                              def.titleArabic,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${def.groupArabic} • $summary',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: const Icon(Icons.edit_outlined, size: 16),
                            onTap: () =>
                                _editDynamicInventoryItem(def, rec, uid, kd),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          const CompactSectionHeader(
            title: 'مخزون الحقيبة والعناصر المعتمدة',
            subtitle: 'الحقيبة، الأبطال، الأختام، البطاقات (بحث وفلترة وحفظ)',
          ),
          _catalog(null),
        ],
      ),
    );
  }

  Widget _catalog(String? group) => PlayerInventoryCatalogCard(
    key: ValueKey(_profile!.customFields['inventory_catalog']),
    group: group,
    catalog: PlayerInventoryCatalog.fromMap(
      _profile!.customFields['inventory_catalog'] as Map<String, dynamic>?,
    ),
    onSaveCatalog: (updatedCatalog) {
      final nextCustom = Map<String, dynamic>.from(_profile!.customFields)
        ..['inventory_catalog'] = updatedCatalog.toMap();
      _saveCastle(
        _profile!.copyWith(
          customFields: nextCustom,
          isInitialized: true,
          updatedAt: DateTime.now(),
        ),
      );
    },
  );
  Future<void> _openDynamicCategoryDialog(
    DynamicCategoryDef category,
    List<DynamicFieldDef> fields,
    String uid,
    String userName,
    int kd,
  ) async {
    final saved = await DynamicDefinitionService.instance.getPlayerValues(
      userId: uid,
      kingdomNumber: kd,
    );
    if (!mounted) return;
    final working = Map<String, dynamic>.from(saved);
    final textCtrls = <String, TextEditingController>{
      for (final f in fields)
        if (f.dataType == DynamicFieldDataType.text ||
            f.dataType == DynamicFieldDataType.imageRef ||
            f.dataType == DynamicFieldDataType.duration ||
            f.dataType == DynamicFieldDataType.datetime)
          f.fieldKey: TextEditingController(
            text: working[f.fieldKey]?.toString() ?? '',
          ),
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(category.name),
          content: SingleChildScrollView(
            child: fields.isEmpty
                ? const Text('لا توجد حقول مفعلة داخل هذه الفئة حالياً.')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final f in fields) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: switch (f.dataType) {
                            DynamicFieldDataType.integer ||
                            DynamicFieldDataType.decimal ||
                            DynamicFieldDataType.level ||
                            DynamicFieldDataType.tier =>
                              UnifiedQuantityField(
                                key: Key('dyn_field_input_${f.fieldKey}'),
                                label: f.unit.isNotEmpty
                                    ? '${f.name} (${f.unit})'
                                    : f.name,
                                value: (working[f.fieldKey] as num?)?.toDouble(),
                                allowDecimal: f.allowDecimal ||
                                    f.dataType == DynamicFieldDataType.decimal,
                                enableUnitSelector:
                                    f.dataType.supportsMultiplier &&
                                    f.multipliers.length > 1,
                                onChanged: (v) =>
                                    setDlg(() => working[f.fieldKey] = v),
                              ),
                            DynamicFieldDataType.boolean => SwitchListTile(
                                dense: true,
                                key: Key('dyn_field_input_${f.fieldKey}'),
                                title: Text(f.name),
                                value: working[f.fieldKey] == true ||
                                    working[f.fieldKey] == 1,
                                onChanged: (v) =>
                                    setDlg(() => working[f.fieldKey] = v),
                              ),
                            DynamicFieldDataType.singleChoice =>
                              DropdownButtonFormField<String>(
                                key: Key('dyn_field_input_${f.fieldKey}'),
                                initialValue: f.options.contains(
                                  working[f.fieldKey]?.toString(),
                                )
                                    ? working[f.fieldKey].toString()
                                    : null,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: f.name,
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: f.options
                                    .map(
                                      (o) => DropdownMenuItem(
                                        value: o,
                                        child: Text(o),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDlg(() => working[f.fieldKey] = v),
                              ),
                            DynamicFieldDataType.multiChoice => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    f.name,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 6,
                                    children: f.options.map((o) {
                                      final selList = List<String>.from(
                                        (working[f.fieldKey] as List?) ??
                                            const [],
                                      );
                                      final isSel = selList.contains(o);
                                      return FilterChip(
                                        label: Text(o),
                                        selected: isSel,
                                        onSelected: (v) {
                                          setDlg(() {
                                            if (v) {
                                              selList.add(o);
                                            } else {
                                              selList.remove(o);
                                            }
                                            working[f.fieldKey] = selList;
                                          });
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            _ => TextField(
                                key: Key('dyn_field_input_${f.fieldKey}'),
                                controller: textCtrls[f.fieldKey],
                                onChanged: (v) => working[f.fieldKey] = v,
                                decoration: InputDecoration(
                                  labelText: f.unit.isNotEmpty
                                      ? '${f.name} (${f.unit})'
                                      : f.name,
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                          },
                        ),
                      ],
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('dyn_cat_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await DynamicDefinitionService.instance.savePlayerValues(
      userId: uid,
      userName: userName,
      kingdomNumber: kd,
      values: working,
    );
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ بيانات ${category.name} بنجاح.')),
      );
    }
  }

  Future<void> _openTraitsDialog() async {
    final p = _profile;
    if (p == null) return;
    double? inf = p.infantryAttributeAttack;
    double? arc = p.archersAttributeAttack;
    double? cav = p.cavalryAttributeAttack;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('سمات القتال (0 إلى 5)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              UnifiedQuantityField(
                key: const Key('trait_inf_field'),
                label: 'سمات المشاة (0–5)',
                value: inf,
                allowDecimal: false,
                onChanged: (v) => setDlg(() => inf = v?.clamp(0, 5)),
              ),
              const SizedBox(height: 8),
              UnifiedQuantityField(
                key: const Key('trait_arc_field'),
                label: 'سمات الرماة (0–5)',
                value: arc,
                allowDecimal: false,
                onChanged: (v) => setDlg(() => arc = v?.clamp(0, 5)),
              ),
              const SizedBox(height: 8),
              UnifiedQuantityField(
                key: const Key('trait_cav_field'),
                label: 'سمات الفرسان (0–5)',
                value: cav,
                allowDecimal: false,
                onChanged: (v) => setDlg(() => cav = v?.clamp(0, 5)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('trait_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _saveCastle(
      p.copyWith(
        infantryAttributeAttack: inf ?? p.infantryAttributeAttack,
        archersAttributeAttack: arc ?? p.archersAttributeAttack,
        cavalryAttributeAttack: cav ?? p.cavalryAttributeAttack,
        isInitialized: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _openRalliesAndSupersDialog() async {
    final p = _profile;
    if (p == null) return;
    final existing = Map<String, dynamic>.from(
      (p.customFields['rally_and_supers'] as Map?) ?? const {},
    );
    double? rallySize = (existing['rally_size'] as num?)?.toDouble();
    double? rallyWithReinf =
        (existing['rally_with_reinforcements'] as num?)?.toDouble();
    double? superRally = (existing['super_rally_size'] as num?)?.toDouble();
    double? sentTroops = (existing['sent_troops_size'] as num?)?.toDouble();
    bool superGeneral = existing['super_general'] == true;
    bool superTraining = existing['super_training'] == true;
    bool superHealing = existing['super_healing'] == true;
    bool superMarch = existing['super_march'] == true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('الحشود والتعزيزات والخوارق'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                UnifiedQuantityField(
                  key: const Key('rally_size_field'),
                  label: 'حجم الحشد',
                  value: rallySize,
                  allowDecimal: false,
                  onChanged: (v) => setDlg(() => rallySize = v),
                ),
                const SizedBox(height: 8),
                UnifiedQuantityField(
                  key: const Key('rally_reinf_field'),
                  label: 'الحشد مع التعزيزات',
                  value: rallyWithReinf,
                  allowDecimal: false,
                  onChanged: (v) => setDlg(() => rallyWithReinf = v),
                ),
                const SizedBox(height: 8),
                UnifiedQuantityField(
                  key: const Key('super_rally_field'),
                  label: 'الحشد الخارق',
                  value: superRally,
                  allowDecimal: false,
                  onChanged: (v) => setDlg(() => superRally = v),
                ),
                const SizedBox(height: 8),
                UnifiedQuantityField(
                  key: const Key('sent_troops_field'),
                  label: 'حجم القوات المرسلة',
                  value: sentTroops,
                  allowDecimal: false,
                  onChanged: (v) => setDlg(() => sentTroops = v),
                ),
                const Divider(height: 16),
                SwitchListTile(
                  dense: true,
                  title: const Text('الخارق العام'),
                  value: superGeneral,
                  onChanged: (v) => setDlg(() => superGeneral = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('خارق التدريب'),
                  value: superTraining,
                  onChanged: (v) => setDlg(() => superTraining = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('خارق العلاج'),
                  value: superHealing,
                  onChanged: (v) => setDlg(() => superHealing = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('خارق المسيرة'),
                  value: superMarch,
                  onChanged: (v) => setDlg(() => superMarch = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('rally_supers_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final nextCustom = Map<String, dynamic>.from(p.customFields)
      ..['rally_and_supers'] = {
        if (rallySize != null) 'rally_size': rallySize!.round(),
        if (rallyWithReinf != null)
          'rally_with_reinforcements': rallyWithReinf!.round(),
        if (superRally != null) 'super_rally_size': superRally!.round(),
        if (sentTroops != null) 'sent_troops_size': sentTroops!.round(),
        'super_general': superGeneral,
        'super_training': superTraining,
        'super_healing': superHealing,
        'super_march': superMarch,
      };
    await _saveCastle(
      p.copyWith(
        customFields: nextCustom,
        isInitialized: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _openEnergyXpDialog() async {
    final p = _profile;
    if (p == null) return;
    double? energy = p.superEnergy > 0 ? p.superEnergy : null;
    double? xp = (p.customFields['prince_xp'] as num?)?.toDouble();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('الطاقة والخبرة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              UnifiedQuantityField(
                key: const Key('energy_field'),
                label: 'الطاقة الخارقة',
                value: energy,
                allowDecimal: false,
                onChanged: (v) => setDlg(() => energy = v),
              ),
              const SizedBox(height: 8),
              UnifiedQuantityField(
                key: const Key('xp_field'),
                label: 'خبرة الأمير',
                value: xp,
                allowDecimal: false,
                onChanged: (v) => setDlg(() => xp = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('energy_xp_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final nextCustom = Map<String, dynamic>.from(p.customFields);
    if (xp != null) nextCustom['prince_xp'] = xp!.round();
    await _saveCastle(
      p.copyWith(
        superEnergy: energy ?? p.superEnergy,
        customFields: nextCustom,
        isInitialized: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editDynamicInventoryItem(
    DynamicInventoryItemDef def,
    PlayerDynamicInventoryRecord current,
    String uid,
    int kd,
  ) async {
    double? direct = current.directCount?.toDouble();
    final tiers = {
      for (final e in current.tierCounts.entries) e.key: e.value?.toDouble(),
    };
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(def.titleArabic),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (def.entryType == DynamicInventoryEntryType.directCount ||
                    def.tiers.isEmpty)
                  UnifiedQuantityField(
                    key: Key('dyn_inv_direct_field_${def.itemKey}'),
                    value: direct,
                    label: 'الكمية (${def.unitArabic})',
                    onChanged: (v) => refresh(() => direct = v),
                  )
                else
                  for (final t in def.tiers) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: UnifiedQuantityField(
                        key: Key('dyn_inv_tier_field_${t.tierKey}'),
                        value: tiers[t.tierKey],
                        label: t.labelArabic,
                        onChanged: (v) => refresh(() => tiers[t.tierKey] = v),
                      ),
                    ),
                  ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('dyn_inv_save_btn'),
              onPressed: () async {
                if ([
                  direct,
                  ...tiers.values,
                ].any((v) => v != null && (v < 0 || v != v.roundToDouble()))) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('أدخل عدد قطع صحيحًا')),
                  );
                  return;
                }
                final nextRecord = PlayerDynamicInventoryRecord(
                  itemKey: def.itemKey,
                  directCount: direct?.toInt(),
                  tierCounts: {
                    for (final e in tiers.entries) e.key: e.value?.toInt(),
                  },
                );
                await DynamicInventoryRepository().saveRecord(
                  nextRecord,
                  userId: uid,
                  kingdomNumber: kd,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}
