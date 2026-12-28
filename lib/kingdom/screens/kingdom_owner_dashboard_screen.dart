import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/models/approval_models.dart';
import '../../auth/services/hierarchical_invite_service.dart';
import '../../auth/services/kingdom_approval_service.dart';
import '../../coordinator/models/coordinator_army_models.dart';
import '../../coordinator/screens/coordinator_workspace_screen.dart';
import '../../coordinator/services/coordinator_army_repository.dart';
import '../../coordinator/widgets/coordinator_data_requests_panel.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../features/models/unified_feature_models.dart';
import '../../features/services/unified_feature_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../../war/screens/war_management_screen.dart';

/// شاشة لوحة قيادة صاحب المملكة (Kingdom Owner Dashboard)
/// تطبق بدقة:
/// 1. إدارة مملكته حصراً (تعيين المنسقين، متابعة المساعدين، وإدارة الأعضاء).
/// 2. عزل الممالك الصارم: لا يستطيع إدارة أي مملكة أخرى أو الاطلاع على بياناتها.
/// 3. عدم منحه صلاحيات المالك العامة (Owner Platform Management).
/// 4. متابعة طلبات البيانات والاستجابات الميدانية ورؤية ملخص الجيش المشترك للمملكة.
class KingdomOwnerDashboardScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final int? overrideKingdomNumber;
  final SupabaseAuthService? authService;
  final CoordinatorArmyRepository? armyRepository;

  const KingdomOwnerDashboardScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.overrideKingdomNumber,
    this.authService,
    this.armyRepository,
  });

  @override
  State<KingdomOwnerDashboardScreen> createState() =>
      _KingdomOwnerDashboardScreenState();
}

