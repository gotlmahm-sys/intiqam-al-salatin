import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/models/coordinator_army_models.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_army_screen.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('REQ-44: UI to Cloud Sync Integration Tests', () {
    testWidgets(
      '1. PlayerProfileScreen renders sync button and triggers sync feedback',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final profileRepo = LocalPlayerProfileRepository();
        final syncService = CloudDataSyncService(profileRepo: profileRepo);

        await profileRepo.saveProfile(
          PlayerProfile.empty(
            id: 'test_prof',
            kingdomNumber: 1205,
          ).copyWith(playerName: 'فارس المجد', playerUid: '112233'),
        );
        await syncService.setCloudSyncEnabled(true);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: profileRepo,
                syncService: syncService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final syncBtn = find.byKey(const Key('sync_player_profile_btn'));
        expect(syncBtn, findsOneWidget);

        await tester.tap(syncBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.textContaining('تم الحفظ محلياً'), findsOneWidget);
      },
    );

    testWidgets(
      '2. CoordinatorArmyScreen renders sync button and triggers army sync feedback',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final armyRepo = LocalCoordinatorArmyRepository();
        await armyRepo.saveNewRecord(
          CoordinatorArmyRecord(
            id: 'rec_test_1',
            playerUid: 'uid_101',
            castleName: 'قلعة الصقر',
            kingdomNumber: 750,
            allianceTag: 'VIP',
            combatPower: 50000000,
            troops: const CastleTroopInventory(),
            recordedAt: DateTime.now(),
          ),
        );

        final syncService = CloudDataSyncService(armyRepo: armyRepo);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: CoordinatorArmyScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: armyRepo,
                syncService: syncService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final syncBtn = find.byKey(const Key('coordinator_cloud_sync_btn'));
        expect(syncBtn, findsOneWidget);

        await tester.tap(syncBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.textContaining('سجلاً محلياً'), findsOneWidget);
      },
    );

    testWidgets(
      '3. WarManagementScreen renders sync button and triggers wars sync feedback',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final warRepo = LocalWarRepository();
        await warRepo.saveWar(
          WarEntity(
            id: 'war_sync_test_100',
            title: 'معركة التحرير',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 12,
            updateCount: 3,
            graceMinutes: 10,
            entryMode: EntryMode.duringInterval,
            coordinatorInstructions: 'الالتزام التام',
          ),
        );

        final syncService = CloudDataSyncService(warRepo: warRepo);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
                repository: warRepo,
                syncService: syncService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final syncBtn = find.byKey(const Key('war_cloud_sync_button'));
        expect(syncBtn, findsOneWidget);

        await tester.tap(syncBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.textContaining('1 معركة محلياً'), findsOneWidget);
      },
    );
  });

  group('REQ-47: War Attachments UI & 5MB Limit Validation Tests', () {
    testWidgets(
      '1. WarManagementScreen renders attachments card and shows empty state',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final warRepo = LocalWarRepository();
        await warRepo.saveWar(
          WarEntity(
            id: 'war_att_1',
            title: 'معركة المرفقات',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 6,
            updateCount: 2,
            graceMinutes: 10,
            entryMode: EntryMode.duringInterval,
            coordinatorInstructions: 'رفع تقارير القصر',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
                repository: warRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('war_attachments_card')), findsOneWidget);
        expect(
          find.textContaining('مرفقات وتقارير المعركة (0)'),
          findsOneWidget,
        );
        expect(find.textContaining('لا توجد مرفقات مسجلة'), findsOneWidget);
        expect(find.byKey(const Key('upload_attachment_btn')), findsOneWidget);
      },
    );

    testWidgets(
      '2. Upload dialog strictly rejects files exceeding 5MB (5120 KB)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final warRepo = LocalWarRepository();
        await warRepo.saveWar(
          WarEntity(
            id: 'war_att_2',
            title: 'معركة فحص الحجم',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 6,
            updateCount: 2,
            graceMinutes: 10,
            entryMode: EntryMode.duringInterval,
            coordinatorInstructions: 'فحص الحجم',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
                repository: warRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open dialog
        await tester.tap(find.byKey(const Key('upload_attachment_btn')));
        await tester.pumpAndSettle();

        expect(find.text('رفع تقرير / مرفق المعركة'), findsOneWidget);

        // Enter size > 5MB = 6000 KB (approx 6MB)
        final sizeInput = find.byKey(const Key('attachment_size_kb_input'));
        await tester.enterText(sizeInput, '6000');
        await tester.pumpAndSettle();

        // Tap confirm
        await tester.tap(
          find.byKey(const Key('confirm_upload_attachment_btn')),
        );
        await tester.pumpAndSettle();

        // Verify rejection error message is shown
        expect(
          find.textContaining('يتجاوز الحد الأقصى المسموح به (5 ميجابايت)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '3. Upload dialog accepts valid file (<= 5MB) and displays it in list',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final warRepo = LocalWarRepository();
        await warRepo.saveWar(
          WarEntity(
            id: 'war_att_3',
            title: 'معركة الحفظ الناجح',
            warType: WarType.speedupsOnly,
            status: WarStatus.active,
            startTime: DateTime.now(),
            durationHours: 6,
            updateCount: 2,
            graceMinutes: 10,
            entryMode: EntryMode.duringInterval,
            coordinatorInstructions: 'حفظ المرفق',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
                repository: warRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open dialog
        await tester.tap(find.byKey(const Key('upload_attachment_btn')));
        await tester.pumpAndSettle();

        // Set valid filename and size = 500 KB
        await tester.enterText(
          find.byKey(const Key('attachment_filename_input')),
          'palace_victory_report.png',
        );
        await tester.enterText(
          find.byKey(const Key('attachment_size_kb_input')),
          '500',
        );
        await tester.pumpAndSettle();

        // Tap confirm
        await tester.tap(
          find.byKey(const Key('confirm_upload_attachment_btn')),
        );
        await tester.pumpAndSettle();

        // Dialog closed and attachment appears in list
        expect(find.text('رفع تقرير / مرفق المعركة'), findsNothing);
        expect(
          find.textContaining('مرفقات وتقارير المعركة (1)'),
          findsOneWidget,
        );
        expect(find.text('palace_victory_report.png'), findsOneWidget);
        expect(find.textContaining('500.0 KB'), findsOneWidget);
      },
    );
  });
}
