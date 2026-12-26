import 'package:flutter/material.dart';

import '../../theme.dart';

/// زر رجوع موحد وذكي لمسارات العمل (Standardized Workflow Back Button)
///
/// يضمن:
/// 1. احترام اتجاه القراءة والكتابة RTL تلقائياً عبر [BackButtonIcon].
/// 2. فحص إمكانية الرجوع الفعلي (Navigator.canPop): إن وجد مسار سابق عاد إليه بدقة.
/// 3. في حال عدم وجود مسار سابق (فتح مباشر للشاشة)، ينفذ إجراء العودة للبديل [fallbackDestination] دون شاشة فارغة أو حلقة تنقل.
/// 4. دعم فحص المدخلات غير المحفوظة وحمايتها من الفقد غير المقصود مع تنبيه المستخدم.
class WorkflowBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool hasUnsavedChanges;
  final String unsavedChangesMessage;
  final Widget? fallbackDestination;
  final Key? buttonKey;

  const WorkflowBackButton({
    super.key,
    this.onPressed,
    this.hasUnsavedChanges = false,
    this.unsavedChangesMessage = 'لديك تعديلات أو مدخلات غير محفوظة في هذه الصفحة. هل تريد بالتأكيد الرجوع وإلغاء التعديلات؟',
    this.fallbackDestination,
    this.buttonKey,
  });

  Future<void> _handleBack(BuildContext context) async {
    if (hasUnsavedChanges) {
      final shouldLeave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.statusWarning),
              SizedBox(width: 8),
              Text('تنبيه: مدخلات غير محفوظة'),
            ],
          ),
          content: Text(unsavedChangesMessage),
          actions: [
            TextButton(
              key: const Key('stay_on_page_btn'),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('البقاء في الصفحة'),
            ),
            ElevatedButton(
              key: const Key('discard_and_leave_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: const Text('الرجوع والتجاهل'),
            ),
          ],
        ),
      );
      if (shouldLeave != true) return;
      if (!context.mounted) return;
    }

    if (onPressed != null) {
      onPressed!();
      return;
    }

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (fallbackDestination != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => fallbackDestination!),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    // إذا لم يكن هناك مسار سابق ولا يوجد بديل ولا دالة مخصصة، نخفي الزر لتفادي إرباك الواجهة
    if (!canPop && fallbackDestination == null && onPressed == null) {
      return const SizedBox.shrink();
    }

    return IconButton(
      key: buttonKey ?? const Key('workflow_back_btn'),
      icon: const BackButtonIcon(),
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => _handleBack(context),
    );
  }
}

/// غلاف حماية الخروج لمنع فقد المدخلات عبر زر الرجوع في النظام أو الإيماءات (System Back / Swipe)
class WorkflowPopScope extends StatelessWidget {
  final Widget child;
  final bool hasUnsavedChanges;
  final String unsavedChangesMessage;
  final VoidCallback? onPopConfirmed;

  const WorkflowPopScope({
    super.key,
    required this.child,
    this.hasUnsavedChanges = false,
    this.unsavedChangesMessage = 'لديك تعديلات أو مدخلات غير محفوظة في هذه الصفحة. هل تريد بالتأكيد الرجوع وإلغاء التعديلات؟',
    this.onPopConfirmed,
  });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldLeave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.statusWarning),
                SizedBox(width: 8),
                Text('تنبيه: مدخلات غير محفوظة'),
              ],
            ),
            content: Text(unsavedChangesMessage),
            actions: [
              TextButton(
                key: const Key('stay_on_page_btn'),
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('البقاء في الصفحة'),
              ),
              ElevatedButton(
                key: const Key('discard_and_leave_btn'),
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                child: const Text('الرجوع والتجاهل'),
              ),
            ],
          ),
        );

        if (shouldLeave == true && context.mounted) {
          if (onPopConfirmed != null) {
            onPopConfirmed!();
          } else if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        }
      },
      child: child,
    );
  }
}
