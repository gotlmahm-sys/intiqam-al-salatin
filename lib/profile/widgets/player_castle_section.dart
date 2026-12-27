import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../services/player_profile_repository.dart';

/// قسم القلعة المنظم في بطاقات واضحة:
/// 1. الهوية والمملكة (اسم القلعة، UID، رقم المملكة، اسم التحالف، خط القلعة، Power عشري)
/// 2. المستويات والهيبة (مستوى القلعة 1–30 أو هيبة 1–10، المجد 1–70، الأمير 1–110 + شارة ماكس)
/// 3. درع الحماية ومضاد التجسس (أيام/ساعات/دقائق/ثوانٍ + قائمة ترتيب المملكة حسب الأقرب للانتهاء)
/// 4. قائد المملكة وأعضاء المملكة مصنّفين حسب أدوارهم
/// 5. السمات والوحوش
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
  late final TextEditingController _castleNameCtrl;
  late final TextEditingController _uidCtrl;
  late final TextEditingController _kingdomNumCtrl;
  late final TextEditingController _allianceCtrl;
  late final TextEditingController _powerCtrl;
  late final TextEditingController _castleLevelCtrl;
  late final TextEditingController _prestigeCtrl;
  late final TextEditingController _gloryCtrl;
  late final TextEditingController _princeCtrl;
  late final TextEditingController _oldMonsterCtrl;
  late final TextEditingController _newMonsterCtrl;
  late final TextEditingController _oldTitanCtrl;
  late final TextEditingController _newTitanCtrl;
  late final TextEditingController _infAttrCtrl;
  late final TextEditingController _archAttrCtrl;
  late final TextEditingController _cavAttrCtrl;
  late final TextEditingController _tempNameCtrl;
  late final TextEditingController _allianceLeaderCtrl;
  late final TextEditingController _rallyCapCtrl;
  late final TextEditingController _reinfCapCtrl;
  late final TextEditingController _superTypeCtrl;
  late final TextEditingController _eagleLevelCtrl;
  late final TextEditingController _buildingGloryCtrl;
  late final TextEditingController _shrineInfoCtrl;

  // درع الحماية ومضاد التجسس (أيام / ساعات / دقائق / ثوانٍ)
  late final TextEditingController _shieldDaysCtrl;
  late final TextEditingController _shieldHoursCtrl;
  late final TextEditingController _shieldMinsCtrl;
  late final TextEditingController _shieldSecsCtrl;
  late final TextEditingController _antiSpyDaysCtrl;
  late final TextEditingController _antiSpyHoursCtrl;
  late final TextEditingController _antiSpyMinsCtrl;
  late final TextEditingController _antiSpySecsCtrl;

  int _shieldAlertMinutes = 30;
  int _antiSpyAlertMinutes = 30;
  Timer? _countdownTimer;
  bool _hasUnsavedChanges = false;
  bool _isPopulating = false;

  late final FocusNode _castleNameFocus;
  late final FocusNode _uidFocus;
  late String _castleLine;
  late bool _isPrestigeSelected;
  late bool _isEditMode;

  CoordinatorLevelBounds _bounds = const CoordinatorLevelBounds(
    maxCastleLevel: 30,
    maxPrestigeLevel: 10,
    maxGloryLevel: 70,
    maxPrinceLevel: 110,
  );
  List<Map<String, dynamic>> _kingdomMembers = const [];
  String? _uidWarning;

  static const _lineOptions = <MapEntry<String, String>>[
    MapEntry('archers', 'رماة'),
    MapEntry('infantry', 'مشاة'),
    MapEntry('dual', 'خطين'),
  ];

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
    _uidCtrl = TextEditingController();
    _kingdomNumCtrl = TextEditingController();
    _allianceCtrl = TextEditingController();
    _powerCtrl = TextEditingController();
    _castleLevelCtrl = TextEditingController();
    _prestigeCtrl = TextEditingController();
    _gloryCtrl = TextEditingController();
    _princeCtrl = TextEditingController();
    _oldMonsterCtrl = TextEditingController();
    _newMonsterCtrl = TextEditingController();
    _oldTitanCtrl = TextEditingController();
    _newTitanCtrl = TextEditingController();
    _infAttrCtrl = TextEditingController();
    _archAttrCtrl = TextEditingController();
    _cavAttrCtrl = TextEditingController();
    _tempNameCtrl = TextEditingController();
    _allianceLeaderCtrl = TextEditingController();
    _rallyCapCtrl = TextEditingController();
    _reinfCapCtrl = TextEditingController();
    _superTypeCtrl = TextEditingController();
    _eagleLevelCtrl = TextEditingController();
    _buildingGloryCtrl = TextEditingController();
    _shrineInfoCtrl = TextEditingController();

    _shieldDaysCtrl = TextEditingController();
    _shieldHoursCtrl = TextEditingController();
    _shieldMinsCtrl = TextEditingController();
    _shieldSecsCtrl = TextEditingController();
    _antiSpyDaysCtrl = TextEditingController();
    _antiSpyHoursCtrl = TextEditingController();
    _antiSpyMinsCtrl = TextEditingController();
    _antiSpySecsCtrl = TextEditingController();

    _castleNameFocus = FocusNode();
    _uidFocus = FocusNode();

    for (final ctrl in [
      _castleNameCtrl,
      _uidCtrl,
      _kingdomNumCtrl,
      _allianceCtrl,
      _powerCtrl,
      _castleLevelCtrl,
      _prestigeCtrl,
      _gloryCtrl,
      _princeCtrl,
      _oldMonsterCtrl,
      _newMonsterCtrl,
      _oldTitanCtrl,
      _newTitanCtrl,
      _infAttrCtrl,
      _archAttrCtrl,
      _cavAttrCtrl,
      _tempNameCtrl,
      _allianceLeaderCtrl,
      _rallyCapCtrl,
      _reinfCapCtrl,
      _superTypeCtrl,
      _eagleLevelCtrl,
      _buildingGloryCtrl,
      _shrineInfoCtrl,
      _shieldDaysCtrl,
      _shieldHoursCtrl,
      _shieldMinsCtrl,
      _shieldSecsCtrl,
      _antiSpyDaysCtrl,
      _antiSpyHoursCtrl,
      _antiSpyMinsCtrl,
      _antiSpySecsCtrl,
    ]) {
      ctrl.addListener(_markDirty);
    }

    _populateControllers();
    _loadBoundsAndMembers();
    _startCountdownTimerIfNeeded();
  }

  void _markDirty() {
    if (_isPopulating || !_isEditMode || _hasUnsavedChanges) return;
    setState(() => _hasUnsavedChanges = true);
  }

  void _startCountdownTimerIfNeeded() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final p = widget.profile;
      if (p.peaceShieldExpiresAt != null || p.antiSpyExpiresAt != null) {
        setState(() {});
      }
    });
  }

  void _populateControllers() {
    _isPopulating = true;
    final p = widget.profile;
    final init = p.isInitialized;
    final cf = p.customFields;
    _castleNameCtrl.text = init ? p.castleName : '';
    _uidCtrl.text = p.playerUid;
    _kingdomNumCtrl.text = init && p.kingdomNumber > 0
        ? '${p.kingdomNumber}'
        : '';
    _allianceCtrl.text = p.allianceTag;
    _powerCtrl.text = init && p.combatPower > 0 ? '${p.combatPower}' : '';
    _isPrestigeSelected = p.prestigeLevel != null && p.prestigeLevel! > 0;
    _castleLevelCtrl.text = init && !_isPrestigeSelected && p.castleLevel > 0
        ? '${p.castleLevel}'
        : '';
    _prestigeCtrl.text = init && _isPrestigeSelected
        ? '${p.prestigeLevel}'
        : '';
    _gloryCtrl.text = init && p.gloryLevel > 0 ? '${p.gloryLevel}' : '';
    _princeCtrl.text = init && p.princeLevel > 0 ? '${p.princeLevel}' : '';
    _oldMonsterCtrl.text = init && p.oldMonsterLevel > 0
        ? '${p.oldMonsterLevel}'
        : '';
    _newMonsterCtrl.text = init && p.newMonsterLevel > 0
        ? '${p.newMonsterLevel}'
        : '';
    _oldTitanCtrl.text = init && p.oldTitanLevel > 0
        ? '${p.oldTitanLevel}'
        : '';
    _newTitanCtrl.text = init && p.newTitanLevel > 0
        ? '${p.newTitanLevel}'
        : '';
    _infAttrCtrl.text = init && p.infantryAttributeAttack > 0
        ? '${p.infantryAttributeAttack.toInt()}'
        : '';
    _archAttrCtrl.text = init && p.archersAttributeAttack > 0
        ? '${p.archersAttributeAttack.toInt()}'
        : '';
    _cavAttrCtrl.text = init && p.cavalryAttributeAttack > 0
        ? '${p.cavalryAttributeAttack.toInt()}'
        : '';

    _tempNameCtrl.text = cf['temporary_name']?.toString() ?? '';
    _allianceLeaderCtrl.text = cf['alliance_leader']?.toString() ?? '';
    _rallyCapCtrl.text = cf['rally_capacity']?.toString() ?? '';
    _reinfCapCtrl.text = cf['reinforcement_capacity']?.toString() ?? '';
    _superTypeCtrl.text = cf['super_type']?.toString() ?? '';
    _eagleLevelCtrl.text = cf['eagle_level']?.toString() ?? '';
    _buildingGloryCtrl.text = cf['building_glory']?.toString() ?? '';
    _shrineInfoCtrl.text = cf['shrine_info']?.toString() ?? '';
    _shieldAlertMinutes =
        int.tryParse(cf['shield_alert_minutes']?.toString() ?? '') ?? 30;
    _antiSpyAlertMinutes =
        int.tryParse(cf['antispy_alert_minutes']?.toString() ?? '') ?? 30;

    _castleLine = p.castleLine;
    _isEditMode = !p.isInitialized;
    _hasUnsavedChanges = false;
    _isPopulating = false;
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

  @override
  void didUpdateWidget(covariant PlayerCastleSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.profile.updatedAt != widget.profile.updatedAt) {
      _populateControllers();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _castleNameCtrl.dispose();
    _uidCtrl.dispose();
    _kingdomNumCtrl.dispose();
    _allianceCtrl.dispose();
    _powerCtrl.dispose();
    _castleLevelCtrl.dispose();
    _prestigeCtrl.dispose();
    _gloryCtrl.dispose();
    _princeCtrl.dispose();
    _oldMonsterCtrl.dispose();
    _newMonsterCtrl.dispose();
    _oldTitanCtrl.dispose();
    _newTitanCtrl.dispose();
    _infAttrCtrl.dispose();
    _archAttrCtrl.dispose();
    _cavAttrCtrl.dispose();
    _tempNameCtrl.dispose();
    _allianceLeaderCtrl.dispose();
    _rallyCapCtrl.dispose();
    _reinfCapCtrl.dispose();
    _superTypeCtrl.dispose();
    _eagleLevelCtrl.dispose();
    _buildingGloryCtrl.dispose();
    _shrineInfoCtrl.dispose();
    _shieldDaysCtrl.dispose();
    _shieldHoursCtrl.dispose();
    _shieldMinsCtrl.dispose();
    _shieldSecsCtrl.dispose();
    _antiSpyDaysCtrl.dispose();
    _antiSpyHoursCtrl.dispose();
    _antiSpyMinsCtrl.dispose();
    _antiSpySecsCtrl.dispose();
    _castleNameFocus.dispose();
    _uidFocus.dispose();
    super.dispose();
  }

  DateTime? _computeExpiryFromInputs({
    required TextEditingController daysCtrl,
    required TextEditingController hoursCtrl,
    required TextEditingController minsCtrl,
    required TextEditingController secsCtrl,
    required DateTime? existing,
  }) {
    final d = int.tryParse(daysCtrl.text.trim()) ?? 0;
    final h = int.tryParse(hoursCtrl.text.trim()) ?? 0;
    final m = int.tryParse(minsCtrl.text.trim()) ?? 0;
    final s = int.tryParse(secsCtrl.text.trim()) ?? 0;
    if (d == 0 && h == 0 && m == 0 && s == 0) {
      return existing;
    }
    return DateTime.now().toUtc().add(
      Duration(days: d, hours: h, minutes: m, seconds: s),
    );
  }

  Future<void> _handleSave() async {
    final activeKingdom = ActiveKingdomService.instance;
    final parsedKingdom = int.tryParse(_kingdomNumCtrl.text.trim());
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
                claim.errorMessage ??
                    'UID مكرر — تم تعليقه وإشعار مالك النظام.',
              ),
            ),
          );
        }
        return;
      }
    }

    final castleLvl = _isPrestigeSelected
        ? _bounds.maxCastleLevel
        : (int.tryParse(_castleLevelCtrl.text.trim()) ?? 1)
            .clamp(1, _bounds.maxCastleLevel);
    final prestigeLvl = _isPrestigeSelected
        ? (int.tryParse(_prestigeCtrl.text.trim()) ?? 1)
            .clamp(1, _bounds.maxPrestigeLevel)
        : null;
    final glory = (int.tryParse(_gloryCtrl.text.trim()) ?? 1)
        .clamp(1, _bounds.maxGloryLevel);
    final prince = (int.tryParse(_princeCtrl.text.trim()) ?? 1)
        .clamp(1, _bounds.maxPrinceLevel);
    final power =
        double.tryParse(_powerCtrl.text.trim().replaceAll(',', '.')) ??
        widget.profile.combatPower;
    final oldM = (int.tryParse(_oldMonsterCtrl.text.trim()) ?? 1).clamp(1, 350);
    final newM = (int.tryParse(_newMonsterCtrl.text.trim()) ?? 1).clamp(1, 450);
    final oldTitan = (int.tryParse(_oldTitanCtrl.text.trim()) ?? 1).clamp(
      1,
      _bounds.maxOldTitanLevel,
    );
    final newTitan = (int.tryParse(_newTitanCtrl.text.trim()) ?? 1).clamp(
      1,
      _bounds.maxNewTitanLevel,
    );
    final infA = (double.tryParse(_infAttrCtrl.text.trim()) ?? 0).clamp(
      0.0,
      5.0,
    );
    final archA = (double.tryParse(_archAttrCtrl.text.trim()) ?? 0).clamp(
      0.0,
      5.0,
    );
    final cavA = (double.tryParse(_cavAttrCtrl.text.trim()) ?? 0).clamp(
      0.0,
      5.0,
    );

    final shieldExpiry = _computeExpiryFromInputs(
      daysCtrl: _shieldDaysCtrl,
      hoursCtrl: _shieldHoursCtrl,
      minsCtrl: _shieldMinsCtrl,
      secsCtrl: _shieldSecsCtrl,
      existing: widget.profile.peaceShieldExpiresAt,
    );
    final antiSpyExpiry = _computeExpiryFromInputs(
      daysCtrl: _antiSpyDaysCtrl,
      hoursCtrl: _antiSpyHoursCtrl,
      minsCtrl: _antiSpyMinsCtrl,
      secsCtrl: _antiSpySecsCtrl,
      existing: widget.profile.antiSpyExpiresAt,
    );

    final internalId = widget.profile.internalPlayerId.isNotEmpty
        ? widget.profile.internalPlayerId
        : widget.profile.id;

    final nextCustom = Map<String, dynamic>.from(widget.profile.customFields);
    void setOrRemove(String key, String val) {
      final t = val.trim();
      if (t.isEmpty) {
        nextCustom.remove(key);
      } else {
        nextCustom[key] = t;
      }
    }

    setOrRemove('temporary_name', _tempNameCtrl.text);
    setOrRemove('alliance_leader', _allianceLeaderCtrl.text);
    setOrRemove('rally_capacity', _rallyCapCtrl.text);
    setOrRemove('reinforcement_capacity', _reinfCapCtrl.text);
    setOrRemove('super_type', _superTypeCtrl.text);
    setOrRemove('eagle_level', _eagleLevelCtrl.text);
    setOrRemove('building_glory', _buildingGloryCtrl.text);
    setOrRemove('shrine_info', _shrineInfoCtrl.text);
    nextCustom['shield_alert_minutes'] = _shieldAlertMinutes;
    nextCustom['antispy_alert_minutes'] = _antiSpyAlertMinutes;
    if (shieldExpiry != null &&
        shieldExpiry != widget.profile.peaceShieldExpiresAt) {
      nextCustom['shield_started_at_utc'] = DateTime.now()
          .toUtc()
          .toIso8601String();
    }
    if (antiSpyExpiry != null &&
        antiSpyExpiry != widget.profile.antiSpyExpiresAt) {
      nextCustom['antispy_started_at_utc'] = DateTime.now()
          .toUtc()
          .toIso8601String();
    }

    final updated = widget.profile.copyWith(
      internalPlayerId: internalId,
      castleName: _castleNameCtrl.text.trim(),
      playerUid: uidText,
      kingdomNumber: resolvedKingdom,
      allianceTag: _isKingdomOwner
          ? _allianceCtrl.text.trim()
          : widget.profile.allianceTag,
      castleLine: _castleLine,
      castleLevel: castleLvl,
      prestigeLevel: prestigeLvl,
      clearPrestigeLevel: !_isPrestigeSelected,
      gloryLevel: glory,
      princeLevel: prince,
      combatPower: power,
      oldMonsterLevel: oldM,
      newMonsterLevel: newM,
      oldTitanLevel: oldTitan,
      newTitanLevel: newTitan,
      infantryAttributeAttack: infA,
      archersAttributeAttack: archA,
      cavalryAttributeAttack: cavA,
      peaceShieldExpiresAt: shieldExpiry,
      antiSpyExpiresAt: antiSpyExpiry,
      customFields: nextCustom,
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    widget.onSave(updated);
    if (mounted) {
      setState(() {
        _uidWarning = null;
        _isEditMode = false;
        _hasUnsavedChanges = false;
      });
    }
  }

  Future<void> _handleCancelEdit() async {
    if (_hasUnsavedChanges) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تعديلات غير محفوظة'),
          content: const Text(
            'لديك تعديلات غير محفوظة في بيانات القلعة. هل تريد تجاهلها والعودة إلى وضع العرض؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('البقاء للتعديل'),
            ),
            FilledButton(
              key: const Key('discard_castle_changes_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تجاهل والعودة'),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    _populateControllers();
    if (mounted) {
      setState(() {
        _isEditMode = false;
        _hasUnsavedChanges = false;
      });
    }
  }

  String _formatLiveUtcCountdown(DateTime? expiresAtUtc) {
    if (expiresAtUtc == null) return 'غير مفعل';
    final diff = expiresAtUtc.toUtc().difference(DateTime.now().toUtc());
    if (diff.isNegative || diff.inSeconds <= 0) return 'منتهي';
    final d = diff.inDays;
    final h = diff.inHours % 24;
    final m = diff.inMinutes % 60;
    final s = diff.inSeconds % 60;
    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return d > 0 ? '$dي $hh:$mm:$ss' : '$hh:$mm:$ss';
  }

  void _activateTimerNow({required bool isShield, Duration? preset}) {
    final nowUtc = DateTime.now().toUtc();
    DateTime? targetExpiry;
    if (preset != null) {
      targetExpiry = nowUtc.add(preset);
    } else {
      targetExpiry = _computeExpiryFromInputs(
        daysCtrl: isShield ? _shieldDaysCtrl : _antiSpyDaysCtrl,
        hoursCtrl: isShield ? _shieldHoursCtrl : _antiSpyHoursCtrl,
        minsCtrl: isShield ? _shieldMinsCtrl : _antiSpyMinsCtrl,
        secsCtrl: isShield ? _shieldSecsCtrl : _antiSpySecsCtrl,
        existing: null,
      );
    }
    if (targetExpiry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حدد المدة أو اختر مدة جاهزة أولاً.')),
      );
      return;
    }
    final nextCustom = Map<String, dynamic>.from(widget.profile.customFields)
      ..[isShield ? 'shield_started_at_utc' : 'antispy_started_at_utc'] =
          nowUtc.toIso8601String()
      ..['shield_alert_minutes'] = _shieldAlertMinutes
      ..['antispy_alert_minutes'] = _antiSpyAlertMinutes;
    final updated = widget.profile.copyWith(
      peaceShieldExpiresAt: isShield
          ? targetExpiry
          : widget.profile.peaceShieldExpiresAt,
      antiSpyExpiresAt: isShield
          ? widget.profile.antiSpyExpiresAt
          : targetExpiry,
      customFields: nextCustom,
      isInitialized: true,
      updatedAt: DateTime.now(),
    );
    widget.onSave(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم بدء ${isShield ? 'درع الحماية' : 'مضاد التجسس'} بتوقيت UTC ويستمر العد عند إغلاق الصفحة.',
        ),
      ),
    );
  }

  Widget _buildMaxBadge(bool isMax) {
    if (!isMax) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsetsDirectional.only(start: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.lightPrimary,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'ماكس',
        style: TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    Key? cardKey,
    required String title,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
    bool initiallyExpanded = true,
  }) {
    return Card(
      key: cardKey,
      margin: const EdgeInsets.only(bottom: 14),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        leading: Icon(icon, size: 18, color: AppColors.lightPrimary),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        trailing: trailing,
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          const Divider(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildKingdomMembersCard() {
    final grouped = <String, List<Map<String, dynamic>>>{
      'kingdom_owner': [],
      'coordinator': [],
      'assistant': [],
      'player': [],
    };
    for (final m in _kingdomMembers) {
      final r = (m['role']?.toString() ?? 'player').toLowerCase();
      grouped.putIfAbsent(r, () => []).add(m);
    }

    final koList = grouped['kingdom_owner'] ?? const [];
    final koDisplay = koList.isNotEmpty
        ? (koList.first['name']?.toString() ?? widget.profile.coordinatorName)
        : widget.profile.coordinatorName;

    const roleTitles = <String, String>{
      'kingdom_owner': 'قائد المملكة',
      'coordinator': 'المنسقون',
      'assistant': 'مساعدو المنسقين',
      'player': 'اللاعبون',
    };

    return _buildSectionCard(
      cardKey: const Key('castle_kingdom_members_card'),
      title: 'قائد المملكة وأعضاء المملكة',
      icon: Icons.groups_outlined,
      children: [
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('قائد المملكة'),
          trailing: Text(
            koDisplay.isEmpty ? 'غير محدد' : koDisplay,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'أعضاء المملكة مصنّفون حسب الدور:',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        if (_kingdomMembers.isEmpty)
          const Text(
            'لا توجد قائمة أعضاء محملة حالياً في الوضع المحلي.',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          )
        else
          ...roleTitles.entries.map((entry) {
            final members = grouped[entry.key] ?? const [];
            if (members.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.value} (${members.length})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: members
                        .map(
                          (m) => Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              m['name']?.toString() ?? 'عضو',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildShieldRankingCard() {
    final p = widget.profile;
    final shieldCountdown = _formatLiveUtcCountdown(p.peaceShieldExpiresAt);
    final antiSpyCountdown = _formatLiveUtcCountdown(p.antiSpyExpiresAt);
    final shieldExpired =
        p.peaceShieldExpiresAt != null &&
        !p.peaceShieldExpiresAt!.toUtc().isAfter(DateTime.now().toUtc());
    final antiSpyExpired =
        p.antiSpyExpiresAt != null &&
        !p.antiSpyExpiresAt!.toUtc().isAfter(DateTime.now().toUtc());
    final entries = <({
      String label,
      String status,
      DateTime? expiresAt,
      bool isExpired,
      int alertMins,
    })>[
      (
        label: 'درع الحماية',
        status: shieldCountdown,
        expiresAt: p.peaceShieldExpiresAt,
        isExpired: shieldExpired,
        alertMins: _shieldAlertMinutes,
      ),
      (
        label: 'مضاد التجسس',
        status: antiSpyCountdown,
        expiresAt: p.antiSpyExpiresAt,
        isExpired: antiSpyExpired,
        alertMins: _antiSpyAlertMinutes,
      ),
    ];
    entries.sort((a, b) {
      if (a.expiresAt == null && b.expiresAt == null) return 0;
      if (a.expiresAt == null) return 1;
      if (b.expiresAt == null) return -1;
      return a.expiresAt!.compareTo(b.expiresAt!);
    });

    final notifStatusText = kIsWeb
        ? 'مصدر البيانات: السجل المحلي المحفوظ للقلعة • إشعارات المتصفح غير ممنوحة أو تعتمد على إعدادات المتصفح؛ التنبيه محفوظ بتوقيت UTC.'
        : 'مصدر البيانات: السجل المحلي المحفوظ للقلعة • إشعارات النظام تعتمد على صلاحية الجهاز؛ التنبيه محفوظ بتوقيت UTC.';

    return _buildSectionCard(
      cardKey: const Key('castle_shield_ranking_card'),
      title: 'درع الحماية ومضاد التجسس (عداد UTC حي)',
      icon: Icons.security_outlined,
      children: [
        ...entries.map(
          (e) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: e.isExpired
                  ? AppColors.statusDanger.withValues(alpha: 0.08)
                  : AppColors.lightSurfaceSubtle,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        e.alertMins > 0
                            ? 'تنبيه قبل الانتهاء بـ ${e.alertMins} دقيقة'
                            : 'التنبيه قبل الانتهاء: متوقف',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    e.status,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: e.isExpired
                          ? AppColors.statusDanger
                          : AppColors.lightNumericText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          notifStatusText,
          key: const Key('shield_notification_status_text'),
          style: const TextStyle(fontSize: 11, color: AppColors.lightTextSecondary),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeKingdom = ActiveKingdomService.instance;
    final membershipKingdom = activeKingdom.activeKingdomNumber;
    final displayKingdom = membershipKingdom ?? widget.profile.kingdomNumber;

    if (!_isEditMode) {
      final p = widget.profile;
      final lineLabel = _lineOptions
          .firstWhere(
            (o) => o.key == _castleLine,
            orElse: () => _lineOptions.first,
          )
          .value;
      final isCastleMax =
          p.prestigeLevel == null && p.castleLevel >= _bounds.maxCastleLevel;
      final isPrestigeMax =
          p.prestigeLevel != null &&
          p.prestigeLevel! >= _bounds.maxPrestigeLevel;
      final isGloryMax = p.gloryLevel >= _bounds.maxGloryLevel;
      final isPrinceMax = p.princeLevel >= _bounds.maxPrinceLevel;

      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionCard(
              cardKey: const Key('castle_view_mode_card'),
              title: 'الهوية والمملكة',
              icon: Icons.castle_outlined,
              trailing: OutlinedButton.icon(
                key: const Key('castle_edit_btn'),
                onPressed: () => setState(() => _isEditMode = true),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('تعديل'),
              ),
              children: [
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('اسم القلعة'),
                  trailing: Text(
                    p.castleName.isEmpty ? 'غير محدد' : p.castleName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('UID'),
                  trailing: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      p.playerUid.isEmpty ? 'غير محدد' : p.playerUid,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                ListTile(
                  key: const Key('castle_kingdom_readonly_box'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('رقم المملكة'),
                  trailing: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '#$displayKingdom',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('اسم التحالف'),
                  trailing: Text(
                    p.allianceTag.isEmpty ? 'غير محدد' : p.allianceTag,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('القوة'),
                  trailing: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      p.combatPower > 0 ? p.combatPower.toStringAsFixed(2) : '—',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('خط القلعة'),
                  trailing: Text(
                    lineLabel,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (p.customFields['temporary_name'] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('الاسم المؤقت'),
                    trailing: Text(
                      '${p.customFields['temporary_name']}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                if (p.customFields['alliance_leader'] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('قائد الحلف'),
                    trailing: Text(
                      '${p.customFields['alliance_leader']}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
            _buildSectionCard(
              cardKey: const Key('castle_levels_view_card'),
              title: 'مستويات القلعة والأمير',
              icon: Icons.military_tech_outlined,
              children: [
                if (p.prestigeLevel != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('هيبة القلعة (1–10)'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${p.prestigeLevel}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        _buildMaxBadge(isPrestigeMax),
                      ],
                    ),
                  )
                else
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('مستوى القلعة (1–30)'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${p.castleLevel}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        _buildMaxBadge(isCastleMax),
                      ],
                    ),
                  ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('مجد القلعة (1–70)'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${p.gloryLevel}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      _buildMaxBadge(isGloryMax),
                    ],
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('مستوى الأمير (1–110)'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${p.princeLevel}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      _buildMaxBadge(isPrinceMax),
                    ],
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('المارد القديم (1–350)'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${p.oldTitanLevel}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      _buildMaxBadge(p.oldTitanLevel >= _bounds.maxOldTitanLevel),
                    ],
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('المارد الجديد (1–450)'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${p.newTitanLevel}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      _buildMaxBadge(p.newTitanLevel >= _bounds.maxNewTitanLevel),
                    ],
                  ),
                ),
              ],
            ),
            _buildShieldRankingCard(),
            _buildKingdomMembersCard(),
            _buildSectionCard(
              cardKey: const Key('castle_attributes_view_card'),
              title: 'السمات والوحوش والقدرات',
              icon: Icons.auto_awesome_outlined,
              children: [
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الوحش القديم (1–350) / الجديد (1–450)'),
                  trailing: Text(
                    '${p.oldMonsterLevel} / ${p.newMonsterLevel}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('السمات (مشاة / رماة / فرسان 0–5)'),
                  trailing: Text(
                    '${p.infantryAttributeAttack.toInt()} / ${p.archersAttributeAttack.toInt()} / ${p.cavalryAttributeAttack.toInt()}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (p.customFields['rally_capacity'] != null ||
                    p.customFields['reinforcement_capacity'] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('حجم الحشد / التعزيزات'),
                    trailing: Text(
                      '${p.customFields['rally_capacity'] ?? '—'} / ${p.customFields['reinforcement_capacity'] ?? '—'}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                if (p.customFields['super_type'] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('نوع السوبر'),
                    trailing: Text(
                      '${p.customFields['super_type']}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                if (p.customFields['eagle_level'] != null ||
                    p.customFields['building_glory'] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('النسر / مجد المباني'),
                    trailing: Text(
                      '${p.customFields['eagle_level'] ?? '—'} / ${p.customFields['building_glory'] ?? '—'}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                if (p.customFields['shrine_info'] != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('بيانات المقام'),
                    trailing: Text(
                      '${p.customFields['shrine_info']}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
            if (widget.footer != null) ...[
              const SizedBox(height: 12),
              widget.footer!,
            ],
          ],
        ),
      );
    }

    final fields = [
      KeyboardFieldEntry(
        focusNode: _castleNameFocus,
        controller: _castleNameCtrl,
      ),
      KeyboardFieldEntry(focusNode: _uidFocus, controller: _uidCtrl),
    ];

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _hasUnsavedChanges) {
          _handleCancelEdit();
        }
      },
      child: KeyboardAwareFormScope(
        fields: fields,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                key: const Key('castle_edit_mode_bar'),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton.icon(
                        key: const Key('castle_back_to_view_btn'),
                        onPressed: _handleCancelEdit,
                        icon: const Icon(Icons.arrow_back, size: 18),
                        label: const Text('رجوع للعرض'),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            key: const Key('castle_cancel_edit_btn'),
                            onPressed: _handleCancelEdit,
                            child: const Text('إلغاء'),
                          ),
                          const SizedBox(width: 4),
                          FilledButton.icon(
                            key: const Key('castle_top_save_btn'),
                            onPressed: widget.isSaving ? null : _handleSave,
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('حفظ'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              _buildSectionCard(
                cardKey: const Key('castle_identity_edit_card'),
                title: 'الهوية والمملكة',
                icon: Icons.castle_outlined,
                children: [
                  TextFormField(
                    key: const Key('castle_name_field'),
                    controller: _castleNameCtrl,
                    focusNode: _castleNameFocus,
                    decoration: const InputDecoration(
                      labelText: 'اسم القلعة',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('castle_temp_name_field'),
                          controller: _tempNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'الاسم المؤقت',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          key: const Key('castle_alliance_leader_field'),
                          controller: _allianceLeaderCtrl,
                          decoration: const InputDecoration(
                            labelText: 'قائد الحلف',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextFormField(
                    key: const Key('castle_uid_field'),
                    controller: _uidCtrl,
                    focusNode: _uidFocus,
                    readOnly: widget.profile.playerUid.isNotEmpty,
                    decoration: InputDecoration(
                      labelText: 'UID',
                      border: const OutlineInputBorder(),
                      suffixIcon: widget.profile.playerUid.isNotEmpty
                          ? const Icon(Icons.lock_outline, size: 18)
                          : null,
                      errorText: _uidWarning,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextFormField(
                          key: const Key('castle_kingdom_number_field'),
                          controller: _kingdomNumCtrl,
                          readOnly: !_isKingdomOwner,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'رقم المملكة',
                            border: const OutlineInputBorder(),
                            suffixIcon: !_isKingdomOwner
                                ? const Icon(Icons.lock_outline, size: 16)
                                : null,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_alliance_field'),
                        controller: _allianceCtrl,
                        readOnly: !_isKingdomOwner,
                        decoration: InputDecoration(
                          labelText: 'اسم التحالف',
                          border: const OutlineInputBorder(),
                          suffixIcon: !_isKingdomOwner
                              ? const Icon(Icons.lock_outline, size: 16)
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextFormField(
                    key: const Key('castle_power_field'),
                    controller: _powerCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'القوة (يدعم الأرقام العشرية)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'خط القلعة',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _lineOptions.map((opt) {
                    final selected = _castleLine == opt.key;
                    return ChoiceChip(
                      key: Key('castle_line_${opt.key}'),
                      label: Text(
                        opt.value,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? context.appColors.textPrimary
                              : (isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.lightTextPrimary),
                        ),
                      ),
                      selected: selected,
                      selectedColor: context.appColors.primarySoft,
                      checkmarkColor: context.appColors.textPrimary,
                      side: BorderSide(
                        color: selected
                            ? context.appColors.primary
                            : (isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder),
                      ),
                      onSelected: (_) => setState(() => _castleLine = opt.key),
                    );
                  }).toList(),
                ),
              ],
            ),
            _buildSectionCard(
              cardKey: const Key('castle_levels_edit_card'),
              title: 'مستويات القلعة والأمير',
              icon: Icons.military_tech_outlined,
              children: [
                SwitchListTile(
                  key: const Key('castle_prestige_toggle'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تفعيل الهيبة (1–10)'),
                  subtitle: const Text(
                    'عند اختيار الهيبة يتم إخفاء حقل مستوى القلعة (1–30)',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _isPrestigeSelected,
                  onChanged: (val) => setState(() {
                    _isPrestigeSelected = val;
                  }),
                ),
                const SizedBox(height: 8),
                if (!_isPrestigeSelected)
                  TextFormField(
                    key: const Key('castle_level_field'),
                    controller: _castleLevelCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'مستوى القلعة (1–30)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  )
                else
                  TextFormField(
                    key: const Key('castle_prestige_field'),
                    controller: _prestigeCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'مستوى الهيبة (1–10)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_glory_level_field'),
                        controller: _gloryCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'مجد القلعة (1–70)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_prince_level_field'),
                        controller: _princeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'مستوى الأمير (1–110)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_old_titan_field'),
                        controller: _oldTitanCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'المارد القديم (1–350)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_new_titan_field'),
                        controller: _newTitanCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'المارد الجديد (1–450)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            _buildSectionCard(
              cardKey: const Key('castle_shield_antispy_edit_card'),
              title: 'درع الحماية ومضاد التجسس',
              icon: Icons.security_outlined,
              children: [
                const Text(
                  'مدة درع الحماية (أيام / ساعات / دقائق / ثوانٍ)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in const [
                      (label: '8 ساعات', dur: Duration(hours: 8)),
                      (label: '24 ساعة', dur: Duration(hours: 24)),
                      (label: '3 أيام', dur: Duration(days: 3)),
                      (label: '7 أيام', dur: Duration(days: 7)),
                    ])
                      ActionChip(
                        key: Key('shield_preset_${p.label}'),
                        label: Text(p.label, style: const TextStyle(fontSize: 11)),
                        onPressed: () =>
                            _activateTimerNow(isShield: true, preset: p.dur),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('shield_days_field'),
                        controller: _shieldDaysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'أيام',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextFormField(
                        key: const Key('shield_hours_field'),
                        controller: _shieldHoursCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ساعات',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextFormField(
                        key: const Key('shield_mins_field'),
                        controller: _shieldMinsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'دقائق',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextFormField(
                        key: const Key('shield_secs_field'),
                        controller: _shieldSecsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ثوانٍ',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        key: const Key('shield_alert_dropdown'),
                        isExpanded: true,
                        initialValue: _shieldAlertMinutes,
                        decoration: const InputDecoration(
                          labelText: 'تنبيه قبل انتهاء الدرع',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('بدون تنبيه')),
                          DropdownMenuItem(value: 15, child: Text('قبل 15 دقيقة')),
                          DropdownMenuItem(value: 30, child: Text('قبل 30 دقيقة')),
                          DropdownMenuItem(value: 60, child: Text('قبل ساعة')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _shieldAlertMinutes = v;
                              _hasUnsavedChanges = true;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      key: const Key('shield_start_now_btn'),
                      onPressed: () => _activateTimerNow(isShield: true),
                      child: const Text('بدء الدرع'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'مدة مضاد التجسس (أيام / ساعات / دقائق / ثوانٍ)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in const [
                      (label: '8 ساعات', dur: Duration(hours: 8)),
                      (label: '24 ساعة', dur: Duration(hours: 24)),
                      (label: '3 أيام', dur: Duration(days: 3)),
                    ])
                      ActionChip(
                        key: Key('antispy_preset_${p.label}'),
                        label: Text(p.label, style: const TextStyle(fontSize: 11)),
                        onPressed: () =>
                            _activateTimerNow(isShield: false, preset: p.dur),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('antispy_days_field'),
                        controller: _antiSpyDaysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'أيام',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextFormField(
                        key: const Key('antispy_hours_field'),
                        controller: _antiSpyHoursCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ساعات',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextFormField(
                        key: const Key('antispy_mins_field'),
                        controller: _antiSpyMinsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'دقائق',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextFormField(
                        key: const Key('antispy_secs_field'),
                        controller: _antiSpySecsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ثوانٍ',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        key: const Key('antispy_alert_dropdown'),
                        isExpanded: true,
                        initialValue: _antiSpyAlertMinutes,
                        decoration: const InputDecoration(
                          labelText: 'تنبيه قبل انتهاء مضاد التجسس',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('بدون تنبيه')),
                          DropdownMenuItem(value: 15, child: Text('قبل 15 دقيقة')),
                          DropdownMenuItem(value: 30, child: Text('قبل 30 دقيقة')),
                          DropdownMenuItem(value: 60, child: Text('قبل ساعة')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _antiSpyAlertMinutes = v;
                              _hasUnsavedChanges = true;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      key: const Key('antispy_start_now_btn'),
                      onPressed: () => _activateTimerNow(isShield: false),
                      child: const Text('بدء المضاد'),
                    ),
                  ],
                ),
              ],
            ),
            _buildKingdomMembersCard(),
            _buildSectionCard(
              cardKey: const Key('castle_attributes_edit_card'),
              title: 'السمات والوحوش',
              icon: Icons.auto_awesome_outlined,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_old_monster_field'),
                        controller: _oldMonsterCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الوحش القديم (1–350)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_new_monster_field'),
                        controller: _newMonsterCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الوحش الجديد (1–450)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_inf_attr_field'),
                        controller: _infAttrCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'سمات مشاة (0–5)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_arch_attr_field'),
                        controller: _archAttrCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'سمات رماة (0–5)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_cav_attr_field'),
                        controller: _cavAttrCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'سمات فرسان (0–5)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_rally_cap_field'),
                        controller: _rallyCapCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'حجم الحشد',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_reinf_cap_field'),
                        controller: _reinfCapCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'حجم التعزيزات',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_super_type_field'),
                        controller: _superTypeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'نوع السوبر',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_eagle_level_field'),
                        controller: _eagleLevelCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'مستوى النسر',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_building_glory_field'),
                        controller: _buildingGloryCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'مجد المباني',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        key: const Key('castle_shrine_info_field'),
                        controller: _shrineInfoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'بيانات المقام',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('cancel_castle_bottom_btn'),
                    onPressed: _handleCancelEdit,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('إلغاء'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('save_castle_btn'),
                    onPressed: widget.isSaving ? null : _handleSave,
                    icon: widget.isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: const Text('حفظ بيانات القلعة'),
                  ),
                ),
              ],
            ),
            if (widget.footer != null) ...[
              const SizedBox(height: 12),
              widget.footer!,
            ],
          ],
        ),
      ),
    ),
    );
  }
}
