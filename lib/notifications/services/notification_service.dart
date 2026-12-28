import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../profile/models/player_profile.dart';
import '../../war/models/war_schedule_model.dart';
import '../models/app_notification_model.dart';

/// خدمة إدارة مركز الإشعارات والتنبيهات الميدانية [REQ-51]
class NotificationService {
  static const String baseKey = 'notifications_v1';

  final StorageScopeResolver _scopeResolver;
  final SharedPreferences Function()? prefsProvider;

  NotificationService({StorageScopeResolver? scopeResolver, this.prefsProvider})
    : _scopeResolver = scopeResolver ?? StorageScopeResolver();

  Future<SharedPreferences> _getPrefs() async {
    final provider = prefsProvider;
    if (provider != null) {
      return provider();
    }
    return SharedPreferences.getInstance();
  }

  /// استرجاع قائمة الإشعارات المفحوصة والمحدثة
  Future<List<AppNotification>> getNotifications({
    String? overrideUserId,
    int? kingdomNumber,
    PlayerProfile? activeProfile,
    List<KingdomWarSchedule>? schedules,
  }) async {
    final prefs = await _getPrefs();
    final raw = await _scopeResolver.readScopedKingdomString(
      prefs,
      baseKey,
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );

    List<AppNotification> items = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List;
        items = decoded
            .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
            .where((n) => !n.isDismissed)
            .toList();
      } catch (_) {}
    }

    // فحص تلقائي لتوليد تنبيهات درع السلام ومضاد التجسس
    if (activeProfile != null) {
      bool changed = false;
      final shieldNotif = _checkPeaceShieldNotification(activeProfile, items);
      if (shieldNotif != null) {
        items.insert(0, shieldNotif);
        changed = true;
      }
      final antiSpyNotif = _checkAntiSpyNotification(activeProfile, items);
      if (antiSpyNotif != null) {
        items.insert(0, antiSpyNotif);
        changed = true;
      }
      if (changed) {
        await _saveNotifications(
          prefs,
          items,
          overrideUserId: overrideUserId,
          kingdomNumber: kingdomNumber,
        );
      }
    }

    // فحص تلقائي لتوليد تنبيهات الحروب ومواعيدها
    if (schedules != null && schedules.isNotEmpty) {
      final scheduleNotifs = _checkWarSchedulesNotifications(schedules, items);
      if (scheduleNotifs.isNotEmpty) {
        items.insertAll(0, scheduleNotifs);
        await _saveNotifications(
          prefs,
          items,
          overrideUserId: overrideUserId,
          kingdomNumber: kingdomNumber,
        );
      }
    }

    // ترتيب زمني تنازلي (الأحدث أولاً)
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  /// حساب عدد الإشعارات غير المقروءة
  Future<int> getUnreadCount({
    String? overrideUserId,
    int? kingdomNumber,
  }) async {
    final items = await getNotifications(
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );
    return items.where((n) => !n.isRead).length;
  }

  /// وضع علامة مقروء على إشعار معين
  Future<void> markAsRead(
    String id, {
    String? overrideUserId,
    int? kingdomNumber,
  }) async {
    final prefs = await _getPrefs();
    final items = await getNotifications(
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );

    final updated = items.map((n) {
      if (n.id == id) {
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();

    await _saveNotifications(
      prefs,
      updated,
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );
  }

  /// تحديد كافة الإشعارات كمقروءة
  Future<void> markAllAsRead({
    String? overrideUserId,
    int? kingdomNumber,
  }) async {
    final prefs = await _getPrefs();
    final items = await getNotifications(
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );

    final updated = items.map((n) => n.copyWith(isRead: true)).toList();
    await _saveNotifications(
      prefs,
      updated,
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );
  }

  /// إخفاء/مسح إشعار من العرض
  Future<void> dismissNotification(
    String id, {
    String? overrideUserId,
    int? kingdomNumber,
  }) async {
    final prefs = await _getPrefs();
    final items = await getNotifications(
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );

    final updated = items
        .map((n) {
          if (n.id == id) {
            return n.copyWith(isDismissed: true);
          }
          return n;
        })
        .where((n) => !n.isDismissed)
        .toList();

    await _saveNotifications(
      prefs,
      updated,
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );
  }

  /// إضافة إشعار يدوي جديد (مثلاً من المنسق أو النظام)
  Future<void> addNotification(
    AppNotification notification, {
    String? overrideUserId,
    int? kingdomNumber,
  }) async {
    final prefs = await _getPrefs();
    final items = await getNotifications(
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );

    items.removeWhere((n) => n.id == notification.id);
    items.insert(0, notification);

    await _saveNotifications(
      prefs,
      items,
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );
  }

  Future<void> _saveNotifications(
    SharedPreferences prefs,
    List<AppNotification> items, {
    String? overrideUserId,
    int? kingdomNumber,
  }) async {
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await _scopeResolver.writeScopedKingdomString(
      prefs,
      baseKey,
      encoded,
      overrideUserId: overrideUserId,
      kingdomNumber: kingdomNumber,
    );
  }

  AppNotification? _checkPeaceShieldNotification(
    PlayerProfile profile,
    List<AppNotification> existing,
  ) {
    if (profile.peaceShieldExpiresAt == null) return null;

    final now = DateTime.now().toUtc();
    final expiryIso = profile.peaceShieldExpiresAt!.toUtc().toIso8601String();
    final remaining = profile.peaceShieldExpiresAt!.difference(now);
    final alertMinutes =
        int.tryParse(profile.customFields['shield_alert_minutes']?.toString() ?? '') ??
            30;

    if (remaining.isNegative) {
      // منتهي (مفتاح فريد يمنع التكرار لنفس وقت الانتهاء)
      final id = 'shield_expired_$expiryIso';
      if (existing.any((n) => n.id == id)) return null;
      return AppNotification(
        id: id,
        title: 'تحذير: درع الحماية منتهٍ',
        message:
            'انتهت مدة درع الحماية المسجلة. يرجى التحقق من حالة القلعة وتحديث العداد.',
        category: NotificationCategory.shield,
        createdAt: now,
      );
    } else if (alertMinutes > 0 && remaining.inMinutes <= alertMinutes) {
      final id = 'shield_soon_${alertMinutes}_$expiryIso';
      if (existing.any((n) => n.id == id)) return null;
      return AppNotification(
        id: id,
        title: 'تذكير: درع الحماية يوشك على الانتهاء',
        message:
            'يتبقى ${remaining.inMinutes} دقيقة على انتهاء مدة درع الحماية المسجلة.',
        category: NotificationCategory.shield,
        createdAt: now,
      );
    }
    return null;
  }

  AppNotification? _checkAntiSpyNotification(
    PlayerProfile profile,
    List<AppNotification> existing,
  ) {
    if (profile.antiSpyExpiresAt == null) return null;

    final now = DateTime.now().toUtc();
    final expiryIso = profile.antiSpyExpiresAt!.toUtc().toIso8601String();
    final remaining = profile.antiSpyExpiresAt!.difference(now);
    final alertMinutes =
        int.tryParse(profile.customFields['antispy_alert_minutes']?.toString() ?? '') ??
            30;

    if (remaining.isNegative) {
      final id = 'antispy_expired_$expiryIso';
      if (existing.any((n) => n.id == id)) return null;
      return AppNotification(
        id: id,
        title: 'تحذير: مضاد التجسس منتهٍ',
        message: 'انتهت مدة مضاد التجسس المسجلة. يرجى تحديث العداد عند التفعيل.',
        category: NotificationCategory.shield,
        createdAt: now,
      );
    } else if (alertMinutes > 0 && remaining.inMinutes <= alertMinutes) {
      final id = 'antispy_soon_${alertMinutes}_$expiryIso';
      if (existing.any((n) => n.id == id)) return null;
      return AppNotification(
        id: id,
        title: 'تذكير: مضاد التجسس يوشك على الانتهاء',
        message:
            'يتبقى ${remaining.inMinutes} دقيقة على انتهاء مدة مضاد التجسس المسجلة.',
        category: NotificationCategory.shield,
        createdAt: now,
      );
    }
    return null;
  }

  List<AppNotification> _checkWarSchedulesNotifications(
    List<KingdomWarSchedule> schedules,
    List<AppNotification> existing,
  ) {
    final notifs = <AppNotification>[];
    final now = DateTime.now().toUtc();

    for (final schedule in schedules) {
      final nextUtc = schedule.nextOccurrenceUtc();
      final diff = nextUtc.difference(now);

      // تنبيه بالحروب القادمة خلال 24 ساعة
      if (diff.inSeconds > 0 && diff.inHours <= 24) {
        final id = 'upcoming_war_${schedule.id}';
        if (!existing.any((n) => n.id == id)) {
          notifs.add(
            AppNotification(
              id: id,
              title: '⚔️ موعد حرب قادم: ${schedule.title}',
              message:
                  'تبدأ المعركة بعد ${diff.inHours} ساعة و ${diff.inMinutes % 60} دقيقة بالتوقيت الموحد.',
              category: NotificationCategory.war,
              createdAt: now,
              relatedWarId: schedule.id,
            ),
          );
        }
      }
    }
    return notifs;
  }
}
