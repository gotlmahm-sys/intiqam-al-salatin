import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/profile/services/speedup_consumption_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/models/war_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/war/services/war_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageScopeResolver scopeResolver;
  late LocalPlayerProfileRepository profileRepo;
  late LocalSpeedupConsumptionRepository speedupRepo;
  late LocalWarRepository warRepo;

  final testUserId = 'usr_settle_ui_test';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    scopeResolver = StorageScopeResolver(fixedUserId: testUserId);

    speedupRepo = LocalSpeedupConsumptionRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
    );

    profileRepo = LocalPlayerProfileRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
      speedupConsumptionRepo: speedupRepo,
    );

    warRepo = LocalWarRepository(
      scopeResolver: scopeResolver,
      scopedUserId: testUserId,
      profileRepo: profileRepo,
      speedupRepo: speedupRepo,
    );

    // بروفايل اللاعب
    await profileRepo.saveProfile(
      PlayerProfile(
        id: 'prof_$testUserId',
        playerUid: '777001',
        playerName: 'قائد الميدان',
        updatedAt: DateTime.now(),
        speedups: const CastleSpeedupInventory(h1: 20, h2: 10),
        resources: const CastleResourceInventory(
          wheat: ResourceBalance(direct: 5000000, bag: 5000000),
          wood: ResourceBalance(direct: 5000000, bag: 5000000),
        ),
        troops: const CastleTroopInventory(infantryByTier: {'T10': 300000}),
      ),
      userId: testUserId,
    );

    // إنشاء حرب نشطة
    final war = WarEntity(
      id: 'war_ui_1',
      title: 'معركة الساحل التكتيكية',
      warType: WarType.speedupsAndResources,
      status: WarStatus.active,
      startTime: DateTime.now().subtract(const Duration(hours: 2)),
    );
    await warRepo.saveWar(
      war,
      callerRole: AppRole.coordinator,
      userId: testUserId,
    );

    await warRepo.saveParticipant(
      WarParticipant(
        id: 'part_ui_1',
        warId: war.id,
        playerId: testUserId,
        playerName: 'قائد الميدان',
      ),
      userId: testUserId,
    );

    await warRepo.saveEntry(
      WarEntry(
        id: 'entry_ui_1',
        warId: war.id,
        intervalId: 'int_1',
        playerId: testUserId,
        intervalNumber: 1,
        recordedAt: DateTime.now(),
        speedupsUsed: 5.0,
        resourcesUsed: 2.0,
        armyLost: 20000,
        armyHealed: 10000,
      ),
      userId: testUserId,
    );
  });

  Widget createTestWidget() {
    return MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: WarManagementScreen(
          onToggleTheme: () {},
          isDarkMode: true,
          overrideRole: AppRole.coordinator,
          repository: warRepo,
        ),
      ),
    );
  }

  group('War Settlement UI Integration Tests', () {
    testWidgets(
      '1. WarManagementScreen displays un-settled card and review button',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1024);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(createTestWidget());
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('war_settlement_card')), findsOneWidget);
        expect(
          find.text('اعتماد نتائج الحرب والاستهلاك (بانتظار الاعتماد)'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('open_war_settlement_review_btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '2. Clicking review button opens preview dialog with itemized details and rules',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1024);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(createTestWidget());
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('open_war_settlement_review_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.text('مراجعة استهلاك الحرب واعتماد الخصم'), findsOneWidget);
        expect(
          find.textContaining('إجمالي التسريعات المستهلكة: 5.0 ساعة'),
          findsOneWidget,
        );
        expect(find.textContaining('قائد الميدان'), findsWidgets);
        expect(find.textContaining('قواعد الأمان والاعتماد:'), findsOneWidget);
        expect(
          find.byKey(const Key('confirm_war_settlement_btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '3. Confirming settlement executes deduction, updates card to settled, and shows receipt button',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1024);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(createTestWidget());
        await tester.pumpAndSettle();

        // فتح حوار المراجعة
        await tester.tap(
          find.byKey(const Key('open_war_settlement_review_btn')),
        );
        await tester.pumpAndSettle();

        // الضغط على اعتماد النتائج وخصم الاستهلاك
        await tester.tap(find.byKey(const Key('confirm_war_settlement_btn')));
        await tester.pumpAndSettle();

        // التحقق من ظهور حوار التأكيد
        expect(find.text('تأكيد الاعتماد والخصم'), findsOneWidget);
        expect(
          find.byKey(const Key('confirm_settlement_final_btn')),
          findsOneWidget,
        );

        // تأكيد الخصم
        await tester.tap(find.byKey(const Key('confirm_settlement_final_btn')));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // التحقق من تحديث الواجهة إلى معتمد
        expect(
          find.text('اعتماد نتائج الحرب والاستهلاك (معتمد)'),
          findsOneWidget,
        );
        expect(find.text('تم الخصم والاعتماد'), findsOneWidget);
        expect(
          find.byKey(const Key('view_settlement_receipt_btn')),
          findsOneWidget,
        );

        // فحص إيصال الاعتماد
        await tester.tap(find.byKey(const Key('view_settlement_receipt_btn')));
        await tester.pumpAndSettle();

        expect(find.text('إيصال اعتماد استهلاك الحرب'), findsOneWidget);
        expect(
          find.textContaining('معرف الاعتماد الحتمي: settle_war_ui_1'),
          findsOneWidget,
        );
        expect(
          find.textContaining('إجمالي التسريعات المخصومة: 5.0 ساعة'),
          findsOneWidget,
        );
      },
    );
  });
}
