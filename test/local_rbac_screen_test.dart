import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/rbac/screens/local_rbac_screen.dart';
import 'package:intiqam_flutter/rbac/services/audit_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Stage 5 Local RBAC Screen renders, toggles privacy, and appends audit logs',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: LocalRbacScreen(onToggleTheme: () {}, isDarkMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify sections render at top
      expect(find.text('الأدوار والصلاحيات والتدقيق'), findsOneWidget);
      expect(find.text('1. الدور النشط الحالي في الجلسة'), findsOneWidget);
      expect(find.text('2. خصوصية اللاعب وقاعدة عزل المالك'), findsOneWidget);

      // 1. Toggle player privacy switch while visible at top
      final privacySwitch = find.byKey(const Key('player_privacy_switch'));
      expect(privacySwitch, findsOneWidget);
      await tester.tap(privacySwitch);
      await tester.pumpAndSettle();

      // Verify audit log appended in repository
      final auditRepo = LocalAuditRepository();
      final logs = await auditRepo.getAuditLogs();
      expect(logs.any((l) => l.actionType == 'toggle_privacy'), isTrue);

      // 2. Change role to owner and verify owner isolation enforcement
      final roleDropdown = find.byKey(const Key('active_role_dropdown'));
      expect(roleDropdown, findsOneWidget);
      await tester.tap(roleDropdown);
      await tester.pumpAndSettle();

      final ownerItem = find.text('مالك النظام (Owner)').last;
      await tester.tap(ownerItem);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('المالك لا يقرأ سجلات قلاع اللاعبين الخاصة'),
        findsOneWidget,
      );

      // 3. Scroll down to verify other sections
      final auditHeader = find.text('4. سجل التدقيق المحلي (Append-Only)');
      await tester.dragUntilVisible(
        auditHeader,
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(auditHeader, findsOneWidget);
    },
  );
}
