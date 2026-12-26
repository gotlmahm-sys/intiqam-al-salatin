import 'package:flutter/material.dart';

import '../../core/widgets/platform_top_header.dart';
import '../../theme.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';
import 'permission_summary_screen.dart';

/// مركز الصلاحيات الموحد للاعب المرتبط بـ Feature Registry:
/// 1. الميزات المسجلة ومن يشاهدها.
/// 2. منح صلاحية أو منع صريح (Explicit Deny) مع النطاق والمدة.
/// 3. الطلبات المعلقة الواردة (قبول / رفض) والصادرة (إلغاء).
/// 4. قوالب الصلاحيات المرنة (إنشاء وتطبيق وسحب).
class PermissionCenterScreen extends StatefulWidget {
  final String currentUserId;
  final String currentUserName;
  final int kingdomNumber;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const PermissionCenterScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.kingdomNumber,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<PermissionCenterScreen> createState() => _PermissionCenterScreenState();
}

class _PermissionCenterScreenState extends State<PermissionCenterScreen> {
  final _service = UnifiedFeatureService.instance;
  String _activeHub = 'features'; // 'features' | 'templates' | 'requests'
  String? _selectedFeatureKey;
  String? _selectedTroopSubKey;

  @override
  void initState() {
    super.initState();
    _service.addListener(_refresh);
  }

