/// نموذج التقرير الشهري المجمع للمملكة [REQ-54]
class MonthlyKingdomReport {
  final String kingdomId;
  final int year;
  final int month;
  final int totalWarsCount;
  final int uniqueParticipantsCount;
  final int totalTroopsLost;
  final int totalTroopsHealed;
  final double survivalRatePercentage;
  final double totalSpeedupHoursConsumed;
  final Map<String, int> troopsLossByTier;
  final DateTime generatedAtUtc;

  const MonthlyKingdomReport({
    required this.kingdomId,
    required this.year,
    required this.month,
    required this.totalWarsCount,
    required this.uniqueParticipantsCount,
    required this.totalTroopsLost,
    required this.totalTroopsHealed,
    required this.survivalRatePercentage,
    required this.totalSpeedupHoursConsumed,
    required this.troopsLossByTier,
    required this.generatedAtUtc,
  });

  String get periodFormatted => '$year-${month.toString().padLeft(2, '0')}';
  bool get hasActivity => totalWarsCount > 0 || totalTroopsLost > 0;
}
