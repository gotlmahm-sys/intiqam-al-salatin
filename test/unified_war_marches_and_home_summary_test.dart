import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/services/unified_war_service.dart';
import 'package:intiqam_flutter/war/widgets/war_march_countdown_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 3: UnifiedWarService, UTC Marches & Idempotent Settlement', () {
    final warSvc = UnifiedWarService.instance;

    setUp(() {
      warSvc.clearForTesting();
      UnifiedFeatureService.instance.clearForTesting();
    });

    test('Baseline distinguishes missing vs partial vs confirmed without zeroing missing data', () {
      final missing = warSvc.captureBaselineSnapshot(
        warId: 'w_1',
        userId: 'u_1',
        kingdomNumber: 1205,
        profile: null,
      );
      expect(missing.dataStatus, 'missing');
      expect(missing.castleTroopsTotal, isNull);
      expect(missing.resourcesTotal, isNull);
      expect(missing.speedupsHours, isNull);

      final partial = warSvc.captureBaselineSnapshot(
        warId: 'w_1',
        userId: 'u_2',
        kingdomNumber: 1205,
        profile: PlayerProfile.empty(id: 'p_2', kingdomNumber: 1205).copyWith(
          troops: const CastleTroopInventory(
            infantryByTier: {'t12': 50000},
          ),
        ),
      );
      expect(partial.dataStatus, 'partial');
      expect(partial.castleTroopsTotal, 50000);
      expect(partial.resourcesTotal, isNull);
    });

    test('UTC march launch is idempotent, never reverts from arrived to active, and enforces cancel ownership', () async {
      final serverBase = DateTime.utc(2026, 12, 6, 10, 0, 0);
      warSvc.calibrateServerClock(serverBase);

      final m1 = await warSvc.launchMarch(
        warId: 'w_1',
        kingdomNumber: 1205,
        senderUserId: 'p_1',
        senderName: 'لاعب 1',
        targetName: 'قلعة الخصم',
        marchType: WarMarchType.attack,
        duration: const Duration(minutes: 5),
        troopsCount: 120000,
        idempotencyKey: 'idem_m1',
      );
      final m1Dup = await warSvc.launchMarch(
        warId: 'w_1',
        kingdomNumber: 1205,
        senderUserId: 'p_1',
        senderName: 'لاعب 1',
        targetName: 'قلعة الخصم',
        marchType: WarMarchType.attack,
        duration: const Duration(minutes: 5),
        idempotencyKey: 'idem_m1',
      );
      expect(m1Dup.id, m1.id);
      expect(warSvc.getMarchesForWar(warId: 'w_1').length, 1);

      // Cannot be cancelled by another player
      expect(
        () => warSvc.cancelMarch(marchId: m1.id, actorUserId: 'stranger'),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // Advance server clock past arrival -> status becomes arrived and cannot become active again
      warSvc.calibrateServerClock(serverBase.add(const Duration(minutes: 6)));
      final effAfter = m1.effectiveStatus(warSvc.currentServerUtc);
      expect(effAfter, WarMarchStatus.arrived);

      final arrived = warSvc.markMarchArrived(m1.id);
      expect(arrived.status, WarMarchStatus.arrived);
      // Even if clock shifts backward, arrived stays arrived
      warSvc.calibrateServerClock(serverBase.add(const Duration(minutes: 1)));
      expect(
        arrived.effectiveStatus(warSvc.currentServerUtc),
        WarMarchStatus.arrived,
      );
    });

    test('War settlement is idempotent', () {
      expect(warSvc.settleWarIdempotent(warId: 'w_settle_1'), isTrue);
      expect(warSvc.settleWarIdempotent(warId: 'w_settle_1'), isFalse);
      expect(warSvc.isWarSettled('w_settle_1'), isTrue);
    });
  });

  group('Batch 3: Widget Verification (March Countdown & Home Summary)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      UnifiedWarService.instance.clearForTesting();
      UnifiedFeatureService.instance.clearForTesting();
    });

    testWidgets('WarMarchCountdownWidget launches march at 360px RTL', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: WarMarchCountdownWidget(
                warId: 'w_ui_1',
                kingdomNumber: 1205,
                currentUserId: 'p_ui_1',
                currentUserName: 'فارس',
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('launch_march_btn')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('march_target_field')), 'هدف أ');
      await tester.tap(find.byKey(const Key('march_launch_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('فارس → هدف أ'), findsOneWidget);
    });

    testWidgets('HomeScreen renders calm summary card with separate 25% & 50% march speedups', (tester) async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'home_p_1',
          email: 'p@k.com',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
        ),
      );

      await UnifiedFeatureService.instance.upsertFeatureValue(
        actorUserId: 'home_p_1',
        actorName: 'لاعب',
        actorRole: AppRole.player,
        actorKingdomNumber: 1205,
        ownerUserId: 'home_p_1',
        ownerName: 'لاعب',
        ownerKingdomNumber: 1205,
        featureKey: 'march_speedup_25',
        rawInputValue: 12,
      );
      await UnifiedFeatureService.instance.upsertFeatureValue(
        actorUserId: 'home_p_1',
        actorName: 'لاعب',
        actorRole: AppRole.player,
        actorKingdomNumber: 1205,
        ownerUserId: 'home_p_1',
        ownerName: 'لاعب',
        ownerKingdomNumber: 1205,
        featureKey: 'march_speedup_50',
        rawInputValue: 4,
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

      await tester.dragUntilVisible(
        find.byKey(const Key('player_home_summary_card')),
        find.byType(ListView),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player_home_summary_card')), findsOneWidget);
      expect(find.text('مسيرة 25%'), findsOneWidget);
      expect(find.text('مسيرة 50%'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('غير مكتمل'), findsWidgets);
    });
  });
}
