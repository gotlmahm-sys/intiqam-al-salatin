import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/unified_form_fields.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../services/player_profile_repository.dart';
import 'unified_tab_display_settings.dart';

/// تعريف مركزي لأنواع المسيرات بمعرفات ثابتة
class MarchTypeDefinition {
  final String id;
  final String label;
  final bool isCore;

  const MarchTypeDefinition({
    required this.id,
    required this.label,
    this.isCore = false,
  });
}

const List<MarchTypeDefinition> kDefaultMarchTypes = [
  MarchTypeDefinition(id: 'red_25', label: 'أحمر 25%', isCore: true),
  MarchTypeDefinition(id: 'red_50', label: 'أحمر 50%', isCore: true),
  MarchTypeDefinition(id: 'blue_25', label: 'أزرق 25%', isCore: true),
];

/// قسم القلعة الموحد (معاد تنظيمه وفق مراجعة المستخدم المباشرة)
class PlayerCastleSection extends StatefulWidget {
  final PlayerProfile profile;
  final ValueChanged<PlayerProfile> onSave;
  final bool isSaving;
  final Widget? footer;

  const PlayerCastleSection({
    super.key,
    required this.profile,
    required this.onSave,
    this.isSaving = false,
    this.footer,
  });

  @override
  State<PlayerCastleSection> createState() => _PlayerCastleSectionState();
}

class _PlayerCastleSectionState extends State<PlayerCastleSection> {
  // ===== 1. البيانات الأساسية =====
  late final TextEditingController _castleNameCtrl;
  late final TextEditingController _tempNameCtrl;
  late final TextEditingController _uidCtrl;
  late final TextEditingController _kingdomNumCtrl;
  late final TextEditingController _allianceCtrl;
  late final TextEditingController _powerCtrl;
  int _powerMultiplier = 1000000; // 1 | 1000 | 1000000 | 1000000000
  String _castleLine = '';
  String? _uidWarning;
  bool _basicDirty = false;

  // ===== 2. معلومات القلعة =====
  int? _prestigeLevel; // 1..10 (هيبة 1 .. هيبة 10 ماكس)
  int? _gloryLevel; // 1..70 (70 ماكس)
  int? _princeLevel; // 1..110
  int? _oldTitanLevel; // 1..350
  int? _newTitanLevel; // 1..350 (مع حفظ القيم القديمة إن كانت أعلى)
  int? _infTrait; // 0..5
  int? _archTrait; // 0..5
  int? _cavTrait; // 0..5
  late final TextEditingController _eagleStarCtrl;
  late final TextEditingController _eagleLevelCtrl;

  // ===== 3. حجم الفيالق (6 صفوف رأسية + مضاعف مشترك) =====
  int _legionMultiplier = 1; // 1 | 1000 | 100000
  static const List<String> _legionFieldKeys = [
    'legion_no_super',
    'legion_super',
    'legion_super_decor',
    'rally_no_super',
    'rally_super',
    'rally_super_decor',
  ];
  final Map<String, TextEditingController> _legionCtrls = {};
  final Map<String, FocusNode> _legionFocusNodes = {};
  final Map<String, double?> _legionRawValues = {};
  final Set<String> _legionEditedSinceFocus = {};

  // ===== 4. فئات تسريع المسيرة =====
  final Map<String, TextEditingController> _marchCtrls = {};
  final List<MarchTypeDefinition> _marchTypes = List.from(kDefaultMarchTypes);

  // ===== 5. درع الحماية ومضاد التجسس =====
  Timer? _liveCountdownTimer;
  int _shieldAlertMinutes = 0;
  int _antiSpyAlertMinutes = 0;

  // ===== 6. أعضاء المملكة =====
  List<Map<String, dynamic>> _kingdomMembers = const [];
  CoordinatorLevelBounds _bounds = const CoordinatorLevelBounds();

  // ===== حالة الفتح والإغلاق للأقسام =====
  bool _basicOpen = true;
  bool _infoOpen = true;
  bool _legionOpen = true;
  bool _marchCountOpen = true;
  bool _shieldOpen = true;
  bool _antiSpyOpen = true;
  bool _membersOpen = false;
  bool _contentDirty = false;

  static const List<DisplaySectionSpec> _castleDisplaySections = [
    DisplaySectionSpec(
      key: 'basic',
      label: 'البيانات الأساسية',
      fields: [
        DisplayFieldSpec(key: 'basic_castle_name', label: 'اسم القلعة'),
        DisplayFieldSpec(key: 'basic_uid', label: 'UID'),
        DisplayFieldSpec(key: 'basic_kingdom_number', label: 'رقم المملكة'),
        DisplayFieldSpec(key: 'basic_alliance', label: 'رمز التحالف'),
        DisplayFieldSpec(
          key: 'basic_combat_power',
          label: 'قوة القتال',
          supportsMultiplier: true,
        ),
        DisplayFieldSpec(key: 'basic_castle_line', label: 'خط القلعة'),
      ],
    ),
    DisplaySectionSpec(
      key: 'info',
      label: 'معلومات القلعة',
      fields: [
        DisplayFieldSpec(key: 'prestige', label: 'مستوى القلعة'),
        DisplayFieldSpec(key: 'glory', label: 'مجد القلعة'),
        DisplayFieldSpec(key: 'prince', label: 'مستوى الأمير'),
        DisplayFieldSpec(key: 'old_titan', label: 'المارد القديم'),
        DisplayFieldSpec(key: 'new_titan', label: 'المارد الجديد'),
        DisplayFieldSpec(key: 'traits', label: 'عدد الخاصيات'),
        DisplayFieldSpec(key: 'eagle', label: 'مستوى النسر'),
      ],
    ),
    DisplaySectionSpec(
      key: 'legion',
      label: 'حجم الفيالق والحشود',
      fields: [
        DisplayFieldSpec(
          key: 'legion_multiplier',
          label: 'وحدة عرض الفيالق والحشود',
          supportsMultiplier: true,
        ),
        DisplayFieldSpec(key: 'legion_no_super', label: 'حجم الفيالق بدون سوبر'),
        DisplayFieldSpec(key: 'legion_super', label: 'حجم الفيالق بسوبر'),
        DisplayFieldSpec(
          key: 'legion_super_decor',
          label: 'حجم الفيالق بسوبر وزينات',
        ),
        DisplayFieldSpec(key: 'rally_no_super', label: 'حجم الحشد بدون سوبر'),
        DisplayFieldSpec(key: 'rally_super', label: 'حجم الحشد بسوبر'),
        DisplayFieldSpec(
          key: 'rally_super_decor',
          label: 'حجم الحشد بسوبر وزينات',
        ),
      ],
    ),
    DisplaySectionSpec(
      key: 'march_count',
      label: 'فئات تسريع المسيرة',
      fields: [
        DisplayFieldSpec(key: 'march_red_25', label: 'أحمر 25%'),
        DisplayFieldSpec(key: 'march_red_50', label: 'أحمر 50%'),
        DisplayFieldSpec(key: 'march_blue_25', label: 'أزرق 25%'),
      ],
    ),
    DisplaySectionSpec(key: 'shield', label: 'درع الحماية'),
    DisplaySectionSpec(key: 'antispy', label: 'مضاد التجسس'),
    DisplaySectionSpec(key: 'members', label: 'قائد المملكة وأعضاء المملكة'),
  ];

