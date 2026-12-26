import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../rbac/models/rbac_models.dart';
import '../config/supabase_config.dart';
import 'supabase_service.dart';

/// حالة حساب المستخدم المعتمدة في الخادم
enum AccountStatus {
  active, // حساب نشط ومعتمد
  pendingApproval, // حساب جديد بانتظار اعتماد المنسق أو المالك
  suspended, // حساب معطل / مجمد
  unknown,
}

/// ملخص جلسة وصلاحيات المستخدم الحالية
class UserSessionState {
  final String userId;
  final String email;
  final String? displayName;
  final AccountStatus accountStatus;
  final List<String> rawRoles;
  final AppRole primaryRole;
  final bool isOwner;

  final String? phoneNumber;
  final List<String> linkedProviders;
  final String? sessionToken;
  final bool isTerminatedByConcurrentLogin;

  const UserSessionState({
    required this.userId,
    required this.email,
    this.displayName,
    this.phoneNumber,
    this.linkedProviders = const ['email'],
    required this.accountStatus,
    required this.rawRoles,
    required this.primaryRole,
    required this.isOwner,
    this.sessionToken,
    this.isTerminatedByConcurrentLogin = false,
  });

  bool get isAuthenticated =>
      userId.isNotEmpty && !isTerminatedByConcurrentLogin;

  UserSessionState copyWith({
    String? userId,
    String? email,
    String? displayName,
    String? phoneNumber,
    List<String>? linkedProviders,
    AccountStatus? accountStatus,
    List<String>? rawRoles,
    AppRole? primaryRole,
    bool? isOwner,
    String? sessionToken,
    bool? isTerminatedByConcurrentLogin,
  }) {
    return UserSessionState(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      linkedProviders: linkedProviders ?? this.linkedProviders,
      accountStatus: accountStatus ?? this.accountStatus,
      rawRoles: rawRoles ?? this.rawRoles,
      primaryRole: primaryRole ?? this.primaryRole,
      isOwner: isOwner ?? this.isOwner,
      sessionToken: sessionToken ?? this.sessionToken,
      isTerminatedByConcurrentLogin:
          isTerminatedByConcurrentLogin ?? this.isTerminatedByConcurrentLogin,
    );
  }

  factory UserSessionState.empty() => const UserSessionState(
    userId: '',
    email: '',
    displayName: null,
    phoneNumber: null,
    linkedProviders: [],
    accountStatus: AccountStatus.unknown,
    rawRoles: [],
    primaryRole: AppRole.player,
    isOwner: false,
    sessionToken: null,
    isTerminatedByConcurrentLogin: false,
  );
}

/// نتيجة استهلاك رمز الدعوة أو الربط
class InvitationRedeemResult {
  final bool success;
  final String? role;
  final String? kingdomId;
  final String? coordinatorId;
  final String? action;
  final String? errorMessage;

  const InvitationRedeemResult({
    required this.success,
    this.role,
    this.kingdomId,
    this.coordinatorId,
    this.action,
    this.errorMessage,
  });
}

/// سجل الدعوة أو رمز الربط
class InvitationRecord {
  final String id;
  final String? rawCode;
  final String codeHash;
  final String targetRole;
  final String? kingdomId;
  final String? targetCoordinatorId;
  final DateTime expiresAt;
  final bool isInstantToken;
  final bool isUsed;
  final DateTime? usedAt;
  final String? usedBy;
  final bool isRevoked;
  final DateTime? revokedAt;
  final String createdBy;
  final DateTime createdAt;
  final String? inviteeName;
  final String? inviteeGameUid;
  final String? kingdomName;
  final int? kingdomNumber;
  final String? leaderLineId;
  final String? leaderWhatsapp;
  final String? leaderQrCodeUrl;
  final String? leaderNotes;
  final int? maxUsers;
  final int? maxCoordinators;
  final int? maxAssistants;
  final int? maxPlayers;
  final int? maxActiveInvitations;
  final int? defaultInviteTtlHours;

