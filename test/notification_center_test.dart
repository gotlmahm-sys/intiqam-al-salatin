import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/notifications/models/app_notification_model.dart';
import 'package:intiqam_flutter/notifications/screens/notification_center_screen.dart';
import 'package:intiqam_flutter/notifications/services/notification_service.dart';
import 'package:intiqam_flutter/profile/models/player_profile.dart';
import 'package:intiqam_flutter/war/models/war_schedule_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-51: NotificationService Unit Tests', () {
    late StorageScopeResolver resolver;
    late NotificationService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      resolver = StorageScopeResolver(fixedUserId: 'user_notif_1');
      service = NotificationService(scopeResolver: resolver);
    });

    test(
      '1. Generates peace shield expiration alert when shield has expired',
      () async {
        final expiredProfile = PlayerProfile(
          id: 'prof_notif_1',
          playerUid: 'user_notif_1',
          updatedAt: DateTime.now().toUtc(),
          peaceShieldExpiresAt: DateTime.now().toUtc().subtract(
            const Duration(minutes: 15),
          ),
        );

        final items = await service.getNotifications(
          overrideUserId: 'user_notif_1',
          activeProfile: expiredProfile,
        );

        expect(items, isNotEmpty);
        final shieldNotif = items.firstWhere(
          (n) => n.id == 'shield_expired_alert',
        );
        expect(shieldNotif.category, equals(NotificationCategory.shield));
        expect(shieldNotif.title, contains('درع السلام منتهٍ'));
        expect(shieldNotif.isRead, isFalse);
      },
    );

    test('2. Generates upcoming war schedule notification when war is within 24 hours', () async {
      final nowUtc = DateTime.now().toUtc();
      final twoHoursLater = nowUtc.add(const Duration(hours: 2));
      final schedule = KingdomWarSchedule(
        id: 'war_sched_100',
        kingdomId: '1001',
        title: 'معركة قصر العرش الكبرى',
        dayOfWeek: twoHoursLater.weekday,
        startHourUtc: twoHoursLater.hour,
        startMinuteUtc: twoHoursLater.minute,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );

      final items = await service.getNotifications(
        overrideUserId: 'user_notif_1',
        schedules: [schedule],
      );

      expect(items, isNotEmpty);
      final warNotif = items.firstWhere(
        (n) => n.id == 'upcoming_war_war_sched_100',
      );
      expect(warNotif.category, equals(NotificationCategory.war));
      expect(warNotif.title, contains('معركة قصر العرش الكبرى'));
    });

    test(
      '3. Marks notification as read and computes unread count accurately',
      () async {
        final notif = AppNotification(
          id: 'custom_msg_1',
          title: 'رسالة إدارية',
          message: 'تم تحديث مصفوفة الحرب',
          category: NotificationCategory.coordinator,
          createdAt: DateTime.now().toUtc(),
        );

        await service.addNotification(notif, overrideUserId: 'user_notif_1');
        expect(
          await service.getUnreadCount(overrideUserId: 'user_notif_1'),
          equals(1),
        );

        await service.markAsRead(
          'custom_msg_1',
          overrideUserId: 'user_notif_1',
        );
        expect(
          await service.getUnreadCount(overrideUserId: 'user_notif_1'),
          equals(0),
        );

        final items = await service.getNotifications(
          overrideUserId: 'user_notif_1',
        );
        expect(items.firstWhere((n) => n.id == 'custom_msg_1').isRead, isTrue);
      },
    );

    test('4. Dismissing an alert removes it from active list without deleting original war data', () async {
      final notif = AppNotification(
        id: 'to_dismiss_1',
        title: 'إشعار للحذف',
        message: 'وصف التنبيه',
        category: NotificationCategory.system,
        createdAt: DateTime.now().toUtc(),
      );

      await service.addNotification(notif, overrideUserId: 'user_notif_1');
      await service.dismissNotification(
        'to_dismiss_1',
        overrideUserId: 'user_notif_1',
      );

      final items = await service.getNotifications(
        overrideUserId: 'user_notif_1',
      );
      expect(items.any((n) => n.id == 'to_dismiss_1'), isFalse);
    });

    test('5. User scoped isolation prevents User B from seeing User A notifications', () async {
      final notifA = AppNotification(
        id: 'secret_a',
        title: 'خاص بالمستخدم أ',
        message: 'محتوى سري',
        category: NotificationCategory.coordinator,
        createdAt: DateTime.now().toUtc(),
      );

      await service.addNotification(notifA, overrideUserId: 'user_notif_1');

      final itemsB = await service.getNotifications(
        overrideUserId: 'user_notif_2',
      );
      expect(itemsB.any((n) => n.id == 'secret_a'), isFalse);
    });
  });

  group('REQ-51: NotificationCenterScreen Widget Tests', () {
    testWidgets(
      'Renders app bar, filters bar, and notification list with mark all read',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final resolver = StorageScopeResolver(fixedUserId: 'widget_user');
        final notifService = NotificationService(scopeResolver: resolver);

        await notifService.addNotification(
          AppNotification(
            id: 'test_n1',
            title: 'تحذير تكتيكي عاجل',
            message: 'خصم يقترب من المنارة',
            category: NotificationCategory.war,
            createdAt: DateTime.now().toUtc(),
            isRead: false,
          ),
          overrideUserId: 'widget_user',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: NotificationCenterScreen(
              onToggleTheme: () {},
              isDarkMode: true,
              notificationService: notifService,
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('مركز الإشعارات'), findsOneWidget);
        expect(find.text('تحذير تكتيكي عاجل'), findsOneWidget);
        expect(find.text('خصم يقترب من المنارة'), findsOneWidget);

        // اختبار زر تحديد الكل كمقروء
        final markAllBtn = find.byKey(const Key('mark_all_read_btn'));
        expect(markAllBtn, findsOneWidget);
        await tester.tap(markAllBtn);
        await tester.pumpAndSettle();

        expect(find.text('تم تحديد كافة الإشعارات كمقروءة'), findsOneWidget);
      },
    );
  });
}
