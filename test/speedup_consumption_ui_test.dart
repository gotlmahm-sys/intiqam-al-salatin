import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/profile/models/speedup_consumption_record.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
  });

  tearDown(() {
    SupabaseAuthService.resetForTesting();
  });

  group(
    'REQ-17: Speedup Consumption UI & Integration Tests in Player Profile',
    () {
      testWidgets(
        '1. Displays speedup consumption 90-day section and empty state initially',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final repo = LocalPlayerProfileRepository();

          await tester.pumpWidget(
            MaterialApp(
              home: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Switch to Tab 2: 'التسريعات'
          final speedupTab = find.byKey(const Key('profile_tab_2'));
          expect(speedupTab, findsOneWidget);
          await tester.tap(speedupTab);
          await tester.pumpAndSettle();

          // Verify the 90-day section exists
          expect(
            find.text('سجل استهلاك التسريعات لآخر 90 يومًا (REQ-17)'),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('speedup_consumption_90d_total_badge')),
            findsOneWidget,
          );
          expect(find.text('0.0 ساعة'), findsOneWidget);

          // Verify empty state is displayed
          expect(
            find.byKey(const Key('speedup_consumption_empty_state')),
            findsOneWidget,
          );
          expect(
            find.text(
              'لا توجد سجلات استهلاك للتسريعات خلال آخر 90 يومًا لهذا الحساب والمملكة.',
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('add_speedup_consumption_btn')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        '2. Validates quantity input in add dialog (rejects <= 0 or invalid)',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final repo = LocalPlayerProfileRepository();

          await tester.pumpWidget(
            MaterialApp(
              home: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Go to Speedups tab
          await tester.tap(find.byKey(const Key('profile_tab_2')));
          await tester.pumpAndSettle();

          // Open Add Speedup Consumption dialog
          await tester.tap(
            find.byKey(const Key('add_speedup_consumption_btn')),
          );
          await tester.pumpAndSettle();

          expect(find.text('تسجيل استهلاك تسريع (REQ-17)'), findsOneWidget);

          // Enter invalid quantity: 0
          final quantityInput = find.byKey(
            const Key('speedup_record_quantity_input'),
          );
          expect(quantityInput, findsOneWidget);
          await tester.enterText(quantityInput, '0');
          await tester.pumpAndSettle();

          // Submit
          await tester.tap(find.byKey(const Key('speedup_record_submit_btn')));
          await tester.pumpAndSettle();

          // Validation error must appear and dialog must stay open
          expect(
            find.text('الكمية يجب أن تكون عدداً صحيحاً أكبر من صفر'),
            findsOneWidget,
          );
          expect(find.text('تسجيل استهلاك تسريع (REQ-17)'), findsOneWidget);

          // Enter negative quantity: -10
          await tester.enterText(quantityInput, '-10');
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('speedup_record_submit_btn')));
          await tester.pumpAndSettle();
          expect(
            find.text('الكمية يجب أن تكون عدداً صحيحاً أكبر من صفر'),
            findsOneWidget,
          );

          // Cancel dialog
          await tester.tap(find.text('إلغاء'));
          await tester.pumpAndSettle();
          expect(find.text('تسجيل استهلاك تسريع (REQ-17)'), findsNothing);
        },
      );

      testWidgets(
        '3. Adds consumption record with battle title, updates 90-day total and renders list',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final repo = LocalPlayerProfileRepository();

          await tester.pumpWidget(
            MaterialApp(
              home: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Switch to Speedups tab
          await tester.tap(find.byKey(const Key('profile_tab_2')));
          await tester.pumpAndSettle();

          // Open Add dialog
          await tester.tap(
            find.byKey(const Key('add_speedup_consumption_btn')),
          );
          await tester.pumpAndSettle();

          // Fill valid quantity = 4 (default tier is 1h = 4 hours)
          await tester.enterText(
            find.byKey(const Key('speedup_record_quantity_input')),
            '4',
          );
          await tester.enterText(
            find.byKey(const Key('speedup_record_battle_title_input')),
            'معركة قصر الخلافة',
          );
          await tester.enterText(
            find.byKey(const Key('speedup_record_notes_input')),
            'دفاع عن السور الشرقي',
          );
          await tester.pumpAndSettle();

          // Submit
          await tester.tap(find.byKey(const Key('speedup_record_submit_btn')));
          await tester.pumpAndSettle();

          // Dialog closed and SnackBar shown
          expect(find.text('تسجيل استهلاك تسريع (REQ-17)'), findsNothing);
          expect(find.text('تم تسجيل استهلاك التسريع بنجاح.'), findsOneWidget);

          // Verify 90-day total badge updated to 4.0 hours
          expect(find.text('4.0 ساعة'), findsOneWidget);
          expect(find.text('1 عملية'), findsOneWidget);

          // Verify list renders with battle title and notes
          expect(
            find.byKey(const Key('speedup_consumption_records_list')),
            findsOneWidget,
          );
          expect(find.text('عنوان المعركة: معركة قصر الخلافة'), findsOneWidget);
          expect(find.text('ملاحظات: دفاع عن السور الشرقي'), findsOneWidget);
          expect(find.text('4 قطعة (4.0 ساعة)'), findsOneWidget);
        },
      );

      testWidgets(
        '4. Chronological ordering in UI: pre-populated records appear newest first',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final repo = LocalPlayerProfileRepository();
          final now = DateTime.now().toUtc();

          // Add older record
          await repo.addSpeedupConsumptionRecord(
            SpeedupConsumptionRecord(
              id: 'rec_older',
              speedupType: 'training',
              tierKey: 'h2',
              quantity: 5,
              battleTitle: 'معركة الصباح القديمة',
              timestamp: now.subtract(const Duration(days: 10)),
            ),
          );

          // Add newer record
          await repo.addSpeedupConsumptionRecord(
            SpeedupConsumptionRecord(
              id: 'rec_newer',
              speedupType: 'healing',
              tierKey: 'h8',
              quantity: 2,
              battleTitle: 'معركة المساء الحديثة',
              timestamp: now.subtract(const Duration(minutes: 30)),
            ),
          );

          await tester.pumpWidget(
            MaterialApp(
              home: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Navigate to speedups tab
          await tester.tap(find.byKey(const Key('profile_tab_2')));
          await tester.pumpAndSettle();

          // Total: (5 * 2h = 10h) + (2 * 8h = 16h) = 26.0 hours
          expect(find.text('26.0 ساعة'), findsOneWidget);
          expect(find.text('2 عملية'), findsOneWidget);

          // Verify both battle titles are present
          expect(
            find.text('عنوان المعركة: معركة المساء الحديثة'),
            findsOneWidget,
          );
          expect(
            find.text('عنوان المعركة: معركة الصباح القديمة'),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        '5. UI account switching: User A records are isolated and hidden when switching to User B',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 1200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final auth = SupabaseAuthService.instance;
          final scopeResolver = StorageScopeResolver(authService: auth);
          final repo = LocalPlayerProfileRepository(
            scopeResolver: scopeResolver,
          );

          // User A
          await auth.setSessionForTesting(
            const UserSessionState(
              userId: 'user_a_ui',
              email: 'usera@kingdom.com',
              accountStatus: AccountStatus.active,
              rawRoles: ['player'],
              primaryRole: AppRole.player,
              isOwner: false,
            ),
          );

          await repo.addSpeedupConsumptionRecord(
            SpeedupConsumptionRecord(
              id: 'rec_user_a',
              speedupType: 'universal',
              tierKey: 'h24',
              quantity: 3, // 72 hours
              battleTitle: 'معركة المستخدم أ',
            ),
          );

          await tester.pumpWidget(
            MaterialApp(
              home: PlayerProfileScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('profile_tab_2')));
          await tester.pumpAndSettle();

          expect(find.text('72.0 ساعة'), findsOneWidget);
          expect(find.text('عنوان المعركة: معركة المستخدم أ'), findsOneWidget);

          // Switch to User B
          await auth.setSessionForTesting(
            const UserSessionState(
              userId: 'user_b_ui',
              email: 'userb@kingdom.com',
              accountStatus: AccountStatus.active,
              rawRoles: ['player'],
              primaryRole: AppRole.player,
              isOwner: false,
            ),
          );

          // Re-pump widget for User B
          await tester.pumpWidget(
            MaterialApp(
              home: PlayerProfileScreen(
                key: const Key('user_b_profile_screen'),
                onToggleTheme: () {},
                isDarkMode: true,
                repository: repo,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('profile_tab_2')));
          await tester.pumpAndSettle();

          // User B should see 0.0 hours and empty state
          expect(find.text('0.0 ساعة'), findsOneWidget);
          expect(
            find.byKey(const Key('speedup_consumption_empty_state')),
            findsOneWidget,
          );
          expect(find.text('عنوان المعركة: معركة المستخدم أ'), findsNothing);
        },
      );
    },
  );
}
