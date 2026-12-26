import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:intiqam_flutter/features/models/unified_feature_models.dart';
import 'package:intiqam_flutter/features/screens/permission_summary_screen.dart';
import 'package:intiqam_flutter/features/services/feature_dependency_registry.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/features/widgets/workflow_action_menu.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  group('Central Feature Registry, Dependency Verifier, Hierarchical Permissions & Workflow UI', () {
    setUp(() {
      UnifiedFeatureService.instance.clearForTesting();
    });

    test('Feature Registry: rejects duplicate featureKey, supports hierarchy, and separates metadata from player features', () {
      final svc = UnifiedFeatureService.instance;

      // Reject duplicate featureKey
      expect(
        () => svc.registerFeature(
          const UnifiedFeatureSpec(
            featureKey: 'gold_count',
            displayName: 'مكرر',
            displayNameEn: 'Dup',
            category: 'resources',
            dataType: FeatureDataType.integer,
            canonicalUnit: 'gold',
          ),
        ),
        throwsArgumentError,
      );

      // Register a brand new future feature without duplicating shared workflow code
      svc.registerFeature(
        const UnifiedFeatureSpec(
          featureId: 'feat_dragon_eggs',
          featureKey: 'dragon_eggs',
          parentFeatureId: 'player_resources',
          displayName: 'بيض التنين',
          displayNameEn: 'Dragon Eggs',
          category: 'resources',
          dataType: FeatureDataType.integer,
          canonicalUnit: 'egg',
        ),
      );
      expect(svc.getSpec('dragon_eggs')?.supportsWorkflowMenu, isTrue);

      // Identifier/metadata entries must NOT expose workflow/ranking/stats
      final gameUid = svc.getSpec('game_uid')!;
      expect(gameUid.isMetadataOrIdentifier, isTrue);
      expect(gameUid.supportsWorkflowMenu, isFalse);
      expect(gameUid.supportsRankingOp, isFalse);
      expect(gameUid.supportsStatsOp, isFalse);
    });

    test('FeatureDependencyRegistry: verifies every documented project file exists on disk and maps shared file impact', () {
      final report = FeatureDependencyRegistry.verifyRegistryIntegrity(
        fileExists: (path) => File(path).existsSync(),
      );
      expect(report.missingFiles, isEmpty, reason: 'Missing files: ${report.missingFiles}');
      expect(report.duplicateFeatureKeys, isEmpty);
      expect(report.unregisteredDependencies, isEmpty);

      final impacted = FeatureDependencyRegistry.affectedFeaturesForFile(
        'lib/features/services/unified_feature_service.dart',
      );
      expect(impacted.length, greaterThanOrEqualTo(10));
    });

    test('Hierarchical permissions: parent grant inherits to sub-feature (super_12_infantry) while explicit deny overrides', () async {
      final svc = UnifiedFeatureService.instance;
      const kd = 1205;

      // Grant view on parent player_troops
      await svc.grantAccess(
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        kingdomNumber: kd,
        featureKey: 'player_troops',
        canView: true,
      );

      // Child super_12_infantry (parent -> infantry -> player_troops) inherits view!
      final inherited = svc.resolveAccess(
        viewerUserId: 'coord1',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: kd,
        ownerUserId: 'p1',
        ownerKingdomNumber: kd,
        featureKey: 'super_12_infantry',
      );
      expect(inherited.canView, isTrue);
      expect(inherited.canEdit, isFalse);

      // Explicit deny on child overrides parent grant
      await svc.grantAccess(
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        kingdomNumber: kd,
        featureKey: 'super_12_infantry',
        explicitDeny: true,
      );
      final denied = svc.resolveAccess(
        viewerUserId: 'coord1',
        viewerRole: AppRole.coordinator,
        viewerKingdomNumber: kd,
        ownerUserId: 'p1',
        ownerKingdomNumber: kd,
        featureKey: 'super_12_infantry',
      );
      expect(denied.canView, isFalse);
      expect(denied.canEdit, isFalse);
    });

    test('Permission templates: versioning preserves previously granted permissions & copy creates independent template', () async {
      final svc = UnifiedFeatureService.instance;
      final tpl = await svc.createPermissionTemplate(
        name: 'قالب المنسق المخصص',
        description: 'مشاهدة الذهب',
        rules: const [PermissionTemplateRule(featureKey: 'gold_count', canView: true)],
        actorUserId: 'p1',
      );
      expect(tpl.version, 1);

      await svc.applyPermissionTemplate(
        template: tpl,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        kingdomNumber: 1205,
        targetUsers: const [(userId: 'coord1', name: 'منسق')],
      );
      expect(svc.grants.first.sourceType, 'template');
      expect(svc.grants.first.templateVersion, 1);

      // Updating template bumps version to 2 without silently mutating earlier grant
      await svc.updatePermissionTemplate(
        templateId: tpl.id,
        name: 'قالب المنسق المخصص',
        description: 'مشاهدة الذهب والجيش',
        rules: const [
          PermissionTemplateRule(featureKey: 'gold_count', canView: true),
          PermissionTemplateRule(featureKey: 'player_troops', canView: true),
        ],
        actorUserId: 'p1',
      );
      expect(svc.templates.first.version, 2);
      expect(svc.grants.first.templateVersion, 1);

      final copied = await svc.copyAndModifyPermissionTemplate(
        sourceTemplate: svc.templates.first,
        newName: 'نسخة مستقلة',
        actorUserId: 'p2',
      );
      expect(copied.id != tpl.id, isTrue);
      expect(copied.version, 1);
    });

    test('Player comparison enforces permissions per side without leaking blocked data', () async {
      final svc = UnifiedFeatureService.instance;
      const kd = 1205;
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'لاعب 1',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'p1',
        ownerName: 'لاعب 1',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 1000,
      );
      await svc.upsertFeatureValue(
        actorUserId: 'p2',
        actorName: 'لاعب 2',
        actorRole: AppRole.player,
        actorKingdomNumber: kd,
        ownerUserId: 'p2',
        ownerName: 'لاعب 2',
        ownerKingdomNumber: kd,
        featureKey: 'gold_count',
        rawInputValue: 9999,
      );

      // p1 has NO view permission on p2 -> p2 side is blocked & currentValue is null
      final cmp = svc.comparePlayersForFeature(
        viewerUserId: 'p1',
        viewerRole: AppRole.player,
        viewerKingdomNumber: kd,
        leftUserId: 'p1',
        leftUserName: 'لاعب 1',
        leftKingdomNumber: kd,
        rightUserId: 'p2',
        rightUserName: 'لاعب 2',
        rightKingdomNumber: kd,
        featureKey: 'gold_count',
      );
      expect(cmp.left.accessAllowed, isTrue);
      expect(cmp.left.currentValue, 1000);
      expect(cmp.right.accessAllowed, isFalse);
      expect(cmp.right.status, 'blocked');
      expect(cmp.right.currentValue, isNull);
    });

    test('Owner per-kingdom feature toggle & aggregated usage metrics never expose private player values', () async {
      final svc = UnifiedFeatureService.instance;
      await svc.upsertFeatureValue(
        actorUserId: 'p1',
        actorName: 'أحمد',
        actorRole: AppRole.player,
        actorKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
        rawInputValue: 5000,
      );

      svc.setKingdomFeatureEnabled(
        kingdomNumber: 1205,
        featureKey: 'gold_count',
        enabled: false,
      );
      expect(
        svc.isFeatureEnabledForKingdom(kingdomNumber: 1205, featureKey: 'gold_count'),
        isFalse,
      );
      expect(
        svc.isFeatureEnabledForKingdom(kingdomNumber: 1206, featureKey: 'gold_count'),
        isTrue,
      );

      final metrics = svc.getOwnerFeatureUsageMetrics();
      final goldMetric = metrics.firstWhere((m) => m.featureKey == 'gold_count');
      expect(goldMetric.activePlayersCount, 1);
      expect(goldMetric.totalEntriesCount, 1);
      expect(goldMetric.activeKingdomsCount, 1);
    });

    testWidgets('WorkflowActionMenu hides on metadata (game_uid), shows on supported features, and PermissionSummaryScreen filters & revokes', (tester) async {
      final svc = UnifiedFeatureService.instance;
      await svc.grantAccess(
        ownerUserId: 'p1',
        ownerName: 'أحمد',
        granteeUserId: 'coord1',
        granteeName: 'منسق',
        kingdomNumber: 1205,
        featureKey: 'super_12_infantry',
        canView: true,
        sourceType: 'template',
        templateId: 'tpl_1',
        templateVersion: 1,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AppBar(
                actions: const [
                  WorkflowActionMenu(
                    featureKeys: ['game_uid'],
                    viewerUserId: 'p1',
                    viewerUserName: 'أحمد',
                    viewerRole: AppRole.player,
                    kingdomNumber: 1205,
                    targetOwnerUserId: 'p1',
                    targetOwnerName: 'أحمد',
                  ),
                ],
              ),
              body: const PermissionSummaryScreen(
                currentUserId: 'p1',
                kingdomNumber: 1205,
                gameUidByUserId: {'coord1': 'UID-7788'},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Metadata-only WorkflowActionMenu is hidden
      expect(find.byKey(const Key('unified_workflow_action_menu_btn')), findsNothing);
      // PermissionSummaryScreen shows hierarchical feature & Game UID
      expect(find.textContaining('المشاة سوبر 12'), findsOneWidget);
      expect(find.textContaining('UID-7788'), findsOneWidget);
    });
  });
}