class _KingdomOwnerDashboardScreenState
    extends State<KingdomOwnerDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final SupabaseAuthService _authService;
  late final CoordinatorArmyRepository _armyRepo;
  late final int _effectiveKingdom;

  List<Map<String, String>> _coordinators = [];
  List<CoordinatorArmyRecord> _sharedArmyRecords = [];
  List<KingdomJoinRequest> _pendingJoinRequests = [];
  bool _isLoading = true;
  bool _isLoadingJoinRequests = false;
  bool _joinRequestsOpen = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _authService = widget.authService ?? SupabaseAuthService.instance;
    _armyRepo = widget.armyRepository ?? LocalCoordinatorArmyRepository();
    _effectiveKingdom =
        widget.overrideKingdomNumber ??
        ActiveKingdomService.instance.activeKingdomNumber ??
        1205;

    _loadData();
    _loadJoinRequests();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<List<Map<String, String>>> _fetchCoordinators() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'intiqam_shared_k${_effectiveKingdom}_coordinators_v1';
    final raw = prefs.getStringList(key) ?? [];
    final list = <Map<String, String>>[];
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item) as Map<String, dynamic>;
        list.add(decoded.map((k, v) => MapEntry(k, v.toString())));
      } catch (_) {}
    }
    return list;
  }

  Future<void> _saveCoordinator(String uid, String name) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'intiqam_shared_k${_effectiveKingdom}_coordinators_v1';
    final list = await _fetchCoordinators();
    list.removeWhere((c) => c['uid'] == uid);
    list.insert(0, {
      'uid': uid,
      'name': name.isNotEmpty ? name : 'منسق المملكة',
      'assigned_at': DateTime.now().toIso8601String(),
    });
    await prefs.setStringList(key, list.map((c) => jsonEncode(c)).toList());

    // محاولة المزامنة السحابية إلى user_roles في Supabase إذا كان متصلاً
    try {
      if (SupabaseService.isInitialized && _authService.isAuthenticated) {
        final client = SupabaseService.client;
        if (client != null) {
          await client.from('user_roles').upsert({
            'user_id': uid,
            'role': 'coordinator',
            'scope_kingdom_id': _effectiveKingdom.toString(),
          });
        }
      }
    } catch (e) {
      debugPrint(
        'ℹ️ [KingdomOwner] حفظ محلي ناجح للمنسق، تعذر التحديث السحابي: $e',
      );
    }
  }

  Future<void> _revokeCoordinator(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'intiqam_shared_k${_effectiveKingdom}_coordinators_v1';
    final list = await _fetchCoordinators();
    list.removeWhere((c) => c['uid'] == uid);
    await prefs.setStringList(key, list.map((c) => jsonEncode(c)).toList());

    // محاولة الحذف السحابي من user_roles في Supabase إذا كان متصلاً
    try {
      if (SupabaseService.isInitialized && _authService.isAuthenticated) {
        final client = SupabaseService.client;
        if (client != null) {
          await client
              .from('user_roles')
              .delete()
              .eq('user_id', uid)
              .eq('role', 'coordinator')
              .eq('scope_kingdom_id', _effectiveKingdom.toString());
        }
      }
    } catch (e) {
      debugPrint(
        'ℹ️ [KingdomOwner] إلغاء محلي ناجح للمنسق، تعذر الحذف السحابي: $e',
      );
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final coords = await _fetchCoordinators();
      final army = await _armyRepo.getAllRecords(
        kingdomNumber: _effectiveKingdom,
      );

      if (mounted) {
        setState(() {
          _coordinators = coords;
          _sharedArmyRecords = army;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

    Future<void> _loadJoinRequests() async {
    setState(() => _isLoadingJoinRequests = true);
    try {
      final requests = await KingdomApprovalService.instance
          .fetchPendingJoinRequestsForKingdom(_effectiveKingdom);
      final isOpen = await _authService.isJoinRequestsOpen(_effectiveKingdom);
      if (mounted) {
        setState(() {
          _pendingJoinRequests = requests;
          _joinRequestsOpen = isOpen;
          _isLoadingJoinRequests = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingJoinRequests = false);
    }
  }

  Future<void> _approveJoinRequest(KingdomJoinRequest req) async {
    try {
      await KingdomApprovalService.instance.approveJoinRequest(
        requestId: req.id,
        reviewerId: _authService.currentSession.userId,
        assignedRole: AppRole.player,
      );
      await _loadJoinRequests();
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم اعتماد انضمام (${req.userDisplayName ?? req.userEmail}) لمملكة $_effectiveKingdom بنجاح.',
          ),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر اعتماد الطلب: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _showRejectJoinDialog(KingdomJoinRequest req) async {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.person_remove_outlined, color: Colors.redAccent),
              SizedBox(width: 8),
              Text('رفض طلب الانضمام للمملكة'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'هل أنت متأكد من رفض طلب انضمام ${req.userDisplayName ?? req.userEmail}؟',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('reject_join_reason_input'),
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'سبب الرفض (اختياري)',
                  hintText: 'مثال: عدم استيفاء الشروط أو اكتمال المقاعد',
                  border: OutlineInputBorder(),
                  isDense: true,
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
              key: const Key('confirm_reject_join_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final reason = reasonController.text.trim();
                await KingdomApprovalService.instance.rejectJoinRequest(
                  requestId: req.id,
                  reviewerId: _authService.currentSession.userId,
                  reason: reason.isNotEmpty ? reason : 'تم رفض الطلب بواسطة صاحب المملكة',
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _loadJoinRequests();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم رفض طلب انضمام ${req.userDisplayName ?? req.userEmail}.',
                    ),
                    backgroundColor: Colors.grey.shade700,
                  ),
                );
              },
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
  }

void _showAssignCoordinatorDialog() {
    final uidController = TextEditingController();
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.person_add_alt_1, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('تعيين منسق جديد للمملكة'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('assign_coordinator_uid_input'),
                controller: uidController,
                decoration: const InputDecoration(
                  labelText: 'معرف المستخدم أو اللاعب (UID)',
                  hintText: 'مثال: coord_user_1205',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('assign_coordinator_name_input'),
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم المعروض للمنسق',
                  hintText: 'مثال: منسق الفرسان',
                  border: OutlineInputBorder(),
                  isDense: true,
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
              key: const Key('confirm_assign_coordinator_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final uid = uidController.text.trim();
                final name = nameController.text.trim();
                if (uid.isEmpty) return;

                await _saveCoordinator(uid, name);
                await _authService.approveUserAccount(
                  userId: uid,
                  role: AppRole.coordinator,
                );

                if (ctx.mounted) Navigator.of(ctx).pop();
                await _loadData();

                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم تعيين $name ($uid) منسقاً للمملكة $_effectiveKingdom بنجاح.',
                    ),
                    backgroundColor: AppColors.statusSuccess,
                  ),
                );
              },
              child: const Text('تأكيد التعيين'),
            ),
          ],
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
      appBar: PlatformTopHeader(
        title: 'لوحة صاحب المملكة — مملكة $_effectiveKingdom',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        showKingdomSelector: false,
        showSyncBadge: false,
        showLogout: true,
        logoutButtonKey: const Key('kingdom_owner_logout_btn'),
        onBackStep: Navigator.canPop(context)
            ? () => Navigator.of(context).pop()
            : null,
        extraActions: [
          IconButton(
            key: const Key('kingdom_owner_wars_btn'),
            tooltip: 'حروب المملكة ومصفوفة المعركة',
            icon: const Icon(Icons.military_tech_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WarManagementScreen(
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                    overrideRole: AppRole.kingdomOwner,
                  ),
                ),
              );
            },
          ),
          IconButton(
            key: const Key('coordinator_admin_panel_btn'),
            tooltip: 'مساحة عمل المنسق والطاقم',
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CoordinatorWorkspaceScreen(
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadData();
              _loadJoinRequests();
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
            const Tab(
              icon: Icon(Icons.shield_outlined),
              text: 'المنسقون والمساعدون',
            ),
            Tab(
              key: const Key('kingdom_owner_join_requests_tab'),
              icon: const Icon(Icons.how_to_reg_outlined),
              text: 'طلبات الانضمام (${_pendingJoinRequests.length})',
            ),
            const Tab(
              icon: Icon(Icons.assignment_outlined),
              text: 'طلبات البيانات والمهام',
            ),
            const Tab(
              icon: Icon(Icons.groups_outlined),
              text: 'جيش المملكة واللقطات',
            ),
            const Tab(
              key: Key('kingdom_owner_settings_tab'),
              icon: Icon(Icons.tune_outlined),
              text: 'المملكة والميزات',
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              controller: _tabController,
              children: [
                // 1. تبويب المنسقين والمساعدين
                _buildCoordinatorsTab(cardBg, borderColor, textMuted),

                // 2. تبويب طلبات الانضمام والاعتمادات
                _buildJoinRequestsTab(cardBg, borderColor, textMuted),

                // 3. تبويب طلبات البيانات والمهام
                SingleChildScrollView(
                  child: CoordinatorDataRequestsPanel(
                    kingdomNumber: _effectiveKingdom,
                    coordinatorId: _authService.currentSession.userId,
                    coordinatorName: _authService.currentSession.email
                        .split('@')
                        .first,
                  ),
                ),

                // 4. تبويب جيش المملكة واللقطات
                _buildArmyOverviewTab(cardBg, borderColor, textMuted),

                // 5. تبويب بيانات المملكة والميزات والحدود
                _buildKingdomSettingsAndFeaturesTab(
                  cardBg,
                  borderColor,
                  textMuted,
                ),
              ],
            ),
    );
  }

  Widget _buildCoordinatorsTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              const Text(
                'المنسقون المعتمدون في المملكة',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              OutlinedButton.icon(
                key: const Key('ko_create_member_invite_btn'),
                icon: const Icon(Icons.vpn_key_outlined, size: 16),
                label: const Text('دعوة عضو'),
                onPressed: _showCreateMemberInviteDialog,
              ),
              OutlinedButton.icon(
                key: const Key('ko_level_bounds_btn'),
                icon: const Icon(Icons.tune_outlined, size: 16),
                label: const Text('حدود الماكس'),
                onPressed: _showLevelBoundsDialog,
              ),
              ElevatedButton.icon(
                key: const Key('assign_coordinator_btn'),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('تعيين منسق'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                ),
                onPressed: _showAssignCoordinatorDialog,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_coordinators.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Center(
                child: Text(
                  'لم يتم تعيين منسقين ميدانيين في المملكة $_effectiveKingdom بعد.',
                  style: TextStyle(color: textMuted, fontSize: 13),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: _coordinators.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final c = _coordinators[idx];
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.military_tech,
                              color: AppColors.primaryBronze,
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c['name'] ?? 'منسق',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'المعرف: ${c['uid'] ?? c['id']}',
                                  style: TextStyle(
                                    color: textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'نشط',
                                style: TextStyle(
                                  color: Colors.green,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              key: Key('revoke_coord_${c['uid'] ?? c['id']}'),
                              tooltip: 'إلغاء تعيين المنسق',
                              icon: const Icon(
                                Icons.person_remove_outlined,
                                color: Colors.redAccent,
                                size: 20,
                              ),
                              onPressed: () async {
                                await _revokeCoordinator(
                                  c['uid'] ?? c['id'] ?? '',
                                );
                                await _loadData();
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

    Widget _buildJoinRequestsTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    if (_isLoadingJoinRequests) {
      return const Center(child: CircularProgressIndicator());
    }
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'طلبات الانضمام والاعتماد لمملكة $_effectiveKingdom',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_pendingJoinRequests.length} طلبات معلقة',
                  style: const TextStyle(
                    color: AppColors.primaryBronze,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            key: const Key('ko_join_requests_open_switch'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            tileColor: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: borderColor),
            ),
            title: const Text(
              'فتح طلبات الانضمام للمملكة',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              _joinRequestsOpen
                  ? 'طلبات الانضمام مفتوحة حالياً (بجانب أكواد الدعوة)'
                  : 'طلبات الانضمام مغلقة — الدخول عبر أكواد الدعوة فقط',
              style: TextStyle(fontSize: 11, color: textMuted),
            ),
            value: _joinRequestsOpen,
            onChanged: (val) async {
              setState(() => _joinRequestsOpen = val);
              await _authService.setJoinRequestsOpen(
                kingdomNumber: _effectiveKingdom,
                isOpen: val,
              );
            },
          ),
          const SizedBox(height: 14),
          if (_pendingJoinRequests.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Center(
                child: Text(
                  'لا توجد طلبات انضمام جديدة بانتظار الاعتماد لمملكة $_effectiveKingdom حالياً.',
                  style: TextStyle(color: textMuted, fontSize: 13),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: _pendingJoinRequests.length,
                separatorBuilder: (context, index) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final req = _pendingJoinRequests[idx];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: AppColors.primaryBronze,
                              radius: 18,
                              child: Icon(Icons.person, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    req.userDisplayName ?? req.userEmail,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'البريد: ${req.userEmail} • طلب بتاريخ: ${_formatDate(req.requestedAt)}',
                                    style: TextStyle(fontSize: 12, color: textMuted),
                                  ),
                                  if (req.notes != null && req.notes!.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'ملاحظة اللاعب: ${req.notes}',
                                      style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              key: Key('reject_join_${req.id}'),
                              icon: const Icon(Icons.close, size: 16, color: Colors.redAccent),
                              label: const Text('رفض الطلب', style: TextStyle(color: Colors.redAccent)),
                              onPressed: () => _showRejectJoinDialog(req),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              key: Key('approve_join_${req.id}'),
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text('اعتماد الحساب كلاعب'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.statusSuccess,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => _approveJoinRequest(req),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

Widget _buildArmyOverviewTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    if (_sharedArmyRecords.isEmpty) {
      return Center(
        child: Text(
          'لا توجد سجلات جيش مشتركة حتى الآن في المملكة $_effectiveKingdom.',
          style: TextStyle(color: textMuted),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _sharedArmyRecords.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (ctx, idx) {
        final r = _sharedArmyRecords[idx];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.castleName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'UID: ${r.playerUid} | القوة: ${(r.combatPower / 1000000).toStringAsFixed(1)}M',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                ],
              ),
              Text(
                '${r.troops.totalTroops} جندي',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBronze,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showLevelBoundsDialog() async {
    final repo = LocalPlayerProfileRepository();
    final current = await repo.getLevelBounds();
    if (!mounted) return;
    final castleCtrl = TextEditingController(text: '${current.maxCastleLevel}');
    final prestigeCtrl = TextEditingController(
      text: '${current.maxPrestigeLevel}',
    );
    final gloryCtrl = TextEditingController(text: '${current.maxGloryLevel}');
    final princeCtrl = TextEditingController(text: '${current.maxPrinceLevel}');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحديد حدود الماكس للمملكة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('ko_max_castle_input'),
                controller: castleCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'حد الماكس للقلعة (1–30)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('ko_max_prestige_input'),
                controller: prestigeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'حد الماكس للهيبة (1–10)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('ko_max_glory_input'),
                controller: gloryCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'حد الماكس لمجد القلعة (1–70)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('ko_max_prince_input'),
                controller: princeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'حد الماكس لمستوى الأمير (1–110)',
                  border: OutlineInputBorder(),
                  isDense: true,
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
          FilledButton(
            key: const Key('ko_save_bounds_btn'),
            onPressed: () async {
              final next = current.copyWith(
                maxCastleLevel:
                    (int.tryParse(castleCtrl.text.trim()) ?? 30).clamp(1, 30),
                maxPrestigeLevel:
                    (int.tryParse(prestigeCtrl.text.trim()) ?? 10).clamp(1, 10),
                maxGloryLevel:
                    (int.tryParse(gloryCtrl.text.trim()) ?? 70).clamp(1, 70),
                maxPrinceLevel:
                    (int.tryParse(princeCtrl.text.trim()) ?? 110).clamp(1, 110),
              );
              await repo.saveLevelBounds(next);
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ حدود الماكس للمملكة.')),
                );
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _showCreateMemberInviteDialog() {
    final emailCtrl = TextEditingController();
    AppRole selectedRole = AppRole.player;
    int ttlHours = 48;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إصدار دعوة عضو للمملكة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'البريد الإلكتروني للمدعو',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AppRole>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(
                    labelText: 'الدور الممنوح',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: AppRole.player, child: Text('لاعب')),
                    DropdownMenuItem(
                      value: AppRole.coordinator,
                      child: Text('منسق'),
                    ),
                    DropdownMenuItem(
                      value: AppRole.assistantCoordinator,
                      child: Text('مساعد منسق'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedRole = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: ttlHours,
                  decoration: const InputDecoration(
                    labelText: 'مدة الصلاحية',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 24, child: Text('24 ساعة')),
                    DropdownMenuItem(value: 48, child: Text('48 ساعة')),
                    DropdownMenuItem(value: 168, child: Text('7 أيام')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => ttlHours = v);
                  },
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
                final email = emailCtrl.text.trim();
                if (email.isEmpty) return;
                Navigator.pop(ctx);
                try {
                  final res = await HierarchicalInviteService.instance
                      .kingdomOwnerCreateMemberInvitation(
                        kingdomId: 'k-$_effectiveKingdom',
                        kingdomNumber: _effectiveKingdom,
                        targetEmail: email,
                        targetRole: selectedRole,
                        ttlHours: ttlHours,
                      );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'تم إصدار الدعوة بنجاح. الرمز: ${res.rawToken}',
                      ),
                    ),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('تعذر إصدار الدعوة: $e'),
                      backgroundColor: AppColors.statusDanger,
                    ),
                  );
                }
              },
              child: const Text('إصدار الدعوة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKingdomSettingsAndFeaturesTab(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final features = UnifiedFeatureService.instance.specs;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'بيانات وإعدادات المملكة #$_effectiveKingdom',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'إدارة الحدود القصوى للمستويات، طلبات الانضمام، والميزات والحقول المتاحة في المملكة دون تجاوز خصوصية المخزون الخاص للاعبين.',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _showLevelBoundsDialog,
                    icon: const Icon(Icons.tune_outlined, size: 16),
                    label: const Text('تعديل حدود الماكس'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showCreateMemberInviteDialog,
                    icon: const Icon(Icons.vpn_key_outlined, size: 16),
                    label: const Text('إصدار دعوة عضو'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('ko_co_owners_btn'),
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text('قادة المملكة #$_effectiveKingdom'),
                          content: const Text(
                            'يدعم النظام تعدد قادة المملكة عبر عضويات الدور (kingdom_owner) مع تسجيل كل صلاحية وإجراء في سجل التدقيق دون تجاوز خصوصية اللاعب.',
                            style: TextStyle(fontSize: 13),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إغلاق'),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: const Icon(Icons.supervisor_account_outlined, size: 16),
                    label: const Text('قادة المملكة'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الحقول والميزات المتاحة (${features.length})',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...features.take(15).map(
                (f) {
                  final enabled = f.status == FeatureLifecycleStatus.active;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      enabled
                          ? Icons.check_circle_outline
                          : Icons.pause_circle_outline,
                      size: 18,
                      color: enabled ? AppColors.statusSuccess : textMuted,
                    ),
                    title: Text(
                      f.displayName,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      'المفتاح: ${f.featureKey} • ${enabled ? "مفعلة" : "معطلة"}',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
