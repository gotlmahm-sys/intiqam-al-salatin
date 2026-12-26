import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_data_table.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';
import '../services/unified_leaderboard_service.dart';

/// شاشة نظام الترتيب الموحد بمستويات المشاركة الثلاثة وحماية القيم المخفية
class UnifiedLeaderboardScreen extends StatefulWidget {
  final List<LeaderboardCandidateInput>? overrideCandidates;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const UnifiedLeaderboardScreen({
    super.key,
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
    } else {
      final profile = await LocalPlayerProfileRepository().getProfile(
        kingdomNumber: kd,
      );
      final myVal = switch (_selectedFeature.featureKey) {
        'combat_power' => profile.combatPower > 0 ? profile.combatPower : null,
        'total_troops' =>
          profile.troops.totalTroops > 0
              ? profile.troops.totalTroops.toDouble()
              : null,
        'wheat' => profile.resources.wheat.total,
        'wood' => profile.resources.wood.total,
        'iron' => profile.resources.iron.total,
        'silver' => profile.resources.silver.total,
        'universal_speedup_hours' => profile.speedups.totalHours,
        _ => null,
      };
      final myLevel =
          prefs[_selectedFeature.featureKey] ?? LeaderboardParticipationLevel.none;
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
    final myLevel =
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
                      items: UnifiedLeaderboardService.rankableFeatures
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
                          await UnifiedLeaderboardService.instance
                              .saveMyPreference(
                                featureKey: _selectedFeature.featureKey,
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
                  Text(
                    'عدد المشاركين الفعليين: ${result.participantCount}',
                    key: const Key('leaderboard_participants_count'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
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
                      id: 'rank',
                      label: 'المركز',
                      width: 70,
                      isNumeric: true,
                      cellBuilder: (_, r) => Text(
                        '#${r.rank}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    UnifiedTableColumn(
                      id: 'player',
                      label: 'اللاعب',
                      width: 150,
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
                      id: 'value',
                      label: 'القيمة',
                      width: 120,
                      isNumeric: true,
                      cellBuilder: (_, r) => r.isValueHidden
                          ? const Text('محجوب', style: TextStyle(fontSize: 12))
                          : UnifiedQuantityDisplay(
                              value: r.authorizedValue,
                              numberFontSize: 13,
                            ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
