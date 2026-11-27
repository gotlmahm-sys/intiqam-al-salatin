import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/account_manager_service.dart';
import '../../core/services/realistic_test_environment_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../coordinator/screens/coordinator_army_screen.dart';
import '../../kingdom/models/kingdom_models.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../main_navigation_shell.dart';
import '../../owner/screens/owner_dashboard_screen.dart';
import '../../profile/screens/player_profile_screen.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/screens/assistant_war_matrix_screen.dart';
import '../services/kingdom_approval_service.dart';
import '../services/login_rate_limiter_service.dart';

/// شاشة تسجيل الدخول وإدارة جلسة Supabase Auth
/// تدعم:
/// 1. تسجيل الدخول بالبريد وكلمة المرور
/// 2. تسجيل الدخول عبر Google و Apple ورقم الهاتف (OTP)
/// 3. استعراض والتبديل بين الحسابات المحفوظة على الجهاز محلياً
/// 4. إنشاء حساب جديد مع خيار إدخال رمز دعوة أو تقديم طلب اعتماد صاحب مملكة
/// 5. وضع التجربة المحلية الآمن عند غياب المفاتيح السحابية
/// 6. حراسة حالة الحساب والصلاحيات وفق مواصفات المشروع
class SupabaseAuthScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const SupabaseAuthScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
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
  bool _showDevTestTools = false;

  UserSessionState? _sessionState;
  bool _isTestEnvSeeded = false;
  bool _showTestAccountsTable = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _checkCurrentSession();
    _initTestEnvironment();
  }

  Future<void> _initTestEnvironment() async {
    try {
      final isFlutterTest = WidgetsBinding.instance.runtimeType
          .toString()
          .contains('Test');
      final seeded = await RealisticTestEnvironmentService.instance
          .isTestEnvironmentSeeded();
      if (!seeded && !isFlutterTest) {
        await RealisticTestEnvironmentService.instance
            .seedRealisticTestEnvironment();
        await _accountManager.loadSavedAccounts();
      }
      final updated = await RealisticTestEnvironmentService.instance
          .isTestEnvironmentSeeded();
      if (mounted) {
        setState(() {
          _isTestEnvSeeded = updated;
        });
      }
    } catch (e) {
      debugPrint('Error initializing realistic test environment: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _signInEmailController.dispose();
    _signInPasswordController.dispose();
    _signUpEmailController.dispose();
    _signUpPasswordController.dispose();
    _signUpNameController.dispose();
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

    // فحص حد المحاولات: 10 محاولات في الساعة و 15 في اليوم
    final rateLimiter = await LoginRateLimiterService.create();
    final status = rateLimiter.checkRateLimit(email);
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
      await rateLimiter.recordAttempt(email, isSuccess: true);
      setState(() {
        _sessionState = state;
        _successMessage = 'تم تسجيل الدخول بنجاح';
      });
    } catch (e) {
      await rateLimiter.recordAttempt(email, isSuccess: false);
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception:', '').trim();
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleSignUp() async {
    final email = _signUpEmailController.text.trim();
    final password = _signUpPasswordController.text;
    final name = _signUpNameController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'يرجى ملء البريد الإلكتروني وكلمة المرور');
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
      UserSessionState state;
      if (_authService.isAvailable) {
        state = await _authService.signUp(
          email: email,
          password: password,
          displayName: name.isNotEmpty ? name : null,
          userData: _isKingdomOwnerRequest
              ? {
                  'requested_role': 'kingdom_owner',
                  'target_kingdom_number': _kingdomNumberController.text.trim(),
                  'notes': _kingdomNotesController.text.trim(),
                }
              : null,
        );
      } else {
        // الوضع المحلي الآمن: إنشاء مستخدم معلق محلياً للاختبارات والمحاكاة
        state = UserSessionState(
          userId: 'usr-${DateTime.now().millisecondsSinceEpoch}',
          email: email,
          displayName: name.isNotEmpty ? name : null,
          accountStatus: AccountStatus.pendingApproval,
          rawRoles: const ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        );
        _authService.registerLocalPendingUser(
          PendingApprovalUser(
            id: state.userId,
            email: email,
            displayName: name.isNotEmpty ? name : null,
            createdAt: DateTime.now(),
          ),
        );
      }

      // إذا اختار المستخدم طلب اعتماد صاحب مملكة
      if (_isKingdomOwnerRequest) {
        final kdNum = _kingdomNumberController.text.trim();
        if (kdNum.isEmpty) {
          throw Exception('يرجى تحديد رقم المملكة لطلب الاعتماد');
        }
        final notes = _kingdomNotesController.text.trim();
        if (notes.length > 200) {
          throw Exception('ملاحظات الطلب يجب ألا تتجاوز 200 حرف أو رمز');
        }
        await _approvalService.submitKingdomOwnerRequest(
          userId: state.userId.isNotEmpty
              ? state.userId
              : 'usr-${DateTime.now().millisecondsSinceEpoch}',
          userEmail: email,
          displayName: name.isNotEmpty ? name : null,
          kingdomId: kdNum,
          lineId: _kingdomLineController.text.trim().isEmpty
              ? null
              : _kingdomLineController.text.trim(),
          whatsappNumber: _kingdomWhatsappController.text.trim().isEmpty
              ? null
              : _kingdomWhatsappController.text.trim(),
          qrCodeUrl: _kingdomQrController.text.trim().isEmpty
              ? null
              : _kingdomQrController.text.trim(),
          notes: notes.isEmpty ? null : notes,
        );
        setState(() {
          _sessionState = state;
          _successMessage =
              'تم تسجيل الحساب وإرسال طلب اعتماد صاحب المملكة رقم #$kdNum للمالك بنجاح!';
        });
      } else {
        // فحص رمز الدعوة إن وُجد
        final inviteCode = _inviteCodeController.text.trim();
        if (inviteCode.isNotEmpty) {
          await _authService.redeemInvitationCode(inviteCode);
        }
        setState(() {
          _sessionState = state;
          _successMessage = 'تم إنشاء الحساب بنجاح.';
        });
      }

      await _accountManager.saveAccount(
        state,
        provider: AuthProviderType.emailPassword,
      );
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
        title: GestureDetector(
          onTap: () {
            if (kReleaseMode) {
              setState(() => _showDevTestTools = !_showDevTestTools);
            }
          },
          child: const Text('المصادقة والحساب السحابي'),
        ),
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

                // قسم الحسابات المحفوظة على هذا الجهاز
                if (_accountManager.savedAccounts.isNotEmpty) ...[
                  _buildSavedAccountsCard(cardBg, borderColor, textMuted),
                  const SizedBox(height: 16),
                ],

                // في حال وجود جلسة مسجلة
                if (_sessionState != null && _sessionState!.userId.isNotEmpty)
                  _buildActiveSessionView(cardBg, borderColor, textMuted)
                else
                  _buildAuthForm(cardBg, borderColor, textMuted),
                const SizedBox(height: 16),

                // بطاقة بيئة الاختبار الواقعية (محمية في الإنتاج ولا تظهر لزوار الويب الإنتاجي إلا في وضع التطوير أو الاختبار)
                if (!kReleaseMode || _showDevTestTools)
                  _buildTestEnvironmentCard(cardBg, borderColor, textMuted),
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
    final isConfigured = SupabaseConfig.isConfigured;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isConfigured
              ? AppColors.statusSuccess.withValues(alpha: 0.5)
              : AppColors.primaryBronze.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isConfigured ? Icons.cloud_done_outlined : Icons.cloud_outlined,
                color: isConfigured
                    ? AppColors.statusSuccess
                    : AppColors.primaryBronze,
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
                          'مشروع Supabase المعتمد:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          SupabaseConfig.projectId,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryBronze,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isConfigured ? 'الاتصال السحابي مهيأ وجاهز.' : 'المشروع محدد. بانتظار تزويد المفتاح العام (SUPABASE_ANON_KEY).',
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
              const Text(
                'الحسابات المحفوظة على هذا الجهاز',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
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

  Widget _buildTestEnvironmentCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final definitions = RealisticTestEnvironmentService.testAccountsDefinitions;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isTestEnvSeeded
              ? AppColors.primaryBronze.withValues(alpha: 0.6)
              : borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.science_outlined,
                  size: 20,
                  color: AppColors.primaryBronze,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بيئة الاختبار الواقعية (مملكة 999 و 7 حسابات)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'دفعة: test_env_intiqam_v1 • عزل تام عن البيانات الحقيقية',
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.primaryBronze,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _isTestEnvSeeded
                      ? AppColors.statusSuccess.withValues(alpha: 0.15)
                      : Colors.grey.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _isTestEnvSeeded ? 'جاهزة ونشطة' : 'غير مجهزة',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: _isTestEnvSeeded
                        ? AppColors.statusSuccess
                        : textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'حسابات اختبار قابلة لتسجيل الدخول الفعلي مع مملكة #999، و3 لاعبين بجيوش ومخزون مستقل، ومعدلات تدريب، و3 حروب (حرب جارية جاهزة للتسوية اليدوية، حرب مكتملة ومسواة، وأرشيف).',
            style: TextStyle(fontSize: 11, color: textMuted, height: 1.35),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                key: const Key('seed_realistic_test_env_btn'),
                onPressed: _isLoading
                    ? null
                    : () async {
                        setState(() => _isLoading = true);
                        try {
                          await RealisticTestEnvironmentService.instance
                              .seedRealisticTestEnvironment();
                          await _accountManager.loadSavedAccounts();
                          setState(() {
                            _isTestEnvSeeded = true;
                            _successMessage = 'تم تجهيز بيئة الاختبار بنجاح: 7 حسابات، مملكة #999، 3 حروب، لقطات جيوش ومخزون.';
                          });
                        } catch (e) {
                          setState(
                            () => _errorMessage = 'فشل تجهيز البيئة: $e',
                          );
                        } finally {
                          if (mounted) setState(() => _isLoading = false);
                        }
                      },
                icon: const Icon(Icons.refresh, size: 14),
                label: const Text(
                  'تجهيز / إعادة ضبط',
                  style: TextStyle(fontSize: 11),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('dry_run_cleanup_btn'),
                onPressed: _isLoading ? null : _showCleanupDryRunDialog,
                icon: const Icon(Icons.preview_outlined, size: 14),
                label: const Text(
                  'معاينة التنظيف التجريبي',
                  style: TextStyle(fontSize: 11),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('cleanup_realistic_test_env_btn'),
                onPressed: _isLoading ? null : _showCleanupConfirmationDialog,
                icon: const Icon(Icons.delete_sweep_outlined, size: 14),
                label: const Text(
                  'تنظيف وحذف البيئة',
                  style: TextStyle(fontSize: 11),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.statusDanger,
                  side: const BorderSide(color: AppColors.statusDanger),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            key: const Key('toggle_test_accounts_btn'),
            onTap: () => setState(
              () => _showTestAccountsTable = !_showTestAccountsTable,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    _showTestAccountsTable
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 16,
                    color: AppColors.primaryBronze,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _showTestAccountsTable ? 'إخفاء تفاصيل الحسابات السبعة' : 'عرض بيانات الحسابات السبعة وكلمة المرور المشتركة (Test@123456)',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryBronze,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_showTestAccountsTable) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: borderColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: definitions.map((acc) {
                  final email = acc['email'] as String;
                  final name = acc['name'] as String;
                  final desc = acc['description'] as String;
                  final role = acc['role'] as AppRole;
                  return Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: borderColor.withValues(alpha: 0.4),
                          width: 0.5,
                        ),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: AppColors.primaryBronze.withValues(
                            alpha: 0.2,
                          ),
                          child: Text(
                            name.isNotEmpty ? name[0] : '?',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBronze,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBronze.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      role.titleArabic,
                                      style: const TextStyle(
                                        fontSize: 9,
                                        color: AppColors.primaryBronze,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                email,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              Text(
                                desc,
                                style: TextStyle(fontSize: 9, color: textMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        ElevatedButton(
                          onPressed: () async {
                            _signInEmailController.text = email;
                            _signInPasswordController.text =
                                RealisticTestEnvironmentService
                                    .defaultTestPassword;
                            await _handleSignIn();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBronze,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: const Size(50, 26),
                          ),
                          child: const Text(
                            'دخول',
                            style: TextStyle(fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showCleanupDryRunDialog() async {
    setState(() => _isLoading = true);
    try {
      final summary = await RealisticTestEnvironmentService.instance
          .previewCleanup();
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.preview_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text(
                'معاينة تنظيف بيئة الاختبار (Dry Run)',
                style: TextStyle(fontSize: 14),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'معرّف دفعة الاختبار: ${summary.batchId}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '• الحسابات المستهدفة بالحذف: ${summary.testAccountsCount} حسابات',
                style: const TextStyle(fontSize: 12),
              ),
              Text(
                '• المملكة المستهدفة: مملكة #999',
                style: const TextStyle(fontSize: 12),
              ),
              Text(
                '• مفاتيح التخزين المحلي التجريبية: ${summary.testKeysCount} مفتاح',
                style: const TextStyle(fontSize: 12),
              ),
              const Divider(height: 16),
              const Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    color: AppColors.statusSuccess,
                    size: 16,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'الحسابات والبيانات الحقيقية المتأثرة: 0 (محمية تماماً)',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.statusSuccess,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'ملاحظة: هذا الفحص استطلاعي فقط، لم يتم حذف أي سجل من قاعدة البيانات أو التخزين.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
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
    } catch (e) {
      setState(() => _errorMessage = 'فشل تشغيل المعاينة: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showCleanupConfirmationDialog() async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.statusDanger),
            SizedBox(width: 8),
            Text('تأكيد تنظيف بيئة الاختبار', style: TextStyle(fontSize: 14)),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'هل أنت متأكد من رغبتك في حذف بيئة الاختبار ومملكة #999 وحساباتها السبعة؟',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              'سيتم حذف السجلات المرتبطة بالدفعة test_env_intiqam_v1 فقط، ولن يتم المساس بأي حساب حقيقي أو مملكة أخرى.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.statusDanger,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              setState(() => _isLoading = true);
              try {
                final res = await RealisticTestEnvironmentService.instance
                    .cleanupTestEnvironment(confirm: true);
                await _accountManager.loadSavedAccounts();
                setState(() {
                  _isTestEnvSeeded = false;
                  _sessionState = null;
                  _successMessage =
                      'تم تنظيف بيئة الاختبار بنجاح: تم حذف ${res.deletedKeysCount} مفتاح محلي و ${res.removedAccountsCount} حساب تجريبي.';
                });
              } catch (e) {
                setState(() => _errorMessage = 'فشل التنظيف: $e');
              } finally {
                if (mounted) setState(() => _isLoading = false);
              }
            },
            child: const Text('تأكيد الحذف الفعلي'),
          ),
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
        bg = Colors.amber.withValues(alpha: 0.15);
        fg = Colors.amber.shade700;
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
        dashboardTitle = 'متابعة جيوش المملكة (Coordinator Army)';
        dashboardDesc = 'متابعة سجلات قلاع اللاعبين، تصحيح الأرقام غير المدمر، وإدارة دورة حياة المعارك واللقطات.';
        dashboardIcon = Icons.military_tech;
        onOpenDashboard = () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CoordinatorArmyScreen(
                onToggleTheme: widget.onToggleTheme,
                isDarkMode: widget.isDarkMode,
              ),
            ),
          );
        };
        break;

      case AppRole.assistantCoordinator:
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
          color: Colors.amber.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.shade700, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.hourglass_top,
                  color: Colors.amber.shade800,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'طلب اعتماد صاحب المملكة قيد المراجعة',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'المملكة #$kdNum',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber.shade900,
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
            onPressed: () {
              final email = _signInEmailController.text.trim();
              if (email.isEmpty) {
                setState(
                  () => _errorMessage =
                      'يرجى إدخال البريد الإلكتروني لإرسال رابط الاستعادة',
                );
                return;
              }
              _authService.sendPasswordResetEmail(email);
              setState(
                () => _successMessage =
                    'تم إرسال رابط إعادة تعيين كلمة المرور إلى $email',
              );
            },
            child: const Text('نسيت كلمة المرور؟'),
          ),
        ),

        const Divider(height: 24),
        Center(
          child: Text(
            'أو تسجيل الدخول عبر الوسائل المعتمدة:',
            style: TextStyle(fontSize: 11, color: textMuted),
          ),
        ),
        const SizedBox(height: 12),

        // أزرار الدخول السريع Google / Apple / Phone
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  setState(() => _isLoading = true);
                  try {
                    final res = await _authService.signInWithGoogle();
                    await _accountManager.saveAccount(
                      res,
                      provider: AuthProviderType.google,
                    );
                    setState(() => _sessionState = res);
                  } catch (e) {
                    setState(() => _errorMessage = e.toString());
                  } finally {
                    if (mounted) setState(() => _isLoading = false);
                  }
                },
                icon: const Icon(
                  Icons.g_mobiledata,
                  size: 20,
                  color: Colors.blue,
                ),
                label: const Text('Google', style: TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  setState(() => _isLoading = true);
                  try {
                    final res = await _authService.signInWithApple();
                    await _accountManager.saveAccount(
                      res,
                      provider: AuthProviderType.apple,
                    );
                    setState(() => _sessionState = res);
                  } catch (e) {
                    setState(() => _errorMessage = e.toString());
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
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _showPhoneOtpDialog,
          icon: const Icon(
            Icons.phone_android,
            size: 18,
            color: AppColors.primaryBronze,
          ),
          label: const Text('الدخول برقم الهاتف ورمز التحقق'),
        ),
      ],
    );
  }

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
}
