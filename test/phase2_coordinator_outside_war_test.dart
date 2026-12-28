import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/coordinator/widgets/coordinator_analytics_compare_panel.dart';
import 'package:intiqam_flutter/coordinator/widgets/coordinator_players_groups_panel.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 2: Coordinator Outside War Workspace', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      DynamicWarTablesService.instance.clearForTesting();
    });

    testWidgets('Players & Groups panel supports 300+ players, search by UID, and group creation', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final players = List.generate(
        310,
        (i) => (userId: 'uid_${1000 + i}', name: 'قلعة_${i + 1}'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: CoordinatorPlayersGroupsPanel(
                  coordinatorUserId: 'coord_1',
                  coordinatorRole: AppRole.coordinator,
                  kingdomNumber: 1205,
                  players: players,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('310 لاعب'), findsOneWidget);

      // Search by UID
      await tester.enterText(
        find.byKey(const Key('coord_players_search_field')),
        'uid_1299',
      );
      await tester.pumpAndSettle();
      expect(find.text('قلعة_300'), findsOneWidget);

      // Create group
      await tester.tap(find.byKey(const Key('coord_new_group_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('coord_group_name_field')),
        'النخبة',
      );
      await tester.tap(find.byKey(const Key('coord_group_save_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('النخبة'), findsWidgets);
    });

    testWidgets('Analytics & Compare panel switches between kingdom, group, and player scopes', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: CoordinatorAnalyticsComparePanel(
                  kingdomNumber: 1205,
                  players: [
                    (userId: 'p1', name: 'اللاعب الأول'),
                    (userId: 'p2', name: 'اللاعب الثاني'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('بيانات مؤكدة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('analytics_scope_player')));
      await tester.pumpAndSettle();
      expect(find.text('الفرق العددي: غير مدخل'), findsOneWidget);
    });
  });
}
