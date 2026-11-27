import 'package:flutter/material.dart';

import '../../kingdom/widgets/kingdom_selector_widget.dart';
import 'app_logout_dialog.dart';
import 'cloud_sync_status_badge.dart';

/// الشريط العلوي القياسي الموحد لمنصة «انتقام السلاطين»
///
/// يُحقق المتطلبات الإلزامية للمرحلة الأولى:
/// 1. الرجوع إلى الخطوة السابقة [onBackStep].
/// 2. العودة إلى الصفحة الرئيسية للقسم الحالي [onSectionHome].
/// 3. العودة إلى الرئيسية العامة [onGlobalHome].
/// 4. تسجيل الخروج الآمن [showLogout] عبر [AppLogoutButton].
/// 5. دعم كامل لـ RTL و Mobile-First وتغيير السمة (فاتح/داكن) ودعم علامات التبويب [bottom].
class PlatformTopHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Widget? customTitleWidget;
  final VoidCallback? onBackStep;
  final VoidCallback? onSectionHome;
  final VoidCallback? onGlobalHome;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;
  final List<Widget>? extraActions;
  final bool showKingdomSelector;
  final bool showSyncBadge;
  final bool showLogout;
  final bool isCenterTitle;
  final Key? logoutButtonKey;
  final PreferredSizeWidget? bottom;

  const PlatformTopHeader({
    super.key,
    required this.title,
    this.customTitleWidget,
    this.onBackStep,
    this.onSectionHome,
    this.onGlobalHome,
    this.onToggleTheme,
    this.isDarkMode = true,
    this.extraActions,
    this.showKingdomSelector = true,
    this.showSyncBadge = false,
    this.showLogout = true,
    this.isCenterTitle = false,
    this.logoutButtonKey,
    this.bottom,
  });

  @override
  Size get preferredSize => Size.fromHeight(
        kToolbarHeight + (bottom?.preferredSize.height ?? 0.0),
      );

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final hasBackStep = onBackStep != null || canPop;

    final leadingButtons = <Widget>[
      if (hasBackStep)
        IconButton(
          key: const Key('platform_back_step_btn'),
          tooltip: 'الرجوع للخطوة السابقة',
          icon: const BackButtonIcon(),
          onPressed: () {
            if (onBackStep != null) {
              onBackStep!();
            } else if (canPop) {
              Navigator.of(context).maybePop();
            }
          },
        ),
      if (onSectionHome != null)
        IconButton(
          key: const Key('platform_section_home_btn'),
          tooltip: 'بداية القسم الحالي',
          icon: const Icon(Icons.restart_alt_rounded, size: 20),
          onPressed: onSectionHome,
        ),
      if (onGlobalHome != null)
        IconButton(
          key: const Key('platform_global_home_btn'),
          tooltip: 'الرئيسية العامة',
          icon: const Icon(Icons.home_outlined, size: 20),
          onPressed: onGlobalHome,
        ),
    ];

    return AppBar(
      title: customTitleWidget ??
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
      centerTitle: isCenterTitle,
      leading: leadingButtons.isNotEmpty
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: leadingButtons,
            )
          : null,
      leadingWidth: leadingButtons.isNotEmpty
          ? (leadingButtons.length * 48.0 + 8.0)
          : null,
      bottom: bottom,
      actions: [
        if (showSyncBadge) ...[
          const CloudSyncStatusBadge(compact: true),
          const SizedBox(width: 4),
        ],
        if (showKingdomSelector) ...[
          const KingdomSelectorWidget(),
          const SizedBox(width: 4),
        ],
        ...?extraActions,
        if (onToggleTheme != null)
          IconButton(
            tooltip: isDarkMode ? 'التبديل إلى الوضع الفاتح' : 'التبديل إلى الوضع الداكن',
            icon: Icon(
              isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
            ),
            onPressed: onToggleTheme,
          ),
        if (showLogout)
          AppLogoutButton(
            buttonKey: logoutButtonKey ?? const Key('platform_top_logout_btn'),
          ),
        const SizedBox(width: 6),
      ],
    );
  }
}
