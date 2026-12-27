import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/kingdom_models.dart';

/// استثناء يُرمى عند انتهاء صلاحية أو إلغاء عملية مملكة غير متزامنة لوصولها متأخرة بعد تبديل المملكة
class StaleKingdomOperationException implements Exception {
  final String message;
  const StaleKingdomOperationException([
    this.message = 'تم إلغاء العملية: تم تبديل المملكة النشطة أثناء المعالجة غير المتزامنة.',
  ]);

  @override
  String toString() => 'StaleKingdomOperationException: $message';
}

/// خدمة إدارة سياق المملكة النشطة والعضويات المعزولة للمستخدم (Active Kingdom Context Service)
/// توفر مصدراً موحداً وموثوقاً لسياق المملكة الحالية وأدوار المستخدم وصلاحياته المخصصة بكل مملكة
class ActiveKingdomService extends ChangeNotifier {
  static ActiveKingdomService _instance = ActiveKingdomService._internal();

  final StorageScopeResolver _scopeResolver;
  final SupabaseAuthService _authService;

  KingdomMembership? _currentMembership;
  List<KingdomMembership> _availableMemberships = [];
  bool _isLoading = false;
  int _membershipRequest = 0;
  String? _errorMessage;
  int _activeEpoch = 0;
  String? _currentBoundUserId;
  VoidCallback? _authListener;

