import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/screens/evolution_calculator_screen.dart';
import 'package:intiqam_flutter/core/errors/unauthorized_operation_exception.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/evolution/models/evolution_table_models.dart';
import 'package:intiqam_flutter/evolution/services/evolution_calculation_service.dart';
import 'package:intiqam_flutter/evolution/services/evolution_table_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ownerSession = UserSessionState(
    userId: 'owner-e2e-id',
    email: 'owner@intiqam.com',
    primaryRole: AppRole.owner,
    isOwner: true,
    accountStatus: AccountStatus.active,
    rawRoles: [],
  );

  const playerSession = UserSessionState(
    userId: 'player-e2e-id',
    email: 'player@intiqam.com',
    primaryRole: AppRole.player,
    isOwner: false,
    accountStatus: AccountStatus.active,
    rawRoles: [],
  );

  const coordinatorSession = UserSessionState(
    userId: 'coord-e2e-id',
    email: 'coord@intiqam.com',
    primaryRole: AppRole.coordinator,
    isOwner: false,
    accountStatus: AccountStatus.active,
    rawRoles: [],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(ownerSession);
  });

  tearDown(() async {
    await SupabaseAuthService.instance.setSessionForTesting(
      UserSessionState.empty(),
    );
  });

  EvolutionCategory buildCategory() {
    final now = DateTime.now().toUtc();
    return EvolutionCategory(
      id: 'cat_phase3_e2e',
      name: 'قسم اختبارات الإصدارات',
      description: 'قسم مخصص لاختبار النشر والإصدارات الثابتة',
      createdAt: now,
      updatedAt: now,
    );
  }

  EvolutionTable buildTable({
    required String id,
    required num level2Cost,
    EvolutionTableStatus status = EvolutionTableStatus.draft,
  }) {
    final now = DateTime.now().toUtc();
    return EvolutionTable(
      id: id,
      categoryId: 'cat_phase3_e2e',
      tableName: 'جدول نواة الفيلق',
      evolutionType: 'تطوير الفيلق',
      description: 'جدول تطوير متعدد الإصدارات',
      status: status,
      schemaVersion: 2,
      resources: const ['نواة الفيلق'],
      resourceDefinitions: const [
        TableResourceDefinition(
          id: 'legion_core',
          displayName: 'نواة الفيلق',
          unit: 'نواة',
          isRequiredInCalculation: true,
        ),
      ],
      fieldDefinitions: const [
        TableFieldDefinition(
          id: 'rally_cap',
          label: 'سعة الحشد الحالية',
          dataType: FieldDataType.integer,
          isRequired: false,
          defaultValue: '1000',
        ),
      ],
      supportedCalculationMethods: const [
        TableCalculationMethod.rangeCost,
        TableCalculationMethod.reachableLevel,
      ],
      rates: const [
        EvolutionRate(
          id: 'r_std',
          name: 'المعدل الأساسي',
          rateType: EvolutionRateType.calculatedDiscount,
          discountPercentage: 0.0,
        ),
      ],
      rows: [
        const EvolutionTableRow(
          level: 1,
          costs: {'نواة الفيلق': 0},
          isConfirmed: true,
        ),
        EvolutionTableRow(
          level: 2,
          costs: {'نواة الفيلق': level2Cost},
          isConfirmed: true,
        ),
        const EvolutionTableRow(
          level: 3,
          costs: {'نواة الفيلق': 300},
          isConfirmed: true,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      ownerUserId: ownerSession.userId,
    );
  }

  group(
    'Phase 3 E2E: Evolution Tables Creation, Versioning & Player Binding',
    () {
      test(
        'rejects publishing incomplete/invalid tables before validation passes',
        () async {
          final repo = OfflineFirstEvolutionTableRepository();
          await repo.saveCategory(buildCategory());

          final now = DateTime.now().toUtc();
          final invalidTable = EvolutionTable(
            id: 'tbl_invalid_phase3',
            categoryId: 'cat_phase3_e2e',
            tableName: 'جدول ناقص الصفوف',
            evolutionType: 'اختبار',
            status: EvolutionTableStatus.draft,
            resources: const [],
            rows: const [],
            createdAt: now,
            updatedAt: now,
            ownerUserId: ownerSession.userId,
          );

          await repo.saveTable(invalidTable);

          expect(invalidTable.validateDefinition(), isNotEmpty);
          await expectLater(
            () => repo.publishTableVersion(invalidTable.id),
            throwsA(isA<ArgumentError>()),
          );
        },
      );

      testWidgets(
        'draft -> publish v1 -> edit v2 draft without affecting v1 player snapshot -> publish v2 -> archive',
        (tester) async {
          tester.view.physicalSize = const Size(430, 932);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

          final repo = OfflineFirstEvolutionTableRepository();
          await repo.saveCategory(buildCategory());

          // 1. حفظ مسودة أولى (تكلفة المستوى 2 = 150)
          final draftV1 = buildTable(
            id: 'tbl_legion_core_v',
            level2Cost: 150,
            status: EvolutionTableStatus.draft,
          );
          await repo.saveTable(draftV1);

          // المسودة مخفية عن اللاعبين
          final publishedBeforePublish = await repo.getPublishedTables();
          expect(
            publishedBeforePublish.any((t) => t.id == draftV1.id),
            isFalse,
          );

          // 2. نشر الإصدار الأول v1
          final v1 = await repo.publishTableVersion(
            draftV1.id,
            changelog: 'إصدار الاعتماد الأول v1',
          );
          expect(v1.versionNumber, 1);
          expect(v1.isActive, isTrue);
          expect(v1.snapshot.publishedVersion, 1);
          expect(v1.snapshot.rows[1].costs['نواة الفيلق'], 150);

          // 3. المالك يحرّر مسودة جديدة v2 (تكلفة المستوى 2 = 999) دون نشرها
          final editedWorkingCopy = (await repo.getTableById(draftV1.id))!
              .copyWith(
                status: EvolutionTableStatus.draft,
                rows: buildTable(
                  id: draftV1.id,
                  level2Cost: 999,
                  status: EvolutionTableStatus.draft,
                ).rows,
              );
          await repo.saveTable(editedWorkingCopy);

          // نسخة العمل في لوحة المالك تحتوي التعديل غير المنشور
          final ownerWorking = await repo.getTableById(draftV1.id);
          expect(ownerWorking!.rows[1].costs['نواة الفيلق'], 999);

          // تبديل الجلسة إلى لاعب وفتح الحاسبة: يجب أن ترى اللاعب v1 فقط (150 وليس 999)
          await SupabaseAuthService.instance.setSessionForTesting(
            playerSession,
          );
          final playerPublishedV1 = await repo.getPublishedTables();
          final visibleTableV1 = playerPublishedV1.firstWhere(
            (t) => t.id == draftV1.id,
          );
          expect(visibleTableV1.publishedVersion, 1);
          expect(visibleTableV1.rows[1].costs['نواة الفيلق'], 150);

          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData.dark(),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: EvolutionCalculatorScreen(
                  isDarkMode: true,
                  onToggleTheme: () {},
                  repository: repo,
                  calculationService: EvolutionCalculationService(),
                  initialTableId: draftV1.id,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('calculator_selected_table_version_badge')),
            findsOneWidget,
          );
          expect(find.text('v1'), findsOneWidget);

          await tester.enterText(
            find.byKey(const Key('from_level_input')),
            '1',
          );
          await tester.enterText(find.byKey(const Key('to_level_input')), '3');
          await tester.pumpAndSettle();

          final calcBtn = find.byKey(const Key('calculate_evolution_cost_btn'));
          await tester.ensureVisible(calcBtn);
          await tester.tap(calcBtn);
          await tester.pumpAndSettle();

          // من 1 إلى 3 في v1 = 150 + 300 = 450
          expect(find.textContaining('450'), findsWidgets);

          // 4. المالك ينشر الإصدار الثاني v2
          await SupabaseAuthService.instance.setSessionForTesting(ownerSession);
          final v2 = await repo.publishTableVersion(
            draftV1.id,
            changelog: 'تحديث الأسعار الرسمي v2',
          );
          expect(v2.versionNumber, 2);
          expect(v2.isActive, isTrue);

          // التحقق من بقاء اللقطة v1 محفوظة وغير متغيرة في سجل الإصدارات
          final allVersions = await repo.getTableVersions(draftV1.id);
          expect(allVersions.length, 2);
          final v1History = allVersions.firstWhere((v) => v.versionNumber == 1);
          expect(v1History.isActive, isFalse);
          expect(v1History.snapshot.rows[1].costs['نواة الفيلق'], 150);

          final v2Snapshot = await repo.getPublishedVersionSnapshot(
            draftV1.id,
            versionNumber: 2,
          );
          expect(v2Snapshot!.snapshot.rows[1].costs['نواة الفيلق'], 999);

          // اللاعب يحدّث الحاسبة ليرى v2 وتكلفة 999 + 300 = 1299
          await SupabaseAuthService.instance.setSessionForTesting(
            playerSession,
          );
          await tester.tap(
            find.byKey(const Key('calculator_refresh_tables_btn')),
          );
          await tester.pumpAndSettle();

          expect(find.text('v2'), findsOneWidget);
          await tester.enterText(
            find.byKey(const Key('from_level_input')),
            '1',
          );
          await tester.enterText(find.byKey(const Key('to_level_input')), '3');
          await tester.pumpAndSettle();
          await tester.ensureVisible(calcBtn);
          await tester.tap(calcBtn);
          await tester.pumpAndSettle();
          expect(find.textContaining('1299'), findsWidgets);

          // 5. المالك يؤرشف الجدول -> يختفي من الجداول المنشورة مع بقاء سجل الإصدارات
          await SupabaseAuthService.instance.setSessionForTesting(ownerSession);
          await repo.archiveTable(draftV1.id);
          final archivedWorking = await repo.getTableById(draftV1.id);
          expect(archivedWorking!.isArchived, isTrue);

          await SupabaseAuthService.instance.setSessionForTesting(
            playerSession,
          );
          final afterArchive = await repo.getPublishedTables();
          expect(afterArchive.any((t) => t.id == draftV1.id), isFalse);

          final preservedVersions = await repo.getTableVersions(draftV1.id);
          expect(preservedVersions.length, 2);
        },
      );

      test('RBAC Default Deny blocks player, coordinator, and unauthenticated sessions from Owner table operations', () async {
        final repo = OfflineFirstEvolutionTableRepository();
        await repo.saveCategory(buildCategory());
        final tbl = buildTable(id: 'tbl_rbac_guard_phase3', level2Cost: 100);
        await repo.saveTable(tbl);

        for (final unauthorizedSession in [
          playerSession,
          coordinatorSession,
          UserSessionState.empty(),
        ]) {
          await SupabaseAuthService.instance.setSessionForTesting(
            unauthorizedSession,
          );
          await expectLater(
            () => repo.saveCategory(buildCategory()),
            throwsA(isA<UnauthorizedOperationException>()),
          );
          await expectLater(
            () => repo.getAllTables(),
            throwsA(isA<UnauthorizedOperationException>()),
          );
          await expectLater(
            () => repo.saveTable(tbl),
            throwsA(isA<UnauthorizedOperationException>()),
          );
          await expectLater(
            () => repo.publishTableVersion(tbl.id),
            throwsA(isA<UnauthorizedOperationException>()),
          );
          await expectLater(
            () => repo.archiveTable(tbl.id),
            throwsA(isA<UnauthorizedOperationException>()),
          );
        }
      });
    },
  );
}