  const InvitationRecord({
    required this.id,
    this.rawCode,
    required this.codeHash,
    required this.targetRole,
    this.kingdomId,
    this.targetCoordinatorId,
    required this.expiresAt,
    this.isInstantToken = false,
    this.isUsed = false,
    this.usedAt,
    this.usedBy,
    this.isRevoked = false,
    this.revokedAt,
    required this.createdBy,
    required this.createdAt,
    this.inviteeName,
    this.inviteeGameUid,
    this.kingdomName,
    this.kingdomNumber,
    this.leaderLineId,
    this.leaderWhatsapp,
    this.leaderQrCodeUrl,
    this.leaderNotes,
    this.maxUsers,
    this.maxCoordinators,
    this.maxAssistants,
    this.maxPlayers,
    this.maxActiveInvitations,
    this.defaultInviteTtlHours,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get isRevokedStatus => isRevoked || revokedAt != null;
  bool get isActive => !isUsed && !isRevokedStatus && !isExpired;

  InvitationRecord copyWith({
    bool? isUsed,
    DateTime? usedAt,
    String? usedBy,
    bool? isRevoked,
    DateTime? revokedAt,
    String? targetCoordinatorId,
    String? inviteeName,
    String? inviteeGameUid,
    String? kingdomName,
    int? kingdomNumber,
    String? leaderLineId,
    String? leaderWhatsapp,
    String? leaderQrCodeUrl,
    String? leaderNotes,
    int? maxUsers,
    int? maxCoordinators,
    int? maxAssistants,
    int? maxPlayers,
    int? maxActiveInvitations,
    int? defaultInviteTtlHours,
  }) {
    return InvitationRecord(
      id: id,
      rawCode: rawCode,
      codeHash: codeHash,
      targetRole: targetRole,
      kingdomId: kingdomId,
      targetCoordinatorId: targetCoordinatorId ?? this.targetCoordinatorId,
      expiresAt: expiresAt,
      isInstantToken: isInstantToken,
      isUsed: isUsed ?? this.isUsed,
      usedAt: usedAt ?? this.usedAt,
      usedBy: usedBy ?? this.usedBy,
      isRevoked: isRevoked ?? this.isRevoked,
      revokedAt: revokedAt ?? this.revokedAt,
      createdBy: createdBy,
      createdAt: createdAt,
      inviteeName: inviteeName ?? this.inviteeName,
      inviteeGameUid: inviteeGameUid ?? this.inviteeGameUid,
      kingdomName: kingdomName ?? this.kingdomName,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      leaderLineId: leaderLineId ?? this.leaderLineId,
      leaderWhatsapp: leaderWhatsapp ?? this.leaderWhatsapp,
      leaderQrCodeUrl: leaderQrCodeUrl ?? this.leaderQrCodeUrl,
      leaderNotes: leaderNotes ?? this.leaderNotes,
      maxUsers: maxUsers ?? this.maxUsers,
      maxCoordinators: maxCoordinators ?? this.maxCoordinators,
      maxAssistants: maxAssistants ?? this.maxAssistants,
      maxPlayers: maxPlayers ?? this.maxPlayers,
      maxActiveInvitations:
          maxActiveInvitations ?? this.maxActiveInvitations,
      defaultInviteTtlHours:
          defaultInviteTtlHours ?? this.defaultInviteTtlHours,
    );
  }
}

/// بيانات حساب معلق بانتظار الاعتماد
class PendingApprovalUser {
  final String id;
  final String email;
  final String? displayName;
  final String? inGameUid;
  final DateTime createdAt;

  const PendingApprovalUser({
    required this.id,
    required this.email,
    this.displayName,
    this.inGameUid,
    required this.createdAt,
  });
}

/// خدمة إدارة المصادقة والجلسات عبر Supabase Auth
class SupabaseAuthService {
  static SupabaseAuthService _instance = SupabaseAuthService._internal();

  final SupabaseClient? _client;
  final ValueNotifier<UserSessionState> _sessionNotifier =
      ValueNotifier<UserSessionState>(UserSessionState.empty());
  StreamSubscription<AuthState>? _authSubscription;

  SupabaseAuthService._internal({SupabaseClient? client})
    : _client = client ?? SupabaseService.client {
    _initAuthListener();
  }

  factory SupabaseAuthService({SupabaseClient? client}) {
    if (client != null) {
      return SupabaseAuthService._internal(client: client);
    }
    return _instance;
  }

  static SupabaseAuthService get instance => _instance;

  @visibleForTesting
  static void resetForTesting({SupabaseAuthService? customInstance}) {
    _instance._authSubscription?.cancel();
    _instance = customInstance ?? SupabaseAuthService._internal();
  }

  ValueListenable<UserSessionState> get sessionNotifier => _sessionNotifier;

  UserSessionState get currentSession => _sessionNotifier.value;

  bool get isAuthenticated => _sessionNotifier.value.isAuthenticated;

  AppRole get authoritativeRole => _sessionNotifier.value.primaryRole;

  bool get isAvailable => _client != null;

  SupabaseClient? get client => _client;

  User? get currentAuthUser => _client?.auth.currentUser;

  Stream<AuthState>? get authStateChanges => _client?.auth.onAuthStateChange;

  /// إعادة ربط مستمع الجلسات عند اكتمال تهيئة SupabaseService
  void rebindClient() {
    final currentSessionState = _sessionNotifier.value;
    _instance._authSubscription?.cancel();
    _instance = SupabaseAuthService._internal();
    if (currentSessionState.isAuthenticated) {
      _instance._sessionNotifier.value = currentSessionState;
    }
  }

  void _initAuthListener() {
    if (_client == null) return;
    _authSubscription?.cancel();
    try {
      _authSubscription = _client.auth.onAuthStateChange.listen((data) async {
        final event = data.event;
        final session = data.session;
        if (event == AuthChangeEvent.signedOut || session == null) {
          _updateSession(UserSessionState.empty());
        } else if (event == AuthChangeEvent.signedIn ||
            event == AuthChangeEvent.tokenRefreshed ||
            event == AuthChangeEvent.userUpdated) {
          final user = session.user;
          try {
            final state = await fetchUserSession(user.id, user.email ?? '');
            _updateSession(state);
          } catch (e) {
            debugPrint(
              '⚠️ [SupabaseAuthService] خطأ في تحديث الجلسة بعد الحدث: $e',
            );
            _updateSession(UserSessionState.empty());
          }
        }
      });
    } catch (_) {}
  }

  void _updateSession(UserSessionState state) {
    _sessionNotifier.value = state;
    _syncToLocalCache(state);
  }

  Future<void> _syncToLocalCache(UserSessionState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (state.userId.isNotEmpty &&
          state.accountStatus == AccountStatus.active) {
        await prefs.setString(
          'local_rbac_current_role',
          state.primaryRole.name,
        );
        await prefs.setString('supabase_session_user_id', state.userId);
        await prefs.setString('supabase_session_email', state.email);
      } else {
        await prefs.setString('local_rbac_current_role', AppRole.player.name);
        await prefs.remove('supabase_session_user_id');
        await prefs.remove('supabase_session_email');
      }
    } catch (_) {}
  }

  Future<void> switchSession(UserSessionState state) async {
    _sessionNotifier.value = state;
    await _syncToLocalCache(state);
  }

  /// إنهاء الجلسة بسبب تسجيل دخول متزامن أحدث [REQ-36]
  Future<void> terminateSessionByConcurrentLogin() async {
    final current = _sessionNotifier.value;
    if (current.isAuthenticated) {
      _sessionNotifier.value = current.copyWith(
        isTerminatedByConcurrentLogin: true,
      );
      await _syncToLocalCache(_sessionNotifier.value);
    }
  }

  /// تطبيق جلسة معاينة محلية معزولة (Demo Mode فقط — محظور عند تهيئة Supabase الحي)
  Future<void> applyDemoSession(UserSessionState state) async {
    if (SupabaseService.isInitialized) return;
    _sessionNotifier.value = state;
  }

  @visibleForTesting
  Future<void> setSessionForTesting(UserSessionState state) async {
    _sessionNotifier.value = state;
    await _syncToLocalCache(state);
  }

  /// استعادة جلسة المستخدم الموثوقة من Supabase عند بدء تشغيل التطبيق
  Future<UserSessionState> restoreSession() async {
    if (_client == null) {
      if (currentSession.isAuthenticated) {
        return currentSession;
      }
      _updateSession(UserSessionState.empty());
      return currentSession;
    }

    final user = _client.auth.currentUser;
    if (user == null || user.email == null) {
      _updateSession(UserSessionState.empty());
      return currentSession;
    }

    try {
      final state = await fetchUserSession(user.id, user.email!);
      _updateSession(state);
      return state;
    } catch (e) {
      debugPrint('⚠️ [SupabaseAuthService] فشل استعادة الجلسة من الخادم: $e');
      // أمان وفشل آمن (Fail-safe): لا نمنح أي صلاحيات مرتفعة عند الفشل
      _updateSession(UserSessionState.empty());
      return currentSession;
    }
  }

  /// تحديد الدور الفعلي الحاكم للصلاحيات الأمنية
  /// يضمن عدم إمكانية تصعيد الصلاحيات بمجرد تعديل محلي في SharedPreferences
  Future<AppRole> getEffectiveRole() async {
    // 1. إذا كان هناك جلسة مصادقة نشطة من Supabase:
    if (isAuthenticated) {
      final session = currentSession;
      // التحقق من حالة الحساب: الحسابات غير النشطة لا تمنح أي دور إداري
      if (session.accountStatus == AccountStatus.active) {
        return session.primaryRole;
      }
      return AppRole.player;
    }

    // 2. إذا كان عميل Supabase مهيأ ومربوطاً بالخادم السحابي:
    // المستخدم غير مسجل، فيعامل قطعياً كزائر/لاعب عادي لمنع التصعيد المحلي
    if (isAvailable && SupabaseConfig.isConfigured) {
      return AppRole.player;
    }

    // 3. في وضع المعاينة المحلية فقط (LOCAL_DEV_PREVIEW=true) لأغراض الاختبار المحلي:
    // في الإنتاج أو الوضع العادي لا يُسمح مطلقاً برفع الدور من SharedPreferences.
    const isLocalDevPreview = bool.fromEnvironment(
      'LOCAL_DEV_PREVIEW',
      defaultValue: false,
    );
    if (!isLocalDevPreview) {
      return AppRole.player;
    }

    final prefs = await SharedPreferences.getInstance();
    final roleName =
        prefs.getString('local_rbac_current_role') ?? AppRole.player.name;
    return AppRole.values.firstWhere(
      (r) => r.name == roleName,
      orElse: () => AppRole.player,
    );
  }

  /// تسجيل الدخول بالبريد وكلمة المرور
  Future<UserSessionState> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final c = _client;
    if (c == null) {
      if (!SupabaseConfig.isConfigured) {
        throw Exception(
          'خدمة Supabase غير مهيأة (المفتاح العام SUPABASE_ANON_KEY مفقود). '
          'لتسجيل الدخول السحابي، شغّل التطبيق مع ملف .env أو استخدم الوضع المحلي الآمن أو حسابات الاختبار.',
        );
      }
      throw Exception(
        'تعذر الاتصال بخدمة Supabase. يرجى التحقق من اتصالك بالإنترنت.',
      );
    }

    try {
      final response = await c.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final user = response.user;
      if (user == null) {
        throw Exception('فشل الحصول على بيانات المستخدم بعد تسجيل الدخول');
      }

      final state = await fetchUserSession(user.id, user.email ?? email);
      _updateSession(state);
      return state;
    } on AuthException catch (e) {
      debugPrint('Supabase Auth error: ${e.message}');
      final msg = e.message.toLowerCase();
      if (msg.contains('invalid login credentials') ||
          msg.contains('invalid_credentials')) {
        throw Exception(
          'بيانات الدخول غير صحيحة. يرجى التأكد من البريد وكلمة المرور.',
        );
      } else if (msg.contains('email not confirmed')) {
        throw Exception('البريد الإلكتروني لم يتم تأكيده بعد.');
      }
      rethrow;
    } catch (e) {
      debugPrint('Unexpected sign in error: $e');
      rethrow;
    }
  }

  /// إنشاء حساب جديد مدعو فقط: لا يتم إنشاء أي حساب قبل التحقق الخدمي من كود الدعوة.
  Future<UserSessionState> signUp({
    required String email,
    required String password,
    String? displayName,
    String? invitationCode,
    String? inGameUid,
    Map<String, dynamic>? userData,
  }) async {
    final code = invitationCode?.trim() ?? '';
    if (code.isEmpty) {
      throw Exception(
        'لا يمكن إنشاء حساب جديد بدون كود دعوة صالح. اطلب كوداً من Owner أو قائد المملكة.',
      );
    }

    final reg = await registerWithInvitationCode(
      rawCode: code,
      email: email,
      password: password,
      displayName: displayName,
      inGameUid: inGameUid,
    );
    if (!reg.success) {
      throw Exception(reg.errorMessage ?? 'تعذر إتمام التسجيل برمز الدعوة.');
    }
    return currentSession;
  }

  /// تسجيل الخروج
  Future<void> signOut() async {
    if (_client != null) {
      try {
        await _client.auth.signOut();
      } catch (_) {}
    }
    _sessionNotifier.value = UserSessionState.empty();
    await _syncToLocalCache(UserSessionState.empty());
  }

