import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import 'supabase_auth_service.dart';

/// وسيلة تسجيل الدخول المستخدمة للحساب
enum AuthProviderType { emailPassword, google, apple, phone }

extension AuthProviderTypeExtension on AuthProviderType {
  String get titleArabic {
    switch (this) {
      case AuthProviderType.emailPassword:
        return 'البريد وكلمة المرور';
      case AuthProviderType.google:
        return 'حساب Google';
      case AuthProviderType.apple:
        return 'حساب Apple / iCloud';
      case AuthProviderType.phone:
        return 'رقم الهاتف (OTP)';
    }
  }

  String get apiKey {
    switch (this) {
      case AuthProviderType.emailPassword:
        return 'email_password';
      case AuthProviderType.google:
        return 'google';
      case AuthProviderType.apple:
        return 'apple';
      case AuthProviderType.phone:
        return 'phone';
    }
  }

  static AuthProviderType fromKey(String key) {
    switch (key) {
      case 'google':
        return AuthProviderType.google;
      case 'apple':
        return AuthProviderType.apple;
      case 'phone':
        return AuthProviderType.phone;
      default:
        return AuthProviderType.emailPassword;
    }
  }
}

/// نموذج الحساب المحفوظ محلياً على الجهاز
class SavedAccount {
  final String userId;
  final String email;
  final String? displayName;
  final AuthProviderType authProvider;
  final AppRole primaryRole;
  final DateTime lastActiveUtc;

  const SavedAccount({
    required this.userId,
    required this.email,
    this.displayName,
    required this.authProvider,
    required this.primaryRole,
    required this.lastActiveUtc,
  });

  Map<String, dynamic> toMap() => {
    'user_id': userId,
    'email': email,
    'display_name': displayName,
    'auth_provider': authProvider.apiKey,
    'primary_role': primaryRole.name,
    'last_active_utc': lastActiveUtc.toIso8601String(),
  };

