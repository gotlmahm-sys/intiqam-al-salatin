import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';

/// مستويات المشاركة الثلاثة في نظام الترتيب الموحد (لكل لاعب ولكل ميزة مستقلة)
enum LeaderboardParticipationLevel {
  none('none', 'عدم المشاركة'),
  rankOnly('rank_only', 'إظهار المركز وإخفاء القيمة'),
  rankAndValue('rank_and_value', 'إظهار المركز والقيمة');

  final String key;
  final String labelArabic;
  const LeaderboardParticipationLevel(this.key, this.labelArabic);

  static LeaderboardParticipationLevel fromKey(String? raw) => values.firstWhere(
    (e) => e.key == raw,
    orElse: () => LeaderboardParticipationLevel.none,
  );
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

  const LeaderboardCandidateInput({
    required this.playerId,
    required this.playerName,
    this.subcategory,
    required this.value,
    required this.participationLevel,
  });
}

/// صف النتيجة الآمن المرسل إلى واجهة المستخدم (القيمة المخفية لا تصل إطلاقاً: authorizedValue == null)
class LeaderboardDisplayRow {
  final int rank;
  final String playerId;
  final String playerName;
  final double? authorizedValue;
  final bool isValueHidden;
  final bool isCurrentPlayer;

  const LeaderboardDisplayRow({
    required this.rank,
    required this.playerId,
    required this.playerName,
    required this.authorizedValue,
    required this.isValueHidden,
    this.isCurrentPlayer = false,
  });
}

class UnifiedLeaderboardResult {
  final RankableFeatureSpec feature;
  final String? subcategory;
  final int participantCount;
  final List<LeaderboardDisplayRow> rows;

  const UnifiedLeaderboardResult({
    required this.feature,
    this.subcategory,
    required this.participantCount,
    required this.rows,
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
    ),
    RankableFeatureSpec(
      featureKey: 'wood',
      labelArabic: 'الخشب',
      unitArabic: 'خشب',
    ),
    RankableFeatureSpec(
      featureKey: 'iron',
      labelArabic: 'الحديد',
      unitArabic: 'حديد',
    ),
    RankableFeatureSpec(
      featureKey: 'silver',
      labelArabic: 'الفضة',
      unitArabic: 'فضة',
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

  /// حساب الترتيب مع استبعاد غير المشاركين والبيانات المفقودة، وحجب القيمة الحقيقية عن الواجهة عند rankOnly
  UnifiedLeaderboardResult computeScopedLeaderboard({
    required RankableFeatureSpec feature,
    required List<LeaderboardCandidateInput> candidates,
    required String currentUserId,
    String? subcategory,
  }) {
    final eligible = candidates.where((c) {
      if (c.participationLevel == LeaderboardParticipationLevel.none) {
        return false;
      }
      if (c.value == null) return false; // البيانات المفقودة ليست صفراً
      if (feature.requiresHomogeneousRateContext &&
          subcategory != null &&
          c.subcategory != subcategory) {
        return false;
      }
      return true;
    }).toList();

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
      final hideValue = c.participationLevel == LeaderboardParticipationLevel.rankOnly;
      rows.add(
        LeaderboardDisplayRow(
          rank: currentDenseRank,
          playerId: c.playerId,
          playerName: c.playerName,
          // الأمان: لا تُرسل القيمة المخفية للواجهة إطلاقاً
          authorizedValue: hideValue ? null : c.value,
          isValueHidden: hideValue,
          isCurrentPlayer: c.playerId == currentUserId,
        ),
      );
    }

    return UnifiedLeaderboardResult(
      feature: feature,
      subcategory: subcategory,
      participantCount: rows.length,
      rows: rows,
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
