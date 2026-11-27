import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/navigation_restore_service.dart';

void main() {
  group('NavigationRestoreService Tests (استعادة آخر شاشة مفتوحة والتوافق الانتقالي)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('1. مستخدم جديد: الافتراضي دائماً الرئيسية في المنتصف (home, index 2)', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      // مستخدم جديد تماماً لا يملك أي سجل سابق
      final tab = service.resolveStartTab('new_user_101');
      expect(tab, AppTab.home);
      expect(tab.index, 2);
    });

    test('2. مستخدم لديه تبويب محفوظ من الإصدار السابق: ترحيل آمن وتطابق دقيق', () async {
      // محاكاة مستخدم لديه بيانات قديمة مخزنة بالمفتاح القديم intiqam_nav_last_tab_
      SharedPreferences.setMockInitialValues({
        'intiqam_nav_last_tab_legacy_user_0': 0, // كان الرئيسية (home) في القديم
        'intiqam_nav_last_tab_legacy_user_1': 1, // كان الحروب (war) في القديم
        'intiqam_nav_last_tab_legacy_user_2': 2, // كان بيانات اللاعب (profile) في القديم
        'intiqam_nav_last_tab_legacy_user_3': 3, // كان الحاسبات (calculators) في القديم
        'intiqam_nav_last_tab_legacy_user_4': 4, // كان الإعدادات (settings) في القديم
      });

      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      // التحقق من أن مؤشر 0 القديم لا يتحول خطأً إلى الحروب الجديدة بل يُفسر كرئيسية
      expect(service.getLastTab('legacy_user_0'), AppTab.home);
      // القديم 1 -> الحروب
      expect(service.getLastTab('legacy_user_1'), AppTab.war);
      // القديم 2 -> بيانات اللاعب
      expect(service.getLastTab('legacy_user_2'), AppTab.profile);
      // القديم 3 -> تطوير القلعة والحاسبات
      expect(service.getLastTab('legacy_user_3'), AppTab.castleEvolution);
      // القديم 4 -> الإعدادات
      expect(service.getLastTab('legacy_user_4'), AppTab.settings);

      // التأكد من الترحيل التلقائي والحفظ في v2 لسرعة القراءة المستقبلية
      expect(prefs.getInt('intiqam_nav_v2_tab_legacy_user_0'), AppTab.home.index);
      expect(prefs.getString('intiqam_nav_v2_tab_legacy_user_0_name'), 'home');
      expect(prefs.getInt('intiqam_nav_v2_tab_legacy_user_3'), AppTab.castleEvolution.index);
      expect(prefs.getString('intiqam_nav_v2_tab_legacy_user_3_name'), 'castleEvolution');
    });

    test('3. مستخدم يبدّل بين الأقسام: حفظ فوري واسترجاع متسق لكل تبويب', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);
      const userId = 'active_switcher_user';

      // التنقل إلى الحروب (0)
      await service.saveLastTab(userId, AppTab.war);
      expect(service.getLastTab(userId), AppTab.war);

      // التنقل إلى تطوير القلعة (1)
      await service.saveLastTab(userId, AppTab.castleEvolution);
      expect(service.getLastTab(userId), AppTab.castleEvolution);

      // التنقل إلى بيانات اللاعب (3)
      await service.saveLastTab(userId, AppTab.profile);
      expect(service.getLastTab(userId), AppTab.profile);

      // التنقل إلى الإعدادات (4)
      await service.saveLastTab(userId, AppTab.settings);
      expect(service.getLastTab(userId), AppTab.settings);

      // العودة إلى الرئيسية في المنتصف (2)
      await service.saveLastTab(userId, AppTab.home);
      expect(service.getLastTab(userId), AppTab.home);
    });

    test('4. تسجيل الخروج ثم تسجيل الدخول مجددًا: الحفاظ على التفضيلات وعزل المستخدمين', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      const userA = 'user_session_A';
      const userB = 'user_session_B';

      // المستخدم A يفضل قسم الحروب
      await service.saveLastTab(userA, AppTab.war);
      // المستخدم B يفضل تطوير القلعة
      await service.saveLastTab(userB, AppTab.castleEvolution);

      // تسجيل خروج A ثم تسجيل دخول A مجدداً -> يسترجع الحروب
      expect(service.resolveStartTab(userA), AppTab.war);

      // تسجيل خروج A ودخول B -> يسترجع تطوير القلعة دون تداخل
      expect(service.resolveStartTab(userB), AppTab.castleEvolution);

      // في حال قام مستخدم بتعطيل استعادة التبويب عبر الإعدادات
      await service.setRestoreOnLogin(false);
      expect(service.resolveStartTab(userA), AppTab.home); // يبدأ دائماً بالرئيسية
      expect(service.resolveStartTab(userB), AppTab.home);

      // إعادة تفعيل الاستعادة
      await service.setRestoreOnLogin(true);
      expect(service.resolveStartTab(userA), AppTab.war);
    });

    test('5. مسح سجل التنقل دون المساس بإعدادات أو بيانات المستخدم الأخرى', () async {
      // محاكاة وجود إعدادات للمستخدم مثل السمة أو مفاتيح التشفير
      SharedPreferences.setMockInitialValues({
        'intiqam_nav_v2_tab_user_isolated': 1,
        'user_custom_theme_dark': true,
        'user_player_power_score': 150000000,
      });

      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      // مسح سجل التنقل فقط
      await service.clearNavigationHistory('user_isolated');

      // يعود التبويب للرئيسية الافتراضية
      expect(service.getLastTab('user_isolated'), AppTab.home);

      // بقاء الإعدادات والبيانات الأخرى سليمة تماماً دون أي مسح
      expect(prefs.getBool('user_custom_theme_dark'), isTrue);
      expect(prefs.getInt('user_player_power_score'), 150000000);
    });

    test('6. AppTabExtension maps indices, names, and labels correctly', () {
      expect(AppTabExtension.fromIndex(0), AppTab.war);
      expect(AppTabExtension.fromIndex(1), AppTab.castleEvolution);
      expect(AppTabExtension.fromIndex(2), AppTab.home);
      expect(AppTabExtension.fromIndex(3), AppTab.profile);
      expect(AppTabExtension.fromIndex(4), AppTab.settings);
      expect(AppTabExtension.fromIndex(99), AppTab.home); // Safe fallback

      // فحص استعادة الأسماء بما فيها التوافق مع الاسم القديم calculators
      expect(AppTabExtension.fromName('war'), AppTab.war);
      expect(AppTabExtension.fromName('castleEvolution'), AppTab.castleEvolution);
      expect(AppTabExtension.fromName('calculators'), AppTab.castleEvolution);
      expect(AppTabExtension.fromName('home'), AppTab.home);
      expect(AppTabExtension.fromName('profile'), AppTab.profile);
      expect(AppTabExtension.fromName('settings'), AppTab.settings);
      expect(AppTabExtension.fromName('unknown'), AppTab.home);
    });
  });
}