  /// طلب إعادة تعيين كلمة المرور عبر رابط آمن (دون كشف وجود الحساب من عدمه)
  Future<void> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty) {
      throw Exception('يرجى إدخال البريد الإلكتروني لإرسال رابط الاستعادة.');
    }
    if (_client == null || !SupabaseConfig.isConfigured) {
      throw Exception('خدمة Supabase السحابية غير مهيأة بعد.');
    }
    try {
      await _client.auth.resetPasswordForEmail(cleanEmail);
    } catch (e) {
      // عدم كشف وجود الحساب من عدمه في رسائل الاستعادة للمستخدم
      debugPrint('Password reset request handled: $e');
    }
  }

  /// تسجيل الدخول عبر Google
  Future<UserSessionState> signInWithGoogle() async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        await _client.auth.signInWithOAuth(OAuthProvider.google);
        final user = _client.auth.currentUser;
        if (user != null) {
          final state = await fetchUserSession(user.id, user.email ?? '');
          _updateSession(state);
          return state;
        }
        // على الويب قد يتم التوجيه لصفحة Google OAuth قبل عودة الجلسة
        return UserSessionState.empty();
      } catch (e) {
        debugPrint('OAuth Google error: $e');
        rethrow;
      }
    }
    const isLocalDevPreview = bool.fromEnvironment(
      'LOCAL_DEV_PREVIEW',
      defaultValue: false,
    );
    if (!isLocalDevPreview) {
      throw Exception('خدمة تسجيل الدخول عبر Google غير مهيأة بعد.');
    }
    const mockState = UserSessionState(
      userId: 'usr_google_mock',
      email: 'player.google@gmail.com',
      displayName: 'مقاتل Google',
      accountStatus: AccountStatus.active,
      rawRoles: ['player'],
      primaryRole: AppRole.player,
      isOwner: false,
      linkedProviders: ['google'],
    );
    _updateSession(mockState);
    return mockState;
  }

  /// تسجيل الدخول عبر Apple / iCloud (Sign in with Apple)
  Future<UserSessionState> signInWithApple() async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        await _client.auth.signInWithOAuth(OAuthProvider.apple);
        final user = _client.auth.currentUser;
        if (user != null) {
          final state = await fetchUserSession(user.id, user.email ?? '');
          _updateSession(state);
          return state;
        }
        return UserSessionState.empty();
      } catch (e) {
        debugPrint('OAuth Apple error: $e');
        rethrow;
      }
    }
    const isLocalDevPreview = bool.fromEnvironment(
      'LOCAL_DEV_PREVIEW',
      defaultValue: false,
    );
    if (!isLocalDevPreview) {
      throw Exception('خدمة تسجيل الدخول عبر Apple غير مهيأة بعد.');
    }
    const mockState = UserSessionState(
      userId: 'usr_apple_mock',
      email: 'player.apple@icloud.com',
      displayName: 'فارس Apple',
      accountStatus: AccountStatus.active,
      rawRoles: ['player'],
      primaryRole: AppRole.player,
      isOwner: false,
      linkedProviders: ['apple'],
    );
    _updateSession(mockState);
    return mockState;
  }

  /// السماح بمحاكاة OTP في اختبارات الوحدة فقط (معطل افتراضياً في الإنتاج)
  @visibleForTesting
  static bool allowOfflineMockForTesting = false;

  /// إرسال رمز التحقق OTP لرقم الهاتف
  Future<bool> signInWithPhoneOtp(String phone) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) {
      throw Exception('يرجى إدخال رقم هاتف صحيح');
    }
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        await _client.auth.signInWithOtp(phone: cleanPhone);
        return true;
      } catch (e) {
        debugPrint('Phone OTP error: $e');
        rethrow;
      }
    }
    // محاكاة الإرسال المحلي
    return true;
  }

  /// التحقق من رمز OTP لرقم الهاتف وإتمام تسجيل الدخول دون إنشاء بريد وهمي
  Future<UserSessionState> verifyPhoneOtp({
    required String phone,
    required String token,
  }) async {
    final cleanPhone = phone.trim();
    final cleanToken = token.trim();
    if (cleanToken.length < 4) {
      throw Exception('رمز التحقق غير صحيح');
    }

    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client.auth.verifyOTP(
          phone: cleanPhone,
          token: cleanToken,
          type: OtpType.sms,
        );
        final user = res.user;
        if (user != null) {
          final state = await fetchUserSession(
            user.id,
            user.phone ?? cleanPhone,
          );
          _updateSession(state);
          return state;
        }
      } catch (e) {
        debugPrint('Verify OTP error: $e');
        rethrow;
      }
    }

    const isLocalDevPreview = bool.fromEnvironment(
      'LOCAL_DEV_PREVIEW',
      defaultValue: false,
    );
    if (!isLocalDevPreview && !allowOfflineMockForTesting) {
      throw Exception('خدمة التحقق برقم الهاتف غير مهيأة بعد.');
    }

    // محاكاة نجاح OTP لرقم الهاتف في وضع المعاينة المحلية فقط
    final mockState = UserSessionState(
      userId: 'usr_phone_${cleanPhone.replaceAll('+', '')}',
      email: '', // لا ننشئ بريداً وهمياً إطلاقاً!
      phoneNumber: cleanPhone,
      displayName: 'فارس الجوال ($cleanPhone)',
      accountStatus: AccountStatus.active,
      rawRoles: ['player'],
      primaryRole: AppRole.player,
      isOwner: false,
      linkedProviders: ['phone'],
    );
    _updateSession(mockState);
    return mockState;
  }

  /// التحقق من سياسة كلمة المرور: 6 أحرف على الأقل مع السماح الكامل بالرموز الخاصة
  /// (تتولى Supabase Auth التجزئة الآمنة تلقائياً دون تجزئة يدوية أو تخزين نص صريح)
  static String? validatePasswordPolicy(String password) {
    if (password.length < 6) {
      return 'كلمة المرور يجب أن لا تقل عن 6 أحرف (يُسمح بالرموز الخاصة).';
    }
    return null;
  }

  /// تغيير كلمة المرور للحساب الحالي
  Future<bool> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final policyError = validatePasswordPolicy(newPassword);
    if (policyError != null) {
      throw Exception(policyError);
    }
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        await _client.auth.updateUser(UserAttributes(password: newPassword));
        return true;
      } catch (e) {
        debugPrint('Change password error: $e');
        rethrow;
      }
    }
    // محاكاة التغيير المحلي
    return true;
  }

  /// ربط وسيلة دخول جديدة بالحساب الحالي
  Future<bool> linkProvider(String providerName) async {
    if (!isAuthenticated) {
      throw Exception('يجب تسجيل الدخول أولاً لربط وسيلة دخول');
    }
    final current = currentSession;
    if (current.linkedProviders.contains(providerName)) {
      return true;
    }
    final updatedList = List<String>.from(current.linkedProviders)
      ..add(providerName);
    _updateSession(current.copyWith(linkedProviders: updatedList));
    return true;
  }

  /// فك ارتباط وسيلة دخول إذا بقيت وسيلة آمنة أخرى على الأقل
  Future<bool> unlinkProvider(String providerName) async {
    if (!isAuthenticated) {
      throw Exception('يجب تسجيل الدخول أولاً');
    }
    final current = currentSession;
    if (current.linkedProviders.length <= 1) {
      throw Exception('لا يمكن فك ارتباط الوسيلة الوحيدة للدخول إلى الحساب');
    }
    final updatedList = List<String>.from(current.linkedProviders)
      ..remove(providerName);
    _updateSession(current.copyWith(linkedProviders: updatedList));
    return true;
  }

  final List<InvitationRecord> _localInvitations = [];
  final List<PendingApprovalUser> _localPendingUsers = [];
  final Map<String, List<GrantedAssistantPermission>> _localAssistantPerms = {};
  final Map<String, ManagedKingdomRecord> _localKingdoms = {};
  final Map<String, Set<String>> _localRegisteredUsersByKingdom = {};
  final Map<String, Set<String>> _localRegisteredCoordsByKingdom = {};
  final Map<String, Set<String>> _localRegisteredPlayersByKingdom = {};
  final Map<String, Set<String>> _localRegisteredAssistantsByKingdom = {};
  final Map<String, String> _localGameUidOwnerByUid = {};
  final Map<String, String> _localGameUidConflicts = {};
  final Map<int, bool> _localJoinRequestsOpen = {};

  Map<String, String> get localGameUidConflicts =>
      Map.unmodifiable(_localGameUidConflicts);

  Future<bool> isJoinRequestsOpen(int kingdomNumber) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('kingdoms')
            .select('join_requests_open')
            .eq('kingdom_number', kingdomNumber)
            .maybeSingle();
        if (res != null && res['join_requests_open'] != null) {
          return res['join_requests_open'] == true;
        }
      } catch (_) {}
    }
    if (_localJoinRequestsOpen.containsKey(kingdomNumber)) {
      return _localJoinRequestsOpen[kingdomNumber]!;
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('intiqam_k${kingdomNumber}_join_requests_open') ?? true;
  }

  Future<void> setJoinRequestsOpen({
    required int kingdomNumber,
    required bool isOpen,
  }) async {
    _localJoinRequestsOpen[kingdomNumber] = isOpen;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('intiqam_k${kingdomNumber}_join_requests_open', isOpen);
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        await _client
            .from('kingdoms')
            .update({'join_requests_open': isOpen})
            .eq('kingdom_number', kingdomNumber);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> fetchDuplicateUidNotifications() async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('security_audit_log')
            .select('id, action, target_user_id, details, created_at')
            .eq('action', 'duplicate_game_uid_suspended')
            .order('created_at', ascending: false)
            .limit(20);
        return (res as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }
    return _localGameUidConflicts.entries
        .map(
          (e) => {
            'game_uid': e.key,
            'conflicting_user_id': e.value,
            'original_user_id': _localGameUidOwnerByUid[e.key] ?? '',
            'status': 'suspended_pending_owner_review',
          },
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> fetchKingdomMembersByRole(
    int kingdomNumber,
  ) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('user_roles')
            .select('user_id, role, profiles(display_name, in_game_uid)')
            .eq('scope_kingdom_id', kingdomNumber.toString());
        return (res as List).map((row) {
          final prof = row['profiles'] as Map?;
          return {
            'user_id': row['user_id']?.toString() ?? '',
            'role': row['role']?.toString() ?? 'player',
            'name': prof?['display_name']?.toString() ?? 'عضو',
            'uid': prof?['in_game_uid']?.toString() ?? '',
          };
        }).toList();
      } catch (_) {}
    }
    return const [];
  }

  static const Set<String> operationalInviteRoles = {
    'kingdom_owner',
    'coordinator',
    'assistant',
    'assistant_coordinator',
    'player',
  };

  /// استهلاك رمز الدعوة أو الربط ذي الاستخدام الواحد
  Future<InvitationRedeemResult> redeemInvitationCode(String rawCode) async {
    final trimmed = rawCode.trim();

    // محاولة الاستهلاك عبر Supabase إن كان مهيأ
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client.rpc(
          'redeem_invitation_code',
          params: {'p_raw_code': trimmed},
        );

        if (res is Map) {
          return InvitationRedeemResult(
            success: res['success'] == true,
            role: res['role']?.toString(),
            kingdomId: res['kingdom_id']?.toString(),
            coordinatorId: res['coordinator_id']?.toString(),
            action: res['action']?.toString(),
          );
        }
        return const InvitationRedeemResult(success: true);
      } catch (e) {
        final errMsg = e.toString().replaceAll('Exception:', '').trim();
        // إذا كان خطأ صريح من الخادم (انتهاء صلاحية / مستخدم سابقاً / إلغاء)، نرجعه
        if (errMsg.contains('صلاحية') ||
            errMsg.contains('مسبقاً') ||
            errMsg.contains('إلغاء') ||
            errMsg.contains('ملغى') ||
            errMsg.contains('غير صحيح')) {
          return InvitationRedeemResult(success: false, errorMessage: errMsg);
        }
      }
    }

    // التحقق المحلي (للاختبارات والوضع غير المتصل)
    final hash = sha256.convert(utf8.encode(trimmed)).toString();
    final index = _localInvitations.indexWhere(
      (inv) => (inv.rawCode == trimmed || inv.codeHash == hash),
    );

    if (index != -1) {
      final invite = _localInvitations[index];
      if (invite.isRevokedStatus) {
        return const InvitationRedeemResult(
          success: false,
          errorMessage: 'تم إلغاء هذا الرمز ولم يعد صالحاً للاستخدام',
        );
      }
      if (invite.isUsed) {
        return const InvitationRedeemResult(
          success: false,
          errorMessage: 'تم استخدام هذا الرمز مسبقاً ولا يمكن إعادة استخدامه',
        );
      }
      if (invite.isExpired) {
        return const InvitationRedeemResult(
          success: false,
          errorMessage: 'انتهت صلاحية هذا الرمز',
        );
      }

      // تعليم الرمز كمستهلك
      _localInvitations[index] = invite.copyWith(
        isUsed: true,
        usedAt: DateTime.now().toUtc(),
        usedBy: currentAuthUser?.id ?? 'local-user',
      );

      final targetCoord = invite.targetCoordinatorId ?? invite.createdBy;

      return InvitationRedeemResult(
        success: true,
        role: invite.targetRole,
        kingdomId: invite.kingdomId,
        coordinatorId: targetCoord,
        action: 'coordinator_changed',
      );
    }

    return const InvitationRedeemResult(
      success: false,
      errorMessage: 'رمز الدعوة أو الربط غير صحيح أو غير موجود',
    );
  }

  /// إلغاء رمز دعوة أو ربط وفق الصلاحيات
  Future<bool> revokeInvitation(String inviteId) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client.rpc(
          'revoke_invitation_code',
          params: {'p_invite_id': inviteId},
        );
        if (res is Map && res['success'] == true) {
          final idx = _localInvitations.indexWhere((inv) => inv.id == inviteId);
          if (idx != -1) {
            _localInvitations[idx] = _localInvitations[idx].copyWith(
              isRevoked: true,
              revokedAt: DateTime.now().toUtc(),
            );
          }
          return true;
        }
      } catch (e) {
        debugPrint('Supabase revoke_invitation_code error: $e');
      }
    }

    final idx = _localInvitations.indexWhere((inv) => inv.id == inviteId);
    if (idx != -1) {
      _localInvitations[idx] = _localInvitations[idx].copyWith(
        isRevoked: true,
        revokedAt: DateTime.now().toUtc(),
      );
      return true;
    }
    return false;
  }

  /// استعلام عن رموز الدعوات والربط الخاصة بمملكة محددة
  Future<List<InvitationRecord>> fetchKingdomInvitations({
    required String kingdomId,
  }) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('invitations')
            .select()
            .eq('kingdom_id', kingdomId)
            .order('created_at', ascending: false);

        if (res.isNotEmpty) {
          return res.map((row) {
            return InvitationRecord(
              id: row['id']?.toString() ?? '',
              rawCode: null,
              codeHash: row['invitation_code_hash']?.toString() ?? '',
              targetRole: row['target_role']?.toString() ?? 'player',
              kingdomId: row['kingdom_id']?.toString(),
              targetCoordinatorId: row['target_coordinator_id']?.toString(),
              expiresAt:
                  DateTime.tryParse(row['expires_at']?.toString() ?? '') ??
                  DateTime.now(),
              isInstantToken: row['is_instant_token'] == true,
              isUsed: row['used_at'] != null,
              usedAt: DateTime.tryParse(row['used_at']?.toString() ?? ''),
              usedBy: row['used_by']?.toString(),
              isRevoked: row['revoked_at'] != null,
              revokedAt: DateTime.tryParse(row['revoked_at']?.toString() ?? ''),
              createdBy: row['created_by']?.toString() ?? '',
              createdAt:
                  DateTime.tryParse(row['created_at']?.toString() ?? '') ??
                  DateTime.now(),
              inviteeName: row['invitee_name']?.toString(),
              inviteeGameUid: row['invitee_game_uid']?.toString(),
              kingdomName: row['kingdom_name']?.toString(),
              kingdomNumber: (row['kingdom_number'] as num?)?.toInt(),
              leaderLineId: row['leader_line_id']?.toString(),
              leaderWhatsapp: row['leader_whatsapp']?.toString(),
              leaderQrCodeUrl: row['leader_qr_code_url']?.toString(),
              leaderNotes: row['leader_notes']?.toString(),
              maxUsers: (row['max_users'] as num?)?.toInt(),
              maxCoordinators: (row['max_coordinators'] as num?)?.toInt(),
              maxAssistants: (row['max_assistants'] as num?)?.toInt(),
              maxPlayers: (row['max_players'] as num?)?.toInt(),
              maxActiveInvitations:
                  (row['max_active_invitations'] as num?)?.toInt(),
              defaultInviteTtlHours:
                  (row['default_invite_ttl_hours'] as num?)?.toInt(),
            );
          }).toList();
        }
      } catch (e) {
        debugPrint('Supabase fetchKingdomInvitations error: $e');
      }
    }

    return _localInvitations
        .where((inv) => inv.kingdomId == kingdomId)
        .toList();
  }

  /// استعلام عن المنسقين المعتمدين في المملكة
  Future<List<Map<String, String>>> fetchKingdomCoordinators({
    required String kingdomId,
  }) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('user_roles')
            .select('user_id, role, profiles(id, email, display_name)')
            .eq('role', 'coordinator')
            .eq('scope_kingdom_id', kingdomId);

        if (res.isNotEmpty) {
          final list = <Map<String, String>>[];
          for (final row in res) {
            final uid = row['user_id']?.toString() ?? '';
            final prof = row['profiles'];
            String name = uid;
            if (prof is Map) {
              name =
                  prof['display_name']?.toString() ??
                  prof['email']?.toString() ??
                  uid;
            }
            list.add({'id': uid, 'name': name});
          }
          if (list.isNotEmpty) return list;
        }
      } catch (e) {
        debugPrint('Supabase fetchKingdomCoordinators error: $e');
      }
    }

    final coords = <Map<String, String>>[];
    final localIds = _localRegisteredCoordsByKingdom[kingdomId] ?? const {};
    for (final uid in localIds) {
      coords.add({'id': uid, 'name': uid});
    }
    if (currentSession.isAuthenticated &&
        (currentSession.primaryRole == AppRole.coordinator ||
            currentSession.primaryRole == AppRole.kingdomOwner) &&
        !coords.any((c) => c['id'] == currentSession.userId)) {
      coords.add({
        'id': currentSession.userId,
        'name': currentSession.displayName ?? currentSession.email,
      });
    }
    return coords;
  }

  /// جلب قائمة الممالك المدارة (Owner)
  Future<List<ManagedKingdomRecord>> fetchManagedKingdoms() async {
    if (_client != null && SupabaseConfig.isConfigured) {
      final res = await _client
          .from('kingdoms')
          .select(
            'id, kingdom_number, name, kingdom_owner_id, max_users, max_coordinators, max_assistants, max_players, max_active_invitations, default_invite_ttl_hours, is_active, created_at',
          )
          .order('kingdom_number');
      return (res as List)
          .map((row) => ManagedKingdomRecord.fromMap(row as Map<String, dynamic>))
          .toList();
    }
    return _localKingdoms.values.toList()
      ..sort((a, b) => a.kingdomNumber.compareTo(b.kingdomNumber));
  }

  /// إنشاء أو تحديث مملكة وحصصها (Owner فقط)
  Future<ManagedKingdomRecord> ownerUpsertKingdom({
    required int kingdomNumber,
    required String name,
    int maxUsers = 200,
    int maxCoordinators = 10,
    int maxAssistants = 5,
    int maxPlayers = 190,
    int maxActiveInvitations = 50,
    int defaultInviteTtlHours = 168,
    bool isActive = true,
  }) async {
    if (currentSession.primaryRole != AppRole.owner) {
      throw StateError('غير مصرح: إدارة الممالك والحصص محصورة بـ Owner فقط.');
    }
    if (kingdomNumber < 1 || name.trim().isEmpty) {
      throw ArgumentError('رقم المملكة واسمها مطلوبان.');
    }

    if (_client != null && SupabaseConfig.isConfigured) {
      final res = await _client.rpc(
        'owner_upsert_kingdom',
        params: {
          'p_kingdom_number': kingdomNumber,
          'p_name': name.trim(),
          'p_max_users': maxUsers,
          'p_max_coordinators': maxCoordinators,
          'p_max_assistants': maxAssistants,
          'p_max_players': maxPlayers,
          'p_max_active_invitations': maxActiveInvitations,
          'p_default_invite_ttl_hours': defaultInviteTtlHours,
          'p_is_active': isActive,
        },
      );
      return ManagedKingdomRecord.fromMap(
        Map<String, dynamic>.from(res as Map),
      );
    }

    final id = 'kd_$kingdomNumber';
    final existing = _localKingdoms[id];
    final record = ManagedKingdomRecord(
      id: id,
      kingdomNumber: kingdomNumber,
      name: name.trim(),
      kingdomOwnerId: existing?.kingdomOwnerId,
      maxUsers: maxUsers,
      maxCoordinators: maxCoordinators,
      maxAssistants: maxAssistants,
      maxPlayers: maxPlayers,
      maxActiveInvitations: maxActiveInvitations,
      defaultInviteTtlHours: defaultInviteTtlHours,
      isActive: isActive,
      createdAt: existing?.createdAt ?? DateTime.now().toUtc(),
    );
    _localKingdoms[id] = record;
    return record;
  }

  /// جلب إحصائيات الحصص والحجز والاستهلاك للمملكة
  Future<KingdomQuotaUsage> fetchKingdomQuotaUsage(String kingdomId) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      final res = await _client.rpc(
        'get_kingdom_quota_usage',
        params: {'p_kingdom_id': kingdomId},
      );
      return KingdomQuotaUsage.fromMap(Map<String, dynamic>.from(res as Map));
    }

    final kingdom = _localKingdoms[kingdomId];
    final now = DateTime.now().toUtc();
    final invites = _localInvitations
        .where((i) => i.kingdomId == kingdomId)
        .toList();
    final activeReserved = invites
        .where(
          (i) => !i.isUsed && !i.isRevokedStatus && i.expiresAt.isAfter(now),
        )
        .toList();
    final consumed = invites.where((i) => i.isUsed).length;
    final revokedOrExpired = invites
        .where(
          (i) => !i.isUsed && (i.isRevokedStatus || !i.expiresAt.isAfter(now)),
        )
        .length;

    return KingdomQuotaUsage(
      kingdomId: kingdomId,
      kingdomNumber: kingdom?.kingdomNumber ?? 0,
      maxUsers: kingdom?.maxUsers ?? 200,
      maxCoordinators: kingdom?.maxCoordinators ?? 10,
      maxAssistants: kingdom?.maxAssistants ?? 5,
      maxPlayers: kingdom?.maxPlayers ?? 190,
      maxActiveInvitations: kingdom?.maxActiveInvitations ?? 50,
      defaultInviteTtlHours: kingdom?.defaultInviteTtlHours ?? 168,
      registeredUsers: _localRegisteredUsersByKingdom[kingdomId]?.length ?? 0,
      registeredCoordinators:
          _localRegisteredCoordsByKingdom[kingdomId]?.length ?? 0,
      registeredAssistants:
          _localRegisteredAssistantsByKingdom[kingdomId]?.length ?? 0,
      registeredPlayers:
          _localRegisteredPlayersByKingdom[kingdomId]?.length ?? 0,
      reservedActiveInvites: activeReserved.length,
      reservedCoordinatorInvites: activeReserved
          .where((i) => i.targetRole == 'coordinator')
          .length,
      reservedAssistantInvites: activeReserved
          .where((i) => i.targetRole == 'assistant_kingdom')
          .length,
      reservedPlayerInvites: activeReserved
          .where((i) => i.targetRole == 'player')
          .length,
      consumedInvites: consumed,
      revokedOrExpiredInvites: revokedOrExpired,
    );
  }

  /// فحص صلاحية كود الدعوة قبل إنشاء الحساب
  Future<InvitationValidationResult> validateInvitationCode(
    String rawCode,
  ) async {
    final trimmed = rawCode.trim();
    if (trimmed.isEmpty) {
      return const InvitationValidationResult(
        valid: false,
        error: 'يرجى إدخال رمز الدعوة.',
      );
    }

    if (_client != null && SupabaseConfig.isConfigured) {
      final res = await _client.rpc(
        'validate_invitation_code',
        params: {'p_raw_code': trimmed},
      );
      final map = Map<String, dynamic>.from(res as Map);
      return InvitationValidationResult(
        valid: map['valid'] == true,
        targetRole: map['target_role']?.toString(),
        kingdomId: map['kingdom_id']?.toString(),
        kingdomNumber: (map['kingdom_number'] as num?)?.toInt(),
        kingdomName: map['kingdom_name']?.toString(),
        error: map['error']?.toString(),
      );
    }

    final hash = sha256.convert(utf8.encode(trimmed)).toString();
    final idx = _localInvitations.indexWhere(
      (i) => i.rawCode == trimmed || i.codeHash == hash,
    );
    if (idx == -1) {
      return const InvitationValidationResult(
        valid: false,
        error: 'رمز الدعوة غير صحيح أو غير موجود',
      );
    }
    final invite = _localInvitations[idx];
    if (invite.isRevokedStatus) {
      return const InvitationValidationResult(
        valid: false,
        error: 'تم إلغاء هذا الرمز ولم يعد صالحاً',
      );
    }
    if (invite.isUsed) {
      return const InvitationValidationResult(
        valid: false,
        error: 'تم استخدام هذا الرمز مسبقاً ولا يمكن إعادة استخدامه',
      );
    }
    if (invite.isExpired) {
      return const InvitationValidationResult(
        valid: false,
        error: 'انتهت صلاحية هذا الرمز',
      );
    }
    if (!operationalInviteRoles.contains(invite.targetRole)) {
      return const InvitationValidationResult(
        valid: false,
        error: 'الدور المرتبط بهذه الدعوة غير متاح حالياً',
      );
    }
    final kd = _localKingdoms[invite.kingdomId];
    return InvitationValidationResult(
      valid: true,
      targetRole: invite.targetRole,
      kingdomId: invite.kingdomId,
      kingdomNumber: kd?.kingdomNumber,
      kingdomName: kd?.name,
    );
  }

  /// التسجيل الذري المعوض بالكود عبر Edge Function (يتحقق -> ينشئ حساب Auth -> يستهلك الكود -> يعوّض عند الفشل)
  Future<InvitationRegistrationResult> registerWithInvitationCode({
    required String rawCode,
    required String email,
    required String password,
    String? displayName,
    String? inGameUid,
  }) async {
    final cleanCode = rawCode.trim();
    final cleanEmail = email.trim().toLowerCase();
    final cleanGameUid = inGameUid?.trim();

    final hasServer = _client != null && SupabaseConfig.isConfigured;
    final validation = hasServer
        ? const InvitationValidationResult(valid: true)
        : await validateInvitationCode(cleanCode);
    if (!validation.valid) {
      return InvitationRegistrationResult(
        success: false,
        errorMessage: validation.error ?? 'رمز الدعوة غير صالح',
      );
    }

    if (hasServer) {
      final resp = await _client.functions.invoke(
        'register-with-invitation',
        body: {
          'rawCode': cleanCode,
          'email': cleanEmail,
          'password': password,
          if (displayName != null && displayName.trim().isNotEmpty)
            'displayName': displayName.trim(),
          if (cleanGameUid != null && cleanGameUid.isNotEmpty)
            'inGameUid': cleanGameUid,
        },
      );
      final data = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      if (resp.status >= 400 || data['success'] != true) {
        return InvitationRegistrationResult(
          success: false,
          errorMessage:
              data['error']?.toString() ?? 'تعذر إتمام التسجيل برمز الدعوة.',
        );
      }

      // تسجيل الدخول الفعلي بالجلسة الجديدة بعد اكتمال الربط
      await signInWithPassword(email: cleanEmail, password: password);
      if (cleanGameUid != null && cleanGameUid.isNotEmpty) {
        final claim = await claimGameUid(cleanGameUid);
        if (!claim.success) {
          return InvitationRegistrationResult(
            success: false,
            errorMessage: claim.errorMessage ?? 'تعذر ربط Game UID بالحساب.',
          );
        }
      }
      return InvitationRegistrationResult(
        success: true,
        userId: data['userId']?.toString(),
        role: data['role']?.toString(),
        kingdomId: data['kingdomId']?.toString(),
        kingdomNumber: (data['kingdomNumber'] as num?)?.toInt(),
      );
    }

    // التدفق المحلي المعوض للاختبارات
    final localUserId = 'usr_${DateTime.now().microsecondsSinceEpoch}';
    final previousSession = currentSession;
    final targetRole = _parseRoleFromApiKey(validation.targetRole ?? 'player');
    if (cleanGameUid != null && cleanGameUid.isNotEmpty) {
      final existingOwner = _localGameUidOwnerByUid[cleanGameUid];
      if (existingOwner != null && existingOwner != localUserId) {
        return InvitationRegistrationResult(
          success: false,
          errorMessage:
              'Game UID مستخدم بالفعل بحساب آخر. تم تعليق الربط للمراجعة وإشعار Owner.',
        );
      }
      _localGameUidOwnerByUid[cleanGameUid] = localUserId;
    }
    await setSessionForTesting(
      UserSessionState(
        userId: localUserId,
        email: cleanEmail,
        displayName: displayName,
        accountStatus: AccountStatus.active,
        rawRoles: [validation.targetRole ?? 'player'],
        primaryRole: targetRole,
        isOwner: false,
      ),
    );

    final redeem = await redeemInvitationCode(cleanCode);
    if (!redeem.success) {
      if (cleanGameUid != null && cleanGameUid.isNotEmpty) {
        _localGameUidOwnerByUid.remove(cleanGameUid);
      }
      await setSessionForTesting(previousSession);
      return InvitationRegistrationResult(
        success: false,
        errorMessage: redeem.errorMessage ?? 'فشل استهلاك كود الدعوة',
      );
    }

    final kdId = redeem.kingdomId;
    if (kdId != null) {
      _localRegisteredUsersByKingdom.putIfAbsent(kdId, () => {}).add(localUserId);
      if (redeem.role == 'coordinator') {
        _localRegisteredCoordsByKingdom
            .putIfAbsent(kdId, () => {})
            .add(localUserId);
      } else if (redeem.role == 'player') {
        _localRegisteredPlayersByKingdom
            .putIfAbsent(kdId, () => {})
            .add(localUserId);
      } else if (redeem.role == 'assistant_kingdom') {
        _localRegisteredAssistantsByKingdom
            .putIfAbsent(kdId, () => {})
            .add(localUserId);
      } else if (redeem.role == 'kingdom_owner') {
        final existingKd = _localKingdoms[kdId];
        if (existingKd != null) {
          _localKingdoms[kdId] = existingKd.copyWith(kingdomOwnerId: localUserId);
        }
      }
    }

    return InvitationRegistrationResult(
      success: true,
      userId: localUserId,
      role: redeem.role,
      kingdomId: redeem.kingdomId,
      kingdomNumber: validation.kingdomNumber,
    );
  }

  AppRole _parseRoleFromApiKey(String key) {
    switch (key) {
      case 'owner':
        return AppRole.owner;
      case 'kingdom_owner':
        return AppRole.kingdomOwner;
      case 'coordinator':
        return AppRole.coordinator;
      case 'assistant':
      case 'assistant_coordinator':
        return AppRole.assistantCoordinator;
      case 'assistant_kingdom':
        return AppRole.assistantKingdom;
      case 'temp_player':
      case 'temporary_player':
        return AppRole.temporaryPlayer;
      case 'external_player':
        return AppRole.externalPlayer;
      case 'temporary_external':
        return AppRole.temporaryExternal;
      default:
        return AppRole.player;
    }
  }

  void _assertLocalQuotaAvailable({
    required String kingdomId,
    required String targetRole,
  }) {
    if (!operationalInviteRoles.contains(targetRole)) {
      throw ArgumentError(
        'الدور المستهدف ($targetRole) غير متاح في التشغيل الحالي.',
      );
    }
    if (targetRole == 'kingdom_owner' &&
        currentSession.primaryRole != AppRole.owner) {
      throw StateError('لا يحق إلا لمالك النظام (Owner) إصدار دعوة قائد مملكة.');
    }
    final kingdom = _localKingdoms[kingdomId];
    if (kingdom == null) return;
    if (!const {
      AppRole.owner,
      AppRole.kingdomOwner,
      AppRole.coordinator,
    }.contains(currentSession.primaryRole)) {
      throw StateError(
        'غير مصرح: إنشاء الدعوات محصور بـ Owner أو قائد المملكة أو المنسق.',
      );
    }
    if (!kingdom.isActive) {
      throw StateError('المملكة موقوفة ولا يمكن إنشاء دعوات لها.');
    }
    if (targetRole == 'kingdom_owner' && kingdom.kingdomOwnerId != null) {
      throw StateError('هذه المملكة لديها قائد معتمد بالفعل.');
    }

    final now = DateTime.now().toUtc();
    final activeInvites = _localInvitations
        .where(
          (i) =>
              i.kingdomId == kingdomId &&
              !i.isUsed &&
              !i.isRevokedStatus &&
              i.expiresAt.isAfter(now),
        )
        .toList();
    if (activeInvites.length >= kingdom.maxActiveInvitations) {
      throw StateError(
        'تم بلوغ الحد الأقصى للدعوات النشطة المسموحة للمملكة (${kingdom.maxActiveInvitations}).',
      );
    }
    final regUsers = _localRegisteredUsersByKingdom[kingdomId]?.length ?? 0;
    if (regUsers + activeInvites.length >= kingdom.maxUsers) {
      throw StateError(
        'تم بلوغ الحد الأقصى لإجمالي المستخدمين والمقاعد المحجوزة (${kingdom.maxUsers}).',
      );
    }
    if (targetRole == 'coordinator') {
      final regCoords = _localRegisteredCoordsByKingdom[kingdomId]?.length ?? 0;
      final resCoords =
          activeInvites.where((i) => i.targetRole == 'coordinator').length;
      if (regCoords + resCoords >= kingdom.maxCoordinators) {
        throw StateError(
          'تم بلوغ حصة المنسقين للمملكة (${kingdom.maxCoordinators}).',
        );
      }
    } else if (targetRole == 'assistant' ||
        targetRole == 'assistant_coordinator') {
      final regAssistants =
          _localRegisteredAssistantsByKingdom[kingdomId]?.length ?? 0;
      final resAssistants = activeInvites
          .where(
            (i) =>
                i.targetRole == 'assistant' ||
                i.targetRole == 'assistant_coordinator',
          )
          .length;
      if (regAssistants + resAssistants >= kingdom.maxAssistants) {
        throw StateError(
          'تم بلوغ حصة المساعدين للمملكة (${kingdom.maxAssistants}).',
        );
      }
    } else if (targetRole == 'player') {
      final regPlayers =
          _localRegisteredPlayersByKingdom[kingdomId]?.length ?? 0;
      final resPlayers =
          activeInvites.where((i) => i.targetRole == 'player').length;
      if (regPlayers + resPlayers >= kingdom.maxPlayers) {
        throw StateError(
          'تم بلوغ حصة اللاعبين للمملكة (${kingdom.maxPlayers}).',
        );
      }
    }
  }

  /// توليد رمز دعوة قياسي (افتراضياً 7 أيام) عبر RPC الذري المحمي بالحصص
  Future<InvitationRecord> createInvitation({
    required String targetRole,
    required String kingdomId,
    String? targetCoordinatorId,
    Duration duration = const Duration(days: 7),
    String? inviteeName,
    String? inviteeGameUid,
    String? kingdomName,
    int? kingdomNumber,
    String? leaderLineId,
    String? leaderWhatsapp,
    String? leaderQrCodeUrl,
    String? leaderNotes,
    int? maxUsers,
    int? maxCoordinators,
    int? maxAssistants,
    int? maxPlayers,
    int? maxActiveInvitations,
    int? defaultInviteTtlHours,
  }) async {
    _assertLocalQuotaAvailable(kingdomId: kingdomId, targetRole: targetRole);

    final rand = Random.secure();
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rawCode = List.generate(
      8,
      (_) => chars[rand.nextInt(chars.length)],
    ).join();
    final codeHash = sha256.convert(utf8.encode(rawCode)).toString();
    final expiresAt = DateTime.now().toUtc().add(duration);
    final creatorId = currentAuthUser?.id ?? 'local-coordinator';

    String inviteId = 'inv-${DateTime.now().microsecondsSinceEpoch}';

    if (_client != null && SupabaseConfig.isConfigured) {
      final res = await _client.rpc(
        'create_invitation_with_quota',
        params: {
          'p_kingdom_id': kingdomId,
          'p_target_role': targetRole,
          'p_code_hash': codeHash,
          'p_expires_at': expiresAt.toIso8601String(),
          'p_is_instant_token': false,
          'p_target_coordinator_id':
              (targetCoordinatorId != null && targetCoordinatorId.isNotEmpty)
                  ? targetCoordinatorId
                  : null,
          'p_invitee_name': inviteeName,
          'p_invitee_game_uid': inviteeGameUid,
          'p_kingdom_name': kingdomName,
          'p_kingdom_number': kingdomNumber,
          'p_leader_line_id': leaderLineId,
          'p_leader_whatsapp': leaderWhatsapp,
          'p_leader_qr_code_url': leaderQrCodeUrl,
          'p_leader_notes': leaderNotes,
          'p_max_users': maxUsers,
          'p_max_coordinators': maxCoordinators,
          'p_max_assistants': maxAssistants,
          'p_max_players': maxPlayers,
          'p_max_active_invitations': maxActiveInvitations,
          'p_default_invite_ttl_hours': defaultInviteTtlHours,
        },
      );
      if (res is Map && res['id'] != null) {
        inviteId = res['id'].toString();
      }
    }

    final record = InvitationRecord(
      id: inviteId,
      rawCode: rawCode,
      codeHash: codeHash,
      targetRole: targetRole,
      kingdomId: kingdomId,
      targetCoordinatorId: targetCoordinatorId,
      expiresAt: expiresAt,
      isInstantToken: false,
      createdBy: creatorId,
      createdAt: DateTime.now().toUtc(),
      inviteeName: inviteeName,
      inviteeGameUid: inviteeGameUid,
      kingdomName: kingdomName,
      kingdomNumber: kingdomNumber,
      leaderLineId: leaderLineId,
      leaderWhatsapp: leaderWhatsapp,
      leaderQrCodeUrl: leaderQrCodeUrl,
      leaderNotes: leaderNotes,
      maxUsers: maxUsers,
      maxCoordinators: maxCoordinators,
      maxAssistants: maxAssistants,
      maxPlayers: maxPlayers,
      maxActiveInvitations: maxActiveInvitations,
      defaultInviteTtlHours: defaultInviteTtlHours,
    );
    _localInvitations.add(record);
    return record;
  }

  /// توليد رمز ربط سريع بمدة صلاحية دقيقة واحدة (1-Minute TTL Fast Linking Code)
  Future<InvitationRecord> createFastLinkingCode({
    required String kingdomId,
    String targetRole = 'player',
    String? targetCoordinatorId,
  }) async {
    _assertLocalQuotaAvailable(kingdomId: kingdomId, targetRole: targetRole);

    final rand = Random.secure();
    // رمز عددي مكون من 6 أرقام
    final rawCode = (100000 + rand.nextInt(900000)).toString();
    final codeHash = sha256.convert(utf8.encode(rawCode)).toString();
    final now = DateTime.now().toUtc();
    final expiresAt = now.add(const Duration(minutes: 1));
    final creatorId = currentAuthUser?.id ?? 'local-coordinator';

    String inviteId = 'fast-${now.microsecondsSinceEpoch}';

    if (_client != null && SupabaseConfig.isConfigured) {
      final res = await _client.rpc(
        'create_invitation_with_quota',
        params: {
          'p_kingdom_id': kingdomId,
          'p_target_role': targetRole,
          'p_code_hash': codeHash,
          'p_expires_at': expiresAt.toIso8601String(),
          'p_is_instant_token': true,
          'p_target_coordinator_id':
              (targetCoordinatorId != null && targetCoordinatorId.isNotEmpty)
                  ? targetCoordinatorId
                  : null,
        },
      );
      if (res is Map && res['id'] != null) {
        inviteId = res['id'].toString();
      }
    }

    final record = InvitationRecord(
      id: inviteId,
      rawCode: rawCode,
      codeHash: codeHash,
      targetRole: targetRole,
      kingdomId: kingdomId,
      targetCoordinatorId: targetCoordinatorId,
      expiresAt: expiresAt,
      isInstantToken: true,
      createdBy: creatorId,
      createdAt: now,
    );
    _localInvitations.add(record);
    return record;
  }

  /// ربط Game UID فريد بالحساب مع تعليق التعارض للمراجعة بدلاً من حذف الحسابات.
  Future<GameUidClaimResult> claimGameUid(String gameUid) async {
    final clean = gameUid.trim();
    if (clean.isEmpty) {
      return const GameUidClaimResult(
        success: false,
        errorMessage: 'Game UID مطلوب.',
      );
    }
    final userId = currentAuthUser?.id ?? currentSession.userId;
    if (userId.isEmpty) {
      return const GameUidClaimResult(
        success: false,
        errorMessage: 'يجب تسجيل الدخول أولاً لربط Game UID.',
      );
    }

    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client.rpc(
          'claim_game_uid',
          params: {'p_game_uid': clean},
        );
        final map = res is Map
            ? Map<String, dynamic>.from(res)
            : <String, dynamic>{};
        return GameUidClaimResult(
          success: map['success'] == true,
          errorMessage: map['error']?.toString(),
          requiresReview: map['requires_review'] == true,
        );
      } catch (e) {
        final msg = e.toString().replaceAll('Exception:', '').trim();
        return GameUidClaimResult(
          success: false,
          errorMessage: msg,
          requiresReview: msg.contains('مستخدم') || msg.contains('مراجعة'),
        );
      }
    }

    final existingOwner = _localGameUidOwnerByUid[clean];
    if (existingOwner != null && existingOwner != userId) {
      _localGameUidConflicts[clean] = userId;
      return const GameUidClaimResult(
        success: false,
        errorMessage:
            'Game UID مستخدم بالفعل بحساب آخر. تم تعليق الربط للمراجعة وإشعار Owner.',
        requiresReview: true,
      );
    }
    _localGameUidOwnerByUid[clean] = userId;
    return const GameUidClaimResult(success: true);
  }

  /// جلب المستخدمين قيد الاعتماد المعلق
  Future<List<PendingApprovalUser>> fetchPendingUsers({
    String? kingdomId,
  }) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('profiles')
            .select('id, email, display_name, in_game_uid, created_at')
            .eq('account_status', 'pending_approval');
        return (res as List)
            .map(
              (row) => PendingApprovalUser(
                id: row['id'].toString(),
                email: row['email']?.toString() ?? '',
                displayName: row['display_name']?.toString(),
                inGameUid: row['in_game_uid']?.toString(),
                createdAt:
                    DateTime.tryParse(row['created_at']?.toString() ?? '') ??
                    DateTime.now(),
              ),
            )
            .toList();
      } catch (e) {
        debugPrint('Supabase fetchPendingUsers error: $e');
      }
    }
    return List.unmodifiable(_localPendingUsers);
  }

  /// إضافة مستخدم معلق محلياً (للتشغيل غير المتصل والاختبارات)
  void registerLocalPendingUser(PendingApprovalUser user) {
    _localPendingUsers.removeWhere(
      (u) =>
          u.id == user.id || (user.email.isNotEmpty && u.email == user.email),
    );
    _localPendingUsers.add(user);
  }

  /// إضافة مستخدم معلق محلياً للاختبارات
  @visibleForTesting
  void addLocalPendingUser(PendingApprovalUser user) =>
      registerLocalPendingUser(user);

  /// اعتماد حساب مستخدم وتعيين دوره
  Future<bool> approveUserAccount({
    required String userId,
    required AppRole role,
    String? kingdomId,
  }) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client.rpc(
          'approve_pending_user',
          params: {
            'p_target_user_id': userId,
            'p_assigned_role': role.apiKey,
            'p_kingdom_id': ?kingdomId,
          },
        );
        if (res is Map && res['success'] == true) return true;
      } catch (e) {
        debugPrint('RPC approve_pending_user error: $e');
        try {
          await _client
              .from('profiles')
              .update({'account_status': 'active'})
              .eq('id', userId);
          await _client.from('user_roles').insert({
            'user_id': userId,
            'role': role.apiKey,
            'scope_kingdom_id': ?kingdomId,
          });
          return true;
        } catch (_) {}
      }
    }
    _localPendingUsers.removeWhere((u) => u.id == userId);
    return true;
  }

  /// جلب صلاحيات المساعد المفصلة مع فحص تاريخ الانتهاء
  Future<List<GrantedAssistantPermission>> fetchAssistantPermissions({
    required String assistantUserId,
    required String kingdomId,
  }) async {
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final res = await _client
            .from('assistant_permissions')
            .select(
              'permission_key, is_granted, granted_at, expires_at, granted_by',
            )
            .eq('user_id', assistantUserId)
            .eq('kingdom_id', kingdomId);

        final list = <GrantedAssistantPermission>[];
        for (final row in (res as List)) {
          final perm = AssistantPermissionExtension.fromKey(
            row['permission_key']?.toString(),
          );
          if (perm != null) {
            list.add(
              GrantedAssistantPermission(
                permission: perm,
                isGranted: row['is_granted'] == true,
                grantedAt:
                    DateTime.tryParse(row['granted_at']?.toString() ?? '') ??
                    DateTime.now(),
                expiresAt: row['expires_at'] != null
                    ? DateTime.tryParse(row['expires_at'].toString())
                    : null,
                grantedBy: row['granted_by']?.toString(),
              ),
            );
          }
        }
        return list;
      } catch (e) {
        debugPrint('Supabase fetchAssistantPermissions error: $e');
      }
    }
    return _localAssistantPerms[assistantUserId] ?? [];
  }

  /// تعيين أو تحديث صلاحية للمساعد
  Future<bool> saveAssistantPermission({
    required String assistantUserId,
    required String kingdomId,
    required AssistantPermission permission,
    required bool isGranted,
    DateTime? expiresAt,
  }) async {
    final grantedBy = currentAuthUser?.id ?? 'local-coordinator';
    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        await _client.from('assistant_permissions').upsert({
          'user_id': assistantUserId,
          'kingdom_id': kingdomId,
          'permission_key': permission.apiKey,
          'is_granted': isGranted,
          'granted_by': grantedBy,
          'granted_at': DateTime.now().toUtc().toIso8601String(),
          'expires_at': expiresAt?.toUtc().toIso8601String(),
        });
      } catch (e) {
        debugPrint('Supabase saveAssistantPermission error: $e');
      }
    }

    final current = _localAssistantPerms[assistantUserId] ?? [];
    current.removeWhere((p) => p.permission == permission);
    current.add(
      GrantedAssistantPermission(
        permission: permission,
        isGranted: isGranted,
        grantedAt: DateTime.now(),
        expiresAt: expiresAt,
        grantedBy: grantedBy,
      ),
    );
    _localAssistantPerms[assistantUserId] = current;
    return true;
  }

  /// سحب صلاحية من المساعد
  Future<bool> revokeAssistantPermission({
    required String assistantUserId,
    required String kingdomId,
    required AssistantPermission permission,
  }) async {
    return saveAssistantPermission(
      assistantUserId: assistantUserId,
      kingdomId: kingdomId,
      permission: permission,
      isGranted: false,
    );
  }

  /// جلب بيانات الملف الشخصي والأدوار الفعلية من الخادم
  Future<UserSessionState> fetchUserSession(String userId, String email) async {
    if (_client == null) {
      return UserSessionState.empty();
    }

    try {
      // 1. جلب الملف الشخصي
      final profileRes = await _client
          .from('profiles')
          .select('account_status, display_name')
          .eq('id', userId)
          .maybeSingle();

      AccountStatus status = AccountStatus.pendingApproval;
      String? displayName;

      if (profileRes != null) {
        displayName = profileRes['display_name']?.toString();
        final statusStr = profileRes['account_status']?.toString();
        if (statusStr == 'active') {
          status = AccountStatus.active;
        } else if (statusStr == 'suspended') {
          status = AccountStatus.suspended;
        } else {
          status = AccountStatus.pendingApproval;
        }
      }

      // 2. جلب الأدوار الممنوحة من جدول user_roles
      final rolesRes = await _client
          .from('user_roles')
          .select('role, scope_kingdom_id, expires_at')
          .eq('user_id', userId);

      final List<String> rawRoles = [];
      bool isOwner = false;
      AppRole primaryRole = AppRole.player;

      final now = DateTime.now();

      for (final row in (rolesRes as List)) {
        final r = row['role']?.toString();
        final expStr = row['expires_at']?.toString();
        if (expStr != null) {
          final exp = DateTime.tryParse(expStr);
          if (exp != null && exp.isBefore(now)) {
            continue; // منتهي الصلاحية
          }
        }

        if (r != null) {
          rawRoles.add(r);
          if (r == 'owner') isOwner = true;
        }
      }

      // تحديد الدور الأساسي حصراً بناءً على الأدوار المعتمدة من الخادم
      if (isOwner && status == AccountStatus.active) {
        primaryRole = AppRole.owner;
      } else if (rawRoles.contains('kingdom_owner')) {
        primaryRole = AppRole.kingdomOwner;
      } else if (rawRoles.contains('coordinator')) {
        primaryRole = AppRole.coordinator;
      } else if (rawRoles.contains('assistant_kingdom')) {
        primaryRole = AppRole.assistantKingdom;
      } else if (rawRoles.contains('assistant') ||
          rawRoles.contains('assistant_coordinator')) {
        primaryRole = AppRole.assistantCoordinator;
      } else if (rawRoles.contains('temp_player') ||
          rawRoles.contains('temporary_player')) {
        primaryRole = AppRole.temporaryPlayer;
      } else if (rawRoles.contains('external_player')) {
        primaryRole = AppRole.externalPlayer;
      } else if (rawRoles.contains('temporary_external')) {
        primaryRole = AppRole.temporaryExternal;
      } else {
        primaryRole = AppRole.player;
      }

      return UserSessionState(
        userId: userId,
        email: email,
        displayName: displayName,
        accountStatus: status,
        rawRoles: rawRoles,
        primaryRole: primaryRole,
        isOwner: isOwner,
      );
    } catch (e) {
      debugPrint('Error fetching user session from server: $e');
      return UserSessionState(
        userId: userId,
        email: email,
        accountStatus: AccountStatus.unknown,
        rawRoles: [],
        primaryRole: AppRole.player,
        isOwner: false,
      );
    }
  }
}

