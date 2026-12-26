import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  group('Phase 2 & 3: Quotas, Invites, FeatureRegistry & Evolution Targeting', () {
    test('UnifiedFeatureService controls kingdom feature flags and owner isolation', () async {
      final registry = UnifiedFeatureService.instance;
      registry.clearForTesting();
      expect(
        registry.isFeatureEnabledForKingdom(kingdomNumber: 1001, featureKey: 'gold_count'),
        isTrue,
      );
      await registry.setKingdomFeatureEnabled(
        kingdomNumber: 1001,
        featureKey: 'gold_count',
        enabled: false,
      );
      expect(
        registry.isFeatureEnabledForKingdom(kingdomNumber: 1001, featureKey: 'gold_count'),
        isFalse,
      );
      expect(
        registry.isFeatureEnabledForKingdom(kingdomNumber: 1002, featureKey: 'gold_count'),
        isTrue,
      );
    });

    test('EvolutionTable targeting filters by kingdomNumber and playerId + preserves isVisible', () async {
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'owner-1',
          email: 'owner@test.com',
          primaryRole: AppRole.owner,
          isOwner: true,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );
      final repo = LocalEvolutionTableRepository();
      final now = DateTime.now();

      const hiddenField = TableFieldDefinition(
        id: 'internal_notes',
        label: 'ملاحظة داخلية',
        dataType: FieldDataType.text,
        isVisible: false,
      );
      const visibleField = TableFieldDefinition(
        id: 'current_level',
        label: 'المستوى الحالي',
        dataType: FieldDataType.integer,
        isVisible: true,
      );

      final tableK1001 = EvolutionTable(
        id: 'tbl_k1001',
        categoryId: 'cat_buildings',
        tableName: 'جدول مملكة 1001 فقط',
        evolutionType: 'مباني',
        publisherName: 'المالك',
        ownerUserId: 'owner-1',
        status: EvolutionTableStatus.published,
        resources: const ['لهب'],
        rates: [EvolutionRate(id: 'r0', name: 'بدون', discountPercentage: 0)],
        rows: [
          EvolutionTableRow(level: 1, costs: const {'لهب': 100}),
          EvolutionTableRow(level: 2, costs: const {'لهب': 200}),
        ],
        fieldDefinitions: const [hiddenField, visibleField],
        targetKingdomNumbers: const [1001],
        targetPlayerIds: const [],
        createdAt: now,
        updatedAt: now,
      );

      final tablePlayerOnly = tableK1001.copyWith(
        id: 'tbl_player_vip',
        tableName: 'جدول لاعب محدد',
        targetKingdomNumbers: const [],
        targetPlayerIds: const ['player-special'],
      );

      await repo.saveTable(tableK1001);
      await repo.saveTable(tablePlayerOnly);

      // Switch to player session to verify targeting filter
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'player-regular',
          email: 'player@test.com',
          primaryRole: AppRole.player,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );

      final forK1001 = await repo.getPublishedTables(
        kingdomNumber: 1001,
        playerId: 'player-regular',
      );
      expect(forK1001.any((t) => t.id == 'tbl_k1001'), isTrue);
      expect(forK1001.any((t) => t.id == 'tbl_player_vip'), isFalse);

      final forK1002Special = await repo.getPublishedTables(
        kingdomNumber: 1002,
        playerId: 'player-special',
      );
      expect(forK1002Special.any((t) => t.id == 'tbl_k1001'), isFalse);
      expect(forK1002Special.any((t) => t.id == 'tbl_player_vip'), isTrue);

      final stored = forK1001.firstWhere((t) => t.id == 'tbl_k1001');
      expect(stored.fieldDefinitions.where((f) => f.isVisible).length, 1);
      expect(stored.fieldDefinitions.where((f) => !f.isVisible).length, 1);
    });

    test('KingdomOwner cannot issue owner, kingdom_owner, or assistant invitations', () async {
      final auth = SupabaseAuthService.instance;
      await auth.setSessionForTesting(
        const UserSessionState(
          userId: 'ko-1',
          email: 'ko@test.com',
          primaryRole: AppRole.kingdomOwner,
          isOwner: false,
          accountStatus: AccountStatus.active,
          rawRoles: [],
        ),
      );

      expect(
        () => auth.createInvitation(kingdomId: '1001', targetRole: 'owner'),
        throwsArgumentError,
      );
      expect(
        () => auth.createInvitation(
          kingdomId: '1001',
          targetRole: 'kingdom_owner',
        ),
        throwsStateError,
      );
      expect(
        () => auth.createInvitation(
          kingdomId: '1001',
          targetRole: 'assistant_kingdom',
        ),
        throwsArgumentError,
      );
    });
  });
}
