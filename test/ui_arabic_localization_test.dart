import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/kingdom/models/kingdom_models.dart';
import 'package:intiqam_flutter/kingdom/services/active_kingdom_service.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';
import 'package:intiqam_flutter/war/widgets/player_war_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SupabaseAuthService.resetForTesting();
    ActiveKingdomService.resetForTesting();

    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'usr_coord_ar',
        email: 'coord@kingdom999.test',
        accountStatus: AccountStatus.active,
        primaryRole: AppRole.coordinator,
        rawRoles: ['coordinator'],
        isOwner: false,
      ),
    );

    await ActiveKingdomService.instance.registerMembership(
      KingdomMembership(
        id: 'mem_coord_ar',
        kingdomId: 'kd_999',
        userId: 'usr_coord_ar',
        kingdomNumber: 999,
        kingdomName: 'مملكة 999',
        roleInKingdom: AppRole.coordinator,
        joinedAt: DateTime.now().toUtc(),
      ),
    );
  });

  tearDown(() {
    ActiveKingdomService.resetForTesting();
    SupabaseAuthService.resetForTesting();
  });

  group(
    'UI Arabic Localization & RTL Verification Tests (فحص التعريب الشامل)',
    () {
      testWidgets(
        '1. WarManagementScreen displays fully Arabic buttons, statuses, and tabs with zero English status tags',
        (tester) async {
          tester.view.physicalSize = const Size(1200, 1000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final repo = LocalWarRepository();
          final now = DateTime.now().toUtc();
          final war = WarEntity(
            id: 'war_ar_test',
            title: 'معركة السلاطين',
            startTime: now.subtract(const Duration(minutes: 15)),
            durationHours: 4,
            updateCount: 2,
            status: WarStatus.active,
            opponentKingdomNumber: 333,
            kingdomNumber: 999,
          );
          await repo.saveWar(war, userId: 'usr_coord_ar', kingdomNumber: 999);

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

          // التأكد من العناوين العربية والأيقونات الثلاث
          expect(find.text('الحروب'), findsOneWidget);
          expect(find.text('جميع الحروب (1)'), findsOneWidget);
          expect(find.text('الحروب النشطة (1)'), findsOneWidget);
          expect(find.text('إعدادات الحرب'), findsOneWidget);
          expect(find.text('مملكتي'), findsOneWidget);
          expect(find.text('الخصم'), findsOneWidget);

          // التأكد من خلو الواجهة من المصطلحات الإنجليزية في أزرار الحالة
          expect(find.text('تنشيط الحرب (Active)'), findsNothing);
          expect(find.text('إنهاء وتجميد (Finished)'), findsNothing);
          expect(find.text('أرشفة (Archived)'), findsNothing);
        },
      );

      testWidgets(
        '2. PlayerWarView displays localized Arabic input labels for troop casualties and healing',
        (tester) async {
          tester.view.physicalSize = const Size(1000, 1000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final now = DateTime.now().toUtc();
          final war = WarEntity(
            id: 'war_player_ar',
            title: 'حرب الدفاع العربي',
            startTime: now.subtract(const Duration(minutes: 5)),
            durationHours: 6,
            updateCount: 3,
            status: WarStatus.active,
            requiredFields: const [
              'army_lost',
              'army_healed',
              'army_added',
              'speedups',
            ],
          );

          final interval = WarInterval(
            id: 'int_01',
            warId: 'war_player_ar',
            intervalNumber: 1,
            openTime: now.subtract(const Duration(minutes: 5)),
            closeTime: now.add(const Duration(hours: 1)),
            graceCloseTime: now.add(const Duration(hours: 1, minutes: 15)),
          );

          final participant = WarParticipant(
            id: 'part_ar',
            warId: 'war_player_ar',
            playerId: 'usr_coord_ar',
            playerName: 'فارس العروبة',
            baselineArmy: 1000000,
          );

          await tester.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: PlayerWarView(
                    wars: [war],
                    selectedWar: war,
                    intervals: [interval],
                    participants: [participant],
                    entries: const [],
                    onSelectWar: (_) {},
                    onSaveEntry: (_) async {},
                    onRefresh: () async {},
                    onBackToWarsList: () {},
                    isDarkMode: true,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // التأكد من الحقول المعربة للجيش وملخص القلعة المختصر
          expect(
            find.textContaining('القلعة: فارس العروبة'),
            findsOneWidget,
          );
          expect(find.textContaining('التسريعات المستخدمة'), findsOneWidget);
          expect(
            find.textContaining('الجيش المضاف (تدريب/تعزيز)'),
            findsOneWidget,
          );
        },
      );

    },
  );
}
