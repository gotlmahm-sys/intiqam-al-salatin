import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intiqam_flutter/rbac/models/rbac_models.dart';
import 'package:intiqam_flutter/war/screens/war_management_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'REQ-26: Regular player is guarded and cannot create war in empty state',
    (tester) async {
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

      // Empty view message displayed
      expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
      // Create war button is guarded and NOT shown to player
      expect(find.byKey(const Key('create_first_war_btn')), findsNothing);
      expect(
        find.text('بانتظار قيام منسق المملكة بإنشاء وتفعيل المعركة.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'REQ-26: Coordinator can create war, record snapshot and freeze war',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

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

      // Initially empty view
      expect(find.text('لا توجد حروب مسجلة حالياً'), findsOneWidget);
      expect(find.byKey(const Key('create_first_war_btn')), findsOneWidget);

      // Create a new war
      await tester.tap(find.byKey(const Key('create_first_war_btn')));
      await tester.pumpAndSettle();

      expect(find.text('إنشاء معركة جديدة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_create_war_btn')));
      await tester.pumpAndSettle();

      // Verify war is created and active
      expect(find.text('معركة المملكة'), findsWidgets);
      expect(find.text('نشطة'), findsWidgets);

      // Add a snapshot
      final addSnapBtn = find.byKey(const Key('add_snapshot_btn'));
      expect(addSnapBtn, findsOneWidget);
      await tester.ensureVisible(addSnapBtn);
      await tester.tap(addSnapBtn);
      await tester.pumpAndSettle();

      expect(find.text('تسجيل لقطة زمنية للجيش'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_add_snapshot_btn')));
      await tester.pumpAndSettle();

      // Verify Army Stats Computed
      expect(
        find.text('إحصائيات الجيش الصافي (اللقطة الأخيرة)'),
        findsOneWidget,
      );
      expect(find.text('الصافي الحالي'), findsOneWidget);
      expect(find.text('1 لقطة'), findsOneWidget);

      // Freeze war (transitions to finished)
      final freezeBtn = find.byKey(const Key('freeze_war_btn'));
      expect(freezeBtn, findsOneWidget);
      await tester.ensureVisible(freezeBtn);
      await tester.tap(freezeBtn);
      await tester.pumpAndSettle();

      expect(find.text('مكتملة (مجمدة)'), findsWidgets);
    },
  );
}
