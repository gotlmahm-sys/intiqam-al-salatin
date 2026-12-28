import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/dynamic_definition_service.dart';
import '../../core/services/storage_scope_resolver.dart';
import 'unified_feature_service.dart';

/// مستويات المشاركة الثلاثة المعتمدة في نظام الترتيب الموحد (لكل لاعب ولكل ميزة مستقلة)
/// تمت إزالة valueOnly من الخيارات الجديدة مع تحويل القيمة القديمة value_only إلى none بأمان.
enum LeaderboardParticipationLevel {
  none('none', 'عدم المشاركة'),
  rankOnly('rank_only', 'المركز فقط'),
  rankAndValue('rank_and_value', 'المركز والقيمة');

  final String key;
  final String labelArabic;
  const LeaderboardParticipationLevel(this.key, this.labelArabic);

  static LeaderboardParticipationLevel fromKey(String? raw) {
    if (raw == 'value_only') return LeaderboardParticipationLevel.none;
    return values.firstWhere(
      (e) => e.key == raw,
      orElse: () => LeaderboardParticipationLevel.none,
    );
  }
}

/// تعريف ميزة قابلة للترتيب في النظام الموحد
class RankableFeatureSpec {
  final String featureKey;
  final String labelArabic;
  final String unitArabic;
  final bool higherIsBetter;
  final bool requiresHomogeneousRateContext;
  final List<String> subcategories;

  const RankableFeatureSpec({
    required this.featureKey,
    required this.labelArabic,
    required this.unitArabic,
    this.higherIsBetter = true,
    this.requiresHomogeneousRateContext = false,
    this.subcategories = const [],
  });
}

/// سجل خام لمرشح ترتيب قبل تطبيق الخصوصية (يبقى في الطبقة الخادمية/المحرك ولا يُرسل للواجهة عند الإخفاء)
class LeaderboardCandidateInput {
  final String playerId;
  final String playerName;
  final String? subcategory;
  final double? value; // null = قيمة مفقودة (لا تتحول لصفر)
  final LeaderboardParticipationLevel participationLevel;
  final DateTime? lastUpdatedAtUtc;

  const LeaderboardCandidateInput({
    required this.playerId,
    required this.playerName,
    this.subcategory,
    required this.value,
    required this.participationLevel,
    this.lastUpdatedAtUtc,
  });
}

/// صف النتيجة الآمن المرسل إلى واجهة المستخدم (القيمة/المركز المخفيان لا يصلان: null)
class LeaderboardDisplayRow {
  final int rank;
  final int? authorizedRank;
  final bool isRankHidden;
  final String playerId;
  final String playerName;
  final double? authorizedValue;
  final bool isValueHidden;
  final bool isCurrentPlayer;
  final DateTime? lastUpdatedAtUtc;

  const LeaderboardDisplayRow({
    required this.rank,
    this.authorizedRank,
    this.isRankHidden = false,
    required this.playerId,
    required this.playerName,
    required this.authorizedValue,
    required this.isValueHidden,
    this.isCurrentPlayer = false,
    this.lastUpdatedAtUtc,
  });
}

class ExcludedLeaderboardPlayer {
  final String playerId;
  final String playerName;
  const ExcludedLeaderboardPlayer({
    required this.playerId,
    required this.playerName,
  });
}

class UnifiedLeaderboardResult {
  final RankableFeatureSpec feature;
  final String? subcategory;
  final int participantCount;
  final List<LeaderboardDisplayRow> rows;
  final List<ExcludedLeaderboardPlayer> excludedPlayers;

  const UnifiedLeaderboardResult({
    required this.feature,
    this.subcategory,
    required this.participantCount,
    required this.rows,
    this.excludedPlayers = const [],
  });
}

/// خدمة ونظام الترتيب الموحد القابل للتوسع مع إنفاذ مستويات الخصوصية الثلاثة
class UnifiedLeaderboardService {
  UnifiedLeaderboardService._();
  static final UnifiedLeaderboardService instance = UnifiedLeaderboardService._();

  static const String _prefsKey = 'unified_leaderboard_prefs_v1';

