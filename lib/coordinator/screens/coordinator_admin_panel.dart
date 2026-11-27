import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';

/// لوحة إدارة المساعدين والدعوات للمنسق وصاحب المملكة (Coordinator Admin Panel)
/// تدعم:
/// 1. إدارة الصلاحيات التفصيلية السبع لمساعد المنسق وتحديد مدة الصلاحية (REQ-40, REQ-41).
/// 2. توليد رموز الدعوات العامة ورمز الربط السريع بمدة دقيقة واحدة مع عداد تنازلي حي (REQ-34, REQ-35).
/// 3. استعراض واعتماد الحسابات المعلقة وربطها بالمملكة والدور المطلوب (REQ-37).
class CoordinatorAdminPanel extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final String kingdomId;
  final SupabaseAuthService? authService;
  final AppRole? overrideRole;

  const CoordinatorAdminPanel({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.kingdomId = 'k-1001',
    this.authService,
    this.overrideRole,
  });

  @override
  State<CoordinatorAdminPanel> createState() => _CoordinatorAdminPanelState();
}

class _CoordinatorAdminPanelState extends State<CoordinatorAdminPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final SupabaseAuthService _authService;

  // 1. تبويب صلاحيات المساعد
  final TextEditingController _assistantUserIdController =
      TextEditingController(text: 'asst-user-01');
  final Map<AssistantPermission, bool> _permStates = {};
  Duration? _selectedPermDuration = const Duration(days: 7);
  bool _isLoadingPerms = false;
  String? _permsSuccessMessage;

  // 2. تبويب الدعوات ورمز الربط السريع
  AppRole _targetInviteRole = AppRole.player;
  List<Map<String, String>> _coordinators = [];
  String? _selectedCoordinatorId;
  List<InvitationRecord> _kingdomInvitations = [];
  bool _isLoadingInvitations = false;
  InvitationRecord? _activeFastCode;
  Timer? _countdownTimer;
  int _secondsRemaining = 0;
  InvitationRecord? _activeStandardInvite;
  bool _isGeneratingInvite = false;

  // 3. تبويب الحسابات المعلقة
  List<PendingApprovalUser> _pendingUsers = [];
  bool _isLoadingPending = false;
  final Map<String, AppRole> _selectedApprovalRoles = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _authService = widget.authService ?? SupabaseAuthService.instance;

    for (final p in AssistantPermission.values) {
      _permStates[p] = false;
    }

    _loadAssistantPermissions();
    _loadPendingUsers();
    _loadCoordinators();
    _loadKingdomInvitations();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _countdownTimer?.cancel();
    _assistantUserIdController.dispose();
    super.dispose();
  }

  // --- دوال تبويب الصلاحيات ---
  Future<void> _loadAssistantPermissions() async {
    final userId = _assistantUserIdController.text.trim();
    if (userId.isEmpty) return;

    setState(() => _isLoadingPerms = true);
    try {
      final perms = await _authService.fetchAssistantPermissions(
        assistantUserId: userId,
        kingdomId: widget.kingdomId,
      );

      final newStates = <AssistantPermission, bool>{};
      for (final p in AssistantPermission.values) {
        newStates[p] = false;
      }
      for (final gp in perms) {
        if (!gp.isExpired && gp.isGranted) {
          newStates[gp.permission] = true;
        }
      }

      if (mounted) {
        setState(() {
          _permStates.addAll(newStates);
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingPerms = false);
    }
  }

  Future<void> _saveAssistantPermissions() async {
    final userId = _assistantUserIdController.text.trim();
    if (userId.isEmpty) return;

    setState(() {
      _isLoadingPerms = true;
      _permsSuccessMessage = null;
    });

    try {
      final expiresAt = _selectedPermDuration != null
          ? DateTime.now().toUtc().add(_selectedPermDuration!)
          : null;

      for (final entry in _permStates.entries) {
        await _authService.saveAssistantPermission(
          assistantUserId: userId,
          kingdomId: widget.kingdomId,
          permission: entry.key,
          isGranted: entry.value,
          expiresAt: entry.value ? expiresAt : null,
        );
      }

      if (mounted) {
        setState(() {
          _permsSuccessMessage = 'تم حفظ وتحديث صلاحيات المساعد بنجاح!';
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingPerms = false);
    }
  }

  // --- دوال تبويب الدعوات ورمز الربط السريع والمنسقين ---
  Future<void> _loadCoordinators() async {
    final list = await _authService.fetchKingdomCoordinators(
      kingdomId: widget.kingdomId,
    );
    if (mounted) {
      setState(() {
        _coordinators = list;
        if (list.isNotEmpty && _selectedCoordinatorId == null) {
          _selectedCoordinatorId = list.first['id'];
        }
      });
    }
  }

  Future<void> _loadKingdomInvitations() async {
    setState(() => _isLoadingInvitations = true);
    try {
      final list = await _authService.fetchKingdomInvitations(
        kingdomId: widget.kingdomId,
      );
      if (mounted) {
        setState(() => _kingdomInvitations = list);
      }
    } finally {
      if (mounted) setState(() => _isLoadingInvitations = false);
    }
  }

  Future<void> _revokeCode(String inviteId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد إلغاء الرمز'),
        content: const Text(
          'هل أنت متأكد من رغبتك في إلغاء هذا الرمز؟ لن يتمكن أي لاعب من استخدامه بعد الإلغاء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'إلغاء الرمز',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ok = await _authService.revokeInvitation(inviteId);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إلغاء الرمز بنجاح!'),
            backgroundColor: Colors.redAccent,
          ),
        );
        if (_activeFastCode?.id == inviteId) {
          _countdownTimer?.cancel();
          setState(() {
            _activeFastCode = _activeFastCode?.copyWith(
              isRevoked: true,
              revokedAt: DateTime.now().toUtc(),
            );
            _secondsRemaining = 0;
          });
        }
        if (_activeStandardInvite?.id == inviteId) {
          setState(() {
            _activeStandardInvite = _activeStandardInvite?.copyWith(
              isRevoked: true,
              revokedAt: DateTime.now().toUtc(),
            );
          });
        }
        await _loadKingdomInvitations();
      }
    }
  }

  Future<void> _generateFastLinkingCode() async {
    setState(() => _isGeneratingInvite = true);
    try {
      final record = await _authService.createFastLinkingCode(
        kingdomId: widget.kingdomId,
        targetRole: _targetInviteRole.apiKey,
        targetCoordinatorId: _selectedCoordinatorId,
      );

      _countdownTimer?.cancel();
      final diff = record.expiresAt.difference(DateTime.now()).inSeconds;
      final startSeconds = diff > 0 ? diff : 60;

      setState(() {
        _activeFastCode = record;
        _secondsRemaining = startSeconds;
      });

      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_secondsRemaining > 0) {
          setState(() => _secondsRemaining--);
        } else {
          timer.cancel();
          setState(() {});
        }
      });
      await _loadKingdomInvitations();
    } finally {
      if (mounted) setState(() => _isGeneratingInvite = false);
    }
  }

  Future<void> _generateStandardInvitation() async {
    setState(() => _isGeneratingInvite = true);
    try {
      final record = await _authService.createInvitation(
        kingdomId: widget.kingdomId,
        targetRole: _targetInviteRole.apiKey,
        targetCoordinatorId: _selectedCoordinatorId,
        duration: const Duration(days: 7),
      );
      setState(() => _activeStandardInvite = record);
      await _loadKingdomInvitations();
    } finally {
      if (mounted) setState(() => _isGeneratingInvite = false);
    }
  }

  // --- دوال تبويب الحسابات المعلقة ---
  Future<void> _loadPendingUsers() async {
    setState(() => _isLoadingPending = true);
    try {
      final list = await _authService.fetchPendingUsers(
        kingdomId: widget.kingdomId,
      );
      if (mounted) {
        setState(() {
          _pendingUsers = list;
          for (final u in list) {
            _selectedApprovalRoles[u.id] ??= AppRole.player;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingPending = false);
    }
  }

  Future<void> _approveUser(PendingApprovalUser user) async {
    final role = _selectedApprovalRoles[user.id] ?? AppRole.player;
    setState(() => _isLoadingPending = true);
    try {
      final ok = await _authService.approveUserAccount(
        userId: user.id,
        role: role,
        kingdomId: widget.kingdomId,
      );

      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم اعتماد حساب ${user.displayName ?? user.email} وتعيين دور ${role.titleArabic} بنجاح!',
            ),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
        await _loadPendingUsers();
      }
    } finally {
      if (mounted) setState(() => _isLoadingPending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.authService ?? SupabaseAuthService.instance;
    final session = auth.currentSession;
    final effectiveRole = widget.overrideRole ?? session.primaryRole;
    final isExplicitlyDenied =
        (widget.overrideRole != null &&
            (widget.overrideRole == AppRole.player ||
                widget.overrideRole == AppRole.temporaryPlayer ||
                widget.overrideRole == AppRole.externalPlayer ||
                widget.overrideRole == AppRole.temporaryExternal ||
                widget.overrideRole == AppRole.assistantCoordinator)) ||
        (session.isAuthenticated &&
            (effectiveRole == AppRole.player ||
                effectiveRole == AppRole.temporaryPlayer ||
                effectiveRole == AppRole.externalPlayer ||
                effectiveRole == AppRole.temporaryExternal ||
                effectiveRole == AppRole.assistantCoordinator));

    if (isExplicitlyDenied) {
      return Scaffold(
        key: const Key('coordinator_admin_access_denied_scaffold'),
        appBar: AppBar(
          title: const Text('غير مصرح'),
          leading: Navigator.canPop(context) ? const BackButton() : null,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.security, size: 64, color: Colors.redAccent),
                const SizedBox(height: 16),
                const Text(
                  'الوصول محجوب: هذه اللوحة مخصصة لمنسق المملكة وصاحب المملكة فقط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'لا تملك صلاحية إدارة صلاحيات المساعدين أو توليد الدعوات أو اعتماد الحسابات.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  key: const Key('coordinator_admin_access_denied_back_btn'),
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.of(context).pop();
                    }
                  },
                  child: const Text('العودة'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('لوحة إدارة المساعدين والدعوات'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.security), text: 'صلاحيات المساعد'),
            Tab(icon: Icon(Icons.qr_code_2), text: 'الدعوات والربط السريع'),
            Tab(icon: Icon(Icons.how_to_reg_outlined), text: 'طلبات الاعتماد'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث البيانات',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadAssistantPermissions();
              _loadPendingUsers();
            },
          ),
          IconButton(
            tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: widget.onToggleTheme,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildAssistantPermissionsTab(cardBg, borderColor, textMuted),
          _buildInvitationsAndFastLinkingTab(cardBg, borderColor, textMuted),
          _buildPendingApprovalsTab(cardBg, borderColor, textMuted),
        ],
      ),
    );
  }

  // ==========================================
  // تبويب 1: صلاحيات المساعد (REQ-40 & REQ-41)
  // ==========================================
  Widget _buildAssistantPermissionsTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        // كرت اختيار المساعد
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'تعيين وإدارة صلاحيات مساعد المنسق (Granular Permissions)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'يتم تطبيق مبدأ الامتياز الأقل (Least Privilege)؛ حيث يُمنح المساعد فقط الصلاحيات المحددة، مع فحص انتهاء الصلاحية الحي.',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('assistant_user_id_field'),
                      controller: _assistantUserIdController,
                      decoration: const InputDecoration(
                        labelText: 'معرف المستخدم للمساعد (المعرّف أو البريد)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    key: const Key('load_assistant_perms_btn'),
                    onPressed: _isLoadingPerms
                        ? null
                        : _loadAssistantPermissions,
                    icon: const Icon(Icons.search, size: 18),
                    label: const Text('جلب'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'مدة صلاحية التفويض الممنوح:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('ساعة واحدة'),
                    selected: _selectedPermDuration?.inHours == 1,
                    onSelected: (val) {
                      if (val)
                        setState(
                          () =>
                              _selectedPermDuration = const Duration(hours: 1),
                        );
                    },
                  ),
                  ChoiceChip(
                    label: const Text('24 ساعة'),
                    selected: _selectedPermDuration?.inHours == 24,
                    onSelected: (val) {
                      if (val)
                        setState(
                          () =>
                              _selectedPermDuration = const Duration(hours: 24),
                        );
                    },
                  ),
                  ChoiceChip(
                    label: const Text('7 أيام'),
                    selected: _selectedPermDuration?.inDays == 7,
                    onSelected: (val) {
                      if (val)
                        setState(
                          () => _selectedPermDuration = const Duration(days: 7),
                        );
                    },
                  ),
                  ChoiceChip(
                    label: const Text('دائمة دون انتهاء'),
                    selected: _selectedPermDuration == null,
                    onSelected: (val) {
                      if (val) setState(() => _selectedPermDuration = null);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        if (_permsSuccessMessage != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppColors.statusSuccess.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.statusSuccess),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  color: AppColors.statusSuccess,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _permsSuccessMessage!,
                    style: const TextStyle(
                      color: AppColors.statusSuccess,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // قائمة الصلاحيات السبع
        ...AssistantPermission.values.map((perm) {
          final isGranted = _permStates[perm] ?? false;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isGranted ? AppColors.primaryBronze : borderColor,
                width: isGranted ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        perm.titleArabic,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        perm.descriptionArabic,
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (isGranted
                                      ? AppColors.statusSuccess
                                      : Colors.grey)
                                  .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'المفتاح السحابي: ${perm.apiKey}',
                          style: TextStyle(
                            fontSize: 11,
                            color: isGranted
                                ? AppColors.statusSuccess
                                : textMuted,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: Key('perm_switch_${perm.apiKey}'),
                  value: isGranted,
                  activeThumbColor: AppColors.primaryBronze,
                  onChanged: (val) {
                    setState(() => _permStates[perm] = val);
                  },
                ),
              ],
            ),
          );
        }),

        const SizedBox(height: 16),

        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            key: const Key('save_assistant_perms_btn'),
            onPressed: _isLoadingPerms ? null : _saveAssistantPermissions,
            icon: const Icon(Icons.save_outlined),
            label: const Text(
              'حفظ واعتماد الصلاحيات المحددة',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBronze,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // تبويب 2: الدعوات والربط السريع (REQ-34 & REQ-35)
  // ==========================================
  Widget _buildInvitationsAndFastLinkingTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        // 1. اختيار الدور والمنسق المستهدف
        Container(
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
                  const Text(
                    'الدور المستهدف: ',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  DropdownButton<AppRole>(
                    key: const Key('invite_target_role_dropdown'),
                    value: _targetInviteRole,
                    items: const [
                      DropdownMenuItem(
                        value: AppRole.player,
                        child: Text('لاعب (Player)'),
                      ),
                      DropdownMenuItem(
                        value: AppRole.temporaryPlayer,
                        child: Text('لاعب مؤقت'),
                      ),
                      DropdownMenuItem(
                        value: AppRole.assistantCoordinator,
                        child: Text('مساعد المنسق'),
                      ),
                      DropdownMenuItem(
                        value: AppRole.externalPlayer,
                        child: Text('لاعب خارجي'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _targetInviteRole = val);
                    },
                  ),
                ],
              ),
              const Divider(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'المنسق المستهدف لربط اللاعب به: ',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_coordinators.isNotEmpty)
                    DropdownButton<String>(
                      key: const Key('target_coordinator_dropdown'),
                      value: _selectedCoordinatorId,
                      items: _coordinators.map((c) {
                        return DropdownMenuItem<String>(
                          value: c['id'],
                          child: Text(c['name'] ?? c['id'] ?? ''),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null)
                          setState(() => _selectedCoordinatorId = val);
                      },
                    )
                  else
                    Text(
                      'جاري التحميل...',
                      style: TextStyle(color: textMuted, fontSize: 13),
                    ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. بطاقة رمز الربط السريع (Fast Linking Code - 1-Minute TTL)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primaryBronze, width: 1.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBronze.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.flash_on,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'رمز الربط السريع الفوري (1-Minute TTL)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'رمز رقمي مشفر بـ SHA-256 صالح لمدة 60 ثانية لربط اللاعب بالمنسق',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_activeFastCode != null) ...[
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: _activeFastCode!.isRevokedStatus
                          ? Colors.red.withValues(alpha: 0.1)
                          : (_secondsRemaining > 0
                                ? AppColors.primaryBronze.withValues(
                                    alpha: 0.12,
                                  )
                                : Colors.grey.withValues(alpha: 0.1)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _activeFastCode!.isRevokedStatus
                            ? Colors.red
                            : (_secondsRemaining > 0
                                  ? AppColors.primaryBronze
                                  : Colors.grey),
                        width: 2,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _activeFastCode!.rawCode ?? '------',
                          key: const Key('fast_linking_code_display'),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 8,
                            fontFamily: 'monospace',
                            color: _activeFastCode!.isRevokedStatus
                                ? Colors.red
                                : (_secondsRemaining > 0
                                      ? (_secondsRemaining <= 10
                                            ? Colors.red
                                            : AppColors.primaryBronze)
                                      : Colors.grey),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _activeFastCode!.isRevokedStatus
                                  ? Icons.cancel_outlined
                                  : (_secondsRemaining > 0
                                        ? Icons.timer_outlined
                                        : Icons.timer_off_outlined),
                              size: 16,
                              color: _activeFastCode!.isRevokedStatus
                                  ? Colors.red
                                  : (_secondsRemaining > 0
                                        ? (_secondsRemaining <= 10
                                              ? Colors.red
                                              : AppColors.primaryBronze)
                                        : Colors.grey),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _activeFastCode!.isRevokedStatus
                                  ? 'تم إلغاء الرمز (Revoked)'
                                  : (_secondsRemaining > 0
                                        ? 'الوقت المتبقي: 00:${_secondsRemaining.toString().padLeft(2, '0')}'
                                        : 'انتهت صلاحية الرمز (Expired)'),
                              key: const Key('fast_code_timer_text'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: _activeFastCode!.isRevokedStatus
                                    ? Colors.red
                                    : (_secondsRemaining > 0
                                          ? (_secondsRemaining <= 10
                                                ? Colors.red
                                                : AppColors.primaryBronze)
                                          : Colors.grey),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_secondsRemaining > 0 &&
                        !_activeFastCode!.isRevokedStatus &&
                        _activeFastCode!.rawCode != null) ...[
                      TextButton.icon(
                        key: const Key('copy_fast_code_btn'),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _activeFastCode!.rawCode!),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم نسخ الرمز السريع إلى الحافظة!'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('نسخ الرمز'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        key: const Key('revoke_fast_code_btn'),
                        onPressed: () => _revokeCode(_activeFastCode!.id),
                        icon: const Icon(Icons.block, size: 16),
                        label: const Text('إلغاء الرمز'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                    if (_secondsRemaining == 0 ||
                        _activeFastCode!.isRevokedStatus)
                      OutlinedButton.icon(
                        key: const Key('renew_fast_code_btn'),
                        onPressed: _isGeneratingInvite
                            ? null
                            : _generateFastLinkingCode,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('تجديد الرمز السريع'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const Key('generate_fast_code_btn'),
                  onPressed: _isGeneratingInvite
                      ? null
                      : _generateFastLinkingCode,
                  icon: const Icon(Icons.flash_on),
                  label: const Text('توليد رمز ربط سريع جديد (60 ثانية)'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBronze,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 3. بطاقة الدعوات القياسية (Standard Invitations)
        Container(
          padding: const EdgeInsets.all(16),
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
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.statusSuccess.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.mail_outline,
                      color: AppColors.statusSuccess,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'دعوة انضمام قياسية (Standard Invitation)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'رمز دعوة صالح لمدة 7 أيام مخصص للاستخدام الواحد',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_activeStandardInvite != null) ...[
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _activeStandardInvite!.isRevokedStatus
                          ? Colors.red.withValues(alpha: 0.1)
                          : AppColors.statusSuccess.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _activeStandardInvite!.isRevokedStatus
                            ? Colors.red
                            : AppColors.statusSuccess,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _activeStandardInvite!.rawCode ?? '--------',
                          key: const Key('standard_invite_code_display'),
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 4,
                            fontFamily: 'monospace',
                            color: _activeStandardInvite!.isRevokedStatus
                                ? Colors.red
                                : AppColors.statusSuccess,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _activeStandardInvite!.isRevokedStatus
                              ? 'تم إلغاء هذه الدعوة (Revoked)'
                              : 'صالح حتى: ${_activeStandardInvite!.expiresAt.toLocal()}',
                          style: TextStyle(
                            fontSize: 11,
                            color: _activeStandardInvite!.isRevokedStatus
                                ? Colors.red
                                : textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!_activeStandardInvite!.isRevokedStatus &&
                        _activeStandardInvite!.rawCode != null) ...[
                      TextButton.icon(
                        key: const Key('copy_standard_invite_btn'),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(
                              text: _activeStandardInvite!.rawCode!,
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم نسخ رمز الدعوة بنجاح!'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('نسخ رمز الدعوة'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        key: const Key('revoke_standard_invite_btn'),
                        onPressed: () => _revokeCode(_activeStandardInvite!.id),
                        icon: const Icon(Icons.block, size: 16),
                        label: const Text('إلغاء الدعوة'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                    if (_activeStandardInvite!.isRevokedStatus)
                      OutlinedButton.icon(
                        onPressed: _isGeneratingInvite
                            ? null
                            : _generateStandardInvitation,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('تجديد الدعوة'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('generate_standard_invite_btn'),
                  onPressed: _isGeneratingInvite
                      ? null
                      : _generateStandardInvitation,
                  icon: const Icon(Icons.add_link),
                  label: const Text('توليد رمز دعوة قياسي جديد (7 أيام)'),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 4. جدول/قائمة رموز الربط والدعوات الصادرة للمملكة
        Container(
          padding: const EdgeInsets.all(16),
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
                  const Icon(
                    Icons.history,
                    size: 20,
                    color: AppColors.primaryBronze,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'سجل رموز الدعوات والربط للمملكة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 18),
                    tooltip: 'تحديث السجل',
                    onPressed: _loadKingdomInvitations,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_isLoadingInvitations)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_kingdomInvitations.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Center(
                    child: Text(
                      'لا توجد رموز أخرى مسجلة لهذه المملكة.',
                      style: TextStyle(color: textMuted, fontSize: 12),
                    ),
                  ),
                )
              else
                ..._kingdomInvitations.map((inv) {
                  final isExpired = inv.isExpired;
                  final isRevoked = inv.isRevokedStatus;
                  final isUsed = inv.isUsed;
                  final isActive = !isExpired && !isRevoked && !isUsed;

                  Color statusColor = Colors.grey;
                  String statusLabel = 'غير معروف';
                  if (isRevoked) {
                    statusColor = Colors.red;
                    statusLabel = 'ملغى';
                  } else if (isUsed) {
                    statusColor = Colors.blueGrey;
                    statusLabel = 'مستخدم';
                  } else if (isExpired) {
                    statusColor = Colors.orange;
                    statusLabel = 'منتهي';
                  } else if (isActive) {
                    statusColor = AppColors.statusSuccess;
                    statusLabel = 'نشط';
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: borderColor.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          inv.isInstantToken
                              ? Icons.flash_on
                              : Icons.mail_outline,
                          size: 18,
                          color: inv.isInstantToken
                              ? AppColors.primaryBronze
                              : AppColors.statusSuccess,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${inv.targetRole} | ${inv.isInstantToken ? 'ربط سريع (1 دقيقة)' : 'دعوة 7 أيام'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                'المنسق: ${inv.targetCoordinatorId ?? inv.createdBy}',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(36, 28),
                            ),
                            onPressed: () => _revokeCode(inv.id),
                            child: const Text(
                              'إلغاء',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // تبويب 3: طلبات الاعتماد (REQ-37)
  // ==========================================
  Widget _buildPendingApprovalsTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    if (_isLoadingPending) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pendingUsers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 56,
                color: AppColors.statusSuccess,
              ),
              const SizedBox(height: 16),
              const Text(
                'لا توجد حسابات معلقة بانتظار الاعتماد',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'جميع الحسابات المسجلة نشطة ومربوطة بأدوارها المعتمدة.',
                style: TextStyle(color: textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'الحسابات المسجلة حديثاً بانتظار موافقة المنسق (${_pendingUsers.length}):',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ),
        ..._pendingUsers.map((user) {
          final assignedRole =
              _selectedApprovalRoles[user.id] ?? AppRole.player;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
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
                    const CircleAvatar(
                      radius: 18,
                      child: Icon(Icons.person_outline, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.displayName ?? user.email,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            user.email,
                            style: TextStyle(fontSize: 12, color: textMuted),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'قيد الاعتماد',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Text(
                      'الدور المراد منحه: ',
                      style: TextStyle(fontSize: 13),
                    ),
                    const Spacer(),
                    DropdownButton<AppRole>(
                      key: Key('approval_role_dropdown_${user.id}'),
                      value: assignedRole,
                      items: const [
                        DropdownMenuItem(
                          value: AppRole.player,
                          child: Text('لاعب'),
                        ),
                        DropdownMenuItem(
                          value: AppRole.temporaryPlayer,
                          child: Text('لاعب مؤقت'),
                        ),
                        DropdownMenuItem(
                          value: AppRole.assistantCoordinator,
                          child: Text('مساعد المنسق'),
                        ),
                        DropdownMenuItem(
                          value: AppRole.externalPlayer,
                          child: Text('لاعب خارجي'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedApprovalRoles[user.id] = val);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('confirm_approval_btn_${user.id}'),
                    onPressed: () => _approveUser(user),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('اعتماد الحساب وتفعيل العضوية'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.statusSuccess,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
