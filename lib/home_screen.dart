import 'package:flutter/material.dart';

import 'auth/screens/supabase_auth_screen.dart';
import 'auth/widgets/account_switcher_dialog.dart';
import 'core/services/supabase_auth_service.dart';
import 'core/widgets/app_logout_dialog.dart';
import 'core/widgets/platform_top_header.dart';
import 'notifications/screens/notification_center_screen.dart';
import 'owner/screens/owner_dashboard_screen.dart';
import 'rbac/models/rbac_models.dart';
import 'rbac/screens/local_rbac_screen.dart';
import 'theme.dart';
import 'war/screens/assistant_war_matrix_screen.dart';

/// الشاشة الرئيسية الأولية لمشروع «انتقام السلاطين»
/// تم تصميمها بأسلوب هادئ وواضح، مع إتاحة تبديل الوضع (داكن/فاتح)
/// وعرض معلومات الهوية ومؤشرات الحالة العامة للمشروع والبحث الموحد.
class HomeScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'انتقام السلاطين • الرئيسية',
        onToggleTheme: onToggleTheme,
        isDarkMode: isDarkMode,
        onGlobalHome: () => onNavigateTab?.call(2),

        extraActions: [
          IconButton(
            key: const Key('home_notifications_btn'),
            tooltip: 'مركز الإشعارات والتنبيهات',
            icon: const Icon(Icons.notifications_none_outlined, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NotificationCenterScreen(
                    onToggleTheme: onToggleTheme,
                    isDarkMode: isDarkMode,
                  ),
                ),
              );
            },
          ),
          IconButton(
            key: const Key('account_switcher_btn'),
            tooltip: 'إدارة وتبديل الحسابات المحفوظة',
            icon: const Icon(Icons.switch_account_outlined, size: 20),
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => AccountSwitcherDialog(
                  onToggleTheme: onToggleTheme,
                  isDarkMode: isDarkMode,
                ),
              );
            },
          ),
        ],
        logoutButtonKey: const Key('home_logout_btn'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              children: [
                // الشعار وشارة التأسيس
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkSurfaceSubtle
                          : AppColors.lightSurfaceSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      size: 30,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    'منظومة إدارة وتنسيق المعارك',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    'الرئيسية والبحث • منصة اللاعب التكتيكية',
                    style: TextStyle(color: textMuted, fontSize: 13),
                  ),
                ),

                const SizedBox(height: 20),

                // شريط البحث الموحد السريع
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
                      const Icon(
                        Icons.search,
                        color: AppColors.primaryBronze,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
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
                               onNavigateTab?.call(0);
                            } else if (q.contains('تطوير') || q.contains('حاسب') || q.contains('تدريب') || q.contains('علاج') || q.contains('مكتب') || q.contains('معرف') || q.contains('تايتن')) {
                               onNavigateTab?.call(1);
                            } else if (q.contains('قلع') || q.contains('جيش') || q.contains('مورد') || q.contains('تسريع') || q.contains('بيان')) {
                               onNavigateTab?.call(3);
                            } else if (q.contains('إعداد') ||
                                q.contains('حساب') ||
                                q.contains('نسخ')) {
                              onNavigateTab?.call(4);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // بطاقات الانتقال السريع للأقسام الرئيسية (2x2 grid)
                if (onNavigateTab != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          key: const Key('home_war_jump_card'),
                          onTap: () => onNavigateTab!(0),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.shield_outlined,
                                  color: AppColors.primaryBronze,
                                  size: 24,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'الحرب',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'المعارك والفترات',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          key: const Key('home_profile_jump_card'),
                          onTap: () => onNavigateTab!(3),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.person_outline,
                                  color: AppColors.secondaryNavy,
                                  size: 24,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'بيانات اللاعب',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'القلعة والجيش',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          key: const Key('home_calculators_jump_card'),
                          onTap: () => onNavigateTab!(1),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.calculate_outlined,
                                  color: AppColors.primaryGold,
                                  size: 24,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'تطوير القلعة',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'الجداول والحاسبات والمعرفة',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          key: const Key('home_settings_jump_card'),
                          onTap: () => onNavigateTab!(4),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.settings_outlined,
                                  color: Colors.teal,
                                  size: 24,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'الإعدادات',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'الحساب والمنظومة',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // شريط حالة الجاهزية
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.statusSuccess,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'المرحلة 1: اكتمال الهوية البصرية الأساسية ودعم RTL',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // زر تسجيل الدخول والمصادقة السحابية (Supabase Auth)
                ValueListenableBuilder<UserSessionState>(
                  valueListenable: SupabaseAuthService.instance.sessionNotifier,
                  builder: (context, session, _) {
                    final isLoggedIn = session.userId.isNotEmpty;
                    final roleLabel = session.primaryRole.titleArabic;

                    final accountTile = InkWell(
                      key: const Key('open_supabase_auth_btn'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SupabaseAuthScreen(
                              onToggleTheme: onToggleTheme,
                              isDarkMode: isDarkMode,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isLoggedIn
                                ? AppColors.statusSuccess
                                : AppColors.primaryBronze,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isLoggedIn
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_sync_outlined,
                              color: isLoggedIn
                                  ? AppColors.statusSuccess
                                  : AppColors.primaryBronze,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          isLoggedIn ? 'الحساب السحابي الموثق' : 'المصادقة والحساب السحابي (Supabase)',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      if (isLoggedIn) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryBronze
                                                .withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            roleLabel,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.primaryBronze,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isLoggedIn
                                        ? '${session.email} • ${session.accountStatus == AccountStatus.active ? "نشط ومفعل" : "قيد الاعتماد"}'
                                        : 'مشروع ojvavmvpddswjbjxhjzh • اعتماد المالك الموثوق • استهلاك الدعوات',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios,
                              size: 14,
                              color: AppColors.primaryBronze,
                            ),
                          ],
                        ),
                      ),
                    );

                    if (isLoggedIn) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          accountTile,
                          const SizedBox(height: 6),
                          const AppLogoutListTile(
                            tileKey: Key('home_logout_tile'),
                          ),
                          const SizedBox(height: 6),
                        ],
                      );
                    }
                    return accountTile;
                  },
                ),

                // زر لوحة قيادة مالك النظام (Owner Dashboard - REQ-48) - مخصص لمالك النظام حصراً
                ValueListenableBuilder<UserSessionState>(
                  valueListenable: SupabaseAuthService.instance.sessionNotifier,
                  builder: (context, session, _) {
                    final isAuthorizedOwner =
                        session.isAuthenticated &&
                        session.accountStatus == AccountStatus.active &&
                        session.primaryRole == AppRole.owner;

                    if (!isAuthorizedOwner) {
                      return const SizedBox.shrink();
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        key: const Key('open_owner_dashboard_btn'),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => OwnerDashboardScreen(
                                onToggleTheme: onToggleTheme,
                                isDarkMode: isDarkMode,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.primaryBronze,
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.admin_panel_settings,
                                color: AppColors.primaryBronze,
                                size: 24,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'لوحة مالك النظام (Owner Dashboard)',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'تراخيص الممالك، الحسابات المعلقة، وسجل التدقيق مع عزل المالك',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_forward_ios,
                                size: 14,
                                color: AppColors.primaryBronze,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),

                // زر لوحة مصفوفة الحرب للمساعد (Assistant War Matrix - REQ-49)
                ValueListenableBuilder<UserSessionState>(
                  valueListenable: SupabaseAuthService.instance.sessionNotifier,
                  builder: (context, session, _) {
                    final canAccessAssistant =
                        session.isAuthenticated &&
                        session.accountStatus == AccountStatus.active &&
                        (session.primaryRole == AppRole.assistantCoordinator ||
                            session.primaryRole == AppRole.coordinator ||
                            session.primaryRole == AppRole.kingdomOwner);

                    if (!canAccessAssistant) {
                      return const SizedBox.shrink();
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        key: const Key('open_assistant_matrix_btn'),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AssistantWarMatrixScreen(
                                onToggleTheme: onToggleTheme,
                                isDarkMode: isDarkMode,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.primaryBronze.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.shield_outlined,
                                color: AppColors.primaryBronze,
                                size: 24,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'لوحة مصفوفة الحرب للمساعد (Assistant War Matrix)',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'إدارة مصفوفة المشاركين، تدقيق اللقطات، والخصوم حسب الصلاحيات المفوضة',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_forward_ios,
                                size: 14,
                                color: AppColors.primaryBronze,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),

                // زر استعراض الأدوار والصلاحيات وسجل التدقيق
                InkWell(
                  key: const Key('open_rbac_screen_btn'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LocalRbacScreen(
                          onToggleTheme: onToggleTheme,
                          isDarkMode: isDarkMode,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.admin_panel_settings_outlined,
                          color: AppColors.primaryBronze,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'إدارة الأدوار والصلاحيات والتدقيق',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'محاكاة الأدوار، عزل المالك، خصوصية اللاعب، وسجل العمليات',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios,
                          size: 14,
                          color: AppColors.primaryBronze,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // قسم المبادئ المعمارية
                Text(
                  'المبادئ الحاكمة للمشروع',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),

                _buildPrincipleRow(
                  icon: Icons.admin_panel_settings_outlined,
                  title: 'عزل الأدوار الصارم',
                  subtitle:
                      'المالك ليس لاعباً، وحماية الصلاحيات تُفرض خادمياً.',
                  theme: theme,
                  textMuted: textMuted,
                  borderColor: borderColor,
                  cardBg: cardBg,
                ),
                const SizedBox(height: 10),
                _buildPrincipleRow(
                  icon: Icons.history_toggle_off_outlined,
                  title: 'قدسية السجلات والوقت',
                  subtitle: 'مرجعية الوقت خادمية موحدة، وتجميد نتائج المعارك السابقة.',
                  theme: theme,
                  textMuted: textMuted,
                  borderColor: borderColor,
                  cardBg: cardBg,
                ),
                const SizedBox(height: 10),
                _buildPrincipleRow(
                  icon: Icons.speed_outlined,
                  title: 'الدقة وخلو التخمين',
                  subtitle: 'حاسبات معتمدة للاستهلاك والتسريع، وتفريق حاسم بين الصفر وغياب اللقطة.',
                  theme: theme,
                  textMuted: textMuted,
                  borderColor: borderColor,
                  cardBg: cardBg,
                ),

                const SizedBox(height: 32),

                // تذييل هادئ
                Center(
                  child: Text(
                    'جاهز لربط وحدة المصادقة في المرحلة التالية بعد الاعتماد',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: textMuted.withValues(alpha: 0.8),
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

  Widget _buildPrincipleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required ThemeData theme,
    required Color textMuted,
    required Color borderColor,
    required Color cardBg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 20, color: AppColors.primaryBronze),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: textMuted, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
