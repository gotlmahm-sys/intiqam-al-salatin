import '../../core/config/demo_mode_config.dart';
import '../../core/services/demo_data_seed_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/account_manager_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../coordinator/screens/coordinator_workspace_screen.dart';
import '../../kingdom/models/kingdom_models.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../main_navigation_shell.dart';
import '../../owner/screens/owner_dashboard_screen.dart';
import '../../profile/screens/player_profile_screen.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/screens/assistant_war_matrix_screen.dart';
import '../services/hierarchical_invite_service.dart';
import '../services/kingdom_approval_service.dart';
import '../services/login_rate_limiter_service.dart';

/// شاشة تسجيل الدخول وإدارة جلسة Supabase Auth
/// تدعم:
/// 1. تسجيل الدخول بالبريد وكلمة المرور
/// 2. تسجيل الدخول بالبريد وكلمة المرور فقط (لا تسجيل اجتماعي/OTP)
/// 3. استعراض والتبديل بين الحسابات المحفوظة على الجهاز محلياً
/// 4. إنشاء حساب جديد بكود دعوة صالح فقط (لا تسجيل مفتوح)
/// 5. وضع التجربة المحلية الآمن عند غياب المفاتيح السحابية
/// 6. حراسة حالة الحساب والصلاحيات وفق مواصفات المشروع
class SupabaseAuthScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final Future<void> Function(AppRole role)? onDemoRoleSelected;

  const SupabaseAuthScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.onDemoRoleSelected,
  });

  @override
  State<SupabaseAuthScreen> createState() => _SupabaseAuthScreenState();
}

