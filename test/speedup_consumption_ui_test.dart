import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/speedup_consumption_record.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/speedup_consumption_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'user_speedup_ui_test',
        email: 'speedup@test.com',
        accountStatus: AccountStatus.active,
        rawRoles: ['player'],
        primaryRole: AppRole.player,
        isOwner: false,
      ),
    );
  });

  group('Speedups Section & History Tests in Player Profile', () {
    testWidgets(
      '1. Defaults to universal speedups, hides allocator, and shows single field for 2h boxes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: false,
                repository: LocalPlayerProfileRepository(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('profile_tab_speedups')));
        await tester.pumpAndSettle();

        expect(find.text('موزع التسريعات'), findsNothing);
        expect(find.byKey(const Key('speedup_tier_universal_m1')), findsOneWidget);
        expect(find.byKey(const Key('speedup_tier_universal_h24')), findsOneWidget);

        // Switch to 2h boxes -> only single field, no tier table
        await tester.tap(find.byKey(const Key('speedup_type_boxes2h')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('speedup_boxes2h_field')), findsOneWidget);
        expect(find.byKey(const Key('speedup_tier_universal_m1')), findsNothing);
      },
    );

    testWidgets(
      '2. Hiding 24h (1D) tier hides it from UI without deleting chronological history',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: false,
                repository: LocalPlayerProfileRepository(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('profile_tab_speedups')));
        await tester.pumpAndSettle();

        final h24Field = find.byKey(const Key('speedup_tier_universal_h24'));
        await tester.ensureVisible(h24Field);
        await tester.enterText(h24Field, '2');
        await tester.pumpAndSettle();
        if (find.byKey(const Key('keyboard_accessory_done_btn')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const Key('keyboard_accessory_done_btn')));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.byKey(const Key('save_speedups_btn')));
        await tester.tap(find.byKey(const Key('save_speedups_btn')));
        await tester.pumpAndSettle();

        // Hide h24 (1D)
        await tester.ensureVisible(find.byKey(const Key('speedups_display_settings_btn')));
        await tester.tap(find.byKey(const Key('speedups_display_settings_btn')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('speedup_tier_toggle_h24')));
        await tester.tap(find.byKey(const Key('speedup_tier_toggle_h24')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('save_speedup_display_settings_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('speedup_tier_universal_h24')), findsNothing);

        // History still contains 48h record and opens Excel-style detail table
        await tester.ensureVisible(find.byKey(const Key('speedups_history_btn')));
        await tester.tap(find.byKey(const Key('speedups_history_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('ساعة'), findsWidgets);

        await tester.tap(find.textContaining('الإجمالي:').last);
        await tester.pumpAndSettle();
        expect(find.byType(DataTable), findsOneWidget);
      },
    );

    test('3. LocalSpeedupConsumptionRepository isolates users cleanly', () async {
      final repo = LocalSpeedupConsumptionRepository();
      await repo.addConsumptionRecord(
        SpeedupConsumptionRecord(
          id: 'r1',
          userId: 'user_a',
          kingdomNumber: 1205,
          speedupType: 'training',
          tierKey: 'h1',
          quantity: 12,
          battleTitle: 'معركة أ',
          timestamp: DateTime.now().toUtc(),
        ),
        userId: 'user_a',
        kingdomNumber: 1205,
      );
      final userARecords = await repo.getConsumptionRecords(
        userId: 'user_a',
        kingdomNumber: 1205,
      );
      final userBRecords = await repo.getConsumptionRecords(
        userId: 'user_b',
        kingdomNumber: 1205,
      );
      expect(userARecords.length, 1);
      expect(userBRecords, isEmpty);
    });
  });
}