  factory SavedAccount.fromMap(Map<String, dynamic> map) {
    return SavedAccount(
      userId: map['user_id']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      displayName: map['display_name']?.toString(),
      authProvider: AuthProviderTypeExtension.fromKey(
        map['auth_provider']?.toString() ?? 'email_password',
      ),
      primaryRole: AppRole.values.firstWhere(
        (r) => r.name == map['primary_role']?.toString(),
        orElse: () => AppRole.player,
      ),
      lastActiveUtc:
          DateTime.tryParse(map['last_active_utc']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory SavedAccount.fromJson(String source) =>
      SavedAccount.fromMap(jsonDecode(source) as Map<String, dynamic>);

  SavedAccount copyWith({
    String? displayName,
    AuthProviderType? authProvider,
    AppRole? primaryRole,
    DateTime? lastActiveUtc,
  }) {
    return SavedAccount(
      userId: userId,
      email: email,
      displayName: displayName ?? this.displayName,
      authProvider: authProvider ?? this.authProvider,
      primaryRole: primaryRole ?? this.primaryRole,
      lastActiveUtc: lastActiveUtc ?? this.lastActiveUtc,
    );
  }
}

/// خدمة إدارة الحسابات المتعددة المحفوظة محلياً والتبديل السلس بينها
class AccountManagerService extends ChangeNotifier {
  static AccountManagerService _instance = AccountManagerService._internal();

  static const String _savedAccountsKey = 'intiqam_saved_device_accounts_v1';
  static const String _activeSavedUserIdKey = 'intiqam_active_saved_user_id_v1';

  final SupabaseAuthService _authService;
  final ActiveKingdomService _kingdomService;

  List<SavedAccount> _savedAccounts = [];
  String? _activeUserId;

  AccountManagerService._internal({
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
  }) : _authService = authService ?? SupabaseAuthService.instance,
       _kingdomService = kingdomService ?? ActiveKingdomService.instance;

  factory AccountManagerService({
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
  }) {
    if (authService != null || kingdomService != null) {
      return AccountManagerService._internal(
        authService: authService,
        kingdomService: kingdomService,
      );
    }
    return _instance;
  }

  static AccountManagerService get instance => _instance;

  @visibleForTesting
  static void resetForTesting({AccountManagerService? custom}) {
    _instance = custom ?? AccountManagerService._internal();
  }

  List<SavedAccount> get savedAccounts => List.unmodifiable(_savedAccounts);
  String? get activeUserId => _activeUserId;
  bool get hasMultipleAccounts => _savedAccounts.length > 1;

  /// تحميل قائمة الحسابات المحفوظة من التخزين الدائم
  Future<void> loadSavedAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _activeUserId = prefs.getString(_activeSavedUserIdKey);
      final rawList = prefs.getStringList(_savedAccountsKey) ?? [];
      _savedAccounts = rawList
          .map((item) {
            try {
              return SavedAccount.fromJson(item);
            } catch (_) {
              return null;
            }
          })
          .whereType<SavedAccount>()
          .toList();

      // ترتيب الحسابات بحسب آخر نشاط تنازلياً
      _savedAccounts.sort((a, b) => b.lastActiveUtc.compareTo(a.lastActiveUtc));
      notifyListeners();
    } catch (e) {
      debugPrint(
        '⚠️ [AccountManagerService] خطأ في تحميل الحسابات المحفوظة: $e',
      );
    }
  }

  /// حفظ أو تحديث الحساب الحالي في قائمة حسابات الجهاز
  Future<void> saveAccount(
    UserSessionState session, {
    AuthProviderType provider = AuthProviderType.emailPassword,
  }) async {
    if (session.userId.isEmpty) return;

    final existingIndex = _savedAccounts.indexWhere(
      (a) => a.userId == session.userId,
    );

    final account = SavedAccount(
      userId: session.userId,
      email: session.email,
      displayName: session.displayName,
      authProvider: provider,
      primaryRole: session.primaryRole,
      lastActiveUtc: DateTime.now().toUtc(),
    );

    if (existingIndex >= 0) {
      _savedAccounts[existingIndex] = account;
    } else {
      _savedAccounts.insert(0, account);
    }

    _activeUserId = session.userId;
    await _persistAccounts();
    notifyListeners();
  }

  /// التبديل إلى حساب محفوظ آخر
  Future<bool> switchToAccount(String targetUserId) async {
    final target = _savedAccounts.firstWhere(
      (a) => a.userId == targetUserId,
      orElse: () => throw Exception(
        'الحساب المطلوب غير موجود في قائمة الحسابات المحفوظة',
      ),
    );

    // 1. تفريغ السياقات الحالية الخاصة بالمستخدم السابق تماماً
    _kingdomService.clear();

    // 2. تحديث جلسة المستخدم النشط
    _activeUserId = target.userId;
    final updatedTarget = target.copyWith(
      lastActiveUtc: DateTime.now().toUtc(),
    );
    final idx = _savedAccounts.indexWhere((a) => a.userId == targetUserId);
    if (idx >= 0) {
      _savedAccounts[idx] = updatedTarget;
    }

    await _persistAccounts();

    // 3. ضبط الجلسة في خدمة المصادقة
    await _authService.switchSession(
      UserSessionState(
        userId: updatedTarget.userId,
        email: updatedTarget.email,
        displayName: updatedTarget.displayName,
        accountStatus: AccountStatus.active,
        rawRoles: [updatedTarget.primaryRole.apiKey],
        primaryRole: updatedTarget.primaryRole,
        isOwner: updatedTarget.primaryRole == AppRole.owner,
      ),
    );

    // 4. تحميل عضويات الممالك الخاصة بالمستخدم الجديد
    await _kingdomService.loadMemberships(userId: updatedTarget.userId);

    notifyListeners();
    return true;
  }

  /// إزالة حساب من قائمة الحسابات المحفوظة على هذا الجهاز
  Future<void> removeAccount(String userId) async {
    _savedAccounts.removeWhere((a) => a.userId == userId);
    if (_activeUserId == userId) {
      _activeUserId = _savedAccounts.isNotEmpty
          ? _savedAccounts.first.userId
          : null;
      if (_activeUserId == null) {
        _kingdomService.clear();
      }
    }
    await _persistAccounts();
    notifyListeners();
  }

  /// تسجيل الخروج من الحساب الحالي مع الحفاظ على الحسابات الأخرى في القائمة
  Future<void> signOutCurrentAccount() async {
    _kingdomService.clear();
    await _authService.signOut();
    _activeUserId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeSavedUserIdKey);
    notifyListeners();
  }

  /// تسجيل الخروج وحذف جميع الحسابات المحفوظة من الجهاز بالكامل
  Future<void> removeAllAccountsFromDevice() async {
    _kingdomService.clear();
    await _authService.signOut();
    _savedAccounts.clear();
    _activeUserId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_savedAccountsKey);
    await prefs.remove(_activeSavedUserIdKey);
    notifyListeners();
  }

  Future<void> _persistAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = _savedAccounts.map((a) => a.toJson()).toList();
      await prefs.setStringList(_savedAccountsKey, rawList);
      if (_activeUserId != null) {
        await prefs.setString(_activeSavedUserIdKey, _activeUserId!);
      } else {
        await prefs.remove(_activeSavedUserIdKey);
      }
    } catch (e) {
      debugPrint(
        '⚠️ [AccountManagerService] فشل حفظ الحسابات في SharedPreferences: $e',
      );
    }
  }
}
