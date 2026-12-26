import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/features/services/dynamic_war_tables_service.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DynamicWarTablesService.instance.clearForTesting();
    await SupabaseAuthService().setSessionForTesting(
      const UserSessionState(
        userId: 'coord-persist-01',
        email: 'coord@intiqam.app',
        displayName: 'منسق الاختبار',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    await ActiveKingdomService.instance.setActiveKingdomForTesting(
      1205,
      role: AppRole.coordinator,
    );
  });

  group('DynamicWarTablesService Offline-First Persistence & Isolation', () {
    test('1. Groups, tables, links, templates, and opponent entries persist across reload', () async {
      final svc = DynamicWarTablesService.instance;

      final grp = svc.createGroup(
        warId: 'war_p5_1',
        name: 'فرقة الهجوم',
        sideType: DynamicTableType.kingdom,
        memberNames: const ['لاعب 1', 'لاعب 2'],
      );
      final tbl = await svc.createTable(
        warId: 'war_p5_1',
        kingdomNumber: 1205,
        name: 'جدول الخصوم 1',
        tableType: DynamicTableType.opponent,
        groupId: grp.id,
        columns: const [
          DynamicTableColumnDef(
            id: 'col_gold',
            featureKey: 'gold_count',
            columnLabel: 'الذهب',
            displayOrder: 1,
          ),
        ],
      );
      await svc.submitOpponentCellEntry(
        warId: 'war_p5_1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
        tableId: tbl.id,
        columnId: 'col_gold',
        rawInputValue: 50,
        overrideMultiplier: 1000,
        actorUserId: 'coord-persist-01',
        actorName: 'منسق الاختبار',
        isCoordinatorOrManager: true,
      );
      svc.linkPlayerToOpponent(
        warId: 'war_p5_1',
        kingdomPlayerId: 'player-1',
        kingdomPlayerName: 'لاعب 1',
        opponentId: 'opp_1',
        opponentName: 'خصم 1',
      );
      svc.createStatTemplate(
        name: 'قالب ذهب',
        featureKey: 'gold_count',
      );

      // Simulate restart by clearing in-memory lists and hydrating from storage
      svc.clearForTesting();
      expect(svc.groups, isEmpty);
      expect(svc.tables, isEmpty);

      await svc.hydrate(warId: 'war_p5_1', kingdomNumber: 1205);

      expect(svc.groups.length, 1);
      expect(svc.groups.first.name, 'فرقة الهجوم');
      expect(svc.groups.first.memberNames, ['لاعب 1', 'لاعب 2']);
      expect(svc.tables.length, 1);
      expect(svc.tables.first.name, 'جدول الخصوم 1');
      expect(svc.opponentEntries.length, 1);
      expect(svc.opponentEntries.first.canonicalValue, 50000);
      expect(svc.links.length, 1);
      expect(svc.templates.length, 1);
    });

    test('2. Kingdom isolation prevents leaking groups/tables across kingdoms', () async {
      final svc = DynamicWarTablesService.instance;
      svc.createGroup(
        warId: 'war_kd1205',
        name: 'مجموعة 1205',
        sideType: DynamicTableType.kingdom,
      );

      await ActiveKingdomService.instance.setActiveKingdomForTesting(
        9999,
        role: AppRole.coordinator,
      );
      svc.clearForTesting();
      await svc.hydrate(warId: 'war_kd9999', kingdomNumber: 9999);

      expect(svc.groups, isEmpty);
    });

    test('3. Assistant Coordinator column permissions enforce Default Deny and Explicit Deny', () async {
      final svc = DynamicWarTablesService.instance;
      final tbl = await svc.createTable(
        warId: 'war_perm_1',
        kingdomNumber: 1205,
        name: 'جدول الصلاحيات',
        tableType: DynamicTableType.kingdom,
        columns: [
          DynamicTableColumnDef(
            id: 'col_sec',
            featureKey: 'gold_count',
            columnLabel: 'الذهب',
            displayOrder: 1,
            columnPermissions: {
              'users': {
                'asst-allowed': {
                  'can_view': true,
                  'can_insert': true,
                  'revoked': false,
                  'explicit_deny': false,
                },
                'asst-denied': {
                  'can_view': true,
                  'explicit_deny': true,
                },
              },
            },
          ),
        ],
      );
      final col = tbl.columns.first;
      expect(
        svc.canActorPerformColumnOp(
          table: tbl,
          column: col,
          actorUserId: 'asst-allowed',
          operation: 'view',
        ),
        isTrue,
      );
      expect(
        svc.canActorPerformColumnOp(
          table: tbl,
          column: col,
          actorUserId: 'asst-denied',
          operation: 'view',
        ),
        isFalse,
      );
      expect(
        svc.canActorPerformColumnOp(
          table: tbl,
          column: col,
          actorUserId: 'asst-unknown',
          operation: 'view',
        ),
        isFalse,
      );
    });
  });
}
