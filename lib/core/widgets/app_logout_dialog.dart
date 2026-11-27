import 'package:flutter/material.dart';

import '../services/account_manager_service.dart';

/// حوار تأكيد تسجيل الخروج الرسمي والآمن
///
/// يضمن:
/// 1. إنهاء جلسة المصادقة السحابية في Supabase عبر [AccountManagerService.signOutCurrentAccount].
/// 2. تصفير حالة الذاكرة المؤقتة وسياق المملكة النشطة دون مسح الحسابات المحفوظة الأخرى.
/// 3. إغلاق أي شاشات فرعية مفتوحة حتى لا يُترك المستخدم داخل أي شاشة محمية.
/// 4. إعادة بناء [AuthGate] تلقائياً لنقل المستخدم إلى شاشة المصادقة.
Future<void> showAppLogoutConfirmationDialog(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.logout, color: Colors.redAccent),
          SizedBox(width: 8),
          Text('تسجيل الخروج'),
        ],
      ),
      content: const Text(
        'هل تريد بالتأكيد تسجيل الخروج من الحساب الحالي؟\n\n'
        '• سيتم إنهاء الجلسة وإلغاء توكن المصادقة في Supabase.\n'
        '• ستبقى بياناتك السحابية وحساباتك المحفوظة الأخرى آمنة على هذا الجهاز.',
      ),
      actions: [
        TextButton(
          key: const Key('cancel_logout_dialog_btn'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          key: const Key('confirm_logout_action_btn'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('تأكيد تسجيل الخروج'),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    // 1. تسجيل الخروج من الحساب الحالي مع الحفاظ على الحسابات الأخرى في الجهاز
    await AccountManagerService.instance.signOutCurrentAccount();

    // 2. إغلاق أي شاشات فرعية مفتوحة في مكدس التنقل والعودة إلى الجذر بأمان
    if (context.mounted) {
      Navigator.of(
        context,
        rootNavigator: true,
      ).popUntil((route) => route.isFirst);
    }
  }
}

/// زر أيقونة تسجيل الخروج الموحد للأشرطة العلوية (AppBars)
class AppLogoutButton extends StatelessWidget {
  final Key? buttonKey;
  final Color? color;
  final double size;

  const AppLogoutButton({
    super.key,
    this.buttonKey,
    this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: buttonKey ?? const Key('app_logout_btn'),
      tooltip: 'تسجيل الخروج',
      icon: Icon(
        Icons.logout,
        color: color ?? Colors.redAccent.shade100,
        size: size,
      ),
      onPressed: () => showAppLogoutConfirmationDialog(context),
    );
  }
}

/// عنصر قائمة تسجيل الخروج لشاشات الإعدادات والملف الشخصي
class AppLogoutListTile extends StatelessWidget {
  final Key? tileKey;

  const AppLogoutListTile({super.key, this.tileKey});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      key: tileKey ?? const Key('app_logout_list_tile'),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(Icons.logout, color: Colors.redAccent, size: 20),
      ),
      title: const Text(
        'تسجيل الخروج من الحساب الحالي',
        style: TextStyle(
          color: Colors.redAccent,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
      subtitle: const Text(
        'إنهاء الجلسة الحالية والعودة لشاشة الدخول مع بقاء الحساب محفوظاً',
        style: TextStyle(fontSize: 11),
      ),
      onTap: () => showAppLogoutConfirmationDialog(context),
    );
  }
}