  static const List<RankableFeatureSpec> rankableFeatures = [
    RankableFeatureSpec(
      featureKey: 'combat_power',
      labelArabic: 'قوة القتال',
      unitArabic: 'قوة',
    ),
    RankableFeatureSpec(
      featureKey: 'total_troops',
      labelArabic: 'إجمالي الجيش',
      unitArabic: 'جندي',
      subcategories: ['الكل', 'مشاة', 'رماة', 'فرسان', 'عربات'],
    ),
    RankableFeatureSpec(
      featureKey: 'wheat',
      labelArabic: 'القمح',
      unitArabic: 'قمح',
      subcategories: ['الشامل', 'المباشر (القلعة)', 'الحقيبة'],
    ),
    RankableFeatureSpec(
      featureKey: 'wood',
      labelArabic: 'الخشب',
      unitArabic: 'خشب',
      subcategories: ['الشامل', 'المباشر (القلعة)', 'الحقيبة'],
    ),
    RankableFeatureSpec(
      featureKey: 'iron',
      labelArabic: 'الحديد',
      unitArabic: 'حديد',
      subcategories: ['الشامل', 'المباشر (القلعة)', 'الحقيبة'],
    ),
    RankableFeatureSpec(
      featureKey: 'silver',
      labelArabic: 'الفضة',
      unitArabic: 'فضة',
      subcategories: ['الشامل', 'المباشر (القلعة)', 'الحقيبة'],
    ),
    RankableFeatureSpec(
      featureKey: 'prince_level',
      labelArabic: 'مستوى الأمير',
      unitArabic: 'مستوى',
    ),
    RankableFeatureSpec(
      featureKey: 'universal_speedup_hours',
      labelArabic: 'التسريعات الحرة',
      unitArabic: 'ساعة',
    ),
    RankableFeatureSpec(
      featureKey: 'gold_total',
      labelArabic: 'الذهب',
      unitArabic: 'ذهب',
    ),
    RankableFeatureSpec(
      featureKey: 'training_rate_sec',
      labelArabic: 'معدل التدريب (زمن الجندي)',
      unitArabic: 'ث/جندي',
      higherIsBetter: false, // الأقل زمناً هو الأفضل
      requiresHomogeneousRateContext: true,
      subcategories: ['مشاة - خارق 12', 'رماة - خارق 12', 'فرسان - خارق 12'],
    ),
    RankableFeatureSpec(
      featureKey: 'healing_rate_sec',
      labelArabic: 'معدل العلاج (زمن الجندي)',
      unitArabic: 'ث/جندي',
      higherIsBetter: false,
      requiresHomogeneousRateContext: true,
      subcategories: ['مشاة - خارق 12', 'رماة - خارق 12', 'فرسان - خارق 12'],
    ),
  ];

  /// استخراج الميزات المؤهلة للترتيب من السجل الموحد والتعريفات الديناميكية
  static List<RankableFeatureSpec> availableRankableFeatures() {
    final map = <String, RankableFeatureSpec>{
      for (final f in rankableFeatures) f.featureKey: f,
    };
    const extraStatic = <RankableFeatureSpec>[
      RankableFeatureSpec(
        featureKey: 'old_titan_level',
        labelArabic: 'مستوى المارد القديم',
        unitArabic: 'مستوى',
      ),
      RankableFeatureSpec(
        featureKey: 'new_titan_level',
        labelArabic: 'مستوى المارد الجديد',
        unitArabic: 'مستوى',
      ),
      RankableFeatureSpec(
        featureKey: 'glory_level',
        labelArabic: 'مجد القلعة',
        unitArabic: 'مستوى',
      ),
      RankableFeatureSpec(
        featureKey: 'prince_level',
        labelArabic: 'مستوى الأمير',
        unitArabic: 'مستوى',
      ),
      RankableFeatureSpec(
        featureKey: 'traits_total',
        labelArabic: 'إجمالي الخصيات',
        unitArabic: 'من 15',
      ),
      RankableFeatureSpec(
        featureKey: 'wheat_direct',
        labelArabic: 'قمح الشريط العلوي',
        unitArabic: 'قمح',
      ),
      RankableFeatureSpec(
        featureKey: 'wheat_bag',
        labelArabic: 'قمح الحقيبة',
        unitArabic: 'قمح',
      ),
      RankableFeatureSpec(
        featureKey: 'energy_total',
        labelArabic: 'الطاقة',
        unitArabic: 'طاقة',
      ),
      RankableFeatureSpec(
        featureKey: 'prince_xp_total',
        labelArabic: 'خبرة الأمير',
        unitArabic: 'خبرة',
      ),
    ];
    for (final f in extraStatic) {
      map.putIfAbsent(f.featureKey, () => f);
    }
    for (final spec in UnifiedFeatureService.instance.allSpecs) {
      if (spec.supportsRanking && !map.containsKey(spec.featureKey)) {
        map[spec.featureKey] = RankableFeatureSpec(
          featureKey: spec.featureKey,
          labelArabic: spec.displayName,
          unitArabic: spec.canonicalUnit,
        );
      }
    }
    for (final f in DynamicDefinitionService.instance.fields) {
      if (f.usableInRanking && !map.containsKey(f.fieldKey)) {
        map[f.fieldKey] = RankableFeatureSpec(
          featureKey: f.fieldKey,
          labelArabic: f.name,
          unitArabic: f.unit,
        );
      }
    }
    return map.values.toList();
  }