/// سجل مملكة مدارة وحصصها لدى Owner
class ManagedKingdomRecord {
  final String id;
  final int kingdomNumber;
  final String name;
  final String? kingdomOwnerId;
  final int maxUsers;
  final int maxCoordinators;
  final int maxAssistants;
  final int maxPlayers;
  final int maxActiveInvitations;
  final int defaultInviteTtlHours;
  final bool isActive;
  final DateTime createdAt;

  const ManagedKingdomRecord({
    required this.id,
    required this.kingdomNumber,
    required this.name,
    this.kingdomOwnerId,
    this.maxUsers = 200,
    this.maxCoordinators = 10,
    this.maxAssistants = 5,
    this.maxPlayers = 190,
    this.maxActiveInvitations = 50,
    this.defaultInviteTtlHours = 168,
    this.isActive = true,
    required this.createdAt,
  });

  ManagedKingdomRecord copyWith({
    String? name,
    String? kingdomOwnerId,
    int? maxUsers,
    int? maxCoordinators,
    int? maxAssistants,
    int? maxPlayers,
    int? maxActiveInvitations,
    int? defaultInviteTtlHours,
    bool? isActive,
  }) {
    return ManagedKingdomRecord(
      id: id,
      kingdomNumber: kingdomNumber,
      name: name ?? this.name,
      kingdomOwnerId: kingdomOwnerId ?? this.kingdomOwnerId,
      maxUsers: maxUsers ?? this.maxUsers,
      maxCoordinators: maxCoordinators ?? this.maxCoordinators,
      maxAssistants: maxAssistants ?? this.maxAssistants,
      maxPlayers: maxPlayers ?? this.maxPlayers,
      maxActiveInvitations: maxActiveInvitations ?? this.maxActiveInvitations,
      defaultInviteTtlHours:
          defaultInviteTtlHours ?? this.defaultInviteTtlHours,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
    );
  }

