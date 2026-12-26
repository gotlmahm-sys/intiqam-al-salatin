import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/features/models/unified_feature_models.dart';
import 'package:intiqam_flutter/features/screens/gold_count_feature_screen.dart';
import 'package:intiqam_flutter/features/screens/permission_center_screen.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  setUp(() {
    UnifiedFeatureService.instance.clearForTesting();
  });

  group('Phase 1 Unified Feature Architecture - Core, Security & Gold Scenarios', () {
    test('Scenario 1 & 2 & 3: Gold entry, view-only vs edit-on-behalf, and feature-isolated switcher', () async {
      final svc = UnifiedFeatureService.instance;

      // 1. Ahmed enters 50,000 gold
      final v1 = await svc.upsertFeatureValue(
        actorUserId: 'ahmed',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 50000,
      );
      expect(v1.canonicalValue, 50000);
      expect(v1.lastActorUserId, 'ahmed');

      // Ali grants Mohamed access to player_troops ONLY (must NOT appear in gold_count switcher)
      await svc.grantAccess(
        ownerUserId: 'ali',
        ownerName: 'علي',
        granteeUserId: 'mohamed',
        granteeName: 'محمد',
        kingdomNumber: 205,
        featureKey: 'player_troops',
        canView: true,
      );

      // Ahmed grants Mohamed VIEW ONLY on gold_count
      await svc.grantAccess(
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        granteeUserId: 'mohamed',
        granteeName: 'محمد',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        canView: true,
        canEditOthers: false,
      );

      final mohamedGoldOwners = svc.accessibleOwnersForFeature(
        viewerUserId: 'mohamed',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        featureKey: 'gold_count',
      );
      expect(mohamedGoldOwners.length, 1);
      expect(mohamedGoldOwners.first.userId, 'ahmed');
      expect(mohamedGoldOwners.first.canEdit, isFalse);

      // Mohamed can view Ahmed's gold, CANNOT edit
      final readByMohamed = svc.getCurrentValue(
        viewerUserId: 'mohamed',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
      );
      expect(readByMohamed?.canonicalValue, 50000);

      expect(
        () => svc.upsertFeatureValue(
          actorUserId: 'mohamed',
          actorName: 'محمد',
          actorRole: AppRole.player,
          actorKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerName: 'أحمد',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
          rawInputValue: 99999,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // 3. Ahmed grants Ali VIEW + EDIT on gold_count; Ali edits 50,000 -> 65,000
      await svc.grantAccess(
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        granteeUserId: 'ali',
        granteeName: 'علي',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        canView: true,
        canEditOthers: true,
      );

      final v2 = await svc.upsertFeatureValue(
        actorUserId: 'ali',
        actorName: 'علي',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 65000,
      );
      expect(v2.canonicalValue, 65000);
      expect(v2.lastActorUserId, 'ali');
      expect(v2.ownerUserId, 'ahmed');

      final history = svc.getHistory(
        viewerUserId: 'ahmed',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
      );
      expect(history.length, 2);
      expect(history.first.actorUserId, 'ali');
      expect(history.first.delta, 15000);
    });

    test('Scenario 4 & Security: Share request, notification, accept, revoke audit, expiry, explicit deny, owner & cross-kingdom isolation', () async {
      final svc = UnifiedFeatureService.instance;
      await svc.upsertFeatureValue(
        actorUserId: 'ahmed',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 50000,
      );

      // Owner isolation (AppRole.owner CANNOT access player data)
      expect(
        () => svc.getCurrentValue(
          viewerUserId: 'sys_owner',
          viewerRole: AppRole.owner,
          viewerKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );

      // Request -> notify -> approve -> revoke
      final req = await svc.sendShareRequest(
        requesterUserId: 'mohamed',
        requesterName: 'محمد',
        targetUserId: 'ahmed',
        targetName: 'أحمد',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        requestedLevel: 'view',
      );
      expect(svc.notifications, isNotEmpty);

      await svc.respondToShareRequest(
        requestId: req.id,
        responderUserId: 'ahmed',
        approve: true,
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'mohamed',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ).canView,
        isTrue,
      );

      // Cross-kingdom user denied even if same userId
      expect(
        svc.resolveAccess(
          viewerUserId: 'mohamed',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 999,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ).canView,
        isFalse,
      );

      // Revoke -> immediate loss + audit fields populated
      final activeGrant = svc.grants.first;
      await svc.revokeGrant(grantId: activeGrant.id, actorUserId: 'ahmed');
      expect(svc.grants.first.revokedAtUtc, isNotNull);
      expect(svc.grants.first.revokedByUserId, 'ahmed');
      expect(
        svc.resolveAccess(
          viewerUserId: 'mohamed',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ).canView,
        isFalse,
      );

      // Expired grant denied
      await svc.grantAccess(
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        granteeUserId: 'sara',
        granteeName: 'سارة',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        canView: true,
        expiresAtUtc: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'sara',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ).canView,
        isFalse,
      );

      // Explicit deny overrides positive grant
      await svc.grantAccess(
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        granteeUserId: 'ali',
        granteeName: 'علي',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        canView: true,
        canEditOthers: true,
      );
      await svc.grantAccess(
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        granteeUserId: 'ali',
        granteeName: 'علي',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        explicitDeny: true,
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'ali',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ).canView,
        isFalse,
      );
    });

    test('Scenario 5 & War vs General Separation & Permission Templates & UTC Timers', () async {
      final svc = UnifiedFeatureService.instance;

      await svc.upsertFeatureValue(
        actorUserId: 'ahmed',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 50000,
        contextType: FeatureContextType.general,
      );
      await svc.upsertFeatureValue(
        actorUserId: 'ahmed',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 12000,
        contextType: FeatureContextType.war,
        warId: 'war_1',
      );

      // General value remains 50,000 untouched by war entry
      final gen = svc.getCurrentValue(
        viewerUserId: 'ahmed',
        viewerRole: AppRole.player,
        viewerKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        contextType: FeatureContextType.general,
      );
      expect(gen?.canonicalValue, 50000);

      // Ranking respects privacy
      await svc.upsertFeatureValue(
        actorUserId: 'khaled',
        actorName: 'خالد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'khaled',
        ownerName: 'خالد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 90000,
      );
      final rankForAhmed = svc.getRanking(
        viewerUserId: 'ahmed',
        viewerRole: AppRole.player,
        kingdomNumber: 205,
        featureKey: 'gold_count',
      );
      final khaledRow = rankForAhmed.firstWhere((r) => r.ownerUserId == 'khaled');
      expect(khaledRow.isHiddenByPrivacy, isTrue);
      expect(khaledRow.currentValue, isNull);

      // Permission template applied to 2 players
      final tpl = svc.templates.first;
      await svc.applyPermissionTemplate(
        template: tpl,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        kingdomNumber: 205,
        targetUsers: [
          (userId: 'u1', name: 'لاعب 1'),
          (userId: 'u2', name: 'لاعب 2'),
        ],
      );
      expect(
        svc.resolveAccess(
          viewerUserId: 'u1',
          viewerRole: AppRole.player,
          viewerKingdomNumber: 205,
          ownerUserId: 'ahmed',
          ownerKingdomNumber: 205,
          featureKey: 'gold_count',
        ).canView,
        isTrue,
      );

      // UTC Timer transitions status based on server time
      final t0 = DateTime.utc(2026, 12, 5, 10, 0);
      final timer = await svc.createEventTimer(
        actorUserId: 'ahmed',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerKingdomNumber: 205,
        featureKey: 'active_marches',
        title: 'مسيرة هجوم',
        duration: const Duration(minutes: 5),
        startTimeUtc: t0,
      );
      expect(timer.resolvedStatus(t0.add(const Duration(minutes: 2))), 'active');
      expect(timer.resolvedStatus(t0.add(const Duration(minutes: 6))), 'completed');
    });

    testWidgets('GoldCountFeatureScreen & PermissionCenterScreen render and switch owner cleanly at 360px RTL', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final svc = UnifiedFeatureService.instance;
      await svc.upsertFeatureValue(
        actorUserId: 'ahmed',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 205,
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        ownerKingdomNumber: 205,
        featureKey: 'gold_count',
        rawInputValue: 50000,
      );
      await svc.grantAccess(
        ownerUserId: 'ahmed',
        ownerName: 'أحمد',
        granteeUserId: 'mohamed',
        granteeName: 'محمد',
        kingdomNumber: 205,
        featureKey: 'gold_count',
        canView: true,
        canEditOthers: false,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: GoldCountFeatureScreen(
              viewerUserId: 'mohamed',
              viewerUserName: 'محمد',
              viewerRole: AppRole.player,
              kingdomNumber: 205,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('feature_owner_switcher_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('switch_owner_ahmed')));
      await tester.pumpAndSettle();

      expect(find.text('50,000'), findsOneWidget);
      expect(find.text('عرض فقط'), findsOneWidget);
      expect(find.byKey(const Key('feature_edit_btn')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PermissionCenterScreen(
              currentUserId: 'ahmed',
              currentUserName: 'أحمد',
              kingdomNumber: 205,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('محمد • gold_count'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('محمد • gold_count'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Forward-only SQL migration 20261205000003 contains core tables, RPCs & Section 18 fixes', () {
      final file = File(
        'supabase/migrations/20261205000003_unified_feature_architecture_core.sql',
      );
      expect(file.existsSync(), isTrue);
      final sql = file.readAsStringSync();
      expect(sql, contains('CREATE TABLE IF NOT EXISTS public.player_feature_values'));
      expect(sql, contains('CREATE TABLE IF NOT EXISTS public.feature_audit_log'));
      expect(sql, contains('CREATE TABLE IF NOT EXISTS public.feature_event_timers'));
      expect(sql, contains('CREATE TABLE IF NOT EXISTS public.permission_templates'));
      expect(sql, contains('upsert_feature_value'));
      expect(sql, contains('p_data_owner_id IS NOT NULL AND p_data_owner_id <> v_uid'));
      expect(sql, contains('has_kingdom_management_access(v_demo_kingdom_id'));
    });
  });
}
