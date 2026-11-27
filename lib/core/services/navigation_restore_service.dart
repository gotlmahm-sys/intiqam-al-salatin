import 'package:shared_preferences/shared_preferences.dart';

/// مؤشرات التبويب الخمسة المعتمدة في MainNavigationShell
/// 0: الحروب (war)
/// 1: تطوير القلعة (castleEvolution)
/// 2: الرئيسية في المنتصف (home)
/// 3: بيانات اللاعب (profile)
/// 4: الإعدادات (settings)
enum AppTab {
  war, // 0 — الحروب
  castleEvolution, // 1 — تطوير القلعة
  home, // 2 — الرئيسية في المنتصف
  profile, // 3 — بيانات اللاعب
  settings, // 4 — الإعدادات
}

extension AppTabExtension on AppTab {
  int get index => AppTab.values.indexOf(this);

  static AppTab fromIndex(int index) {
    if (index < 0 || index >= AppTab.values.length) return AppTab.home;
    return AppTab.values[index];
  }

  static AppTab fromName(String name) {
    switch (name) {
      case 'war':
        return AppTab.war;
      case 'castleEvolution':
      case 'calculators': // توافق مع التسمية القديمة للحاسبات
        return AppTab.castleEvolution;
      case 'home':
        return AppTab.home;
      case 'profile':
        return AppTab.profile;
      case 'settings':
        return AppTab.settings;
      default:
        return AppTab.home;
    }
  }

  String get label {
    switch (this) {
      case AppTab.war:
        return 'الحروب';
      case AppTab.castleEvolution:
        return 'تطوير القلعة';
      case AppTab.home:
        return 'الرئيسية';
      case AppTab.profile:
        return 'بيانات اللاعب';
      case AppTab.settings:
        return 'الإعدادات';
    }
  }
}

class NavigationRestoreService {
  static const String _tabKeyPrefix = 'intiqam_nav_last_tab_';
  static const String _tabV2KeyPrefix = 'intiqam_nav_v2_tab_';
  static const String _subRouteKeyPrefix = 'intiqam_nav_last_subroute_';
  static const String _restoreOnLoginKey = 'intiqam_nav_restore_on_login';

  final SharedPreferences _prefs;

  NavigationRestoreService(this._prefs);

  static Future<NavigationRestoreService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return NavigationRestoreService(prefs);
  }

  /// حفظ التبويب الأخير بالهيكل الحديث (v2) وبالاسم لضمان التوافق المستقبلي
  Future<void> saveLastTab(String userId, AppTab tab) async {
    await _prefs.setInt('$_tabV2KeyPrefix$userId', tab.index);
    await _prefs.setString('$_tabV2KeyPrefix${userId}_name', tab.name);
    // تحديث المفتاح القديم أيضاً
    await _prefs.setInt('$_tabKeyPrefix$userId', tab.index);
  }

  /// استرجاع التبويب الأخير مع معالجة انتقالية ذكية للبيانات القديمة
  AppTab getLastTab(String userId) {
    // 1. فحص النسخة الحديثة (v2) بالاسم أولاً
    final savedName = _prefs.getString('$_tabV2KeyPrefix${userId}_name');
    if (savedName != null) {
      return AppTabExtension.fromName(savedName);
    }

    // 2. فحص النسخة الحديثة (v2) بالمؤشر
    final v2Index = _prefs.getInt('$_tabV2KeyPrefix$userId');
    if (v2Index != null) {
      return AppTabExtension.fromIndex(v2Index);
    }

    // 3. معالجة انتقالية آمنة للمستخدمين القادمين من الإصدار القديم
    // الترتيب القديم كان:
    // 0: home -> الآن AppTab.home (2)
    // 1: war -> الآن AppTab.war (0)
    // 2: profile -> الآن AppTab.profile (3)
    // 3: calculators -> الآن AppTab.castleEvolution (1)
    // 4: settings -> الآن AppTab.settings (4)
    final legacyIndex = _prefs.getInt('$_tabKeyPrefix$userId');
    if (legacyIndex != null) {
      final migratedTab = migrateLegacyIndex(legacyIndex);
      // ترقية البيانات وحفظها في v2
      _prefs.setInt('$_tabV2KeyPrefix$userId', migratedTab.index);
      _prefs.setString('$_tabV2KeyPrefix${userId}_name', migratedTab.name);
      return migratedTab;
    }

    // 4. مستخدم جديد: الافتراضي دائماً الرئيسية في المنتصف
    return AppTab.home;
  }

  /// دالة ترحيل مؤشرات التبويب من الإصدار القديم إلى الجديد
  static AppTab migrateLegacyIndex(int legacyIndex) {
    switch (legacyIndex) {
      case 0: // القديم: home
        return AppTab.home;
      case 1: // القديم: war
        return AppTab.war;
      case 2: // القديم: profile
        return AppTab.profile;
      case 3: // القديم: calculators
        return AppTab.castleEvolution;
      case 4: // القديم: settings
        return AppTab.settings;
      default:
        return AppTab.home;
    }
  }

  Future<void> setRestoreOnLogin(bool restoreToLast) async {
    await _prefs.setBool(_restoreOnLoginKey, restoreToLast);
  }

  bool getRestoreOnLogin() {
    return _prefs.getBool(_restoreOnLoginKey) ?? true;
  }

  AppTab resolveStartTab(String userId) {
    if (getRestoreOnLogin()) {
      return getLastTab(userId);
    }
    return AppTab.home;
  }

  /// مسح سجل التنقل فقط دون المساس ببيانات المستخدم أو إعداداته
  Future<void> clearNavigationHistory(String userId) async {
    await _prefs.remove('$_tabV2KeyPrefix$userId');
    await _prefs.remove('$_tabV2KeyPrefix${userId}_name');
    await _prefs.remove('$_tabKeyPrefix$userId');
    await _prefs.remove('$_subRouteKeyPrefix$userId');
  }

  Future<void> saveLastSubRoute(String userId, String routeKey) async {
    await _prefs.setString('$_subRouteKeyPrefix$userId', routeKey);
  }

  String? getLastSubRoute(String userId) {
    return _prefs.getString('$_subRouteKeyPrefix$userId');
  }
}
