import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/widgets/keyboard_accessory_bar.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/profile/widgets/player_castle_section.dart';
import 'package:intiqam_flutter/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );
  }

  testWidgets('KeyboardAwareFormScope hides custom accessory bar', (tester) async {
    final fn = FocusNode();
    final ctrl = TextEditingController();
    addTearDown(fn.dispose);
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      wrap(
        KeyboardAwareFormScope(
          fields: [KeyboardFieldEntry(focusNode: fn, controller: ctrl)],
          child: TextField(focusNode: fn, controller: ctrl),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    expect(find.byType(KeyboardAccessoryBar), findsNothing);
    expect(find.text('تم'), findsNothing);
    expect(find.text('التالي'), findsNothing);
    expect(find.text('مسح'), findsNothing);
  });

  testWidgets('Castle section renders updated structure, no UTC, and multiplier', (tester) async {
    tester.view.physicalSize = const Size(430, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    PlayerProfile? saved;
    final profile = PlayerProfile.empty(id: 'p1', kingdomNumber: 123).copyWith(
      isInitialized: true,
      castleName: 'قلعة النصر',
      playerUid: '123456',
      allianceTag: 'VIP',
      combatPower: 125000000.5,
      updatedAt: DateTime(2026, 12, 28),
    );

    await tester.pumpWidget(
      wrap(
        PlayerCastleSection(
          profile: profile,
          onSave: (p) => saved = p,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // أقسام القلعة الأساسية ظاهرة
    expect(find.text('البيانات الأساسية'), findsOneWidget);
    expect(find.text('معلومات القلعة'), findsOneWidget);
    expect(find.text('حجم الفيالق'), findsOneWidget);
    expect(find.text('عدد المسيرات'), findsOneWidget);
    expect(find.text('درع الحماية'), findsOneWidget);
    expect(find.text('مضاد التجسس'), findsOneWidget);
    expect(find.text('قائد المملكة وأعضاء المملكة'), findsOneWidget);

    // لا يوجد UTC للمستخدم
    expect(find.textContaining('UTC'), findsNothing);

    // إجمالي الخاصيات غير مكتمل عند عدم الإدخال (الفارغ ليس صفراً)
    expect(find.text('الإجمالي: غير مكتمل'), findsOneWidget);

    // زر الحفظ معطل عند عدم وجود تعديلات
    final basicSaveBtn = tester.widget<FilledButton>(
      find.byKey(const Key('save_castle_btn')),
    );
    expect(basicSaveBtn.onPressed, isNull);

    // تعديل اسم القلعة يفعّل زر الحفظ
    await tester.enterText(find.byKey(const Key('castle_name_field')), 'قلعة المجد');
    await tester.pump();
    final enabledBtn = tester.widget<FilledButton>(
      find.byKey(const Key('save_castle_btn')),
    );
    expect(enabledBtn.onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('save_castle_btn')));
    await tester.pump();
    expect(saved?.castleName, 'قلعة المجد');

    // فتح خيار أخرى في عدد المسيرات يظهر الأنواع الإضافية
    await tester.tap(find.byKey(const Key('march_other_toggle_chip')));
    await tester.pump();
    expect(find.text('سحاب'), findsOneWidget);
    expect(find.text('أسطوري'), findsOneWidget);
    expect(find.text('صحراء غامضة'), findsOneWidget);
    expect(find.text('هرم'), findsOneWidget);

    // درع الحماية: تبديل إلى متبقي يظهر 4 خانات فقط
    await tester.tap(find.byKey(const Key('shield_mode_remaining')));
    await tester.pump();
    expect(find.byKey(const Key('shield_days_field')), findsOneWidget);
    expect(find.byKey(const Key('shield_hours_field')), findsOneWidget);
    expect(find.byKey(const Key('shield_mins_field')), findsOneWidget);
    expect(find.byKey(const Key('shield_secs_field')), findsOneWidget);
  });
}
