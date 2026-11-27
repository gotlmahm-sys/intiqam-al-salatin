import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CoordinatorArmyRepository Unit Tests (الدفعة 1.1)', () {
    late LocalCoordinatorArmyRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      ActiveKingdomService.resetForTesting();
      await ActiveKingdomService.instance.setActiveKingdomForTesting(700);
      repo = LocalCoordinatorArmyRepository();
    });

    tearDown(() {
      ActiveKingdomService.resetForTesting();
    });

    test(
      '1. استرجاع السجلات المبدئية والتأكد من وجود سجلات القلاع والـ UID',
      () async {
        final records = await repo.getAllRecords();
        expect(records.isNotEmpty, isTrue);
        expect(records.length, greaterThanOrEqualTo(3));

        // التأكد من أن كل سجل يحتوي على UID واسم قلعة ورقم مراجعة
        for (final r in records) {
          expect(r.playerUid.isNotEmpty, isTrue);
          expect(r.castleName.isNotEmpty, isTrue);
          expect(r.revisionVersion, 1);
          expect(r.isCorrection, isFalse);
        }
      },
    );

    test(
      '2. الفلتر الزمني (latest): يعيد أحدث سجل فقط لكل قلعة فريدة',
      () async {
        final initial = await repo.getAllRecords();
        final target = initial.first;

        // إضافة سجل قديم لنفس الـ UID
        final olderRecord = CoordinatorArmyRecord(
          id: 'rec_older_uid',
          playerUid: target.playerUid,
          castleName: target.castleName,
          troops: const CastleTroopInventory(),
          recordedAt: target.recordedAt.subtract(const Duration(days: 2)),
          revisionVersion: 1,
        );
        await repo.saveNewRecord(olderRecord);

        final latestList = await repo.getFilteredRecords(
          filterType: ArmyTimeFilterType.latest,
        );

        // التأكد من عدم تكرار الـ UID
        final uids = latestList.map((r) => r.playerUid).toList();
        expect(uids.toSet().length, uids.length);

        // التأكد من أن السجل المرجع هو الأحدث وليس الأقدم
        final match = latestList.firstWhere(
          (r) => r.playerUid == target.playerUid,
        );
        expect(match.id, isNot('rec_older_uid'));
      },
    );

    test(
      '3. الفلتر الزمني (last5): يعيد بحد أقصى 5 سجلات مرتبة زمنياً',
      () async {
        final now = DateTime.now();
        for (int i = 0; i < 7; i++) {
          await repo.saveNewRecord(
            CoordinatorArmyRecord(
              id: 'rec_test_$i',
              playerUid: 'uid_$i',
              castleName: 'قلعة $i',
              troops: const CastleTroopInventory(),
              recordedAt: now.subtract(Duration(minutes: i * 10)),
            ),
          );
        }

        final last5 = await repo.getFilteredRecords(
          filterType: ArmyTimeFilterType.last5,
        );
        expect(last5.length, 5);
        // التأكد من الترتيب التنازلي
        for (int i = 0; i < last5.length - 1; i++) {
          expect(
            last5[i].recordedAt.isAfter(last5[i + 1].recordedAt) ||
                last5[i].recordedAt.isAtSameMomentAs(last5[i + 1].recordedAt),
            isTrue,
          );
        }
      },
    );

    test('4. الفلتر الزمني (after_dt) و (range): يعيد السجلات المحصورة زمنياً بدقة', () async {
      final now = DateTime.now();
      final r1 = CoordinatorArmyRecord(
        id: 'r_recent',
        playerUid: 'u1',
        castleName: 'ق1',
        troops: const CastleTroopInventory(),
        recordedAt: now.subtract(const Duration(hours: 1)),
      );
      final r2 = CoordinatorArmyRecord(
        id: 'r_old',
        playerUid: 'u2',
        castleName: 'ق2',
        troops: const CastleTroopInventory(),
        recordedAt: now.subtract(const Duration(days: 3)),
      );
      await repo.saveNewRecord(r1);
      await repo.saveNewRecord(r2);

      // اختبار afterDt
      final afterList = await repo.getFilteredRecords(
        filterType: ArmyTimeFilterType.afterDt,
        afterDt: now.subtract(const Duration(days: 1)),
      );
      expect(afterList.any((r) => r.id == 'r_recent'), isTrue);
      expect(afterList.any((r) => r.id == 'r_old'), isFalse);

      // اختبار range
      final rangeList = await repo.getFilteredRecords(
        filterType: ArmyTimeFilterType.range,
        rangeStart: now.subtract(const Duration(days: 4)),
        rangeEnd: now.subtract(const Duration(days: 2)),
      );
      expect(rangeList.any((r) => r.id == 'r_old'), isTrue);
      expect(rangeList.any((r) => r.id == 'r_recent'), isFalse);
    });

    test('5. التصحيح غير المدمر: إنشاء نسخة جديدة مع الاحتفاظ بالأصل وتوثيق المعدل', () async {
      final all = await repo.getAllRecords();
      final original = all.first;

      final updatedTroops = const CastleTroopInventory(
        infantryByTier: {'مذهب': 300000},
        archersByTier: {'مذهب': 250000},
      );

      final corrected = await repo.createCorrectionRecord(
        originalRecord: original,
        newTroops: updatedTroops,
        newCombatPower: 99000000,
        correctedBy: 'منسق_المعركة_1',
        reason: 'تحديث خسائر ميدانية',
      );

      expect(corrected.revisionVersion, original.revisionVersion + 1);
      expect(corrected.parentRecordId, original.id);
      expect(corrected.correctedBy, 'منسق_المعركة_1');
      expect(corrected.correctionReason, 'تحديث خسائر ميدانية');
      expect(corrected.isCorrection, isTrue);

      // التأكد من بقاء السجل الأصلي في قاعدة البيانات
      final reloaded = await repo.getAllRecords();
      expect(reloaded.any((r) => r.id == original.id), isTrue);
      expect(reloaded.any((r) => r.id == corrected.id), isTrue);
    });

    test('6. حفظ واسترجاع تفضيلات الأعمدة محلياً', () async {
      var prefs = await repo.getColumnPreferences();
      expect(prefs.showGrandTotal, isTrue);

      // تعديل التفضيلات
      final modified = prefs.copyWith(
        showGrandTotal: false,
        showChariots: false,
        showGold: false,
      );
      await repo.saveColumnPreferences(modified);

      final reloaded = await repo.getColumnPreferences();
      expect(reloaded.showGrandTotal, isFalse);
      expect(reloaded.showChariots, isFalse);
      expect(reloaded.showGold, isFalse);
      expect(reloaded.showInfantry, isTrue);
    });

    test('7. حساب إحصائيات جيش المملكة الإجمالية بدقة ومنع التكرار', () async {
      final all = await repo.getAllRecords();
      final summary = await repo.calculateSummary(all);

      expect(summary.castleCount, greaterThanOrEqualTo(3));
      expect(summary.totalTroops, greaterThan(0));
      expect(summary.totalInfantry, greaterThan(0));
      expect(summary.totalCombatPower, greaterThan(0));
    });
  });

  group('CoordinatorArmyScreen Widget Tests (الدفعة 1.1)', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      ActiveKingdomService.resetForTesting();
      await ActiveKingdomService.instance.setActiveKingdomForTesting(700);
    });

    tearDown(() {
      ActiveKingdomService.resetForTesting();
    });

    testWidgets('عرض شاشة متابعة الجيش وجدول القلاع وتثبيت UID واسم القلعة', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CoordinatorArmyScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // التحقق من عنوان الشاشة وشريط الإحصائيات
      expect(find.text('متابعة جيوش المملكة (المنسق)'), findsOneWidget);
      expect(find.text('إحصائيات جيش المملكة الإجمالية'), findsOneWidget);
      expect(find.text('إجمالي الجنود'), findsOneWidget);

      // التحقق من الفلاتر الزمنية الأربعة
      expect(find.byKey(const Key('filter_latest_chip')), findsOneWidget);
      expect(find.byKey(const Key('filter_last5_chip')), findsOneWidget);
      expect(find.byKey(const Key('filter_after_dt_chip')), findsOneWidget);
      expect(find.byKey(const Key('filter_range_chip')), findsOneWidget);

      // التحقق من وجود الأعمدة المثبتة: UID واسم القلعة
      expect(find.text('UID'), findsOneWidget);
      expect(find.text('اسم القلعة'), findsOneWidget);
    });

    testWidgets('فتح نافذة تخصيص الأعمدة وحفظ التفضيلات', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CoordinatorArmyScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // فتح حوار تخصيص الأعمدة
      final customizerBtn = find.byKey(const Key('column_customizer_btn'));
      expect(customizerBtn, findsOneWidget);
      await tester.tap(customizerBtn);
      await tester.pumpAndSettle();

      // التحقق من ظهور خيارات تخصيص الأعمدة
      expect(find.text('تخصيص أعمدة الجيش'), findsOneWidget);
      expect(find.text('رتبة المذهب (T13)'), findsOneWidget);

      // الضغط على زر حفظ التفضيلات
      final saveBtn = find.byKey(const Key('save_column_prefs_btn'));
      expect(saveBtn, findsOneWidget);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // التأكد من إغلاق الحوار
      expect(find.text('تخصيص أعمدة الجيش'), findsNothing);
    });
  });
}
