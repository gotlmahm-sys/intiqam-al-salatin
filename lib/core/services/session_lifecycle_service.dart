import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/supabase_config.dart';
import 'supabase_auth_service.dart';

/// حالة صلاحية الجلسة الحالية
enum SessionHealthStatus { valid, needsRefresh, expired, refreshing }

/// خدمة إدارة دورة حياة الجلسة وسياسة التجديد الصامت كل 12 ساعة (قابل للتعديل)
class SessionLifecycleService extends ChangeNotifier {
  static SessionLifecycleService _instance =
      SessionLifecycleService._internal();

  static const String _lastRefreshTimeKey =
      'intiqam_session_last_refresh_utc_v1';
  static const String _refreshIntervalHoursKey =
      'intiqam_session_refresh_interval_hours_v1';

  final SupabaseAuthService _authService;

  Duration _refreshInterval = const Duration(hours: 12);
  DateTime? _lastRefreshedAtUtc;
  bool _isRefreshing = false;
  Timer? _periodicCheckTimer;

  SessionLifecycleService._internal({SupabaseAuthService? authService})
    : _authService = authService ?? SupabaseAuthService.instance {
    _initLifecycle();
  }

  factory SessionLifecycleService({SupabaseAuthService? authService}) {
    if (authService != null) {
      return SessionLifecycleService._internal(authService: authService);
    }
    return _instance;
  }

  static SessionLifecycleService get instance => _instance;

  @visibleForTesting
  static void resetForTesting({SessionLifecycleService? custom}) {
    _instance._periodicCheckTimer?.cancel();
    _instance = custom ?? SessionLifecycleService._internal();
  }

  /// إيقاف المؤقت الدوري للجلسة
  void cancelTimer() {
    _periodicCheckTimer?.cancel();
    _periodicCheckTimer = null;
  }

  Duration get refreshInterval => _refreshInterval;
  DateTime? get lastRefreshedAtUtc => _lastRefreshedAtUtc;
  bool get isRefreshing => _isRefreshing;

