import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/models/player_profile_preferences.dart';
import 'package:intiqam_flutter/profile/services/player_profile_preferences_service.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/profile/widgets/player_resources_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FIX-01 Regression: Castle Data Integrity (G3)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('CoordinatorLevelBounds defaults match master spec (castle 30, prince 110)', () {
      const bounds = CoordinatorLevelBounds();
      expect(bounds.maxCastleLevel, equals(30));
      expect(bounds.maxPrestigeLevel, equals(10));
      expect(bounds.maxGloryLevel, equals(70));
      expect(bounds.maxPrinceLevel, equals(110));
    });

    testWidgets(
      'Editing castleName alone preserves princeLevel=85 and all other fields',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final initial = PlayerProfile.empty(
          id: 'p_g3',
          kingdomNumber: 9901,
        ).copyWith(
          castleName: 'DEMO-1001',
          playerUid: '1001001',
          castleLevel: 28,
          gloryLevel: 65,
          princeLevel: 85,
          combatPower: 123456789,
          oldMonsterLevel: 200,
          newMonsterLevel: 250,
          oldTitanLevel: 150,
          newTitanLevel: 220,
          infantryAttributeAttack: 3,
          archersAttributeAttack: 4,
          cavalryAttributeAttack: 2,
          isInitialized: true,
        );

        PlayerProfile? saved;
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PlayerCastleSection(
                  profile: initial,
                  onSave: (p) => saved = p,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Enter edit mode
        await tester.tap(find.text('تعديل'));
        await tester.pumpAndSettle();

        // Edit ONLY castleName
        final nameField = find.widgetWithText(TextFormField, 'DEMO-1001');
        expect(nameField, findsOneWidget);
        await tester.enterText(nameField, 'AuditCastle');
        await tester.pumpAndSettle();

        // Save
        await tester.tap(find.text('حفظ').first);
        await tester.pumpAndSettle();

        expect(saved, isNotNull);
        expect(saved!.castleName, equals('AuditCastle'));
        expect(saved!.princeLevel, equals(85));
        expect(saved!.castleLevel, equals(28));
        expect(saved!.gloryLevel, equals(65));
        expect(saved!.combatPower, equals(123456789));
        expect(saved!.oldMonsterLevel, equals(200));
        expect(saved!.newMonsterLevel, equals(250));
        expect(saved!.oldTitanLevel, equals(150));
        expect(saved!.newTitanLevel, equals(220));
        expect(saved!.infantryAttributeAttack, equals(3));
        expect(saved!.archersAttributeAttack, equals(4));
        expect(saved!.cavalryAttributeAttack, equals(2));
      },
    );

    testWidgets(
      'Saved value above lowered coordinator bound is NOT silently clamped when editing another field',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = LocalPlayerProfileRepository();
        await repo.saveLevelBounds(
          const CoordinatorLevelBounds(maxPrinceLevel: 60),
        );

        final initial = PlayerProfile.empty(
          id: 'p_g3_bound',
          kingdomNumber: 9901,
        ).copyWith(
          castleName: 'DEMO-1001',
          castleLevel: 25,
          gloryLevel: 50,
          princeLevel: 85,
          isInitialized: true,
        );

        PlayerProfile? saved;
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PlayerCastleSection(
                  profile: initial,
                  onSave: (p) => saved = p,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('تعديل'));
        await tester.pumpAndSettle();

        final nameField = find.widgetWithText(TextFormField, 'DEMO-1001');
        await tester.enterText(nameField, 'AuditCastle2');
        await tester.pumpAndSettle();

        await tester.tap(find.text('حفظ').first);
        await tester.pumpAndSettle();

        expect(saved, isNotNull);
        expect(saved!.castleName, equals('AuditCastle2'));
        expect(saved!.princeLevel, equals(85));
      },
    );
  });

  group('FIX-01 Regression: Resource History S1-01 (G2)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Legacy ResourceHistoryEntry without presence does not fabricate explicit zero', () {
      final legacy = ResourceHistoryEntry.fromMap({
        'id': 'legacy_1',
        'recorded_at_utc': '2026-12-20T00:00:00.000Z',
        'is_war_measurement': false,
        'total_available': 12345.0,
        'per_resource_values': {
          'meteor': {'direct': 12345.0, 'bag': 0.0},
          'antidote': {'direct': 0.0, 'bag': 0.0},
        },
      });

      expect(legacy.isDirectKnown('meteor'), isTrue);
      expect(legacy.isBagKnown('meteor'), isFalse);
      expect(legacy.isDirectKnown('antidote'), isFalse);
      expect(legacy.isBagKnown('antidote'), isFalse);
      expect(legacy.isTotalKnown('antidote'), isFalse);
      expect(legacy.isTotalKnown('meteor'), isTrue);
    });

    testWidgets(
      'All 5 S1-01 cases preserve presence/absence in storage and history details',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var currentProfile = PlayerProfile.empty(
          id: 'p_g2',
          kingdomNumber: 9901,
        ).copyWith(isInitialized: true);

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) {
                    return PlayerResourcesSection(
                      profile: currentProfile,
                      onSave: (inv) async {
                        setState(() {
                          currentProfile = currentProfile.copyWith(
                            resources: inv,
                          );
                        });
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Case 1: wheat direct empty, bag 0
        // Case 2: wood direct 0, bag empty
        // Case 3: iron both empty
        // Case 4: silver both explicit 0
        // Case 5: meteor direct 12345, bag 1000
        await tester.enterText(
          find.byKey(const Key('res_bag_wheat')),
          '0',
        );
        await tester.enterText(
          find.byKey(const Key('res_direct_wood')),
          '0',
        );
        await tester.enterText(
          find.byKey(const Key('res_direct_silver')),
          '0',
        );
        await tester.enterText(
          find.byKey(const Key('res_bag_silver')),
          '0',
        );
        await tester.enterText(
          find.byKey(const Key('res_direct_meteor')),
          '12345',
        );
        await tester.enterText(
          find.byKey(const Key('res_bag_meteor')),
          '1000',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('حفظ الموارد'));
        await tester.tap(find.text('حفظ الموارد'));
        await tester.pumpAndSettle();

        // Verify stored ResourceBalance flags
        expect(currentProfile.resources.wheat.directSet, isFalse);
        expect(currentProfile.resources.wheat.bagSet, isTrue);
        expect(currentProfile.resources.wheat.bag, equals(0.0));

        expect(currentProfile.resources.wood.directSet, isTrue);
        expect(currentProfile.resources.wood.direct, equals(0.0));
        expect(currentProfile.resources.wood.bagSet, isFalse);

        expect(currentProfile.resources.iron.directSet, isFalse);
        expect(currentProfile.resources.iron.bagSet, isFalse);

        expect(currentProfile.resources.silver.directSet, isTrue);
        expect(currentProfile.resources.silver.bagSet, isTrue);

        expect(currentProfile.resources.meteor.direct, equals(12345.0));
        expect(currentProfile.resources.meteor.bag, equals(1000.0));

        // Verify history entry presence
        final prefsSvc = PlayerProfilePreferencesService.instance;
        final history = await prefsSvc.getResourceHistory();
        expect(history, isNotEmpty);
        final latest = history.first;

        // Case 1: wheat
        expect(latest.isDirectKnown('wheat'), isFalse);
        expect(latest.isBagKnown('wheat'), isTrue);
        expect(latest.isTotalKnown('wheat'), isTrue);

        // Case 2: wood
        expect(latest.isDirectKnown('wood'), isTrue);
        expect(latest.isBagKnown('wood'), isFalse);
        expect(latest.isTotalKnown('wood'), isTrue);

        // Case 3: iron (and crystal, antidote)
        expect(latest.isDirectKnown('iron'), isFalse);
        expect(latest.isBagKnown('iron'), isFalse);
        expect(latest.isTotalKnown('iron'), isFalse);
        expect(latest.isDirectKnown('antidote'), isFalse);
        expect(latest.isBagKnown('antidote'), isFalse);
        expect(latest.isTotalKnown('antidote'), isFalse);

        // Case 4: silver
        expect(latest.isDirectKnown('silver'), isTrue);
        expect(latest.isBagKnown('silver'), isTrue);
        expect(latest.isTotalKnown('silver'), isTrue);

        // Case 5: edit meteor direct only -> 23456
        await tester.enterText(
          find.byKey(const Key('res_direct_meteor')),
          '23456',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('حفظ الموارد'));
        await tester.tap(find.text('حفظ الموارد'));
        await tester.pumpAndSettle();

        expect(currentProfile.resources.meteor.direct, equals(23456.0));
        expect(currentProfile.resources.meteor.bag, equals(1000.0));
        expect(currentProfile.resources.antidote.directSet, isFalse);
        expect(currentProfile.resources.antidote.bagSet, isFalse);
      },
    );
  });
}
