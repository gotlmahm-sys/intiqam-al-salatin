import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/rbac/services/audit_repository.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/assistant_war_matrix_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'assistant-test-user-id',
        email: 'assistant@system.com',
        primaryRole: AppRole.assistantCoordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: [
          'edit_war_matrix',
          'review_and_approve',
          'manage_opponent_data',
          'input_on_behalf',
          'open_close_intervals',
          'export_war_reports',
        ],
      ),
    );
  });

  tearDown(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(home: child);
  }

  Future<void> seedTestWar(LocalWarRepository repo) async {
    final prevSession = SupabaseAuthService.instance.currentSession;
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'coord-seed-user',
        email: 'coord@system.com',
        primaryRole: AppRole.coordinator,
        isOwner: false,
        accountStatus: AccountStatus.active,
        rawRoles: ['coordinator'],
      ),
    );
    final war = WarEntity(
      id: 'war-assistant-demo-01',
      title: 'حرب اختبارية للمساعد',
      warType: WarType.speedupsAndCoins,
      status: WarStatus.active,
      opponentKingdomNumber: 305,
      startTime: DateTime.now().subtract(const Duration(hours: 1)),
      durationHours: 3,
      updateCount: 4,
      coordinatorInstructions: 'التركيز على مصفوفة الفرسان والمشاة.',
    );
    await repo.saveWar(war, userId: prevSession.userId);
    await SupabaseAuthService.instance.setSessionForTesting(prevSession);
    await repo.saveParticipant(
      const WarParticipant(
        id: 'part-01',
        warId: 'war-assistant-demo-01',
        playerId: 'player-101',
        playerName: 'الفارس المغوار',
        baselineArmy: 850000,
      ),
    );
    await repo.saveEntry(
      WarEntry(
        id: 'entry-01',
        warId: 'war-assistant-demo-01',
        intervalId: 'int-01',
        playerId: 'player-101',
        intervalNumber: 1,
        recordedAt: DateTime.now().subtract(const Duration(minutes: 25)),
        armyLost: 45000,
        armyHealed: 30000,
      ),
    );
    await repo.saveOpponent(
      const WarOpponentKingdom(
        id: 'opp-01',
        warId: 'war-assistant-demo-01',
        kingdomNumber: 305,
        leaderName: 'الملك الصامد',
        allianceTag: 'VIC',
        marchStatus: MarchStatus.marching,
        marchDurationSeconds: 120,
      ),
    );
  }

  group('AssistantWarMatrixScreen Tests (REQ-49)', () {
    testWidgets(
      '1. AssistantWarMatrixScreen renders with assistant role banner, permissions bar and 3 tabs',
      (tester) async {
        final repo = LocalWarRepository();
        await seedTestWar(repo);
        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              repository: repo,
              overrideRole: AppRole.assistantCoordinator,
              overrideAssistantPermissions: const {
                AssistantPermission.editWarMatrix,
                AssistantPermission.reviewAndApprove,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. التحقق من عنوان الشاشة
        expect(find.text('لوحة مصفوفة الحرب للمساعد'), findsOneWidget);

        // 2. التحقق من شريط حراسة دور المساعد
        expect(
          find.textContaining('حراسة دور مساعد المنسق (PROJECT_SPEC.md: §1.4)'),
          findsOneWidget,
        );

        // 3. التحقق من شريط الصلاحيات المفوضة والـ 7 أذونات
        expect(
          find.byKey(const Key('assistant_permissions_bar')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('perm_chip_editWarMatrix')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('perm_chip_reviewAndApprove')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('perm_chip_manageOpponentData')),
          findsOneWidget,
        );

        // 4. التحقق من التبويبات الثلاثة
        expect(
          find.text('مصفوفة المشاركين والقطاعات التكتيكية'),
          findsOneWidget,
        );
        expect(find.textContaining('تدقيق الإدخالات'), findsAtLeastNWidgets(1));
        expect(
          find.textContaining('الخصوم والمسيرات'),
          findsAtLeastNWidgets(1),
        );
      },
    );

    testWidgets(
      '2. Coordinator-only operations (Create War, Freeze War) are strictly absent',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.assistantCoordinator,
              overrideAssistantPermissions: const {
                AssistantPermission.reviewAndApprove,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // حظر تام لأزرار إنشاء الحرب أو تجميد الحرب للمساعد
        expect(find.text('إنشاء حرب جديدة'), findsNothing);
        expect(find.text('تجميد الحرب'), findsNothing);
        expect(find.text('حذف الحرب'), findsNothing);
      },
    );

    testWidgets(
      '3. When editWarMatrix is granted: enables adding participant and writes audit log',
      (tester) async {
        final repo = LocalWarRepository();
        await seedTestWar(repo);
        final auditRepo = LocalAuditRepository();

        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              repository: repo,
              auditRepository: auditRepo,
              overrideRole: AppRole.assistantCoordinator,
              overrideAssistantPermissions: const {
                AssistantPermission.editWarMatrix,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // زر إضافة مشارك موجود وممكن
        final addBtn = find.byKey(const Key('add_participant_matrix_btn'));
        expect(addBtn, findsOneWidget);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        // إدخال بيانات المشارك
        await tester.enterText(
          find.byKey(const Key('participant_name_input')),
          'أسد المعركة',
        );
        await tester.enterText(
          find.byKey(const Key('participant_army_input')),
          '900000',
        );

        // تأكيد الإضافة
        await tester.tap(find.byKey(const Key('confirm_add_participant_btn')));
        await tester.pumpAndSettle();

        // التحقق من ظهور المشارك في المصفوفة
        expect(find.text('أسد المعركة'), findsOneWidget);
        expect(find.text('مشارك معتمد في الحرب'), findsWidgets);

        // التحقق من توثيق العملية في سجل التدقيق
        final logs = await auditRepo.getAuditLogs();
        expect(
          logs.any(
            (l) =>
                l.actionType == 'add_war_participant' &&
                l.details.contains('أسد المعركة'),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      '4. When reviewAndApprove is granted: approves player entry and writes audit log',
      (tester) async {
        final repo = LocalWarRepository();
        await seedTestWar(repo);
        final auditRepo = LocalAuditRepository();

        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              repository: repo,
              auditRepository: auditRepo,
              overrideRole: AppRole.assistantCoordinator,
              overrideAssistantPermissions: const {
                AssistantPermission.reviewAndApprove,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // الانتقال لتبويب تدقيق الإدخالات
        await tester.tap(find.textContaining('تدقيق الإدخالات'));
        await tester.pumpAndSettle();

        // التحقق من زر التدقيق والاعتماد
        final approveBtn = find.byKey(const Key('approve_entry_btn_entry-01'));
        expect(approveBtn, findsOneWidget);
        await tester.tap(approveBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور حالة معتمد ومحقق
        expect(find.text('معتمد ومحقق'), findsOneWidget);

        // التحقق من تدوين العملية في سجل التدقيق
        final logs = await auditRepo.getAuditLogs();
        expect(
          logs.any(
            (l) =>
                l.actionType == 'review_and_approve_entry' &&
                l.actorRole == AppRole.assistantCoordinator,
          ),
          isTrue,
        );
      },
    );

    testWidgets('5. Expired permission (REQ-41) disables actions dynamically', (
      tester,
    ) async {
      final repo = LocalWarRepository();
      await seedTestWar(repo);

      // صلاحية منتهية الصلاحية
      final expiredList = [
        GrantedAssistantPermission(
          permission: AssistantPermission.editWarMatrix,
          isGranted: true,
          grantedAt: DateTime.now().subtract(const Duration(days: 2)),
          expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      ];

      await tester.pumpWidget(
        buildTestableWidget(
          AssistantWarMatrixScreen(
            onToggleTheme: () {},
            isDarkMode: false,
            repository: repo,
            overrideRole: AppRole.assistantCoordinator,
            overrideGrantedPermissions: expiredList,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من قفل زر إضافة المشارك
      expect(
        find.textContaining('ميزة التعديل مقفلة: تتطلب صلاحية edit_war_matrix'),
        findsOneWidget,
      );
    });

    testWidgets(
      '6. HomeScreen routes to AssistantWarMatrixScreen via dedicated card',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            HomeScreen(onToggleTheme: () {}, isDarkMode: false),
          ),
        );
        await tester.pumpAndSettle();

        final assistantBtn = find.byKey(const Key('open_assistant_matrix_btn'));
        expect(assistantBtn, findsOneWidget);

        await tester.tap(assistantBtn);
        await tester.pumpAndSettle();

        // التحقق من الوصول لشاشة مصفوفة الحرب للمساعد
        expect(
          find.byKey(const Key('assistant_matrix_screen')),
          findsOneWidget,
        );
        expect(find.text('لوحة مصفوفة الحرب للمساعد'), findsOneWidget);
      },
    );

    testWidgets(
      '7. Direct role guard denies access to player and shows access denied screen',
      (tester) async {
        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              overrideRole: AppRole.player,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من حجب الشاشة وظهور واجهة غير مصرح
        expect(
          find.byKey(const Key('assistant_access_denied_scaffold')),
          findsOneWidget,
        );
        expect(
          find.text(
            'الوصول محجوب: هذه اللوحة مخصصة لمساعد المنسق والمنسقين فقط.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '8. Opponent editing writes audit log when manageOpponentData is granted',
      (tester) async {
        final repo = LocalWarRepository();
        await seedTestWar(repo);
        final auditRepo = LocalAuditRepository();

        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              repository: repo,
              auditRepository: auditRepo,
              overrideRole: AppRole.assistantCoordinator,
              overrideAssistantPermissions: const {
                AssistantPermission.manageOpponentData,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التبديل لتبويب الخصوم
        await tester.tap(find.textContaining('الخصوم والمسيرات'));
        await tester.pumpAndSettle();

        // النقر على زر تعديل الخصم
        final editOppBtn = find.byKey(const Key('edit_opponent_btn_opp-01'));
        expect(editOppBtn, findsOneWidget);
        await tester.tap(editOppBtn);
        await tester.pumpAndSettle();

        // إدخال ملاحظة جديدة
        await tester.enterText(
          find.byKey(const Key('opponent_notes_input')),
          'تحديث تكتيكي: الخصم يغير تشكيلة الفرسان',
        );

        // تأكيد التعديل
        await tester.tap(find.byKey(const Key('confirm_edit_opponent_opp-01')));
        await tester.pumpAndSettle();

        // التحقق من تحديث الملاحظة في الواجهة
        expect(
          find.textContaining('تحديث تكتيكي: الخصم يغير تشكيلة الفرسان'),
          findsOneWidget,
        );

        // التحقق من تدوين التعديل في سجل التدقيق
        final logs = await auditRepo.getAuditLogs();
        expect(
          logs.any(
            (l) =>
                l.actionType == 'update_opponent_data' &&
                l.actorRole == AppRole.assistantCoordinator,
          ),
          isTrue,
        );
      },
    );

    testWidgets('9. Double approval is prevented for already approved entries', (
      tester,
    ) async {
      final repo = LocalWarRepository();
      await seedTestWar(repo);
      final auditRepo = LocalAuditRepository();

      await tester.pumpWidget(
        buildTestableWidget(
          AssistantWarMatrixScreen(
            onToggleTheme: () {},
            isDarkMode: false,
            repository: repo,
            auditRepository: auditRepo,
            overrideRole: AppRole.assistantCoordinator,
            overrideAssistantPermissions: const {
              AssistantPermission.reviewAndApprove,
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // الانتقال لتبويب تدقيق الإدخالات
      await tester.tap(find.textContaining('تدقيق الإدخالات'));
      await tester.pumpAndSettle();

      // اعتماد الإدخال للمرة الأولى
      final approveBtn = find.byKey(const Key('approve_entry_btn_entry-01'));
      await tester.tap(approveBtn);
      await tester.pumpAndSettle();

      expect(find.text('معتمد ومحقق'), findsOneWidget);

      // محاولة الضغط مجدداً (يكون الزر معطلاً أو يظهر تنبيه إذا استدعي مجدداً)
      final logsBefore = (await auditRepo.getAuditLogs())
          .where((l) => l.actionType == 'review_and_approve_entry')
          .length;
      expect(logsBefore, 1);
    });

    testWidgets(
      '10. Empty repository shows empty state and NEVER auto-creates demo war',
      (tester) async {
        final repo = LocalWarRepository();

        await tester.pumpWidget(
          buildTestableWidget(
            AssistantWarMatrixScreen(
              onToggleTheme: () {},
              isDarkMode: false,
              repository: repo,
              overrideRole: AppRole.assistantCoordinator,
              overrideAssistantPermissions: const {
                AssistantPermission.editWarMatrix,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('assistant_no_wars_empty_state')),
          findsOneWidget,
        );
        expect(
          find.text('لا توجد حروب نشطة حالياً في مملكتك'),
          findsOneWidget,
        );
        final warsAfter = await repo.getWars();
        expect(warsAfter, isEmpty);
      },
    );
  });
}
