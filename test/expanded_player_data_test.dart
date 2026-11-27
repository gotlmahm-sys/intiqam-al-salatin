import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 2: Expanded Player Data Tests (Cards, Seals, Heroes, Titan, Peace Shield)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('1. PlayerProfile serialization, deserialization, and copyWith with expanded fields', () {
      final nowUtc = DateTime.now().toUtc();
      final shieldExpiry = nowUtc.add(const Duration(hours: 18, minutes: 30));

      final profile = PlayerProfile(
        id: 'test_expanded_player',
        playerUid: 'UID_STAGE_2',
        playerName: 'سلطان العرب',
        castleName: 'قلعة العز',
        updatedAt: nowUtc,
        cardsActivationRate: 75.5,
        princeSealsLevel: 14,
        militarySealsLevel: 22,
        sealsCount: const {
          'أختام الأمير': 150,
          'أختام الجيش': 320,
          'أختام المجد': 45,
        },
        heroesCount: 28,
        maxHeroLevel: 60,
        heroesCountByRank: const {'ذهبي': 8, 'أرجواني': 12, 'أزرق': 8},
        oldTitanAttackPct: 125.0,
        oldTitanDefensePct: 110.5,
        newTitanAttackPct: 240.0,
        newTitanDefensePct: 195.0,
        newTitanHpPct: 180.0,
        peaceShieldExpiresAt: shieldExpiry,
      );

      final map = profile.toMap();
      final restored = PlayerProfile.fromMap(map);

      expect(restored.cardsActivationRate, 75.5);
      expect(restored.princeSealsLevel, 14);
      expect(restored.militarySealsLevel, 22);
      expect(restored.sealsCount['أختام الأمير'], 150);
      expect(restored.sealsCount['أختام الجيش'], 320);
      expect(restored.sealsCount['أختام المجد'], 45);
      expect(restored.heroesCount, 28);
      expect(restored.maxHeroLevel, 60);
      expect(restored.heroesCountByRank['ذهبي'], 8);
      expect(restored.heroesCountByRank['أرجواني'], 12);
      expect(restored.heroesCountByRank['أزرق'], 8);
      expect(restored.oldTitanAttackPct, 125.0);
      expect(restored.oldTitanDefensePct, 110.5);
      expect(restored.newTitanAttackPct, 240.0);
      expect(restored.newTitanDefensePct, 195.0);
      expect(restored.newTitanHpPct, 180.0);
      expect(
        restored.peaceShieldExpiresAt?.toIso8601String(),
        shieldExpiry.toIso8601String(),
      );

      // copyWith updates
      final updated = restored.copyWith(
        cardsActivationRate: 88.0,
        princeSealsLevel: 15,
        newTitanHpPct: 200.0,
      );
      expect(updated.cardsActivationRate, 88.0);
      expect(updated.princeSealsLevel, 15);
      expect(updated.newTitanHpPct, 200.0);
      expect(updated.militarySealsLevel, 22); // unchanged
    });

    test('2. Peace Shield expiration calculations and status strings', () {
      final nowUtc = DateTime.now().toUtc();

      // Case A: Null shield
      final nullShieldProfile = PlayerProfile(
        id: 'p_null',
        updatedAt: nowUtc,
        peaceShieldExpiresAt: null,
      );
      expect(nullShieldProfile.isPeaceShieldActive, isFalse);
      expect(nullShieldProfile.peaceShieldRemaining, Duration.zero);
      expect(
        nullShieldProfile.formattedPeaceShieldStatus,
        contains('منتهي (القلعة مكشوفة)'),
      );

      // Case B: Past expired shield
      final expiredProfile = PlayerProfile(
        id: 'p_expired',
        updatedAt: nowUtc,
        peaceShieldExpiresAt: nowUtc.subtract(const Duration(hours: 2)),
      );
      expect(expiredProfile.isPeaceShieldActive, isFalse);
      expect(expiredProfile.peaceShieldRemaining, Duration.zero);
      expect(
        expiredProfile.formattedPeaceShieldStatus,
        contains('منتهي (القلعة مكشوفة)'),
      );

      // Case C: Active shield with days remaining
      final multiDayProfile = PlayerProfile(
        id: 'p_days',
        updatedAt: nowUtc,
        peaceShieldExpiresAt: nowUtc.add(const Duration(days: 2, hours: 5)),
      );
      expect(multiDayProfile.isPeaceShieldActive, isTrue);
      expect(
        multiDayProfile.peaceShieldRemaining.inHours,
        greaterThanOrEqualTo(52),
      );
      expect(multiDayProfile.formattedPeaceShieldStatus, contains('2 يوم'));
      expect(multiDayProfile.formattedPeaceShieldStatus, contains('متبقية'));

      // Case D: Active shield with hours remaining
      final hourProfile = PlayerProfile(
        id: 'p_hours',
        updatedAt: nowUtc,
        peaceShieldExpiresAt: nowUtc.add(const Duration(hours: 7, minutes: 20)),
      );
      expect(hourProfile.isPeaceShieldActive, isTrue);
      expect(hourProfile.formattedPeaceShieldStatus, contains('7 س'));
      expect(hourProfile.formattedPeaceShieldStatus, contains('متبقية'));
    });

    testWidgets(
      '3. PlayerProfileScreen renders Peace Shield card and quick extension buttons',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerProfileScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        // Verify Peace Shield card is rendered
        final shieldCard = find.byKey(const Key('peace_shield_card'));
        expect(shieldCard, findsOneWidget);
        expect(
          find.textContaining('درع الحماية والسلام (Peace Shield)'),
          findsOneWidget,
        );

        // Initially inactive
        expect(find.text('⚠️ درع غير مفعل'), findsOneWidget);

        // Tap +8 hours
        final plus8hBtn = find.byKey(const Key('peace_shield_plus_8h'));
        expect(plus8hBtn, findsOneWidget);
        await tester.ensureVisible(plus8hBtn);
        await tester.pumpAndSettle();
        await tester.tap(plus8hBtn);
        await tester.pumpAndSettle();

        // Now shield should be active
        expect(find.text('🛡️ درع نشط'), findsOneWidget);
        expect(find.textContaining('ساعة'), findsWidgets);

        // Clear button is now visible
        final clearBtn = find.byKey(const Key('peace_shield_clear_btn'));
        expect(clearBtn, findsOneWidget);

        // Enter castle name so section 0 passes validation
        final nameInput = find.byKey(const Key('profile_castle_name_input'));
        await tester.ensureVisible(nameInput);
        await tester.enterText(nameInput, 'قلعة الاختبار');
        await tester.pumpAndSettle();

        // Save profile
        final saveBtn = find.byKey(const Key('profile_save_btn'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        // Verify persisted in repository
        final repo = LocalPlayerProfileRepository();
        final saved = await repo.getProfile();
        expect(saved.isPeaceShieldActive, isTrue);
        expect(saved.peaceShieldExpiresAt, isNotNull);

        // Now test clearing the shield
        await tester.ensureVisible(clearBtn);
        await tester.pumpAndSettle();
        await tester.tap(clearBtn);
        await tester.pumpAndSettle();

        expect(find.text('⚠️ درع غير مفعل'), findsOneWidget);

        // Save again
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        final savedAfterClear = await repo.getProfile();
        expect(savedAfterClear.peaceShieldExpiresAt, isNull);
        expect(savedAfterClear.isPeaceShieldActive, isFalse);
      },
    );

    testWidgets(
      '4. PlayerProfileScreen renders expanded tactical entities and persists data',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerProfileScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Tactical Entities tab
        final tacticalTab = find.text('الكيانات التكتيكية');
        expect(tacticalTab, findsOneWidget);
        await tester.tap(tacticalTab);
        await tester.pumpAndSettle();

        // Verify sections are visible
        expect(
          find.textContaining('المارد القديم والجديد (الخصائص والمستويات)'),
          findsOneWidget,
        );
        expect(
          find.textContaining('منظومة الأختام والمستويات العسكرية'),
          findsOneWidget,
        );
        expect(find.textContaining('منظومة الأبطال ورتبهم'), findsOneWidget);
        expect(
          find.textContaining('منظومة البطاقات ونسبة التفعيل'),
          findsOneWidget,
        );

        // Enter Old & New Titan Attributes
        final oldTitanAtk = find.byKey(const Key('old_titan_attack_input'));
        final oldTitanDef = find.byKey(const Key('old_titan_defense_input'));
        final newTitanAtk = find.byKey(const Key('new_titan_attack_input'));
        final newTitanDef = find.byKey(const Key('new_titan_defense_input'));
        final newTitanHp = find.byKey(const Key('new_titan_hp_input'));

        await tester.enterText(oldTitanAtk, '140.5');
        await tester.enterText(oldTitanDef, '130.0');
        await tester.enterText(newTitanAtk, '280.0');
        await tester.enterText(newTitanDef, '220.0');
        await tester.enterText(newTitanHp, '190.5');

        // Enter Seals
        final princeSealsLvl = find.byKey(
          const Key('prince_seals_level_input'),
        );
        final militarySealsLvl = find.byKey(
          const Key('military_seals_level_input'),
        );
        final sealsPrinceCount = find.byKey(
          const Key('seals_prince_count_input'),
        );
        final sealsMilCount = find.byKey(
          const Key('seals_military_count_input'),
        );
        final sealsGloryCount = find.byKey(
          const Key('seals_glory_count_input'),
        );

        await tester.enterText(princeSealsLvl, '18');
        await tester.enterText(militarySealsLvl, '25');
        await tester.enterText(sealsPrinceCount, '500');
        await tester.enterText(sealsMilCount, '850');
        await tester.enterText(sealsGloryCount, '120');

        // Enter Heroes
        final heroesCountInput = find.byKey(const Key('heroes_count_input'));
        final maxHeroLvlInput = find.byKey(const Key('max_hero_level_input'));
        final heroesGoldInput = find.byKey(const Key('heroes_gold_rank_input'));
        final heroesPurpleInput = find.byKey(
          const Key('heroes_purple_rank_input'),
        );
        final heroesBlueInput = find.byKey(const Key('heroes_blue_rank_input'));

        await tester.enterText(heroesCountInput, '32');
        await tester.enterText(maxHeroLvlInput, '65');
        await tester.enterText(heroesGoldInput, '10');
        await tester.enterText(heroesPurpleInput, '15');
        await tester.enterText(heroesBlueInput, '7');

        // Enter Cards Activation Rate
        final cardsActRateInput = find.byKey(
          const Key('cards_activation_rate_input'),
        );
        await tester.enterText(cardsActRateInput, '82.5');

        // Tap save tactical entities button
        final saveBtn = find.byKey(const Key('save_tactical_entities_btn'));
        expect(saveBtn, findsOneWidget);
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.text('تم حفظ الكيانات التكتيكية بنجاح.'), findsOneWidget);

        // Verify saved in repository
        final repo = LocalPlayerProfileRepository();
        final saved = await repo.getProfile();

        expect(saved.oldTitanAttackPct, 140.5);
        expect(saved.oldTitanDefensePct, 130.0);
        expect(saved.newTitanAttackPct, 280.0);
        expect(saved.newTitanDefensePct, 220.0);
        expect(saved.newTitanHpPct, 190.5);

        expect(saved.princeSealsLevel, 18);
        expect(saved.militarySealsLevel, 25);
        expect(saved.sealsCount['أختام الأمير'], 500);
        expect(saved.sealsCount['أختام الجيش'], 850);
        expect(saved.sealsCount['أختام المجد'], 120);

        expect(saved.heroesCount, 32);
        expect(saved.maxHeroLevel, 65);
        expect(saved.heroesCountByRank['ذهبي'], 10);
        expect(saved.heroesCountByRank['أرجواني'], 15);
        expect(saved.heroesCountByRank['أزرق'], 7);

        expect(saved.cardsActivationRate, 82.5);
      },
    );
  });
}
