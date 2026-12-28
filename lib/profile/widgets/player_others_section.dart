import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/dynamic_definition_service.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../features/screens/unified_leaderboard_screen.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../screens/personal_progress_screen.dart';

/// قسم «أخرى» الموحد (البنود 23–30):
/// ترتيب المملكة، الإحصائيات، السجل، الذهب، الطاقة، خبرة الأمير، نقاط القيادة،
/// VIP/SVIP، الماء السحري ودمعة البطل، النقل والمسيرة والمكافآت، المواد والأدوات،
/// والصناديق الاختيارية القابلة للتوسع، بالإضافة إلى فئات المالك الديناميكية.
class PlayerOthersSection extends StatefulWidget {
  final PlayerProfile profile;
  final Future<void> Function(PlayerProfile updated) onSaveProfile;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const PlayerOthersSection({
    super.key,
    required this.profile,
    required this.onSaveProfile,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<PlayerOthersSection> createState() => _PlayerOthersSectionState();
}

class _PlayerOthersSectionState extends State<PlayerOthersSection> {
  final Set<String> _hiddenIds = {};

  String get _visKey => StorageScopeResolver().buildKingdomKey(
    'others_visibility_v1',
    kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
  );

  @override
  void initState() {
    super.initState();
    _loadVis();
  }

  Future<void> _loadVis() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_visKey);
      if (raw != null && raw.isNotEmpty) {
        final list = List<String>.from(jsonDecode(raw) as List);
        if (mounted) {
          setState(() {
            _hiddenIds
              ..clear()
              ..addAll(list);
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _saveVis() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_visKey, jsonEncode(_hiddenIds.toList()));
    } catch (_) {}
  }

  Map<String, dynamic> get _cf => widget.profile.customFields;

  double _goldTotal() {
    final g = _cf['gold_detail'];
    if (g is Map) {
      final castle = (g['castle'] as num?)?.toDouble() ?? 0.0;
      final tiers = g['bag_tiers'] is Map ? g['bag_tiers'] as Map : const {};
      double bag = 0.0;
      for (final e in tiers.entries) {
        final denom = double.tryParse(e.key.toString()) ?? 0.0;
        final count = (e.value as num?)?.toDouble() ?? 0.0;
        bag += denom * count;
      }
      return castle + bag;
    }
    return (_cf['gold_total'] as num?)?.toDouble() ?? 0.0;
  }

  double _sumTierMap(String key) {
    final m = _cf[key];
    if (m is! Map) return 0.0;
    double sum = 0.0;
    for (final e in m.entries) {
      final denom = double.tryParse(e.key.toString()) ?? 0.0;
      final count = (e.value as num?)?.toDouble() ?? 0.0;
      sum += denom * count;
    }
    return sum;
  }

  String _fmt(num? v) {
    if (v == null || v == 0) return '—';
    return DecimalInputParser.formatWithSeparators(v);
  }

  Future<void> _updateCustomField(String key, dynamic value) async {
    final nextCf = Map<String, dynamic>.from(_cf);
    nextCf[key] = value;
    await widget.onSaveProfile(
      widget.profile.copyWith(
        customFields: nextCf,
        isInitialized: true,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _openSettings() async {
    const items = <String, String>{
      'leaderboard': 'ترتيب المملكة',
      'stats': 'الإحصائيات',
      'history': 'السجل',
      'gold': 'الذهب',
      'energy': 'الطاقة',
      'prince_xp': 'خبرة الأمير',
      'leadership': 'نقاط القيادة',
      'vip': 'نقاط VIP و SVIP',
      'magic_water': 'قطرات ممالك',
      'march_buffs': 'النقل والمسيرة والمكافآت',
      'materials': 'المواد والأدوات',
      'choice_chests': 'الصناديق الاختيارية',
    };
    final draft = Set<String>.from(_hiddenIds);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text(
            'إعدادات عرض قسم أخرى',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: items.entries.map((e) {
                final visible = !draft.contains(e.key);
                return SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.value, style: const TextStyle(fontSize: 13)),
                  value: visible,
                  onChanged: (v) => setDlg(() {
                    if (v) {
                      draft.remove(e.key);
                    } else {
                      draft.add(e.key);
                    }
                  }),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _hiddenIds
          ..clear()
          ..addAll(draft);
      });
      await _saveVis();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final gold = _goldTotal();
    final energy = _sumTierMap('energy_tiers');
    final princeXp = _sumTierMap('prince_xp_tiers');
    final leadership = _sumTierMap('leadership_tiers');

    final vipMap = _cf['vip_svip'] is Map ? _cf['vip_svip'] as Map : const {};
    final vipVal = (vipMap['vip'] as num?)?.toDouble() ?? 0.0;
    final svipVal = (vipMap['svip'] as num?)?.toDouble() ?? 0.0;
    final vipEq = vipVal + svipVal * 3.0;

    final mwMap = _cf['magic_water'] is Map ? _cf['magic_water'] as Map : const {};
    final mwCount = (mwMap['water'] as num?)?.toDouble() ?? 0.0;
    final tearsCount = (mwMap['tears'] as num?)?.toDouble() ?? 0.0;
    final mwEq = mwCount + tearsCount / 50.0;

    final rows = <({
      String id,
      String title,
      IconData icon,
      String totalText,
      VoidCallback onTap,
    })>[
      (
        id: 'leaderboard',
        title: 'ترتيب المملكة',
        icon: Icons.leaderboard_outlined,
        totalText: 'عرض الترتيب',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => UnifiedLeaderboardScreen(
              onToggleTheme: widget.onToggleTheme,
              isDarkMode: widget.isDarkMode,
            ),
          ),
        ),
      ),
      (
        id: 'stats',
        title: 'الإحصائيات',
        icon: Icons.analytics_outlined,
        totalText: 'عرض الإحصائيات',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PersonalProgressScreen(
              onToggleTheme: widget.onToggleTheme,
              isDarkMode: widget.isDarkMode,
            ),
          ),
        ),
      ),
      (
        id: 'history',
        title: 'السجل',
        icon: Icons.history,
        totalText: 'السجل العام',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PersonalProgressScreen(
              onToggleTheme: widget.onToggleTheme,
              isDarkMode: widget.isDarkMode,
            ),
          ),
        ),
      ),
      (
        id: 'gold',
        title: 'عدد الذهب',
        icon: Icons.monetization_on_outlined,
        totalText: _fmt(gold),
        onTap: () => _openGoldScreen(),
      ),
      (
        id: 'energy',
        title: 'الطاقة',
        icon: Icons.battery_charging_full_outlined,
        totalText: _fmt(energy),
        onTap: () => _openTiersScreen(
          title: 'الطاقة',
          storageKey: 'energy_tiers',
          denominations: const [10, 50, 100],
          allowCustomDenom: true,
        ),
      ),
      (
        id: 'prince_xp',
        title: 'خبرة الأمير',
        icon: Icons.star_outline,
        totalText: _fmt(princeXp),
        onTap: () => _openTiersScreen(
          title: 'خبرة الأمير',
          storageKey: 'prince_xp_tiers',
          denominations: const [500, 1000, 5000, 10000, 20000, 100000],
          allowCustomDenom: true,
        ),
      ),
      (
        id: 'leadership',
        title: 'نقاط القيادة',
        icon: Icons.military_tech_outlined,
        totalText: _fmt(leadership),
        onTap: () => _openTiersScreen(
          title: 'نقاط القيادة',
          storageKey: 'leadership_tiers',
          denominations: const [500, 1000],
          allowCustomDenom: true,
        ),
      ),
      (
        id: 'vip',
        title: 'نقاط VIP و SVIP',
        icon: Icons.workspace_premium_outlined,
        totalText: vipEq > 0 ? '${_fmt(vipEq)} VIP' : '—',
        onTap: () => _openVipScreen(),
      ),
      (
        id: 'magic_water',
        title: 'قطرات ممالك',
        icon: Icons.water_drop_outlined,
        totalText: mwEq > 0 ? _fmt(mwEq) : '—',
        onTap: () => _openMagicWaterScreen(),
      ),
      (
        id: 'march_buffs',
        title: 'النقل والمسيرة والمكافآت',
        icon: Icons.directions_run_outlined,
        totalText: 'فتح',
        onTap: () => _openMarchAndBuffsScreen(),
      ),
      (
        id: 'materials',
        title: 'المواد والأدوات',
        icon: Icons.handyman_outlined,
        totalText: 'فتح',
        onTap: () => _openMaterialsScreen(),
      ),
      (
        id: 'choice_chests',
        title: 'الصناديق الاختيارية',
        icon: Icons.card_giftcard_outlined,
        totalText: 'فتح',
        onTap: () => _openChoiceChestsScreen(),
      ),
    ];

