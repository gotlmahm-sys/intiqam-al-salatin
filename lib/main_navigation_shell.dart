import 'package:flutter/material.dart';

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
import 'core/widgets/cloud_sync_status_badge.dart';
import 'core/widgets/customize_cards_order_dialog.dart';
import 'kingdom/services/active_kingdom_service.dart';
import 'kingdom/widgets/kingdom_selector_widget.dart';
import 'notifications/screens/notification_center_screen.dart';
import 'profile/screens/player_profile_screen.dart';
import 'rbac/models/rbac_models.dart';
import 'reports/screens/monthly_reports_screen.dart';
import 'war/screens/opponent_formation_advisor_screen.dart';
import 'war/screens/war_management_screen.dart';
import 'home_screen.dart';
import 'theme.dart';

/// الشاشة الرئيسية الحاوية للتنقل بين الأقسام الخمسة:
/// 1. بياناتي
/// 2. حسابات (تتضمن حاسبة التدريب الحالية ومستودع الحاسبات المستقبلية)
/// 3. حروب
/// 4. إشعارات
/// 5. إعدادات
class MainNavigationShell extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const MainNavigationShell({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _currentIndex = 1; // الافتراضي هو قسم الحسابات للوصول الفوري للحاسبة

  @override
  void initState() {
    super.initState();
    _restoreLastTab();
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
        });
      }
    } catch (_) {}
  }

  void _onDestinationSelected(int index) {
    setState(() => _currentIndex = index);
    final userId = SupabaseAuthService.instance.currentSession.userId;
    if (userId.isNotEmpty) {
      NavigationRestoreService.create().then((service) {
        service.saveLastTab(userId, AppTabExtension.fromIndex(index));
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    // قاعدة الرفض الافتراضي: حجب واجهة اللعبة بالكامل لأي حساب غير معتمد
    final session = SupabaseAuthService.instance.currentSession;
    if (session.isAuthenticated && session.accountStatus != AccountStatus.active) {
      return Scaffold(
        key: const Key('main_nav_access_denied_scaffold'),
        appBar: AppBar(
          title: const Text('غير مصرح بالوصول'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.shield_outlined, size: 64, color: AppColors.statusDanger),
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
    return LayoutBuilder(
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
                      icon: Icon(Icons.person_outline),
                      selectedIcon: Icon(Icons.person),
                      label: Text('بياناتي'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.calculate_outlined),
                      selectedIcon: Icon(Icons.calculate),
                      label: Text('حسابات'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.shield_outlined),
                      selectedIcon: Icon(Icons.shield),
                      label: Text('حروب'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.notifications_none_outlined),
                      selectedIcon: Icon(Icons.notifications),
                      label: Text('إشعارات'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings),
                      label: Text('إعدادات'),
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
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'بياناتي',
              ),
              NavigationDestination(
                icon: Icon(Icons.calculate_outlined),
                selectedIcon: Icon(Icons.calculate),
                label: 'حسابات',
              ),
              NavigationDestination(
                icon: Icon(Icons.shield_outlined),
                selectedIcon: Icon(Icons.shield),
                label: 'حروب',
              ),
              NavigationDestination(
                icon: Icon(Icons.notifications_none_outlined),
                selectedIcon: Icon(Icons.notifications),
                label: 'إشعارات',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'إعدادات',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTabsStack() {
    return IndexedStack(
      index: _currentIndex,
      children: [
        PlayerProfileScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        ),
        _buildCalculatorsHub(),
        WarManagementScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        ),
        NotificationCenterScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        ),
        _buildSettingsTab(),
      ],
    );
  }

  /// نقطة الوصول لقسم الحاسبات
  Widget _buildCalculatorsHub() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        title: const Text('قسم الحسابات والتكتيك'),
        actions: [
          const CloudSyncStatusBadge(compact: true),
          const SizedBox(width: 8),
          const KingdomSelectorWidget(),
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
          IconButton(
            tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 20,
            ),
            onPressed: widget.onToggleTheme,
          ),
          const SizedBox(width: 8),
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
                    final role = activeRole ??
                        await SupabaseAuthService.instance.getEffectiveRole();

                    // التحقق من الصلاحية: صاحب المملكة والمنسق فقط (مع استبعاد المالك واللاعب العادي)
                    final isAuthorized =
                        role == AppRole.coordinator || role == AppRole.kingdomOwner;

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
                              Row(
                                children: [
                                  const Text(
                                    'متابعة جيوش المملكة (المنسق)',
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
                    final role = activeRole ??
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
                                      color: AppColors.statusSuccess
                                          .withValues(alpha: 0.2),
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
                              Row(
                                children: [
                                  const Text(
                                    'حاسبة العلاج والمورد الحاكم',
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
                            color: AppColors.primaryBronze.withValues(alpha: 0.12),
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
                                      color: AppColors.statusSuccess.withValues(alpha: 0.15),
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
                            color: AppColors.primaryGold.withValues(alpha: 0.15),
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
                                      color: AppColors.primaryGold.withValues(alpha: 0.2),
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
                    final activeKd = ActiveKingdomService.instance.activeKingdomId ?? 'global';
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
                            color: AppColors.primaryBronze.withValues(alpha: 0.12),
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
                                      color: AppColors.statusSuccess.withValues(alpha: 0.15),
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
                            color: Colors.amber.shade700.withValues(alpha: 0.15),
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
                                      color: AppColors.statusSuccess.withValues(alpha: 0.15),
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
                                      color: AppColors.statusSuccess.withValues(alpha: 0.15),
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
                            color: AppColors.primaryGold.withValues(alpha: 0.15),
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
                                      color: AppColors.primaryGold.withValues(alpha: 0.2),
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
    return HomeScreen(
      onToggleTheme: widget.onToggleTheme,
      isDarkMode: widget.isDarkMode,
    );
  }
}