  factory ManagedKingdomRecord.fromMap(Map<String, dynamic> map) {
    return ManagedKingdomRecord(
      id: map['id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      name: map['name']?.toString() ?? '',
      kingdomOwnerId: map['kingdom_owner_id']?.toString(),
      maxUsers: (map['max_users'] as num?)?.toInt() ?? 200,
      maxCoordinators: (map['max_coordinators'] as num?)?.toInt() ?? 10,
      maxAssistants: (map['max_assistants'] as num?)?.toInt() ?? 5,
      maxPlayers: (map['max_players'] as num?)?.toInt() ?? 190,
      maxActiveInvitations:
          (map['max_active_invitations'] as num?)?.toInt() ?? 50,
      defaultInviteTtlHours:
          (map['default_invite_ttl_hours'] as num?)?.toInt() ?? 168,
      isActive: map['is_active'] != false,
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// تفصيل الحصص والاستهلاك والحجز في المملكة
class KingdomQuotaUsage {
  final String kingdomId;
  final int kingdomNumber;
  final int maxUsers;
  final int maxCoordinators;
  final int maxAssistants;
  final int maxPlayers;
  final int maxActiveInvitations;
  final int defaultInviteTtlHours;
  final int registeredUsers;
  final int registeredCoordinators;
  final int registeredAssistants;
  final int registeredPlayers;
  final int reservedActiveInvites;
  final int reservedCoordinatorInvites;
  final int reservedAssistantInvites;
  final int reservedPlayerInvites;
  final int consumedInvites;
  final int revokedOrExpiredInvites;

  const KingdomQuotaUsage({
    required this.kingdomId,
    required this.kingdomNumber,
    required this.maxUsers,
    required this.maxCoordinators,
    required this.maxAssistants,
    required this.maxPlayers,
    required this.maxActiveInvitations,
    required this.defaultInviteTtlHours,
    required this.registeredUsers,
    required this.registeredCoordinators,
    required this.registeredAssistants,
    required this.registeredPlayers,
    required this.reservedActiveInvites,
    required this.reservedCoordinatorInvites,
    required this.reservedAssistantInvites,
    required this.reservedPlayerInvites,
    required this.consumedInvites,
    required this.revokedOrExpiredInvites,
  });

  int get remainingUsers =>
      (maxUsers - registeredUsers - reservedActiveInvites).clamp(0, maxUsers);

  int get remainingCoordinators =>
      (maxCoordinators - registeredCoordinators - reservedCoordinatorInvites)
          .clamp(0, maxCoordinators);

  int get remainingAssistants =>
      (maxAssistants - registeredAssistants - reservedAssistantInvites)
          .clamp(0, maxAssistants);

  int get remainingPlayers =>
      (maxPlayers - registeredPlayers - reservedPlayerInvites)
          .clamp(0, maxPlayers);

  factory KingdomQuotaUsage.fromMap(Map<String, dynamic> map) {
    return KingdomQuotaUsage(
      kingdomId: map['kingdom_id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      maxUsers: (map['max_users'] as num?)?.toInt() ?? 200,
      maxCoordinators: (map['max_coordinators'] as num?)?.toInt() ?? 10,
      maxAssistants: (map['max_assistants'] as num?)?.toInt() ?? 5,
      maxPlayers: (map['max_players'] as num?)?.toInt() ?? 190,
      maxActiveInvitations:
          (map['max_active_invitations'] as num?)?.toInt() ?? 50,
      defaultInviteTtlHours:
          (map['default_invite_ttl_hours'] as num?)?.toInt() ?? 168,
      registeredUsers: (map['registered_users'] as num?)?.toInt() ?? 0,
      registeredCoordinators:
          (map['registered_coordinators'] as num?)?.toInt() ?? 0,
      registeredAssistants:
          (map['registered_assistants'] as num?)?.toInt() ?? 0,
      registeredPlayers: (map['registered_players'] as num?)?.toInt() ?? 0,
      reservedActiveInvites:
          (map['reserved_active_invites'] as num?)?.toInt() ?? 0,
      reservedCoordinatorInvites:
          (map['reserved_coordinator_invites'] as num?)?.toInt() ?? 0,
      reservedAssistantInvites:
          (map['reserved_assistant_invites'] as num?)?.toInt() ?? 0,
      reservedPlayerInvites:
          (map['reserved_player_invites'] as num?)?.toInt() ?? 0,
      consumedInvites: (map['consumed_invites'] as num?)?.toInt() ?? 0,
      revokedOrExpiredInvites:
          (map['revoked_or_expired_invites'] as num?)?.toInt() ?? 0,
    );
  }
}

class InvitationValidationResult {
  final bool valid;
  final String? targetRole;
  final String? kingdomId;
  final int? kingdomNumber;
  final String? kingdomName;
  final String? error;

  const InvitationValidationResult({
    required this.valid,
    this.targetRole,
    this.kingdomId,
    this.kingdomNumber,
    this.kingdomName,
    this.error,
  });
}

class InvitationRegistrationResult {
  final bool success;
  final String? userId;
  final String? role;
  final String? kingdomId;
  final int? kingdomNumber;
  final String? errorMessage;

  const InvitationRegistrationResult({
    required this.success,
    this.userId,
    this.role,
    this.kingdomId,
    this.kingdomNumber,
    this.errorMessage,
  });
}

class GameUidClaimResult {
  final bool success;
  final String? errorMessage;
  final bool requiresReview;

  const GameUidClaimResult({
    required this.success,
    this.errorMessage,
    this.requiresReview = false,
  });
}
