import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/evolution/models/expert_evolution_models.dart';
import 'package:intiqam_flutter/profile/models/player_inventory_catalog.dart';
import 'package:intiqam_flutter/profile/services/player_data_audit_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Phase 5: Extensible Architecture Foundation Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('1. InventoryFieldSpec validates safe types and distinguishes null vs 0', () {
      const optionalNum = InventoryFieldSpec(
        key: 'custom_stones',
        labelArabic: 'أحجار مخصصة',
        fieldType: SafePlayerFieldType.number,
        isRequired: false,
        minValue: 0,
        maxValue: 1000000,
        unit: 'حجر',
      );
      expect(optionalNum.validateValue(null), isNull);
      expect(optionalNum.validateValue(0), isNull);
      expect(optionalNum.validateValue(-1), isNotNull);

      const requiredSelect = InventoryFieldSpec(
        key: 'mode',
        labelArabic: 'الوضع',
        fieldType: SafePlayerFieldType.select,
        isRequired: true,
        selectOptions: ['A', 'B'],
      );
      expect(requiredSelect.validateValue(null), isNotNull);
      expect(requiredSelect.validateValue('C'), isNotNull);
      expect(requiredSelect.validateValue('A'), isNull);
    });

    test('2. PlayerDataAuditService logs null->0 transitions and isolates Owner', () async {
      final audit = PlayerDataAuditService();
      await audit.recordChange(
        PlayerDataChangeAuditEntry(
          id: 'chg-1',
          enteredByUserId: 'player-1',
          editedByUserId: 'player-1',
          editedAtUtc: DateTime.utc(2026, 12, 25, 18, 0),
          fieldKey: 'wheat_safe',
          previousValue: null,
          newValue: '0',
          changeSource: 'player_ui',
          dataVersion: 2,
        ),
        userId: 'player-1',
        kingdomNumber: 100,
      );

      final playerLogs = await audit.getChanges(
        callerRole: AppRole.player,
        userId: 'player-1',
        kingdomNumber: 100,
      );
      expect(playerLogs.length, 1);
      expect(playerLogs.first.previousValue, isNull);
      expect(playerLogs.first.newValue, '0');
      expect(playerLogs.first.dataVersion, 2);

      await expectLater(
        () => audit.getChanges(
          callerRole: AppRole.owner,
          userId: 'player-1',
          kingdomNumber: 100,
        ),
        throwsA(isA<UnauthorizedOperationException>()),
      );
    });

    test('3. EvolutionPlayerBindingSpec requires explicit mapping and preserves tableVersion & valueSource', () {
      const disabledOrImplicit = EvolutionPlayerBindingSpec(
        materialKey: 'star_stone',
        playerCategoryKey: '',
        playerFieldKey: 'star_stone',
        isEnabled: true,
      );
      expect(disabledOrImplicit.isValidExplicitBinding, isFalse);

      const explicitBinding = EvolutionPlayerBindingSpec(
        materialKey: 'star_stone',
        playerCategoryKey: 'enhancement_essence',
        playerFieldKey: 'star_stone_qty',
        isEnabled: true,
      );
      expect(explicitBinding.isValidExplicitBinding, isTrue);

      final result = EvolutionInventoryReachabilityEngine.calculateReachable(
        tableVersion: 7,
        valueSource: 'player_inventory_bound',
        currentLevel: 10,
        targetLevel: 12,
        publishedLevelSpecs: const [
          DevelopmentLevelCostSpec(level: 11, requiredMaterials: {'m1': 50}),
          DevelopmentLevelCostSpec(level: 12, requiredMaterials: {'m1': 100}),
        ],
        playerInventory: const {'m1': 80},
      );
      expect(result.tableVersion, 7);
      expect(result.valueSource, 'player_inventory_bound');
      expect(result.reachableLevel, 11);
      expect(result.missingForNextLevel['m1'], 70);
    });

    test('4. ExpertEvolutionTableRef preserves attribution metadata', () {
      final ref = ExpertEvolutionTableRef(
        tableId: 'tbl-1',
        title: 'مرجع تطوير',
        category: 'titan',
        tableVersion: 3,
        isAuthoredByExpert: false,
        authorName: 'خبير معتمد',
        sourceLabel: 'منقول من المصدر الرسمي',
        createdAtUtc: DateTime.utc(2026, 12, 25),
      );
      expect(ref.authorName, 'خبير معتمد');
      expect(ref.sourceLabel, 'منقول من المصدر الرسمي');
      expect(ref.tableVersion, 3);
    });
  });
}