  TabDisplayConfig _tabConfig = TabDisplayConfig(
    sectionOrder: _castleDisplaySections.map((s) => s.key).toList(),
  );

  bool get _isKingdomOwner {
    final activeRole = ActiveKingdomService.instance.activeRole;
    final role =
        activeRole ?? SupabaseAuthService.instance.currentSession.primaryRole;
    return role == AppRole.kingdomOwner;
  }

  @override
  void initState() {
    super.initState();
    _castleNameCtrl = TextEditingController();
    _tempNameCtrl = TextEditingController();
    _uidCtrl = TextEditingController();
    _kingdomNumCtrl = TextEditingController();
    _allianceCtrl = TextEditingController();
    _powerCtrl = TextEditingController();
    _eagleStarCtrl = TextEditingController();
    _eagleLevelCtrl = TextEditingController();

    for (final key in _legionFieldKeys) {
      final ctrl = TextEditingController();
      final node = FocusNode();
      node.addListener(() {
        if (!node.hasFocus && _legionEditedSinceFocus.contains(key)) {
          _applyLegionMultiplierOnBlur(key);
        }
      });
      _legionCtrls[key] = ctrl;
      _legionFocusNodes[key] = node;
    }

    for (final t in _marchTypes) {
      _marchCtrls[t.id] = TextEditingController();
    }

    _populateControllers();
    _loadVisibilitySettings();
    _loadBoundsAndMembers();
    _startAutoCountdownTimer();
  }

