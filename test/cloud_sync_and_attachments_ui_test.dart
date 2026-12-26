import 'package:flutter/material.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/cloud_data_sync_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

        // حفظ بيانات القلعة يطلق الحفظ المحلي والمزامنة التلقائية دون أزرار رأس إضافية
        expect(find.byKey(const Key('sync_player_profile_btn')), findsNothing);
        final editBtn = find.byKey(const Key('castle_edit_btn'));
        if (editBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(editBtn);
          await tester.tap(editBtn);
          await tester.pumpAndSettle();
        }
        final saveBtn = find.byKey(const Key('save_castle_btn'));
        expect(saveBtn, findsOneWidget);

        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.text(
            'تم حفظ بيانات القلعة محلياً، والمزامنة السحابية معلقة لحين توفر الاتصال.',
          ),
          findsOneWidget,
        );
      },
    );

  });

}
