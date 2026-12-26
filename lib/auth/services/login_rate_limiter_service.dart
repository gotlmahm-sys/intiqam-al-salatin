/// LoginRateLimiterService — خدمة تقييد معدل محاولات تسجيل الدخول
///
/// تُنفّذ متطلب:
/// "حد 10 محاولات/ساعة، 15/يوم" لحماية الحسابات من التخمين والهجمات المتكررة (Brute-Force)
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_service.dart';

/// نتيجة فحص حد المحاولات
class RateLimitStatus {
  final bool isAllowed;
  final String? message;
  final int remainingAttemptsThisHour;
  final int remainingAttemptsToday;
  final Duration? retryAfter;

  const RateLimitStatus({
    required this.isAllowed,
    this.message,
    this.remainingAttemptsThisHour = 10,
    this.remainingAttemptsToday = 15,
    this.retryAfter,
  });
}

class LoginRateLimiterService {
  static const String _keyPrefix = 'intiqam_login_attempts_';
  static const int maxAttemptsPerHour = 10;
  static const int maxAttemptsPerDay = 15;

  static const Duration oneHour = Duration(hours: 1);
  static const Duration oneDay = Duration(hours: 24);

  final SharedPreferences _prefs;

  LoginRateLimiterService(this._prefs);

  static Future<LoginRateLimiterService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return LoginRateLimiterService(prefs);
  }

  String _buildKey(String email) {
    final normalized = email.trim().toLowerCase();
    return '$_keyPrefix$normalized';
  }

  /// يسترجع سجل التوقيتات (millisecondsSinceEpoch) للمحاولات السابقة
  List<int> _getAttemptTimestamps(String email) {
    final raw = _prefs.getString(_buildKey(email));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => e as int).toList();
    } catch (e) {
      debugPrint('Error decoding login attempts: $e');
      return [];
    }
  }

  /// يحفظ سجل التوقيتات بعد تنقيته من السجلات الأقدم من 24 ساعة
  Future<void> _saveAttemptTimestamps(
    String email,
    List<int> timestamps,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final dayAgo = now - oneDay.inMilliseconds;
    // استبعاد المحاولات الأقدم من 24 ساعة
    final pruned = timestamps.where((t) => t >= dayAgo).toList();
    await _prefs.setString(_buildKey(email), jsonEncode(pruned));
  }

  /// يفحص هل يسمح للمستخدم بالمحاولة الآن وفق الحدود (10/ساعة، 15/يوم)
  RateLimitStatus checkRateLimit(String email) {
    if (email.trim().isEmpty) {
      return const RateLimitStatus(isAllowed: true);
    }

    final timestamps = _getAttemptTimestamps(email);
    final now = DateTime.now().millisecondsSinceEpoch;
    final hourAgo = now - oneHour.inMilliseconds;
    final dayAgo = now - oneDay.inMilliseconds;

    final attemptsLastHour = timestamps.where((t) => t >= hourAgo).toList();
    final attemptsLastDay = timestamps.where((t) => t >= dayAgo).toList();

    // فحص حد الساعة (10 محاولات)
    if (attemptsLastHour.length >= maxAttemptsPerHour) {
      // أقدم محاولة في الساعة الأخيرة لمعرفة متى تنتهي صلاحية الحظر
      attemptsLastHour.sort();
      final oldestInHour = attemptsLastHour.first;
      final unlockTime = oldestInHour + oneHour.inMilliseconds;
      final waitMs = (unlockTime - now).clamp(0, oneHour.inMilliseconds);
      final waitMins = (waitMs / 60000).ceil();

      return RateLimitStatus(
        isAllowed: false,
        message:
            'تم تجاوز الحد الأقصى لمحاولات تسجيل الدخول (10 محاولات في الساعة). يرجى الانتظار $waitMins دقيقة والمحاولة مجدداً.',
        remainingAttemptsThisHour: 0,
        remainingAttemptsToday: (maxAttemptsPerDay - attemptsLastDay.length)
            .clamp(0, maxAttemptsPerDay),
        retryAfter: Duration(milliseconds: waitMs),
      );
    }

    // فحص حد اليوم (15 محاولة)
    if (attemptsLastDay.length >= maxAttemptsPerDay) {
      attemptsLastDay.sort();
      final oldestInDay = attemptsLastDay.first;
      final unlockTime = oldestInDay + oneDay.inMilliseconds;
      final waitMs = (unlockTime - now).clamp(0, oneDay.inMilliseconds);
      final waitHours = (waitMs / 3600000).ceil();

      return RateLimitStatus(
        isAllowed: false,
        message:
            'تم تجاوز الحد الأقصى لمحاولات تسجيل الدخول اليومية (15 محاولة في اليوم). يرجى الانتظار $waitHours ساعة أو التواصل مع إدارة المملكة.',
        remainingAttemptsThisHour:
            (maxAttemptsPerHour - attemptsLastHour.length).clamp(
              0,
              maxAttemptsPerHour,
            ),
        remainingAttemptsToday: 0,
        retryAfter: Duration(milliseconds: waitMs),
      );
    }

    return RateLimitStatus(
      isAllowed: true,
      remainingAttemptsThisHour: maxAttemptsPerHour - attemptsLastHour.length,
      remainingAttemptsToday: maxAttemptsPerDay - attemptsLastDay.length,
    );
  }

  /// يُسجل محاولة تسجيل دخول جديدة
  Future<void> recordAttempt(String email, {required bool isSuccess}) async {
    if (email.trim().isEmpty) return;

    if (isSuccess) {
      // عند نجاح تسجيل الدخول، يُصفّر عداد الفشل لهذا الحساب
      await reset(email);
      return;
    }

    // عند الفشل، يُسجل وقت المحاولة
    final timestamps = _getAttemptTimestamps(email);
    timestamps.add(DateTime.now().millisecondsSinceEpoch);
    await _saveAttemptTimestamps(email, timestamps);
  }

  /// تصفير سجل المحاولات لحساب محدد
  Future<void> reset(String email) async {
    await _prefs.remove(_buildKey(email));
  }

  /// حساب مدة الانتظار التدريجية بالثواني بعد 10 محاولات فاشلة
  /// 10..11 => 60 ثانية، 12..13 => 300 ثانية، 14 => 900 ثانية، 15+ => 3600 ثانية
  static int progressiveWaitSecondsForAttempts(int failedAttempts) {
    if (failedAttempts >= 15) return 3600;
    if (failedAttempts == 14) return 900;
    if (failedAttempts >= 12) return 300;
    if (failedAttempts >= 10) return 60;
    return 0;
  }

  /// فحص حد المحاولات من جهة الخادم (check_login_rate_limit) مع الدمج مع الفحص المحلي
  Future<RateLimitStatus> checkServerRateLimit(String email) async {
    final localStatus = checkRateLimit(email);
    if (!localStatus.isAllowed) {
      return localStatus;
    }

    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty ||
        !SupabaseConfig.isConfigured ||
        SupabaseService.client == null) {
      return localStatus;
    }

    try {
      final res = await SupabaseService.client!.rpc(
        'check_login_rate_limit',
        params: {'p_identifier': normalized},
      );
      if (res is Map) {
        final allowed = res['allowed'] != false;
        final waitSeconds = (res['wait_seconds'] as num?)?.toInt() ?? 0;
        final failedAttempts = (res['failed_attempts'] as num?)?.toInt() ?? 0;
        if (!allowed) {
          final waitMins = (waitSeconds / 60).ceil().clamp(1, 1440);
          return RateLimitStatus(
            isAllowed: false,
            message:
                'تم تقييد تسجيل الدخول مؤقتاً ($failedAttempts محاولات فاشلة). يرجى الانتظار $waitMins دقيقة والمحاولة مجدداً.',
            remainingAttemptsThisHour: 0,
            remainingAttemptsToday: (maxAttemptsPerDay - failedAttempts).clamp(
              0,
              maxAttemptsPerDay,
            ),
            retryAfter: Duration(seconds: waitSeconds),
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ [LoginRateLimiterService] Server rate check fallback: $e');
    }

    return localStatus;
  }

  /// تسجيل محاولة الدخول في الخادم (record_login_attempt) والمخزن المحلي معاً
  Future<RateLimitStatus> recordServerAttempt(
    String email, {
    required bool isSuccess,
  }) async {
    await recordAttempt(email, isSuccess: isSuccess);

    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty ||
        !SupabaseConfig.isConfigured ||
        SupabaseService.client == null) {
      return checkRateLimit(email);
    }

    try {
      final res = await SupabaseService.client!.rpc(
        'record_login_attempt',
        params: {'p_identifier': normalized, 'p_success': isSuccess},
      );
      if (res is Map && res['allowed'] == false) {
        final waitSeconds = (res['wait_seconds'] as num?)?.toInt() ?? 60;
        final failedAttempts = (res['failed_attempts'] as num?)?.toInt() ?? 10;
        final waitMins = (waitSeconds / 60).ceil().clamp(1, 1440);
        return RateLimitStatus(
          isAllowed: false,
          message:
              'تم تقييد تسجيل الدخول مؤقتاً ($failedAttempts محاولات فاشلة). يرجى الانتظار $waitMins دقيقة.',
          remainingAttemptsThisHour: 0,
          remainingAttemptsToday: (maxAttemptsPerDay - failedAttempts).clamp(
            0,
            maxAttemptsPerDay,
          ),
          retryAfter: Duration(seconds: waitSeconds),
        );
      }
    } catch (e) {
      debugPrint(
        '⚠️ [LoginRateLimiterService] Server rate record fallback: $e',
      );
    }

    return checkRateLimit(email);
  }
}
