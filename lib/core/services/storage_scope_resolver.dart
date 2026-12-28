import 'package:shared_preferences/shared_preferences.dart';

import 'supabase_auth_service.dart';

/// فئة مساعدة مركزية لإدارة وتقسيم التخزين الدائم بحسب هوية المستخدم (User-Partitioned Persistent Storage)
/// تضمن:
/// 1. عزل بيانات الحساب المسجل تماماً عن أي حساب آخر على الجهاز (`intiqam_usr_<userId>_*`).
/// 2. عزل بيانات الزائر أو الاستخدام المحلي غير المرتبط بحساب (`intiqam_guest_*`).
/// 3. منع توريث أو قراءة الحساب المسجل للبيانات القديمة مجهولة الهوية أو بيانات الزائر.
/// 4. القراءة الآمنة المتوافقة للبيانات القديمة فقط إذا كان المستخدم زائراً دون حذفها أو تكرارها.
class StorageScopeResolver {
  final SupabaseAuthService _authService;
  final String? fixedUserId;

  StorageScopeResolver({this.fixedUserId, SupabaseAuthService? authService})
    : _authService = authService ?? SupabaseAuthService.instance;

  /// تحديد نطاق التخزين الفعلي:
  /// - `usr_<userId>` للمستخدم المسجل أو المعرف الصريح
  /// - `guest` للزائر / غير المسجل
  String resolveScope([String? overrideUserId]) {
    final effectiveId =
        overrideUserId ??
        fixedUserId ??
        (_authService.isAuthenticated
            ? _authService.currentSession.userId
            : null);

    if (effectiveId != null && effectiveId.trim().isNotEmpty) {
      return 'usr_${effectiveId.trim()}';
    }
    return 'guest';
  }

  /// هل النطاق يتبع مستخدماً مسجلاً فعلياً؟
  bool isUserScope([String? overrideUserId]) {
    return resolveScope(overrideUserId).startsWith('usr_');
  }

  /// صياغة المفتاح المقسم بالهوية وسياق المملكة والقلعة إن وُجد (Multi-Kingdom & Multi-Castle Partitioning)
  String buildKingdomKey(
    String baseKey, {
    int? kingdomNumber,
    String? overrideUserId,
    String? castleId,
  }) {
    final scope = resolveScope(overrideUserId);
    final castleSuffix = (castleId != null && castleId.trim().isNotEmpty)
        ? '_c${castleId.trim()}'
        : '';
    if (kingdomNumber != null) {
      return 'intiqam_${scope}_k$kingdomNumber${castleSuffix}_$baseKey';
    }
    return 'intiqam_$scope${castleSuffix}_$baseKey';
  }

  /// صياغة المفتاح المشترك لأعضاء المملكة (Kingdom-Shared Storage Key)
  /// يضمن مشاركة بيانات المملكة العامة (مثل الحروب والجداول) بين جميع أعضاء المملكة
  /// مع عزلها التام عن بقية الممالك الأخرى
  String buildSharedKingdomKey(String baseKey, int kingdomNumber) {
    return 'intiqam_shared_k${kingdomNumber}_$baseKey';
  }

  /// صياغة المفتاح المشترك لبيانات المعركة الواحدة (War-Shared Storage Key)
  /// يضمن مشاركة الفترات والمشاركين والإدخالات واللقطات التابعة لنفس المعركة
  String buildSharedWarKey(String baseKey, String warId) {
    return 'intiqam_shared_war_${baseKey}_$warId';
  }

  /// صياغة المفتاح المقسم بالهوية
  String buildKey(String baseKey, [String? overrideUserId]) {
    return buildKingdomKey(baseKey, overrideUserId: overrideUserId);
  }

  /// قراءة نص مقسم بهوية المستخدم والمملكة والقلعة
  Future<String?> readScopedKingdomString(
    SharedPreferences prefs,
    String baseKey, {
    int? kingdomNumber,
    String? overrideUserId,
    String? castleId,
    String? legacyKey,
  }) async {
    final scopedKey = buildKingdomKey(
      baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: overrideUserId,
      castleId: castleId,
    );
    final value = prefs.getString(scopedKey);
    if (value != null) return value;

    // في حال عدم وجود قيمة مخصصة للمملكة وكان هناك مفتاح عام للمستخدم
    if (kingdomNumber != null) {
      final userKey = buildKey(baseKey, overrideUserId);
      final fallbackValue = prefs.getString(userKey);
      if (fallbackValue != null) return fallbackValue;
    }

    // البيانات القديمة متاحة للقراءة فقط للزائر، ولا تسند إطلاقاً لأي مستخدم مسجل
    final scope = resolveScope(overrideUserId);
    if (scope == 'guest' && legacyKey != null) {
      return prefs.getString(legacyKey);
    }
    return null;
  }

