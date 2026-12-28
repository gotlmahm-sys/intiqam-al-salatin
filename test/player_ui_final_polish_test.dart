import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Player UI Final Polish (320, 375, 390, 430px)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    for (final width in [320.0, 375.0, 390.0, 430.0]) {
      testWidgets('HomeScreen & PlayerProfileScreen render cleanly at ${width.toInt()}px', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await LocalPlayerProfileRepository().saveProfile(
          PlayerProfile.empty(id: 'p_ux', kingdomNumber: 1205).copyWith(
            castleName: 'قلعة النصر',
            playerUid: '1002003',
            combatPower: 45000000,
            isInitialized: true,
          ),
          kingdomNumber: 1205,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: HomeScreen(onToggleTheme: () {}, isDarkMode: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('القوة'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerProfileScreen(onToggleTheme: () {}, isDarkMode: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('player_identity_strip')), findsOneWidget);

        await tester.tap(find.byKey(const Key('profile_tab_directory')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('player_categories_grid')), findsOneWidget);
      });
    }
  });
}
