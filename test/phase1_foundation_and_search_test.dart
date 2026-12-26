import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/internal_smart_search_service.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/widgets/unified_data_table.dart';
import 'package:intiqam_flutter/core/widgets/unified_form_fields.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/services/player_profile_repository.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1: InternalSmartSearchService', () {
    test('normalizes Arabic text and returns accurate matches', () {
      final results = InternalSmartSearchService.instance.search(
        'القلعه والتدريب',
        role: AppRole.player,
      );
      expect(results, isNotEmpty);

      final calcResults = InternalSmartSearchService.instance.search(
        'حاسبة التدريب',
        role: AppRole.player,
      );
      expect(calcResults.first.id, 'calc_training');
    });

    test('enforces role permissions in search results', () {
      final playerResults = InternalSmartSearchService.instance.search(
        'مالك النظام',
        role: AppRole.player,
      );
      expect(
        playerResults.where((e) => e.id == 'portal_owner'),
        isEmpty,
      );

      final ownerResults = InternalSmartSearchService.instance.search(
        'مالك النظام',
        role: AppRole.owner,
      );
      expect(
        ownerResults.where((e) => e.id == 'portal_owner'),
        isNotEmpty,
      );
    });
  });

  group('Phase 1: Simplified HomeScreen (Search + Compact Player Card)', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SupabaseAuthService.instance.signOut();
    });

    testWidgets('shows playerName, UID, kingdom, and prestige without old bloat',
        (tester) async {
      await LocalPlayerProfileRepository().saveProfile(
        PlayerProfile(
          id: 'p_test',
          playerName: 'سلطان الحرب',
          castleName: 'قلعة الحساب الرئيسية',
          playerUid: '987654321',
          kingdomNumber: 305,
          castleLevel: 30,
          prestigeLevel: 7,
          isInitialized: true,
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(
              onToggleTheme: () {},
              isDarkMode: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // اسم اللاعب الفعلي وUID ورقم المملكة والهيبة
      expect(find.text('سلطان الحرب'), findsOneWidget);
      expect(find.text('987654321'), findsOneWidget);
      expect(find.text('#305'), findsOneWidget);
      expect(find.text('الهيبة'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);

      // إزالة العناصر المحذوفة من الرئيسية
      expect(find.text('قلعة الحساب الرئيسية'), findsNothing);
      expect(find.text('ما يحتاج انتباهك'), findsNothing);
      expect(find.text('ملخص المخزون المتاح'), findsNothing);

      // اختبار البحث الذكي بعد التوقف
      await tester.enterText(
        find.byKey(const Key('home_smart_search_field')),
        'العلاج',
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_smart_search_results')), findsOneWidget);
      expect(find.text('حاسبة العلاج'), findsOneWidget);
    });
  });

  group('Phase 1: Shared UI Components (Responsive & Null != 0)', () {
    testWidgets('UnifiedDataTable renders cleanly at 360px and 1280px RTL',
        (tester) async {
      final rows = [
        (name: 'لاعب 1', power: 1200.5, army: 50000),
        (name: 'لاعب 2', power: null, army: 0),
      ];

      final table = UnifiedDataTable<({String name, double? power, int army})>(
        items: rows,
        pinFirstColumn: true,
        showTotalsRow: true,
        columns: [
          UnifiedTableColumn(
            id: 'name',
            label: 'الاسم',
            width: 110,
            cellBuilder: (_, r) => Text(r.name),
            footerText: 'الإجمالي',
          ),
          UnifiedTableColumn(
            id: 'power',
            label: 'القوة',
            groupLabel: 'البيانات',
            width: 100,
            isNumeric: true,
            cellBuilder: (_, r) => Text(r.power?.toString() ?? '—'),
            footerText: '1200.5',
          ),
          UnifiedTableColumn(
            id: 'army',
            label: 'الجيش',
            groupLabel: 'البيانات',
            width: 100,
            isNumeric: true,
            cellBuilder: (_, r) => Text('${r.army}'),
            footerText: '50000',
          ),
        ],
      );

      for (final size in const [Size(360, 800), Size(1280, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: SingleChildScrollView(child: table)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('لاعب 1'), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(find.text('0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('UnifiedNumericField distinguishes null from explicit 0',
        (tester) async {
      final ctrl = TextEditingController();
      double? lastValue = -1;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: UnifiedNumericField(
                controller: ctrl,
                label: 'الكمية',
                onChanged: (v) => lastValue = v,
              ),
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), '0');
      expect(lastValue, 0.0);

      await tester.enterText(find.byType(TextFormField), '');
      expect(lastValue, isNull);

      await tester.enterText(find.byType(TextFormField), '12.5');
      expect(lastValue, 12.5);
    });
  });
}
