import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/calculators/models/evolution_models.dart';
import 'package:intiqam_flutter/calculators/services/evolution_lookup_service.dart';

void main() {
  group('Evolution OCR & Verified Lookup Table Tests', () {
    late EvolutionLookupService lookupService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      lookupService = EvolutionLookupService();
      lookupService.clearForTesting();
      await lookupService.init();
    });

    test('1. Extracts candidate evolution data from image bytes with confidence score', () async {
      final mockImageBytes = Uint8List.fromList(
        List.generate(1024 * 20, (i) => i % 256),
      );
      final candidate = await lookupService.extractDataFromImage(
        imageBytes: mockImageBytes,
        fileName: 'evolution_cavalry_lvl_6.png',
        hintDescription: 'مستوى 6 هجوم الفرسان',
      );

      expect(candidate.evolutionType, EvolutionType.cavalryAttack);
      expect(candidate.stageLevel, 6);
      expect(candidate.woodCost > 0, isTrue);
      expect(candidate.stoneCost > 0, isTrue);
      expect(candidate.ironCost > 0, isTrue);
      expect(candidate.confidence >= 0.8, isTrue);
      expect(candidate.isHighConfidence, isTrue);
    });

    test(
      '2. Owner publishes verified record and stores it in lookup table',
      () async {
        final published = await lookupService.publishVerifiedRecord(
          type: EvolutionType.cavalryAttack,
          stageLevel: 6,
          woodCost: 950000,
          stoneCost: 800000,
          ironCost: 550000,
          goldCost: 180000,
          timeSeconds: 3600 * 24, // 24 hours
          bonusPercent: 12.5,
          verifiedBy: 'system-owner-99',
          sourceImageDescription: 'screenshot_lvl_6.png',
        );

        expect(published.isVerified, isTrue);
        expect(published.verifiedBy, 'system-owner-99');
        expect(published.woodCost, 950000);

        final stages = await lookupService.getStagesForType(
          EvolutionType.cavalryAttack,
        );
        expect(stages.any((s) => s.stageLevel == 6 && s.isVerified), isTrue);
      },
    );

    test('3. Player calculator computes accumulated resources and duration across verified levels', () async {
      // المستويات 1-5 مهيأة افتراضياً
      final result = await lookupService.calculateCost(
        type: EvolutionType.infantryDefense,
        fromLevel: 1,
        toLevel: 4,
      );

      expect(result.fromLevel, 1);
      expect(result.toLevel, 4);
      expect(result.hasMissingData, isFalse);
      expect(result.missingLevels.isEmpty, isTrue);
      expect(result.totalWood > 0, isTrue);
      expect(result.totalStone > 0, isTrue);
      expect(result.totalTimeSeconds > 0, isTrue);
      expect(result.formattedDuration.isNotEmpty, isTrue);
    });

    test('4. Unverified or missing levels are flagged clearly without fabricating fake numbers', () async {
      // المستوى 10 غير موجود في الجدول الافتراضي
      final result = await lookupService.calculateCost(
        type: EvolutionType.archersAttack,
        fromLevel: 4,
        toLevel: 8,
      );

      expect(result.hasMissingData, isTrue);
      expect(result.missingLevels.contains(6), isTrue);
      expect(result.missingLevels.contains(7), isTrue);
      expect(result.missingLevels.contains(8), isTrue);
    });

    test(
      '5. Equal or inverse level requests return zero totals safely',
      () async {
        final resEqual = await lookupService.calculateCost(
          type: EvolutionType.infantryAttack,
          fromLevel: 5,
          toLevel: 5,
        );
        expect(resEqual.totalWood, 0);
        expect(resEqual.totalTimeSeconds, 0);

        final resInverse = await lookupService.calculateCost(
          type: EvolutionType.infantryAttack,
          fromLevel: 5,
          toLevel: 2,
        );
        expect(resInverse.totalWood, 0);
        expect(resInverse.hasMissingData, isFalse);
      },
    );
  });
}
