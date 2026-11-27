import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('War Creation & Participant Linking Tests (إنشاء الحروب وربط المشاركين ومنع التكرار)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
      'Empty State displays role guidance and allows switching to coordinator',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = LocalWarRepository();

        await tester.pumpWidget(
          MaterialApp(
            home: WarManagementScreen(
              repository: repo,
              overrideRole: AppRole.player,
              isDarkMode: false,
              onToggleTheme: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور بطاقة التوجيه وشرح الدور
        expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
        expect(find.textContaining('دورك الحالي: لاعب'), findsOneWidget);
        expect(
          find.byKey(const Key('switch_to_coordinator_test_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('setup_demo_war_btn')), findsOneWidget);

        // الضغط على زر التبديل لدور المنسق
        await tester.tap(
          find.byKey(const Key('switch_to_coordinator_test_btn')),
        );
        await tester.pumpAndSettle();

        // التحقق من تفعيل دور المنسق وظهور زر إنشاء معركة جديدة
        expect(find.byKey(const Key('create_first_war_btn')), findsOneWidget);
      },
    );

    testWidgets('One-click Isolated Demo War Setup and Cleanup Lifecycle', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = LocalWarRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: WarManagementScreen(
            repository: repo,
            overrideRole: AppRole.player,
            isDarkMode: false,
            onToggleTheme: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // الضغط على زر تهيئة معركة تجريبية معزولة
      await tester.tap(find.byKey(const Key('setup_demo_war_btn')));
      await tester.pumpAndSettle();

      // التحقق من إنشاء الحرب وتوليد شريط المعركة التجريبية المعزولة
      expect(find.byKey(const Key('delete_demo_war_btn')), findsOneWidget);
      expect(find.textContaining('معركة تجريبية معزولة'), findsWidgets);

      // التحقق من أن المشاركين تم ربطهم
      await tester.tap(find.text('المشاركون والميزانية'));
      await tester.pumpAndSettle();

      expect(find.text('فارس المملكة (اختبار)'), findsOneWidget);
      expect(find.text('صقر الصحراء (تعزيز خارجي)'), findsOneWidget);

      // تنظيف وحذف معركة الاختبار
      await tester.tap(find.byKey(const Key('delete_demo_war_btn')));
      await tester.pumpAndSettle();

      // تأكيد الحذف
      expect(
        find.text('تأكيد الحذف والمسح'),
        findsNothing,
      ); // الحوار بعنوان "حذف معركة الاختبار"
      expect(find.text('حذف معركة الاختبار'), findsOneWidget);
      await tester.tap(find.text('حذف وتنظيف'));
      await tester.pumpAndSettle();

      // التحقق من تفريغ المعركة والعودة للبطاقة التوجيهية
      expect(find.byKey(const Key('delete_demo_war_btn')), findsNothing);
    });

    testWidgets(
      'Duplicate Participant Linking Prevention (منع إضافة اللاعب مرتين)',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = LocalWarRepository();
        final war = WarEntity(
          id: 'war_dup_check_1',
          title: 'معركة فحص منع التكرار',
          warType: WarType.speedupsAndResources,
          status: WarStatus.active,
          opponentKingdomNumber: 888,
          startTime: DateTime.now(),
          durationHours: 4,
          updateCount: 4,
          graceMinutes: 10,
          entryMode: EntryMode.afterInterval,
        );
        await repo.saveWar(war, callerRole: AppRole.coordinator);
        await repo.generateDefaultIntervals(war);

        // إضافة مشارك أول
        await repo.saveParticipant(
          WarParticipant(
            id: 'part_existing_1',
            warId: war.id,
            playerId: 'uid_unique_100',
            playerName: 'قائد الفرسان',
            baselineArmy: 1500000,
            participationBudgetPct: 50.0,
            lockedBaselineSpeedups: 1000.0,
            lockedBaselineCoins: 500.0,
            lockedBaselineResources: 60.0,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: WarManagementScreen(
              repository: repo,
              overrideRole: AppRole.coordinator,
              isDarkMode: false,
              onToggleTheme: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // الذهاب إلى المشاركين
        await tester.tap(find.text('المشاركون والميزانية'));
        await tester.pumpAndSettle();

        // فتح حوار إضافة مشارك عبر الـ FAB
        final addFab = find.byKey(const Key('add_participant_fab'));
        await tester.tap(addFab);
        await tester.pumpAndSettle();

        // محاولة إضافة نفس المعرف (UID)
        await tester.enterText(
          find.byKey(const Key('participant_name_input')),
          'اسم مختلف',
        );
        await tester.enterText(
          find.byKey(const Key('participant_uid_input')),
          'uid_unique_100',
        );

        await tester.tap(find.byKey(const Key('confirm_add_participant_btn')));
        await tester.pumpAndSettle();

        // التحقق من ظهور رسالة المنع باللغة العربية وعدم إغلاق الحوار
        expect(
          find.textContaining('مضاف بالفعل إلى هذه المعركة'),
          findsOneWidget,
        );
        expect(
          find.textContaining('لا يمكن تكرار إضافة نفس اللاعب'),
          findsOneWidget,
        );

        // محاولة إضافة نفس الاسم
        await tester.enterText(
          find.byKey(const Key('participant_name_input')),
          'قائد الفرسان',
        );
        await tester.enterText(
          find.byKey(const Key('participant_uid_input')),
          'uid_another_999',
        );

        await tester.tap(find.byKey(const Key('confirm_add_participant_btn')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('يوجد لاعب مسجل بنفس الاسم'),
          findsOneWidget,
        );
      },
    );
  });
}
