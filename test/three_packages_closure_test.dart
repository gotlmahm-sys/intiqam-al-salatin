import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Three Packages Closure Verification', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Package 2: UnifiedFeatureService.allSpecs exposes all registered specs', () {
      final svc = UnifiedFeatureService.instance;
      expect(svc.allSpecs.length, greaterThanOrEqualTo(UnifiedFeatureService.defaultSpecs.length));
    });

    testWidgets('Package 1: Specialized Traits, Rallies/Supers, and Energy/XP tiles appear in Categories', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = LocalPlayerProfileRepository();
      await repo.saveProfile(
        PlayerProfile.empty(id: 'p_spec', kingdomNumber: 1205).copyWith(
          castleName: 'قلعة التخصص',
          princeLevel: 85,
          isInitialized: true,
        ),
        kingdomNumber: 1205,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PlayerProfileScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('الفئات'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cat_traits_tile')), findsOneWidget);
      expect(find.byKey(const Key('cat_rallies_supers_tile')), findsOneWidget);
      expect(find.byKey(const Key('cat_energy_xp_tile')), findsOneWidget);
    });

    testWidgets('Package 3: WarManagementScreen loads cleanly', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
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
              isDarkMode: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WarManagementScreen), findsOneWidget);
    });
  });
}
