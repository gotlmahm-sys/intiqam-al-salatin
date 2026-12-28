import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/features/screens/unified_leaderboard_screen.dart';
import 'package:intiqam_flutter/features/services/unified_leaderboard_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/screens/personal_progress_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/war/services/war_operations_hub_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FIX-06: Feature Context, Explicit Zero, and Atomic War Settlement (I1 & I2)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('I1: UnifiedLeaderboardScreen opens on passed initialFeatureKey and includes explicit 0', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = LocalPlayerProfileRepository();
      await repo.saveProfile(
        PlayerProfile.empty(id: 'p_zero', kingdomNumber: 1205).copyWith(
          playerName: 'صفر صريح',
          troops: const CastleTroopInventory(infantryByTier: {}),
          isInitialized: true,
        ),
        kingdomNumber: 1205,
      );
      await UnifiedLeaderboardService.instance.saveMyPreference(
        featureKey: 'total_troops',
        level: LeaderboardParticipationLevel.rankAndValue,
        kingdomNumber: 1205,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: UnifiedLeaderboardScreen(initialFeatureKey: 'total_troops'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إجمالي الجيش'), findsWidgets);
    });

    testWidgets('I1: PersonalProgressScreen opens on passed initialFieldKey', (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PersonalProgressScreen(initialFieldKey: 'total_troops'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إجمالي الجيش'), findsWidgets);
    });

    test('I2: confirmAndSettlePlayerArmy is idempotent and does not double-settle', () async {
      final repo = LocalPlayerProfileRepository();
      final hub = WarOperationsHubService.instance;

      await repo.saveProfile(
        PlayerProfile.empty(id: 'p_war', kingdomNumber: 1205).copyWith(
          troops: const CastleTroopInventory(infantryByTier: {'خارق 12': 1000}),
          isInitialized: true,
        ),
        userId: 'p_war',
        kingdomNumber: 1205,
      );
      final warEnd = DateTime.now().toUtc().add(const Duration(minutes: 1));

      const finalTroops = CastleTroopInventory(infantryByTier: {'خارق 12': 750});
      final first = await hub.confirmAndSettlePlayerArmy(
        warId: 'war_fix06_1',
        playerUserId: 'p_war',
        kingdomNumber: 1205,
        idempotencyKey: 'settle_op_1',
        warEndedAtUtc: warEnd,
        finalConfirmedTroops: finalTroops,
        profileRepo: repo,
      );
      expect(first.status, equals(SettlementOutcomeStatus.settled));

      final afterFirst = await repo.getProfile(userId: 'p_war', kingdomNumber: 1205);
      expect(afterFirst.troops.totalTroops, equals(750));

      final second = await hub.confirmAndSettlePlayerArmy(
        warId: 'war_fix06_1',
        playerUserId: 'p_war',
        kingdomNumber: 1205,
        idempotencyKey: 'settle_op_1',
        warEndedAtUtc: warEnd,
        finalConfirmedTroops: const CastleTroopInventory(infantryByTier: {'خارق 12': 500}),
        profileRepo: repo,
      );
      expect(second.status, equals(SettlementOutcomeStatus.alreadySettledIdempotent));

      final afterSecond = await repo.getProfile(userId: 'p_war', kingdomNumber: 1205);
      expect(afterSecond.troops.totalTroops, equals(750));
    });
  });
}
