import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme.dart';
import '../models/rbac_models.dart';
import '../services/audit_repository.dart';

/// شاشة إدارة الأدوار والصلاحيات وسجل التدقيق المحلي (Stage 5: Local RBAC & Audit Screen)
/// تدعم:
/// 1. محاكاة وتبديل الدور الحالي للمستخدم محلياً (المالك، صاحب المملكة، المنسق، مساعد المنسق، اللاعب).
/// 2. إدارة وتعيين صلاحيات مساعد المنسق السبع بشكل دقيق مع شروحات عربية واضحة.
/// 3. مفتاح خصوصية اللاعب (Player Privacy Toggle: ON / OFF) مع بيان تأثيره على رؤية المنسق.
/// 4. التحقق واختبار الصلاحيات الحية وفق مصفوفة RBACAuthorityManager (عزل المالك + خصوصية اللاعب).
/// 5. استعراض سجل التدقيق غير القابل للمحو (Append-Only Audit Log) وتسجيل العمليات الحساسة.
class LocalRbacScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const LocalRbacScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<LocalRbacScreen> createState() => _LocalRbacScreenState();
}

class _LocalRbacScreenState extends State<LocalRbacScreen> {
  final AuditRepository _auditRepo = LocalAuditRepository();

  AppRole _currentRole = AppRole.coordinator;
  bool _playerPrivacyEnabled = true;
  Set<AssistantPermission> _assistantPermissions = {
    AssistantPermission.viewPlayerProfiles,
    AssistantPermission.reviewAndApprove,
  };

  List<AuditLogEntry> _auditLogs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final roleName =
        prefs.getString('local_rbac_current_role') ?? AppRole.coordinator.name;
    final privacy = prefs.getBool('local_rbac_player_privacy') ?? true;
    final permsList =
        prefs.getStringList('local_rbac_assistant_perms') ??
        [
          AssistantPermission.viewPlayerProfiles.name,
          AssistantPermission.reviewAndApprove.name,
        ];

    final role = AppRole.values.firstWhere(
      (r) => r.name == roleName,
      orElse: () => AppRole.coordinator,
    );
    final perms = permsList
        .map(
          (p) => AssistantPermission.values.firstWhere(
            (e) => e.name == p,
            orElse: () => AssistantPermission.viewPlayerProfiles,
          ),
        )
        .toSet();

    final logs = await _auditRepo.getAuditLogs();

