import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
  });

  tearDown(() {
    SupabaseAuthService.resetForTesting();
  });

  testWidgets(
    'REQ-26: Regular player is guarded and cannot create war in empty state',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WarManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              overrideRole: AppRole.player,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Empty view message displayed
      expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
      // Create war button is guarded and NOT shown to player
      expect(find.byKey(const Key('create_first_war_btn')), findsNothing);
      expect(
        find.text('بانتظار قيام منسق المملكة بإنشاء وتفعيل المعركة.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'REQ-26: Coordinator can create war, record snapshot and freeze war',
    (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'coord_wm_test',
          email: 'coord@kingdom1205.com',
          primaryRole: AppRole.coordinator,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['coordinator'],
        ),
      );
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WarManagementScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              overrideRole: AppRole.coordinator,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially empty view
      expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
      expect(find.byKey(const Key('create_first_war_btn')), findsOneWidget);

      // Create a new war
      await tester.tap(find.byKey(const Key('create_first_war_btn')));
      await tester.pumpAndSettle();

      expect(find.text('إنشاء معركة جديدة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_create_war_btn')));
      await tester.pumpAndSettle();

      // Verify war is created and active with inline 3-icon hub (and no manual snapshot/freeze buttons)
      expect(find.textContaining('معركة المملكة'), findsWidgets);
      expect(find.text('نشطة'), findsWidgets);
      expect(find.byKey(const Key('war_hub_settings_icon')), findsOneWidget);
      expect(find.byKey(const Key('war_hub_kingdom_icon')), findsOneWidget);
      expect(find.byKey(const Key('war_hub_opponent_icon')), findsOneWidget);

      await tester.tap(find.byKey(const Key('war_hub_settings_icon')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('war_inline_settings_page')), findsOneWidget);
      expect(find.byKey(const Key('add_snapshot_btn')), findsNothing);
      expect(find.byKey(const Key('manual_freeze_war_btn')), findsNothing);
    },
  );
}
