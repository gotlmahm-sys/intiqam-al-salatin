import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/profile/models/player_inventory_catalog.dart';
import 'package:intiqam_flutter/profile/widgets/player_inventory_catalog_card.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService().setSessionForTesting(
      const UserSessionState(
        userId: 'coord-ux-test',
        email: 'coordux@intiqam.app',
        displayName: 'منسق UX',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    await ActiveKingdomService.instance.setActiveKingdomForTesting(
      1205,
      role: AppRole.coordinator,
    );
  });

  group('MVP UX: Coordinator Search/Filter/Sticky Column & Player Catalog Filter', () {
    testWidgets('1. PlayerInventoryCatalogCard filters 22 categories by search & group', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: PlayerInventoryCatalogCard(
                  catalog: const PlayerInventoryCatalog(),
                  onSaveCatalog: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الحقيبة ومواد التطوير (22 فئة)'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inv_catalog_search_field')), findsOneWidget);
      expect(find.byKey(const Key('inv_cat_prison_keys')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('inv_catalog_search_field')),
        'السجن',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('inv_cat_prison_keys')), findsOneWidget);
      expect(find.byKey(const Key('inv_cat_stamina_tiers')), findsNothing);
    });

    testWidgets('2. WarManagementScreen filters participants and renders sticky desktop grid', (tester) async {
      final repo = LocalWarRepository();
      final now = DateTime.now().toUtc();
      final war = WarEntity(
        id: 'war_ux_1',
        title: 'حرب البحث والتثبيت',
        warType: WarType.values.first,
        status: WarStatus.active,
        startTime: now.subtract(const Duration(hours: 1)),
        durationHours: 8,
        opponentKingdomNumber: 999,
        kingdomNumber: 1205,
        createdAt: now,
        updatedAt: now,
      );
      await repo.saveWar(war);
      await repo.saveInterval(
        WarInterval(
          id: 'itv_ux_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 30)),
          closeTime: now.add(const Duration(minutes: 30)),
          graceCloseTime: now.add(const Duration(minutes: 45)),
        ),
      );
      await repo.saveParticipant(
        WarParticipant(
          id: 'p_1',
          warId: war.id,
          playerId: 'u_alpha',
          playerName: 'أحمد الصقر',
        ),
      );
      await repo.saveParticipant(
        WarParticipant(
          id: 'p_2',
          warId: war.id,
          playerId: 'u_beta',
          playerName: 'خالد النمر',
        ),
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WarManagementScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.coordinator,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('war_hub_kingdom_icon')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kingdom_sub_entries_grid_btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('war_entries_search_field')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_desktop_entries_grid_1')), findsOneWidget);
      expect(find.text('أحمد الصقر'), findsOneWidget);
      expect(find.text('خالد النمر'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('war_entries_search_field')),
        'الصقر',
      );
      await tester.pumpAndSettle();

      expect(find.text('أحمد الصقر'), findsOneWidget);
      expect(find.text('خالد النمر'), findsNothing);
    });
  });
}