  /// حساب الترتيب مع استبعاد غير المشاركين والبيانات المفقودة، وحجب القيمة/المركز غير المصرح بهما
  UnifiedLeaderboardResult computeScopedLeaderboard({
    required RankableFeatureSpec feature,
    required List<LeaderboardCandidateInput> candidates,
    required String currentUserId,
    String? subcategory,
  }) {
    final excluded = <ExcludedLeaderboardPlayer>[];
    final eligible = <LeaderboardCandidateInput>[];

    for (final c in candidates) {
      if (c.participationLevel == LeaderboardParticipationLevel.none) {
        excluded.add(
          ExcludedLeaderboardPlayer(
            playerId: c.playerId,
            playerName: c.playerName,
          ),
        );
        continue;
      }
      if (c.value == null) continue; // البيانات المفقودة ليست رفضاً وليست صفراً
      if (feature.requiresHomogeneousRateContext &&
          subcategory != null &&
          c.subcategory != subcategory) {
        continue;
      }
      eligible.add(c);
    }

    eligible.sort((a, b) {
      final va = a.value!;
      final vb = b.value!;
      return feature.higherIsBetter ? vb.compareTo(va) : va.compareTo(vb);
    });

    final rows = <LeaderboardDisplayRow>[];
    var currentDenseRank = 0;
    double? lastValue;
    for (var i = 0; i < eligible.length; i++) {
      final c = eligible[i];
      if (lastValue == null || (c.value! - lastValue).abs() > 1e-9) {
        currentDenseRank++;
        lastValue = c.value!;
      }
      final hideValue =
          c.participationLevel == LeaderboardParticipationLevel.rankOnly;
      rows.add(
        LeaderboardDisplayRow(
          rank: currentDenseRank,
          authorizedRank: currentDenseRank,
          isRankHidden: false,
          playerId: c.playerId,
          playerName: c.playerName,
          // الأمان: لا تُرسل القيمة المخفية للواجهة إطلاقاً
          authorizedValue: hideValue ? null : c.value,
          isValueHidden: hideValue,
          isCurrentPlayer: c.playerId == currentUserId,
          lastUpdatedAtUtc: c.lastUpdatedAtUtc,
        ),
      );
    }

    return UnifiedLeaderboardResult(
      feature: feature,
      subcategory: subcategory,
      participantCount: rows.length,
      rows: rows,
      excludedPlayers: excluded,
    );
  }

  Future<Map<String, LeaderboardParticipationLevel>> loadMyPreferences({
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      _prefsKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map(
      (k, v) => MapEntry(k, LeaderboardParticipationLevel.fromKey(v?.toString())),
    );
  }

  Future<void> saveMyPreference({
    required String featureKey,
    required LeaderboardParticipationLevel level,
    String? userId,
    int? kingdomNumber,
  }) async {
    final current = await loadMyPreferences(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    current[featureKey] = level;
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      _prefsKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    await prefs.setString(
      key,
      jsonEncode(current.map((k, v) => MapEntry(k, v.key))),
    );
  }
}
