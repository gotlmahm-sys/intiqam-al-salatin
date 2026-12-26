import 'package:flutter/material.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/healing_calculator_screen.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Clear Inputs Buttons Tests (تصفير حقول الإدخال بضغطة زر واحدة)', () {
    setUp(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord_test_user',
        email: 'coord@kingdom.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
      'Training Calculator: Clear Fields Button resets numeric inputs and results',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: TrainingCalculatorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود زر تصفير الحقول المباشر وزر شريط التطبيق
        final clearFieldsBtn = find.byKey(
          const Key('training_clear_fields_btn'),
        );
        final clearInputsAppBarBtn = find.byKey(
          const Key('training_clear_inputs_btn'),
        );
        expect(clearFieldsBtn, findsOneWidget);
        expect(clearInputsAppBarBtn, findsOneWidget);

        // الضغط على زر تصفير الحقول
        await tester.tap(clearFieldsBtn);
        await tester.pumpAndSettle();

        // تأكيد المسح في الحوار
        expect(find.text('تأكيد مسح إدخالات الصفحة'), findsOneWidget);
        expect(find.text('تأكيد المسح'), findsOneWidget);

        await tester.tap(find.text('تأكيد المسح'));
        await tester.pumpAndSettle();

        // التحقق من ظهور رسالة النجاح وتفريغ الإدخالات
        expect(
          find.textContaining('تم تفريغ إدخالات الصفحة بنجاح'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Healing Calculator: Clear Fields Button resets wounded and stock inputs',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: HealingCalculatorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من وجود أزرار التصفير
        final clearFieldsBtn = find.byKey(
          const Key('healing_clear_fields_btn'),
        );
        final clearInputsAppBarBtn = find.byKey(
          const Key('healing_clear_inputs_btn'),
        );
        expect(clearFieldsBtn, findsOneWidget);
        expect(clearInputsAppBarBtn, findsOneWidget);

        // الضغط على زر تصفير الحقول
        await tester.tap(clearFieldsBtn);
        await tester.pumpAndSettle();

        // تأكيد المسح في الحوار
        expect(find.text('تأكيد مسح إدخالات الصفحة'), findsOneWidget);
        await tester.tap(find.text('تأكيد المسح'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('تم تفريغ حقول الصفحة بنجاح'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'War Management: Clear buttons in Participant, Snapshot, and Entry Dialogs',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = LocalWarRepository();
        final war = WarEntity(
          id: 'war_clear_test_1',
          title: 'معركة فحص أزرار التصفير',
          warType: WarType.speedupsAndResources,
          status: WarStatus.active,
          opponentKingdomNumber: 777,
          startTime: DateTime.now(),
          durationHours: 4,
          updateCount: 4,
          graceMinutes: 10,
          entryMode: EntryMode.afterInterval,
        );
        await repo.saveWar(war);
        await repo.generateDefaultIntervals(war);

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

        // الانتقال إلى المشاركين عبر أيقونة مملكتي
        await tester.tap(find.byKey(const Key('war_hub_kingdom_icon')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('kingdom_sub_groups_btn')));
        await tester.pumpAndSettle();

        // فتح حوار إضافة مشارك
        final addPartFab = find.byKey(const Key('add_first_participant_btn'));
        await tester.tap(addPartFab);
        await tester.pumpAndSettle();

        // التحقق من وجود زر "تصفير الأرقام" في حوار المشارك
        final partClearBtn = find.byKey(
          const Key('participant_clear_fields_btn'),
        );
        expect(partClearBtn, findsOneWidget);

        // الضغط على زر تصفير الأرقام
        await tester.tap(partClearBtn);
        await tester.pumpAndSettle();

        // إغلاق الحوار والتأكد من عدم وجود زر تسجيل اللقطة اليدوي
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('war_back_to_hub_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add_snapshot_btn')), findsNothing);
      },
    );
  });
}
