import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/features/screens/active_marches_feature_screen.dart';
import 'package:intiqam_flutter/features/services/temporal_analysis_engine.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() {
    UnifiedFeatureService.instance.clearForTesting();
  });

  group('Phase 2: Temporal Analysis Profiles & UTC Event Timers', () {
    test('Separates recordedValue, actualDelta, confirmedChange, avgRate, and projectedValue', () async {
      final svc = UnifiedFeatureService.instance;
      final spec = svc.getSpec('gold_count')!;
      final t0 = DateTime.utc(2026, 12, 5, 10, 0);

      // Single sample -> projection unavailable
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 50000,
        changeType: 'manual_update',
        recordedAtUtc: t0,
      );
      var hist = svc.getHistory(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
      );
      var res = TemporalAnalysisEngine.analyze(
        spec: spec,
        records: hist,
        nowUtc: t0.add(const Duration(minutes: 10)),
      );
      expect(res.recordedValue, 50000);
      expect(res.projectedValue, isNull);
      expect(res.unavailableReason, isNotNull);

      // Second sample after 1 hour without contextual evidence -> delta = -10,000, NOT confirmed consumption
      final t1 = t0.add(const Duration(hours: 1));
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 40000,
        changeType: 'manual_update',
        recordedAtUtc: t1,
      );
      hist = svc.getHistory(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
      );
      res = TemporalAnalysisEngine.analyze(
        spec: spec,
        records: hist,
        nowUtc: t1.add(const Duration(minutes: 10)),
      );
      expect(res.recordedValue, 40000);
      expect(res.actualDelta, -10000);
      expect(res.isConfirmedEvidence, isFalse);
      expect(res.confirmedChange, isNull);
      expect(res.avgChangeRatePerHour, -10000);
      expect(res.isEstimated, isTrue);
      expect(res.projectedValue, 0); // 40000 + (-10000 * 4) = 0

      // Third sample with explicit 'consumption' evidence -> isConfirmedEvidence = true
      final t2 = t1.add(const Duration(hours: 1));
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 35000,
        changeType: 'consumption',
        recordedAtUtc: t2,
      );
      hist = svc.getHistory(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
      );
      res = TemporalAnalysisEngine.analyze(
        spec: spec,
        records: hist,
        nowUtc: t2.add(const Duration(minutes: 5)),
      );
      expect(res.isConfirmedEvidence, isTrue);
      expect(res.confirmedChange, -5000);
    });

    test('rate_level profile (player_attributes) never computes hourly rate and shows remainingToMax', () async {
      final svc = UnifiedFeatureService.instance;
      final spec = svc.getSpec('player_attributes')!;
      final t0 = DateTime.utc(2026, 12, 5, 10, 0);

      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'player_attributes',
        scopeKey: 'infantry_attr',
        rawInputValue: 3,
        recordedAtUtc: t0,
      );
      final hist = svc.getHistory(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 205,
        featureKey: 'player_attributes',
      );
      final res = TemporalAnalysisEngine.analyze(spec: spec, records: hist);
      expect(res.recordedValue, 3);
      expect(res.avgChangeRatePerHour, isNull);
      expect(res.projectedValue, isNull);
      expect(res.remainingToMax, 2);
    });

    testWidgets('ActiveMarchesFeatureScreen creates march and separates active vs completed timers', (tester) async {
      final svc = UnifiedFeatureService.instance;
      await svc.createEventTimer(
        actorUserId: 'p1',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 205,
        featureKey: 'active_marches',
        title: 'مسيرة منتهية',
        duration: const Duration(minutes: 5),
        startTimeUtc: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ActiveMarchesFeatureScreen(
              viewerUserId: 'p1',
              viewerUserName: 'أحمد',
              viewerRole: AppRole.player,
              kingdomNumber: 205,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('السجل السابق (1)'), findsOneWidget);
      expect(find.text('مسيرة منتهية'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('march_title_field')), 'هجوم 1');
      await tester.tap(find.byKey(const Key('create_march_btn')));
      await tester.pumpAndSettle();

      expect(find.text('المسيرات النشطة (1)'), findsOneWidget);
      expect(find.text('هجوم 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
