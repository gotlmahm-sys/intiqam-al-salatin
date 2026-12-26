import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/calculators/components/multiplier_input_field.dart';
import 'package:intiqam_flutter/coordinator/screens/coordinator_workspace_screen.dart';
import 'package:intiqam_flutter/features/services/unified_feature_service.dart';
import 'package:intiqam_flutter/core/widgets/keyboard_accessory_bar.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/owner/screens/owner_dashboard_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Forward-Only SQL Migration 20261204000007 Verification', () {
    test('contains all 4 required RLS and RPC fixes', () {
      final file = File(
        'supabase/migrations/20261204000007_fix_rls_snapshots_p2p_bootstrap_groups.sql',
      );
      expect(file.existsSync(), isTrue);
      final sql = file.readAsStringSync();

      // 1. Column-safe player_inventory_snapshots
      expect(sql, contains('USING (user_id = auth.uid())'));
      expect(sql, contains('get_scoped_inventory_snapshots'));
      expect(sql, contains("CASE WHEN v_can_resources THEN pis.resources_summary ELSE NULL::JSONB END"));
      expect(sql, contains("CASE WHEN v_can_speedups THEN pis.speedups_hours ELSE NULL::NUMERIC END"));

      // 2. P2P player-to-player data_share_requests
      expect(sql, contains('DROP POLICY IF EXISTS "dsr_insert_requester"'));
      expect(sql, contains("requested_level = 'view'"));
      expect(sql, contains('kingdom_memberships km_req'));

      // 3. Merge kingdom_feature_entitlements inside get_bootstrap_context()
      expect(sql, contains('LEFT JOIN public.kingdom_feature_entitlements kfe'));
      expect(sql, contains('COALESCE(kfe.is_enabled, TRUE)'));
      expect(sql, contains('COALESCE(kfe.allowed_roles, fd.allowed_roles)'));

      // 4. Groups, custom tables, opponents with kingdom_owner + delegated assistant_coordinator
      expect(sql, contains('has_kingdom_management_access'));
      expect(sql, contains("public.has_role('assistant_coordinator', p_kingdom_id)"));
      expect(sql, contains('ap.expires_at IS NULL OR ap.expires_at > now()'));
    });
  });

  group('Scoped Assistant Coordinator Feature Entitlements', () {
    test('assistantCoordinator is deny-by-default on player features unless explicitly granted', () async {
      final svc = UnifiedFeatureService.instance;
      svc.clearForTesting();
      final access = svc.resolveAccess(
        viewerUserId: 'assistant_1',
        viewerRole: AppRole.assistantCoordinator,
        viewerKingdomNumber: 1205,
        ownerUserId: 'p1',
        ownerKingdomNumber: 1205,
        featureKey: 'gold_count',
      );
      expect(access.canView, isFalse);
      expect(access.canEdit, isFalse);
    });
  });

  group('KeyboardAccessoryBar & Decimal Input Hardening', () {
    test('DecimalInputParser parses 1.5, 5.5, 2٫5 and rejects multiple decimals without silent 0', () {
      expect(DecimalInputParser.parse('1.5'), equals(1.5));
      expect(DecimalInputParser.parse('5.5'), equals(5.5));
      expect(DecimalInputParser.parse('٢٫٥'), equals(2.5));
      expect(DecimalInputParser.parse('1.5.2'), isNull);
      expect(DecimalInputParser.tryApplyDecimalMultiplier('1.5.2', 1000), isNull);
      expect(DecimalInputParser.tryApplyDecimalMultiplier('1.5', 1000), equals(1500));
    });

    test('SingleDecimalTextInputFormatter rejects second decimal separator', () {
      final formatter = SingleDecimalTextInputFormatter();
      const oldVal = TextEditingValue(text: '1.5');
      const secondDot = TextEditingValue(
        text: '1.5.2',
        selection: TextSelection.collapsed(offset: 5),
      );
      expect(formatter.formatEditUpdate(oldVal, secondDot).text, equals('1.5'));

      const arabicComma = TextEditingValue(
        text: '5٫5',
        selection: TextSelection.collapsed(offset: 3),
      );
      expect(
        formatter.formatEditUpdate(TextEditingValue.empty, arabicComma).text,
        equals('5.5'),
      );
    });

    testWidgets('MultiplierInputField multiplies 1.5 and 5.5 accurately', (tester) async {
      final ctrl = TextEditingController();
      int? lastVal;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MultiplierInputField(
              controller: ctrl,
              label: 'تسريعات',
              onChanged: (v) => lastVal = v,
            ),
          ),
        ),
      );

      // Select ألف (×1000) multiplier (2A Arabic unit decision)
      await tester.tap(find.text('×1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ألف'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '1.5');
      await tester.pump();
      expect(ctrl.text, equals('1500'));
      expect(lastVal, equals(1500));

      await tester.enterText(find.byType(TextFormField), '5٫5');
      await tester.pump();
      expect(ctrl.text, equals('5500'));
      expect(lastVal, equals(5500));
    });

    testWidgets('KeyboardAccessoryBar supports Prev/Next/Clear/Done without overflow at 360px', (tester) async {
      bool prevTapped = false;
      bool nextTapped = false;
      bool clearTapped = false;
      bool doneTapped = false;

      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: KeyboardAccessoryBar(
                onPrevious: () => prevTapped = true,
                onNext: () => nextTapped = true,
                onClear: () => clearTapped = true,
                onDone: () => doneTapped = true,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('keyboard_accessory_prev_btn')));
      await tester.tap(find.byKey(const Key('keyboard_accessory_next_btn')));
      await tester.tap(find.byKey(const Key('keyboard_accessory_clear_btn')));
      await tester.tap(find.byKey(const Key('keyboard_accessory_done_btn')));

      expect(prevTapped, isTrue);
      expect(nextTapped, isTrue);
      expect(clearTapped, isTrue);
      expect(doneTapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive & Localization Verification (360/390/430, RTL/LTR, Light/Dark)', () {
    for (final width in [360.0, 390.0, 430.0]) {
      for (final isDark in [false, true]) {
        for (final dir in [TextDirection.rtl, TextDirection.ltr]) {
          testWidgets(
            'Screens render cleanly at ${width.toInt()}px (${isDark ? "Dark" : "Light"}, ${dir.name})',
            (tester) async {
              tester.view.physicalSize = Size(width, 844);
              tester.view.devicePixelRatio = 1.0;
              addTearDown(tester.view.resetPhysicalSize);

              final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;

              // 1. Auth Screen: no project ID leak, no overflow
              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: Directionality(
                    textDirection: dir,
                    child: SupabaseAuthScreen(
                      onToggleTheme: () {},
                      isDarkMode: isDark,
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 100));
              expect(find.textContaining('ojvavmvpddswjbjxhjzh'), findsNothing);
              expect(tester.takeException(), isNull, reason: 'SupabaseAuthScreen overflow');

              // 2. Owner Dashboard: no AI_RULES leak, no tab clipping/overflow
              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: Directionality(
                    textDirection: dir,
                    child: OwnerDashboardScreen(
                      onToggleTheme: () {},
                      isDarkMode: isDark,
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 100));
              expect(find.textContaining('AI_RULES'), findsNothing);
              expect(tester.takeException(), isNull, reason: 'OwnerDashboardScreen overflow');

              // 3. Home Screen: no overflow
              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: Directionality(
                    textDirection: dir,
                    child: HomeScreen(
                      onToggleTheme: () {},
                      isDarkMode: isDark,
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 100));
              expect(tester.takeException(), isNull, reason: 'HomeScreen overflow');

              // 4. Coordinator Workspace Screen: no overflow
              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: Directionality(
                    textDirection: dir,
                    child: CoordinatorWorkspaceScreen(
                      onToggleTheme: () {},
                      isDarkMode: isDark,
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 100));
              expect(tester.takeException(), isNull, reason: 'CoordinatorWorkspaceScreen overflow');
            },
          );
        }
      }
    }
  });
}
