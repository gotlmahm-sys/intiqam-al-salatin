import 'package:flutter/material.dart';

import 'auth/screens/supabase_auth_screen.dart';
import 'auth/widgets/account_switcher_dialog.dart';
import 'coordinator/services/data_request_repository.dart';
import 'core/config/demo_mode_config.dart';
import 'core/services/supabase_auth_service.dart';
import 'core/widgets/app_state_view.dart';
import 'core/widgets/keyboard_accessory_bar.dart';
import 'core/widgets/platform_top_header.dart';
import 'features/services/unified_feature_service.dart';
import 'kingdom/services/active_kingdom_service.dart';
import 'notifications/screens/notification_center_screen.dart';
import 'notifications/services/notification_service.dart';
import 'owner/screens/owner_dashboard_screen.dart';
import 'profile/models/player_profile.dart';
import 'profile/models/resource_boxes_and_speedups.dart';
import 'profile/services/player_profile_repository.dart';
import 'rbac/models/rbac_models.dart';
import 'theme.dart';
import 'war/models/war_models.dart';
import 'war/screens/assistant_war_matrix_screen.dart';
import 'war/services/war_repository.dart';

/// الشاشة الرئيسية للاعب في «انتقام السلاطين»
/// تعرض ما يحتاج انتباه اللاعب الآن (فترة حرب مفتوحة، طلبات تصحيح، طلبات بيانات)،
/// وملخص القلعة النشطة، والوصول السريع للحاسبات والأقسام الرئيسية.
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
  DetailedSpeedupStock _speedupStock = const DetailedSpeedupStock();
  WarEntity? _activeWar;
  WarInterval? _openInterval;
  WarEntry? _correctionEntry;
  List<CoordinatorDataRequest> _pendingRequests = [];
  int _unreadNotifications = 0;
  bool _isLoadingDashboard = true;

  @override
  void initState() {
    super.initState();
    _loadPlayerDashboard();
  }

  Future<void> _loadPlayerDashboard() async {
    try {
      final session = SupabaseAuthService.instance.currentSession;
      final userId = session.userId;
      final kingdomNumber = ActiveKingdomService.instance.activeKingdomNumber;

      final profileRepo = LocalPlayerProfileRepository();
      final profile = await profileRepo.getProfile();
      final speedups = await profileRepo.getDetailedSpeedupStock();

      final warRepo = LocalWarRepository();
      final allWars = await warRepo.getWars();
      final now = DateTime.now().toUtc();

      WarEntity? activeWar;
      WarInterval? openInterval;
      WarEntry? correctionEntry;

      final visibleWars = allWars
          .where((w) => w.isVisibleToPlayers && w.status != WarStatus.archived)
          .toList()
        ..sort((a, b) => b.startTime.compareTo(a.startTime));

      for (final war in visibleWars) {
        final intervals = await warRepo.getIntervals(war.id);
        final entries = await warRepo.getEntries(war.id);

        if (userId.isNotEmpty) {
          for (final entry in entries) {
            if (entry.playerId == userId &&
                (entry.reviewStatus == EntryReviewStatus.needsCorrection ||
                    entry.reviewStatus == EntryReviewStatus.rejected)) {
              correctionEntry = entry;
              activeWar ??= war;
              break;
            }
          }
        }

        for (final itv in intervals) {
          final st = itv.getStatus(
            currentTime: now,
            isWarSettled: war.isSettled || war.status == WarStatus.finished,
          );
          if (st == IntervalStatus.active || st == IntervalStatus.gracePeriod) {
            activeWar = war;
            openInterval = itv;
            break;
          }
        }
        if (activeWar != null && openInterval != null) break;
      }

      List<CoordinatorDataRequest> pendingReqs = [];
      if (profile.playerUid.trim().isNotEmpty) {
        try {
          pendingReqs = await LocalDataRequestRepository()
              .getPlayerPendingRequests(
                profile.playerUid,
                kingdomNumber: kingdomNumber ?? profile.kingdomNumber,
              );
        } catch (_) {}
      }

      int unread = 0;
      try {
        unread = await NotificationService().getUnreadCount(
          overrideUserId: userId,
          kingdomNumber: kingdomNumber ?? profile.kingdomNumber,
        );
      } catch (_) {}

      if (mounted) {
        setState(() {
          _activeProfile = profile;
          _speedupStock = speedups;
          _activeWar = activeWar;
          _openInterval = openInterval;
          _correctionEntry = correctionEntry;
          _pendingRequests = pendingReqs;
          _unreadNotifications = unread;
          _isLoadingDashboard = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingDashboard = false);
      }
    }
  }

  String _formatPower(num value) {
    if (value >= 1000000000) {
      return '${(value / 1000000000).toStringAsFixed(2)}B';
    }
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return value.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF475569);

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'الرئيسية',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        onGlobalHome: () => widget.onNavigateTab?.call(2),
        extraActions: [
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
                  _loadPlayerDashboard();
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
          IconButton(
            key: const Key('account_switcher_btn'),
            tooltip: 'إدارة وتبديل الحسابات المحفوظة',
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
        logoutButtonKey: const Key('home_logout_btn'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadPlayerDashboard,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 20,
                ),
                children: [
                  // 1. بوابة المالك (تظهر حصراً لـ AppRole.owner) وبوابة المساعد (للمساعد فقط)
                  ValueListenableBuilder<UserSessionState>(
                    valueListenable: SupabaseAuthService.instance.sessionNotifier,
                    builder: (context, session, _) {
                      if (!session.isAuthenticated ||
                          session.accountStatus != AccountStatus.active ||
                          session.primaryRole != AppRole.owner) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          key: const Key('open_owner_dashboard_btn'),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => OwnerDashboardScreen(
                                  onToggleTheme: widget.onToggleTheme,
                                  isDarkMode: widget.isDarkMode,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.shield,
                                  color: AppColors.lightPrimary,
                                  size: 20,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'لوحة مالك النظام (Owner Dashboard)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios,
                                  size: 14,
                                  color: AppColors.lightTextSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  ValueListenableBuilder<UserSessionState>(
                    valueListenable: SupabaseAuthService.instance.sessionNotifier,
                    builder: (context, session, _) {
                      final canAccessAssistant =
                          session.isAuthenticated &&
                          session.accountStatus == AccountStatus.active &&
                          session.primaryRole == AppRole.assistantCoordinator;
                      if (!canAccessAssistant) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          key: const Key('open_assistant_matrix_btn'),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => AssistantWarMatrixScreen(
                                  onToggleTheme: widget.onToggleTheme,
                                  isDarkMode: widget.isDarkMode,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.shield_outlined,
                                  color: AppColors.lightPrimary,
                                  size: 20,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'لوحة مصفوفة الحرب للمساعد',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios,
                                  size: 14,
                                  color: AppColors.lightTextSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // 2. شريط البحث السريع الموحد
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('home_quick_search_input'),
                            decoration: const InputDecoration(
                              hintText:
                                  'البحث السريع (حاسبات، حروب، قلعة، إعدادات)...',
                              border: InputBorder.none,
                              isDense: true,
                              hintStyle: TextStyle(fontSize: 12),
                            ),
                            onSubmitted: (query) {
                              if (query.trim().isEmpty) return;
                              final q = query.trim().toLowerCase();
                              if (q.contains('حرب') || q.contains('معرك')) {
                                widget.onNavigateTab?.call(0);
                              } else if (q.contains('تطوير') ||
                                  q.contains('حاسب') ||
                                  q.contains('تدريب') ||
                                  q.contains('علاج') ||
                                  q.contains('مكتب') ||
                                  q.contains('معرف') ||
                                  q.contains('تايتن')) {
                                widget.onNavigateTab?.call(1);
                              } else if (q.contains('قلع') ||
                                  q.contains('جيش') ||
                                  q.contains('مورد') ||
                                  q.contains('تسريع') ||
                                  q.contains('بيان')) {
                                widget.onNavigateTab?.call(3);
                              } else if (q.contains('إعداد') ||
                                  q.contains('حساب') ||
                                  q.contains('نسخ')) {
                                widget.onNavigateTab?.call(4);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 2. ما يحتاج انتباهك الآن (Actionable Attention)
                  Text(
                    'ما يحتاج انتباهك الآن',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_isLoadingDashboard)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: const Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'جاري تحديث حالة الحروب وطلبات المنسق...',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    if (_correctionEntry != null)
                      _buildAttentionCard(
                        key: const Key('home_correction_alert_card'),
                        icon: Icons.warning_amber_rounded,
                        accentColor: AppColors.statusDanger,
                        title: 'مطلوب تصحيح إدخال الحرب',
                        subtitle:
                            _correctionEntry!.rejectionReason?.isNotEmpty ==
                                true
                            ? 'سبب المنسق: ${_correctionEntry!.rejectionReason}'
                            : 'يرجى مراجعة وتعديل إدخال الفترة #${_correctionEntry!.intervalNumber}.',
                        actionLabel: 'انتقل للتصحيح',
                        onAction: () => widget.onNavigateTab?.call(0),
                        cardBg: cardBg,
                        textMuted: textMuted,
                      ),
                    if (_activeWar != null && _openInterval != null)
                      _buildAttentionCard(
                        key: const Key('home_active_war_card'),
                        icon: Icons.shield_outlined,
                        accentColor: AppColors.statusSuccess,
                        title: 'فترة حرب مفتوحة: ${_activeWar!.title}',
                        subtitle:
                            'الفترة #${_openInterval!.intervalNumber} متاحة الآن لإدخال أرقام الحرب.',
                        actionLabel: 'إدخال البيانات',
                        onAction: () => widget.onNavigateTab?.call(0),
                        cardBg: cardBg,
                        textMuted: textMuted,
                      ),
                    if (_pendingRequests.isNotEmpty)
                      _buildAttentionCard(
                        key: const Key('home_pending_requests_card'),
                        icon: Icons.assignment_late_outlined,
                        accentColor: AppColors.primaryBronze,
                        title:
                            'طلبات بيانات من المنسق (${_pendingRequests.length})',
                        subtitle:
                            'لديك طلب بيانات ميداني معلق بانتظار المراجعة والإرسال.',
                        actionLabel: 'فتح الطلبات',
                        onAction: () => widget.onNavigateTab?.call(3),
                        cardBg: cardBg,
                        textMuted: textMuted,
                      ),
                    if (_correctionEntry == null &&
                        (_activeWar == null || _openInterval == null) &&
                        _pendingRequests.isEmpty)
                      Container(
                        key: const Key('home_calm_status_card'),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
                              color: AppColors.statusSuccess,
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'لا توجد مهام حرب أو طلبات معلقة حالياً',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'يمكنك تحديث مخزون قلعتك أو استخدام الحاسبات التكتيكية وجداول التطوير.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],

                  const SizedBox(height: 16),

                  // 3. ملخص القلعة والحماية
                  if (_activeProfile != null) ...[
                    _buildCastleAndProtectionCard(
                      _activeProfile!,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textMuted: textMuted,
                    ),
                    const SizedBox(height: 12),
                    _buildInventorySummarySection(_activeProfile!),
                    const SizedBox(height: 12),
                  ],

                  // 4. الوصول السريع للحاسبات التكتيكية
                  if (widget.onNavigateTab != null) ...[
                    const CompactSectionHeader(title: 'الحاسبات والتطوير السريع'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          key: const Key('home_calculators_jump_card'),
                          avatar: const Icon(Icons.calculate_outlined, size: 16),
                          label: const Text('الحاسبات وجداول التطوير', style: TextStyle(fontSize: 12)),
                          onPressed: () => widget.onNavigateTab!(1),
                        ),
                        ActionChip(
                          key: const Key('home_war_jump_card'),
                          avatar: const Icon(Icons.shield_outlined, size: 16),
                          label: const Text('الحروب النشطة', style: TextStyle(fontSize: 12)),
                          onPressed: () => widget.onNavigateTab!(0),
                        ),
                        ActionChip(
                          key: const Key('home_profile_jump_card'),
                          avatar: const Icon(Icons.inventory_2_outlined, size: 16),
                          label: const Text('تحديث المخزون', style: TextStyle(fontSize: 12)),
                          onPressed: () => widget.onNavigateTab!(3),
                        ),
                        ActionChip(
                          key: const Key('home_settings_jump_card'),
                          avatar: const Icon(Icons.settings_outlined, size: 16),
                          label: const Text('الإعدادات', style: TextStyle(fontSize: 12)),
                          onPressed: () => widget.onNavigateTab!(4),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 5. حالة الجلسة والاتصال (مع التمييز الصارم في Demo Mode)
                  ValueListenableBuilder<UserSessionState>(
                    valueListenable: SupabaseAuthService.instance.sessionNotifier,
                    builder: (context, session, _) {
                      final isDemoMode = DemoModeConfig.isEnabled;
                      final isLoggedIn = !isDemoMode && session.userId.isNotEmpty;
                      final roleLabel = session.primaryRole.titleArabic;
                      final accentColor = isDemoMode
                          ? AppColors.lightPrimary
                          : (isLoggedIn
                                ? AppColors.statusSuccess
                                : AppColors.lightPrimary);

                      return InkWell(
                        key: const Key('open_supabase_auth_btn'),
                        onTap: isDemoMode
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => SupabaseAuthScreen(
                                      onToggleTheme: widget.onToggleTheme,
                                      isDarkMode: widget.isDarkMode,
                                    ),
                                  ),
                                );
                              },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isDemoMode
                                    ? Icons.science_outlined
                                    : (isLoggedIn
                                          ? Icons.cloud_done_outlined
                                          : Icons.cloud_sync_outlined),
                                color: accentColor,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            isDemoMode
                                                ? 'وضع المعاينة التجريبي (محلي فقط)'
                                                : (isLoggedIn
                                                      ? 'حساب سحابي نشط ومفعل'
                                                      : 'المصادقة والحساب السحابي'),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        if (session.userId.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accentColor.withValues(
                                                alpha: 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              roleLabel,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: accentColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isDemoMode
                                          ? 'بيانات تجريبية محلية معزولة عن Supabase Live'
                                          : (isLoggedIn
                                                ? session.email
                                                : 'اربط حسابك للمشاركة في الحروب والمزامنة'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isDemoMode)
                                const Icon(
                                  Icons.arrow_forward_ios,
                                  size: 14,
                                  color: AppColors.lightTextSecondary,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 12),

                  // نهاية المحتوى الأساسي
                  const SizedBox(height: 16),

                  // 6. ملخص بيانات اللاعب الهادئ (مصدر الحقيقة الفعلي دون افتراض المفقود كصفر)
                  _buildPlayerSummaryCard(
                    context: context,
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

  Widget _buildPlayerSummaryCard({
    required BuildContext context,
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    final session = SupabaseAuthService.instance.currentSession;
    final profile = _activeProfile;
    final kingdomNum =
        ActiveKingdomService.instance.activeKingdomNumber ??
        profile?.kingdomNumber ??
        1205;
    final featSvc = UnifiedFeatureService.instance;

    String readFeatureOrIncomplete(String key) {
      if (session.userId.isEmpty) return 'غير مكتمل';
      final val = featSvc.getCurrentValue(
        viewerUserId: session.userId,
        viewerRole: session.primaryRole,
        viewerKingdomNumber: kingdomNum,
        ownerUserId: session.userId,
        ownerKingdomNumber: kingdomNum,
        featureKey: key,
      );
      if (val == null) return 'غير مكتمل';
      return val.canonicalValue.toStringAsFixed(0);
    }

    final resSum = profile == null
        ? 0
        : (profile.resources.wheat.total +
              profile.resources.wood.total +
              profile.resources.iron.total +
              profile.resources.silver.total +
              profile.resources.crystal.total +
              profile.resources.meteor.total +
              profile.resources.antidote.total);
    final resText = resSum > 0 ? '$resSum' : 'غير مكتمل';
    final spdText = profile != null && profile.speedups.totalHours > 0
        ? '${profile.speedups.totalHours.toStringAsFixed(1)} س'
        : 'غير مكتمل';
    final armyText = profile != null && profile.troops.totalTroops > 0
        ? '${profile.troops.totalTroops}'
        : 'غير مكتمل';

    final items = <MapEntry<String, String>>[
      MapEntry('الموارد', resText),
      MapEntry('التسريعات', spdText),
      MapEntry('الجيش', armyText),
      MapEntry('الذهب', readFeatureOrIncomplete('gold_count')),
      MapEntry('مسيرة 25%', readFeatureOrIncomplete('march_speedup_25')),
      MapEntry('مسيرة 50%', readFeatureOrIncomplete('march_speedup_50')),
    ];

    return Container(
      key: const Key('player_home_summary_card'),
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
                Icons.summarize_outlined,
                color: AppColors.primaryGold,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'ملخص القلعة والمخزون',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ),
              if (widget.onNavigateTab != null)
                TextButton(
                  onPressed: () => widget.onNavigateTab!(3),
                  child: const Text('التفاصيل', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((e) {
              return Container(
                width: 96,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.key,
                      style: TextStyle(fontSize: 10, color: textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      e.value,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAttentionCard({
    required Key key,
    required IconData icon,
    required Color accentColor,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    required Color cardBg,
    required Color textMuted,
  }) {
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.55), width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accentColor, size: 22),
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
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            onPressed: onAction,
            child: Text(actionLabel, style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }

  String _formatRemainingTime(DateTime? expiresAt) {
    if (expiresAt == null) return 'غير محدد';
    final diff = expiresAt.toUtc().difference(DateTime.now().toUtc());
    if (diff.isNegative) return 'منتهي';
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final mins = diff.inMinutes % 60;
    if (days > 0) return '$daysي $hoursس';
    if (hours > 0) return '$hoursس $minsد';
    return '$minsد';
  }

  Widget _buildCastleAndProtectionCard(
    PlayerProfile p, {
    required Color cardBg,
    required Color borderColor,
    required Color textMuted,
  }) {
    final init = p.isInitialized;
    final levelText = p.prestigeLevel != null && p.prestigeLevel! > 0
        ? 'هيبة ${p.prestigeLevel}'
        : (init && p.castleLevel > 0 ? 'قلعة ${p.castleLevel}' : '—');
    final powerText =
        init && p.combatPower > 0 ? _formatPower(p.combatPower) : '—';
    final shieldText = _formatRemainingTime(p.peaceShieldExpiresAt);
    final antiSpyText = _formatRemainingTime(p.antiSpyExpiresAt);
    final updatedStr = init
        ? '${p.updatedAt.toUtc().hour.toString().padLeft(2, '0')}:${p.updatedAt.toUtc().minute.toString().padLeft(2, '0')} GMT'
        : 'لم يُحدّث بعد';

    return Container(
      key: const Key('home_active_castle_card'),
      padding: const EdgeInsets.all(12),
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
                Icons.castle_outlined,
                color: AppColors.lightPrimary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      init && p.castleName.isNotEmpty
                          ? p.castleName
                          : 'قلعتي النشطة',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'مملكة #${p.kingdomNumber} • $levelText • مجد ${init && p.gloryLevel > 0 ? p.gloryLevel : '—'}',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ],
                ),
              ),
              if (widget.onNavigateTab != null)
                TextButton(
                  onPressed: () => widget.onNavigateTab!(3),
                  child: const Text('تحديث', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildMiniStat('القوة', powerText, textMuted),
              ),
              Expanded(
                child: _buildMiniStat('درع الحماية', shieldText, textMuted),
              ),
              Expanded(
                child: _buildMiniStat('مضاد التجسس', antiSpyText, textMuted),
              ),
              Expanded(
                child: _buildMiniStat('آخر تحديث', updatedStr, textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, String value, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: muted)),
        const SizedBox(height: 2),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInventorySummarySection(PlayerProfile p) {
    final init = p.isInitialized;
    final res = p.resources;
    final totalBasicRes =
        res.wheat.total + res.wood.total + res.iron.total + res.silver.total;
    final totalTroops = p.troops.totalTroops;
    final uniHours = _speedupStock.universalHours;
    final trainHours = _speedupStock.trainingHours;
    final healHours = _speedupStock.healingHours;
    final totalSpeedupHours = uniHours + trainHours + healHours;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CompactSectionHeader(title: 'ملخص المخزون المتاح'),
        CompactSummaryTable(
          headers: const ['الفئة', 'القيمة المتوفرة'],
          rows: [
            [
              'الموارد (مباشر + حقيبة)',
              init && totalBasicRes > 0
                  ? DecimalInputParser.formatWithSeparators(totalBasicRes)
                  : '—',
            ],
            [
              'التسريعات (حرة / تدريب / علاج)',
              totalSpeedupHours > 0
                  ? '${DecimalInputParser.formatWithSeparators(totalSpeedupHours)} س'
                  : '—',
            ],
            [
              'إجمالي الجيش',
              init && totalTroops > 0
                  ? DecimalInputParser.formatWithSeparators(totalTroops)
                  : '—',
            ],
          ],
        ),
      ],
    );
  }
}
