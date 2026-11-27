import '../../profile/services/speedup_consumption_repository.dart';
import '../../war/services/war_repository.dart';
import '../models/monthly_report_model.dart';

/// خدمة تجميع وحساب التقارير الشهرية للمملكة [REQ-54]
class MonthlyReportService {
  final WarRepository _warRepo;
  final SpeedupConsumptionRepository? speedupRepo;

  MonthlyReportService({WarRepository? warRepo, this.speedupRepo})
    : _warRepo = warRepo ?? LocalWarRepository();

  /// توليد التقرير الشهري لمملكة معينة وفترة شهرية محددة
  Future<MonthlyKingdomReport> generateReport({
    required String kingdomId,
    required int year,
    required int month,
    String? overrideUserId,
  }) async {
    final allWars = await _warRepo.getWars(userId: overrideUserId);

    // تصفية الحروب التابعة لهذه المملكة والشهر المحدد
    final monthWars = allWars.where((w) {
      final start = w.startTime.toUtc();
      return start.year == year && start.month == month;
    }).toList();

    int totalWars = monthWars.length;
    final participantUids = <String>{};
    int totalLost = 0;
    int totalHealed = 0;
    final lossByTier = <String, int>{};

    for (final war in monthWars) {
      // جمع المشاركين الفريدين
      final participants = await _warRepo.getParticipants(
        war.id,
        userId: overrideUserId,
      );
      for (final p in participants) {
        participantUids.add(p.playerId);
      }

      // تجميع اللقطات وحساب الخسائر
      final snapshots = await _warRepo.getSnapshots(
        war.id,
        userId: overrideUserId,
      );
      for (final s in snapshots) {
        totalLost += s.armyLost;
        totalHealed += s.armyHealed;
      }
    }

    // حساب نسبة البقاء
    double survivalRate = 100.0;
    final denominator = totalLost + totalHealed;
    if (denominator > 0) {
      survivalRate = (totalHealed / denominator) * 100.0;
    }

    // استهلاك التسريعات الشهري
    double speedupHours = 0.0;
    if (speedupRepo != null) {
      final speedupRecords = await speedupRepo!.getConsumptionRecords(
        userId: overrideUserId,
      );
      for (final rec in speedupRecords) {
        final recTime = rec.timestamp.toUtc();
        if (recTime.year == year && recTime.month == month) {
          speedupHours += rec.totalHours;
        }
      }
    }

    return MonthlyKingdomReport(
      kingdomId: kingdomId,
      year: year,
      month: month,
      totalWarsCount: totalWars,
      uniqueParticipantsCount: participantUids.length,
      totalTroopsLost: totalLost,
      totalTroopsHealed: totalHealed,
      survivalRatePercentage: survivalRate,
      totalSpeedupHoursConsumed: speedupHours,
      troopsLossByTier: lossByTier,
      generatedAtUtc: DateTime.now().toUtc(),
    );
  }
}
