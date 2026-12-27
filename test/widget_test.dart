import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/calculators/models/calculation_record.dart';
import 'package:intiqam_flutter/calculators/screens/calculation_records_screen.dart';
import 'package:intiqam_flutter/calculators/services/calculation_record_repository.dart';
import 'package:intiqam_flutter/calculators/training_calculator_screen.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/main.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'test_player_uid',
        email: 'player@example.com',
        displayName: 'لاعب تجريبي',
        accountStatus: AccountStatus.active,
        rawRoles: ['player'],
        primaryRole: AppRole.player,
        isOwner: false,
      ),
    );
  });

  tearDown(() {
    SessionLifecycleService.instance.cancelTimer();
  });

  testWidgets('IntiqamApp navigation and calculators tab test', (
    WidgetTester tester,
  ) async {
    // بناء التطبيق
    await tester.pumpWidget(const IntiqamApp());
    await tester.pumpAndSettle();

    // التحقق من ظهور شريط التنقل والأقسام الخمسة المعتمدة
    expect(find.text('الرئيسية'), findsWidgets);
    expect(find.text('الحروب'), findsWidgets);
    expect(find.text('بياناتي'), findsWidgets);
    expect(find.text('التطوير'), findsWidgets);
    expect(find.text('الإعدادات'), findsWidgets);

    // الانتقال لقسم حاسبات التطوير والتحقق من وجود بطاقة حاسبة ساعات التدريب
    final calcTab = find.text('التطوير');
    await tester.tap(calcTab.first);
    await tester.pumpAndSettle();

    final calcCard = find.byKey(const Key('training_calculator_card'));
    expect(calcCard, findsOneWidget);

    await tester.tap(calcCard);
    await tester.pumpAndSettle();

    // التحقق من وجود حقل الثواني
    expect(find.byKey(const Key('cycle_seconds_input')), findsOneWidget);
    expect(find.text('المخرجات المتوقعة'), findsNothing);
    for (final field in {
      'training_hours_input': '120',
      'cycle_seconds_input': '30',
      'training_units_input': '2500',
    }.entries) {
      final input = find.byKey(Key(field.key));
      await tester.ensureVisible(input);
      await tester.enterText(input, field.value);
      await tester.pumpAndSettle();
    }
    // التمرير في شاشة الحاسبة للوصول لزر الحفظ والمخرجات المتوقعة
    await tester.drag(find.byType(ListView).last, const Offset(0, -1400));
    await tester.pumpAndSettle();

    expect(find.text('المخرجات المتوقعة'), findsOneWidget);
    expect(
      find.textContaining('إجمالي الجنود المتوقع تدريبهم'),
      findsOneWidget,
    );

    // التحقق من زر حفظ النتيجة في السجل والضغط عليه
    final saveBtn = find.byKey(const Key('save_record_btn'));
    expect(saveBtn, findsOneWidget);
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle();
    await tester.tap(saveBtn);
    await tester.pump();
    await tester.idle();
    await tester.pump();

    // إغلاق الـ SnackBar لتفادي استمرار المؤقت أثناء pumpAndSettle
    await tester.pump(const Duration(seconds: 3));

    // التمرير لأعلى للوصول لزر السجلات في AppBar إن لزم
    final recordsIconBtn = find.byKey(const Key('open_records_screen_btn'));
    expect(recordsIconBtn, findsOneWidget);
    await tester.tap(recordsIconBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // التحقق من ظهور شاشة سجل حاسبة التدريب والبطاقة المحفوظة
    expect(find.text('سجل حاسبة التدريب'), findsOneWidget);
    expect(find.text('محلي'), findsOneWidget);

    SessionLifecycleService.instance.cancelTimer();
  });

  testWidgets(
    'MainNavigationShell tab switching with IndexedStack preserves tabs',
    (WidgetTester tester) async {
      await tester.pumpWidget(const IntiqamApp());
      await tester.pumpAndSettle();

      // التحقق من وجود بطاقة قسم الحسابات في IndexedStack
      expect(
        find.byKey(const Key('training_calculator_card'), skipOffstage: false),
        findsOneWidget,
      );

      // التبديل إلى تبويب "الإعدادات" (Index 4)
      final settingsNav = find.text('الإعدادات');
      expect(settingsNav, findsWidgets);
      await tester.tap(settingsNav.first);
      await tester.pumpAndSettle();

      // التحقق من ظهور محتوى الإعدادات والمنظومة
      expect(find.text('الإعدادات والمنظومة'), findsWidgets);

      // بطاقة الحسابات ما تزال محفوظة في شجرة الويدجتس تحت IndexedStack دون تدمير حالتها (skipOffstage: false)
      expect(
        find.byKey(const Key('training_calculator_card'), skipOffstage: false),
        findsOneWidget,
      );

      // العودة إلى تبويب "حاسبات التطوير" (Index 3)
      final calcNav = find.text('التطوير');
      await tester.tap(calcNav.first);
      await tester.pumpAndSettle();

      // التحقق من استمرار ظهور بطاقة الحاسبة
      expect(find.byKey(const Key('training_calculator_card')), findsOneWidget);
      SessionLifecycleService.instance.cancelTimer();
    },
  );

  testWidgets(
    'TrainingCalculator retains inputs when navigating to records and returning',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const MaterialApp(home: TrainingCalculatorScreen()),
      );
      await tester.pumpAndSettle();

      final secondsInput = find.byKey(const Key('cycle_seconds_input'));
      expect(secondsInput, findsOneWidget);

      // تعديل قيمة الثواني إلى 45
      await tester.enterText(secondsInput, '45');
      await tester.pumpAndSettle();
      expect(find.text('45'), findsOneWidget);

      // الانتقال لشاشة السجلات
      final recordsBtn = find.byKey(const Key('open_records_screen_btn'));
      await tester.tap(recordsBtn);
      await tester.pumpAndSettle();
      expect(find.text('سجل حاسبة التدريب'), findsOneWidget);

      // الرجوع من شاشة السجلات إلى الحاسبة
      final backBtn = find.byType(BackButton);
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();

      // التحقق من بقاء القيمة المدخلة 45 كما هي دون إعادة تعيين
      expect(find.byKey(const Key('cycle_seconds_input')), findsOneWidget);
      expect(find.text('45'), findsOneWidget);
    },
  );

  testWidgets(
    'CalculationRecordsScreen confirms before delete: cancel retains, confirm deletes',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      // حفظ سجل تجريبي مسبقاً
      final repo = LocalCalculationRecordRepository();
      final testRecord = CalculationRecord(
        id: 'rec_test_delete',
        calculatorType: 'training_calculator',
        engineVersion: 'v1.2.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {'hours': 10},
        outputs: {'soldiers': 5000, 'combat_power': 150000},
      );
      await repo.saveRecord(testRecord);

      await tester.pumpWidget(
        const MaterialApp(
          home: CalculationRecordsScreen(
            calculatorType: 'training_calculator',
            calculatorTitle: 'حاسبة التدريب',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التأكد من ظهور السجل التجريبي
      expect(find.text('5,000'), findsOneWidget);
      final deleteBtn = find.byKey(const Key('delete_record_rec_test_delete'));
      expect(deleteBtn, findsOneWidget);

      // 1. الضغط على زر الحذف، والتحقق من ظهور حوار التأكيد
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('تأكيد حذف السجل'), findsOneWidget);
      expect(
        find.text(
          'هل أنت متأكد من رغبتك في حذف هذا السجل من السجلات المحفوظة محلياً؟',
        ),
        findsOneWidget,
      );

      // 2. الضغط على "إلغاء": يجب ألا يُحذف السجل
      final cancelBtn = find.text('إلغاء');
      expect(cancelBtn, findsOneWidget);
      await tester.tap(cancelBtn);
      await tester.pumpAndSettle();

      // حوار التأكيد اختفى والسجل ما زال موجوداً
      expect(find.text('تأكيد حذف السجل'), findsNothing);
      expect(find.text('5,000'), findsOneWidget);

      // 3. الضغط على زر الحذف ثانية ثم تأكيد الحذف
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      final confirmDeleteBtn = find.text('حذف');
      expect(confirmDeleteBtn, findsOneWidget);
      await tester.tap(confirmDeleteBtn);
      await tester.pumpAndSettle();

      // التحقق من اختفاء السجل وظهور رسالة القائمة الفارغة
      expect(find.text('5,000'), findsNothing);
      expect(find.text('لا توجد سجلات محفوظة حتى الآن'), findsOneWidget);
    },
  );

  testWidgets(
    'Restores saved theme from SharedPreferences and persists toggle',
    (WidgetTester tester) async {
      // محاكاة حفظ الثيم الفاتح (isDark = false) مع إبقاء الجلسة صالحة
      SharedPreferences.setMockInitialValues({'app_theme_is_dark': false});
      await SupabaseAuthService.instance.setSessionForTesting(
        const UserSessionState(
          userId: 'test_player_uid',
          email: 'player@example.com',
          displayName: 'لاعب تجريبي',
          accountStatus: AccountStatus.active,
          rawRoles: ['player'],
          primaryRole: AppRole.player,
          isOwner: false,
        ),
      );

      final prefs = await SharedPreferences.getInstance();
      final isDark = prefs.getBool('app_theme_is_dark') ?? true;
      expect(isDark, isFalse);

      // تشغيل التطبيق بالثيم المسترجع
      await tester.pumpWidget(IntiqamApp(initialIsDark: isDark));
      await tester.pumpAndSettle();

      // التأكد من تطبيق الوضع الفاتح
      final navShellFinder = find.byType(MainNavigationShell);
      expect(navShellFinder, findsOneWidget);
      final BuildContext shellContext = tester.element(navShellFinder);
      expect(Theme.of(shellContext).brightness, equals(Brightness.light));

      // التبديل للوضع الداكن عبر زر AppBar
      final themeToggleBtn = find.byTooltip('الوضع الداكن');
      expect(themeToggleBtn, findsWidgets);
      await tester.tap(themeToggleBtn.first);
      await tester.pumpAndSettle();

      // التأكد من تحديث القيمة المخزنة في SharedPreferences
      final updatedPrefs = await SharedPreferences.getInstance();
      expect(updatedPrefs.getBool('app_theme_is_dark'), isTrue);
      SessionLifecycleService.instance.cancelTimer();
    },
  );
}
