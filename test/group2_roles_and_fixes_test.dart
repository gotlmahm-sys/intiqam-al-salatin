import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/screens/coordinator_workspace_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/kingdom/screens/kingdom_owner_dashboard_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/owner/widgets/owner_evolution_management_tab.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_inventory_catalog_card.dart';
import 'package:intiqam_flutter/profile/widgets/player_resources_section.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/theme.dart';

Widget _wrapRtl(Widget child) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Group 2: G1 Fixes, Roles, and Owner Evolution Management', () {
    test('G1-FIX-03: ResourceBalance distinguishes unentered vs explicit zero', () {
      const unentered = ResourceBalance();
      expect(unentered.directSet, isFalse);
      expect(unentered.bagSet, isFalse);

      const explicitZero = ResourceBalance(
        direct: 0,
        bag: 0,
        boxes: 500,
        directSet: true,
        bagSet: true,
        boxesSet: true,
      );
      final restored = ResourceBalance.fromMap(explicitZero.toMap());
      expect(restored.directSet, isTrue);
      expect(restored.bagSet, isTrue);
      expect(restored.boxesSet, isTrue);
      expect(restored.direct, 0.0);
      expect(restored.boxes, 500.0);
    });

    testWidgets(
      'G1-FIX-01..05: PlayerResourcesSection 4-col table, boxesStr != directPlusBag, القمح, explicit zero',
      (tester) async {
        final profile = PlayerProfile(
          id: 'p1',
          kingdomNumber: 9901,
          castleName: 'قلعة الاختبار',
          updatedAt: DateTime.utc(2026, 12, 26),
          resources: const CastleResourceInventory(
            wheat: ResourceBalance(
              direct: 1000,
              bag: 2000,
              boxes: 500,
              directSet: true,
              bagSet: true,
              boxesSet: true,
            ),
            wood: ResourceBalance(
              direct: 0,
              bag: 0,
              directSet: true,
              bagSet: false,
            ),
          ),
        );

        await tester.pumpWidget(
          _wrapRtl(
            Scaffold(
              body: PlayerResourcesSection(
                profile: profile,
                onSave: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('القمح'), findsWidgets);
        expect(find.text('قمحة'), findsNothing);
        expect(find.text('الشريط العلوي'), findsOneWidget);
        expect(find.text('الإجمالي'), findsOneWidget);

        // directPlusBag = 3,000 and withBoxes = 3,500 (not repeated!)
        expect(find.text('3,000'), findsWidgets);
        expect(find.text('3,500'), findsOneWidget);

        // Explicit zero for wood direct field is populated as '0', while unset bag is ''
        final woodDirectField = tester.widget<TextField>(
          find.descendant(
            of: find.byKey(const Key('res_direct_wood')),
            matching: find.byType(TextField),
          ),
        );
        final woodBagField = tester.widget<TextField>(
          find.descendant(
            of: find.byKey(const Key('res_bag_wood')),
            matching: find.byType(TextField),
          ),
        );
        expect(woodDirectField.controller?.text, '0');
        expect(woodBagField.controller?.text, '');
      },
    );

    testWidgets('G1-FIX-06: PlayerCastleSection has no duplicate PlayerInventoryCatalogCard', (tester) async {
      final profile = PlayerProfile(
        id: 'p1',
        kingdomNumber: 9901,
        castleName: 'قلعة الاختبار',
        updatedAt: DateTime.utc(2026, 12, 26),
      );
      await tester.pumpWidget(
        _wrapRtl(
          Scaffold(
            body: PlayerCastleSection(
              profile: profile,
              onSave: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PlayerInventoryCatalogCard), findsNothing);
    });

    testWidgets('OwnerEvolutionManagementTab creates draft and publishes version', (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'demo-owner',
          email: 'owner@demo.local',
          accountStatus: AccountStatus.active,
          rawRoles: ['owner'],
          primaryRole: AppRole.owner,
          isOwner: true,
        ),
      );
      final repo = LocalEvolutionTableRepository();
      await tester.pumpWidget(
        _wrapRtl(
          Scaffold(
            body: OwnerEvolutionManagementTab(repository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('جداول التطوير الرقمية وإصداراتها'), findsOneWidget);
      expect(find.byKey(const Key('owner_create_evo_table_btn')), findsOneWidget);

      final now = DateTime.now().toUtc();
      await repo.saveTable(
        EvolutionTable(
          id: 'test_tbl_g2',
          categoryId: 'titan_legacy',
          tableName: 'جدول اختبار G2',
          evolutionType: 'المارد',
          publisherName: 'خبير الاختبار',
          resources: const ['جمرة اللهب'],
          rows: const [
            EvolutionTableRow(level: 1, costs: {'جمرة اللهب': 10}),
          ],
          createdAt: now,
          updatedAt: now,
          ownerUserId: 'demo-owner',
        ),
      );
      final ver = await repo.publishTableVersion('test_tbl_g2', changelog: 'اختبار');
      expect(ver.versionNumber, 1);
    });

    for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
      testWidgets('Responsive check at ${width.toInt()}px for Coordinator & KingdomOwner', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'demo-coord',
            email: 'coordinator@demo.local',
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
            primaryRole: AppRole.coordinator,
            isOwner: false,
          ),
        );

        await tester.pumpWidget(
          _wrapRtl(
            CoordinatorWorkspaceScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          _wrapRtl(
            KingdomOwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideKingdomNumber: 9901,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          _wrapRtl(
            OwnerDashboardScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.owner,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