  void _startAutoCountdownTimer() {
    _liveCountdownTimer?.cancel();
    _liveCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (widget.profile.peaceShieldExpiresAt != null ||
          widget.profile.antiSpyExpiresAt != null) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant PlayerCastleSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.profile.updatedAt != widget.profile.updatedAt) {
      _populateControllers();
      _loadVisibilitySettings();
    }
  }

  @override
  void dispose() {
    _liveCountdownTimer?.cancel();
    _castleNameCtrl.dispose();
    _tempNameCtrl.dispose();
    _uidCtrl.dispose();
    _kingdomNumCtrl.dispose();
    _allianceCtrl.dispose();
    _powerCtrl.dispose();
    _eagleStarCtrl.dispose();
    _eagleLevelCtrl.dispose();
    for (final c in _legionCtrls.values) {
      c.dispose();
    }
    for (final n in _legionFocusNodes.values) {
      n.dispose();
    }
    for (final c in _marchCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _populateControllers() {
    final p = widget.profile;
    final init = p.isInitialized;
    final cf = p.customFields;

    _castleNameCtrl.text = init ? p.castleName : '';
    _tempNameCtrl.text = (cf['temporary_name']?.toString() ?? '').trim();
    _uidCtrl.text = p.playerUid;
    _kingdomNumCtrl.text = init && p.kingdomNumber > 0
        ? '${p.kingdomNumber}'
        : '';
    _allianceCtrl.text = p.allianceTag;

    final hasPower = init && (p.combatPower > 0 || cf['power_entered'] == true);
    if (hasPower) {
      if (p.combatPower >= 1000000000) {
        _powerMultiplier = 1000000000;
      } else if (p.combatPower >= 1000000) {
        _powerMultiplier = 1000000;
      } else if (p.combatPower >= 1000) {
        _powerMultiplier = 1000;
      } else {
        _powerMultiplier = 1;
      }
      final scaled = p.combatPower / _powerMultiplier;
      _powerCtrl.text = _formatCleanDecimal(scaled);
    } else {
      _powerMultiplier = 1000000;
      _powerCtrl.text = '';
    }
    _castleLine = p.castleLine;

    _prestigeLevel = (init && p.prestigeLevel != null && p.prestigeLevel! > 0)
        ? p.prestigeLevel
        : null;
    _gloryLevel = (init && p.gloryLevel > 0) ? p.gloryLevel : null;
    _princeLevel = (init && p.princeLevel > 0) ? p.princeLevel : null;
    _oldTitanLevel = (init && p.oldTitanLevel > 0) ? p.oldTitanLevel : null;
    _newTitanLevel = (init && p.newTitanLevel > 0) ? p.newTitanLevel : null;

    // عدد الخاصيات: التفريق بين الصفر والقيمة المفقودة
    final traitsMap = cf['traits_nullable'] is Map
        ? Map<String, dynamic>.from(cf['traits_nullable'] as Map)
        : null;
    if (traitsMap != null) {
      _infTrait = traitsMap['inf'] is num
          ? (traitsMap['inf'] as num).toInt()
          : null;
      _archTrait = traitsMap['arch'] is num
          ? (traitsMap['arch'] as num).toInt()
          : null;
      _cavTrait = traitsMap['cav'] is num
          ? (traitsMap['cav'] as num).toInt()
          : null;
    } else if (init && cf['traits_entered'] == true) {
      _infTrait = p.infantryAttributeAttack.toInt();
      _archTrait = p.archersAttributeAttack.toInt();
      _cavTrait = p.cavalryAttributeAttack.toInt();
    } else {
      _infTrait = null;
      _archTrait = null;
      _cavTrait = null;
    }

    _eagleStarCtrl.text = cf['eagle_star']?.toString() ?? '';
    _eagleLevelCtrl.text = cf['eagle_level']?.toString() ?? '';

    // حجم الفيالق والحشد (مصدر وحيد)
    final legionSizes = cf['legion_rally_sizes'] is Map
        ? Map<String, dynamic>.from(cf['legion_rally_sizes'] as Map)
        : const <String, dynamic>{};
    for (final key in _legionFieldKeys) {
      final raw = legionSizes[key];
      final val = raw is num
          ? raw.toDouble()
          : double.tryParse(raw?.toString() ?? '');
      _legionRawValues[key] = val;
      _legionCtrls[key]!.text = val != null
          ? DecimalInputParser.formatWithSeparators(val, maxDecimals: 2)
          : '';
    }
    _legionEditedSinceFocus.clear();

    // عدد المسيرات
    final marchCounts = cf['march_counts_v2'] is Map
        ? Map<String, dynamic>.from(cf['march_counts_v2'] as Map)
        : const <String, dynamic>{};
    final legacyMarch = cf['march_counts'] is Map
        ? Map<String, dynamic>.from(cf['march_counts'] as Map)
        : const <String, dynamic>{};

    for (final t in _marchTypes) {
      dynamic raw = marchCounts[t.id];
      if (raw == null && t.id == 'pct_25') raw = legacyMarch['pct_25'];
      if (raw == null && t.id == 'pct_50') raw = legacyMarch['pct_50'];
      final val = raw is num ? raw.toInt() : int.tryParse(raw?.toString() ?? '');
      _marchCtrls[t.id]?.text = val != null ? '$val' : '';
    }

    _shieldAlertMinutes =
        int.tryParse(cf['shield_alert_minutes']?.toString() ?? '') ?? 0;
    _antiSpyAlertMinutes =
        int.tryParse(cf['antispy_alert_minutes']?.toString() ?? '') ?? 0;

    _basicDirty = false;
    _contentDirty = false;
  }

  void _applyLegionMultiplierOnBlur(String key) {
    _legionEditedSinceFocus.remove(key);
    final ctrl = _legionCtrls[key]!;
    final rawText = ctrl.text.trim();
    if (rawText.isEmpty) {
      _legionRawValues[key] = null;
      return;
    }
    final parsed = DecimalInputParser.parse(rawText);
    if (parsed == null) return;
    final finalValue = parsed * _legionMultiplier;
    _legionRawValues[key] = finalValue;
    ctrl.text = DecimalInputParser.formatWithSeparators(
      finalValue,
      maxDecimals: 2,
    );
    setState(() => _contentDirty = true);
  }

  String _formatCleanDecimal(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-6) {
      return v.round().toString();
    }
    return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  Future<void> _loadVisibilitySettings() async {
    try {
      final cfg = await TabDisplaySettingsService.instance.loadConfig(
        tabKey: 'castle',
        defaultOrder: _castleDisplaySections.map((s) => s.key).toList(),
      );
      if (mounted) setState(() => _tabConfig = cfg);
    } catch (_) {}
  }

  Future<void> _openTopCastleSettings() async {
    final next = await showUnifiedTabDisplaySettingsDialog(
      context: context,
      tabKey: 'castle',
      tabTitle: 'القلعة',
      sections: _castleDisplaySections,
      currentConfig: _tabConfig,
    );
    if (next != null && mounted) {
      setState(() => _tabConfig = next);
    }
  }

  Future<void> _loadBoundsAndMembers() async {
    try {
      final bounds = await LocalPlayerProfileRepository().getLevelBounds();
      final kdNum =
          ActiveKingdomService.instance.activeKingdomNumber ??
          widget.profile.kingdomNumber;
      final members = await SupabaseAuthService.instance
          .fetchKingdomMembersByRole(kdNum);
      if (!mounted) return;
      setState(() {
        _bounds = bounds;
        _kingdomMembers = members;
      });
    } catch (_) {}
  }

  Future<void> _saveBasicSection() async {
    if (!_basicDirty || widget.isSaving) return;

    final activeKingdom = ActiveKingdomService.instance;
    final parsedKingdom = int.tryParse(_kingdomNumCtrl.text.trim());
    if (_isKingdomOwner &&
        _kingdomNumCtrl.text.trim().isNotEmpty &&
        (parsedKingdom == null || parsedKingdom < 100 || parsedKingdom > 999)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رقم المملكة يجب أن يكون من ثلاثة أرقام.')),
      );
      return;
    }

    final resolvedKingdom = _isKingdomOwner && parsedKingdom != null
        ? parsedKingdom
        : (activeKingdom.activeKingdomNumber ?? widget.profile.kingdomNumber);

    final uidText = _uidCtrl.text.trim();
    if (uidText.isNotEmpty && uidText != widget.profile.playerUid) {
      final claim = await SupabaseAuthService.instance.claimGameUid(uidText);
      if (!claim.success && claim.requiresReview) {
        if (mounted) {
          setState(() => _uidWarning = claim.errorMessage);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                claim.errorMessage ?? 'UID مكرر — تم تعليقه وإشعار مالك النظام.',
              ),
            ),
          );
        }
        return;
      }
    }

    final nextCustom = Map<String, dynamic>.from(widget.profile.customFields);
    final tempName = _tempNameCtrl.text.trim();
    if (tempName.isEmpty) {
      nextCustom.remove('temporary_name');
    } else {
      nextCustom['temporary_name'] = tempName;
    }
    double nextPower = widget.profile.combatPower;
    if (_powerCtrl.text.trim().isEmpty) {
      nextPower = 0.0;
      nextCustom.remove('power_entered');
    } else {
      final rawPower = DecimalInputParser.parse(_powerCtrl.text);
      if (rawPower == null || rawPower < 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('أدخل قيمة صالحة لقوة القتال.')),
          );
        }
        return;
      }
      nextPower = rawPower * _powerMultiplier;
      nextCustom['power_entered'] = true;
      await _appendPowerHistory(nextPower);
    }

    final updated = widget.profile.copyWith(
      internalPlayerId: widget.profile.internalPlayerId.isNotEmpty
          ? widget.profile.internalPlayerId
          : widget.profile.id,
      castleName: _castleNameCtrl.text.trim(),
      playerName: _castleNameCtrl.text.trim(),
      playerUid: uidText,
      kingdomNumber: resolvedKingdom,
      allianceTag: _isKingdomOwner
          ? _allianceCtrl.text.trim()
          : widget.profile.allianceTag,
      castleLine: _castleLine,
      combatPower: nextPower,
      customFields: nextCustom,
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    widget.onSave(updated);
    if (mounted) {
      setState(() {
        _uidWarning = null;
        _basicDirty = false;
      });
    }
  }

  void _saveCastleContent() {
    if (!_contentDirty || widget.isSaving) return;

    // تطبيق المضاعف على أي حقل تم تعديله ولم يفقد التركيز بعد
    for (final key in List<String>.from(_legionEditedSinceFocus)) {
      _applyLegionMultiplierOnBlur(key);
    }

    final nextCustom = Map<String, dynamic>.from(widget.profile.customFields);

    // حفظ عدد الخاصيات مع التفريق بين الصفر والقيمة المفقودة
    nextCustom['traits_nullable'] = <String, dynamic>{
      'inf': _infTrait,
      'arch': _archTrait,
      'cav': _cavTrait,
    };
    if (_infTrait != null || _archTrait != null || _cavTrait != null) {
      nextCustom['traits_entered'] = true;
    }

    // حفظ مستوى النسر
    final eagleStar = int.tryParse(_eagleStarCtrl.text.trim());
    final eagleLevel = int.tryParse(_eagleLevelCtrl.text.trim());
    if (eagleStar != null) {
      nextCustom['eagle_star'] = eagleStar.clamp(1, _bounds.maxStarLevel);
    } else {
      nextCustom.remove('eagle_star');
    }
    if (eagleLevel != null) {
      nextCustom['eagle_level'] = eagleLevel.clamp(1, _bounds.maxGlandLevel);
    } else {
      nextCustom.remove('eagle_level');
    }

    // حفظ حجم الفيالق والحشد (مصدر وحيد - قيمة رقمية خام بدون فواصل)
    final legionMap = <String, dynamic>{};
    for (final key in _legionFieldKeys) {
      final rawText = _legionCtrls[key]!.text.trim();
      if (rawText.isEmpty) continue;
      final val = _legionRawValues[key] ?? DecimalInputParser.parse(rawText);
      if (val != null && val >= 0) {
        legionMap[key] = val;
      }
    }
    nextCustom['legion_rally_sizes'] = legionMap;

    // حفظ عدد المسيرات (أعداد صحيحة غير سالبة بدون حذف المخفي)
    final marchMap = <String, dynamic>{};
    for (final t in _marchTypes) {
      final txt = _marchCtrls[t.id]?.text.trim() ?? '';
      if (txt.isEmpty) continue;
      final parsed = int.tryParse(txt);
      if (parsed != null && parsed >= 0) {
        marchMap[t.id] = parsed;
      }
    }
    nextCustom['march_counts_v2'] = marchMap;

    final updated = widget.profile.copyWith(
      prestigeLevel: _prestigeLevel,
      clearPrestigeLevel: _prestigeLevel == null,
      gloryLevel: _gloryLevel ?? 0,
      princeLevel: _princeLevel ?? 0,
      oldTitanLevel: _oldTitanLevel ?? 0,
      newTitanLevel: _newTitanLevel ?? 0,
      infantryAttributeAttack: (_infTrait ?? 0).toDouble(),
      archersAttributeAttack: (_archTrait ?? 0).toDouble(),
      cavalryAttributeAttack: (_cavTrait ?? 0).toDouble(),
      customFields: nextCustom,
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    widget.onSave(updated);
    if (mounted) setState(() => _contentDirty = false);
  }

  void _commitProtectionTimer({
    required bool isShield,
    required DateTime expiresAtUtc,
  }) {
    final nowUtc = DateTime.now().toUtc();
    final nextCustom = Map<String, dynamic>.from(widget.profile.customFields)
      ..[isShield ? 'shield_started_at_utc' : 'antispy_started_at_utc'] =
          nowUtc.toIso8601String();
    final updated = widget.profile.copyWith(
      peaceShieldExpiresAt: isShield
          ? expiresAtUtc
          : widget.profile.peaceShieldExpiresAt,
      antiSpyExpiresAt: isShield
          ? widget.profile.antiSpyExpiresAt
          : expiresAtUtc,
      customFields: nextCustom,
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    widget.onSave(updated);
  }

  void _saveAlertOnly({required bool isShield, required int minutes}) {
    final nextCustom = Map<String, dynamic>.from(widget.profile.customFields)
      ..[isShield ? 'shield_alert_minutes' : 'antispy_alert_minutes'] = minutes;
    setState(() {
      if (isShield) {
        _shieldAlertMinutes = minutes;
      } else {
        _antiSpyAlertMinutes = minutes;
      }
    });
    final updated = widget.profile.copyWith(
      customFields: nextCustom,
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    widget.onSave(updated);
  }

  /// الإطار الموحد للأقسام بخلفية قابلة للتخصيص (البيانات الأساسية أخضر، والباقي أزرق ملكي)
  Widget _buildRoyalSection({
    Key? sectionKey,
    required String title,
    required IconData icon,
    required bool isExpanded,
    required VoidCallback onToggleExpand,
    Color? headerColor,
    Widget? headerTrailing,
    required List<Widget> children,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      key: sectionKey,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: headerColor ?? AppColors.lightPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Icon(icon, size: 17, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                ?headerTrailing,
                IconButton(
                  tooltip: isExpanded ? 'إخفاء' : 'عرض',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: Colors.white,
                  ),
                  onPressed: onToggleExpand,
                ),
              ],
            ),
          ),
          if (isExpanded)
            Container(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
        ],
      ),
    );
  }

  Future<String> _powerHistoryStorageKey() async {
    return StorageScopeResolver().buildKingdomKey(
      'combat_power_history_v1',
      kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
    );
  }

  Future<void> _appendPowerHistory(double value) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _powerHistoryStorageKey();
    final raw = prefs.getString(key);
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        list.addAll(
          (jsonDecode(raw) as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e)),
        );
      } catch (_) {}
    }
    list.insert(0, {
      'value': value,
      'recorded_at_utc': DateTime.now().toUtc().toIso8601String(),
      'source': 'castle_basic',
    });
    if (list.length > 200) list.removeRange(200, list.length);
    await prefs.setString(key, jsonEncode(list));
  }

  Future<void> _showPowerHistoryDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _powerHistoryStorageKey());
    final history = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        history.addAll(
          (jsonDecode(raw) as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e)),
        );
      } catch (_) {}
    }
    if (!mounted) return;
    String range = 'last2';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final now = DateTime.now().toUtc();
          final filtered = history.where((e) {
            final dt = DateTime.tryParse(e['recorded_at_utc']?.toString() ?? '');
            if (dt == null) return false;
            switch (range) {
              case '7d':
                return now.difference(dt).inDays <= 7;
              case '30d':
                return now.difference(dt).inDays <= 30;
              case 'month':
                return dt.year == now.year && dt.month == now.month;
              default:
                return true;
            }
          }).toList();
          final shown =
              range == 'last2' ? filtered.take(2).toList() : filtered;
          double? diff;
          if (shown.length >= 2) {
            diff = ((shown.first['value'] as num?)?.toDouble() ?? 0) -
                ((shown.last['value'] as num?)?.toDouble() ?? 0);
          }
          String dateOnly(String iso) {
            final dt = DateTime.tryParse(iso)?.toLocal();
            if (dt == null) return '—';
            return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
          }

          return AlertDialog(
            title: const Text(
              'سجل قوة القتال',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: range,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'المقارنة'),
                    items: const [
                      DropdownMenuItem(
                        value: 'last2',
                        child: Text('آخر إدخالين'),
                      ),
                      DropdownMenuItem(value: '7d', child: Text('آخر 7 أيام')),
                      DropdownMenuItem(
                        value: '30d',
                        child: Text('آخر 30 يومًا'),
                      ),
                      DropdownMenuItem(
                        value: 'month',
                        child: Text('من بداية الشهر الحالي'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlg(() => range = v);
                    },
                  ),
                  if (diff != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'الفرق: ${diff >= 0 ? '+' : ''}${DecimalInputParser.formatWithSeparators(diff, maxDecimals: 2)}',
                      style: AppTheme.numericStyle(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    const Text(
                      'لا توجد سجلات محفوظة لهذه الفترة.',
                      style: TextStyle(fontSize: 12),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final row = shown[i];
                          final val = (row['value'] as num?)?.toDouble() ?? 0;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                DecimalInputParser.formatWithSeparators(
                                  val,
                                  maxDecimals: 2,
                                ),
                                style: AppTheme.numericStyle(
                                  context,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            trailing: Text(
                              dateOnly(
                                row['recorded_at_utc']?.toString() ?? '',
                              ),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBasicSection(int displayKingdom) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canSaveBasic = _basicDirty && !widget.isSaving;
    final showName = _tabConfig.isFieldVisible('basic_castle_name');
    final showUid = _tabConfig.isFieldVisible('basic_uid');
    final showKingdom = _tabConfig.isFieldVisible('basic_kingdom_number');
    final showAlliance = _tabConfig.isFieldVisible('basic_alliance');
    final showPower = _tabConfig.isFieldVisible('basic_combat_power');
    final showLine = _tabConfig.isFieldVisible('basic_castle_line');

    return _buildRoyalSection(
      sectionKey: const Key('castle_basic_section'),
      title: 'البيانات الأساسية',
      icon: Icons.castle_outlined,
      headerColor: isDark ? AppColors.confirmGreenDark : AppColors.confirmGreen,
      isExpanded: _basicOpen,
      onToggleExpand: () => setState(() => _basicOpen = !_basicOpen),
      children: [
        // الصف الأول: اسم القلعة | UID (يعاد ترتيبه تلقائياً عند إخفاء أحدهما)
        if (showName || showUid) ...[
          Row(
            children: [
              if (showName)
                Expanded(
                  child: TextFormField(
                    key: const Key('castle_name_field'),
                    controller: _castleNameCtrl,
                    onChanged: (_) => setState(() => _basicDirty = true),
                    decoration: const InputDecoration(
                      labelText: 'اسم القلعة',
                      isDense: true,
                    ),
                  ),
                ),
              if (showName && showUid) const SizedBox(width: 8),
              if (showUid)
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextFormField(
                      key: const Key('castle_uid_field'),
                      controller: _uidCtrl,
                      readOnly: widget.profile.playerUid.isNotEmpty,
                      onChanged: (_) => setState(() => _basicDirty = true),
                      style: AppTheme.numericStyle(context, fontSize: 13.5),
                      decoration: InputDecoration(
                        labelText: 'UID',
                        isDense: true,
                        suffixIcon: widget.profile.playerUid.isNotEmpty
                            ? const Icon(Icons.lock_outline, size: 16)
                            : null,
                        errorText: _uidWarning,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        // الصف الثاني: رقم المملكة | رمز التحالف
        if (showKingdom || showAlliance) ...[
          Row(
            children: [
              if (showKingdom)
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextFormField(
                      key: const Key('castle_kingdom_number_field'),
                      controller: _kingdomNumCtrl
                        ..text = _kingdomNumCtrl.text.isEmpty && displayKingdom > 0
                            ? '$displayKingdom'
                            : _kingdomNumCtrl.text,
                      readOnly: !_isKingdomOwner,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() => _basicDirty = true),
                      style: AppTheme.numericStyle(context, fontSize: 13.5),
                      decoration: InputDecoration(
                        labelText: 'رقم المملكة',
                        isDense: true,
                        suffixIcon: !_isKingdomOwner
                            ? const Icon(Icons.lock_outline, size: 15)
                            : null,
                      ),
                    ),
                  ),
                ),
              if (showKingdom && showAlliance) const SizedBox(width: 8),
              if (showAlliance)
                Expanded(
                  child: TextFormField(
                    key: const Key('castle_alliance_field'),
                    controller: _allianceCtrl,
                    readOnly: !_isKingdomOwner,
                    onChanged: (_) => setState(() => _basicDirty = true),
                    decoration: InputDecoration(
                      labelText: 'رمز التحالف',
                      isDense: true,
                      suffixIcon: !_isKingdomOwner
                          ? const Icon(Icons.lock_outline, size: 15)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (showPower) ...[
          // قوة القتال
          Row(
            children: [
              const Expanded(
                child: Text(
                  'قوة القتال',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                key: const Key('castle_power_history_btn'),
                onPressed: _showPowerHistoryDialog,
                icon: const Icon(Icons.history, size: 15),
                label: const Text('السجل', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
            ],
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextFormField(
              key: const Key('castle_power_field'),
              controller: _powerCtrl,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [SingleDecimalTextInputFormatter()],
              onChanged: (_) => setState(() => _basicDirty = true),
              style: AppTheme.numericStyle(context, fontSize: 13.5),
              decoration: InputDecoration(
                isDense: true,
                suffixIcon: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      key: const Key('castle_power_multiplier_dropdown'),
                      value: _powerMultiplier,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('واحد')),
                        DropdownMenuItem(value: 1000, child: Text('ألف')),
                        DropdownMenuItem(value: 1000000, child: Text('مليون')),
                        DropdownMenuItem(
                          value: 1000000000,
                          child: Text('مليار'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null || v == _powerMultiplier) return;
                        final cur = DecimalInputParser.parse(_powerCtrl.text);
                        setState(() {
                          if (cur != null) {
                            final raw = cur * _powerMultiplier;
                            _powerCtrl.text = _formatCleanDecimal(raw / v);
                          }
                          _powerMultiplier = v;
                          _basicDirty = true;
                        });
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (showLine) ...[
          DropdownButtonFormField<String>(
            key: const Key('castle_line_dropdown'),
            initialValue: const [
              'infantry',
              'archers',
              'dual_archers',
              'dual_infantry',
            ].contains(_castleLine)
                ? _castleLine
                : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'خط القلعة',
              isDense: true,
            ),
            items: const [
              DropdownMenuItem(value: 'infantry', child: Text('مشاة')),
              DropdownMenuItem(value: 'archers', child: Text('رماة')),
              DropdownMenuItem(
                value: 'dual_archers',
                child: Text('خطين – رماة أساسي'),
              ),
              DropdownMenuItem(
                value: 'dual_infantry',
                child: Text('خطين – مشاة أساسي'),
              ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _castleLine = v;
                _basicDirty = true;
              });
            },
          ),
          const SizedBox(height: 10),
        ],
        UnifiedSaveConfirmButton(
          key: const Key('save_castle_btn'),
          label: 'حفظ التعديلات',
          isLoading: widget.isSaving,
          fullWidth: false,
          onPressed: canSaveBasic ? _saveBasicSection : null,
        ),
      ],
    );
  }

  Widget _buildInfoSection() {
    final traitsComplete =
        _infTrait != null && _archTrait != null && _cavTrait != null;
    final traitsTotal = traitsComplete
        ? _infTrait! + _archTrait! + _cavTrait!
        : null;

    // قائمة المارد الجديد: 1..350 مع الحفاظ على أي قيمة قديمة أكبر إن وجدت
    final newTitanMax = (_newTitanLevel != null && _newTitanLevel! > 350)
        ? _newTitanLevel!
        : 350;

    return _buildRoyalSection(
      sectionKey: const Key('castle_info_section'),
      title: 'معلومات القلعة',
      icon: Icons.military_tech_outlined,
      isExpanded: _infoOpen,
      onToggleExpand: () => setState(() => _infoOpen = !_infoOpen),
      children: [
        if (_tabConfig.isFieldVisible('prestige')) ...[
          DropdownButtonFormField<int?>(
            key: const Key('castle_prestige_dropdown'),
            initialValue: _prestigeLevel,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'مستوى القلعة',
              isDense: true,
            ),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('—')),
              for (var i = 1; i <= 10; i++)
                DropdownMenuItem<int?>(
                  value: i,
                  child: Text(i == 10 ? 'هيبة 10 ماكس' : 'هيبة $i'),
                ),
            ],
            onChanged: (v) => setState(() {
              _prestigeLevel = v;
              _contentDirty = true;
            }),
          ),
          const SizedBox(height: 8),
        ],
        if (_tabConfig.isFieldVisible('glory') ||
            _tabConfig.isFieldVisible('prince')) ...[
          Row(
            children: [
              if (_tabConfig.isFieldVisible('glory'))
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const Key('castle_glory_dropdown'),
                    initialValue: _gloryLevel,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'مجد القلعة',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('—'),
                      ),
                      for (var i = 1; i <= 70; i++)
                        DropdownMenuItem<int?>(
                          value: i,
                          child: Text(
                            i == 70 ? '70 ماكس' : '$i',
                            style: AppTheme.numericStyle(context, fontSize: 13),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _gloryLevel = v;
                      _contentDirty = true;
                    }),
                  ),
                ),
              if (_tabConfig.isFieldVisible('glory') &&
                  _tabConfig.isFieldVisible('prince'))
                const SizedBox(width: 8),
              if (_tabConfig.isFieldVisible('prince'))
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const Key('castle_prince_dropdown'),
                    initialValue: _princeLevel,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'مستوى الأمير',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('—'),
                      ),
                      for (var i = 1; i <= 110; i++)
                        DropdownMenuItem<int?>(
                          value: i,
                          child: Text(
                            '$i',
                            style: AppTheme.numericStyle(context, fontSize: 13),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _princeLevel = v;
                      _contentDirty = true;
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (_tabConfig.isFieldVisible('old_titan') ||
            _tabConfig.isFieldVisible('new_titan')) ...[
          Row(
            children: [
              if (_tabConfig.isFieldVisible('old_titan'))
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const Key('castle_old_titan_dropdown'),
                    initialValue: _oldTitanLevel,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المارد القديم',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('—'),
                      ),
                      for (var i = 1; i <= 350; i++)
                        DropdownMenuItem<int?>(
                          value: i,
                          child: Text(
                            '$i',
                            style: AppTheme.numericStyle(context, fontSize: 13),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _oldTitanLevel = v;
                      _contentDirty = true;
                    }),
                  ),
                ),
              if (_tabConfig.isFieldVisible('old_titan') &&
                  _tabConfig.isFieldVisible('new_titan'))
                const SizedBox(width: 8),
              if (_tabConfig.isFieldVisible('new_titan'))
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const Key('castle_new_titan_dropdown'),
                    initialValue: _newTitanLevel,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المارد الجديد',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('—'),
                      ),
                      for (var i = 1; i <= newTitanMax; i++)
                        DropdownMenuItem<int?>(
                          value: i,
                          child: Text(
                            '$i',
                            style: AppTheme.numericStyle(context, fontSize: 13),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _newTitanLevel = v;
                      _contentDirty = true;
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (_tabConfig.isFieldVisible('traits')) ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'عدد الخاصيات',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                traitsTotal != null
                    ? 'الإجمالي: $traitsTotal / 15'
                    : 'الإجمالي: غير مكتمل',
                key: const Key('castle_traits_total_text'),
                style: AppTheme.numericStyle(context, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _buildTraitDropdown(
                  key: const Key('castle_inf_attr_dropdown'),
                  label: 'مشاة',
                  value: _infTrait,
                  onChanged: (v) => setState(() {
                    _infTrait = v;
                    _contentDirty = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildTraitDropdown(
                  key: const Key('castle_arch_attr_dropdown'),
                  label: 'رماة',
                  value: _archTrait,
                  onChanged: (v) => setState(() {
                    _archTrait = v;
                    _contentDirty = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildTraitDropdown(
                  key: const Key('castle_cav_attr_dropdown'),
                  label: 'فرسان',
                  value: _cavTrait,
                  onChanged: (v) => setState(() {
                    _cavTrait = v;
                    _contentDirty = true;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (_tabConfig.isFieldVisible('eagle')) ...[
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('castle_eagle_star_field'),
                  controller: _eagleStarCtrl,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() => _contentDirty = true),
                  style: AppTheme.numericStyle(context, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'نجومية النسر',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('castle_eagle_level_field'),
                  controller: _eagleLevelCtrl,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() => _contentDirty = true),
                  style: AppTheme.numericStyle(context, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'مستوى النسر',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTraitDropdown({
    required Key key,
    required String label,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    return DropdownButtonFormField<int?>(
      key: key,
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('—')),
        for (var i = 0; i <= 5; i++)
          DropdownMenuItem<int?>(
            value: i,
            child: Text(
              '$i',
              style: AppTheme.numericStyle(context, fontSize: 13),
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }

  Widget _buildLegionSection() {
    // تطبيق المضاعف القادم من إعدادات العرض الموحدة دون تعديل القيم المحفوظة
    final multStr = _tabConfig.multipliers['legion_multiplier'];
    final configuredMult = switch (multStr) {
      'K' || '1000' => 1000,
      'M' || '1000000' => 100000,
      _ => _legionMultiplier,
    };
    _legionMultiplier = configuredMult;

    return _buildRoyalSection(
      sectionKey: const Key('castle_legion_card'),
      title: 'حجم الفيالق والحشود',
      icon: Icons.groups_2_outlined,
      isExpanded: _legionOpen,
      onToggleExpand: () => setState(() => _legionOpen = !_legionOpen),
      children: [
        Builder(
          builder: (ctx) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final borderColor =
                isDark ? AppColors.darkBorder : AppColors.lightBorder;
            final headerBg = isDark
                ? AppColors.darkSurfaceSubtle
                : AppColors.lightPrimarySoft.withValues(alpha: 0.65);

            final rows = <({String label, String legionKey, String rallyKey})>[
              (
                label: 'بدون سوبر',
                legionKey: 'legion_no_super',
                rallyKey: 'rally_no_super',
              ),
              (
                label: 'بسوبر',
                legionKey: 'legion_super',
                rallyKey: 'rally_super',
              ),
              (
                label: 'بسوبر وزينات',
                legionKey: 'legion_super_decor',
                rallyKey: 'rally_super_decor',
              ),
            ];

            Widget buildCellField(String key) {
              if (!_tabConfig.isFieldVisible(key)) {
                return const Center(
                  child: Text('—', style: TextStyle(fontSize: 12)),
                );
              }
              return Directionality(
                textDirection: TextDirection.ltr,
                child: TextFormField(
                  key: Key('field_$key'),
                  controller: _legionCtrls[key],
                  focusNode: _legionFocusNodes[key],
                  textAlign: TextAlign.right,
                  textInputAction: TextInputAction.done,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [SingleDecimalTextInputFormatter()],
                  onChanged: (_) {
                    _legionEditedSinceFocus.add(key);
                    if (!_contentDirty) {
                      setState(() => _contentDirty = true);
                    }
                  },
                  onFieldSubmitted: (_) => _applyLegionMultiplierOnBlur(key),
                  style: AppTheme.numericStyle(ctx, fontSize: 13),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              );
            }

            return Container(
              decoration: BoxDecoration(
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(1.15),
                  1: FlexColumnWidth(1.25),
                  2: FlexColumnWidth(1.25),
                },
                border: TableBorder.symmetric(
                  inside: BorderSide(color: borderColor),
                ),
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(
                    decoration: BoxDecoration(color: headerBg),
                    children: const [
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'الحالة',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'حجم الفيالق',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'حجم الحشد',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (final row in rows)
                    if (_tabConfig.isFieldVisible(row.legionKey) ||
                        _tabConfig.isFieldVisible(row.rallyKey))
                      TableRow(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: Text(
                              row.label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(4),
                            child: buildCellField(row.legionKey),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(4),
                            child: buildCellField(row.rallyKey),
                          ),
                        ],
                      ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMarchCountSection() {
    final visibleTypes = _marchTypes
        .where((t) => _tabConfig.isFieldVisible('march_${t.id}'))
        .toList();

    return _buildRoyalSection(
      sectionKey: const Key('castle_march_count_card'),
      title: 'فئات تسريع المسيرة',
      icon: Icons.speed_outlined,
      isExpanded: _marchCountOpen,
      onToggleExpand: () => setState(() => _marchCountOpen = !_marchCountOpen),
      children: [
        for (var i = 0; i < visibleTypes.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < visibleTypes.length - 1 ? 8 : 0),
            child: _buildMarchCountField(visibleTypes[i]),
          ),
      ],
    );
  }

  Widget _buildMarchCountField(MarchTypeDefinition t) {
    return Row(
      children: [
        Expanded(
          child: Text(
            t.label,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 96,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TextFormField(
              key: Key('march_count_${t.id}'),
              controller: _marchCtrls[t.id],
              textAlign: TextAlign.right,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() => _contentDirty = true),
              style: AppTheme.numericStyle(context, fontSize: 13.5),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMembersSection() {
    const roleLabels = <String, String>{
      'kingdom_owner': 'قائد المملكة',
      'coordinator': 'منسق',
      'assistant': 'مساعد منسق',
      'assistant_coordinator': 'مساعد منسق',
      'player': 'لاعب',
    };

    return _buildRoyalSection(
      sectionKey: const Key('castle_kingdom_members_card'),
      title: 'قائد المملكة وأعضاء المملكة',
      icon: Icons.groups_outlined,
      isExpanded: _membersOpen,
      onToggleExpand: () => setState(() => _membersOpen = !_membersOpen),
      children: [
        if (_kingdomMembers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'لا توجد أعضاء متاحون للعرض حالياً.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
            ),
          )
        else
          Table(
            border: TableBorder.all(color: AppColors.lightBorder, width: 0.8),
            columnWidths: const {
              0: FlexColumnWidth(2),
              1: FlexColumnWidth(1.3),
            },
            children: [
              const TableRow(
                decoration: BoxDecoration(color: AppColors.lightSurfaceSubtle),
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Text(
                      'اسم العضو',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Text(
                      'الدور',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              for (final m in _kingdomMembers)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Text(
                        m['name']?.toString() ?? 'عضو',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Text(
                        roleLabels[(m['role']?.toString() ?? 'player')
                                .toLowerCase()] ??
                            'لاعب',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildSectionByKey(String key, int displayKingdom) {
    switch (key) {
      case 'basic':
        return _buildBasicSection(displayKingdom);
      case 'info':
        return _buildInfoSection();
      case 'legion':
        return _buildLegionSection();
      case 'march_count':
        return _buildMarchCountSection();
      case 'shield':
        return _buildRoyalSection(
          sectionKey: const Key('castle_shield_card'),
          title: 'درع الحماية',
          icon: Icons.security_outlined,
          isExpanded: _shieldOpen,
          onToggleExpand: () => setState(() => _shieldOpen = !_shieldOpen),
          children: [
            _ProtectionTimerWidget(
              keyPrefix: 'shield',
              expiresAtUtc: widget.profile.peaceShieldExpiresAt,
              alertMinutes: _shieldAlertMinutes,
              presets: const [
                (label: '8 ساعات', duration: Duration(hours: 8)),
                (label: '24 ساعة', duration: Duration(hours: 24)),
                (label: '3 أيام', duration: Duration(days: 3)),
              ],
              onConfirmExpiry: (exp) =>
                  _commitProtectionTimer(isShield: true, expiresAtUtc: exp),
              onConfirmAlert: (mins) =>
                  _saveAlertOnly(isShield: true, minutes: mins),
            ),
          ],
        );
      case 'antispy':
        return _buildRoyalSection(
          sectionKey: const Key('castle_antispy_card'),
          title: 'مضاد التجسس',
          icon: Icons.visibility_off_outlined,
          isExpanded: _antiSpyOpen,
          onToggleExpand: () => setState(() => _antiSpyOpen = !_antiSpyOpen),
          children: [
            _ProtectionTimerWidget(
              keyPrefix: 'antispy',
              expiresAtUtc: widget.profile.antiSpyExpiresAt,
              alertMinutes: _antiSpyAlertMinutes,
              presets: const [
                (label: '8 ساعات', duration: Duration(hours: 8)),
                (label: '12 ساعة', duration: Duration(hours: 12)),
                (label: '24 ساعة', duration: Duration(hours: 24)),
                (label: '3 أيام', duration: Duration(days: 3)),
                (label: '7 أيام', duration: Duration(days: 7)),
                (label: '28 يومًا', duration: Duration(days: 28)),
                (label: 'شهر', duration: Duration(days: 30)),
              ],
              onConfirmExpiry: (exp) =>
                  _commitProtectionTimer(isShield: false, expiresAtUtc: exp),
              onConfirmAlert: (mins) =>
                  _saveAlertOnly(isShield: false, minutes: mins),
            ),
          ],
        );
      case 'members':
        return _buildMembersSection();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayKingdom =
        ActiveKingdomService.instance.activeKingdomNumber ??
        widget.profile.kingdomNumber;
    final canSaveContent = _contentDirty && !widget.isSaving;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                key: const Key('castle_top_settings_btn'),
                onPressed: _openTopCastleSettings,
                icon: const Icon(Icons.tune, size: 16),
                label: const Text(
                  'إعدادات العرض',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
          for (final secKey in _tabConfig.sectionOrder)
            if (_tabConfig.isSectionVisible(secKey))
              _buildSectionByKey(secKey, displayKingdom),
          const SizedBox(height: 6),
          UnifiedSaveConfirmButton(
            key: const Key('save_castle_content_btn'),
            label: 'حفظ التعديلات',
            isLoading: widget.isSaving,
            fullWidth: false,
            onPressed: canSaveContent ? _saveCastleContent : null,
          ),
          if (widget.footer != null) ...[
            const SizedBox(height: 8),
            widget.footer!,
          ],
        ],
      ),
    );
  }
}

/// مكون عداد مشترك ومستقل لدرع الحماية ومضاد التجسس
class _ProtectionTimerWidget extends StatefulWidget {
  final String keyPrefix;
  final DateTime? expiresAtUtc;
  final int alertMinutes;
  final List<({String label, Duration duration})> presets;
  final ValueChanged<DateTime> onConfirmExpiry;
  final ValueChanged<int> onConfirmAlert;

  const _ProtectionTimerWidget({
    required this.keyPrefix,
    required this.expiresAtUtc,
    required this.alertMinutes,
    required this.presets,
    required this.onConfirmExpiry,
    required this.onConfirmAlert,
  });

  @override
  State<_ProtectionTimerWidget> createState() => _ProtectionTimerWidgetState();
}

class _ProtectionTimerWidgetState extends State<_ProtectionTimerWidget> {
  // 'now' = تفعيل الآن | 'remaining' = متبقي
  String _mode = 'now';
  Duration? _selectedPreset;
  late final TextEditingController _daysCtrl;
  late final TextEditingController _hoursCtrl;
  late final TextEditingController _minsCtrl;
  late final TextEditingController _secsCtrl;

  @override
  void initState() {
    super.initState();
    _daysCtrl = TextEditingController();
    _hoursCtrl = TextEditingController();
    _minsCtrl = TextEditingController();
    _secsCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _daysCtrl.dispose();
    _hoursCtrl.dispose();
    _minsCtrl.dispose();
    _secsCtrl.dispose();
    super.dispose();
  }

  String _formatRemaining() {
    final exp = widget.expiresAtUtc;
    if (exp == null) return 'غير مفعل';
    final diff = exp.toUtc().difference(DateTime.now().toUtc());
    if (diff.isNegative || diff.inSeconds <= 0) return 'غير مفعل';
    final d = diff.inDays;
    final h = diff.inHours % 24;
    final m = diff.inMinutes % 60;
    final s = diff.inSeconds % 60;
    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return d > 0 ? '$dي $hh:$mm:$ss' : '$hh:$mm:$ss';
  }

  void _handleConfirm() {
    final nowUtc = DateTime.now().toUtc();
    if (_mode == 'now') {
      if (_selectedPreset == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اختر المدة أولاً ثم اضغط تأكيد.')),
        );
        return;
      }
      widget.onConfirmExpiry(nowUtc.add(_selectedPreset!));
    } else {
      final d = int.tryParse(_daysCtrl.text.trim()) ?? 0;
      final h = int.tryParse(_hoursCtrl.text.trim()) ?? 0;
      final m = int.tryParse(_minsCtrl.text.trim()) ?? 0;
      final s = int.tryParse(_secsCtrl.text.trim()) ?? 0;
      if (d == 0 && h == 0 && m == 0 && s == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أدخل المدة المتبقية أولاً.')),
        );
        return;
      }
      widget.onConfirmExpiry(
        nowUtc.add(Duration(days: d, hours: h, minutes: m, seconds: s)),
      );
      _daysCtrl.clear();
      _hoursCtrl.clear();
      _minsCtrl.clear();
      _secsCtrl.clear();
    }
  }

  Future<void> _openAlertDialog() async {
    int selected = widget.alertMinutes;
    final customCtrl = TextEditingController(
      text: ![0, 15, 30, 60, 120, 240].contains(selected) ? '$selected' : '',
    );
    bool isCustom = ![0, 15, 30, 60, 120, 240].contains(selected);

    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text(
            'التنبيه',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final opt in const [
                  (val: 0, label: 'بدون تنبيه'),
                  (val: 15, label: '15 دقيقة'),
                  (val: 30, label: '30 دقيقة'),
                  (val: 60, label: 'ساعة'),
                  (val: 120, label: 'ساعتان'),
                  (val: 240, label: '4 ساعات'),
                ])
                  RadioListTile<int>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: opt.val,
                    groupValue: isCustom ? -1 : selected,
                    title: Text(opt.label, style: const TextStyle(fontSize: 13)),
                    onChanged: (v) {
                      if (v == null) return;
                      setDlg(() {
                        isCustom = false;
                        selected = v;
                      });
                    },
                  ),
                RadioListTile<int>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: -1,
                  groupValue: isCustom ? -1 : selected,
                  title: const Text('مدة مخصصة', style: TextStyle(fontSize: 13)),
                  onChanged: (_) => setDlg(() => isCustom = true),
                ),
                if (isCustom)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextField(
                      controller: customCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'عدد الدقائق',
                        isDense: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final val = isCustom
                    ? (int.tryParse(customCtrl.text.trim()) ?? 0)
                    : selected;
                Navigator.pop(ctx, val);
              },
              child: const Text('تأكيد'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final exp = widget.expiresAtUtc;
    if (result > 0 && exp != null) {
      final remMins = exp.toUtc().difference(DateTime.now().toUtc()).inMinutes;
      if (result > remMins && remMins > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تنبيه: مدة التنبيه أطول من الوقت المتبقي للعداد.'),
          ),
        );
      }
    }
    widget.onConfirmAlert(result);
  }

  @override
  Widget build(BuildContext context) {
    final remainingText = _formatRemaining();
    final isInactive = remainingText == 'غير مفعل';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // عند عدم التفعيل يُعرض فقط «غير مفعل» دون تسمية الوقت المتبقي أو عداد صفري
        Container(
          key: Key('${widget.keyPrefix}_countdown_display'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkSurfaceSubtle
                : AppColors.lightSurfaceSubtle,
            borderRadius: BorderRadius.circular(8),
          ),
          child: isInactive
              ? const Center(
                  child: Text(
                    'غير مفعل',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.lightTextSecondary,
                    ),
                  ),
                )
              : Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'الوقت المتبقي',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        remainingText,
                        style: AppTheme.numericStyle(
                          context,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        // زر التنبيه أسفل العداد مباشرة
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: Key('${widget.keyPrefix}_alert_btn'),
            onPressed: _openAlertDialog,
            icon: const Icon(Icons.notifications_outlined, size: 16),
            label: Text(
              widget.alertMinutes > 0
                  ? 'التنبيه (${widget.alertMinutes} د)'
                  : 'التنبيه',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // اختيار طريقة الإدخال: تفعيل الآن | متبقي
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                key: Key('${widget.keyPrefix}_mode_now'),
                label: const Center(child: Text('تفعيل الآن')),
                selected: _mode == 'now',
                onSelected: (_) => setState(() => _mode = 'now'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                key: Key('${widget.keyPrefix}_mode_remaining'),
                label: const Center(child: Text('متبقي')),
                selected: _mode == 'remaining',
                onSelected: (_) => setState(() => _mode = 'remaining'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_mode == 'now')
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: widget.presets.map((p) {
              final selected = _selectedPreset == p.duration;
              return ChoiceChip(
                key: Key('${widget.keyPrefix}_preset_${p.label}'),
                label: Text(p.label, style: const TextStyle(fontSize: 12)),
                selected: selected,
                onSelected: (_) => setState(() => _selectedPreset = p.duration),
              );
            }).toList(),
          )
        else
          // 4 خانات مرتبة بصريًا من اليسار إلى اليمين: أيام | ساعات | دقائق | ثوانٍ
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                Expanded(
                  child: _buildTimeBox(
                    key: Key('${widget.keyPrefix}_days_field'),
                    controller: _daysCtrl,
                    label: 'أيام',
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildTimeBox(
                    key: Key('${widget.keyPrefix}_hours_field'),
                    controller: _hoursCtrl,
                    label: 'ساعات',
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildTimeBox(
                    key: Key('${widget.keyPrefix}_mins_field'),
                    controller: _minsCtrl,
                    label: 'دقائق',
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildTimeBox(
                    key: Key('${widget.keyPrefix}_secs_field'),
                    controller: _secsCtrl,
                    label: 'ثوانٍ',
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.center,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            child: FilledButton(
              key: Key('${widget.keyPrefix}_confirm_btn'),
              onPressed: _handleConfirm,
              child: const Text('تأكيد'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimeBox({
    required Key key,
    required TextEditingController controller,
    required String label,
  }) {
    return TextFormField(
      key: key,
      controller: controller,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: AppTheme.numericStyle(context, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      ),
    );
  }
}
