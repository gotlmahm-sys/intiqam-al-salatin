import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/war/models/rally_timer_model.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/models/war_schedule_model.dart';
import 'package:intiqam_flutter/war/services/unified_war_service.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/war_march_countdown_widget.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Stage 1.1: Castle & Official Building Tactical Classification (تصنيف القصور ومباني الحرب)', () {
    test('1. RallyTacticalClassification constants match approved project specifications', () {
      expect(RallyTacticalClassification.attackPalace, equals('قصر هجوم'));
      expect(RallyTacticalClassification.defensePalace, equals('قصر دفاع'));
      expect(RallyTacticalClassification.lighthouse, equals('المنارة'));
      expect(RallyTacticalClassification.throne, equals('العرش'));
      expect(RallyTacticalClassification.lion, equals('الأسد'));
      expect(RallyTacticalClassification.eagle, equals('النسر'));
    });

    test('2. RallyTimer serializes and deserializes castleRole and assignedBuilding cleanly', () {
      final timer = RallyTimer(
        playerId: 'p_alpha',
        playerName: 'قائد الفيلق',
        classification: 'صف أول',
        castleRole: RallyTacticalClassification.attackPalace,
        defaultDurationSeconds: 300,
        warningThresholdSeconds: 10,
        assignedBuilding: RallyTacticalClassification.throne,
      );

      final json = timer.toJson();
      expect(json['castleRole'], equals('قصر هجوم'));
      expect(json['assignedBuilding'], equals('العرش'));

      final restored = RallyTimer.fromJson(json);
      expect(restored.castleRole, equals('قصر هجوم'));
      expect(restored.assignedBuilding, equals('العرش'));
      expect(restored.playerName, equals('قائد الفيلق'));
    });

    testWidgets(
      '3. WarMarchCountdownWidget renders tactical badges and filter chips',
      (tester) async {
        UnifiedWarService.instance.clearForTesting();
        await UnifiedWarService.instance.launchMarch(
          warId: 'war_tactical_test',
          kingdomNumber: 1205,
          senderUserId: 'opp_1',
          senderName: 'حشد الخصم',
          targetName: 'المنارة',
          marchType: WarMarchType.rally,
          duration: const Duration(minutes: 4),
          tacticalClassification: RallyTacticalClassification.defensePalace,
          isOpponentRally: true,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: WarMarchCountdownWidget(
                  warId: 'war_tactical_test',
                  kingdomNumber: 1205,
                  currentUserId: 'coord_1',
                  currentUserName: 'المنسق',
                  isManager: true,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.textContaining('المسيرات والحشود الحية'), findsOneWidget);
        expect(find.text('الكل'), findsWidgets);
        expect(find.text('قصر هجوم'), findsWidgets);
        expect(find.text('قصر دفاع'), findsWidgets);
        expect(find.text('المنارة'), findsWidgets);
      },
    );
  });

  group('Stage 1.2: Battle Custom Aliases (الأسماء المخصصة للاعبين أثناء الحرب)', () {
    test('1. WarParticipant returns custom alias when present and original when absent', () {
      const pWithAlias = WarParticipant(
        id: 'p_1',
        warId: 'w_1',
        playerId: 'usr_secret_101',
        playerName: 'المهيب الركن',
        customAlias: 'صقر قريش',
      );

      const pWithoutAlias = WarParticipant(
        id: 'p_2',
        warId: 'w_1',
        playerId: 'usr_norm_102',
        playerName: 'فارس الظلام',
      );

      // Public / tactical display
      expect(pWithAlias.tacticalDisplayName, equals('صقر قريش'));
      expect(pWithAlias.hasCustomAlias, isTrue);

      expect(pWithoutAlias.tacticalDisplayName, equals('فارس الظلام'));
      expect(pWithoutAlias.hasCustomAlias, isFalse);

      // Authorized display (coordinator / owner) exposes both
      expect(
        pWithAlias.authorizedDisplayName,
        equals('صقر قريش (المهيب الركن)'),
      );
      expect(pWithoutAlias.authorizedDisplayName, equals('فارس الظلام'));
    });

    test('2. WarParticipant JSON serialization preserves custom_alias backwards-compatibly', () {
      const p = WarParticipant(
        id: 'p_1',
        warId: 'w_1',
        playerId: 'usr_secret_101',
        playerName: 'الأمير',
        customAlias: 'درع الجنوب',
      );

      final map = p.toMap();
      expect(map['custom_alias'], equals('درع الجنوب'));

      final restored = WarParticipant.fromMap(map);
      expect(restored.customAlias, equals('درع الجنوب'));
      expect(restored.tacticalDisplayName, equals('درع الجنوب'));

      // Backward compatibility with legacy maps without custom_alias
      final legacyMap = Map<String, dynamic>.from(map)..remove('custom_alias');
      final legacyRestored = WarParticipant.fromMap(legacyMap);
      expect(legacyRestored.customAlias, isNull);
      expect(legacyRestored.tacticalDisplayName, equals('الأمير'));
    });

    test(
      '3. Empty or whitespace alias cleanly falls back to original player name',
      () {
        const pEmpty = WarParticipant(
          id: 'p_3',
          warId: 'w_1',
          playerId: 'usr_103',
          playerName: 'السلطان',
          customAlias: '   ',
        );

        expect(pEmpty.tacticalDisplayName, equals('السلطان'));
        expect(pEmpty.authorizedDisplayName, equals('السلطان'));
        expect(pEmpty.hasCustomAlias, isFalse);
      },
    );
  });

  group('Stage 1.3: Kingdom War Schedule (جدول مواعيد حروب الممالك)', () {
    test(
      '1. KingdomWarSchedule models GMT UTC time storage and local conversion',
      () {
        final nowUtc = DateTime.now().toUtc();
        final sched = KingdomWarSchedule(
          id: 'sched_sat_1',
          kingdomId: 'kd_1205',
          title: 'حرب السبت الكبرى',
          warType: WarType.speedupsAndCoins,
          recurrence: WarRecurrence.weekly,
          dayOfWeek: DateTime.saturday,
          startHourUtc: 18,
          startMinuteUtc: 0,
          durationHours: 2,
          createdAt: nowUtc,
          updatedAt: nowUtc,
        );

        expect(sched.dayNameArabic, equals('السبت'));
        expect(sched.formattedUtcTime, equals('18:00 GMT'));
        expect(sched.recurrence.label, equals('أسبوعي'));
        expect(sched.durationHours, equals(2));

        // Local time formatting works without throwing
        expect(sched.formattedLocalTime, contains('توقيت محلي'));
      },
    );

    test('2. Clash detection correctly flags overlapping war schedules on the same day', () {
      final nowUtc = DateTime.now().toUtc();
      final sched1 = KingdomWarSchedule(
        id: 'sched_1',
        kingdomId: 'kd_999',
        title: 'المعركة الأولى',
        dayOfWeek: DateTime.friday,
        startHourUtc: 16, // 16:00 to 18:00 GMT
        durationHours: 2,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );

      final schedOverlap = KingdomWarSchedule(
        id: 'sched_2',
        kingdomId: 'kd_999',
        title: 'معركة متداخلة',
        dayOfWeek: DateTime.friday,
        startHourUtc: 17, // 17:00 to 19:00 GMT (overlaps with sched1!)
        durationHours: 2,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );

      final schedSafeDifferentDay = KingdomWarSchedule(
        id: 'sched_3',
        kingdomId: 'kd_999',
        title: 'معركة السبت',
        dayOfWeek: DateTime.saturday,
        startHourUtc: 16,
        durationHours: 2,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );

      final schedSafeSameDayLater = KingdomWarSchedule(
        id: 'sched_4',
        kingdomId: 'kd_999',
        title: 'معركة مسائية',
        dayOfWeek: DateTime.friday,
        startHourUtc: 19, // 19:00 to 21:00 GMT (strictly after 18:00)
        durationHours: 2,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );

      // Overlap detected on same day
      expect(sched1.hasClashWith(schedOverlap), isTrue);
      expect(schedOverlap.hasClashWith(sched1), isTrue);

      // No clash on different day
      expect(sched1.hasClashWith(schedSafeDifferentDay), isFalse);

      // No clash on same day with separate time windows
      expect(sched1.hasClashWith(schedSafeSameDayLater), isFalse);
    });

    test(
      '3. LocalWarRepository stores and retrieves KingdomWarSchedules',
      () async {
        final repo = LocalWarRepository();
        final nowUtc = DateTime.now().toUtc();

        final sched = KingdomWarSchedule(
          id: 'sched_test_crud',
          kingdomId: 'kd_777',
          title: 'حرب التحالفات الشهرية',
          warType: WarType.speedupsOnly,
          recurrence: WarRecurrence.monthly,
          dayOfWeek: DateTime.thursday,
          startHourUtc: 20,
          durationHours: 3,
          createdAt: nowUtc,
          updatedAt: nowUtc,
        );

        await repo.saveWarSchedule(sched);

        final fetched = await repo.getWarSchedules(kingdomId: 'kd_777');
        expect(fetched.length, equals(1));
        expect(fetched.first.title, equals('حرب التحالفات الشهرية'));
        expect(fetched.first.dayNameArabic, equals('الخميس'));

        await repo.deleteWarSchedule('sched_test_crud');
        final afterDelete = await repo.getWarSchedules(kingdomId: 'kd_777');
        expect(afterDelete.isEmpty, isTrue);
      },
    );
  });
}