  /// قراءة نص مقسم مع دعم القراءة فقط للبيانات القديمة إذا كان النطاق زائراً
  /// القاعدة الحاسمة: الحساب المسجل لا يقرأ أو يرث أبداً البيانات القديمة أو بيانات الزائر
  Future<String?> readScopedString(
    SharedPreferences prefs,
    String baseKey, {
    String? overrideUserId,
    String? legacyKey,
  }) async {
    return readScopedKingdomString(
      prefs,
      baseKey,
      overrideUserId: overrideUserId,
      legacyKey: legacyKey,
    );
  }

  /// كتابة نص مقسم ضمن نطاق المستخدم والمملكة والقلعة
  Future<void> writeScopedKingdomString(
    SharedPreferences prefs,
    String baseKey,
    String value, {
    int? kingdomNumber,
    String? overrideUserId,
    String? castleId,
  }) async {
    final scopedKey = buildKingdomKey(
      baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: overrideUserId,
      castleId: castleId,
    );
    if (!await prefs.setString(scopedKey, value)) {
      await prefs.reload();
      throw StateError('تعذر حفظ البيانات المحلية');
    }
  }

  /// كتابة نص مقسم ضمن نطاق المستخدم النشط حصراً
  Future<void> writeScopedString(
    SharedPreferences prefs,
    String baseKey,
    String value, {
    String? overrideUserId,
  }) async {
    await writeScopedKingdomString(
      prefs,
      baseKey,
      value,
      overrideUserId: overrideUserId,
    );
  }

  /// قراءة قائمة نصوص مقسمة بالهوية والمملكة والقلعة
  Future<List<String>?> readScopedKingdomStringList(
    SharedPreferences prefs,
    String baseKey, {
    int? kingdomNumber,
    String? overrideUserId,
    String? castleId,
    String? legacyKey,
  }) async {
    final scopedKey = buildKingdomKey(
      baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: overrideUserId,
      castleId: castleId,
    );
    final value = prefs.getStringList(scopedKey);
    if (value != null) return value;

    if (kingdomNumber != null) {
      final userKey = buildKey(baseKey, overrideUserId);
      final fallbackValue = prefs.getStringList(userKey);
      if (fallbackValue != null) return fallbackValue;
    }

    final scope = resolveScope(overrideUserId);
    if (scope == 'guest' && legacyKey != null) {
      return prefs.getStringList(legacyKey);
    }
    return null;
  }

  /// قراءة قائمة نصوص مقسمة
  Future<List<String>?> readScopedStringList(
    SharedPreferences prefs,
    String baseKey, {
    String? overrideUserId,
    String? legacyKey,
  }) async {
    return readScopedKingdomStringList(
      prefs,
      baseKey,
      overrideUserId: overrideUserId,
      legacyKey: legacyKey,
    );
  }

  /// كتابة قائمة نصوص مقسمة بالهوية والمملكة والقلعة
  Future<void> writeScopedKingdomStringList(
    SharedPreferences prefs,
    String baseKey,
    List<String> value, {
    int? kingdomNumber,
    String? overrideUserId,
    String? castleId,
  }) async {
    final scopedKey = buildKingdomKey(
      baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: overrideUserId,
      castleId: castleId,
    );
    await prefs.setStringList(scopedKey, value);
  }

  /// كتابة قائمة نصوص مقسمة
  Future<void> writeScopedStringList(
    SharedPreferences prefs,
    String baseKey,
    List<String> value, {
    String? overrideUserId,
  }) async {
    await writeScopedKingdomStringList(
      prefs,
      baseKey,
      value,
      overrideUserId: overrideUserId,
    );
  }

  /// حذف مفتاح ضمن نطاق المستخدم والمملكة والقلعة
  Future<void> removeScopedKingdomKey(
    SharedPreferences prefs,
    String baseKey, {
    int? kingdomNumber,
    String? overrideUserId,
    String? castleId,
  }) async {
    final scopedKey = buildKingdomKey(
      baseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: overrideUserId,
      castleId: castleId,
    );
    await prefs.remove(scopedKey);
  }

  /// حذف مفتاح ضمن نطاق المستخدم النشط
  Future<void> removeScopedKey(
    SharedPreferences prefs,
    String baseKey, {
    String? overrideUserId,
  }) async {
    await removeScopedKingdomKey(
      prefs,
      baseKey,
      overrideUserId: overrideUserId,
    );
  }
}
