import 'dart:async';

import 'package:flutter/material.dart';

import '../../coordinator/screens/coordinator_army_screen.dart';
import '../../core/services/account_manager_service.dart';
import '../../core/services/session_lifecycle_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/screens/kingdom_owner_dashboard_screen.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../main_navigation_shell.dart';
import '../../owner/screens/owner_dashboard_screen.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/screens/assistant_war_matrix_screen.dart';
import '../screens/supabase_auth_screen.dart';

/// بوابة المصادقة الحاكمة لتشغيل التطبيق (AuthGate)
/// تطبق السلوك الصارم المطلوب في القسم الثاني:
/// - الحالة 1: لا توجد جلسة صالحة -> واجهة تسجيل الدخول واختيار الحسابات المحفوظة.
/// - الحالة 2: توجد جلسة صالحة -> استعادة الجلسة وتجديدها والوصول إلى MainNavigationShell.
/// - الحالة 3: تعذر التحقق من الجلسة -> واجهة واضحة مع إمكانية إعادة المحاولة أو تسجيل الدخول.
/// - الحالة 4: إعدادات Supabase السحابية غير مكتملة -> التطبيق لا ينهار، ويعرض شاشة الدخول مع بيان الحالة.
/// - الحالة 5: حدث استثناء أثناء البدء -> معالجة وقائية مع واجهة تشخيصية وزر إعادة المحاولة.
class AuthGate extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const AuthGate({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _isInitializing = true;
  bool _hasTimedOut = false;
  String? _initError;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    _startStartupFlow();
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  Future<void> _startStartupFlow() async {
    setState(() {
      _isInitializing = true;
      _hasTimedOut = false;
      _initError = null;
    });

    // مؤقت حماية لمنع بقاء التطبيق معلقاً على شاشة التحميل أكثر من 3 ثوانٍ
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isInitializing) {
        setState(() {
          _hasTimedOut = true;
        });
      }
    });

    try {
      // 1. تحميل الحسابات المحفوظة على هذا الجهاز محلياً
      await AccountManagerService.instance.loadSavedAccounts();

      // 2. تهيئة دورة حياة الجلسات وإعدادات التجديد الصامت (12 ساعة افتراضياً)
      await SessionLifecycleService.instance.init();

      // 3. محاولة استعادة الجلسة الحالية الآمنة
      final session = await SupabaseAuthService.instance.restoreSession();

      if (session.isAuthenticated &&
          session.accountStatus == AccountStatus.active) {
        // فحص التجديد الصامت إن حان موعده
        await SessionLifecycleService.instance.checkAndRefreshIfNeeded();
        // تحميل سياق المملكة النشطة للمستخدم
        await ActiveKingdomService.instance.loadMemberships(
          userId: session.userId,
        );
        // مزامنة الحساب الحالي مع قائمة حسابات الجهاز
        await AccountManagerService.instance.saveAccount(session);
      }
    } catch (e, stack) {
      debugPrint('⚠️ [AuthGate] Startup initialization issue: $e');
      debugPrint(stack.toString());
      _initError = 'تعذر استعادة الجلسة تلقائياً. يمكنك تسجيل الدخول من جديد.';
    } finally {
      _timeoutTimer?.cancel();
      if (mounted) {
        setState(() {
          _isInitializing = false;
        });
      }
    }
  }

  void _skipToAuthScreen() {
    _timeoutTimer?.cancel();
    setState(() {
      _isInitializing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UserSessionState>(
      valueListenable: SupabaseAuthService.instance.sessionNotifier,
      builder: (context, session, _) {
        // إذا كنا ما زلنا في مرحلة الاستعادة المبدئية
        if (_isInitializing) {
          return _buildStartupSplash(context);
        }

        // إذا حدث خطأ استثنائي أثناء بدء التشغيل (الحالة الخامسة)
        if (_initError != null && !session.isAuthenticated) {
          return _buildStartupErrorScreen(context);
        }

        // الحالة الثانية: توجد جلسة صالحة ومفعلة -> توجيه كل دور لواجهته الحاكمة دون خلط
        if (session.isAuthenticated &&
            session.accountStatus == AccountStatus.active) {
          switch (session.primaryRole) {
            case AppRole.owner:
              // عزل المالك: توجيه مباشر إلى لوحة مالك النظام دون عرض أي واجهات لاعب
              return OwnerDashboardScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              );
            case AppRole.kingdomOwner:
              // واجهة صاحب المملكة المخصصة لإدارة مملكته وتعيين المنسقين
              return KingdomOwnerDashboardScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              );
            case AppRole.coordinator:
              // واجهة المنسق الميدانية لإدارة جيوش المملكة وطلبات البيانات
              return CoordinatorArmyScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              );
            case AppRole.assistantCoordinator:
              // واجهة مساعد المنسق المخصصة لمصفوفة الحرب والصلاحيات السبع
              return AssistantWarMatrixScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              );
            case AppRole.player:
              // واجهة اللاعب الرئيسية الحاوية لملف القلعة والحاسبات والحروب
              return MainNavigationShell(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              );
            case AppRole.temporaryPlayer:
            case AppRole.externalPlayer:
            case AppRole.temporaryExternal:
              // منع دخول الأدوار المؤقتة والخارجية غير المعتمدة للـ MVP
              return _buildDeferredRoleScreen(context, session);
          }
        }

        // الحالة الأولى والثالثة والرابعة: لا توجد جلسة صالحة -> واجهة تسجيل الدخول واختيار الحسابات
        return SupabaseAuthScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        );
      },
    );
  }

  Widget _buildStartupSplash(BuildContext context) {
    final isDark = widget.isDarkMode;
    final bg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  border: Border.all(color: AppColors.primaryBronze, width: 2),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  size: 40,
                  color: AppColors.primaryBronze,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'انتقام السلاطين',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'جاري فحص الجلسة والصلاحيات المعتمدة...',
                style: TextStyle(fontSize: 13, color: textMuted),
              ),
              const SizedBox(height: 24),
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.primaryBronze,
                ),
              ),
              if (_hasTimedOut) ...[
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'استغرقت عملية الاستعادة وقتاً غير متوقع',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _startStartupFlow,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('إعادة المحاولة'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryBronze,
                              side: const BorderSide(
                                color: AppColors.primaryBronze,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton.icon(
                            onPressed: _skipToAuthScreen,
                            icon: const Icon(Icons.login, size: 16),
                            label: const Text('شاشة تسجيل الدخول'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryBronze,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStartupErrorScreen(BuildContext context) {
    final isDark = widget.isDarkMode;
    final bg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Card(
              color: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: AppColors.statusDanger.withValues(alpha: 0.4),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: AppColors.statusDanger,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'تنبيه في بدء التشغيل',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _initError ?? 'حدث خطأ أثناء الاتصال بالجلسة.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: _startStartupFlow,
                          child: const Text('إعادة المحاولة'),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _initError = null;
                            });
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBronze,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('المتابعة للدخول'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeferredRoleScreen(
    BuildContext context,
    UserSessionState session,
  ) {
    final isDark = widget.isDarkMode;
    final bg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(28.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBronze.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lock_clock_outlined,
                      size: 34,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'مسار صلاحية مؤجل',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'حسابك الحالي مسجل بدور (${session.primaryRole.titleArabic}). '
                    'هذا الدور مخصص لميزات متقدمة ومؤجلة لما بعد المرحلة الأولى (MVP Phase 1) '
                    'تخضع لضوابط مشاركة وصلاحيات مركزية.\n'
                    'يرجى استخدام حساب لاعب أساسي أو تسجيل الخروج للتبديل.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: isDark
                          ? const Color(0xFFB0BAC9)
                          : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await SupabaseAuthService.instance.signOut();
                        },
                        icon: const Icon(Icons.logout, size: 18),
                        label: const Text('تسجيل الخروج'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: () async {
                          await SupabaseAuthService.instance.signOut();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBronze,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.switch_account, size: 18),
                        label: const Text('تبديل الحساب'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
