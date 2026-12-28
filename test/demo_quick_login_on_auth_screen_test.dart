import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/auth/screens/supabase_auth_screen.dart';
import 'package:intiqam_flutter/auth/widgets/auth_gate.dart';
import 'package:intiqam_flutter/core/services/supabase_service.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('SupabaseAuthScreen shows 5 direct demo role buttons at bottom & local preview status',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SupabaseAuthScreen(
            onToggleTheme: () {},
            isDarkMode: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final section = find.byKey(const Key('demo_quick_login_section'));
    await tester.scrollUntilVisible(
      section,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(section, findsOneWidget);
    expect(find.byKey(const Key('demo_login_owner_btn')), findsOneWidget);
    expect(find.byKey(const Key('demo_login_kingdom_owner_btn')), findsOneWidget);
    expect(find.byKey(const Key('demo_login_coordinator_btn')), findsOneWidget);
    expect(find.byKey(const Key('demo_login_assistant_btn')), findsOneWidget);
    expect(find.byKey(const Key('demo_login_player_btn')), findsOneWidget);
    expect(find.text('مالك النظام'), findsOneWidget);
    expect(find.text('قائد المملكة'), findsOneWidget);
    expect(find.text('المنسق'), findsOneWidget);
    expect(find.text('مساعد المنسق'), findsOneWidget);
    expect(find.text('اللاعب'), findsOneWidget);
  });

  testWidgets('AuthGate in demo mode shows login screen, opens selected role directly, and disables Supabase client',
      (tester) async {
    expect(SupabaseService.client, isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AuthGate(
            onToggleTheme: () {},
            isDarkMode: false,
            demoModeOverride: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SupabaseAuthScreen), findsOneWidget);
    final btn = find.byKey(const Key('demo_login_coordinator_btn'));
    await tester.scrollUntilVisible(
      btn,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    // Role opened directly with role-switcher banner
    expect(find.byKey(const Key('demo_mode_banner')), findsOneWidget);
    expect(find.text('تبديل الدور'), findsOneWidget);
  });
}
