import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/widgets/keyboard_accessory_bar.dart';
import 'package:intiqam_flutter/profile/services/inventory_snapshot_service.dart';
import 'package:intiqam_flutter/profile/services/pending_armor_service.dart';

void main() {
  test('1. DecimalInputParser handles 5.5 and Arabic comma ٥٫٥ / 5٫5', () {
    expect(DecimalInputParser.applyDecimalMultiplier('10', 5.5), equals(55));
    expect(DecimalInputParser.applyDecimalMultiplier('2٫5', 2.0), equals(5));
    expect(DecimalInputParser.applyDecimalMultiplier('1.5', 1000), equals(1500));
  });

  test('2. Monthly snapshots: 20k -> 28k -> 18k -> 24k -> 21k calculates increases, decreases & net', () {
    final svc = InventorySnapshotService.instance;
    svc.clearForTesting();

    final dates = [
      DateTime.utc(2026, 11, 1),
      DateTime.utc(2026, 11, 7),
      DateTime.utc(2026, 11, 14),
      DateTime.utc(2026, 11, 21),
      DateTime.utc(2026, 11, 28),
    ];
    final values = [20000, 28000, 18000, 24000, 21000];

    for (int i = 0; i < values.length; i++) {
      svc.addSnapshot(
        InventorySnapshotRecord(
          id: 'snap_$i',
          userId: 'p1',
          castleUid: 'c1',
          troopsTotal: values[i],
          recordedAtUtc: dates[i],
        ),
      );
    }

    final report = svc.calculatePeriodChanges(
      userId: 'p1',
      fromUtc: DateTime.utc(2026, 11, 1),
      toUtc: DateTime.utc(2026, 11, 30),
      saveReport: true,
    );

    expect(report.observedIncreases, equals(14000)); // +8000 + +6000
    expect(report.observedDecreases, equals(13000)); // 10000 + 3000
    expect(report.netChange, equals(1000)); // 21000 - 20000
    expect(svc.savedReports.length, equals(1));
  });

  test('3. PendingArmorService deducts meteor & speedups only; troops change only on approval', () {
    final svc = PendingArmorService.instance;
    svc.clearForTesting();

    double meteor = 1000;
    double speedups = 200;
    int super12 = 50000;
    int armored = 10000;

    final pending = svc.startPendingConversion(
      userId: 'p1',
      troopType: 'infantry',
      unitsCount: 5000,
      meteorCost: 300,
      speedupHoursCost: 40,
      onDeductResources: (m, s) {
        meteor -= m;
        speedups -= s;
      },
    );

    expect(meteor, equals(700));
    expect(speedups, equals(160));
    expect(super12, equals(50000));
    expect(armored, equals(10000));

    svc.approveConversion(
      conversionId: pending.id,
      onApplyTroops: (_, units) {
        super12 -= units;
        armored += units;
      },
    );

    expect(super12, equals(45000));
    expect(armored, equals(15000));
  });
}
