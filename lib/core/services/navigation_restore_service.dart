/// NavigationRestoreService — خدمة استعادة آخر شاشة مفتوحة
///
/// تُنفّذ متطلب:
/// "عند الخروج وبعد الرجوع يدخله علي اوله واجهه او اخر واجهه"
///
/// الآلية:
/// - تُحفظ آخر شاشة يدخلها المستخدم في SharedPreferences (مقسمة بهوية المستخدم)
/// - عند بدء التطبيق، يُقرأ هذا المفتاح ويُوجَّه المستخدم مباشرة
/// - إذا لم تكن هناك شاشة محفوظة، يذهب للشاشة الأولى (الرئيسية)
library;

import 'package:shared_preferences/shared_preferences.dart';

/// مؤشرات التبويب المعتمدة في MainNavigationShell
enum AppTab {
  profile,       // 0 — بياناتي
  calculators,   // 1 — حسابات
  war,           // 2 — حروب
  notifications, // 3 — إشعارات
  settings,      // 4 — إعدادات
}

extension AppTabExtension on AppTab {
  int get index => AppTab.values.indexOf(this);

  static AppTab fromIndex(int index) {
    if (index < 0 || index >= AppTab.values.length) return AppTab.calculators;
    return AppTab.values[index];
  }

  String get label {
    switch (this) {
      case AppTab.profile:       return 'بياناتي';
      case AppTab.calculators:   return 'حسابات';
      case AppTab.war:           return 'حروب';
      case AppTab.notifications: return 'إشعارات';
      case AppTab.settings:      return 'إعدادات';
    }
  }
}

class NavigationRestoreService {
  static const String _tabKeyPrefix = 'intiqam_nav_last_tab_';
  static const String _subRouteKeyPrefix = 'intiqam_nav_last_subroute_';
  static const String _restoreOnLoginKey = 'intiqam_nav_restore_on_login';

  final SharedPreferences _prefs;

  NavigationRestoreService(this._prefs);

  // ======================================================
  //  المصنع — إنشاء المثيل
  // ======================================================

  static Future<NavigationRestoreService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return NavigationRestoreService(prefs);
  }

  // ======================================================
  //  حفظ واستعادة آخر تبويب
  // ======================================================

  /// يُسجّل التبويب الحالي المفتوح (يُستدعى كلما تغيّر التبويب)
  Future<void> saveLastTab(String userId, AppTab tab) async {
    await _prefs.setInt('$_tabKeyPrefix$userId', tab.index);
  }

  /// يُرجع آخر تبويب كان المستخدم فيه
  /// يُرجع AppTab.calculators إذا لم يكن هناك سجل
  AppTab getLastTab(String userId) {
    final savedIndex = _prefs.getInt('$_tabKeyPrefix$userId');
    if (savedIndex == null) return AppTab.calculators;
    return AppTabExtension.fromIndex(savedIndex);
  }

  // ======================================================
  //  إعداد سلوك الاستعادة
  // ======================================================

  /// هل يُستعاد لآخر شاشة أم للرئيسية؟ (يحدده المستخدم في الإعدادات)
  Future<void> setRestoreOnLogin(bool restoreToLast) async {
    await _prefs.setBool(_restoreOnLoginKey, restoreToLast);
  }

  /// يُرجع true إذا كان المستخدم يريد العودة لآخر شاشة (افتراضي: true)
  bool getRestoreOnLogin() {
    return _prefs.getBool(_restoreOnLoginKey) ?? true;
  }

  // ======================================================
  //  قرار الاستعادة الفعلي
  // ======================================================

  /// يُرجع التبويب الذي يجب فتحه عند تسجيل الدخول
  /// حسب إعداد المستخدم (آخر شاشة أو قسم الحاسبات الافتراضي)
  AppTab resolveStartTab(String userId) {
    if (getRestoreOnLogin()) {
      return getLastTab(userId);
    }
    return AppTab.calculators;
  }

  // ======================================================
  //  تنظيف عند تسجيل الخروج
  // ======================================================

  /// يُمسح سجل التنقل عند تسجيل الخروج
  /// لكنه يحافظ على إعداد "استعادة لآخر شاشة" لأنه إعداد عام
  Future<void> clearNavigationHistory(String userId) async {
    await _prefs.remove('$_tabKeyPrefix$userId');
    await _prefs.remove('$_subRouteKeyPrefix$userId');
  }

  // ======================================================
  //  مسار فرعي (للاستخدام المستقبلي)
  // ======================================================

  /// يُحفظ المسار الفرعي داخل تبويب (مثل: أي حرب كانت مفتوحة)
  Future<void> saveLastSubRoute(String userId, String routeKey) async {
    await _prefs.setString('$_subRouteKeyPrefix$userId', routeKey);
  }

  /// يُرجع المسار الفرعي المحفوظ
  String? getLastSubRoute(String userId) {
    return _prefs.getString('$_subRouteKeyPrefix$userId');
  }
}
