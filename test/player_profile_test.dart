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

        final retrieved = await repo.getProfile();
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

        // التحقق من ظهور رأس الملف وعناصر القلعة
        expect(find.text('بيانات القلعة والمملكة والمنسق'), findsOneWidget);
        expect(find.text('اسم القلعة'), findsOneWidget);

        // التبديل إلى قسم الموارد
        final resourcesTab = find.text('الموارد');
        expect(resourcesTab, findsOneWidget);
        await tester.tap(resourcesTab);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'أرصدة الموارد السبعة (الشريط العلوي، الحقيبة، والمتاح الفعلي)',
          ),
          findsOneWidget,
        );
        expect(find.text('القمح'), findsOneWidget);
        expect(find.text('الفضة'), findsOneWidget);

        // التبديل إلى قسم التسريعات
        final speedupsTab = find.text('التسريعات');
        expect(speedupsTab, findsOneWidget);
        await tester.tap(speedupsTab);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'مخزون فئات التسريع المعتمدة (الحر، التدريب، العلاج، وصناديق 2س)',
          ),
          findsOneWidget,
        );
        expect(find.text('صناديق 2س'), findsOneWidget);

        // التبديل إلى قسم الجيش
        final troopsTab = find.text('الجيش');
        expect(troopsTab, findsOneWidget);
        await tester.tap(troopsTab);
        await tester.pumpAndSettle();

        expect(find.text('جدول الجيش الفعلي للقلعة'), findsOneWidget);
        expect(find.textContaining('مشاة'), findsWidgets);
        expect(find.textContaining('فرسان'), findsWidgets);
      },
    );

    testWidgets(
      '6. PlayerProfileScreen edits castle general info and persists changes',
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

        // Enter new castle name and UID
        final nameInput = find.byKey(const Key('profile_castle_name_input'));
        expect(nameInput, findsOneWidget);
        await tester.enterText(nameInput, 'قلعة السلطان الغازي');

        final uidInput = find.byKey(const Key('profile_uid_input'));
        expect(uidInput, findsOneWidget);
        await tester.enterText(uidInput, 'UID_998877');

        // Tap save
        final saveBtn = find.byKey(const Key('profile_save_btn'));
        expect(saveBtn, findsOneWidget);
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('تم حفظ بيانات القلعة والمملكة بنجاح.'),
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
      '8. PlayerProfileScreen renders castle privacy toggle (REQ-42) and persists toggle changes',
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

        // 1. مفتاح الخصوصية ظاهر في قسم بيانات القلعة
        final privacySwitchFinder = find.byKey(
          const Key('castle_privacy_switch'),
        );
        expect(privacySwitchFinder, findsOneWidget);
        expect(
          find.textContaining('خصوصية القلعة والمخزون (REQ-42)'),
          findsOneWidget,
        );

        // الحالة الافتراضية مفعلة
        Switch switchWidget = tester.widget<Switch>(privacySwitchFinder);
        expect(switchWidget.value, isTrue);
        expect(
          find.textContaining('الخصوصية مفعلة: تُحجب بيانات القلعة والمخزون'),
          findsOneWidget,
        );

        // 2. النقر لتعطيل الخصوصية
        await tester.ensureVisible(privacySwitchFinder);
        await tester.pumpAndSettle();
        await tester.tap(privacySwitchFinder);
        await tester.pumpAndSettle();

        switchWidget = tester.widget<Switch>(privacySwitchFinder);
        expect(switchWidget.value, isFalse);
        expect(
          find.textContaining('الخصوصية معطلة: يُسمح لمنسق المملكة بالاطلاع'),
          findsOneWidget,
        );

        // 3. إدخال اسم القلعة وتأكيد الحفظ والتحقق من التخزين
        final nameInput = find.byKey(const Key('profile_castle_name_input'));
        await tester.ensureVisible(nameInput);
        await tester.enterText(nameInput, 'قلعة الاختبار');
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('profile_save_btn'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        final repo = LocalPlayerProfileRepository();
        final saved = await repo.getProfile();
        expect(saved.isPrivacyEnabled, isFalse);
      },
    );
  });
}
