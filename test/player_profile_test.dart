import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase B: Player Profile & Castle Inventory Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      '1. ResourceBalance and CastleResourceInventory total calculations',
      () {
        const balance = ResourceBalance(
          direct: 500000,
          bag: 1200000,
          boxes: 300000,
        );
        expect(balance.total, 2000000);

        const inventory = CastleResourceInventory(
          wheat: balance,
          wood: ResourceBalance(direct: 100000, bag: 200000, boxes: 50000),
        );

        final map = inventory.toMap();
        final restored = CastleResourceInventory.fromMap(map);

        expect(restored.wheat.total, 2000000);
        expect(restored.wood.total, 350000);
        expect(restored.iron.total, 0.0);
      },
    );

    test('2. CastleSpeedupInventory calculates accurate minutes and hours', () {
      const speedups = CastleSpeedupInventory(
        m1: 60, // 60 min = 1h
        m5: 12, // 60 min = 1h
        m15: 4, // 60 min = 1h
        m30: 2, // 60 min = 1h
        h1: 5, // 300 min = 5h
        h2: 2, // 240 min = 4h
        h8: 1, // 480 min = 8h
        h12: 1, // 720 min = 12h
        h24: 1, // 1440 min = 24h
        boxes2h: 10, // 1200 min = 20h
      );

      // total hours: 1 + 1 + 1 + 1 + 5 + 4 + 8 + 12 + 24 + 20 = 77 hours
      expect(speedups.totalHours, 77.0);
      expect(speedups.totalMinutes, 77 * 60);

      final map = speedups.toMap();
      final restored = CastleSpeedupInventory.fromMap(map);
      expect(restored.totalHours, 77.0);
    });

    test(
      '3. CastleTroopInventory aggregates army counts by kind and total',
      () {
        const troops = CastleTroopInventory(
          infantryByTier: {'gilded': 5000, 'tier10': 20000},
          archersByTier: {'armored': 8000, 'tier10': 15000},
          cavalryByTier: {'super12': 10000},
          chariotsByTier: {'super11': 4000},
        );

        expect(troops.totalInfantry, 25000);
        expect(troops.totalArchers, 23000);
        expect(troops.totalCavalry, 10000);
        expect(troops.totalChariots, 4000);
        expect(troops.totalTroops, 62000);

        final map = troops.toMap();
        final restored = CastleTroopInventory.fromMap(map);
        expect(restored.totalTroops, 62000);
        expect(restored.infantryByTier['gilded'], 5000);
      },
    );

    test(
      '4. LocalPlayerProfileRepository saves and retrieves profile persistence',
      () async {
        final repo = LocalPlayerProfileRepository();
        final initial = await repo.getProfile();
        expect(initial.castleName, isEmpty);
        expect(initial.isInitialized, isFalse);

        final updated = initial.copyWith(
          castleName: 'صقر قريش',
          kingdomNumber: 777,
          allianceTag: 'LEGEND',
          castleLevel: 35,
          combatPower: 85000000,
        );

        await repo.saveProfile(updated);

        final retrieved = await repo.getProfile(kingdomNumber: 777);
        expect(retrieved.castleName, 'صقر قريش');
        expect(retrieved.kingdomNumber, 777);
        expect(retrieved.allianceTag, 'LEGEND');
        expect(retrieved.castleLevel, 35);
        expect(retrieved.combatPower, 85000000);
      },
    );

    testWidgets(
      '5. PlayerProfileScreen renders and switches inventory sections',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: PlayerProfileScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور الأقسام الأربعة فقط في رأس شاشة بيانات اللاعب
        expect(find.byKey(const Key('profile_tab_castle')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_resources')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_speedups')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_army')), findsOneWidget);
        expect(find.text('اسم القلعة'), findsOneWidget);

        // التبديل إلى قسم الموارد
        await tester.tap(find.byKey(const Key('profile_tab_resources')));
        await tester.pumpAndSettle();

        expect(find.text('القمح'), findsWidgets);
        expect(find.text('فضة'), findsWidgets);

        // التبديل إلى قسم التسريعات
        await tester.tap(find.byKey(const Key('profile_tab_speedups')));
        await tester.pumpAndSettle();

        expect(find.text('التسريعات الحرة'), findsWidgets);
        expect(find.text('صناديق الساعتين'), findsWidgets);

        // التبديل إلى قسم الجيش
        await tester.tap(find.byKey(const Key('profile_tab_army')));
        await tester.pumpAndSettle();

        expect(find.textContaining('مشاة'), findsWidgets);
        expect(find.textContaining('فرسان'), findsWidgets);
      },
    );

    testWidgets(
      '6. PlayerProfileScreen edits castle general info and persists changes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerProfileScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        // Enter new castle name and UID
        final nameInput = find.byKey(const Key('castle_name_field'));
        expect(nameInput, findsOneWidget);
        await tester.enterText(nameInput, 'قلعة السلطان الغازي');

        final uidInput = find.byKey(const Key('castle_uid_field'));
        expect(uidInput, findsOneWidget);
        await tester.enterText(uidInput, 'UID_998877');

        // Tap save
        final saveBtn = find.byKey(const Key('castle_top_save_btn'));
        expect(saveBtn, findsOneWidget);
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'تم حفظ بيانات القلعة محلياً فقط (المزامنة السحابية غير مفعلة).',
          ),
          findsOneWidget,
        );

        // Verify persisted in repository
        final repo = LocalPlayerProfileRepository();
        final saved = await repo.getProfile();
        expect(saved.castleName, 'قلعة السلطان الغازي');
        expect(saved.playerUid, 'UID_998877');
      },
    );

    test('7. PlayerProfile defaults isPrivacyEnabled to true and preserves it in toMap/fromMap/copyWith (REQ-42)', () {
      final profile = PlayerProfile(id: 'test_p1', updatedAt: DateTime.now());
      // الافتراضي الصارم هو true لحماية خصوصية بيانات اللاعب ومخزونه
      expect(profile.isPrivacyEnabled, isTrue);

      final mapped = profile.toMap();
      expect(mapped['is_privacy_enabled'], isTrue);

      // إلغاء الخصوصية عبر copyWith
      final toggled = profile.copyWith(isPrivacyEnabled: false);
      expect(toggled.isPrivacyEnabled, isFalse);
      expect(toggled.toMap()['is_privacy_enabled'], isFalse);

      // الاستعادة من الخريطة
      final restored = PlayerProfile.fromMap(toggled.toMap());
      expect(restored.isPrivacyEnabled, isFalse);

      final restoredDefault = PlayerProfile.fromMap({'id': 'empty_test'});
      expect(restoredDefault.isPrivacyEnabled, isTrue);
    });

    testWidgets(
      '8. PlayerProfileScreen keeps header clean with only 4 sections and zero duplicate privacy/logout controls',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerProfileScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('profile_tab_castle')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_resources')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_speedups')), findsOneWidget);
        expect(find.byKey(const Key('profile_tab_army')), findsOneWidget);
        expect(find.byKey(const Key('profile_top_logout_btn')), findsNothing);
        expect(find.byKey(const Key('castle_privacy_switch')), findsNothing);
      },
    );
  });
}
