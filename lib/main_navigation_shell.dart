import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth/screens/supabase_auth_screen.dart';
import 'auth/widgets/account_switcher_dialog.dart';
import 'auth/widgets/auth_gate.dart';
import 'calculators/screens/evolution_calculator_screen.dart';
import 'evolution/screens/knowledge_library_screen.dart';
import 'calculators/screens/healing_calculator_screen.dart';
import 'calculators/screens/march_speedup_screen.dart';
import 'calculators/screens/monster_energy_screen.dart';
import 'calculators/screens/speedup_converter_screen.dart';
import 'calculators/training_calculator_screen.dart';
import 'coordinator/screens/coordinator_admin_panel.dart';
import 'coordinator/screens/coordinator_army_screen.dart';
import 'core/services/navigation_restore_service.dart';
import 'core/services/supabase_auth_service.dart';
import 'core/widgets/platform_top_header.dart';
import 'core/widgets/customize_cards_order_dialog.dart';
import 'kingdom/services/active_kingdom_service.dart';
import 'kingdom/widgets/kingdom_selector_widget.dart';
import 'notifications/screens/notification_center_screen.dart';
import 'owner/screens/owner_dashboard_screen.dart';
import 'profile/screens/backup_restore_screen.dart';
import 'profile/screens/player_profile_screen.dart';
import 'rbac/models/rbac_models.dart';
import 'rbac/screens/local_rbac_screen.dart';
import 'reports/screens/monthly_reports_screen.dart';
import 'war/screens/assistant_war_matrix_screen.dart';
import 'war/screens/opponent_formation_advisor_screen.dart';
import 'war/screens/war_management_screen.dart';
import 'home_screen.dart';
import 'theme.dart';