class _SupabaseAuthScreenState extends State<SupabaseAuthScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final SupabaseAuthService _authService = SupabaseAuthService.instance;
  final AccountManagerService _accountManager = AccountManagerService.instance;
  final KingdomApprovalService _approvalService = KingdomApprovalService();

  final _signInEmailController = TextEditingController();
  final _signInPasswordController = TextEditingController();

  final _signUpEmailController = TextEditingController();
  final _signUpPasswordController = TextEditingController();
  final _signUpNameController = TextEditingController();
  final _signUpGameUidController = TextEditingController();

  final _inviteCodeController = TextEditingController();

  // حقول طلب اعتماد صاحب مملكة
  bool _isKingdomOwnerRequest = false;
  final _kingdomNumberController = TextEditingController();
  final _kingdomNameController = TextEditingController();
  final _kingdomLineController = TextEditingController();
  final _kingdomWhatsappController = TextEditingController();
  final _kingdomQrController = TextEditingController();
  final _kingdomNotesController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  UserSessionState? _sessionState;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _checkCurrentSession();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _signInEmailController.dispose();
    _signInPasswordController.dispose();
    _signUpEmailController.dispose();
    _signUpPasswordController.dispose();
    _signUpNameController.dispose();
    _signUpGameUidController.dispose();
    _inviteCodeController.dispose();
    _kingdomNumberController.dispose();
    _kingdomNameController.dispose();
    _kingdomLineController.dispose();
    _kingdomWhatsappController.dispose();
    _kingdomQrController.dispose();
    _kingdomNotesController.dispose();
    super.dispose();
  }

  Future<void> _checkCurrentSession() async {
    final session = _authService.currentSession;
    if (session.isAuthenticated) {
      setState(() => _sessionState = session);
      return;
    }

    final user = _authService.currentAuthUser;
    if (user != null && user.email != null) {
      setState(() => _isLoading = true);
      try {
        final state = await _authService.fetchUserSession(user.id, user.email!);
        setState(() => _sessionState = state);
      } catch (e) {
        debugPrint('Error restoring session: $e');
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleSignIn() async {
    final email = _signInEmailController.text.trim();
    final password = _signInPasswordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(
        () => _errorMessage = 'يرجى إدخال البريد الإلكتروني وكلمة المرور',
      );
      return;
    }

    // فحص حد المحاولات من الخادم + المحلي (تقييد تدريجي بعد 10 محاولات فاشلة)
    final rateLimiter = await LoginRateLimiterService.create();
    final status = await rateLimiter.checkServerRateLimit(email);
    if (!status.isAllowed) {
      setState(() {
        _errorMessage = status.message;
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final state = await _authService.signInWithPassword(
        email: email,
        password: password,
      );
      await _accountManager.saveAccount(
        state,
        provider: AuthProviderType.emailPassword,
      );
      await rateLimiter.recordServerAttempt(email, isSuccess: true);
      setState(() {
        _sessionState = state;
        _successMessage = 'تم تسجيل الدخول بنجاح';
      });
    } catch (e) {
      final updatedLimit = await rateLimiter.recordServerAttempt(
        email,
        isSuccess: false,
      );
      setState(() {
        _errorMessage = !updatedLimit.isAllowed && updatedLimit.message != null
            ? updatedLimit.message
            : e.toString().replaceAll('Exception:', '').trim();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSignUp() async {
    final email = _signUpEmailController.text.trim();
    final password = _signUpPasswordController.text;
    final name = _signUpNameController.text.trim();
    final inviteCode = _inviteCodeController.text.trim();

    if (email.isEmpty || password.isEmpty || inviteCode.isEmpty) {
      setState(
        () => _errorMessage =
            'يرجى إدخال البريد وكلمة المرور وكود الدعوة الصالح',
      );
      return;
    }

    if (password.length < 6) {
      setState(() => _errorMessage = 'كلمة المرور يجب أن لا تقل عن 6 أحرف');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final regRes = await _authService.registerWithInvitationCode(
        rawCode: inviteCode,
        email: email,
        password: password,
        displayName: name.isNotEmpty ? name : null,
        inGameUid: _signUpGameUidController.text.trim().isEmpty
            ? null
            : _signUpGameUidController.text.trim(),
      );
      if (!regRes.success) {
        throw Exception(
          regRes.errorMessage ?? 'تعذر إتمام التسجيل برمز الدعوة.',
        );
      }
      final activeState = _authService.currentSession;
      await _accountManager.saveAccount(
        activeState,
        provider: AuthProviderType.emailPassword,
      );
      setState(() {
        _sessionState = activeState;
        _successMessage =
            'تم إنشاء الحساب وتفعيل الدور (${regRes.role ?? activeState.primaryRole.apiKey}) بنجاح!';
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception:', '').trim();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSignOut() async {
    setState(() => _isLoading = true);
    try {
      await _accountManager.signOutCurrentAccount();
      setState(() {
        _sessionState = null;
        _successMessage = 'تم تسجيل الخروج بنجاح';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleRedeemInvitation() async {
    final code = _inviteCodeController.text.trim();
    if (code.isEmpty) {
      setState(() => _errorMessage = 'يرجى إدخال رمز الدعوة أو الربط');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      if (code.length >= 32) {
        final verified = await HierarchicalInviteService.instance
            .verifyInvitationToken(code);
        if (!verified.valid) {
          setState(() {
            _errorMessage = verified.errorMessage ?? 'رمز الدعوة غير صالح أو منتهٍ';
          });
          return;
        }
        setState(() {
          _successMessage =
              'تم التحقق من رمز الدعوة (${verified.kingdomName ?? 'المملكة ${verified.kingdomNumber ?? ''}'}) — يرجى إكمال التسجيل أو الدخول.';
        });
        return;
      }
      final result = await _authService.redeemInvitationCode(code);
      if (result.success) {
        _inviteCodeController.clear();
        setState(() {
          _successMessage = 'تم قبول الرمز وتفعيل صلاحيات الحساب بنجاح!';
        });
        await _checkCurrentSession();
      } else {
        setState(() {
          _errorMessage = result.errorMessage ?? 'فشل استهلاك الرمز';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception:', '').trim();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToMainApp() {
    if (_sessionState?.accountStatus != AccountStatus.active) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'الحساب غير معتمد بعد. لا يمكن الدخول إلى واجهة اللعبة حتى اكتمال الاعتماد الرسمي.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MainNavigationShell(
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        title: const Text('المصادقة والحساب السحابي'),
        actions: [
          IconButton(
            tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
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
            constraints: const BoxConstraints(maxWidth: 580),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              children: [
                // بطاقة مؤشر اتصال المشروع المستهدف
                _buildProjectTargetCard(cardBg, borderColor, textMuted),
                const SizedBox(height: 16),

                // رسائل التنبيه أو الخطأ
                if (_errorMessage != null)
                  _buildStatusBanner(
                    _errorMessage!,
                    AppColors.statusDanger,
                    Icons.error_outline,
                  ),
                if (_successMessage != null)
                  _buildStatusBanner(
                    _successMessage!,
                    AppColors.statusSuccess,
                    Icons.check_circle_outline,
                  ),

                // في حال وجود جلسة مسجلة
                if (_sessionState != null && _sessionState!.userId.isNotEmpty)
                  _buildActiveSessionView(cardBg, borderColor, textMuted)
                else
                  _buildAuthForm(cardBg, borderColor, textMuted),
                const SizedBox(height: 16),

                // قسم الحسابات المحفوظة على هذا الجهاز (أسفل أزرار الدخول لمنع التكدس)
                if (_accountManager.savedAccounts.isNotEmpty) ...[
                  _buildSavedAccountsCard(cardBg, borderColor, textMuted),
                  const SizedBox(height: 16),
                ],

                // أزرار الدخول التجريبي المباشر للأدوار الخمسة دون بريد أو كلمة مرور
                _buildDemoQuickLoginSection(cardBg, borderColor, textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProjectTargetCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final isDemo = DemoModeConfig.isEnabled;
    final isConfigured = !isDemo && SupabaseConfig.isConfigured;
    final statusText = isDemo
        ? 'وضع المعاينة المحلية'
        : (isConfigured ? 'متصل' : 'وضع محلي');
    final statusDesc = isDemo
        ? 'وضع المعاينة المحلية نشط — الاتصال الفعلي بـ Supabase معطل تماماً.'
        : (isConfigured
              ? 'الاتصال السحابي مهيأ وجاهز للمزامنة.'
              : 'التطبيق يعمل حالياً في الوضع المحلي دون ربط سحابي.');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDemo
              ? AppColors.lightPrimary.withValues(alpha: 0.45)
              : (isConfigured
                    ? AppColors.statusSuccess.withValues(alpha: 0.5)
                    : AppColors.primaryBronze.withValues(alpha: 0.4)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDemo
                    ? Icons.science_outlined
                    : (isConfigured
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_outlined),
                color: isDemo
                    ? AppColors.lightPrimary
                    : (isConfigured
                          ? AppColors.statusSuccess
                          : AppColors.primaryBronze),
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        const Text(
                          'حالة الخدمة السحابية:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          statusText,
                          key: const Key('auth_cloud_status_label'),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isDemo
                                ? AppColors.lightPrimary
                                : AppColors.primaryBronze,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusDesc,
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isConfigured || !kReleaseMode) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'يمكنك تفعيل وضع التطوير المحلي الآمن لفحص كافة الواجهات والأدوار:',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ),
                TextButton.icon(
                  onPressed: _showLocalDemoRolePicker,
                  icon: const Icon(Icons.developer_mode, size: 16),
                  label: const Text('تجربة محلية'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryBronze,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSavedAccountsCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final accounts = _accountManager.savedAccounts;
    return Container(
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
                Icons.devices,
                size: 18,
                color: AppColors.primaryBronze,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'الحسابات المحفوظة على هذا الجهاز',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                '${accounts.length} حساب',
                style: TextStyle(fontSize: 11, color: textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...accounts.map((acc) {
            final isCurrent = _sessionState?.userId == acc.userId;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isCurrent
                    ? AppColors.primaryBronze.withValues(alpha: 0.1)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isCurrent
                      ? AppColors.primaryBronze.withValues(alpha: 0.4)
                      : borderColor.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.primaryBronze.withValues(
                      alpha: 0.2,
                    ),
                    child: Text(
                      acc.displayName?.isNotEmpty == true
                          ? acc.displayName![0].toUpperCase()
                          : acc.email.isNotEmpty
                          ? acc.email[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryBronze,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          acc.displayName ?? acc.email,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${acc.primaryRole.titleArabic} • ${acc.authProvider.titleArabic}',
                          style: TextStyle(fontSize: 10, color: textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (!isCurrent)
                    TextButton(
                      onPressed: () async {
                        setState(() => _isLoading = true);
                        try {
                          await _accountManager.switchToAccount(acc.userId);
                          await _checkCurrentSession();
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      },
                      child: const Text('دخول', style: TextStyle(fontSize: 11)),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'النشط حالياً',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.statusSuccess,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    tooltip: 'إزالة من الجهاز',
                    onPressed: () async {
                      await _accountManager.removeAccount(acc.userId);
                      setState(() {});
                    },
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  void _showLocalDemoRolePicker() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اختيار دور للتجربة المحلية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'اختر دوراً لمحاكاة جلسة مصادقة محلية واستعراض واجهته وصلاحياته فورياً:',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            _buildRoleSelectionTile(
              title: 'مالك النظام',
              email: 'test.owner@kingdom999.test',
              role: AppRole.owner,
              isOwner: true,
              ctx: ctx,
            ),
            _buildRoleSelectionTile(
              title: 'صاحب المملكة',
              email: 'kingdom.owner@game.com',
              role: AppRole.kingdomOwner,
              isOwner: false,
              ctx: ctx,
            ),
            _buildRoleSelectionTile(
              title: 'منسق المملكة',
              email: 'coordinator@game.com',
              role: AppRole.coordinator,
              isOwner: false,
              ctx: ctx,
            ),
            _buildRoleSelectionTile(
              title: 'مساعد منسق',
              email: 'assistant@game.com',
              role: AppRole.assistantCoordinator,
              isOwner: false,
              ctx: ctx,
            ),
            _buildRoleSelectionTile(
              title: 'لاعب ميداني',
              email: 'player@game.com',
              role: AppRole.player,
              isOwner: false,
              ctx: ctx,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSelectionTile({
    required String title,
    required String email,
    required AppRole role,
    required bool isOwner,
    required BuildContext ctx,
  }) {
    return ListTile(
      dense: true,
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
      subtitle: Text(email, style: const TextStyle(fontSize: 11)),
      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
      onTap: () async {
        Navigator.of(ctx).pop();
        final mockSession = UserSessionState(
          userId: 'usr_local_${role.name}',
          email: email,
          displayName: title.split('(').first.trim(),
          accountStatus: AccountStatus.active,
          rawRoles: [role.name],
          primaryRole: role,
          isOwner: isOwner,
        );
        await _authService.switchSession(mockSession);
        await _accountManager.saveAccount(mockSession);
        // إضافة عضوية المملكة الافتراضية
        await ActiveKingdomService.instance.addMembership(
          userId: mockSession.userId,
          membership: KingdomMembership(
            id: 'mb-${mockSession.userId}-700',
            kingdomId: 'k-700',
            userId: mockSession.userId,
            kingdomNumber: 700,
            kingdomName: 'مملكة 700',
            roleInKingdom: role,
            joinedAt: DateTime.now().toUtc(),
          ),
        );
        await _checkCurrentSession();
      },
    );
  }

  Widget _buildStatusBanner(String text, Color color, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSessionView(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final isDark = widget.isDarkMode;
    final state = _sessionState!;
    final isOwner =
        state.isOwner && state.accountStatus == AccountStatus.active;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: isOwner
                    ? AppColors.primaryBronze.withValues(alpha: 0.2)
                    : AppColors.statusSuccess.withValues(alpha: 0.2),
                child: Icon(
                  isOwner ? Icons.admin_panel_settings : Icons.person,
                  color: isOwner
                      ? AppColors.primaryBronze
                      : AppColors.statusSuccess,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.displayName ??
                          (state.email.isNotEmpty
                              ? state.email
                              : state.phoneNumber ?? 'مستخدم معتمد'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      state.email.isNotEmpty
                          ? state.email
                          : (state.phoneNumber ?? ''),
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ),
              _buildStatusBadge(state.accountStatus),
            ],
          ),
          const Divider(height: 28),

          // تفاصيل الدور
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Text(
                'الدور المعتمد بالخادم:',
                style: TextStyle(fontSize: 13),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _formatRoleTitle(state.primaryRole),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // أزرار الدخول إلى اللعبة والواجهات المحمية - محجوبة قطعياً لحين اكتمال الاعتماد الرسمي (Default-Deny)
          if (state.accountStatus == AccountStatus.active) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('enter_main_app_btn'),
                onPressed: _navigateToMainApp,
                icon: const Icon(Icons.dashboard_outlined),
                label: const Text('الدخول إلى التطبيق الرئيسي'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildRoleDashboardActionCard(state, isDark, textMuted),
          ],

          if (state.accountStatus == AccountStatus.pendingApproval) ...[
            const SizedBox(height: 12),
            _buildPendingApprovalSection(state, textMuted),
          ],

          if (state.accountStatus == AccountStatus.suspended) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.redAccent, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.block, color: Colors.redAccent, size: 22),
                      SizedBox(width: 8),
                      Text(
                        'الحساب معطل بقرار إداري',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'تم تعليق هذا الحساب من قِبل مالك النظام. الوصول إلى كافة واجهات وبيانات اللعبة محجوب بالكامل.',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showChangePasswordDialog,
                  icon: const Icon(Icons.password, size: 16),
                  label: const Text('تغيير كلمة المرور'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showManageProvidersDialog,
                  icon: const Icon(Icons.link, size: 16),
                  label: const Text('ربط الهويات'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isLoading ? null : _handleSignOut,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('تسجيل الخروج'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.statusDanger,
                side: const BorderSide(color: AppColors.statusDanger),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showChangePasswordDialog() {
    final oldController = TextEditingController();
    final newController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تغيير كلمة المرور'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: oldController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور الحالية',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: newController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور الجديدة (6 أحرف فأكثر)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (newController.text.length < 6) return;
              Navigator.of(ctx).pop();
              try {
                await _authService.changePassword(
                  oldPassword: oldController.text,
                  newPassword: newController.text,
                );
                setState(() => _successMessage = 'تم تغيير كلمة المرور بنجاح');
              } catch (e) {
                setState(() => _errorMessage = e.toString());
              }
            },
            child: const Text('تحديث'),
          ),
        ],
      ),
    );
  }

  void _showManageProvidersDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إدارة الهويات وربط الحسابات'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'الهويات ووسائل الدخول المرتبطة بحسابك الحالي لمنع فقدان الحساب:',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            ListTile(
              dense: true,
              leading: const Icon(Icons.email, color: AppColors.primaryBronze),
              title: const Text('البريد الإلكتروني'),
              subtitle: Text(
                _sessionState?.email.isNotEmpty == true
                    ? _sessionState!.email
                    : 'غير مرتبط',
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.g_mobiledata, color: Colors.blue),
              title: const Text('حساب Google'),
              trailing: ElevatedButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await _authService.signInWithGoogle();
                  await _checkCurrentSession();
                },
                child: const Text('ربط', style: TextStyle(fontSize: 11)),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.apple, color: Colors.grey),
              title: const Text('حساب Apple'),
              trailing: ElevatedButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await _authService.signInWithApple();
                  await _checkCurrentSession();
                },
                child: const Text('ربط', style: TextStyle(fontSize: 11)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(AccountStatus status) {
    Color bg;
    Color fg;
    String text;

    switch (status) {
      case AccountStatus.active:
        bg = AppColors.statusSuccess.withValues(alpha: 0.15);
        fg = AppColors.statusSuccess;
        text = 'نشط ومفعل';
        break;
      case AccountStatus.pendingApproval:
        bg = AppColors.statusWarning.withValues(alpha: 0.15);
        fg = AppColors.statusWarning;
        text = 'قيد الاعتماد';
        break;
      case AccountStatus.suspended:
        bg = AppColors.statusDanger.withValues(alpha: 0.15);
        fg = AppColors.statusDanger;
        text = 'معطل';
        break;
      case AccountStatus.unknown:
        bg = Colors.grey.withValues(alpha: 0.15);
        fg = Colors.grey;
        text = 'غير محدد';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  String _formatRoleTitle(AppRole role) {
    return role.titleArabic;
  }

  Widget _buildRoleDashboardActionCard(
    UserSessionState state,
    bool isDark,
    Color textMuted,
  ) {
    final role = state.primaryRole;
    final String dashboardTitle;
    final String dashboardDesc;
    final IconData dashboardIcon;
    final VoidCallback onOpenDashboard;

    switch (role) {
      case AppRole.owner:
        dashboardTitle = 'لوحة الإدارة العامة والرقابة (Owner Dashboard)';
        dashboardDesc = 'إدارة الصلاحيات العامة، مراجعة طلبات الممالك، والأكواد، وسجلات تدقيق النظام.';
        dashboardIcon = Icons.admin_panel_settings;
        onOpenDashboard = () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OwnerDashboardScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        };
        break;

      case AppRole.kingdomOwner:
      case AppRole.coordinator:
        dashboardTitle = 'مساحة عمل المنسق (Coordinator Workspace)';
        dashboardDesc = 'متابعة بيانات لاعبي المملكة، إدارة الحروب، الجداول الديناميكية، وطلبات البيانات.';
        dashboardIcon = Icons.military_tech;
        onOpenDashboard = () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CoordinatorWorkspaceScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        };
        break;

      case AppRole.assistantCoordinator:
      case AppRole.assistantKingdom:
        dashboardTitle = 'لوحة مصفوفة الحرب للمساعد (Assistant War Matrix)';
        dashboardDesc = 'مصفوفة المشاركين، تدقيق اللقطات، والخصوم وفق الصلاحيات المفوضة للمساعد.';
        dashboardIcon = Icons.assignment_turned_in_outlined;
        onOpenDashboard = () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AssistantWarMatrixScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        };
        break;

      case AppRole.player:
      case AppRole.temporaryPlayer:
      case AppRole.externalPlayer:
      case AppRole.temporaryExternal:
        dashboardTitle = 'واجهة اللاعب والقلعة والمخزون (Player Hub)';
        dashboardDesc = 'بيانات القلعة، المخزون، الموارد السبعة، التسريعات، قوالب الحسابات، وإدارة الخصوصية.';
        dashboardIcon = Icons.castle_outlined;
        onOpenDashboard = () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PlayerProfileScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        };
        break;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B2333) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(dashboardIcon, color: AppColors.primaryBronze, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  dashboardTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            dashboardDesc,
            style: TextStyle(fontSize: 12, color: textMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('open_role_dashboard_btn'),
              onPressed: state.accountStatus == AccountStatus.active
                  ? onOpenDashboard
                  : null,
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('الدخول إلى واجهة دورك المخصصة'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingApprovalSection(UserSessionState state, Color textMuted) {
    final bool isKingdomOwnerPending =
        state.primaryRole == AppRole.kingdomOwner ||
        _approvalService.hasPendingKingdomOwnerRequest(state.userId);

    if (isKingdomOwnerPending) {
      final pendingReq = _approvalService.getPendingKingdomOwnerRequest(
        state.userId,
      );
      final kdNum = pendingReq?.kingdomId ?? 'المطلوبة';
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.statusWarning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.statusWarning, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.hourglass_top,
                  color: AppColors.statusWarning,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'طلب اعتماد صاحب المملكة قيد المراجعة',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.statusWarning,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.statusWarning.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'المملكة #$kdNum',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.statusWarning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'تم حفظ طلبك بنجاح وهو بانتظار مراجعة واعتماد مالك النظام (Owner). لا يمكنك إدارة المملكة أو الوصول إلى بيانات اللاعبين لحين صدور قرار الاعتماد الرسمي.',
              style: TextStyle(fontSize: 12, color: textMuted, height: 1.4),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('refresh_approval_status_btn'),
                onPressed: _isLoading ? null : _checkCurrentSession,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('تحديث حالة الاعتماد من السحابة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // للمستخدمين / اللاعبين العاديين بانتظار رمز الربط (Decision Q-27)
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryBronze.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.vpn_key_outlined,
                color: AppColors.primaryBronze,
                size: 22,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'الحساب بانتظار الاعتماد',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'وفق السياسة المعتمدة (Q-27)، التسجيل بالبريد وحده لا يمنح عضوية نشطة. يرجى إدخال رمز الدعوة أو الربط السريع الصادر من منسق أو صاحب المملكة لتفعيل الحساب فورياً:',
            style: TextStyle(fontSize: 12, color: textMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('redeem_code_field'),
                  controller: _inviteCodeController,
                  decoration: const InputDecoration(
                    labelText: 'رمز الدعوة أو الربط السريع',
                    hintText: 'مثال: 8 أحرف أو 6 أرقام',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                key: const Key('redeem_code_btn'),
                onPressed: _isLoading ? null : _handleRedeemInvitation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.statusSuccess,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
                child: const Text('تفعيل'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _isLoading ? null : _checkCurrentSession,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text(
                'تحقق من الاعتماد اليدوي',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthForm(Color cardBg, Color borderColor, Color textMuted) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          TabBar(
            controller: _tabController,
            labelColor: AppColors.primaryBronze,
            indicatorColor: AppColors.primaryBronze,
            tabs: const [
              Tab(text: 'تسجيل الدخول'),
              Tab(text: 'إنشاء حساب جديد'),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                return _tabController.index == 0
                    ? _buildSignInTab(textMuted)
                    : _buildSignUpTab(textMuted);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignInTab(Color textMuted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _signInEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'البريد الإلكتروني',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _signInPasswordController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'كلمة المرور',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          key: const Key('sign_in_submit_btn'),
          onPressed: _isLoading ? null : _handleSignIn,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBronze,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  'تسجيل الدخول',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: _isLoading
                ? null
                : () async {
                    final email = _signInEmailController.text.trim();
                    if (email.isEmpty) {
                      setState(
                        () => _errorMessage =
                            'يرجى إدخال البريد الإلكتروني لإرسال رابط الاستعادة',
                      );
                      return;
                    }
                    setState(() {
                      _isLoading = true;
                      _errorMessage = null;
                      _successMessage = null;
                    });
                    try {
                      await _authService.sendPasswordResetEmail(email);
                      if (!mounted) return;
                      // رسالة موحدة تمنع كشف وجود الحساب من عدمه
                      setState(
                        () => _successMessage =
                            'إذا كان البريد الإلكتروني مسجلاً لدينا، فسيتم إرسال رابط إعادة تعيين كلمة المرور إليه.',
                      );
                    } catch (e) {
                      if (!mounted) return;
                      setState(
                        () => _errorMessage = e
                            .toString()
                            .replaceAll('Exception:', '')
                            .trim(),
                      );
                    } finally {
                      if (mounted) setState(() => _isLoading = false);
                    }
                  },
            child: const Text('نسيت كلمة المرور؟'),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isLoading
                    ? null
                    : () async {
                        setState(() {
                          _isLoading = true;
                          _errorMessage = null;
                        });
                        try {
                          await _authService.signInWithGoogle();
                        } catch (e) {
                          if (!mounted) return;
                          setState(
                            () => _errorMessage = e
                                .toString()
                                .replaceAll('Exception:', '')
                                .trim(),
                          );
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      },
                icon: const Icon(Icons.g_mobiledata, size: 22),
                label: const Text('Google', style: TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isLoading
                    ? null
                    : () async {
                        setState(() {
                          _isLoading = true;
                          _errorMessage = null;
                        });
                        try {
                          await _authService.signInWithApple();
                        } catch (e) {
                          if (!mounted) return;
                          setState(
                            () => _errorMessage = e
                                .toString()
                                .replaceAll('Exception:', '')
                                .trim(),
                          );
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      },
                icon: const Icon(Icons.apple, size: 18),
                label: const Text('Apple', style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ignore: unused_element
  void _showPhoneOtpDialog() {
    final phoneController = TextEditingController();
    final otpController = TextEditingController();
    bool codeSent = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('الدخول برقم الهاتف ورمز التحقق'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'أدخل رقم هاتفك الدولي للتحقق دون إنشاء بريد وهمي:',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneController,
                  enabled: !codeSent,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم الهاتف الدولي (مثال: +966...)',
                    prefixIcon: Icon(Icons.phone),
                  ),
                ),
                if (codeSent) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: otpController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'رمز التحقق المؤقت',
                      prefixIcon: Icon(Icons.security),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إلغاء'),
              ),
              if (!codeSent)
                ElevatedButton(
                  onPressed: () async {
                    final p = phoneController.text.trim();
                    if (p.isEmpty) return;
                    setDialogState(() => codeSent = true);
                    await _authService.signInWithPhoneOtp(p);
                  },
                  child: const Text('إرسال الرمز'),
                )
              else
                ElevatedButton(
                  onPressed: () async {
                    final p = phoneController.text.trim();
                    final c = otpController.text.trim();
                    if (c.isEmpty) return;
                    Navigator.of(ctx).pop();
                    try {
                      final res = await _authService.verifyPhoneOtp(
                        phone: p,
                        token: c,
                      );
                      await _accountManager.saveAccount(
                        res,
                        provider: AuthProviderType.phone,
                      );
                      setState(() {
                        _sessionState = res;
                        _successMessage = 'تم تسجيل الدخول برقم الهاتف بنجاح!';
                      });
                    } catch (e) {
                      setState(() => _errorMessage = e.toString());
                    }
                  },
                  child: const Text('تأكيد الدخول'),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSignUpTab(Color textMuted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _signUpNameController,
          decoration: InputDecoration(
            labelText: 'الاسم المعروض (اختياري)',
            prefixIcon: const Icon(Icons.badge_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _signUpEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'البريد الإلكتروني',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _signUpPasswordController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'كلمة المرور (6 أحرف على الأقل)',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _inviteCodeController,
          decoration: InputDecoration(
            labelText: 'كود الدعوة (مطلوب)',
            hintText: 'أدخل الكود الصالح الذي استلمته من Owner أو قائد المملكة',
            prefixIcon: const Icon(Icons.vpn_key_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _signUpGameUidController,
          decoration: InputDecoration(
            labelText: 'Game UID (اختياري، مطلوب لقائد المملكة/المساعد)',
            hintText: 'UID في اللعبة',
            prefixIcon: const Icon(Icons.badge_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'إنشاء حساب جديد يتطلب اعتماد المنسق أو إدخال كود دعوة صالح. لا يوجد تسجيل مفتوح.',
          style: TextStyle(fontSize: 11, color: textMuted),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleSignUp,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBronze,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  'إنشاء حساب بكود الدعوة',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildLegacySignUpTab(Color textMuted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _signUpNameController,
          decoration: InputDecoration(
            labelText: 'الاسم المعروض (اختياري)',
            prefixIcon: const Icon(Icons.badge_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _signUpEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'البريد الإلكتروني',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _signUpPasswordController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'كلمة المرور (6 أحرف على الأقل)',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'ملاحظة أمنية: إنشاء حساب جديد يتطلب اعتماد المنسق أو إدخال رمز دعوة صالح لمنح الأدوار.',
          style: TextStyle(fontSize: 11, color: textMuted),
        ),
        const SizedBox(height: 14),

        // اختيار مسار التسجيل: كود دعوة أو طلب اعتماد صاحب مملكة
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primaryBronze.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.primaryBronze.withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'نوع التسجيل والاعتماد:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () =>
                          setState(() => _isKingdomOwnerRequest = false),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: !_isKingdomOwnerRequest
                              ? AppColors.primaryBronze.withValues(alpha: 0.15)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: !_isKingdomOwnerRequest
                                ? AppColors.primaryBronze
                                : Colors.grey.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              !_isKingdomOwnerRequest
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 16,
                              color: !_isKingdomOwnerRequest
                                  ? AppColors.primaryBronze
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            const Flexible(
                              child: Text(
                                'رمز دعوة أو كود',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () =>
                          setState(() => _isKingdomOwnerRequest = true),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _isKingdomOwnerRequest
                              ? AppColors.primaryBronze.withValues(alpha: 0.15)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _isKingdomOwnerRequest
                                ? AppColors.primaryBronze
                                : Colors.grey.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isKingdomOwnerRequest
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 16,
                              color: _isKingdomOwnerRequest
                                  ? AppColors.primaryBronze
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            const Flexible(
                              child: Text(
                                'طلب اعتماد صاحب مملكة',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (!_isKingdomOwnerRequest) ...[
                const SizedBox(height: 4),
                TextField(
                  controller: _inviteCodeController,
                  decoration: InputDecoration(
                    labelText: 'رمز الدعوة أو الربط (اختياري)',
                    hintText: 'أدخل الرمز إن وجد لمنح الأدوار فوراً',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 6),
                TextField(
                  controller: _kingdomNumberController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'رقم المملكة المستهدفة (مطلوب)',
                    hintText: 'مثال: 700',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _kingdomNameController,
                  decoration: InputDecoration(
                    labelText: 'اسم المملكة أو التحالف (اختياري)',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _kingdomLineController,
                  decoration: InputDecoration(
                    labelText: 'معرف أو رابط LINE (اختياري)',
                    hintText: 'line.me/ti/p/... أو معرف الحساب',
                    prefixIcon: const Icon(Icons.chat_bubble_outline, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _kingdomWhatsappController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'رقم أو رابط WhatsApp للتواصل (اختياري)',
                    hintText: 'مثال: +966500000000',
                    prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _kingdomQrController,
                  decoration: InputDecoration(
                    labelText: 'رابط صورة رمز الاستجابة QR للتواصل (اختياري)',
                    hintText: 'رابط مباشر لصورة QR أو بطاقة الاتصال',
                    prefixIcon: const Icon(Icons.qr_code_2_outlined, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _kingdomNotesController,
                  maxLines: 2,
                  maxLength: 200,
                  decoration: InputDecoration(
                    labelText: 'ملاحظات التواصل للمالك (حد أقصى 200 حرف)',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    counterText: '${_kingdomNotesController.text.length}/200',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleSignUp,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBronze,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  _isKingdomOwnerRequest
                      ? 'إرسال طلب اعتماد صاحب المملكة'
                      : 'إنشاء حساب',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _loginAsDemoRole(AppRole role) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      if (widget.onDemoRoleSelected != null) {
        await widget.onDemoRoleSelected!(role);
        return;
      }
      await DemoDataSeedService.ensureSeeded();
      final acc = DemoModeConfig.accountForRole(role);
      final player = role == AppRole.player
          ? await DemoDataSeedService.openPlayer(1)
          : null;
      await _authService.applyDemoSession(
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
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildDemoQuickLoginSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    const roles = <({AppRole role, String label, IconData icon, Key key})>[
      (
        role: AppRole.owner,
        label: 'مالك النظام',
        icon: Icons.admin_panel_settings_outlined,
        key: Key('demo_login_owner_btn'),
      ),
      (
        role: AppRole.kingdomOwner,
        label: 'قائد المملكة',
        icon: Icons.castle_outlined,
        key: Key('demo_login_kingdom_owner_btn'),
      ),
      (
        role: AppRole.coordinator,
        label: 'المنسق',
        icon: Icons.military_tech_outlined,
        key: Key('demo_login_coordinator_btn'),
      ),
      (
        role: AppRole.assistantCoordinator,
        label: 'مساعد المنسق',
        icon: Icons.assignment_ind_outlined,
        key: Key('demo_login_assistant_btn'),
      ),
      (
        role: AppRole.player,
        label: 'اللاعب',
        icon: Icons.person_outline,
        key: Key('demo_login_player_btn'),
      ),
    ];

    return Container(
      key: const Key('demo_quick_login_section'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'الدخول التجريبي المباشر (وضع المعاينة المحلية)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'اختر أي دور لفتح واجهته مباشرة بالبيانات التجريبية المحلية دون بريد أو كلمة مرور:',
            style: TextStyle(fontSize: 11.5, color: textMuted),
          ),
          const SizedBox(height: 10),
          for (final item in roles)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton.icon(
                key: item.key,
                onPressed: _isLoading ? null : () => _loginAsDemoRole(item.role),
                icon: Icon(item.icon, size: 18, color: AppColors.lightPrimary),
                label: Text(
                  item.label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
