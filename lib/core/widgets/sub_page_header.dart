import 'package:flutter/material.dart';

import 'workflow_back_button.dart';

/// ترويسة موحدة للشاشات الفرعية (SubPageHeader - Phase 3)
/// تضمن وجود زر الرجوع الذكي مع حماية المدخلات غير المحفوظة،
/// وتناسق العنوان والإجراءات في جميع الشاشات الفرعية الـ 20.
class SubPageHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool hasUnsavedChanges;
  final VoidCallback? onBack;
  final VoidCallback? onGlobalHome;
  final PreferredSizeWidget? bottom;

  const SubPageHeader({
    super.key,
    required this.title,
    this.actions,
    this.hasUnsavedChanges = false,
    this.onBack,
    this.onGlobalHome,
    this.bottom,
  });

  @override
  Size get preferredSize => Size.fromHeight(
        kToolbarHeight + (bottom?.preferredSize.height ?? 0.0),
      );

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      leading: WorkflowBackButton(
        hasUnsavedChanges: hasUnsavedChanges,
        onPressed: onBack,
      ),
      actions: [
        ...?actions,
        if (onGlobalHome != null)
          IconButton(
            tooltip: 'الرئيسية العامة',
            icon: const Icon(Icons.home_outlined, size: 20),
            onPressed: onGlobalHome,
          ),
      ],
      bottom: bottom,
    );
  }
}
