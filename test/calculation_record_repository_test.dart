import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/calculators/models/calculation_record.dart';
import 'package:intiqam_flutter/calculators/services/calculation_record_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalCalculationRecordRepository Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('حفظ سجل محلي واسترجاعه والتحقق من الحقول', () async {
      final repo = LocalCalculationRecordRepository();

      final initial = await repo.getRecords(
        calculatorType: 'training_calculator',
      );
      expect(initial, isEmpty);

      final record = CalculationRecord(
        id: 'rec_1',
        calculatorType: 'training_calculator',
        engineVersion: 'v1.0.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {'training_hours': 120, 'units': 2500},
        outputs: {'soldiers': 11320, 'combat_power': 509400},
      );

      await repo.saveRecord(record);

      final fetched = await repo.getRecords(
        calculatorType: 'training_calculator',
      );
      expect(fetched.length, equals(1));
      expect(fetched.first.id, equals('rec_1'));
      expect(fetched.first.outputs['soldiers'], equals(11320));
      expect(fetched.first.syncStatus, equals(SyncStatus.localOnly));
      expect(fetched.first.engineVersion, equals('v1.0.0'));
    });

    test('منع التكرار عند حفظ نفس السجل بالـ ID نفسه', () async {
      final repo = LocalCalculationRecordRepository();

      final record = CalculationRecord(
        id: 'rec_unique',
        calculatorType: 'training_calculator',
        engineVersion: 'v1.0.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {'training_hours': 50},
        outputs: {'soldiers': 5000},
      );

      // حفظ مرتين
      await repo.saveRecord(record);
      await repo.saveRecord(record);

      final fetched = await repo.getRecords(
        calculatorType: 'training_calculator',
      );
      expect(fetched.length, equals(1));
    });

    test('حذف سجل محدد ومسح جميع السجلات', () async {
      final repo = LocalCalculationRecordRepository();

      final rec1 = CalculationRecord(
        id: 'rec_a',
        calculatorType: 'training_calculator',
        engineVersion: 'v1.0.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {},
        outputs: {},
      );
      final rec2 = CalculationRecord(
        id: 'rec_b',
        calculatorType: 'training_calculator',
        engineVersion: 'v1.0.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {},
        outputs: {},
      );

      await repo.saveRecord(rec1);
      await repo.saveRecord(rec2);

      var list = await repo.getRecords(calculatorType: 'training_calculator');
      expect(list.length, equals(2));

      await repo.deleteRecord('rec_a', calculatorType: 'training_calculator');
      list = await repo.getRecords(calculatorType: 'training_calculator');
      expect(list.length, equals(1));
      expect(list.first.id, equals('rec_b'));

      await repo.clearAll(calculatorType: 'training_calculator');
      list = await repo.getRecords(calculatorType: 'training_calculator');
      expect(list, isEmpty);
    });
  });
}