    final visibleRows = rows.where((r) => !_hiddenIds.contains(r.id)).toList();

    return SingleChildScrollView(
      key: const Key('player_category_directory_view'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'أخرى',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('others_settings_btn'),
                onPressed: _openSettings,
                icon: const Icon(Icons.settings_outlined, size: 16),
                label: const Text('إعدادات', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < visibleRows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: border),
                  ListTile(
                    key: Key('others_item_${visibleRows[i].id}'),
                    dense: true,
                    leading: Icon(
                      visibleRows[i].icon,
                      size: 18,
                      color: AppColors.lightPrimary,
                    ),
                    title: Text(
                      visibleRows[i].title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            visibleRows[i].totalText,
                            style: AppTheme.numericStyle(context, fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_left, size: 18),
                      ],
                    ),
                    onTap: visibleRows[i].onTap,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<void>(
            future: DynamicDefinitionService.instance.ensureLoaded(),
            builder: (context, snap) {
              final cats = DynamicDefinitionService.instance.categories
                  .where((c) => c.isEnabled)
                  .toList();
              if (cats.isEmpty) return const SizedBox.shrink();
              return Card(
                key: const Key('player_dynamic_categories_card'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 10, 12, 4),
                      child: Text(
                        'فئات إضافية',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final c in cats)
                      ListTile(
                        dense: true,
                        title: Text(c.name),
                        trailing: const Icon(Icons.chevron_left, size: 18),
                        onTap: () => _openDynamicCategory(c),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openDynamicCategory(DynamicCategoryDef c) async {
    final svc = DynamicDefinitionService.instance;
    final fields = svc.fieldsForCategory(c.id);
    final vals = await svc.getPlayerValues(
      userId: SupabaseAuthService.instance.currentSession.userId,
      kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber ?? 0,
    );
    if (!mounted) return;
    final draft = Map<String, dynamic>.from(vals);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(c.name),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: fields.map((f) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: UnifiedQuantityField(
                    label: f.name,
                    value: (draft[f.fieldKey] as num?)?.toDouble(),
                    onChanged: (v) => setDlg(() => draft[f.fieldKey] = v),
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                await svc.savePlayerValues(
                  userId: SupabaseAuthService.instance.currentSession.userId,
                  userName: widget.profile.castleName.isNotEmpty
                      ? widget.profile.castleName
                      : 'اللاعب',
                  kingdomNumber:
                      ActiveKingdomService.instance.activeKingdomNumber ?? 0,
                  values: draft,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGoldScreen() async {
    final raw = _cf['gold_detail'] is Map
        ? Map<String, dynamic>.from(_cf['gold_detail'] as Map)
        : <String, dynamic>{};
    double? castleGold = (raw['castle'] as num?)?.toDouble();
    final bagRaw = raw['bag_tiers'] is Map
        ? Map<String, dynamic>.from(raw['bag_tiers'] as Map)
        : <String, dynamic>{};
    final denoms = <int>{10, 100, 500, 1000, 5000, 10000};
    for (final k in bagRaw.keys) {
      final p = int.tryParse(k);
      if (p != null && p > 0) denoms.add(p);
    }
    final sortedDenoms = denoms.toList()..sort();
    final counts = <int, double?>{
      for (final d in sortedDenoms)
        d: (bagRaw['$d'] as num?)?.toDouble(),
    };

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) {
            double bagTotal = 0.0;
            for (final e in counts.entries) {
              bagTotal += e.key * (e.value ?? 0.0);
            }
            final grand = (castleGold ?? 0.0) + bagTotal;
            return Scaffold(
              appBar: AppBar(title: const Text('الذهب')),
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'إجمالي الذهب: ${_fmt(grand)}',
                            style: AppTheme.numericStyle(ctx, fontSize: 16),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ذهب القلعة: ${_fmt(castleGold ?? 0)} | ذهب الحقيبة: ${_fmt(bagTotal)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  UnifiedQuantityField(
                    label: 'ذهب القلعة (مباشر)',
                    value: castleGold,
                    allowDecimal: false,
                    onChanged: (v) => setPage(() => castleGold = v),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'ذهب الحقيبة (الفئات × عدد القطع)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final dCtrl = TextEditingController();
                          final val = await showDialog<int>(
                            context: ctx,
                            builder: (dCtx) => AlertDialog(
                              title: const Text('إضافة فئة ذهب'),
                              content: TextField(
                                controller: dCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'قيمة الفئة',
                                  isDense: true,
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx),
                                  child: const Text('إلغاء'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(
                                    dCtx,
                                    int.tryParse(dCtrl.text.trim()),
                                  ),
                                  child: const Text('إضافة'),
                                ),
                              ],
                            ),
                          );
                          if (val != null && val > 0) {
                            setPage(() {
                              counts.putIfAbsent(val, () => null);
                            });
                          }
                        },
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('إضافة فئة', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final d in counts.keys.toList()..sort())
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: UnifiedQuantityField(
                              label: 'فئة ${DecimalInputParser.formatWithSeparators(d)}',
                              value: counts[d],
                              allowDecimal: false,
                              onChanged: (v) => setPage(() => counts[d] = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 84,
                            child: Text(
                              _fmt(d * (counts[d] ?? 0.0)),
                              textAlign: TextAlign.end,
                              textDirection: TextDirection.ltr,
                              style: AppTheme.numericStyle(ctx, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('save_gold_detail_btn'),
                    onPressed: () async {
                      await _updateCustomField('gold_detail', {
                        'castle': castleGold ?? 0,
                        'bag_tiers': {
                          for (final e in counts.entries)
                            if (e.value != null) '${e.key}': e.value,
                        },
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openTiersScreen({
    required String title,
    required String storageKey,
    required List<int> denominations,
    required bool allowCustomDenom,
  }) async {
    final raw = _cf[storageKey] is Map
        ? Map<String, dynamic>.from(_cf[storageKey] as Map)
        : <String, dynamic>{};
    final denoms = <int>{...denominations};
    for (final k in raw.keys) {
      final p = int.tryParse(k);
      if (p != null && p > 0) denoms.add(p);
    }
    final sorted = denoms.toList()..sort();
    final counts = <int, double?>{
      for (final d in sorted) d: (raw['$d'] as num?)?.toDouble(),
    };

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) {
            double total = 0.0;
            for (final e in counts.entries) {
              total += e.key * (e.value ?? 0.0);
            }
            return Scaffold(
              appBar: AppBar(title: Text(title)),
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'الإجمالي: ${_fmt(total)}',
                        style: AppTheme.numericStyle(ctx, fontSize: 16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (allowCustomDenom)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        onPressed: () async {
                          final dCtrl = TextEditingController();
                          final val = await showDialog<int>(
                            context: ctx,
                            builder: (dCtx) => AlertDialog(
                              title: Text('إضافة فئة $title'),
                              content: TextField(
                                controller: dCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'قيمة الفئة',
                                  isDense: true,
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx),
                                  child: const Text('إلغاء'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(
                                    dCtx,
                                    int.tryParse(dCtrl.text.trim()),
                                  ),
                                  child: const Text('إضافة'),
                                ),
                              ],
                            ),
                          );
                          if (val != null && val > 0) {
                            setPage(() => counts.putIfAbsent(val, () => null));
                          }
                        },
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('إضافة فئة', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  for (final d in counts.keys.toList()..sort())
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: UnifiedQuantityField(
                              label: 'فئة ${DecimalInputParser.formatWithSeparators(d)}',
                              value: counts[d],
                              allowDecimal: false,
                              onChanged: (v) => setPage(() => counts[d] = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 84,
                            child: Text(
                              _fmt(d * (counts[d] ?? 0.0)),
                              textAlign: TextAlign.end,
                              textDirection: TextDirection.ltr,
                              style: AppTheme.numericStyle(ctx, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      await _updateCustomField(storageKey, {
                        for (final e in counts.entries)
                          if (e.value != null) '${e.key}': e.value,
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openVipScreen() async {
    final raw = _cf['vip_svip'] is Map
        ? Map<String, dynamic>.from(_cf['vip_svip'] as Map)
        : <String, dynamic>{};
    double? vipDirect = (raw['vip'] as num?)?.toDouble();
    double? svipDirect = (raw['svip'] as num?)?.toDouble();
    double ratio = (raw['ratio'] as num?)?.toDouble() ?? 3.0;
    if (ratio <= 0) ratio = 3.0;

    final vipTiersRaw = raw['vip_tiers'] is Map
        ? Map<String, dynamic>.from(raw['vip_tiers'] as Map)
        : <String, dynamic>{};
    final svipTiersRaw = raw['svip_tiers'] is Map
        ? Map<String, dynamic>.from(raw['svip_tiers'] as Map)
        : <String, dynamic>{};

    const vipDenoms = [100, 300, 1000, 5000];
    const svipDenoms = [100, 300, 1000];
    final vipCounts = <int, double?>{
      for (final d in vipDenoms) d: (vipTiersRaw['$d'] as num?)?.toDouble(),
    };
    final svipCounts = <int, double?>{
      for (final d in svipDenoms) d: (svipTiersRaw['$d'] as num?)?.toDouble(),
    };

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) {
            double vipTiersSum = 0.0;
            for (final e in vipCounts.entries) {
              vipTiersSum += e.key * (e.value ?? 0.0);
            }
            double svipTiersSum = 0.0;
            for (final e in svipCounts.entries) {
              svipTiersSum += e.key * (e.value ?? 0.0);
            }
            final v = (vipDirect ?? 0.0) + vipTiersSum;
            final s = (svipDirect ?? 0.0) + svipTiersSum;
            final eqVip = v + s * ratio;
            final eqSvip = s + v / ratio;

            return Scaffold(
              appBar: AppBar(title: const Text('نقاط VIP و SVIP')),
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'إجمالي VIP و SVIP بمكافئ VIP: ${DecimalInputParser.formatWithSeparators(eqVip)}',
                            style: AppTheme.numericStyle(ctx, fontSize: 14),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'إجمالي VIP و SVIP بمكافئ SVIP: ${DecimalInputParser.formatWithSeparators(eqSvip)}',
                            style: AppTheme.numericStyle(ctx, fontSize: 14),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'نسبة التحويل المعتمدة: 1 SVIP = ${_fmt(ratio)} VIP',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'قسم VIP',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                _fmt(v),
                                style: AppTheme.numericStyle(ctx, fontSize: 14),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          UnifiedQuantityField(
                            label: 'نقاط VIP المباشرة',
                            value: vipDirect,
                            allowDecimal: false,
                            onChanged: (val) => setPage(() => vipDirect = val),
                          ),
                          const SizedBox(height: 8),
                          for (final d in vipDenoms)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: UnifiedQuantityField(
                                label: 'بطاقة VIP فئة $d',
                                value: vipCounts[d],
                                allowDecimal: false,
                                onChanged: (val) =>
                                    setPage(() => vipCounts[d] = val),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'قسم SVIP',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                _fmt(s),
                                style: AppTheme.numericStyle(ctx, fontSize: 14),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          UnifiedQuantityField(
                            label: 'نقاط SVIP المباشرة',
                            value: svipDirect,
                            allowDecimal: false,
                            onChanged: (val) => setPage(() => svipDirect = val),
                          ),
                          const SizedBox(height: 8),
                          for (final d in svipDenoms)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: UnifiedQuantityField(
                                label: 'بطاقة SVIP فئة $d',
                                value: svipCounts[d],
                                allowDecimal: false,
                                onChanged: (val) =>
                                    setPage(() => svipCounts[d] = val),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      await _updateCustomField('vip_svip', {
                        'vip': v,
                        'svip': s,
                        'vip_direct': vipDirect ?? 0,
                        'svip_direct': svipDirect ?? 0,
                        'vip_tiers': {
                          for (final e in vipCounts.entries)
                            if (e.value != null) '${e.key}': e.value,
                        },
                        'svip_tiers': {
                          for (final e in svipCounts.entries)
                            if (e.value != null) '${e.key}': e.value,
                        },
                        'ratio': ratio,
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openMagicWaterScreen() async {
    final raw = _cf['magic_water'] is Map
        ? Map<String, dynamic>.from(_cf['magic_water'] as Map)
        : <String, dynamic>{};
    double? water = (raw['water'] as num?)?.toDouble();
    double? tears = (raw['tears'] as num?)?.toDouble();
    double? lifeWater = (raw['life_water'] as num?)?.toDouble();

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) {
            final totalDrops =
                (water ?? 0).toInt() + ((tears ?? 0) / 500.0).floor();
            final hasDrops = water != null || tears != null;
            return Scaffold(
              appBar: AppBar(title: const Text('قطرات ممالك')),
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: UnifiedQuantityField(
                          key: const Key('magic_water_input'),
                          label: 'الماء السحري',
                          value: water,
                          allowDecimal: false,
                          onChanged: (v) => setPage(() => water = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: UnifiedQuantityField(
                          key: const Key('hero_tears_input'),
                          label: 'دمعة البطل',
                          value: tears,
                          allowDecimal: false,
                          onChanged: (v) => setPage(() => tears = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Text(
                            'المجموع',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              hasDrops
                                  ? DecimalInputParser.formatWithSeparators(
                                      totalDrops.toDouble(),
                                    )
                                  : '—',
                              key: const Key('kingdom_drops_total'),
                              style: AppTheme.numericStyle(
                                ctx,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  UnifiedQuantityField(
                    key: const Key('life_water_input'),
                    label: 'ماء الحياة',
                    value: lifeWater,
                    allowDecimal: false,
                    onChanged: (v) => setPage(() => lifeWater = v),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      await _updateCustomField('magic_water', {
                        'water': water ?? 0,
                        'tears': tears ?? 0,
                        'life_water': lifeWater ?? 0,
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openMarchAndBuffsScreen() async {
    const keys = <String, String>{
      'random_tp': 'النقل العشوائي',
      'advanced_tp': 'النقل المتقدم',
      'scrolls': 'لفافات التعزيز',
      'orange_gear_scrolls': 'مخطوطات العتاد البرتقالي',
      'march_boost_25': 'زيادة المسيرة 25%',
      'march_boost_35': 'زيادة المسيرة 35%',
      'march_boost_50': 'زيادة المسيرة 50%',
      'atk_12h_20': 'مكافأة هجوم 12 ساعة (20%)',
      'atk_12h_35': 'مكافأة هجوم 12 ساعة (35%)',
      'atk_24h_20': 'مكافأة هجوم 24 ساعة (20%)',
      'atk_24h_35': 'مكافأة هجوم 24 ساعة (35%)',
      'atk_4h_35': 'مكافأة هجوم 4 ساعات (35%)',
      'atk_2h': 'مكافأة هجوم ساعتين',
      'def_12h_20': 'مكافأة دفاع 12 ساعة (20%)',
      'def_24h_20': 'مكافأة دفاع 24 ساعة (20%)',
      'hp_12h_20': 'مكافأة صحة 12 ساعة (20%)',
      'hp_24h_20': 'مكافأة صحة 24 ساعة (20%)',
    };
    final raw = _cf['march_buffs'] is Map
        ? Map<String, dynamic>.from(_cf['march_buffs'] as Map)
        : <String, dynamic>{};
    final vals = <String, double?>{
      for (final k in keys.keys) k: (raw[k] as num?)?.toDouble(),
    };

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) => Scaffold(
            appBar: AppBar(title: const Text('النقل والمسيرة والمكافآت')),
            body: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final e in keys.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: UnifiedQuantityField(
                      label: e.value,
                      value: vals[e.key],
                      allowDecimal: false,
                      onChanged: (v) => setPage(() => vals[e.key] = v),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    await _updateCustomField('march_buffs', {
                      for (final e in vals.entries)
                        if (e.value != null) e.key: e.value,
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openMaterialsScreen() async {
    const allKeys = <String>[
      'life_fruit',
      'star',
      'amber',
      'enhancement_essence_10',
      'enhancement_essence_100',
      'boost_scroll_choice_box',
      'adv_build_support_box',
      'castle_build_box',
      'flame_ember',
      'blue_ash',
      'cloud_healing_speedup',
      'bark_eagle',
      'bark_essence',
      'ss_shards',
      'ss_training_shards',
      'battle_decree',
    ];
    final raw = _cf['other_materials'] is Map
        ? Map<String, dynamic>.from(_cf['other_materials'] as Map)
        : <String, dynamic>{};
    final vals = <String, double?>{
      for (final k in allKeys) k: (raw[k] as num?)?.toDouble(),
    };

    Widget pairRow(
      StateSetter setPage,
      String k1,
      String l1,
      String k2,
      String l2,
    ) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: UnifiedQuantityField(
                label: l1,
                value: vals[k1],
                allowDecimal: false,
                onChanged: (v) => setPage(() => vals[k1] = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: UnifiedQuantityField(
                label: l2,
                value: vals[k2],
                allowDecimal: false,
                onChanged: (v) => setPage(() => vals[k2] = v),
              ),
            ),
          ],
        ),
      );
    }

    Widget singleRow(StateSetter setPage, String k, String l) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: UnifiedQuantityField(
          label: l,
          value: vals[k],
          allowDecimal: false,
          onChanged: (v) => setPage(() => vals[k] = v),
        ),
      );
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) {
            final essenceTotal =
                (vals['enhancement_essence_10'] ?? 0) * 10 +
                (vals['enhancement_essence_100'] ?? 0) * 100;
            return Scaffold(
              appBar: AppBar(title: const Text('المواد والأدوات')),
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'إجمالي جوهر التقوية: ${_fmt(essenceTotal)}',
                        style: AppTheme.numericStyle(ctx, fontSize: 14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  singleRow(setPage, 'amber', 'الكهرمان'),
                  singleRow(setPage, 'life_fruit', 'فاكهة الحياة'),
                  pairRow(
                    setPage,
                    'enhancement_essence_10',
                    'جوهر التقوية (10)',
                    'enhancement_essence_100',
                    'جوهر التقوية (100)',
                  ),
                  pairRow(
                    setPage,
                    'flame_ember',
                    'جمر اللهب',
                    'blue_ash',
                    'الرماد الأزرق',
                  ),
                  pairRow(
                    setPage,
                    'bark_eagle',
                    'نسر البارق',
                    'bark_essence',
                    'جوهر البارق',
                  ),
                  pairRow(
                    setPage,
                    'ss_shards',
                    'قطع SS',
                    'ss_training_shards',
                    'قطع تطوير SS',
                  ),
                  singleRow(setPage, 'battle_decree', 'موسم المعركة'),
                  singleRow(setPage, 'star', 'النجم'),
                  singleRow(
                    setPage,
                    'boost_scroll_choice_box',
                    'صندوق لفافة التعزيز الاختياري',
                  ),
                  singleRow(
                    setPage,
                    'adv_build_support_box',
                    'صناديق دعم البناء المتقدم',
                  ),
                  singleRow(setPage, 'castle_build_box', 'صندوق بناء القلعة'),
                  singleRow(
                    setPage,
                    'cloud_healing_speedup',
                    'تسريعات العلاج السحابي',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      await _updateCustomField('other_materials', {
                        for (final e in vals.entries)
                          if (e.value != null) e.key: e.value,
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openChoiceChestsScreen() async {
    final chests = <({
      String id,
      String name,
      List<({String key, String label, int perBox})> options,
    })>[
      (
        id: 'lamp_dev_box',
        name: 'صندوق تطوير المصباح',
        options: const [
          (key: 'flame_ember', label: 'جمرة لهب', perBox: 1),
          (key: 'star_stones', label: 'أحجار نجم', perBox: 10),
        ],
      ),
      (
        id: 'ember_crescent_box',
        name: 'صندوق جمرة اللهب والهلال الاختياري',
        options: const [
          (key: 'flame_ember', label: 'جمرة لهب', perBox: 1),
          (key: 'crescent_stones', label: 'أحجار هلال', perBox: 10),
        ],
      ),
      (
        id: 'building_choice_box',
        name: 'صناديق البناء (قابل للاستكمال المرجعي)',
        options: const [
          (key: 'normal_war_medals', label: 'أوسمة حرب عادية', perBox: 6),
          (key: 'adv_war_medals', label: 'أوسمة حرب متقدمة', perBox: 4),
          (key: 'amber', label: 'كهرمان', perBox: 8),
          (key: 'star', label: 'نجم', perBox: 1),
        ],
      ),
      (
        id: 'summer_beast_box',
        name: 'صندوق الوحش الصيف (قابل للاستكمال المرجعي)',
        options: const [],
      ),
    ];

    final raw = _cf['choice_chests'] is Map
        ? Map<String, dynamic>.from(_cf['choice_chests'] as Map)
        : <String, dynamic>{};

    final counts = <String, int>{};
    final allocations = <String, Map<String, int>>{};
    for (final c in chests) {
      final entry = raw[c.id] is Map ? raw[c.id] as Map : const {};
      counts[c.id] = (entry['count'] as num?)?.toInt() ?? 0;
      final alloc = entry['alloc'] is Map ? entry['alloc'] as Map : const {};
      allocations[c.id] = {
        for (final o in c.options) o.key: (alloc[o.key] as num?)?.toInt() ?? 0,
      };
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setPage) => Scaffold(
            appBar: AppBar(title: const Text('الصناديق الاختيارية')),
            body: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final c in chests) ...[
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            c.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            initialValue: (counts[c.id] ?? 0) > 0
                                ? '${counts[c.id]}'
                                : '',
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'عدد الصناديق',
                              isDense: true,
                            ),
                            onChanged: (v) => setPage(() {
                              counts[c.id] = int.tryParse(v.trim()) ?? 0;
                            }),
                          ),
                          if (c.options.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                'التعريف المرجعي للخيارات بانتظار استكمال بيانات اللعبة.',
                                style: TextStyle(fontSize: 12),
                              ),
                            )
                          else ...[
                            const SizedBox(height: 8),
                            Builder(
                              builder: (_) {
                                final totalBoxes = counts[c.id] ?? 0;
                                final usedBoxes = allocations[c.id]!.values
                                    .fold<int>(0, (a, b) => a + b)
                                    .clamp(0, totalBoxes);
                                final remBoxes = totalBoxes - usedBoxes;
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Text(
                                      'محتوى الصندوق الواحد (بدائل اختيارية — لا تُجمع معاً):',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    for (final opt in c.options)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '• ${opt.label}: ${opt.perBox} / صندوق',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              'المكافئ المحتمل: ${DecimalInputParser.formatWithSeparators(totalBoxes * opt.perBox)}',
                                              style: AppTheme.numericStyle(
                                                ctx,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const Divider(height: 12),
                                    Text(
                                      'المستخدم (مشتق): $usedBoxes | المتبقي: $remBoxes',
                                      style: AppTheme.numericStyle(
                                        ctx,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                FilledButton(
                  onPressed: () async {
                    for (final c in chests) {
                      final totalBoxes = counts[c.id] ?? 0;
                      final usedBoxes =
                          allocations[c.id]?.values.fold<int>(
                            0,
                            (a, b) => a + b,
                          ) ??
                          0;
                      if (usedBoxes > totalBoxes) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              'تجاوز التخصيص عدد الصناديق في (${c.name})',
                            ),
                            backgroundColor: AppColors.statusDanger,
                          ),
                        );
                        return;
                      }
                    }
                    await _updateCustomField('choice_chests', {
                      for (final c in chests)
                        c.id: {
                          'count': counts[c.id] ?? 0,
                          'alloc': allocations[c.id],
                        },
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('حفظ الصناديق الاختيارية'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
