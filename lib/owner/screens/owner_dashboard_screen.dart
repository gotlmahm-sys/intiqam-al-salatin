import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/models/approval_models.dart';
import '../../auth/services/kingdom_approval_service.dart';
import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../features/services/unified_feature_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../rbac/services/audit_repository.dart';
import '../../theme.dart';
import '../widgets/owner_definitions_manager_tab.dart';
import '../widgets/owner_evolution_management_tab.dart';

/// نموذج بيانات ترخيص المملكة في لوحة المالك
class KingdomLicenseRecord {
  final String id;
  final int kingdomNumber;
  final String name;
  final String? kingdomOwnerId;
  final int maxPlayersLimit;
  final bool isActive;
  final DateTime createdAt;

  const KingdomLicenseRecord({
    required this.id,
    required this.kingdomNumber,
    required this.name,
    this.kingdomOwnerId,
    this.maxPlayersLimit = 100,
    this.isActive = true,
    required this.createdAt,
  });
}

/// لوحة قيادة مالك النظام المستقلة وعزل بيانات القلاع (Dedicated Owner Dashboard - REQ-48)
///
/// تطبق بدقة:
/// 1. ميثاق عزل المالك (Owner Isolation - AI_RULES.md: §3):
///    - المالك مشرف إداري للنظام ولا يُعامل كلاعب.
///    - حظر كامل لأي واجهات قلاع، موارد، أو إدخالات جنود خاصة باللاعبين.
/// 2. إدارة تراخيص الممالك وتعيين أصحاب الممالك (محصور بالمالك حصراً).
/// 3. مراجعة واعتماد الحسابات المعلقة وتعيين أدوارها فورياً.
/// 4. سجل التدقيق الأمني الشامل للعمليات الحساسة (Append-Only Audit Log).
class OwnerDashboardScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final SupabaseAuthService? authService;
  final AuditRepository? auditRepository;

  final AppRole? overrideRole;

  const OwnerDashboardScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.authService,
    this.auditRepository,
    this.overrideRole,
  });

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final SupabaseAuthService _authService;
  late final AuditRepository _auditRepo;

  bool _isAuthorized = false;
  bool _isCheckingAuth = true;

  // 1. بيانات الممالك والتراخيص (تُحمّل فقط بعد التحقق من امتلاك دور المالك)
  List<KingdomLicenseRecord> _kingdoms = [];

  // 2. الحسابات المعلقة وطلبات أصحاب الممالك
  List<PendingApprovalUser> _pendingUsers = [];
  List<KingdomOwnerApprovalRequest> _kingdomOwnerRequests = [];
  bool _isLoadingPending = false;
  final Map<String, AppRole> _selectedRoles = {};

  // 3. سجل التدقيق الأمني والقياسات الحية
  List<AuditLogEntry> _auditLogs = [];
  bool _isLoadingAudit = false;
  Map<String, dynamic>? _livePlatformMetrics;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _authService = widget.authService ?? SupabaseAuthService.instance;
    _auditRepo = widget.auditRepository ?? LocalAuditRepository();

    _verifyAccessAndInit();
  }

  Future<void> _verifyAccessAndInit() async {
    // 1. فحص التجاوز الاختباري المباشر (Direct Override)
    if (widget.overrideRole != null) {
      final authorized = widget.overrideRole == AppRole.owner;
      if (mounted) {
        setState(() {
          _isAuthorized = authorized;
          _isCheckingAuth = false;
        });
        if (authorized) {
          _loadInitialKingdoms();
          _loadPendingUsers();
          _loadAuditLogs();
          _loadPlatformMetrics();
        }
      }
      return;
    }

    // 2. فحص جلسة المصادقة الموثقة (Authenticated Session Guard)
    final session = _authService.currentSession;
    if (!session.isAuthenticated ||
        session.accountStatus != AccountStatus.active) {
      if (mounted) {
        setState(() {
          _isAuthorized = false;
          _isCheckingAuth = false;
        });
      }
      return;
    }

    // 3. التحقق من الدور الفعلي الحاكم المعتمد
    final role = await _authService.getEffectiveRole();
    final authorized = (role == AppRole.owner);

    if (mounted) {
      setState(() {
        _isAuthorized = authorized;
        _isCheckingAuth = false;
      });
      if (authorized) {
        _loadInitialKingdoms();
        _loadPendingUsers();
        _loadAuditLogs();
        _loadPlatformMetrics();
      }
    }
  }

  Future<void> _loadPlatformMetrics() async {
    if (!SupabaseConfig.isConfigured || SupabaseService.client == null) return;
    try {
      final res = await SupabaseService.client!.rpc('get_owner_platform_metrics');
      if (res is Map && mounted) {
        setState(() {
          _livePlatformMetrics = Map<String, dynamic>.from(res);
        });
      }
    } catch (_) {
      // عند تعذر الاتصال تبقى _livePlatformMetrics فارغة ويعرض المؤشر أنها غير متاحة محلياً
    }
  }

  void _loadInitialKingdoms() {
    _kingdoms = [
      KingdomLicenseRecord(
        id: 'k-1001',
        kingdomNumber: 1001,
        name: 'مملكة المجد الأولى',
        kingdomOwnerId: 'owner-k1001',
        maxPlayersLimit: 150,
        isActive: true,
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
      ),
      KingdomLicenseRecord(
        id: 'k-1002',
        kingdomNumber: 1002,
        name: 'مملكة النصر',
        kingdomOwnerId: 'owner-k1002',
        maxPlayersLimit: 100,
        isActive: true,
        createdAt: DateTime.now().subtract(const Duration(days: 14)),
      ),
    ];
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadPendingUsers() async {
    setState(() => _isLoadingPending = true);
    try {
      final list = await _authService.fetchPendingUsers();
      final kdList = await KingdomApprovalService().fetchPendingRequests();
      if (!mounted) return;
      setState(() {
        _pendingUsers = list;
        _kingdomOwnerRequests = kdList;
        for (final u in list) {
          _selectedRoles.putIfAbsent(u.id, () => AppRole.player);
        }
      });
    } finally {
      if (mounted) setState(() => _isLoadingPending = false);
    }
  }

  Future<void> _loadAuditLogs() async {
    setState(() => _isLoadingAudit = true);
    try {
      final logs = await _auditRepo.getAuditLogs();
      if (!mounted) return;
      setState(() => _auditLogs = logs);
    } finally {
      if (mounted) setState(() => _isLoadingAudit = false);
    }
  }

  Future<void> _approveUser(PendingApprovalUser user) async {
    final role = _selectedRoles[user.id] ?? AppRole.player;
    final success = await _authService.approveUserAccount(
      userId: user.id,
      role: role,
    );

    if (success && mounted) {
      await _auditRepo.appendLog(
        AuditLogEntry(
          id: 'log-${DateTime.now().millisecondsSinceEpoch}',
          timestamp: DateTime.now(),
          actorId: 'owner-admin',
          actorRole: AppRole.owner,
          actionType: 'approve_user_by_owner',
          targetEntity: user.id,
          details: 'اعتماد حساب ${user.email} ومنحه دور ${role.name}',
        ),
      );

      if (!mounted) return;
      final isCloud = _authService.isAvailable;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isCloud
                ? 'تم تفعيل حساب ${user.email} بنجاح بدور ${role.name} (مؤكد سحابياً)'
                : 'تم تفعيل حساب ${user.email} بنجاح بدور ${role.name} (محلياً - بانتظار المزامنة السحابية)',
          ),
          backgroundColor: AppColors.statusSuccess,
          behavior: SnackBarBehavior.floating,
        ),
      );

      _loadPendingUsers();
      _loadAuditLogs();
    }
  }

  void _showCreateKingdomDialog() {
    final numberController = TextEditingController();
    final nameController = TextEditingController();
    final ownerIdController = TextEditingController();
    final limitController = TextEditingController(text: '100');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.add_business, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('إصدار ترخيص مملكة جديدة'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('kingdom_number_input'),
                  controller: numberController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رقم المملكة في اللعبة (1 إلى 1000)',
                    hintText: 'مثال: 1003',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('kingdom_name_input'),
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'اسم المملكة التكتيكي',
                    hintText: 'مثال: مملكة الفرسان',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('kingdom_owner_input'),
                  controller: ownerIdController,
                  decoration: const InputDecoration(
                    labelText: 'معرف صاحب المملكة (UID)',
                    hintText: 'اختياري: يحدد لاحقاً',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('kingdom_limit_input'),
                  controller: limitController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف عدد اللاعبين المرخص لهم',
                    hintText: '100',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_create_kingdom_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final num = int.tryParse(numberController.text.trim());
                final name = nameController.text.trim();
                final limit = int.tryParse(limitController.text.trim()) ?? 100;

                if (num == null || num < 1 || num > 1000 || name.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'يرجى إدخال رقم مملكة صحيح (1-1000) واسم صحيح.',
                      ),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                  return;
                }

                final newKingdom = KingdomLicenseRecord(
                  id: 'k-$num',
                  kingdomNumber: num,
                  name: name,
                  kingdomOwnerId: ownerIdController.text.trim().isEmpty
                      ? null
                      : ownerIdController.text.trim(),
                  maxPlayersLimit: limit,
                  isActive: true,
                  createdAt: DateTime.now(),
                );

                setState(() => _kingdoms.insert(0, newKingdom));

                await _auditRepo.appendLog(
                  AuditLogEntry(
                    id: 'log-${DateTime.now().millisecondsSinceEpoch}',
                    timestamp: DateTime.now(),
                    actorId: 'owner-admin',
                    actorRole: AppRole.owner,
                    actionType: 'create_kingdom_license',
                    targetEntity: 'kingdom_$num',
                    details:
                        'ترخيص مملكة جديدة رقم $num ($name) بسقف $limit لاعب',
                  ),
                );

                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
                _loadAuditLogs();

                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم إصدار ترخيص المملكة رقم $num بنجاح (محلياً - بانتظار المزامنة السحابية)',
                    ),
                    backgroundColor: AppColors.statusSuccess,
                  ),
                );
              },
              child: const Text('إصدار الترخيص'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handlePopScope(bool didPop, dynamic result) async {
    if (didPop) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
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
    if (_isCheckingAuth) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_isAuthorized) {
      return Scaffold(
        key: const Key('owner_access_denied_scaffold'),
        appBar: AppBar(
          title: const Text('غير مصرح'),
          leading: const BackButton(),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_person,
                  size: 64,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 16),
                const Text(
                  'الوصول محجوب: هذه اللوحة مخصصة لمالك النظام فقط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'يجب تسجيل الدخول بحساب نشط وموثق يحمل دور مالك النظام (Owner). لا تملك صلاحية الوصول إلى تراخيص الممالك أو الاعتمادات أو سجلات التدقيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  key: const Key('owner_access_denied_back_btn'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('العودة للرئيسية'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF475569);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopScope,
      child: Scaffold(
        appBar: PlatformTopHeader(
          title: 'لوحة المالك',
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          showKingdomSelector: false,
          showSyncBadge: false,
          showLogout: true,
          logoutButtonKey: const Key('owner_logout_btn'),
          onBackStep: Navigator.canPop(context)
              ? () => Navigator.of(context).pop()
              : null,
          extraActions: [
            IconButton(
              key: const Key('open_create_code_dialog_btn'),
              tooltip: 'إصدار رمز دعوة أو ربط',
              icon: const Icon(Icons.vpn_key_outlined),
              onPressed: _showCreateInvitationCodeDialog,
            ),
            IconButton(
              tooltip: 'تحديث البيانات',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                _loadPendingUsers();
                _loadAuditLogs();
              },
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppColors.primaryBronze,
            labelColor: AppColors.primaryBronze,
            unselectedLabelColor: textMuted,
            tabs: [
              Tab(
                icon: const Icon(Icons.domain),
                text: 'الممالك والتراخيص (${_kingdoms.length})',
              ),
              Tab(
                icon: const Icon(Icons.how_to_reg),
                text: 'الاعتمادات المعلقة (${_pendingUsers.length})',
              ),
              Tab(
                icon: const Icon(Icons.security),
                text: 'سجل التدقيق (${_auditLogs.length})',
              ),
              const Tab(
                key: Key('owner_evolution_tab'),
                icon: Icon(Icons.table_view_outlined),
                text: 'جداول التطوير والخبراء',
              ),
              const Tab(
                key: Key('owner_definitions_tab'),
                icon: Icon(Icons.category_outlined),
                text: 'الفئات والحقول والحقيبة',
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            // شريط عزل المالك الصارم (Owner Isolation Banner)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: AppColors.statusWarning.withValues(alpha: 0.12),
              child: Row(
                children: [
                  const Icon(Icons.shield, color: AppColors.statusWarning, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'نطاق صلاحية المالك: مخصص حصرياً للرقابة الإدارية، التراخيص، وإدارة الممالك، دون التدخل في قلاع وبيانات اللاعبين التكتيكية.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.statusWarning
                            : Colors.brown.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // بطاقات مؤشرات الأداء السريعة (KPIs)
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                children: [
                  Expanded(
                    child: _buildKpiCard(
                      title: 'الممالك المرخصة',
                      value: '${_kingdoms.length}',
                      icon: Icons.castle,
                      color: AppColors.primaryBronze,
                      cardBg: cardBg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiCard(
                      title: 'طلبات التفعيل',
                      value: '${_pendingUsers.length}',
                      icon: Icons.hourglass_top,
                      color: AppColors.statusWarning,
                      cardBg: cardBg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildKpiCard(
                      title: 'عمليات التدقيق',
                      value: '${_auditLogs.length}',
                      icon: Icons.history_edu,
                      color: AppColors.statusSuccess,
                      cardBg: cardBg,
                    ),
                  ),
                ],
              ),
            ),

            // مؤشرات مراقبة المنصة (الميزات، الحصص، المزامنة، العزل، Rate Limiting)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    key: const Key('owner_monitor_features_chip'),
                    avatar: const Icon(Icons.tune, size: 16),
                    label: Text(
                      'الميزات المسجلة: ${_livePlatformMetrics?['registered_features_count'] ?? UnifiedFeatureService.instance.specs.length}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: _openOwnerFeatureRegistryDialog,
                  ),
                  Chip(
                    key: const Key('owner_monitor_quota_chip'),
                    label: Text(
                      _livePlatformMetrics == null
                          ? 'سعة اللاعبين: ${_kingdoms.fold<int>(0, (s, k) => s + k.maxPlayersLimit)}'
                          : 'العضويات النشطة: ${_livePlatformMetrics!['active_memberships_count']} • السعة: ${_kingdoms.fold<int>(0, (s, k) => s + k.maxPlayersLimit)}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  Chip(
                    key: const Key('owner_monitor_health_chip'),
                    label: Text(
                      _livePlatformMetrics == null
                          ? 'القياس الحي: غير متاح (وضع محلي) • عزل الممالك مفعل'
                          : 'الطلبات (24س): ${_livePlatformMetrics!['requests_24h']} • تجاوزات Rate Limit: ${_livePlatformMetrics!['rate_limited_24h']} • زمن الاستجابة: ${_livePlatformMetrics!['avg_latency_ms_24h']}ms',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),

            // محتوى التبويبات
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                controller: _tabController,
                children: [
                  _buildKingdomsTab(cardBg, textMuted),
                  _buildPendingUsersTab(cardBg, textMuted),
                  _buildAuditTrailTab(cardBg, textMuted),
                  const OwnerEvolutionManagementTab(),
                  const OwnerDefinitionsManagerTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required Color cardBg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 16, color: color),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // التبويب 1: الممالك والتراخيص
  Widget _buildKingdomsTab(Color cardBg, Color textMuted) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'سجل الممالك المرخصة في النظام',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            ElevatedButton.icon(
              key: const Key('add_kingdom_license_button'),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('إصدار ترخيص جديد'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
              ),
              onPressed: _showCreateKingdomDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._kingdoms.map((k) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primaryBronze.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primaryBronze.withValues(
                    alpha: 0.15,
                  ),
                  child: Text(
                    '#${k.kingdomNumber}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            k.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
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
                              'محلي (بانتظار المزامنة)',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.statusSuccess,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'صاحب المملكة: ${k.kingdomOwnerId ?? 'لم يعين بعد'} | سقف الأعضاء: ${k.maxPlayersLimit}',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // التبويب 2: الحسابات والاعتمادات المعلقة
  Widget _buildPendingUsersTab(Color cardBg, Color textMuted) {
    if (_isLoadingPending) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_pendingUsers.isEmpty && _kingdomOwnerRequests.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, size: 48, color: textMuted),
            const SizedBox(height: 12),
            const Text(
              'لا توجد حسابات معلقة بانتظار الاعتماد',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'جميع طلبات التسجيل مفعلة ومعتمدة حالياً.',
              style: TextStyle(fontSize: 12, color: textMuted),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_kingdomOwnerRequests.isNotEmpty) ...[
          Row(
            children: [
              const Icon(
                Icons.castle,
                color: AppColors.primaryBronze,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'طلبات اعتماد أصحاب الممالك (${_kingdomOwnerRequests.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._kingdomOwnerRequests.map(
            (r) => _buildKingdomOwnerRequestCard(r, cardBg, textMuted),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
        ],
        if (_pendingUsers.isNotEmpty) ...[
          if (_kingdomOwnerRequests.isNotEmpty) ...[
            Text(
              'حسابات الأعضاء واللاعبين المعلقة (${_pendingUsers.length})',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
          ],
          ..._pendingUsers.map(
            (u) => _buildPendingUserCard(u, cardBg, textMuted),
          ),
        ],
      ],
    );
  }

  Widget _buildKingdomOwnerRequestCard(
    KingdomOwnerApprovalRequest req,
    Color cardBg,
    Color textMuted,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.6),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shield, color: AppColors.primaryBronze),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'طلب اعتماد صاحب المملكة #${req.kingdomId}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  req.status.label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'مقدم الطلب: ${req.userEmail} ${req.userDisplayName != null ? "(${req.userDisplayName})" : ""}',
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          if (req.notes != null && req.notes!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'ملاحظات: ${req.notes}',
              style: TextStyle(fontSize: 12, color: textMuted),
            ),
          ],
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: Key('reject_kd_request_${req.id}'),
                onPressed: () => _rejectKingdomOwnerRequest(req),
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                child: const Text('رفض الطلب'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                key: Key('approve_kd_request_${req.id}'),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('قبول واعتماد صاحب مملكة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.statusSuccess,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _approveKingdomOwnerRequest(req),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPendingUserCard(
    PendingApprovalUser u,
    Color cardBg,
    Color textMuted,
  ) {
    final selectedRole = _selectedRoles[u.id] ?? AppRole.player;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.statusWarning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person_pin, color: AppColors.statusWarning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  u.displayName ?? u.email,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.statusWarning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'معلق',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.statusWarning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'البريد: ${u.email} | معرف اللعبة: ${u.inGameUid ?? "غير مسجل"}',
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          const Divider(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('تعيين الدور:', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 8),
                  DropdownButton<AppRole>(
                    value: selectedRole,
                    isDense: true,
                    items: const [
                      DropdownMenuItem(
                        value: AppRole.player,
                        child: Text('لاعب (Player)'),
                      ),
                      DropdownMenuItem(
                        value: AppRole.coordinator,
                        child: Text('منسق (Coordinator)'),
                      ),
                      DropdownMenuItem(
                        value: AppRole.kingdomOwner,
                        child: Text('صاحب مملكة (Kingdom Owner)'),
                      ),
                      DropdownMenuItem(
                        value: AppRole.assistantCoordinator,
                        child: Text('مساعد منسق (Assistant)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedRoles[u.id] = val);
                      }
                    },
                  ),
                ],
              ),
              ElevatedButton(
                key: Key('approve_user_${u.id}'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.statusSuccess,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => _approveUser(u),
                child: const Text('اعتماد وتفعيل'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _approveKingdomOwnerRequest(
    KingdomOwnerApprovalRequest req,
  ) async {
    final currentOwnerId =
        SupabaseAuthService.instance.currentAuthUser?.id ?? 'system-owner';
    await KingdomApprovalService().approveRequest(
      requestId: req.id,
      reviewerId: currentOwnerId,
    );

    await _auditRepo.appendLog(
      AuditLogEntry(
        id: 'log-${DateTime.now().millisecondsSinceEpoch}',
        timestamp: DateTime.now(),
        actorId: currentOwnerId,
        actorRole: AppRole.owner,
        actionType: 'approve_kingdom_owner_request',
        targetEntity: req.userId,
        details:
            'اعتماد طلب صاحب المملكة #${req.kingdomId} للمستخدم ${req.userEmail}',
      ),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم اعتماد حساب ${req.userEmail} كصاحب للمملكة #${req.kingdomId} بنجاح',
          ),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
      _loadPendingUsers();
      _loadAuditLogs();
    }
  }

  Future<void> _rejectKingdomOwnerRequest(
    KingdomOwnerApprovalRequest req,
  ) async {
    final currentOwnerId =
        SupabaseAuthService.instance.currentAuthUser?.id ?? 'system-owner';
    await KingdomApprovalService().rejectRequest(
      requestId: req.id,
      reviewerId: currentOwnerId,
      reason: 'تم الرفض بواسطة مالك النظام بعد المراجعة التدقيقية',
    );

    await _auditRepo.appendLog(
      AuditLogEntry(
        id: 'log-${DateTime.now().millisecondsSinceEpoch}',
        timestamp: DateTime.now(),
        actorId: currentOwnerId,
        actorRole: AppRole.owner,
        actionType: 'reject_kingdom_owner_request',
        targetEntity: req.userId,
        details:
            'رفض طلب صاحب المملكة #${req.kingdomId} للمستخدم ${req.userEmail}',
      ),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم رفض طلب اعتماد المملكة #${req.kingdomId}'),
          backgroundColor: Colors.redAccent,
        ),
      );
      _loadPendingUsers();
      _loadAuditLogs();
    }
  }

  void _showCreateInvitationCodeDialog() {
    String selectedRole = 'player';
    String kingdomNumber = '1001';
    int durationDays = 7;
    bool isInstantOneMinute = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.vpn_key_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('إصدار كود دعوة / ربط سريع'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تحديد الدور المستهدف:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                DropdownButton<String>(
                  value: selectedRole,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: 'player',
                      child: Text('لاعب (Player)'),
                    ),
                    DropdownMenuItem(
                      value: 'coordinator',
                      child: Text('منسق (Coordinator)'),
                    ),
                    DropdownMenuItem(
                      value: 'assistant',
                      child: Text('مساعد منسق (Assistant)'),
                    ),
                    DropdownMenuItem(
                      value: 'kingdom_owner',
                      child: Text('صاحب مملكة (Kingdom Owner)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedRole = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'رقم المملكة المستهدفة',
                    border: OutlineInputBorder(),
                  ),
                  controller: TextEditingController(text: kingdomNumber),
                  onChanged: (v) => kingdomNumber = v,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text('رمز ربط سريع (دقيقة واحدة فقط)'),
                  subtitle: const Text(
                    'ينتهي تلقائياً خلال 60 ثانية لضمان أمان الربط',
                  ),
                  value: isInstantOneMinute,
                  onChanged: (val) =>
                      setDialogState(() => isInstantOneMinute = val),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                final record = isInstantOneMinute
                    ? await _authService.createFastLinkingCode(
                        kingdomId: kingdomNumber,
                        targetRole: selectedRole,
                      )
                    : await _authService.createInvitation(
                        kingdomId: kingdomNumber,
                        targetRole: selectedRole,
                        duration: Duration(days: durationDays),
                      );

                await _auditRepo.appendLog(
                  AuditLogEntry(
                    id: 'log-${DateTime.now().millisecondsSinceEpoch}',
                    timestamp: DateTime.now(),
                    actorId: 'owner-admin',
                    actorRole: AppRole.owner,
                    actionType: 'create_invitation_code',
                    targetEntity: kingdomNumber,
                    details:
                        'إصدار رمز دعوة للدور $selectedRole للمملكة $kingdomNumber (صلاحية: ${isInstantOneMinute ? "دقيقة واحدة" : "$durationDays أيام"})',
                  ),
                );

                if (!mounted) return;
                showDialog(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('تم توليد الرمز بنجاح'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'الرمز ذو استخدام واحد ومقيد بالنطاق المحدد:',
                        ),
                        const SizedBox(height: 12),
                        SelectableText(
                          record.rawCode ?? '',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                            color: AppColors.primaryBronze,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'ينتهي في: ${record.expiresAt.toLocal().toString().split(".")[0]}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      ElevatedButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('إغلاق'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('توليد الرمز'),
            ),
          ],
        ),
      ),
    );
  }

  // التبويب 3: سجل التدقيق الأمني
  Widget _buildAuditTrailTab(Color cardBg, Color textMuted) {
    if (_isLoadingAudit) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_auditLogs.isEmpty) {
      return Center(
        child: Text(
          'لا توجد عمليات مسجلة في سجل التدقيق الأمني حالياً.',
          style: TextStyle(fontSize: 13, color: textMuted),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _auditLogs.length,
      itemBuilder: (context, index) {
        final entry = _auditLogs[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    entry.actionType,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                  Text(
                    '${entry.timestamp.hour.toString().padLeft(2, '0')}:${entry.timestamp.minute.toString().padLeft(2, '0')}:${entry.timestamp.second.toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(entry.details, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 2),
              Text(
                'الفاعل: ${entry.actorId}',
                style: TextStyle(fontSize: 11, color: textMuted),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openOwnerFeatureRegistryDialog() {
    final svc = UnifiedFeatureService.instance;
    int selectedKingdom = _kingdoms.isNotEmpty ? _kingdoms.first.kingdomNumber : 1205;
    Future<List<OwnerFeatureUsageMetric>> metricsFuture =
        svc.fetchOwnerUsageMetricsFromCloud();
    svc.hydrateFromCloud(kingdomNumber: selectedKingdom);

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('سجل الميزات ومؤشرات الاستخدام (الأونر)'),
            content: SizedBox(
              width: 520,
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text('المملكة:', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      DropdownButton<int>(
                        value: selectedKingdom,
                        items: (_kingdoms.isEmpty
                                ? [1205]
                                : _kingdoms.map((k) => k.kingdomNumber).toList())
                            .map((kdNum) => DropdownMenuItem(value: kdNum, child: Text('مملكة #$kdNum')))
                            .toList(),
                        onChanged: (val) async {
                          if (val != null) {
                            selectedKingdom = val;
                            await svc.hydrateFromCloud(kingdomNumber: val);
                            setDialogState(() {
                              metricsFuture = svc.fetchOwnerUsageMetricsFromCloud();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: FutureBuilder<List<OwnerFeatureUsageMetric>>(
                      future: metricsFuture,
                      builder: (context, snapshot) {
                        final metrics =
                            snapshot.data ?? svc.getOwnerFeatureUsageMetrics();
                        final metricsByKey = {
                          for (final m in metrics) m.featureKey: m,
                        };
                        return ListView.builder(
                          itemCount: svc.registeredSpecs.length,
                          itemBuilder: (_, i) {
                            final spec = svc.registeredSpecs[i];
                            final metric = metricsByKey[spec.featureKey];
                            final enabled = svc.isFeatureEnabledForKingdom(
                              kingdomNumber: selectedKingdom,
                              featureKey: spec.featureKey,
                            );
                            return SwitchListTile(
                              dense: true,
                              value: enabled,
                              title: Text(spec.displayName),
                              subtitle: Text(
                                '${spec.featureKey} • الحالة: ${spec.status.name} • '
                                'لاعبون: ${metric?.activePlayersCount ?? 0} • '
                                'إدخالات: ${metric?.totalEntriesCount ?? 0} • '
                                'أخطاء: ${metric?.errorCount ?? 0}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onChanged: (next) async {
                                await svc.setKingdomFeatureEnabled(
                                  kingdomNumber: selectedKingdom,
                                  featureKey: spec.featureKey,
                                  enabled: next,
                                );
                                setDialogState(() {});
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
            ],
          );
        },
      ),
    );
  }
}
