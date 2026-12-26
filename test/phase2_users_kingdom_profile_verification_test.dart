import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 2 Verification', () {
    test('UnifiedFeatureService keeps war consent active until war ends (#9 / OP-07)', () async {
      final svc = UnifiedFeatureService.instance;
      svc.registerActiveWar('war_phase2_1');

      final grant = await svc.grantAccess(
        ownerUserId: 'player_1',
        ownerName: 'قلعة 1',
        granteeUserId: 'coord_1',
        granteeName: 'منسق 1',
        kingdomNumber: 1205,
        featureKey: 'player_troops',
        scopeKey: 'war',
        warId: 'war_phase2_1',
      );

      await svc.revokeGrant(
        grantId: grant.id,
        actorUserId: 'player_1',
        activeWarId: 'war_phase2_1',
      );

      final duringWar = svc.grants.firstWhere((g) => g.id == grant.id);
      expect(duringWar.isActiveAt(DateTime.now().toUtc()), isTrue);
      expect(duringWar.pendingRevokeAfterWar, isTrue);

      await svc.completeWarAndReleaseConsent('war_phase2_1');
      final afterWar = svc.grants.firstWhere((g) => g.id == grant.id);
      expect(afterWar.isActiveAt(DateTime.now().toUtc()), isFalse);
    });

    test('Duplicate UID suspends second claim and notifies Owner; Join requests toggle works', () async {
      SupabaseAuthService.resetForTesting();
      final auth = SupabaseAuthService.instance;

      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'user_first',
          email: 'first@example.com',
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
          accountStatus: AccountStatus.active,
        ),
      );
      final firstClaim = await auth.claimGameUid('UID-99901');
      expect(firstClaim.success, isTrue);

      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'user_second',
          email: 'second@example.com',
          primaryRole: AppRole.player,
          rawRoles: ['player'],
          isOwner: false,
          accountStatus: AccountStatus.active,
        ),
      );
      final secondClaim = await auth.claimGameUid('UID-99901');
      expect(secondClaim.success, isFalse);
      expect(secondClaim.requiresReview, isTrue);

      final conflicts = await auth.fetchDuplicateUidNotifications();
      expect(conflicts.any((c) => c['game_uid'] == 'UID-99901'), isTrue);

      await auth.setJoinRequestsOpen(kingdomNumber: 1205, isOpen: false);
      expect(await auth.isJoinRequestsOpen(1205), isFalse);
      await auth.setJoinRequestsOpen(kingdomNumber: 1205, isOpen: true);
      expect(await auth.isJoinRequestsOpen(1205), isTrue);
    });

    testWidgets('PlayerCastleSection: empty inputs, UID/castle labels, prestige hides 1-30, Shield & Anti-Spy', (tester) async {
      final profile = PlayerProfile.empty().copyWith(
        id: 'p_local_1',
        internalPlayerId: 'int_p_1',
        castleName: '',
        playerUid: '',
        isInitialized: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: PlayerCastleSection(
                profile: profile,
                onSave: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Empty input fields
      final castleNameField = tester.widget<TextFormField>(
        find.byKey(const Key('castle_name_field')),
      );
      expect(castleNameField.controller?.text, isEmpty);

      // Labels: UID and اسم القلعة, no اسم اللاعب
      expect(find.text('UID'), findsOneWidget);
      expect(find.text('اسم القلعة'), findsOneWidget);
      expect(find.text('اسم اللاعب'), findsNothing);

      // Castle level 1-30 visible initially, prestige hidden
      expect(find.byKey(const Key('castle_level_field')), findsOneWidget);
      expect(find.byKey(const Key('castle_prestige_field')), findsNothing);

      // Toggle prestige -> hides 1-30 and shows 1-10
      await tester.ensureVisible(find.byKey(const Key('castle_prestige_toggle')));
      await tester.tap(find.byKey(const Key('castle_prestige_toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('castle_level_field')), findsNothing);
      expect(find.byKey(const Key('castle_prestige_field')), findsOneWidget);

      // Shield & Anti-Spy inputs + Kingdom members card
      expect(find.byKey(const Key('shield_days_field')), findsOneWidget);
      expect(find.byKey(const Key('antispy_days_field')), findsOneWidget);
      expect(find.byKey(const Key('castle_kingdom_members_card')), findsOneWidget);
      expect(find.text('قائد المملكة'), findsOneWidget);
    });

    // محدّث وفق قرار المرحلة 1: الرئيسية تحتوي البحث الذكي الداخلي وبطاقة اللاعب المختصرة
    testWidgets('HomeScreen shows smart internal search and compact player card', (tester) async {
      ActiveKingdomService.instance.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('home_smart_search_field')), findsOneWidget);
      expect(find.byKey(const Key('home_active_castle_card')), findsOneWidget);
    });
  });
}
