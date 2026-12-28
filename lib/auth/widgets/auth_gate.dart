import 'dart:async';

import 'package:flutter/material.dart';

import '../../coordinator/screens/coordinator_workspace_screen.dart';
import '../../core/config/demo_mode_config.dart';
import '../../core/services/account_manager_service.dart';
import '../../core/services/bootstrap_context_service.dart';
import '../../core/services/demo_data_seed_service.dart';
import '../../core/services/session_lifecycle_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/screens/kingdom_owner_dashboard_screen.dart';
import '../../war/screens/assistant_war_matrix_screen.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../main_navigation_shell.dart';
import '../../owner/screens/owner_dashboard_screen.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../screens/demo_role_selector_screen.dart';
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
  final bool? demoModeOverride;

  const AuthGate({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.demoModeOverride,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  /// بوابة معاينة محلية للتطوير فقط (معطلة افتراضياً في أي بناء إنتاجي)
  static const bool _isLocalDevPreview = bool.fromEnvironment(
    'LOCAL_DEV_PREVIEW',
    defaultValue: false,
  );

  bool get _isDemoMode => widget.demoModeOverride ?? DemoModeConfig.isEnabled;

  bool _isInitializing = true;
  bool _hasTimedOut = false;
  String? _initError;
  Timer? _timeoutTimer;
  AppRole _previewRole = AppRole.player;
  AppRole? _demoSelectedRole;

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
    if (_isDemoMode) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _hasTimedOut = false;
          _initError = null;
        });
      }
      return;
    }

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
        // جلب سياق البدء المجمع لمرة واحدة (Lazy Loading & Deduplication)
        await BootstrapContextService.instance.getBootstrapContext();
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
    if (_isDemoMode) {
      return _buildDemoModeFlow(context);
    }

    return ValueListenableBuilder<UserSessionState>(
      valueListenable: SupabaseAuthService.instance.sessionNotifier,
      builder: (context, session, _) {
        // إذا كنا ما زلنا في مرحلة الاستعادة المبدئية
        if (_isInitializing) {
          return _buildStartupSplash(context);
        }

        // إذا حدث خطأ استثنائي أثناء بدء التشغيل (الحالة الخامسة)
        if (_initError != null &&
            !session.isAuthenticated &&
            !_isLocalDevPreview) {
          return _buildStartupErrorScreen(context);
        }

        // الحالة الثانية: توجد جلسة صالحة ومفعلة -> توجيه كل دور لواجهته الحاكمة دون خلط
        if (session.isAuthenticated &&
            session.accountStatus == AccountStatus.active) {
          return _buildScreenForRole(context, session.primaryRole, session);
        }

        // وضع المعاينة المحلية للتطوير فقط (لا يعطّل RLS ولا يكشف بيانات سحابية)
        if (_isLocalDevPreview) {
          return _buildLocalPreviewShell(context, session);
        }

        // الحالة الأولى والثالثة والرابعة: لا توجد جلسة صالحة -> واجهة تسجيل الدخول واختيار الحسابات
        return SupabaseAuthScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        );
      },
    );
  }

  Widget _buildScreenForRole(
    BuildContext context,
    AppRole role,
    UserSessionState session,
  ) {
    switch (role) {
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
        // مساحة عمل المنسق الموحدة (لوحة القيادة، الحروب، الجيش والطلبات، الطاقم)
        return CoordinatorWorkspaceScreen(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        );
      case AppRole.player:
        // واجهة اللاعب الرئيسية الحاوية لملف القلعة والحاسبات والحروب
        return MainNavigationShell(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        );
      case AppRole.assistantCoordinator:
        return _buildAssistantCoordinatorGate(context, session);
      case AppRole.assistantKingdom:
        return _buildDeferredRoleScreen(context, session);
      case AppRole.temporaryPlayer:
      case AppRole.externalPlayer:
      case AppRole.temporaryExternal:
        // منع دخول الأدوار المؤقتة والخارجية غير المعتمدة في التشغيل الحالي
        return _buildDeferredRoleScreen(context, session);
    }
  }

  Future<void> _selectDemoRole(AppRole role, [int? number]) async {
    SessionLifecycleService.instance.cancelTimer();
    await DemoDataSeedService.ensureSeeded();
    final acc = DemoModeConfig.accountForRole(role);
    final player = role == AppRole.player
        ? await DemoDataSeedService.openPlayer(number ?? 1)
        : null;
    if (!mounted) return;
    setState(() => _demoSelectedRole = null);
    await SupabaseAuthService().applyDemoSession(
      UserSessionState(
        userId: player?.id ?? acc.userId,
        email: acc.email,
        displayName: player?.playerName ?? acc.displayName,
        primaryRole: role,
        isOwner: role == AppRole.owner,
        accountStatus: AccountStatus.active,
        rawRoles: [role.apiKey],
      ),
    );
    if (role != AppRole.owner) {
      await ActiveKingdomService.instance.setDemoKingdomContext(
        DemoModeConfig.demoKingdomNumber,
        role: role,
      );
    } else {
      ActiveKingdomService.instance.clear();
    }
    if (mounted) {
      setState(() {
        _demoSelectedRole = role;
      });
    }
  }

  Future<void> _logoutDemoMode() async {
    SessionLifecycleService.instance.cancelTimer();
    ActiveKingdomService.instance.clear();
    await SupabaseAuthService.instance.signOut();
    if (mounted) {
      setState(() {
        _demoSelectedRole = null;
      });
    }
  }

  Widget _buildDemoModeFlow(BuildContext context) {
    return ValueListenableBuilder<UserSessionState>(
      valueListenable: SupabaseAuthService.instance.sessionNotifier,
      builder: (context, session, _) {
        final selected = _demoSelectedRole ??
            (session.isAuthenticated ? session.primaryRole : null);
        if (selected == null || !session.isAuthenticated) {
          return SupabaseAuthScreen(
            onToggleTheme: widget.onToggleTheme,
            isDarkMode: widget.isDarkMode,
            onDemoRoleSelected: (role) => _selectDemoRole(role),
          );
        }

        // واجهة اللاعب نظيفة تماماً من الشريط الأزرق العلوي وفق القرارات المعتمدة؛
        // تبديل الأدوار متاح من شاشة الإعدادات أو مسار المعاينة المستقل.
        if (selected == AppRole.player) {
          return KeyedSubtree(
            key: ValueKey(session.userId),
            child: _buildScreenForRole(context, selected, session),
          );
        }

        return Column(
          children: [
            Material(
              key: const Key('demo_mode_banner'),
              color: AppColors.lightPrimary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      if (selected == AppRole.player)
                        IconButton(
                          tooltip: 'مشاركة البيانات',
                          constraints: const BoxConstraints.tightFor(
                            width: 30,
                            height: 30,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.share_outlined,
                            color: Colors.white,
                            size: 16,
                          ),
                          onPressed: () async {
                            final fields =
                                await DemoDataSeedService.sharedFields(
                                  session.userId,
                                );
                            if (!context.mounted) return;
                            final ok = await showModalBottomSheet<bool>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (ctx) => StatefulBuilder(
                                builder: (ctx, refresh) => FractionallySizedBox(
                                  heightFactor: .85,
                                  child: Column(
                                    children: [
                                      const ListTile(
                                        title: Text(
                                          'مشاركة البيانات مع المنسق',
                                        ),
                                        subtitle: Text(
                                          'قراءة فقط • أزل التحديد واسحب الإذن بالحفظ',
                                        ),
                                      ),
                                      Expanded(
                                        child: ListView(
                                          children: [
                                            for (final f
                                                in DemoDataSeedService
                                                    .shareLabels
                                                    .entries)
                                              CheckboxListTile(
                                                dense: true,
                                                title: Text(f.value),
                                                value: fields.contains(f.key),
                                                onChanged: (v) => refresh(() {
                                                  if (v == true) {
                                                    fields.add(f.key);
                                                  } else {
                                                    fields.remove(f.key);
                                                  }
                                                }),
                                              ),
                                          ],
                                        ),
                                      ),
                                      SafeArea(
                                        child: FilledButton.icon(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          icon: const Icon(Icons.check),
                                          label: const Text('حفظ الصلاحيات'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                            if (ok == true && context.mounted) {
                              await DemoDataSeedService.saveFields(
                                session.userId,
                                fields,
                              );
                            }
                          },
                        ),
                      IconButton(
                        tooltip: 'اختيار لاعب',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                        icon: const Icon(
                          Icons.people_outline,
                          size: 18,
                          color: Colors.white,
                        ),
                        onPressed: () async {
                          final number = await chooseDemoPlayer(context);
                          if (number != null && mounted) {
                            await _selectDemoRole(AppRole.player, number);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          selected == AppRole.player
                              ? (session.displayName ?? selected.titleArabic)
                              : 'محلي • ${selected.titleArabic}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PopupMenuButton<AppRole>(
                        key: const Key('demo_role_switcher'),
                        tooltip: 'تبديل الدور',
                        onSelected: _selectDemoRole,
                        itemBuilder: (_) => DemoRoleSelectorScreen.demoRoles
                            .map(
                              (item) => PopupMenuItem<AppRole>(
                                value: item.role,
                                child: Text(item.title),
                              ),
                            )
                            .toList(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lightPrimaryActive,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white54,
                              width: 0.8,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_horiz,
                                size: 14,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'تبديل الدور',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        key: const Key('demo_back_to_roles_btn'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          setState(() {
                            _demoSelectedRole = null;
                          });
                        },
                        child: const Text(
                          'شاشة الأدوار',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        key: const Key('demo_logout_btn'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _logoutDemoMode,
                        child: const Text(
                          'خروج',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: KeyedSubtree(
                key: ValueKey(session.userId),
                child: _buildScreenForRole(context, selected, session),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLocalPreviewShell(
    BuildContext context,
    UserSessionState session,
  ) {
    const previewRoles = <({AppRole role, String label})>[
      (role: AppRole.player, label: 'اللاعب'),
      (role: AppRole.coordinator, label: 'المنسق'),
      (role: AppRole.assistantCoordinator, label: 'مساعد المنسق'),
      (role: AppRole.kingdomOwner, label: 'قائد المملكة'),
      (role: AppRole.owner, label: 'المالك'),
    ];

    return Column(
      children: [
        Material(
          color: AppColors.lightPrimary,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.visibility_outlined,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'معاينة محلية:',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: previewRoles.map((entry) {
                          final selected = _previewRole == entry.role;
                          return Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              label: Text(entry.label),
                              selected: selected,
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? AppColors.lightPrimary
                                    : Colors.white,
                              ),
                              backgroundColor: AppColors.lightPrimaryActive,
                              selectedColor: Colors.white,
                              side: const BorderSide(
                                color: Colors.white54,
                                width: 0.8,
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _previewRole = entry.role;
                                });
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: _buildScreenForRole(context, _previewRole, session)),
      ],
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
                    color: AppColors.statusWarning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.statusWarning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'استغرقت عملية الاستعادة وقتاً غير متوقع',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.statusWarning,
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

  Widget _buildAssistantCoordinatorGate(
    BuildContext context,
    UserSessionState session,
  ) {
    final kingdomId = ActiveKingdomService.instance.activeKingdomId ?? '';
    return FutureBuilder<List<GrantedAssistantPermission>>(
      future: SupabaseAuthService.instance.fetchAssistantPermissions(
        assistantUserId: session.userId,
        kingdomId: kingdomId,
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final fetchedPerms =
            (snapshot.data ?? const <GrantedAssistantPermission>[])
                .where((p) => !p.isExpired)
                .toList();
        final activePerms = fetchedPerms.isNotEmpty
            ? fetchedPerms
            : ((_isLocalDevPreview || _isDemoMode)
                  ? <GrantedAssistantPermission>[
                      GrantedAssistantPermission(
                        permission: AssistantPermission.viewPlayerProfiles,
                        isGranted: true,
                        grantedAt: DateTime.now(),
                      ),
                      GrantedAssistantPermission(
                        permission: AssistantPermission.editWarMatrix,
                        isGranted: true,
                        grantedAt: DateTime.now(),
                      ),
                      GrantedAssistantPermission(
                        permission: AssistantPermission.reviewAndApprove,
                        isGranted: true,
                        grantedAt: DateTime.now(),
                      ),
                      GrantedAssistantPermission(
                        permission: AssistantPermission.openCloseIntervals,
                        isGranted: true,
                        grantedAt: DateTime.now(),
                      ),
                    ]
                  : const <GrantedAssistantPermission>[]);
        if (activePerms.isNotEmpty) {
          return AssistantWarMatrixScreen(
            onToggleTheme: widget.onToggleTheme,
            isDarkMode: widget.isDarkMode,
            overrideGrantedPermissions: activePerms,
          );
        }

        final isDark = widget.isDarkMode;
        final bg = isDark
            ? AppColors.darkBackground
            : AppColors.lightBackground;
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
                          color: AppColors.primaryBronze.withValues(
                            alpha: 0.15,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.shield_outlined,
                          size: 34,
                          color: AppColors.primaryBronze,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'لا توجد صلاحيات مساعد نشطة حالياً',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'حسابك مسجل بدور مساعد المنسق، ولا توجد حالياً صلاحيات مفوضة سارية المفعول لك في هذه المملكة أو قد انتهت مدتها.\n'
                        'يمكنك التواصل مع المنسق أو مالك المملكة لتفعيل الصلاحيات المطلوبة.',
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
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => setState(() {}),
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('تحديث الصلاحيات'),
                          ),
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
      },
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
                    'هذا الدور قيد التفعيل المرحلي ويخضع لضوابط مشاركة وصلاحيات مركزية.\n'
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