    if (mounted) {
      setState(() {
        _currentRole = role;
        _playerPrivacyEnabled = privacy;
        _assistantPermissions = perms;
        _auditLogs = logs;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('local_rbac_current_role', _currentRole.name);
    await prefs.setBool('local_rbac_player_privacy', _playerPrivacyEnabled);
    await prefs.setStringList(
      'local_rbac_assistant_perms',
      _assistantPermissions.map((e) => e.name).toList(),
    );
  }

  Future<void> _recordAuditAction(
    String actionType,
    String target,
    String details,
  ) async {
    final entry = AuditLogEntry(
      id: 'audit_${DateTime.now().millisecondsSinceEpoch}',
      actorId: 'user_${_currentRole.name}',
      actorRole: _currentRole,
      actionType: actionType,
      targetEntity: target,
      details: details,
      timestamp: DateTime.now(),
    );
    await _auditRepo.appendLog(entry);
    final logs = await _auditRepo.getAuditLogs();
    if (mounted) {
      setState(() {
        _auditLogs = logs;
      });
    }
  }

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
      appBar: AppBar(
        leading: Navigator.canPop(context)
            ? const BackButton()
            : null,
        title: const Text('الأدوار والصلاحيات والتدقيق'),
        actions: [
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
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
                    ),
                    children: [
                      // 1. بطاقة الدور النشط الحالي
                      _buildCurrentRoleCard(cardBg, borderColor, textMuted),
                      const SizedBox(height: 16),

                      // 2. بطاقة خصوصية اللاعب وعزل المالك
                      _buildPrivacyAndIsolationCard(
                        cardBg,
                        borderColor,
                        textMuted,
                      ),
                      const SizedBox(height: 16),

                      // 3. بطاقة صلاحيات مساعد المنسق
                      _buildAssistantPermissionsCard(
                        cardBg,
                        borderColor,
                        textMuted,
                      ),
                      const SizedBox(height: 16),

                      // 4. بطاقة سجل التدقيق (Audit Trail)
                      _buildAuditTrailCard(cardBg, borderColor, textMuted),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildCurrentRoleCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  '1. الدور النشط الحالي في الجلسة',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _getRoleLabel(_currentRole),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'محاكاة محلية للأدوار لتجربة مصفوفة الصلاحيات وقاعدة عزل المالك قبل تفعيل المصادقة السحابية في المرحلة F.',
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<AppRole>(
            key: const Key('active_role_dropdown'),
            initialValue: _currentRole,
            decoration: const InputDecoration(
              labelText: 'اختر دورك الحالي للمعاينة',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: AppRole.values.map((r) {
              return DropdownMenuItem(value: r, child: Text(_getRoleLabel(r)));
            }).toList(),
            onChanged: (val) async {
              if (val != null) {
                setState(() => _currentRole = val);
                await _saveSettings();
                await _recordAuditAction(
                  'switch_role',
                  'session',
                  'تم التبديل إلى دور ${_getRoleLabel(val)}',
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyAndIsolationCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    // Check access with Authority Manager
    final canAccessOtherPlayer =
        RBACAuthorityManager.canAccessPlayerTacticalRecords(
          viewerRole: _currentRole,
          viewerId: 'viewer_1',
          targetPlayerId: 'target_player_99',
          isPlayerPrivacyEnabled: _playerPrivacyEnabled,
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: canAccessOtherPlayer
              ? AppColors.statusSuccess
              : AppColors.statusWarning,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  '2. خصوصية اللاعب وقاعدة عزل المالك',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              Switch(
                key: const Key('player_privacy_switch'),
                value: _playerPrivacyEnabled,
                onChanged: (val) async {
                  setState(() => _playerPrivacyEnabled = val);
                  await _saveSettings();
                  await _recordAuditAction(
                    'toggle_privacy',
                    'player_castle',
                    val
                        ? 'تم تفعيل خصوصية القلعة (حجب عن المنسق)'
                        : 'تم إيقاف الخصوصية (مشاركة مع المنسق)',
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _playerPrivacyEnabled
                ? 'مفتاح الخصوصية [مفعل ON]: بيانات القلعة والسجلات محجوبة تماماً عن المنسق والمساعد، ومقتصرة على صاحبها.'
                : 'مفتاح الخصوصية [معطل OFF]: مسموح للمنسق وصاحب المملكة بالاطلاع على السجلات الميدانية.',
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          const Divider(height: 20),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: canAccessOtherPlayer
                  ? AppColors.statusSuccess.withValues(alpha: 0.1)
                  : AppColors.statusWarning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  canAccessOtherPlayer
                      ? Icons.lock_open_outlined
                      : Icons.lock_outline,
                  size: 20,
                  color: canAccessOtherPlayer
                      ? AppColors.statusSuccess
                      : AppColors.statusWarning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    canAccessOtherPlayer
                        ? 'النتيجة البرمجية: مسموح لدورك الحالي (${_getRoleLabel(_currentRole)}) بالاطلاع.'
                        : _currentRole == AppRole.owner
                        ? 'النتيجة البرمجية: محظور (قاعدة عزل المالك: المالك لا يقرأ سجلات قلاع اللاعبين الخاصة).'
                        : 'النتيجة البرمجية: محظور الوصول لدورك الحالي (${_getRoleLabel(_currentRole)}).',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: canAccessOtherPlayer
                          ? AppColors.statusSuccess
                          : AppColors.statusWarning,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssistantPermissionsCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '3. الصلاحيات التفصيلية لمساعد المنسق',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              Text(
                '${_assistantPermissions.length} من 7',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.primaryBronze,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'الصلاحيات الدقيقة التي يمنحها المنسق لمساعده الميداني، مع منع أي صلاحية افتراضية غير مصرح بها.',
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          const SizedBox(height: 10),
          ...AssistantPermission.values.map((perm) {
            final isGranted = _assistantPermissions.contains(perm);
            return Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _getAssistantPermissionLabel(perm),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                value: isGranted,
                onChanged: (val) async {
                  setState(() {
                    if (val == true) {
                      _assistantPermissions.add(perm);
                    } else {
                      _assistantPermissions.remove(perm);
                    }
                  });
                  await _saveSettings();
                  await _recordAuditAction(
                    'update_permission',
                    'assistant',
                    '${val == true ? "منح" : "سحب"} صلاحية ${_getAssistantPermissionLabel(perm)}',
                  );
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildAuditTrailCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '4. سجل التدقيق المحلي (Append-Only)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              Text(
                '${_auditLogs.length} عملية',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'سجل لا يُحذف يوثّق العمليات الحساسة (تغيير الأدوار، تحديث الصلاحيات، تبديل الخصوصية).',
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          const SizedBox(height: 12),
          if (_auditLogs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'لا توجد عمليات مسجلة بعد في سجل التدقيق.',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
            )
          else
            ..._auditLogs.take(8).map((log) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.history_toggle_off,
                      size: 18,
                      color: AppColors.primaryBronze,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                log.details,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${log.timestamp.hour}:${log.timestamp.minute.toString().padLeft(2, '0')}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'المنفذ: ${log.actorId} • الإجراء: ${log.actionType}',
                            style: TextStyle(fontSize: 11, color: textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  String _getRoleLabel(AppRole role) {
    switch (role) {
      case AppRole.owner:
        return 'مالك النظام (Owner)';
      case AppRole.kingdomOwner:
        return 'صاحب المملكة';
      case AppRole.coordinator:
        return 'المنسق الميداني';
      case AppRole.assistantCoordinator:
        return 'مساعد المنسق';
      case AppRole.player:
        return 'لاعب';
      case AppRole.temporaryPlayer:
        return 'لاعب مؤقت';
      case AppRole.externalPlayer:
        return 'لاعب خارجي';
      case AppRole.temporaryExternal:
        return 'لاعب خارجي مؤقت';
    }
  }

  String _getAssistantPermissionLabel(AssistantPermission perm) {
    switch (perm) {
      case AssistantPermission.viewPlayerProfiles:
        return 'عرض بيانات وملفات اللاعبين';
      case AssistantPermission.editWarMatrix:
        return 'تعديل مصفوفة وجداول الحرب';
      case AssistantPermission.inputOnBehalf:
        return 'إدخال البيانات نيابة عن لاعبين';
      case AssistantPermission.reviewAndApprove:
        return 'مراجعة واعتماد إدخالات اللقطات';
      case AssistantPermission.manageOpponentData:
        return 'إدارة وتعديل بيانات الخصوم';
      case AssistantPermission.openCloseIntervals:
        return 'فتح وإغلاق وتمديد فترات الإدخال';
      case AssistantPermission.exportWarReports:
        return 'تصدير تقارير وإحصائيات المعارك';
    }
  }
}