  @override
  void dispose() {
    _service.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _openGrantDialog() async {
    final granteeIdCtrl = TextEditingController();
    final granteeNameCtrl = TextEditingController();
    final scopeCtrl = TextEditingController(text: 'all');
    String selectedFeature = UnifiedFeatureService.defaultSpecs.first.featureKey;
    bool canView = true;
    bool canEditOthers = false;
    bool explicitDeny = false;
    int? expiryHours;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final spec = _service.getSpec(selectedFeature)!;
          final supportsEdit = spec.supportedPermissions.contains('can_edit_others');
          return AlertDialog(
            title: const Text('منح أو منع صلاحية ميزة'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedFeature,
                    decoration: const InputDecoration(labelText: 'الميزة'),
                    items: UnifiedFeatureService.defaultSpecs
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.featureKey,
                            child: Text(s.displayName),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setDialogState(() {
                        selectedFeature = val;
                        if (!(_service.getSpec(val)?.supportedPermissions.contains('can_edit_others') ?? false)) {
                          canEditOthers = false;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('perm_grantee_id_field'),
                    controller: granteeIdCtrl,
                    decoration: const InputDecoration(labelText: 'معرف المستخدم المستهدف'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('perm_grantee_name_field'),
                    controller: granteeNameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم المستخدم (اختياري)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: scopeCtrl,
                    decoration: const InputDecoration(labelText: 'النطاق (all أو war:<id>)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    initialValue: expiryHours,
                    decoration: const InputDecoration(labelText: 'مدة الصلاحية'),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('دائمة حتى السحب')),
                      DropdownMenuItem(value: 24, child: Text('24 ساعة')),
                      DropdownMenuItem(value: 72, child: Text('3 أيام')),
                      DropdownMenuItem(value: 168, child: Text('7 أيام')),
                    ],
                    onChanged: (v) => setDialogState(() => expiryHours = v),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('منع صريح'),
                    value: explicitDeny,
                    onChanged: (v) => setDialogState(() => explicitDeny = v),
                  ),
                  if (!explicitDeny) ...[
                    CheckboxListTile(
                      dense: true,
                      title: const Text('مشاهدة (View)'),
                      value: canView,
                      onChanged: (v) => setDialogState(() => canView = v ?? true),
                    ),
                    if (supportsEdit)
                      CheckboxListTile(
                        dense: true,
                        title: const Text('تعديل بالنيابة (Edit Others)'),
                        value: canEditOthers,
                        onChanged: (v) => setDialogState(() => canEditOthers = v ?? false),
                      ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                key: const Key('perm_grant_submit_btn'),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true && granteeIdCtrl.text.trim().isNotEmpty) {
      await _service.grantAccess(
        ownerUserId: widget.currentUserId,
        ownerName: widget.currentUserName,
        granteeUserId: granteeIdCtrl.text.trim(),
        granteeName: granteeNameCtrl.text.trim().isEmpty
            ? granteeIdCtrl.text.trim()
            : granteeNameCtrl.text.trim(),
        kingdomNumber: widget.kingdomNumber,
        featureKey: selectedFeature,
        scopeKey: scopeCtrl.text.trim().isEmpty ? 'all' : scopeCtrl.text.trim(),
        canView: !explicitDeny && canView,
        canEditOthers: !explicitDeny && canEditOthers,
        explicitDeny: explicitDeny,
        expiresAtUtc: expiryHours == null
            ? null
            : DateTime.now().toUtc().add(Duration(hours: expiryHours!)),
      );
    }
    granteeIdCtrl.dispose();
    granteeNameCtrl.dispose();
    scopeCtrl.dispose();
  }

  Future<void> _openApplyTemplateDialog(PermissionTemplateDef tpl) async {
    final uidCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تطبيق: ${tpl.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: uidCtrl,
              decoration: const InputDecoration(labelText: 'معرف المستخدم المستهدف'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تطبيق'),
          ),
        ],
      ),
    );
    if (ok == true && uidCtrl.text.trim().isNotEmpty) {
      await _service.applyPermissionTemplate(
        template: tpl,
        ownerUserId: widget.currentUserId,
        ownerName: widget.currentUserName,
        kingdomNumber: widget.kingdomNumber,
        targetUsers: [
          (
            userId: uidCtrl.text.trim(),
            name: nameCtrl.text.trim().isEmpty
                ? uidCtrl.text.trim()
                : nameCtrl.text.trim(),
          ),
        ],
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم تطبيق قالب "${tpl.name}" بنجاح.')),
        );
      }
    }
    uidCtrl.dispose();
    nameCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grantedByMe = _service.grants
        .where(
          (g) =>
              g.ownerUserId == widget.currentUserId && g.revokedAtUtc == null,
        )
        .toList();
    final grantedToMe = _service.grants
        .where(
          (g) =>
              g.granteeUserId == widget.currentUserId &&
              g.isActiveAt(DateTime.now().toUtc()),
        )
        .toList();
    final pendingIncoming = _service.requests
        .where(
          (r) =>
              r.targetUserId == widget.currentUserId && r.status == 'pending',
        )
        .toList();
    final pendingOutgoing = _service.requests
        .where(
          (r) =>
              r.requesterUserId == widget.currentUserId && r.status == 'pending',
        )
        .toList();

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'الصلاحيات ومشاركة البيانات',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        extraActions: [
          IconButton(
            key: const Key('open_permission_summary_btn'),
            tooltip: 'ملخص الصلاحيات',
            icon: const Icon(Icons.fact_check_outlined, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PermissionSummaryScreen(
                    currentUserId: widget.currentUserId,
                    kingdomNumber: widget.kingdomNumber,
                    onToggleTheme: widget.onToggleTheme,
                    isDarkMode: widget.isDarkMode,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('open_grant_perm_dialog_btn'),
        onPressed: _openGrantDialog,
        icon: const Icon(Icons.add_moderator),
        label: const Text('منح / منع صلاحية'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        children: [
          // الأيقونتان الرئيسيتان (نظام الأيقونات الهرمي) + الطلبات
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('perm_hub_templates_icon'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() {
                    _activeHub = 'templates';
                    _selectedFeatureKey = null;
                    _selectedTroopSubKey = null;
                  }),
                  child: Card(
                    color: _activeHub == 'templates'
                        ? AppColors.lightPrimarySoft
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 10,
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.layers_outlined,
                            color: AppColors.primaryBronze,
                            size: 24,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'قوالب الصلاحيات',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${_service.templates.length} قالب',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  key: const Key('perm_hub_features_icon'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() {
                    _activeHub = 'features';
                    _selectedFeatureKey = null;
                    _selectedTroopSubKey = null;
                  }),
                  child: Card(
                    color: _activeHub == 'features'
                        ? AppColors.lightPrimarySoft
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 10,
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.apps_outlined,
                            color: AppColors.statusSuccess,
                            size: 24,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'الميزات المسجلة ومن يشاهدها',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${_service.specs.length} ميزة',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (pendingIncoming.isNotEmpty) ...[
            _SectionCard(
              title: 'الطلبات المعلقة (${pendingIncoming.length})',
              child: Column(
                children: pendingIncoming.map((r) {
                  return ListTile(
                    key: Key('perm_req_${r.id}'),
                    title: Text('${r.requesterName} • ${r.featureKey}'),
                    subtitle: Text(
                      'المستوى المطلوب: ${r.requestedLevel == 'edit' ? 'مشاهدة وتعديل' : 'مشاهدة فقط'} • التفرع: ${r.scopeKey}',
                    ),
                    trailing: Wrap(
                      spacing: 6,
                      children: [
                        IconButton(
                          key: Key('approve_req_${r.id}'),
                          icon: const Icon(
                            Icons.check_circle,
                            color: AppColors.statusSuccess,
                          ),
                          onPressed: () => _service.respondToShareRequest(
                            requestId: r.id,
                            responderUserId: widget.currentUserId,
                            approve: true,
                          ),
                        ),
                        IconButton(
                          key: Key('reject_req_${r.id}'),
                          icon: const Icon(
                            Icons.cancel,
                            color: AppColors.statusDanger,
                          ),
                          onPressed: () => _service.respondToShareRequest(
                            requestId: r.id,
                            responderUserId: widget.currentUserId,
                            approve: false,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
          ],

          if (pendingOutgoing.isNotEmpty) ...[
            _SectionCard(
              title: 'الطلبات الصادرة (${pendingOutgoing.length})',
              child: Column(
                children: pendingOutgoing.map((r) {
                  return ListTile(
                    title: Text('${r.targetName} • ${r.featureKey}'),
                    trailing: TextButton(
                      onPressed: () => _service.cancelShareRequest(
                        requestId: r.id,
                        requesterUserId: widget.currentUserId,
                      ),
                      child: const Text('إلغاء الطلب'),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
          ],

          if (_activeHub == 'templates')
            _SectionCard(
              title: 'قوالب الصلاحيات المرنة (${_service.templates.length})',
              child: Column(
                children: _service.templates.map((tpl) {
                  return ListTile(
                    key: Key('perm_tpl_${tpl.id}'),
                    leading: const Icon(Icons.layers_outlined),
                    title: Text(tpl.name),
                    subtitle: Text(tpl.description),
                    trailing: OutlinedButton(
                      key: Key('apply_tpl_${tpl.id}'),
                      onPressed: () => _openApplyTemplateDialog(tpl),
                      child: const Text('تطبيق'),
                    ),
                  );
                }).toList(),
              ),
            )
          else
            _buildHierarchicalFeaturesGrid(grantedByMe),

          const SizedBox(height: 12),
          _SectionCard(
            title: 'الصلاحيات التي منحتها (${grantedByMe.length})',
            child: grantedByMe.isEmpty
                ? const Text('لم تمنح أي صلاحيات للآخرين بعد.')
                : Column(
                    children: grantedByMe.map((g) {
                      return ListTile(
                        key: Key('granted_by_me_${g.id}'),
                        title: Text('${g.granteeName} • ${g.featureKey}'),
                        subtitle: Text(
                          g.explicitDeny
                              ? 'منع صريح • التفرع: ${g.scopeKey}'
                              : '${g.canEditOthers ? 'مشاهدة وتعديل' : 'مشاهدة فقط'} • التفرع: ${g.scopeKey}',
                        ),
                        trailing: TextButton(
                          key: Key('revoke_grant_${g.id}'),
                          onPressed: () => _service.revokeGrant(
                            grantId: g.id,
                            actorUserId: widget.currentUserId,
                          ),
                          child: const Text(
                            'إلغاء',
                            style: TextStyle(color: AppColors.statusDanger),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
          if (grantedToMe.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              title: 'الصلاحيات الممنوحة لي (${grantedToMe.length})',
              child: Column(
                children: grantedToMe.map((g) {
                  return ListTile(
                    key: Key('granted_to_me_${g.id}'),
                    title: Text('${g.ownerName} • ${g.featureKey}'),
                    subtitle: Text(
                      '${g.canEditOthers ? 'مشاهدة وتعديل' : 'مشاهدة فقط'} • التفرع: ${g.scopeKey}',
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

  Widget _buildHierarchicalFeaturesGrid(List<FeaturePermissionGrant> grantedByMe) {
    // 1. إذا اختار اللاعب «الجيش» أو «الموارد» ولم يختر التفرع بعد: عرض أيقونات التفرعات
    if (_selectedFeatureKey == 'player_resources' &&
        _selectedTroopSubKey == null) {
      const resourceScopes = [
        (key: 'top_bar', label: 'الشريط العلوي', icon: Icons.view_headline_outlined),
        (key: 'bag', label: 'الحقيبة', icon: Icons.backpack_outlined),
        (key: 'boxes', label: 'الصناديق', icon: Icons.inventory_2_outlined),
      ];
      return _SectionCard(
        title: 'الموارد — اختر التفرع',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => _selectedFeatureKey = null),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('العودة للميزات المسجلة'),
              ),
            ),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.3,
              physics: const NeverScrollableScrollPhysics(),
              children: resourceScopes.map((s) {
                return InkWell(
                  key: Key('perm_res_scope_${s.key}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selectedTroopSubKey = s.key),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.lightBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(s.icon, size: 18, color: AppColors.primaryBronze),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      );
    }

    if (_selectedFeatureKey == 'player_troops' && _selectedTroopSubKey == null) {
      const troopTypes = [
        (key: 'infantry', label: 'مشاة', icon: Icons.shield_outlined),
        (key: 'archers', label: 'رماة', icon: Icons.gps_fixed_outlined),
        (key: 'cavalry', label: 'فرسان', icon: Icons.directions_run_outlined),
        (key: 'chariots', label: 'عربات', icon: Icons.agriculture_outlined),
      ];
      return _SectionCard(
        title: 'الجيش — اختر نوع الجندي',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => _selectedFeatureKey = null),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('العودة للميزات المسجلة'),
              ),
            ),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.3,
              physics: const NeverScrollableScrollPhysics(),
              children: troopTypes.map((t) {
                return InkWell(
                  key: Key('perm_troop_icon_${t.key}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selectedTroopSubKey = t.key),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.lightBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(t.icon, size: 18, color: AppColors.primaryBronze),
                        const SizedBox(width: 8),
                        Text(
                          t.label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      );
    }

    // 2. عرض تفاصيل الميزة (أو نوع الجندي المختار) وصلاحياتها
    if (_selectedFeatureKey != null) {
      final spec = _service.getSpec(_selectedFeatureKey!) ??
          _service.specs.first;
      final scopeFilter = _selectedTroopSubKey ?? 'all';
      final featureGrants = grantedByMe.where((g) {
        if (g.featureKey != spec.featureKey) return false;
        if (_selectedTroopSubKey != null) {
          return g.scopeKey == _selectedTroopSubKey || g.scopeKey == 'all';
        }
        return true;
      }).toList();

      return _SectionCard(
        title: _selectedTroopSubKey != null
            ? '${spec.displayName} • $_selectedTroopSubKey'
            : '${spec.displayName} — من يشاهدها',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() {
                  if (_selectedTroopSubKey != null) {
                    _selectedTroopSubKey = null;
                  } else {
                    _selectedFeatureKey = null;
                  }
                }),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text(
                  _selectedTroopSubKey != null
                      ? 'العودة لأنواع الجيش'
                      : 'العودة للميزات المسجلة',
                ),
              ),
            ),
            if (featureGrants.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'لا توجد صلاحيات ممنوحة للنطاق ($scopeFilter) بعد.',
                  style: const TextStyle(fontSize: 12),
                ),
              )
            else
              ...featureGrants.map(
                (g) => ListTile(
                  dense: true,
                  title: Text(g.granteeName),
                  subtitle: Text(
                    g.explicitDeny
                        ? 'منع صريح'
                        : (g.canEditOthers ? 'مشاهدة وتعديل' : 'مشاهدة فقط'),
                  ),
                  trailing: TextButton(
                    onPressed: () => _service.revokeGrant(
                      grantId: g.id,
                      actorUserId: widget.currentUserId,
                    ),
                    child: const Text('سحب',
                        style: TextStyle(color: AppColors.statusDanger)),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // 3. شبكة أيقونات الميزات المسجلة (تتوسع تلقائياً مع Feature Registry)
    return _SectionCard(
      title: 'الميزات المسجلة ومن يشاهدها (${_service.specs.length})',
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.1,
        ),
        itemCount: _service.specs.length,
        itemBuilder: (_, idx) {
          final spec = _service.specs[idx];
          final viewersCount = grantedByMe
              .where((g) => g.featureKey == spec.featureKey && !g.explicitDeny)
              .length;
          return InkWell(
            key: Key('perm_feature_icon_${spec.featureKey}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() {
              _selectedFeatureKey = spec.featureKey;
              _selectedTroopSubKey = null;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.lightBorder),
              ),
              child: Row(
                children: [
                  Icon(
                    spec.featureKey == 'player_troops'
                        ? Icons.military_tech_outlined
                        : Icons.tune,
                    size: 18,
                    color: AppColors.primaryBronze,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spec.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'يشاهدها: $viewersCount',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}
