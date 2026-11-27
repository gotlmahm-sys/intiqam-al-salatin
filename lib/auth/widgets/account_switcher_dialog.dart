import 'package:flutter/material.dart';

import '../../core/services/account_manager_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../screens/supabase_auth_screen.dart';

/// نافذة اختيار والتبديل بين الحسابات المحفوظة على هذا الجهاز
class AccountSwitcherDialog extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const AccountSwitcherDialog({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onToggleTheme,
    required bool isDarkMode,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => AccountSwitcherDialog(
        onToggleTheme: onToggleTheme,
        isDarkMode: isDarkMode,
      ),
    );
  }

  @override
  State<AccountSwitcherDialog> createState() => _AccountSwitcherDialogState();
}

class _AccountSwitcherDialogState extends State<AccountSwitcherDialog> {
  final _accountManager = AccountManagerService.instance;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _accountManager.loadSavedAccounts();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final currentUserId = SupabaseAuthService.instance.currentSession.userId;

    return ListenableBuilder(
      listenable: _accountManager,
      builder: (context, _) {
        final accounts = _accountManager.savedAccounts;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.switch_account, color: AppColors.primaryGold),
                SizedBox(width: 8),
                Text(
                  'الحسابات المحفوظة على الجهاز',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: _isLoading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24.0),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : accounts.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'لا توجد حسابات أخرى محفوظة على هذا الجهاز حالياً.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: accounts.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final acc = accounts[index];
                        final isCurrent = acc.userId == currentUserId;

                        return ListTile(
                          key: Key('account_item_${acc.userId}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: isCurrent
                                ? AppColors.primaryGold
                                : AppColors.primaryGold.withValues(alpha: 0.15),
                            child: Icon(
                              Icons.person,
                              color: isCurrent
                                  ? Colors.black
                                  : AppColors.primaryGold,
                            ),
                          ),
                          title: Text(
                            acc.displayName?.isNotEmpty == true
                                ? acc.displayName!
                                : (acc.email.isNotEmpty
                                      ? acc.email
                                      : acc.userId),
                            style: TextStyle(
                              fontWeight: isCurrent
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                          subtitle: Row(
                            children: [
                              Text(
                                acc.authProvider.titleArabic,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryGold.withValues(
                                    alpha: 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  acc.primaryRole.titleArabic,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppColors.primaryGold,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isCurrent)
                                const Tooltip(
                                  message: 'الحساب النشط حالياً',
                                  child: Icon(
                                    Icons.check_circle,
                                    color: AppColors.statusSuccess,
                                    size: 20,
                                  ),
                                )
                              else
                                IconButton(
                                  icon: const Icon(
                                    Icons.arrow_forward_ios,
                                    size: 16,
                                  ),
                                  tooltip: 'التبديل إلى هذا الحساب',
                                  onPressed: () => _handleSwitch(acc.userId),
                                ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: Colors.redAccent,
                                ),
                                tooltip: 'إزالة الحساب من الجهاز',
                                onPressed: () => _confirmRemove(acc.userId),
                              ),
                            ],
                          ),
                          onTap: isCurrent
                              ? null
                              : () => _handleSwitch(acc.userId),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton.icon(
                key: const Key('add_account_btn'),
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('تسجيل دخول بحساب جديد'),
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SupabaseAuthScreen(
                        onToggleTheme: widget.onToggleTheme,
                        isDarkMode: widget.isDarkMode,
                      ),
                    ),
                  );
                },
              ),
              if (_accountManager.activeUserId != null)
                TextButton(
                  key: const Key('sign_out_current_btn'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.orangeAccent,
                  ),
                  onPressed: () async {
                    await _accountManager.signOutCurrentAccount();
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  child: const Text('تسجيل الخروج من الحساب الحالي'),
                ),
              if (accounts.isNotEmpty)
                TextButton(
                  key: const Key('sign_out_all_btn'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                  ),
                  onPressed: _confirmSignOutAll,
                  child: const Text('تسجيل الخروج من كافة الحسابات'),
                ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('إغلاق'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleSwitch(String targetUserId) async {
    setState(() => _isLoading = true);
    try {
      await _accountManager.switchToAccount(targetUserId);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم التبديل إلى الحساب بنجاح وتم تفريغ سياق الحساب السابق.',
            ),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل التبديل: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _confirmRemove(String userId) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إزالة الحساب من الجهاز؟'),
          content: const Text(
            'سيتم حذف بيانات الحساب المسجلة على هذا الجهاز فقط دون حذف الحساب أو إبطال جلسة الخادم.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await _accountManager.removeAccount(userId);
              },
              child: const Text('تأكيد الإزالة'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmSignOutAll() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل الخروج من كافة الحسابات؟'),
          content: const Text(
            'سيتم مسح جميع الحسابات المحفوظة محلياً والعودة لشاشة الدخول الرئيسية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                Navigator.of(context).pop();
                await _accountManager.removeAllAccountsFromDevice();
              },
              child: const Text('تأكيد الخروج للجميع'),
            ),
          ],
        ),
      ),
    );
  }
}