/// الشاشة الرئيسية الحاوية للتنقل بين الأقسام الخمسة المعتمدة:
/// 1. الرئيسية والبحث (Home & Search)
/// 2. الحرب (War)
/// 3. بيانات اللاعب (Player Data)
/// 4. حاسبات التطوير (Evolution & Calculators)
/// 5. الإعدادات (Settings)
class MainNavigationShell extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final int? initialIndex;

  const MainNavigationShell({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.initialIndex,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _currentIndex = 2; // الافتراضي هو قسم الرئيسية في المنتصف (Index 2)
  final List<int> _tabHistory = [2];
  bool _restoreOnLogin = true;

  @override
  void initState() {
    super.initState();
    _loadRestorePreference();
    if (widget.initialIndex != null) {
      _currentIndex = widget.initialIndex!;
      _tabHistory.clear();
      _tabHistory.add(_currentIndex);
    } else {
      _restoreLastTab();
    }
  }

  Future<void> _loadRestorePreference() async {
    try {
      final navService = await NavigationRestoreService.create();
      if (mounted) {
        setState(() {
          _restoreOnLogin = navService.getRestoreOnLogin();
        });
      }
    } catch (_) {}
  }

  Future<void> _restoreLastTab() async {
    try {
      final userId = SupabaseAuthService.instance.currentSession.userId;
      if (userId.isEmpty) return;
      final navService = await NavigationRestoreService.create();
      final tab = navService.resolveStartTab(userId);
      if (mounted) {
        setState(() {
          _currentIndex = tab.index;
          if (_tabHistory.isEmpty || _tabHistory.last != tab.index) {
            _tabHistory.add(tab.index);
          }
        });
      }
    } catch (_) {}
  }

  void _onDestinationSelected(int index) {
    if (_currentIndex != index) {
      setState(() {
        _currentIndex = index;
        _tabHistory.add(index);
      });
      final userId = SupabaseAuthService.instance.currentSession.userId;
      if (userId.isNotEmpty) {
        NavigationRestoreService.create()
            .then((service) {
              service.saveLastTab(userId, AppTabExtension.fromIndex(index));
            })
            .catchError((_) {});
      }
    }
  }

  void _navigateBackStep() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    if (_tabHistory.length > 1) {
      setState(() {
        _tabHistory.removeLast();
        _currentIndex = _tabHistory.last;
      });
      return;
    }
    if (_currentIndex != AppTab.home.index) {
      _onDestinationSelected(AppTab.home.index);
    }
  }

  Future<void> _handlePopScope(bool didPop, dynamic result) async {
    if (didPop) return;

    // 1. إذا كان هناك مسار فرعي مفتوح داخل Navigator، يتم الرجوع منه أولاً
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }

    // 2. إذا كان المستخدم قد تنقل بين عدة أقسام رئيسية، يعود للقسم السابق حسب سياق تاريخه
    if (_tabHistory.length > 1) {
      setState(() {
        _tabHistory.removeLast();
        _currentIndex = _tabHistory.last;
      });
      return;
    }

    // 3. إذا كان المستخدم في القسم الوحيد المتبقي (الرئيسية)، إظهار تأكيد الخروج لمنع الإغلاق المفاجئ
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
    // قاعدة الرفض الافتراضي: حجب واجهة اللعبة بالكامل لأي حساب غير معتمد
    final session = SupabaseAuthService.instance.currentSession;
    if (session.isAuthenticated &&
        session.accountStatus != AccountStatus.active) {
      return Scaffold(
        key: const Key('main_nav_access_denied_scaffold'),
        appBar: AppBar(title: const Text('غير مصرح بالوصول')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 64,
                  color: AppColors.statusDanger,
                ),
                const SizedBox(height: 16),
                const Text(
                  'الحساب غير معتمد بعد',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'لا يمكن الوصول إلى أقسام وواجهات اللعبة حتى استكمال الاعتماد الرسمي أو تفعيل رمز الربط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  key: const Key('main_nav_access_denied_back_btn'),
                  onPressed: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => AuthGate(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text('العودة لبوابة المصادقة'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopScope,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // الشاشات الكبيرة (> 768px) تستخدم شريط تنقل جانبي (NavigationRail)
          final isWideScreen = constraints.maxWidth >= 768;

          if (isWideScreen) {
            return Scaffold(
              body: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _currentIndex,
                    onDestinationSelected: _onDestinationSelected,
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: IconButton(
                        tooltip: widget.isDarkMode
                            ? 'الوضع الفاتح'
                            : 'الوضع الداكن',
                        icon: Icon(
                          widget.isDarkMode
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 20,
                        ),
                        onPressed: widget.onToggleTheme,
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.shield_outlined),
                        selectedIcon: Icon(Icons.shield),
                        label: Text('الحروب'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.fort_outlined),
                        selectedIcon: Icon(Icons.fort),
                        label: Text('تطوير القلعة'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: Text('الرئيسية'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: Text('بيانات اللاعب'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings),
                        label: Text('الإعدادات'),
                      ),
                    ],
                  ),
                  const VerticalDivider(thickness: 1, width: 1),
                  Expanded(child: _buildTabsStack()),
                ],
              ),
            );
          }

          // الهواتف والشاشات الصغيرة تستخدم شريط التنقل السفلي المريح (NavigationBar)
          return Scaffold(
            body: _buildTabsStack(),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: _onDestinationSelected,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.shield_outlined),
                  selectedIcon: Icon(Icons.shield),
                  label: 'الحروب',
                ),
                NavigationDestination(
                  icon: Icon(Icons.fort_outlined),
                  selectedIcon: Icon(Icons.fort),
                  label: 'تطوير القلعة',
                ),
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'الرئيسية',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'بيانات اللاعب',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: 'الإعدادات',
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTabsStack() {
    return IndexedStack(
      index: _currentIndex,
      children: [
        WarManagementScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          onGlobalHome: () => _onDestinationSelected(AppTab.home.index),
        ),
        _buildCastleEvolutionHub(),
        HomeScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          onNavigateTab: _onDestinationSelected,
        ),
        PlayerProfileScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          onGlobalHome: () => _onDestinationSelected(AppTab.home.index),
        ),
        _buildSettingsTab(),
      ],
    );
  }

  /// نقطة الوصول لقسم الحاسبات
  Widget _buildCastleEvolutionHub() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'تطوير القلعة • الجداول والحاسبات والمعرفة',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        onBackStep: _navigateBackStep,
        onSectionHome: () => setState(() {}),
        onGlobalHome: () => _onDestinationSelected(AppTab.home.index),
        showSyncBadge: true,
        showLogout: true,
        logoutButtonKey: const Key('evolution_hub_logout_btn'),
        extraActions: [
          IconButton(
            key: const Key('customize_card_order_btn'),
            tooltip: 'تخصيص وترتيب البطاقات',
            icon: const Icon(Icons.sort),
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => CustomizeCardsOrderDialog(
                  onOrderSaved: () => setState(() {}),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              children: [
                // بطاقة متابعة جيش المملكة للمنسق (الدفعة 1.1)
                InkWell(
                  key: const Key('coordinator_army_card'),
                  onTap: () async {
                    final activeRole = ActiveKingdomService.instance.activeRole;
                    final role =
                        activeRole ??
                        await SupabaseAuthService.instance.getEffectiveRole();

                    // التحقق من الصلاحية: صاحب المملكة والمنسق فقط (مع استبعاد المالك واللاعب العادي)
                    final isAuthorized =
                        role == AppRole.coordinator ||
                        role == AppRole.kingdomOwner;

                    if (!mounted) return;
                    if (!isAuthorized) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            role == AppRole.owner
                                ? 'عزل المالك: حساب المالك مخصص للإدارة العامة ولا يطلع على السجلات التكتيكية للجيوش.'
                                : 'هذه الشاشة مخصصة لمنسقي المملكة وصاحب المملكة فقط.',
                          ),
                          backgroundColor: Colors.redAccent,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }

                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => CoordinatorArmyScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze,
                        width: 1.8,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.table_chart_outlined,
                            color: AppColors.primaryBronze,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  const Text(
                                    'متابعة جيوش المملكة (المنسق)',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBronze.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'المنسق',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.primaryBronze,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'جدول متابعة القلاع بتثبيت UID، الفلاتر الزمنية الأربعة، تخصيص الأعمدة، وتصحيح الأرقام غير المدمر.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // بطاقة إدارة المنسقين ورموز الربط لصاحب المملكة
                InkWell(
                  key: const Key('kingdom_owner_codes_card'),
                  onTap: () async {
                    final activeRole = ActiveKingdomService.instance.activeRole;
                    final role =
                        activeRole ??
                        await SupabaseAuthService.instance.getEffectiveRole();

                    final isAuthorized =
                        role == AppRole.coordinator ||
                        role == AppRole.kingdomOwner ||
                        role == AppRole.owner;

                    if (!mounted) return;
                    if (!isAuthorized) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'هذه الشاشة مخصصة لإدارة المنسقين وصاحب المملكة فقط.',
                          ),
                          backgroundColor: Colors.redAccent,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }

                    final kd =
                        ActiveKingdomService.instance.activeKingdomId ??
                        'k-1001';
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => CoordinatorAdminPanel(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                          kingdomId: kd,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.statusSuccess.withValues(alpha: 0.6),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.statusSuccess.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_outlined,
                            color: AppColors.statusSuccess,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  const Text(
                                    'إدارة المنسقين ورموز الربط',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'صاحب المملكة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'توليد رموز ربط اللاعبين بمنسق محدد، إلغاء وتجديد الرموز، وإدارة صلاحيات المساعدين.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.statusSuccess,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // بطاقة حاسبة التدريب المفعلة
                InkWell(
                  key: const Key('training_calculator_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TrainingCalculatorScreen(),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.timer_outlined,
                            color: AppColors.primaryBronze,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'حاسبة ساعات التدريب',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'حساب دقيق لعدد الجنود المكافئ، القوة القتالية، والموارد المطلوبة بدلالة ساعات التسريع أو العكس دون اتصال بالإنترنت.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة حاسبة العلاج والمورد الحاكم
                InkWell(
                  key: const Key('healing_calculator_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const HealingCalculatorScreen(),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.healing_outlined,
                            color: AppColors.primaryBronze,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  const Text(
                                    'حاسبة العلاج والمورد الحاكم',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'تحليل استهلاك الموارد وساعات العلاج وتحديد المورد الحاكم (Bottleneck) ودعم حرب المجد.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة محول وموزع التسريعات
                InkWell(
                  key: const Key('speedup_converter_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const SpeedupConverterScreen(),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.speed_outlined,
                            color: AppColors.primaryBronze,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'محول وموزع التسريعات',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'حساب رصيد التسريعات الإجمالي والتوزيع الأمثل التنازلي على هدف محدد بأقل فاقد.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة حاسبة مراحل التطور والأبحاث (REQ Evolution Lookup)
                InkWell(
                  key: const Key('evolution_calculator_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => EvolutionCalculatorScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_outlined,
                            color: AppColors.primaryBronze,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'حاسبة مراحل التطور والأبحاث',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'حساب موارد ووقت مسارات البحث وفق الجداول المعتمدة من المالك، مع رصد دقيق لأي مراحل ناقصة.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة مكتبة المعلومات والبطاقات والخصائص (REQ Knowledge Library)
                InkWell(
                  key: const Key('knowledge_library_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => KnowledgeLibraryScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryGold.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryGold.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.menu_book_outlined,
                            color: AppColors.primaryGold,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'مكتبة المعلومات والبطاقات',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryGold.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'جديد',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.primaryGold,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'البحث بالاسم والناشر والمجموعة في بطاقات المارد وخصائصها وتأثيراتها، مع أسئلة تفاعلية وصور مرجعية.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryGold,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة مستشار التشكيلات العسكرية للخصم (REQ Opponent Advisor)
                InkWell(
                  key: const Key('opponent_formation_advisor_card'),
                  onTap: () {
                    final activeKd =
                        ActiveKingdomService.instance.activeKingdomId ??
                        'global';
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => OpponentFormationAdvisorScreen(
                          warId: 'war-$activeKd',
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.groups_outlined,
                            color: AppColors.primaryBronze,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Flexible(
                                    child: Text(
                                      'مستشار التشكيلات العسكرية للخصم',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'تحليل تقرير استطلاع العدو واقتراح أفضل نسب تشكيلة مضادة وحساب نسبة التفوق التكتيكي.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة حاسبة تسريعات المسيرة والوصول (March Speedups & Boosts)
                InkWell(
                  key: const Key('march_speedup_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MarchSpeedupScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade700.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.bolt,
                            color: Colors.amber.shade800,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Flexible(
                                    child: Text(
                                      'حاسبة تسريعات المسيرة والوصول',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'حساب تسريعات المسيرة وضغطات 25% و 50% المركبة، وتوقيت الوصول بالثواني بتوقيت UTC والمحلي، وحساب المسافة من الإحداثيات.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة حاسبة طاقة الوحوش والخبرة (Monster Energy & XP)
                InkWell(
                  key: const Key('monster_energy_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MonsterEnergyScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.teal.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.battery_charging_full_outlined,
                            color: Colors.teal,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Flexible(
                                    child: Text(
                                      'حاسبة طاقة الوحوش والخبرة',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.statusSuccess.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'مفعلة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.statusSuccess,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'حساب استهلاك الطاقة الفعلي لكل مستوى وحش، واستهلاك الجرعات، والخبرة XP اللازمة، وزمن استعادة الطاقة حتى الامتلاء.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // بطاقة التقارير الشهرية المجمعة (REQ-54)
                InkWell(
                  key: const Key('monthly_reports_card'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MonthlyReportsScreen(
                          onToggleTheme: widget.onToggleTheme,
                          isDarkMode: widget.isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryGold.withValues(alpha: 0.6),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryGold.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.query_stats,
                            color: AppColors.primaryGold,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Flexible(
                                    child: Text(
                                      'التقارير الشهرية المجمعة',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryGold.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'تحليلات',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.primaryGold,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'تجميع وتحليل مؤشرات أداء المملكة شهرياً: الخسائر، ونسب البقاء، واستهلاك التسريعات.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_back_ios_new
                              : Icons.arrow_forward_ios,
                          size: 16,
                          color: AppColors.primaryGold,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTab() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);
    final session = SupabaseAuthService.instance.currentSession;

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'الإعدادات والمنظومة',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        onBackStep: _navigateBackStep,
        onSectionHome: () => setState(() {}),
        onGlobalHome: () => _onDestinationSelected(AppTab.home.index),
        showLogout: true,
        extraActions: [
          IconButton(
            key: const Key('settings_notifications_btn'),
            tooltip: 'مركز الإشعارات والتنبيهات',
            icon: const Icon(Icons.notifications_outlined),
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
        ],
        logoutButtonKey: const Key('settings_logout_btn'),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          children: [
            // 1. بطاقة الجلسة والمملكة النشطة
            Card(
              color: cardBg,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderColor),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: AppColors.primaryGold.withValues(
                            alpha: 0.15,
                          ),
                          child: const Icon(
                            Icons.person,
                            color: AppColors.primaryGold,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                session.isAuthenticated
                                    ? (session.email.isNotEmpty
                                          ? session.email
                                          : 'معرف: ${session.userId.length > 8 ? session.userId.substring(0, 8) : session.userId}')
                                    : 'مستخدم تجريبي / غير مسجل',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryGold.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'الدور: ${session.primaryRole.name}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primaryGold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          session.accountStatus ==
                                              AccountStatus.active
                                          ? AppColors.statusSuccess.withValues(
                                              alpha: 0.2,
                                            )
                                          : Colors.grey.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      session.accountStatus ==
                                              AccountStatus.active
                                          ? 'نشط'
                                          : 'بانتظار التفعيل',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color:
                                            session.accountStatus ==
                                                AccountStatus.active
                                            ? AppColors.statusSuccess
                                            : Colors.grey,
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
                    const Divider(height: 24),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'المملكة الفعالة الحالية:',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        KingdomSelectorWidget(),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('settings_account_switcher_btn'),
                            icon: const Icon(Icons.switch_account, size: 18),
                            label: const Text('تبديل الحساب'),
                            onPressed: () => AccountSwitcherDialog.show(
                              context,
                              onToggleTheme: widget.onToggleTheme,
                              isDarkMode: widget.isDarkMode,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('settings_auth_management_btn'),
                            icon: const Icon(Icons.manage_accounts, size: 18),
                            label: const Text('إدارة الحسابات'),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => SupabaseAuthScreen(
                                    onToggleTheme: widget.onToggleTheme,
                                    isDarkMode: widget.isDarkMode,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 2. تفضيلات التطبيق والتنقل
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                'تفضيلات المظهر وسلوك التطبيق',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBronze,
                ),
              ),
            ),
            Card(
              color: cardBg,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderColor),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      widget.isDarkMode ? Icons.dark_mode : Icons.light_mode,
                      color: AppColors.primaryGold,
                    ),
                    title: const Text('الوضع الداكن (Dark Mode)'),
                    subtitle: Text(
                      widget.isDarkMode ? 'مفعل حالياً' : 'الوضع الفاتح مفعل',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                    value: widget.isDarkMode,
                    onChanged: (_) => widget.onToggleTheme(),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    key: const Key('settings_restore_on_login_switch'),
                    secondary: const Icon(
                      Icons.restore_page_outlined,
                      color: AppColors.primaryGold,
                    ),
                    title: const Text('استعادة آخر قسم عند فتح المنصة'),
                    subtitle: Text(
                      _restoreOnLogin
                          ? 'يعود لآخر تبويب زرته تلقائياً'
                          : 'يفتح دائماً على قسم الرئيسية والبحث',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                    value: _restoreOnLogin,
                    onChanged: (val) async {
                      setState(() => _restoreOnLogin = val);
                      final service = await NavigationRestoreService.create();
                      await service.setRestoreOnLogin(val);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. الأمان، النسخ الاحتياطي، وسجل الصلاحيات
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                'الأمان والنسخ الاحتياطي',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBronze,
                ),
              ),
            ),
            Card(
              color: cardBg,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderColor),
              ),
              child: Column(
                children: [
                  ListTile(
                    key: const Key('settings_backup_restore_tile'),
                    leading: const Icon(
                      Icons.security,
                      color: AppColors.primaryGold,
                    ),
                    title: const Text('النسخ الاحتياطي المشفر AES والترحيل'),
                    subtitle: Text(
                      'تصدير واستيراد بيانات القلاع والجيوش بأمان كامل',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BackupRestoreScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('settings_rbac_tile'),
                    leading: const Icon(
                      Icons.rule_folder_outlined,
                      color: AppColors.primaryGold,
                    ),
                    title: const Text('سجل الصلاحيات والتدقيق المحلي (RBAC)'),
                    subtitle: Text(
                      'مراجعة صلاحيات الدور النشط وسجل العمليات الحساسة',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => LocalRbacScreen(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 4. البوابات الإدارية المتقدمة (Admin Portals - Role-gated)
            if (session.primaryRole == AppRole.owner ||
                session.primaryRole == AppRole.kingdomOwner ||
                session.primaryRole == AppRole.coordinator ||
                session.primaryRole == AppRole.assistantCoordinator) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Text(
                  'البوابات الإدارية الخاصة بدورك',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
              Card(
                color: cardBg,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: borderColor),
                ),
                child: Column(
                  children: [
                    if (session.primaryRole == AppRole.owner) ...[
                      ListTile(
                        key: const Key('settings_portal_owner_tile'),
                        leading: const Icon(
                          Icons.admin_panel_settings,
                          color: Colors.purpleAccent,
                        ),
                        title: const Text(
                          'لوحة قيادة مالك النظام (Owner Dashboard)',
                        ),
                        subtitle: Text(
                          'إدارة تراخيص الممالك، وتعيين الأدوار، وسجلات التدقيق',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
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
                      ),
                      const Divider(height: 1),
                    ],
                    if (session.primaryRole == AppRole.owner ||
                        session.primaryRole == AppRole.kingdomOwner ||
                        session.primaryRole == AppRole.coordinator) ...[
                      ListTile(
                        key: const Key('settings_portal_coordinator_army_tile'),
                        leading: const Icon(
                          Icons.groups,
                          color: AppColors.primaryBronze,
                        ),
                        title: const Text(
                          'إدارة ومتابعة جيوش المملكة (المنسق)',
                        ),
                        subtitle: Text(
                          'جدول القلاع الموحد، إحصائيات الجيوش، والمزامنة السحابية',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CoordinatorArmyScreen(
                                onToggleTheme: widget.onToggleTheme,
                                isDarkMode: widget.isDarkMode,
                              ),
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        key: const Key(
                          'settings_portal_coordinator_panel_tile',
                        ),
                        leading: const Icon(
                          Icons.person_add_alt_1,
                          color: AppColors.primaryGold,
                        ),
                        title: const Text('لوحة الطاقم الإداري والدعوات'),
                        subtitle: Text(
                          'توليد رموز الانضمام، وإدارة المساعدين، وتعيين المسميات',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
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
                      const Divider(height: 1),
                    ],
                    if (session.primaryRole == AppRole.owner ||
                        session.primaryRole == AppRole.kingdomOwner ||
                        session.primaryRole == AppRole.coordinator ||
                        session.primaryRole ==
                            AppRole.assistantCoordinator) ...[
                      ListTile(
                        key: const Key('settings_portal_assistant_matrix_tile'),
                        leading: const Icon(
                          Icons.shield_outlined,
                          color: Colors.blueAccent,
                        ),
                        title: const Text('مصفوفة الحرب التكتيكية للمساعدين'),
                        subtitle: Text(
                          'إدارة المشاركين، تدقيق اللقطات، وملاحظات الخصوم',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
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
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // 5. بطاقة معلومات الإصدار
            Center(
              child: Column(
                children: [
                  const Text(
                    'منصة إدارة الممالك — انتقام السلاطين',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppColors.primaryGold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'الإصدار 1.0.0 • بنية البيانات الآمنة (Offline-First / Supabase Sync)',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
