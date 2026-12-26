import 'package:flutter/material.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('War Creation & Participant Linking Tests (إنشاء الحروب وربط المشاركين ومنع التكرار)', () {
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
      'Empty State displays role guidance without demo or test role-switch buttons',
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

        expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
        expect(find.textContaining('دورك الحالي: لاعب'), findsOneWidget);
        expect(
          find.byKey(const Key('switch_to_coordinator_test_btn')),
          findsNothing,
        );
        expect(find.byKey(const Key('setup_demo_war_btn')), findsNothing);
      },
    );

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
        await repo.saveWar(war);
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

        // الذهاب إلى المشاركين عبر أيقونة مملكتي
        await tester.tap(find.byKey(const Key('war_hub_kingdom_icon')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('kingdom_sub_groups_btn')));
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
