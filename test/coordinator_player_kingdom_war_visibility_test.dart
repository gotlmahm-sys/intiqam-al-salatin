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
  });

  tearDown(() {
    ActiveKingdomService.resetForTesting();
    SupabaseAuthService.resetForTesting();
  });

  Future<void> setupAccountAndKingdom({
    required String userId,
    required AppRole role,
    required int kingdomNumber,
  }) async {
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState(
        userId: userId,
        email: '$userId@test.com',
        displayName: 'مستخدم $userId',
        accountStatus: AccountStatus.active,
        primaryRole: role,
        rawRoles: [role.name],
        isOwner: false,
      ),
    );

    await ActiveKingdomService.instance.registerMembership(
      KingdomMembership(
        id: 'mem_$userId',
        kingdomId: 'kingdom_$kingdomNumber',
        userId: userId,
        kingdomNumber: kingdomNumber,
        kingdomName: 'مملكة $kingdomNumber',
        roleInKingdom: role,
        joinedAt: DateTime.now().toUtc(),
      ),
    );
  }

  group(
    'Cross-Account Kingdom War Visibility & Repository Isolation Tests',
    () {
      test('1. Coordinator creates war in Kingdom 999 -> Player in Kingdom 999 sees the war with identical details', () async {
        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final repo = LocalWarRepository();
        final now = DateTime.now().toUtc();

        final war = WarEntity(
          id: 'war_k999_coord_001',
          kingdomId: 'kingdom_999',
          kingdomNumber: 999,
          coordinatorId: 'usr_test_coord_999',
          title: 'معركة السلاطين الكبرى',
          warType: WarType.speedupsOnly,
          category: WarCategory.kingdomWar,
          status: WarStatus.active,
          startTime: now.subtract(const Duration(hours: 1)),
          durationHours: 6,
          updateCount: 3,
          opponentKingdomNumber: 888,
          createdAt: now.subtract(const Duration(hours: 1)),
        );

        // المنسق ينشئ الحرب ويحفظها
        await repo.saveWar(
          war,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

        // إعداد حساب اللاعب في المملكة 999
        await setupAccountAndKingdom(
          userId: 'usr_test_player1_999',
          role: AppRole.player,
          kingdomNumber: 999,
        );

        // اللاعب التابع للمملكة 999 يستعلم عن الحروب
        final playerWars = await repo.getWars(
          userId: 'usr_test_player1_999',
          kingdomNumber: 999,
        );

        expect(playerWars, isNotEmpty);
        expect(playerWars.any((w) => w.id == 'war_k999_coord_001'), isTrue);

        final playerWar = playerWars.firstWhere(
          (w) => w.id == 'war_k999_coord_001',
        );
        expect(playerWar.title, equals('معركة السلاطين الكبرى'));
        expect(playerWar.kingdomNumber, equals(999));
        expect(playerWar.coordinatorId, equals('usr_test_coord_999'));
        expect(playerWar.status, equals(WarStatus.active));
        expect(playerWar.opponentKingdomNumber, equals(888));
        expect(playerWar.category, equals(WarCategory.kingdomWar));
      });

      test('2. Kingdom Isolation: User in a different kingdom (e.g. 777) cannot see Kingdom 999 wars', () async {
        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final repo = LocalWarRepository();
        final now = DateTime.now().toUtc();

        // حرب في مملكة 999
        final war999 = WarEntity(
          id: 'war_k999_isolated',
          kingdomId: 'kingdom_999',
          kingdomNumber: 999,
          coordinatorId: 'usr_test_coord_999',
          title: 'حرب سرية لمملكة 999',
          warType: WarType.speedupsAndCoins,
          category: WarCategory.palaceWar,
          status: WarStatus.active,
          startTime: now,
          durationHours: 4,
          updateCount: 4,
          opponentKingdomNumber: 500,
          createdAt: now,
        );
        await repo.saveWar(
          war999,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

        // إعداد حساب مستخدم في مملكة 777
        await setupAccountAndKingdom(
          userId: 'usr_foreign_player_777',
          role: AppRole.player,
          kingdomNumber: 777,
        );

        // مستخدم من مملكة 777 يستعلم عن حروب مملكته
        final kingdom777Wars = await repo.getWars(
          userId: 'usr_foreign_player_777',
          kingdomNumber: 777,
        );

        expect(kingdom777Wars.any((w) => w.id == 'war_k999_isolated'), isFalse);
        expect(kingdom777Wars.where((w) => w.kingdomNumber == 999), isEmpty);
      });

      test('3. Persistence: Refetching / reloading data preserves the war and its child records', () async {
        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final repo = LocalWarRepository();
        final now = DateTime.now().toUtc();

        final war = WarEntity(
          id: 'war_k999_persisted',
          kingdomId: 'kingdom_999',
          kingdomNumber: 999,
          coordinatorId: 'usr_test_coord_999',
          title: 'حرب المجد المستمرة',
          warType: WarType.speedupsOnly,
          category: WarCategory.kingdomWar,
          status: WarStatus.active,
          startTime: now,
          durationHours: 8,
          updateCount: 4,
          opponentKingdomNumber: 333,
          createdAt: now,
        );
        await repo.saveWar(
          war,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

        // إنشاء فترات ومشاركين للحرب
        final interval = WarInterval(
          id: 'int_01',
          warId: 'war_k999_persisted',
          intervalNumber: 1,
          openTime: now,
          closeTime: now.add(const Duration(hours: 2)),
          graceCloseTime: now.add(const Duration(hours: 2, minutes: 15)),
        );
        await repo.saveInterval(interval, userId: 'usr_test_coord_999');

        final participant = WarParticipant(
          id: 'part_01',
          warId: 'war_k999_persisted',
          playerId: 'usr_test_player1_999',
          playerName: 'قائد الحشود (اللاعب 1)',
        );
        await repo.saveParticipant(participant, userId: 'usr_test_coord_999');

        // محاكاة إعادة تحميل التطبيق من جانب اللاعب
        await setupAccountAndKingdom(
          userId: 'usr_test_player1_999',
          role: AppRole.player,
          kingdomNumber: 999,
        );

        final reloadedWars = await repo.getWars(
          userId: 'usr_test_player1_999',
          kingdomNumber: 999,
        );
        expect(reloadedWars.any((w) => w.id == 'war_k999_persisted'), isTrue);

        final playerIntervals = await repo.getIntervals(
          'war_k999_persisted',
          userId: 'usr_test_player1_999',
        );
        expect(playerIntervals.length, equals(1));
        expect(playerIntervals.first.id, equals('int_01'));

        final playerParticipants = await repo.getParticipants(
          'war_k999_persisted',
          userId: 'usr_test_player1_999',
        );
        expect(playerParticipants.length, equals(1));
        expect(
          playerParticipants.first.playerId,
          equals('usr_test_player1_999'),
        );
      });

      test('4. Status Update Synchronization: Coordinator updates status -> Player sees update without duplicates', () async {
        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final repo = LocalWarRepository();
        final now = DateTime.now().toUtc();

        final war = WarEntity(
          id: 'war_k999_sync_test',
          kingdomId: 'kingdom_999',
          kingdomNumber: 999,
          coordinatorId: 'usr_test_coord_999',
          title: 'معركة التحديث المباشر',
          warType: WarType.speedupsOnly,
          category: WarCategory.kingdomWar,
          status: WarStatus.upcoming,
          startTime: now.add(const Duration(hours: 2)),
          durationHours: 4,
          updateCount: 2,
          opponentKingdomNumber: 444,
          createdAt: now,
        );
        await repo.saveWar(
          war,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

        // اللاعب يرى الحالة الأولية (upcoming)
        await setupAccountAndKingdom(
          userId: 'usr_test_player1_999',
          role: AppRole.player,
          kingdomNumber: 999,
        );

        var playerWars = await repo.getWars(
          userId: 'usr_test_player1_999',
          kingdomNumber: 999,
        );
        expect(
          playerWars.firstWhere((w) => w.id == 'war_k999_sync_test').status,
          WarStatus.upcoming,
        );

        // المنسق يفعّل الحرب (تحديث الحالة إلى active)
        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final updatedWar = war.copyWith(
          status: WarStatus.active,
          title: 'معركة التحديث المباشر (مفعلة)',
        );
        await repo.saveWar(
          updatedWar,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

        // اللاعب يعيد جلب البيانات
        await setupAccountAndKingdom(
          userId: 'usr_test_player1_999',
          role: AppRole.player,
          kingdomNumber: 999,
        );

        playerWars = await repo.getWars(
          userId: 'usr_test_player1_999',
          kingdomNumber: 999,
        );

        // التحقق من عدم وجود تكرار للحرب في السجل
        final matchingWars = playerWars
            .where((w) => w.id == 'war_k999_sync_test')
            .toList();
        expect(matchingWars.length, equals(1));
        expect(matchingWars.first.status, equals(WarStatus.active));
        expect(
          matchingWars.first.title,
          equals('معركة التحديث المباشر (مفعلة)'),
        );
      });
    },
  );

  group('UI & Workflow Integration Tests: Coordinator & Player Views', () {
    testWidgets(
      '5. Coordinator UI displays war switcher, phase badges, counts and quick war creation',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final repo = LocalWarRepository();
        final now = DateTime.now().toUtc();

        final war = WarEntity(
          id: 'war_k999_ui_coord',
          kingdomId: 'kingdom_999',
          kingdomNumber: 999,
          coordinatorId: 'usr_test_coord_999',
          title: 'معركة الحصن الحاسم',
          warType: WarType.speedupsOnly,
          category: WarCategory.kingdomWar,
          status: WarStatus.active,
          startTime: now.subtract(const Duration(minutes: 30)),
          durationHours: 4,
          updateCount: 2,
          opponentKingdomNumber: 777,
          createdAt: now,
        );
        await repo.saveWar(
          war,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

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

        // التحقق من ظهور بطاقة الحرب المدمجة وأيقونات الحرب الثلاث في واجهة المنسق
        expect(find.textContaining('معركة الحصن الحاسم'), findsWidgets);
        expect(find.text('نشطة'), findsWidgets);
        expect(find.textContaining('خصم #777'), findsWidgets);
        expect(find.byKey(const Key('war_hub_settings_icon')), findsOneWidget);
        expect(find.byKey(const Key('war_hub_kingdom_icon')), findsOneWidget);
        expect(find.byKey(const Key('war_hub_opponent_icon')), findsOneWidget);

        // التحقق من وجود مغير الحروب وأزرار التصفية
        expect(find.text('جميع الحروب (1)'), findsOneWidget);
        expect(find.text('الحروب النشطة (1)'), findsOneWidget);
        expect(
          find.byKey(const Key('coordinator_create_war_overview_btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '6. Player in Kingdom 999 sees the war created by Coordinator in PlayerWarView and cannot create wars',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // المنسق ينشئ الحرب
        await setupAccountAndKingdom(
          userId: 'usr_test_coord_999',
          role: AppRole.coordinator,
          kingdomNumber: 999,
        );

        final repo = LocalWarRepository();
        final now = DateTime.now().toUtc();

        final war = WarEntity(
          id: 'war_k999_player_seen',
          kingdomId: 'kingdom_999',
          kingdomNumber: 999,
          coordinatorId: 'usr_test_coord_999',
          title: 'حرب الدفاع عن العرش',
          warType: WarType.speedupsOnly,
          category: WarCategory.kingdomWar,
          status: WarStatus.active,
          startTime: now.subtract(const Duration(minutes: 10)),
          durationHours: 6,
          updateCount: 3,
          opponentKingdomNumber: 555,
          createdAt: now,
        );
        await repo.saveWar(
          war,
          userId: 'usr_test_coord_999',
          kingdomNumber: 999,
        );

        // تسجيل مشاركة اللاعب في الحرب
        final participant = WarParticipant(
          id: 'part_p1',
          warId: 'war_k999_player_seen',
          playerId: 'usr_test_player1_999',
          playerName: 'قائد الحشود (اللاعب 1)',
        );
        await repo.saveParticipant(participant, userId: 'usr_test_player1_999');

        // تبديل الجلسة إلى اللاعب
        await setupAccountAndKingdom(
          userId: 'usr_test_player1_999',
          role: AppRole.player,
          kingdomNumber: 999,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: WarManagementScreen(
                onToggleTheme: () {},
                isDarkMode: true,
                overrideRole: AppRole.player,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // التأكد من ظهور شاشة اللاعب المبسطة PlayerWarView
        expect(find.byType(PlayerWarView), findsOneWidget);

        // التأكد من رؤية عنوان الحرب ومواصفاتها التي حددها المنسق
        expect(find.text('حرب الدفاع عن العرش'), findsWidgets);

        // التأكد من أن اللاعب لا يرى أزرار إنشاء الحروب المخصصة للمنسق
        expect(find.byKey(const Key('create_first_war_btn')), findsNothing);
        expect(
          find.byKey(const Key('coordinator_create_war_overview_btn')),
          findsNothing,
        );
      },
    );
  });
}
