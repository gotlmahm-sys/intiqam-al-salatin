import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/war/models/opponent_report_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/opponent_analysis_engine.dart';

void main() {
  group('Opponent Combat Report & Army Formation Advisor Tests', () {
    late OpponentAnalysisEngine engine;

    setUp(() {
      engine = OpponentAnalysisEngine();
    });

    test('1. Extracts scout report metrics and distinguishes confirmed from missing values', () async {
      final mockImageBytes = Uint8List.fromList(
        List.generate(1024 * 16, (i) => i % 256),
      );
      final report = await engine.extractReportFromImage(
        imageBytes: mockImageBytes,
        fileName: 'scout_k808_target.png',
        warId: 'war-test-1',
        fallbackKingdomNumber: 808,
        fallbackLeaderName: 'قائد الفرسان الأسطوري',
      );

      expect(report.opponentKingdomNumber, 808);
      expect(report.opponentName, 'قائد الفرسان الأسطوري');
      expect(report.traits.archers, 5);
      expect(report.stats.containsKey('archers_attack'), isTrue);
      expect(
        report.stats['archers_attack']!.valueType,
        StatValueType.confirmedReport,
      );

      // التأكد من أن الخاصية المفقودة (مثل بركة المعبد) لا تفترض الصفر
      expect(
        report.stats['temple_buff']!.valueType,
        StatValueType.missingNotAvailable,
      );
      expect(report.stats['temple_buff']!.value, isNull);
    });

    test(
      '2. Recommends Cavalry-heavy counter when opponent is Archer-dominant',
      () {
        final report = OpponentCombatReport(
          id: 'rep-archer',
          warId: 'war-1',
          opponentKingdomNumber: 505,
          opponentName: 'سيد السهام',
          traits: const OpponentTraits(infantry: 2, archers: 5, cavalry: 2),
          stats: {
            'archers_attack': const OpponentReportStat(
              statKey: 'archers_attack',
              label: 'هجوم الرماة',
              value: 650.0,
              valueType: StatValueType.confirmedReport,
            ),
            'cavalry_attack': const OpponentReportStat(
              statKey: 'cavalry_attack',
              label: 'هجوم الفرسان',
              value: 300.0,
              valueType: StatValueType.confirmedReport,
            ),
            'infantry_attack': const OpponentReportStat(
              statKey: 'infantry_attack',
              label: 'هجوم المشاة',
              value: 320.0,
              valueType: StatValueType.confirmedReport,
            ),
          },
          analyzedAt: DateTime.now().toUtc(),
        );

        final recs = engine.recommendFormations(report: report);
        expect(recs.isNotEmpty, isTrue);

        final primary = recs.first;
        expect(primary.cavalryRatio >= 0.45, isTrue);
        expect(primary.formationTitle, contains('مضاد الرماة'));
        expect(primary.tacticalAdvantageScore > 80.0, isTrue);

        // التأكد من مجموع النسب 100%
        final totalRatio =
            primary.infantryRatio +
            primary.cavalryRatio +
            primary.archerRatio +
            primary.siegeRatio;
        expect(totalRatio, closeTo(1.0, 0.01));
      },
    );

    test(
      '3. Recommends Infantry spear wall when opponent is Cavalry-dominant',
      () {
        final report = OpponentCombatReport(
          id: 'rep-cavalry',
          warId: 'war-2',
          opponentKingdomNumber: 606,
          opponentName: 'كتيبة الخيول',
          traits: const OpponentTraits(infantry: 2, archers: 2, cavalry: 5),
          stats: {
            'cavalry_attack': const OpponentReportStat(
              statKey: 'cavalry_attack',
              label: 'هجوم الفرسان',
              value: 700.0,
              valueType: StatValueType.confirmedReport,
            ),
            'archers_attack': const OpponentReportStat(
              statKey: 'archers_attack',
              label: 'هجوم الرماة',
              value: 280.0,
              valueType: StatValueType.confirmedReport,
            ),
            'infantry_attack': const OpponentReportStat(
              statKey: 'infantry_attack',
              label: 'هجوم المشاة',
              value: 310.0,
              valueType: StatValueType.confirmedReport,
            ),
          },
          analyzedAt: DateTime.now().toUtc(),
        );

        final recs = engine.recommendFormations(report: report);
        final primary = recs.first;
        expect(primary.infantryRatio >= 0.45, isTrue);
        expect(primary.formationTitle, contains('مضاد الفرسان'));
      },
    );

    test('4. Flags partial data and attaches risk warnings when report stats are missing', () {
      final report = OpponentCombatReport(
        id: 'rep-partial',
        warId: 'war-3',
        opponentKingdomNumber: 707,
        opponentName: 'العدو المجهول',
        traits: const OpponentTraits(infantry: 3, archers: 3, cavalry: 3),
        stats: {
          'temple_buff': const OpponentReportStat(
            statKey: 'temple_buff',
            label: 'بركة المعبد',
            value: null,
            valueType: StatValueType.missingNotAvailable,
          ),
        },
        analyzedAt: DateTime.now().toUtc(),
      );

      final recs = engine.recommendFormations(report: report);
      final primary = recs.first;
      expect(primary.isPartialData, isTrue);
      expect(
        primary.riskWarnings.any((w) => w.contains('تنبيه: بعض الخصائص')),
        isTrue,
      );
    });
  });
}
