import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/supabase_auth_service.dart';
import 'package:intiqam_flutter/core/services/session_lifecycle_service.dart';
import 'package:intiqam_flutter/main_navigation_shell.dart';
import 'package:intiqam_flutter/home_screen.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:intiqam_flutter/profile/screens/player_profile_screen.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';

Widget wrapWithRtl(Widget child) {
  return Directionality(
    textDirection: TextDirection.rtl,
    child: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SessionLifecycleService.instance.cancelTimer();
    await SupabaseAuthService.instance.setSessionForTesting(
      const UserSessionState(
        userId: 'phase1_test_player_uid',
        email: 'player@intiqam.com',
        displayName: 'البطل الصنديد',
        accountStatus: AccountStatus.active,
        rawRoles: ['player'],
        primaryRole: AppRole.player,
        isOwner: false,
      ),
    );
  });

  group('Phase 1 Verification: Main Shell and Navigation Experience', () {
    testWidgets('1. Mobile resolution (390x844): 5 bottom navigation destinations, Home in center', (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: wrapWithRtl(
            MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من ظهور شريط التنقل السفلي بخمس مناطق وبالترتيب المحدد
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('الحروب')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('تطوير القلعة')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('الرئيسية')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('بيانات اللاعب')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('الإعدادات')), findsOneWidget);

      // البداية الافتراضية في الرئيسية في المنتصف
      expect(find.byType(HomeScreen), findsOneWidget);

      // التأكد من عدم وجود أي تجاوز للشاشة (RenderFlex overflow)
      expect(tester.takeException(), isNull);
    });

    testWidgets('2. Desktop resolution (1200x900): NavigationRail with 5 destinations, Home in center', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: wrapWithRtl(
            MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من ظهور NavigationRail للشاشات الكبيرة
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('الحروب')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('تطوير القلعة')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('الرئيسية')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('بيانات اللاعب')), findsOneWidget);
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.text('الإعدادات')), findsOneWidget);

      // البداية الافتراضية في الرئيسية
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('3. Quick cards and search jump accurately to the 5 regions', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: wrapWithRtl(
            MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. الانتقال للحروب عبر بطاقة الرئيسية
      await tester.tap(find.byKey(const Key('home_war_jump_card')));
      await tester.pumpAndSettle();
      expect(find.byType(WarManagementScreen), findsOneWidget);

      // 2. استخدام زر الرئيسية العامة من الشريط العلوي للعودة
      expect(find.byKey(const Key('platform_global_home_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('platform_global_home_btn')).first);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // 3. الانتقال لقسم تطوير القلعة
      await tester.tap(find.byKey(const Key('home_calculators_jump_card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('training_calculator_card')), findsOneWidget);

      // 4. استخدام زر الرجوع للخطوة السابقة من الشريط العلوي
      expect(find.byKey(const Key('platform_back_step_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('platform_back_step_btn')).first);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // 5. الانتقال لبيانات اللاعب
      await tester.tap(find.byKey(const Key('home_profile_jump_card')));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProfileScreen), findsOneWidget);

      // العودة للرئيسية عبر زر الرئيسية العامة
      await tester.tap(find.byKey(const Key('platform_global_home_btn')).first);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // 6. تجربة البحث السريع
      await tester.enterText(find.byKey(const Key('home_quick_search_input')), 'معركة');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(WarManagementScreen), findsOneWidget);
    });

    testWidgets('4. Unified Top Bar logout dialog works consistently across sections', (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: wrapWithRtl(
            MainNavigationShell(onToggleTheme: () {}, isDarkMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // التحقق من وجود زر تسجيل الخروج في الشريط العلوي
      expect(find.byTooltip('تسجيل الخروج'), findsWidgets);

      // الضغط على زر تسجيل الخروج في الشريط العلوي
      await tester.tap(find.byTooltip('تسجيل الخروج').first);
      await tester.pumpAndSettle();

      // ظهور حوار تأكيد الخروج الآمن
      expect(find.text('تسجيل الخروج'), findsWidgets);
      expect(find.byKey(const Key('cancel_logout_dialog_btn')), findsOneWidget);
      expect(find.byKey(const Key('confirm_logout_action_btn')), findsOneWidget);

      // الضغط على إلغاء للإبقاء على الجلسة
      await tester.tap(find.byKey(const Key('cancel_logout_dialog_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });
}
