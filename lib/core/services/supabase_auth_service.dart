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
import 'realistic_test_environment_service.dart';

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

    // 3. في وضع عدم الاتصال الحصري / محاكاة التطوير المحلية (Offline Mock Simulation):
    // قراءة الدور المحلي المحاكى لأغراض الاختبارات فقط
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
    // 1. فحص حسابات بيئة الاختبار الواقعية المعتمدة
    final testAcc = RealisticTestEnvironmentService.findTestAccountByEmail(
      email,
    );
    if (testAcc != null) {
      if (password != RealisticTestEnvironmentService.defaultTestPassword) {
        throw Exception(
          'بيانات الدخول غير صحيحة. كلمة المرور المعتمدة لحسابات الاختبار هي: ${RealisticTestEnvironmentService.defaultTestPassword}',
        );
      }
      // تهيئة بيئة الاختبار تلقائياً لربط المملكة والبيانات
      await RealisticTestEnvironmentService.instance
          .seedRealisticTestEnvironment();
      final testSession =
          RealisticTestEnvironmentService.createSessionForTestAccount(testAcc);
      _updateSession(testSession);
      await _syncToLocalCache(testSession);
      return testSession;
    }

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

  /// إنشاء حساب جديد (حسابات جديدة تكون بوضع pending_approval تلقائياً على الخادم)
  Future<UserSessionState> signUp({
    required String email,
    required String password,
    String? displayName,
    Map<String, dynamic>? userData,
  }) async {
    final c = _client;
    if (c == null) {
      if (!SupabaseConfig.isConfigured) {
        throw Exception(
          'خدمة Supabase غير مهيأة (المفتاح العام SUPABASE_ANON_KEY مفقود). '
          'يمكنك استخدام الوضع المحلي الآمن أو تزويد ملف .env.',
        );
      }
      throw Exception(
        'تعذر الاتصال بخدمة Supabase. يرجى التحقق من اتصالك بالإنترنت.',
      );
    }

    try {
      final response = await c.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          if (displayName != null) 'full_name': displayName.trim(),
          ...?userData,
        },
      );

      final user = response.user;
      if (user == null) {
        throw Exception(
          'تم إرسال طلب التسجيل. يرجى تأكيد البريد إذا كان مفعلاً.',
        );
      }

      final state = await fetchUserSession(user.id, user.email ?? email);
      _updateSession(state);
      return state;
    } on AuthException catch (e) {
      debugPrint('Supabase Sign Up error: ${e.message}');
      final msg = e.message.toLowerCase();
      if (msg.contains('user already registered') ||
          msg.contains('user_already_exists')) {
        throw Exception('هذا البريد الإلكتروني مسجل مسبقاً.');
      }
      rethrow;
    } catch (e) {
      debugPrint('Unexpected sign up error: $e');
      rethrow;
    }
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

  /// طلب إعادة تعيين كلمة المرور
  Future<void> sendPasswordResetEmail(String email) async {
    if (_client == null) {
      throw Exception('خدمة Supabase السحابية غير مهيأة بعد.');
    }
    await _client.auth.resetPasswordForEmail(email.trim());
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
      } catch (e) {
        debugPrint('OAuth Google error: $e');
        rethrow;
      }
    }
    // وضع المحاكاة / التطوير المحلي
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
      } catch (e) {
        debugPrint('OAuth Apple error: $e');
        rethrow;
      }
    }
    // وضع المحاكاة / التطوير المحلي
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

    // محاكاة نجاح OTP لرقم الهاتف دون إنشاء بريد وهمي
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

  /// تغيير كلمة المرور للحساب الحالي
  Future<bool> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw Exception('كلمة المرور الجديدة يجب أن لا تقل عن 6 أحرف');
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

    return [
      {'id': 'coord-01', 'name': 'منسق المملكة 1 (افتراضي)'},
      {'id': 'coord-02', 'name': 'منسق العمليات (احتياطي)'},
    ];
  }

  /// توليد رمز دعوة قياسي (افتراضياً 7 أيام)
  Future<InvitationRecord> createInvitation({
    required String targetRole,
    required String kingdomId,
    String? targetCoordinatorId,
    Duration duration = const Duration(days: 7),
  }) async {
    final rand = Random.secure();
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rawCode = List.generate(
      8,
      (_) => chars[rand.nextInt(chars.length)],
    ).join();
    final codeHash = sha256.convert(utf8.encode(rawCode)).toString();
    final expiresAt = DateTime.now().toUtc().add(duration);
    final creatorId = currentAuthUser?.id ?? 'local-coordinator';

    final record = InvitationRecord(
      id: 'inv-${DateTime.now().millisecondsSinceEpoch}',
      rawCode: rawCode,
      codeHash: codeHash,
      targetRole: targetRole,
      kingdomId: kingdomId,
      targetCoordinatorId: targetCoordinatorId,
      expiresAt: expiresAt,
      isInstantToken: false,
      createdBy: creatorId,
      createdAt: DateTime.now().toUtc(),
    );

    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final insertData = <String, dynamic>{
          'invitation_code_hash': codeHash,
          'created_by': creatorId,
          'target_role': targetRole,
          'kingdom_id': kingdomId,
          'expires_at': expiresAt.toIso8601String(),
          'is_instant_token': false,
        };
        if (targetCoordinatorId != null && targetCoordinatorId.isNotEmpty) {
          insertData['target_coordinator_id'] = targetCoordinatorId;
        }
        await _client.from('invitations').insert(insertData);
      } catch (e) {
        debugPrint('Supabase createInvitation error: $e');
      }
    }
    _localInvitations.add(record);
    return record;
  }

  /// توليد رمز ربط سريع بمدة صلاحية دقيقة واحدة (1-Minute TTL Fast Linking Code)
  Future<InvitationRecord> createFastLinkingCode({
    required String kingdomId,
    String targetRole = 'player',
    String? targetCoordinatorId,
  }) async {
    final rand = Random.secure();
    // رمز عددي مكون من 6 أرقام
    final rawCode = (100000 + rand.nextInt(900000)).toString();
    final codeHash = sha256.convert(utf8.encode(rawCode)).toString();
    final now = DateTime.now().toUtc();
    final expiresAt = now.add(const Duration(minutes: 1));
    final creatorId = currentAuthUser?.id ?? 'local-coordinator';

    final record = InvitationRecord(
      id: 'fast-${now.millisecondsSinceEpoch}',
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

    if (_client != null && SupabaseConfig.isConfigured) {
      try {
        final insertData = <String, dynamic>{
          'invitation_code_hash': codeHash,
          'created_by': creatorId,
          'target_role': targetRole,
          'kingdom_id': kingdomId,
          'expires_at': expiresAt.toIso8601String(),
          'is_instant_token': true,
        };
        if (targetCoordinatorId != null && targetCoordinatorId.isNotEmpty) {
          insertData['target_coordinator_id'] = targetCoordinatorId;
        }
        await _client.from('invitations').insert(insertData);
      } catch (e) {
        debugPrint('Supabase createFastLinkingCode error: $e');
      }
    }
    _localInvitations.add(record);
    return record;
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
      } else if (rawRoles.contains('assistant')) {
        primaryRole = AppRole.assistantCoordinator;
      } else if (rawRoles.contains('temp_player')) {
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
