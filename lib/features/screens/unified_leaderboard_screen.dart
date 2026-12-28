import 'package:flutter/material.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_data_table.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';
import '../services/unified_leaderboard_service.dart';

/// شاشة نظام الترتيب الموحد بمستويات المشاركة الثلاثة وحماية القيم المخفية
class UnifiedLeaderboardScreen extends StatefulWidget {
  final String? initialFeatureKey;
  final List<LeaderboardCandidateInput>? overrideCandidates;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const UnifiedLeaderboardScreen({
    super.key,
    this.initialFeatureKey,
    this.overrideCandidates,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<UnifiedLeaderboardScreen> createState() =>
      _UnifiedLeaderboardScreenState();
}

class _UnifiedLeaderboardScreenState extends State<UnifiedLeaderboardScreen> {
  RankableFeatureSpec _selectedFeature =
      UnifiedLeaderboardService.rankableFeatures.first;
  String? _selectedSubcategory;
  Map<String, LeaderboardParticipationLevel> _myPrefs = {};
  List<LeaderboardCandidateInput> _candidates = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final features = UnifiedLeaderboardService.availableRankableFeatures();
    if (widget.initialFeatureKey != null) {
      final matched = features.where(
        (f) => f.featureKey == widget.initialFeatureKey,
      );
      if (matched.isNotEmpty) {
        _selectedFeature = matched.first;
      }
    }
    _selectedSubcategory = _selectedFeature.subcategories.isNotEmpty
        ? _selectedFeature.subcategories.first
        : null;
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final session = SupabaseAuthService.instance.currentSession;
    final kd = ActiveKingdomService.instance.activeKingdomNumber;
    final prefs = await UnifiedLeaderboardService.instance.loadMyPreferences(
      kingdomNumber: kd,
    );

    List<LeaderboardCandidateInput> cands;
    if (widget.overrideCandidates != null) {
      cands = widget.overrideCandidates!;
    } else if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        ActiveKingdomService.instance.activeKingdomId != null) {
      try {
        final rows = await SupabaseService.client!.rpc(
          'get_unified_leaderboard_scoped',
          params: {
            'p_kingdom_id': ActiveKingdomService.instance.activeKingdomId,
            'p_feature_key': _selectedFeature.featureKey,
          },
        );
        if (rows is List) {
          cands = rows.map((raw) {
            final m = Map<String, dynamic>.from(raw as Map);
            final levelStr = m['participation_level']?.toString() ?? 'none';
            final level = switch (levelStr) {
              'rank_only' => LeaderboardParticipationLevel.rankOnly,
              'rank_and_value' => LeaderboardParticipationLevel.rankAndValue,
              _ => LeaderboardParticipationLevel.none,
            };
            return LeaderboardCandidateInput(
              playerId: m['player_id']?.toString() ?? '',
              playerName: m['player_name']?.toString() ?? 'لاعب',
              subcategory: m['subcategory']?.toString(),
              value: (m['value'] as num?)?.toDouble(),
              participationLevel: level,
            );
          }).toList();
        } else {
          cands = const [];
        }
      } catch (_) {
        cands = const [];
      }
    } else {
      final profile = await LocalPlayerProfileRepository().getProfile(
        kingdomNumber: kd,
      );
      final cf = profile.customFields;
      double sumMap(String k) {
        final m = cf[k];
        if (m is! Map) return 0.0;
        var s = 0.0;
        for (final e in m.entries) {
          s += (double.tryParse(e.key.toString()) ?? 0.0) * ((e.value as num?)?.toDouble() ?? 0.0);
        }
        return s;
      }
      double? resourceVal(dynamic bal) {
        if (_selectedSubcategory == 'المباشر (القلعة)') {
          return bal.directSet == true ? (bal.direct as num).toDouble() : null;
        }
        if (_selectedSubcategory == 'الحقيبة') {
          return bal.bagSet == true ? (bal.bag as num).toDouble() : null;
        }
        return (bal.directSet == true || bal.bagSet == true)
            ? (bal.availableTotal as num).toDouble()
            : null;
      }
      final myVal = switch (_selectedFeature.featureKey) {
        'combat_power' => profile.isInitialized ? profile.combatPower : null,
        'total_troops' =>
          profile.isInitialized ? profile.troops.totalTroops.toDouble() : null,
        'wheat' => resourceVal(profile.resources.wheat),
        'wheat_direct' =>
          profile.resources.wheat.directSet ? profile.resources.wheat.direct : null,
        'wheat_bag' =>
          profile.resources.wheat.bagSet ? profile.resources.wheat.bag : null,
        'wood' => resourceVal(profile.resources.wood),
        'iron' => resourceVal(profile.resources.iron),
        'silver' => resourceVal(profile.resources.silver),
        'universal_speedup_hours' =>
          profile.isInitialized ? profile.speedups.totalHours : null,
        'old_titan_level' =>
          profile.oldTitanLevel > 0 ? profile.oldTitanLevel.toDouble() : null,
        'new_titan_level' =>
          profile.newTitanLevel > 0 ? profile.newTitanLevel.toDouble() : null,
        'glory_level' =>
          profile.gloryLevel > 0 ? profile.gloryLevel.toDouble() : null,
        'prince_level' =>
          profile.princeLevel > 0 ? profile.princeLevel.toDouble() : null,
        'traits_total' => cf['traits_entered'] == true
            ? (profile.infantryAttributeAttack +
                profile.archersAttributeAttack +
                profile.cavalryAttributeAttack)
            : null,
        'gold_total' => () {
          final g = cf['gold_detail'];
          if (g is Map) {
            final c = (g['castle'] as num?)?.toDouble() ?? 0.0;
            final tiers = g['bag_tiers'] is Map ? g['bag_tiers'] as Map : const {};
            var bag = 0.0;
            for (final e in tiers.entries) {
              bag += (double.tryParse(e.key.toString()) ?? 0.0) * ((e.value as num?)?.toDouble() ?? 0.0);
            }
            return c + bag;
          }
          return null;
        }(),
        'energy_total' => cf['energy_tiers'] is Map ? sumMap('energy_tiers') : null,
        'prince_xp_total' =>
          cf['prince_xp_tiers'] is Map ? sumMap('prince_xp_tiers') : null,
        _ => null,
      };
      final prefKey = _selectedSubcategory != null
          ? '${_selectedFeature.featureKey}::$_selectedSubcategory'
          : _selectedFeature.featureKey;
      final myLevel =
          prefs[prefKey] ??
          prefs[_selectedFeature.featureKey] ??
          LeaderboardParticipationLevel.none;
      final myId = session.userId.isNotEmpty ? session.userId : 'current_player';
      final myName = profile.playerName.trim().isNotEmpty
          ? profile.playerName.trim()
          : 'اللاعب الحالي';
      cands = [
        LeaderboardCandidateInput(
          playerId: myId,
          playerName: myName,
          subcategory: _selectedSubcategory,
          value: myVal,
          participationLevel: myLevel,
          lastUpdatedAtUtc: profile.updatedAt,
        ),
      ];
    }

    if (mounted) {
      setState(() {
        _myPrefs = prefs;
        _candidates = cands;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SupabaseAuthService.instance.currentSession;
    final myId = session.userId.isNotEmpty ? session.userId : 'current_player';
    final kd = ActiveKingdomService.instance.activeKingdomNumber;
    final prefKey = _selectedSubcategory != null
        ? '${_selectedFeature.featureKey}::$_selectedSubcategory'
        : _selectedFeature.featureKey;
    final myLevel =
        _myPrefs[prefKey] ??
        _myPrefs[_selectedFeature.featureKey] ??
        LeaderboardParticipationLevel.none;

    final result = UnifiedLeaderboardService.instance.computeScopedLeaderboard(
      feature: _selectedFeature,
      candidates: _candidates,
      currentUserId: myId,
      subcategory: _selectedSubcategory,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('الترتيب الموحد')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: ListView(
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<RankableFeatureSpec>(
                      key: const Key('leaderboard_feature_dd'),
                      initialValue: _selectedFeature,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الميزة',
                        isDense: true,
                      ),
                      items: UnifiedLeaderboardService.availableRankableFeatures()
                          .map(
                            (f) => DropdownMenuItem(
                              value: f,
                              child: Text(
                                f.labelArabic,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _selectedFeature = v;
                          _selectedSubcategory = v.subcategories.isNotEmpty
                              ? v.subcategories.first
                              : null;
                        });
                        _loadData();
                      },
                    ),
                  ),
                  if (_selectedFeature.subcategories.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: const Key('leaderboard_subcat_dd'),
                        initialValue: _selectedSubcategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'الفئة الفرعية',
                          isDense: true,
                        ),
                        items: _selectedFeature.subcategories
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text(
                                  s,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          setState(() => _selectedSubcategory = v);
                          _loadData();
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<LeaderboardParticipationLevel>(
                        key: const Key('leaderboard_participation_dd'),
                        initialValue: myLevel,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'إعداد مشاركتي في هذه الميزة',
                          isDense: true,
                        ),
                        items: LeaderboardParticipationLevel.values
                            .map(
                              (lvl) => DropdownMenuItem(
                                value: lvl,
                                child: Text(
                                  lvl.labelArabic,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) async {
                          if (v == null) return;
                          final pKey = _selectedSubcategory != null
                              ? '${_selectedFeature.featureKey}::$_selectedSubcategory'
                              : _selectedFeature.featureKey;
                          await UnifiedLeaderboardService.instance
                              .saveMyPreference(
                                featureKey: pKey,
                                level: v,
                                kingdomNumber: kd,
                              );
                          _loadData();
                        },
                      ),
                      if (myLevel == LeaderboardParticipationLevel.rankOnly) ...[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('leaderboard_rank_only_warning'),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.lightPrimarySoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'تنبيه: ظهور مركزك بين قيم ظاهرة قد يسمح باستنتاج نطاق تقريبي لقيمتك.',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'عدد المشاركين الفعليين: ${result.participantCount}',
                      key: const Key('leaderboard_participants_count'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _selectedFeature.higherIsBetter ? 'الأعلى أفضل' : 'الأقل زمناً أفضل',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else
                UnifiedDataTable<LeaderboardDisplayRow>(
                  key: const Key('leaderboard_table'),
                  items: result.rows,
                  pinFirstColumn: true,
                  emptyMessage: 'لا يوجد مشاركون في هذه الميزة حالياً.',
                  columns: [
                    UnifiedTableColumn(
                      id: 'player',
                      label: 'اللاعب',
                      width: 140,
                      cellBuilder: (_, r) => Text(
                        r.isCurrentPlayer ? '${r.playerName} (أنت)' : r.playerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: r.isCurrentPlayer
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    UnifiedTableColumn(
                      id: 'rank',
                      label: 'المركز',
                      width: 75,
                      isNumeric: true,
                      cellBuilder: (_, r) => Text(
                        '${r.authorizedRank ?? r.rank}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    UnifiedTableColumn(
                      id: 'value',
                      label: 'القيمة',
                      width: 115,
                      isNumeric: true,
                      cellBuilder: (_, r) => r.isValueHidden
                          ? const Text('محجوب', style: TextStyle(fontSize: 12))
                          : UnifiedQuantityDisplay(
                              value: r.authorizedValue,
                              numberFontSize: 13,
                            ),
                    ),
                    UnifiedTableColumn(
                      id: 'updated_date',
                      label: 'آخر تحديث',
                      width: 100,
                      cellBuilder: (_, r) {
                        final dt = r.lastUpdatedAtUtc?.toLocal();
                        final dateOnly = dt == null
                            ? '—'
                            : '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
                        return Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            dateOnly,
                            style: AppTheme.numericStyle(context, fontSize: 11.5),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              if (result.excludedPlayers.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  key: const Key('leaderboard_excluded_section'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'المستبعدون من المشاركة (${result.excludedPlayers.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: result.excludedPlayers
                              .map(
                                (p) => Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    p.playerName,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
