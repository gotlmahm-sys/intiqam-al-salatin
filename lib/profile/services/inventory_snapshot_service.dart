import 'package:flutter/foundation.dart';

/// لقطة مخزون زمنية خارج الحرب (player_inventory_snapshots - Phase 4)
class InventorySnapshotRecord {
  final String id;
  final String userId;
  final String castleUid;
  final int troopsTotal;
  final double speedupsHours;
  final DateTime recordedAtUtc;
  final String? note;

  const InventorySnapshotRecord({
    required this.id,
    required this.userId,
    required this.castleUid,
    required this.troopsTotal,
    this.speedupsHours = 0.0,
    required this.recordedAtUtc,
    this.note,
  });
}

/// تقرير التغيرات المرصودة بين لقطات زمنية (بدون تسميتها استهلاكاً حربياً مؤكداً)
class PeriodChangeReport {
  final String id;
  final DateTime fromUtc;
  final DateTime toUtc;
  final int startValue;
  final int endValue;
  final int observedIncreases; // الزيادات المرصودة
  final int observedDecreases; // النواقص المرصودة
  final int netChange; // صافي التغير
  final int snapshotsCount;

  const PeriodChangeReport({
    required this.id,
    required this.fromUtc,
    required this.toUtc,
    required this.startValue,
    required this.endValue,
    required this.observedIncreases,
    required this.observedDecreases,
    required this.netChange,
    required this.snapshotsCount,
  });
}

/// خدمة اللقطات الشهرية وحساب التغيرات المرصودة (Phase 4)
class InventorySnapshotService extends ChangeNotifier {
  static final InventorySnapshotService instance = InventorySnapshotService._();
  InventorySnapshotService._();

  final List<InventorySnapshotRecord> _snapshots = [];
  final List<PeriodChangeReport> _savedReports = [];

  void clearForTesting() {
    _snapshots.clear();
    _savedReports.clear();
  }

  void addSnapshot(InventorySnapshotRecord snapshot) {
    _snapshots.add(snapshot);
    _snapshots.sort((a, b) => a.recordedAtUtc.compareTo(b.recordedAtUtc));
    notifyListeners();
  }

  List<InventorySnapshotRecord> getSnapshotsForUser(String userId) =>
      _snapshots.where((s) => s.userId == userId).toList();

  List<PeriodChangeReport> get savedReports => List.unmodifiable(_savedReports);

  /// حساب الزيادة المرصودة، النقص المرصود، وصافي التغير لفترة محددة
  PeriodChangeReport calculatePeriodChanges({
    required String userId,
    required DateTime fromUtc,
    required DateTime toUtc,
    bool saveReport = false,
  }) {
    final inRange = _snapshots
        .where(
          (s) =>
              s.userId == userId &&
              !s.recordedAtUtc.isBefore(fromUtc) &&
              !s.recordedAtUtc.isAfter(toUtc),
        )
        .toList()
      ..sort((a, b) => a.recordedAtUtc.compareTo(b.recordedAtUtc));

    if (inRange.isEmpty) {
      return PeriodChangeReport(
        id: 'rep_${DateTime.now().microsecondsSinceEpoch}',
        fromUtc: fromUtc,
        toUtc: toUtc,
        startValue: 0,
        endValue: 0,
        observedIncreases: 0,
        observedDecreases: 0,
        netChange: 0,
        snapshotsCount: 0,
      );
    }

    int increases = 0;
    int decreases = 0;
    for (int i = 1; i < inRange.length; i++) {
      final delta = inRange[i].troopsTotal - inRange[i - 1].troopsTotal;
      if (delta > 0) {
        increases += delta;
      } else if (delta < 0) {
        decreases += delta.abs();
      }
    }

    final startVal = inRange.first.troopsTotal;
    final endVal = inRange.last.troopsTotal;
    final report = PeriodChangeReport(
      id: 'rep_${DateTime.now().microsecondsSinceEpoch}',
      fromUtc: fromUtc,
      toUtc: toUtc,
      startValue: startVal,
      endValue: endVal,
      observedIncreases: increases,
      observedDecreases: decreases,
      netChange: endVal - startVal,
      snapshotsCount: inRange.length,
    );

    if (saveReport) {
      _savedReports.insert(0, report);
      notifyListeners();
    }
    return report;
  }
}
