import 'package:flutter/material.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/reports/screens/monthly_reports_screen.dart';
import 'package:intiqam_flutter/reports/services/monthly_report_service.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-54: MonthlyReportService Aggregation Unit Tests', () {
    late LocalWarRepository warRepo;
    late MonthlyReportService reportService;

    setUp(() async {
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
      SharedPreferences.setMockInitialValues({});
      warRepo = LocalWarRepository();
      reportService = MonthlyReportService(warRepo: warRepo);

      // إنشاء معركة في شهر 10 / 2026
      await warRepo.saveWar(
        WarEntity(
          id: 'war_oct_1',
          title: 'معركة أكتوبر الأولى',
          warType: WarType.speedupsOnly,
          status: WarStatus.finished,
          startTime: DateTime.utc(2026, 10, 15, 18, 0),
          durationHours: 4,
          updateCount: 2,
          graceMinutes: 10,
          entryMode: EntryMode.duringInterval,
          coordinatorInstructions: 'حرب تجريبية',
        ),
      );

      // إضافة مشاركين
      await warRepo.saveParticipant(
        WarParticipant(
          id: 'p_1',
          warId: 'war_oct_1',
          playerId: 'uid_player_alpha',
          playerName: 'الأسد',
        ),
      );

      // إضافة لقطة خسائر
      await warRepo.saveSnapshot(
        WarSnapshot(
          id: 'snap_1',
          warId: 'war_oct_1',
          playerId: 'uid_player_alpha',
          recordedAt: DateTime.utc(2026, 10, 15, 19, 0),
          armyLost: 20000,
          armyHealed: 15000,
        ),
      );
    });

    test('1. Accurately aggregates wars, unique participants, and survival rate for selected month', () async {
      final report = await reportService.generateReport(
        kingdomId: '1001',
        year: 2026,
        month: 10,
      );

      expect(report.totalWarsCount, equals(1));
      expect(report.uniqueParticipantsCount, equals(1));
      expect(report.totalTroopsLost, equals(20000));
      expect(report.totalTroopsHealed, equals(15000));
      // Survival = 15000 / (20000 + 15000) = 15000 / 35000 = ~42.85%
      expect(report.survivalRatePercentage, closeTo(42.85, 0.1));
      expect(report.hasActivity, isTrue);
    });

    test(
      '2. Returns zero activity gracefully for empty months without data',
      () async {
        final emptyReport = await reportService.generateReport(
          kingdomId: '1001',
          year: 2026,
          month: 5,
        );

        expect(emptyReport.totalWarsCount, equals(0));
        expect(emptyReport.uniqueParticipantsCount, equals(0));
        expect(emptyReport.totalTroopsLost, equals(0));
        expect(emptyReport.hasActivity, isFalse);
      },
    );
  });

  group('REQ-54: MonthlyReportsScreen Widget Tests', () {
    testWidgets('Renders MonthlyReportsScreen with KPIs and period selector', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final warRepo = LocalWarRepository();
      final reportService = MonthlyReportService(warRepo: warRepo);

      await tester.pumpWidget(
        MaterialApp(
          home: MonthlyReportsScreen(
            onToggleTheme: () {},
            isDarkMode: true,
            reportService: reportService,
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('التقارير الشهرية المجمعة'), findsOneWidget);
      expect(find.text('فترة التقرير:'), findsOneWidget);
      expect(
        find.byKey(const Key('refresh_monthly_report_btn')),
        findsOneWidget,
      );
    });
  });
}
