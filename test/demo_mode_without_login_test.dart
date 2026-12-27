import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/screens/demo_role_selector_screen.dart';
import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/auth/widgets/auth_gate.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_workspace_screen.dart';
import 'package:intiqam_flutter/coordinator/services/coordinator_army_repository.dart';
import 'package:intiqam_flutter/core/config/demo_mode_config.dart';
import 'package:intiqam_flutter/core/services/demo_data_seed_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/services/supabase_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/kingdom/screens/kingdom_owner_dashboard_screen.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SupabaseService.resetForTesting();
    await SupabaseAuthService().signOut();
  });

  tearDown(() {
    SessionLifecycleService.instance.cancelTimer();
  });

  group('Demo Mode Login, Interconnected Data & Real Auth Preservation', () {
    testWidgets(
      '1. Demo Mode renders login form + 5-role selector and never initializes Live Supabase',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: AuthGate(
                onToggleTheme: () {},
                isDarkMode: false,
                demoModeOverride: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DemoRoleSelectorScreen), findsOneWidget);
        expect(find.byKey(const Key('demo_login_form')), findsOneWidget);
        expect(find.byKey(const Key('demo_security_notice')), findsOneWidget);
        expect(find.byKey(const Key('demo_role_card_owner')), findsOneWidget);
        expect(
          find.byKey(const Key('demo_role_card_kingdom_owner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('demo_role_card_coordinator')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('demo_role_card_assistant')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('demo_role_card_player')), findsOneWidget);
        expect(SupabaseService.isInitialized, isFalse);
        expect(SupabaseService.client, isNull);
      },
    );

    testWidgets(
      '2. Demo Login authenticates all 5 demo accounts, rejects invalid credentials, and supports logout',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: AuthGate(
                onToggleTheme: () {},
                isDarkMode: false,
                demoModeOverride: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Invalid login shows inline error
        await tester.enterText(
          find.byKey(const Key('demo_login_email_field')),
          'wrong@demo.local',
        );
        await tester.enterText(
          find.byKey(const Key('demo_login_password_field')),
          'badpass',
        );
        await tester.tap(find.byKey(const Key('demo_login_submit_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('demo_login_error')), findsOneWidget);

        // Login with each of the 5 demo accounts
        for (final acc in DemoModeConfig.demoAccounts) {
          await tester.enterText(
            find.byKey(const Key('demo_login_email_field')),
            acc.email,
          );
          await tester.enterText(
            find.byKey(const Key('demo_login_password_field')),
            acc.password,
          );
          await tester.tap(find.byKey(const Key('demo_login_submit_btn')));
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('demo_mode_banner')), findsOneWidget);
          final kingdom = ActiveKingdomService.instance;
          expect(kingdom.isLoading, isFalse);
          if (acc.userId == 'demo_owner') {
            expect(kingdom.currentMembership, isNull);
          } else {
            expect(kingdom.activeKingdomNumber, DemoModeConfig.demoKingdomNumber);
            expect(kingdom.currentMembership?.userId, acc.userId);
            expect(kingdom.activeRole, acc.role);
          }
          expect(SupabaseService.isInitialized, isFalse);

          // Logout returns to login/role selector screen
          await tester.tap(find.byKey(const Key('demo_logout_btn')));
          await tester.pumpAndSettle();
          expect(find.byType(DemoRoleSelectorScreen), findsOneWidget);
        }
      },
    );

    testWidgets(
      '3. Selecting each of the 5 roles opens its original screen and allows switching & returning',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: AuthGate(
                onToggleTheme: () {},
                isDarkMode: false,
                demoModeOverride: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) Owner
        await tester.ensureVisible(
          find.byKey(const Key('demo_role_card_owner')),
        );
        await tester.tap(find.byKey(const Key('demo_role_card_owner')));
        await tester.pumpAndSettle();
        expect(find.byType(OwnerDashboardScreen), findsOneWidget);
        expect(find.byKey(const Key('demo_mode_banner')), findsOneWidget);

        // Return to role selector
        await tester.tap(find.byKey(const Key('demo_back_to_roles_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(DemoRoleSelectorScreen), findsOneWidget);

        // 2) Kingdom Owner
        await tester.ensureVisible(
          find.byKey(const Key('demo_role_card_kingdom_owner')),
        );
        await tester.tap(find.byKey(const Key('demo_role_card_kingdom_owner')));
        await tester.pumpAndSettle();
        expect(find.byType(KingdomOwnerDashboardScreen), findsOneWidget);

        // Switch directly via role switcher to Coordinator
        await tester.tap(find.byKey(const Key('demo_role_switcher')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Coordinator (المنسق)'));
        await tester.pumpAndSettle();
        expect(find.byType(CoordinatorWorkspaceScreen), findsOneWidget);

        // Switch to Assistant Coordinator
        await tester.tap(find.byKey(const Key('demo_role_switcher')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Assistant Coordinator (مساعد المنسق)'));
        await tester.pumpAndSettle();
        expect(find.byType(AssistantWarMatrixScreen), findsOneWidget);

        // Switch to Player
        await tester.tap(find.byKey(const Key('demo_role_switcher')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Player (اللاعب)'));
        await tester.pumpAndSettle();
        expect(find.byType(MainNavigationShell), findsOneWidget);
        expect(SupabaseService.client, isNull);
      },
    );

    test(
      '4. Interconnected demo dataset seeds & resets cleanly without deleting real user data',
      () async {
        SharedPreferences.setMockInitialValues({
          'intiqam_usr_real_user_k1205_player_profile_v1': '{"id":"real"}',
        });

        await DemoDataSeedService.ensureSeeded();

        final profileRepo = LocalPlayerProfileRepository(
          scopedUserId: 'demo_player',
        );
        final profile = await profileRepo.getProfile(
          userId: 'demo_player',
          kingdomNumber: DemoModeConfig.demoKingdomNumber,
        );
        expect(profile.playerUid, 'DEMO-1001');
        expect(profile.isInitialized, isTrue);

        final armyRepo = LocalCoordinatorArmyRepository(
          scopedUserId: 'demo_coordinator',
        );
        final armyRecords = await armyRepo.getAllRecords(
          userId: 'demo_coordinator',
          kingdomNumber: DemoModeConfig.demoKingdomNumber,
        );
        expect(armyRecords.length, greaterThanOrEqualTo(3));

        final warRepo = LocalWarRepository(scopedUserId: 'demo_coordinator');
        final wars = await warRepo.getWars(
          userId: 'demo_coordinator',
          kingdomNumber: DemoModeConfig.demoKingdomNumber,
        );
        expect(wars.any((w) => w.id == DemoDataSeedService.demoWarId), isTrue);

        // Reset demo data and verify real user key is untouched
        await DemoDataSeedService.resetDemoData();
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('intiqam_usr_real_user_k1205_player_profile_v1'),
          '{"id":"real"}',
        );
      },
    );

    testWidgets(
      '5. DemoRoleSelectorScreen renders cleanly on Mobile (360x800) and Desktop (1280x800) in RTL',
      (tester) async {
        for (final size in const [Size(360, 800), Size(1280, 800)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          await tester.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: DemoRoleSelectorScreen(
                  onSelectRole: (_) {},
                  onToggleTheme: () {},
                  isDarkMode: false,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      '6. Disabling Demo Mode restores real SupabaseAuthScreen flow',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: AuthGate(
                onToggleTheme: () {},
                isDarkMode: false,
                demoModeOverride: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SupabaseAuthScreen), findsOneWidget);
        expect(find.byType(DemoRoleSelectorScreen), findsNothing);
      },
    );
  });
}