  void _initLifecycle() {
    _loadSettings();
    _periodicCheckTimer?.cancel();
    // فحص دوري كل 15 دقيقة
    _periodicCheckTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      checkAndRefreshIfNeeded();
    });
  }

  Future<void> init() async {
    await _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hours = prefs.getInt(_refreshIntervalHoursKey);
      if (hours != null) {
        _refreshInterval = Duration(hours: hours);
      }

      final rawTime = prefs.getString(_lastRefreshTimeKey);
      if (rawTime != null) {
        _lastRefreshedAtUtc = DateTime.tryParse(rawTime);
      } else {
        _lastRefreshedAtUtc = DateTime.now().toUtc();
      }
    } catch (_) {}
  }

  /// تعديل مدة التجديد الافتراضية للجلسة (تعديل مركزي)
  Future<void> setRefreshInterval(Duration duration) async {
    _refreshInterval = duration;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_refreshIntervalHoursKey, duration.inHours);
    } catch (_) {}
    notifyListeners();
  }

  /// هل حان موعد التجديد الصامت للجلسة؟
  bool get isRefreshDue {
    if (!_authService.isAuthenticated) return false;
    if (_lastRefreshedAtUtc == null) return true;
    final now = DateTime.now().toUtc();
    return now.difference(_lastRefreshedAtUtc!) >= _refreshInterval;
  }

  /// التحقق من صلاحية الجلسة والتجديد الصامت عند الاستحقاق
  Future<SessionHealthStatus> checkAndRefreshIfNeeded() async {
    if (!_authService.isAuthenticated) {
      return SessionHealthStatus.expired;
    }

    if (!isRefreshDue) {
      return SessionHealthStatus.valid;
    }

    return await performSilentRefresh();
  }

  /// تنفيذ التجديد الصامت للجلسة دون مطالبة المستخدم بكلمة المرور
  Future<SessionHealthStatus> performSilentRefresh() async {
    if (_isRefreshing) return SessionHealthStatus.refreshing;
    if (!_authService.isAuthenticated) return SessionHealthStatus.expired;

    _isRefreshing = true;
    notifyListeners();

    try {
      debugPrint(
        '🔄 [SessionLifecycle] بدء التجديد الصامت للجلسة (سياسة كل ${_refreshInterval.inHours} ساعة)...',
      );

      // محاولة تجديد الجلسة الرسمية عبر استعادة/تحديث بيانات المستخدم
      final currentUser = _authService.currentSession;
      UserSessionState refreshedState = currentUser;
      if (_authService.isAvailable && SupabaseConfig.isConfigured) {
        refreshedState = await _authService.fetchUserSession(
          currentUser.userId,
          currentUser.email,
        );
      }

      if (refreshedState.isAuthenticated &&
          refreshedState.accountStatus == AccountStatus.active) {
        _lastRefreshedAtUtc = DateTime.now().toUtc();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _lastRefreshTimeKey,
          _lastRefreshedAtUtc!.toIso8601String(),
        );

        debugPrint('✅ [SessionLifecycle] تم التجديد الصامت للجلسة بنجاح.');
        _isRefreshing = false;
        notifyListeners();
        return SessionHealthStatus.valid;
      } else {
        debugPrint('⚠️ [SessionLifecycle] فشل التجديد: الحساب معلق أو ملغى.');
        _isRefreshing = false;
        notifyListeners();
        return SessionHealthStatus.expired;
      }
    } catch (e) {
      debugPrint('⚠️ [SessionLifecycle] خطأ في التجديد الصامت للجلسة: $e');
      _isRefreshing = false;
      notifyListeners();
      // في حال انقطاع الشبكة، لا نطرد المستخدم قسرياً طالما الجلسة المحلية موجودة
      return SessionHealthStatus.valid;
    }
  }

  /// تسجيل بداية جلسة جديدة بعد تسجيل الدخول
  Future<void> recordNewSessionStart() async {
    _lastRefreshedAtUtc = DateTime.now().toUtc();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastRefreshTimeKey,
        _lastRefreshedAtUtc!.toIso8601String(),
      );
    } catch (_) {}
    notifyListeners();
  }

  static const String _activeSessionTokenPrefix =
      'intiqam_active_session_token_';

  /// إصدار وتسجيل رمز جلسة جديد فريد للحساب لمنع التزامن [REQ-36]
  Future<String> issueActiveSessionToken(String userId) async {
    final token =
        'sess_${DateTime.now().millisecondsSinceEpoch}_${userId.hashCode.abs()}';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_activeSessionTokenPrefix$userId', token);
    } catch (_) {}
    return token;
  }

  /// التحقق من أن رمز الجلسة الحالي هو الأحدث وغير ملغى بواسطة جلسة أحدث
  Future<bool> verifySessionTokenValidity(
    String userId,
    String currentToken,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final latestToken = prefs.getString('$_activeSessionTokenPrefix$userId');
      if (latestToken == null) return true;
      return latestToken == currentToken;
    } catch (_) {
      return true;
    }
  }

  /// إنهاء الجلسة المحلية بسبب تسجيل دخول متزامن أحدث [REQ-36]
  Future<void> terminateConcurrentSession(String userId) async {
    debugPrint(
      '⚠️ [SessionLifecycle] تم اكتشاف جلسة أحدث للمستخدم ($userId). إنهاء الجلسة المحلية.',
    );
    final current = _authService.currentSession;
    if (current.userId == userId) {
      await _authService.terminateSessionByConcurrentLogin();
    }
    notifyListeners();
  }

  /// إلغاء جلسة محددة أو كل الجلسات الأخرى عبر الخادم عند توفره
  Future<int> revokeSessions({
    String? sessionToken,
    bool revokeAllOthers = false,
    String? keepSessionToken,
  }) async {
    final current = _authService.currentSession;
    if (current.userId.isEmpty) return 0;

    if (revokeAllOthers && keepSessionToken != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          '$_activeSessionTokenPrefix${current.userId}',
          keepSessionToken,
        );
      } catch (_) {}
    } else if (sessionToken != null && sessionToken == current.sessionToken) {
      await _authService.signOut();
    }

    if (SupabaseConfig.isConfigured && _authService.isAvailable) {
      try {
        final res = await _authService.client?.rpc(
          'revoke_user_session',
          params: {
            'p_session_token': sessionToken,
            'p_revoke_all_others': revokeAllOthers,
            'p_keep_session_token': keepSessionToken,
          },
        );
        if (res is int) return res;
      } catch (e) {
        debugPrint('⚠️ [SessionLifecycle] revokeSessions RPC fallback: $e');
      }
    }
    return 1;
  }

  @override
  void dispose() {
    _periodicCheckTimer?.cancel();
    super.dispose();
  }
}