  ActiveKingdomService._internal({
    StorageScopeResolver? scopeResolver,
    SupabaseAuthService? authService,
  }) : _authService = authService ?? SupabaseAuthService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             authService: authService ?? SupabaseAuthService.instance,
           ) {
    _initAuthListener();
  }

  factory ActiveKingdomService({
    StorageScopeResolver? scopeResolver,
    SupabaseAuthService? authService,
  }) {
    return _instance;
  }

  static ActiveKingdomService get instance => _instance;

  @visibleForTesting
  static void resetForTesting({ActiveKingdomService? customInstance}) {
    _instance.disposeAuthListener();
    _instance = customInstance ?? ActiveKingdomService._internal();
  }

  void disposeAuthListener() {
    if (_authListener != null) {
      _authService.sessionNotifier.removeListener(_authListener!);
      _authListener = null;
    }
  }

  void _initAuthListener() {
    _currentBoundUserId = _authService.currentSession.userId;
    _authListener = () {
      final newUserId = _authService.currentSession.userId;
      if (newUserId != _currentBoundUserId) {
        _handleAccountSwitch(newUserId);
      }
    };
    _authService.sessionNotifier.addListener(_authListener!);
  }

  void _handleAccountSwitch(String newUserId) {
    debugPrint(
      'ℹ️ [ActiveKingdomService] تم تبديل الحساب من ($_currentBoundUserId) إلى ($newUserId). مسح سياق المملكة وإعادة التهيئة.',
    );
    _currentBoundUserId = newUserId;
    clear();
    if (newUserId.isNotEmpty) {
      loadMemberships(userId: newUserId);
    }
  }

  // Getters
  KingdomMembership? get currentMembership => _currentMembership;
  List<KingdomMembership> get availableMemberships =>
      List.unmodifiable(_availableMemberships);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  int get activeEpoch => _activeEpoch;

  int? get activeKingdomNumber => _currentMembership?.kingdomNumber;
  String? get activeKingdomName => _currentMembership?.kingdomName;
  String? get activeKingdomId => _currentMembership?.kingdomId;

  /// الدور الفعلي للمستخدم في المملكة النشطة حصراً
  AppRole? get activeRole => _currentMembership?.roleInKingdom;

  /// الصلاحيات الممنوحة للمستخدم في المملكة النشطة حصراً
  Set<AssistantPermission> get activePermissions =>
      _currentMembership?.grantedPermissions ?? const <AssistantPermission>{};

  bool get hasActiveKingdom =>
      _currentMembership != null && _currentMembership!.isActive;

  /// هل ينتمي المستخدم لأكثر من مملكة واحدة؟
  bool get isMultiKingdomUser => _availableMemberships.length > 1;

  /// هل انتهت صلاحية عملية غير متزامنة بدأت في جيل سابق للمملكة؟
  bool isEpochStale(int startingEpoch) => startingEpoch != _activeEpoch;

  /// التحقق من صلاحية دور المنسق في المملكة النشطة
  bool get canCoordinateInActiveKingdom {
    if (_currentMembership == null || !_currentMembership!.isActive) {
      return false;
    }
    return _currentMembership!.isCoordinator;
  }

  /// التحقق من صلاحية دور المساعد أو المنسق في المملكة النشطة
  bool get canAssistInActiveKingdom {
    if (_currentMembership == null || !_currentMembership!.isActive) {
      return false;
    }
    return _currentMembership!.isCoordinator || _currentMembership!.isAssistant;
  }

  /// التحقق من صلاحية تفصيلية محددة للمساعد في المملكة النشطة
  bool hasAssistantPermission(AssistantPermission permission) {
    if (_currentMembership == null || !_currentMembership!.isActive) {
      return false;
    }
    if (_currentMembership!.isCoordinator) return true;
    if (_currentMembership!.isAssistant) {
      return _currentMembership!.grantedPermissions.contains(permission);
    }
    return false;
  }

  /// حراسة العمليات الإدارية في المملكة النشطة
  void ensureCoordinatorAuthority([String action = 'العملية']) {
    if (!canCoordinateInActiveKingdom) {
      throw UnauthorizedOperationException(
        message:
            'عفواً، يتطلب إجراء $action صلاحية منسق في المملكة النشطة (#${activeKingdomNumber ?? 'غير محددة'}).',
        operation: action,
        role: activeRole,
      );
    }
  }

  /// حراسة العمليات التي تتطلب سياق مملكة صالح
  void ensureActiveKingdomSelected([String action = 'العملية']) {
    if (!hasActiveKingdom) {
      throw UnauthorizedOperationException(
        message: 'عفواً، لا توجد مملكة نشطة صالحة لإجراء $action.',
        operation: action,
        role: activeRole,
      );
    }
  }

  /// مسح السياق بالكامل عند تسجيل الخروج أو تبديل الحساب
  void clear() {
    _membershipRequest++;
    _activeEpoch++;
    _currentMembership = null;
    _availableMemberships = [];
    _isLoading = false;
    _errorMessage = null;
    notifyListeners();
  }

  /// تحميل عضويات المستخدم الحالية واستعادة المملكة النشطة المحفوظة
  Future<void> loadMemberships({String? userId}) async {
    final effectiveUserId =
        userId ??
        (_authService.isAuthenticated
            ? _authService.currentSession.userId
            : null);

    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      clear();
      return;
    }

    final request = ++_membershipRequest;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final baseKey = 'user_kingdom_memberships_v1';
      final rawList = await _scopeResolver.readScopedStringList(
        prefs,
        baseKey,
        overrideUserId: effectiveUserId,
      );

      final loaded = <KingdomMembership>[];
      if (rawList != null) {
        for (final item in rawList) {
          try {
            final map = jsonDecode(item) as Map<String, dynamic>;
            final m = KingdomMembership.fromMap(map);
            if (m.userId == effectiveUserId) {
              loaded.add(m);
            }
          } catch (_) {}
        }
      }


      // قراءة رقم المملكة المحفوظة سابقاً لهذا المستخدم
      final savedActiveNumStr = await _scopeResolver.readScopedString(
        prefs,
        'active_kingdom_number_v1',
        overrideUserId: effectiveUserId,
      );
      final savedActiveNum = savedActiveNumStr != null
          ? int.tryParse(savedActiveNumStr)
          : null;

      KingdomMembership? target;
      if (savedActiveNum != null) {
        for (final m in loaded) {
          if (m.kingdomNumber == savedActiveNum && m.isActive) {
            target = m;
            break;
          }
        }
      }
      target ??= _pickFirstActive(loaded);

      if (request != _membershipRequest) return;
      _availableMemberships = loaded;
      _currentMembership = target;
      _activeEpoch++;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      if (request != _membershipRequest) return;
      _isLoading = false;
      _errorMessage = 'فشل تحميل عضويات الممالك: $e';
      notifyListeners();
    }
  }

  KingdomMembership? _pickFirstActive(List<KingdomMembership> list) {
    for (final m in list) {
      if (m.isActive) return m;
    }
    return null;
  }

  /// التبديل السلس إلى مملكة أخرى مصرح للمستخدم بالدخول إليها
  Future<bool> switchActiveKingdom(int kingdomNumber, {String? userId}) async {
    final effectiveUserId =
        userId ??
        (_authService.isAuthenticated
            ? _authService.currentSession.userId
            : null);

    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      throw const UnauthorizedOperationException(
        message: 'لا يمكن تبديل المملكة دون وجود حساب مستخدم نشط.',
        operation: 'switch_kingdom',
      );
    }

    // التحقق الصارم: هل يملك المستخدم عضوية صالحة وغير محظورة في المملكة المطلوبة؟
    KingdomMembership? candidate;
    for (final m in _availableMemberships) {
      if (m.kingdomNumber == kingdomNumber &&
          m.userId == effectiveUserId &&
          m.isActive) {
        candidate = m;
        break;
      }
    }

    if (candidate == null) {
      throw UnauthorizedOperationException(
        message:
            'عفواً، لا تملك عضوية صالحة في المملكة #$kingdomNumber أو تم تعطيل عضويتك.',
        operation: 'switch_kingdom',
        role: activeRole,
      );
    }

    // إذا كانت هي المملكة الحالية بالفعل، لا داعي للتبديل
    if (_currentMembership?.kingdomNumber == kingdomNumber) {
      return true;
    }

    // رفع الـ Epoch لإلغاء أي طلبات غير متزامنة معلقة من المملكة السابقة
    _activeEpoch++;
    _currentMembership = candidate;

    // حفظ الاختيار محلياً تحت نطاق المستخدم
    try {
      final prefs = await SharedPreferences.getInstance();
      await _scopeResolver.writeScopedString(
        prefs,
        'active_kingdom_number_v1',
        kingdomNumber.toString(),
        overrideUserId: effectiveUserId,
      );
    } catch (e) {
      debugPrint('⚠️ [ActiveKingdomService] فشل حفظ رقم المملكة النشطة: $e');
    }

    notifyListeners();
    return true;
  }

  /// تسجيل أو تحديث عضوية في المملكة وحفظها في التخزين المعزول
  Future<void> registerMembership(
    KingdomMembership membership, {
    String? userId,
  }) async {
    final effectiveUserId =
        userId ??
        (_authService.isAuthenticated
            ? _authService.currentSession.userId
            : null);

    if (effectiveUserId == null || effectiveUserId.isEmpty) {
      throw const UnauthorizedOperationException(
        message: 'لا يمكن تسجيل عضوية دون تحديد هوية المستخدم.',
        operation: 'register_membership',
      );
    }

    final sanitized = membership.copyWith(userId: effectiveUserId);
    final existingIdx = _availableMemberships.indexWhere(
      (m) => m.kingdomNumber == sanitized.kingdomNumber,
    );

    final updatedList = List<KingdomMembership>.from(_availableMemberships);
    if (existingIdx >= 0) {
      updatedList[existingIdx] = sanitized;
    } else {
      updatedList.add(sanitized);
    }

    _availableMemberships = updatedList;

    // حفظ القائمة محلياً
    final prefs = await SharedPreferences.getInstance();
    final rawList = updatedList.map((m) => m.toJson()).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      'user_kingdom_memberships_v1',
      rawList,
      overrideUserId: effectiveUserId,
    );

    // إذا لم تكن هناك مملكة نشطة وكان هذا العضو نشطاً، يتم تعيينه نشطاً
    if (_currentMembership == null && sanitized.isActive) {
      _currentMembership = sanitized;
      await _scopeResolver.writeScopedString(
        prefs,
        'active_kingdom_number_v1',
        sanitized.kingdomNumber.toString(),
        overrideUserId: effectiveUserId,
      );
    } else if (_currentMembership?.kingdomNumber == sanitized.kingdomNumber) {
      _currentMembership = sanitized;
    }

    _activeEpoch++;
    notifyListeners();
  }

  /// إضافة أو تحديث عضوية مستخدم
  Future<void> addMembership({
    required String userId,
    required KingdomMembership membership,
  }) async {
    final effectiveUserId = userId.isNotEmpty
        ? userId
        : _authService.currentSession.userId;
    if (effectiveUserId.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();

    final updatedList = _availableMemberships
        .where((m) => m.kingdomNumber != membership.kingdomNumber)
        .toList();
    updatedList.add(membership);
    _availableMemberships = updatedList;

    final rawList = updatedList.map((m) => m.toJson()).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      'user_kingdom_memberships_v1',
      rawList,
      overrideUserId: effectiveUserId,
    );

    if (_currentMembership == null) {
      _currentMembership = membership;
      await _scopeResolver.writeScopedString(
        prefs,
        'active_kingdom_number_v1',
        membership.kingdomNumber.toString(),
        overrideUserId: effectiveUserId,
      );
    }
    _activeEpoch++;
    notifyListeners();
  }

  /// إلغاء أو حذف عضوية
  Future<void> removeMembership(int kingdomNumber, {String? userId}) async {
    final effectiveUserId =
        userId ??
        (_authService.isAuthenticated
            ? _authService.currentSession.userId
            : null);

    if (effectiveUserId == null || effectiveUserId.isEmpty) return;

    final updatedList = _availableMemberships
        .where((m) => m.kingdomNumber != kingdomNumber)
        .toList();
    _availableMemberships = updatedList;

    final prefs = await SharedPreferences.getInstance();
    final rawList = updatedList.map((m) => m.toJson()).toList();
    await _scopeResolver.writeScopedStringList(
      prefs,
      'user_kingdom_memberships_v1',
      rawList,
      overrideUserId: effectiveUserId,
    );

    if (_currentMembership?.kingdomNumber == kingdomNumber) {
      _currentMembership = _pickFirstActive(updatedList);
      if (_currentMembership != null) {
        await _scopeResolver.writeScopedString(
          prefs,
          'active_kingdom_number_v1',
          _currentMembership!.kingdomNumber.toString(),
          overrideUserId: effectiveUserId,
        );
      } else {
        await _scopeResolver.removeScopedKey(
          prefs,
          'active_kingdom_number_v1',
          overrideUserId: effectiveUserId,
        );
      }
    }

    _activeEpoch++;
    notifyListeners();
  }

  /// تهيئة سياق مملكة معاينة محلي معزول (Demo Mode فقط — محظور عند تهيئة Supabase الحي)
  Future<void> setDemoKingdomContext(
    int kingdomNumber, {
    AppRole role = AppRole.player,
  }) async {
    if (SupabaseService.isInitialized) return;
    _membershipRequest++;
    _isLoading = false;
    _errorMessage = null;
    final m = KingdomMembership(
      id: 'mem_demo_$kingdomNumber',
      kingdomId: 'kd_demo_$kingdomNumber',
      userId: _authService.currentSession.userId.isNotEmpty
          ? _authService.currentSession.userId
          : 'demo_user',
      kingdomNumber: kingdomNumber,
      kingdomName: 'مملكة المعاينة #$kingdomNumber',
      roleInKingdom: role,
      joinedAt: DateTime.now(),
    );
    _availableMemberships = [m];
    _currentMembership = m;
    _activeEpoch++;
    notifyListeners();
  }

  /// إعداد بيانات اختبارية سريعة
  @visibleForTesting
  Future<void> setActiveKingdomForTesting(
    int kingdomNumber, {
    AppRole role = AppRole.coordinator,
  }) async {
    final m = KingdomMembership(
      id: 'mem_test_$kingdomNumber',
      kingdomId: 'kd_$kingdomNumber',
      userId: _authService.currentSession.userId.isNotEmpty
          ? _authService.currentSession.userId
          : 'test_user',
      kingdomNumber: kingdomNumber,
      kingdomName: 'مملكة $kingdomNumber',
      roleInKingdom: role,
      joinedAt: DateTime.now(),
    );
    await setMembershipsForTesting([m], activeKingdomNumber: kingdomNumber);
  }

  @visibleForTesting
  Future<void> setMembershipsForTesting(
    List<KingdomMembership> memberships, {
    int? activeKingdomNumber,
  }) async {
    _availableMemberships = List.from(memberships);
    if (activeKingdomNumber != null) {
      _currentMembership = memberships.firstWhere(
        (m) => m.kingdomNumber == activeKingdomNumber,
        orElse: () => _pickFirstActive(memberships) ?? memberships.first,
      );
    } else {
      _currentMembership = _pickFirstActive(memberships);
    }
    _activeEpoch++;
    notifyListeners();
  }
}
