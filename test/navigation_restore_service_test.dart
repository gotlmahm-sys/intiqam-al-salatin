import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intiqam_flutter/core/services/navigation_restore_service.dart';

void main() {
  group('NavigationRestoreService Tests (استعادة آخر شاشة مفتوحة)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('1. Default start tab resolves to calculators when no history', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      final tab = service.resolveStartTab('user_1');
      expect(tab, AppTab.calculators);
    });

    test('2. Saves and restores last tab per user accurately', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      await service.saveLastTab('user_1', AppTab.war);
      expect(service.getLastTab('user_1'), AppTab.war);
      expect(service.resolveStartTab('user_1'), AppTab.war);
    });

    test('3. Enforces user isolation: User A tab does not affect User B', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      await service.saveLastTab('user_A', AppTab.profile);
      await service.saveLastTab('user_B', AppTab.war);

      expect(service.getLastTab('user_A'), AppTab.profile);
      expect(service.getLastTab('user_B'), AppTab.war);
    });

    test('4. Respects restoreOnLogin toggle: when false returns default tab', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      await service.saveLastTab('user_1', AppTab.settings);
      expect(service.resolveStartTab('user_1'), AppTab.settings);

      // تعطيل ميزة العودة لآخر شاشة
      await service.setRestoreOnLogin(false);
      expect(service.getRestoreOnLogin(), isFalse);
      expect(service.resolveStartTab('user_1'), AppTab.calculators);
    });

    test('5. Clear navigation history removes saved tabs for that user only', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = NavigationRestoreService(prefs);

      await service.saveLastTab('user_1', AppTab.war);
      await service.saveLastTab('user_2', AppTab.profile);
      await service.saveLastSubRoute('user_1', 'war_demo_999');

      await service.clearNavigationHistory('user_1');

      expect(service.getLastTab('user_1'), AppTab.calculators);
      expect(service.getLastSubRoute('user_1'), isNull);
      expect(service.getLastTab('user_2'), AppTab.profile);
    });

    test('6. AppTabExtension maps indices and labels correctly', () {
      expect(AppTabExtension.fromIndex(0), AppTab.profile);
      expect(AppTabExtension.fromIndex(1), AppTab.calculators);
      expect(AppTabExtension.fromIndex(2), AppTab.war);
      expect(AppTabExtension.fromIndex(3), AppTab.notifications);
      expect(AppTabExtension.fromIndex(4), AppTab.settings);
      expect(AppTabExtension.fromIndex(99), AppTab.calculators); // Safe fallback
    });
  });
}
