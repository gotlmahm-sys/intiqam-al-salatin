import 'package:flutter/material.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/opponent_tactical_alert.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/opponent_tactical_alerts_card.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SupabaseAuthService.resetForTesting();
    SharedPreferences.setMockInitialValues({});
  });

  group('اختبارات استكمال منظومة الحروب وتبسيط تجربة اللاعب والمنسق', () {
    testWidgets(
      '1. تجربة اللاعب المبسطة (PlayerWarView): عرض البطاقات، الحقول المطلوبة فقط، واستبقاء السجل',
      (tester) async {
        final now = DateTime.now();
        final war = WarEntity(
          id: 'war_player_test_101',
          title: 'معركة الممالك التكتيكية',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 888,
          startTime: now.subtract(const Duration(hours: 1)),
          endTime: now.add(const Duration(hours: 3)),
          durationHours: 4,
          updateCount: 4,
          graceMinutes: 15,
          requiredFields: ['army_lost', 'speedups'],
          optionalFields: ['army_healed'],
        );

        final interval = WarInterval(
          id: 'itv_101_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 30)),
          closeTime: now.add(const Duration(minutes: 30)),
          graceCloseTime: now.add(const Duration(minutes: 45)),
        );

        final participant = WarParticipant(
          id: 'part_p1',
          warId: war.id,
          playerId: 'player_uid_44',
          playerName: 'فارس الصحراء',
          baselineArmy: 1200000,
          participationBudgetPct: 80.0,
          lockedBaselineSpeedups: 500.0,
        );

        final priorEntry = WarEntry(
          id: 'entry_prev_1',
          warId: war.id,
          intervalId: interval.id,
          playerId: participant.playerId,
          intervalNumber: 1,
          recordedAt: now.subtract(const Duration(minutes: 20)).toUtc(),
          entrySource: EntrySource.onTime,
          armyLost: 80000,
          speedupsUsed: 45.0,
          isApproved: false,
        );

        WarEntry? savedResult;

        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PlayerWarView(
                wars: [war],
                selectedWar: war,
                intervals: [interval],
                participants: [participant],
                entries: [priorEntry],
                onSelectWar: (_) {},
                onSaveEntry: (entry) async {
                  savedResult = entry;
                },
                onRefresh: () async {},
                onBackToWarsList: () {},
                isDarkMode: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من عنوان الحرب وشريط التوقيت
        expect(find.text('معركة الممالك التكتيكية'), findsOneWidget);
        expect(
          find.textContaining('الإدخال مفتوح - الفترة #1'),
          findsOneWidget,
        );

        // التحقق من ملخص القلعة وخط الأساس المعتمد المختصر
        expect(find.textContaining('القلعة: فارس الصحراء'), findsOneWidget);
        expect(find.textContaining('1.2M'), findsWidgets);
        expect(find.textContaining('400س'), findsWidgets);

        // التحقق من عرض الحقول المطلوبة فقط (army_lost, speedups, army_healed)
        expect(
          find.byKey(const Key('player_current_interval_card')),
          findsOneWidget,
        );
        expect(find.textContaining('الجيش المفقود (Lost) *'), findsOneWidget);
        expect(
          find.textContaining('التسريعات المستخدمة (ساعات) *'),
          findsOneWidget,
        );
        expect(find.textContaining('الجيش المعالج (Healed)'), findsOneWidget);
        // الحقول غير المطلوبة في هذه الحرب لا تظهر
        expect(find.textContaining('الموارد المستهلكة (مليون)'), findsNothing);
        expect(find.textContaining('العملات المستخدمة'), findsNothing);

        // التحقق من وجود زر تصفير الأرقام وزر الحفظ
        expect(
          find.byKey(const Key('player_clear_fields_btn')),
          findsOneWidget,
        );
        final saveBtn = find.byKey(const Key('player_save_entry_btn'));
        expect(saveBtn, findsOneWidget);

        // تجربة حفظ إدخال جديد والتحقق من استقباله بالبيانات الصحيحة
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(savedResult, isNotNull);
        expect(savedResult!.warId, equals(war.id));
        expect(savedResult!.intervalNumber, equals(1));
        expect(savedResult!.entrySource, equals(EntrySource.onTime));

        // التحقق من قسم سجل إدخالاتي وفتراتي السابقة
        expect(
          find.textContaining('سجل إدخالاتي في هذه الحرب'),
          findsOneWidget,
        );
        expect(find.textContaining('الفترة #1'), findsWidgets);
      },
    );

    testWidgets(
      '2. ملخص التخطيط التلقائي قبل إنشاء الحرب (Pre-Creation Summary Card)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // الضغط على زر إنشاء حرب جديدة
        final createBtn = find.byKey(const Key('create_first_war_btn'));
        expect(createBtn, findsOneWidget);
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور بطاقة ملخص التخطيط قبل الإنشاء مع التفاصيل المحسوبة
        expect(
          find.byKey(const Key('pre_creation_summary_card')),
          findsOneWidget,
        );
        expect(
          find.textContaining('ملخص تخطيط الحرب التلقائي قبل الإنشاء:'),
          findsOneWidget,
        );
        expect(find.textContaining('وقت البداية:'), findsOneWidget);
        expect(find.textContaining('وقت النهاية المحسوب:'), findsOneWidget);
        expect(find.textContaining('الفترات الإحصائية:'), findsOneWidget);
        expect(find.textContaining('فترة السماح الإضافية:'), findsOneWidget);
      },
    );

    testWidgets(
      '3. شريط مؤشرات المنسق (Coordinator KPI Bar) وزر الرفض مع تسجيل السبب',
      (tester) async {
        final now = DateTime.now();
        final war = WarEntity(
          id: 'war_kpi_test_1',
          title: 'حرب الحشود والمراجعة',
          category: WarCategory.kingdomWar,
          warType: WarType.speedupsOnly,
          status: WarStatus.active,
          opponentKingdomNumber: 777,
          startTime: now.subtract(const Duration(hours: 1)),
          durationHours: 4,
          updateCount: 4,
          graceMinutes: 10,
        );

        final interval = WarInterval(
          id: 'itv_kpi_1',
          warId: war.id,
          intervalNumber: 1,
          openTime: now.subtract(const Duration(minutes: 20)),
          closeTime: now.add(const Duration(minutes: 40)),
          graceCloseTime: now.add(const Duration(minutes: 50)),
        );

        final participant = WarParticipant(
          id: 'part_kpi_1',
          warId: war.id,
          playerId: 'player_uid_99',
          playerName: 'قائد الفرسان',
          baselineArmy: 1000000,
        );

        final entry = WarEntry(
          id: 'entry_to_reject_1',
          warId: war.id,
          intervalId: interval.id,
          playerId: participant.playerId,
          intervalNumber: 1,
          recordedAt: now.subtract(const Duration(minutes: 10)).toUtc(),
          entrySource: EntrySource.onTime,
          armyLost: 50000,
          armyHealed: 20000,
          speedupsUsed: 25.0,
          isApproved: false,
          syncStatus: EntrySyncStatus.synced,
        );

        await SupabaseAuthService.instance.setSessionForTesting(
          const UserSessionState(
            userId: 'coord_test_user',
            email: 'coord@kingdom.com',
            primaryRole: AppRole.coordinator,
            isOwner: false,
            accountStatus: AccountStatus.active,
            rawRoles: ['coordinator'],
          ),
        );
        final testRepo = LocalWarRepository();
        await testRepo.saveWar(war);
        await testRepo.saveParticipant(participant);
        await testRepo.saveInterval(interval);
        await testRepo.saveEntry(entry);

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.coordinator,
                repository: testRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // فتح سجل الفترات والمراجعة عبر أيقونة مملكتي
        await tester.tap(find.byKey(const Key('war_hub_kingdom_icon')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('kingdom_sub_entries_grid_btn')));
        await tester.pumpAndSettle();

        // التحقق من ظهور شريط مؤشرات المنسق KPI Bar
        expect(
          find.byKey(const Key('coordinator_kpi_summary_bar')),
          findsOneWidget,
        );
        expect(find.text('إجمالي المشاركين'), findsOneWidget);
        expect(find.text('أرسلوا إدخالاتهم'), findsOneWidget);
        expect(find.text('بانتظار المراجعة'), findsOneWidget);

        // التحقق من وجود زر الاعتماد وزر الرفض الجديد
        final rejectBtn = find.byKey(Key('reject_entry_${entry.id}'));
        expect(rejectBtn, findsOneWidget);

        // الضغط على زر الرفض
        await tester.tap(rejectBtn);
        await tester.pumpAndSettle();

        // التحقق من ظهور حوار الرفض مع حقل تسجيل السبب
        expect(find.textContaining('رفض إدخال الفترة #1'), findsOneWidget);
        expect(find.byKey(const Key('rejection_reason_input')), findsOneWidget);
        final confirmRejectBtn = find.byKey(
          Key('confirm_reject_entry_btn_${entry.id}'),
        );
        expect(confirmRejectBtn, findsOneWidget);

        // إدخال سبب الرفض وتأكيده
        await tester.enterText(
          find.byKey(const Key('rejection_reason_input')),
          'فروقات غير مبررة في عدد التسريعات',
        );
        await tester.tap(confirmRejectBtn);
        await tester.pumpAndSettle();

        // التحقق من أن السجل لم يُحذف بل عُدلت حالته مع توثيق السبب
        final updatedEntries = await testRepo.getEntries(war.id);
        expect(updatedEntries.length, equals(1)); // لم يُحذف!
        final rejected = updatedEntries.first;
        expect(rejected.isApproved, isFalse);
        expect(rejected.reviewStatus, equals(EntryReviewStatus.rejected));
        expect(
          rejected.rejectionReason,
          equals('فروقات غير مبررة في عدد التسريعات'),
        );
        expect(
          rejected.overrideReason,
          equals('فروقات غير مبررة في عدد التسريعات'),
        );
      },
    );

    testWidgets(
      '4. محرك شروط وتنبيهات الخصم التكتيكية (OpponentTacticalAlertsCard)',
      (tester) async {
        final opp = WarOpponentKingdom(
          id: 'opp_k1',
          warId: 'war_opp_alert_test',
          kingdomNumber: 650,
          leaderName: 'سلطان الظلام',
          currentTraits: const OpponentTraits(
            infantry: 1,
            archers: 4,
            cavalry: 5,
          ),
          marchStatus: MarchStatus.marching,
        );

        List<OpponentTacticalAlert>? currentAlerts;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: OpponentTacticalAlertsCard(
                  warId: 'war_opp_alert_test',
                  opponents: [opp],
                  canManage: true,
                  onAlertsChanged: (alerts) => currentAlerts = alerts,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التحقق من ظهور بطاقة شروط وتنبيهات الخصم
        expect(
          find.byKey(const Key('opponent_tactical_alerts_card')),
          findsOneWidget,
        );
        expect(find.text('شروط وتنبيهات الخصم التكتيكية'), findsOneWidget);

        // التحقق من تفعيل التنبيه المباشر لانطلاق المسيرة أو انخفاض المشاة
        expect(find.textContaining('تنبيه نشط!'), findsOneWidget);
        expect(
          find.textContaining('انطلاق مسيرة هجومية من الخصم مملكة #650'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'الإجراء المقترح: تفعيل درع الحماية وتحضير تعزيزات القصر',
          ),
          findsOneWidget,
        );

        // تجربة إضافة شرط جديد عبر زر الإضافة
        final addCondBtn = find.byKey(const Key('add_opponent_condition_btn'));
        expect(addCondBtn, findsOneWidget);
        await tester.tap(addCondBtn);
        await tester.pumpAndSettle();

        // التحقق من حوار إضافة شرط الخصم
        expect(find.text('إعداد شرط وتنبيه تكتيكي للخصم'), findsOneWidget);
        expect(
          find.byKey(const Key('confirm_add_opponent_condition_btn')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('confirm_add_opponent_condition_btn')),
        );
        await tester.pumpAndSettle();

        expect(currentAlerts, isNotNull);
        expect(currentAlerts!.length, greaterThanOrEqualTo(2));
      },
    );
  });
}
