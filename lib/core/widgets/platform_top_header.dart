import 'dart:async';
import 'package:flutter/material.dart';

import '../../kingdom/widgets/kingdom_selector_widget.dart';
import '../../theme.dart';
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

    final isPhone = MediaQuery.sizeOf(context).width < 600;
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
      if (onGlobalHome != null && (!isPhone || !hasBackStep))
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
      titleSpacing: 8,
      bottom: bottom,
      actions: [
        Builder(
          builder: (ctx) {
            final screenWidth = MediaQuery.sizeOf(ctx).width;
            final isCompact = screenWidth < 600;
            final hasMoreMenu = onToggleTheme != null || onSectionHome != null;

            final scrollableActions = <Widget>[
              if (screenWidth >= 480) ...[
                const GmtClockBadge(),
                const SizedBox(width: 4),
              ],
              if (showSyncBadge && screenWidth >= 900) ...[
                const CloudSyncStatusBadge(compact: true),
                const SizedBox(width: 4),
              ],
              if (showKingdomSelector) ...[
                KingdomSelectorWidget(isCompact: isCompact),
                const SizedBox(width: 4),
              ],
              if (isCompact && extraActions != null) ...extraActions!,
            ];

            final pinnedTrailing = <Widget>[
              if (!isCompact && extraActions != null) ...extraActions!,
              if (hasMoreMenu)
                PopupMenuButton<String>(
                  key: const Key('platform_header_more_btn'),
                  tooltip: 'المزيد',
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (value) {
                    if (value == 'theme') {
                      onToggleTheme?.call();
                    } else if (value == 'section_home') {
                      onSectionHome?.call();
                    }
                  },
                  itemBuilder: (_) => [
                    if (onToggleTheme != null)
                      PopupMenuItem<String>(
                        value: 'theme',
                        child: Row(
                          children: [
                            Icon(
                              isDarkMode
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                isDarkMode
                                    ? 'التبديل إلى الوضع الفاتح'
                                    : 'التبديل إلى الوضع الداكن',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (onSectionHome != null)
                      const PopupMenuItem<String>(
                        value: 'section_home',
                        child: Row(
                          children: [
                            Icon(Icons.restart_alt_rounded, size: 18),
                            SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'بداية القسم الحالي',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              if (showLogout)
                AppLogoutButton(
                  buttonKey:
                      logoutButtonKey ?? const Key('platform_top_logout_btn'),
                ),
              const SizedBox(width: 6),
            ];

            final maxActionsWidth = screenWidth < 520
                ? (screenWidth * 0.56).toDouble()
                : (screenWidth < 960 ? screenWidth * 0.60 : screenWidth * 0.68);
            return ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxActionsWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: scrollableActions,
                      ),
                    ),
                  ),
                  ...pinnedTrailing,
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// ساعة GMT ثابتة وواضحة في الشريط العلوي لجميع المستخدمين
class GmtClockBadge extends StatefulWidget {
  const GmtClockBadge({super.key});

  @override
  State<GmtClockBadge> createState() => _GmtClockBadgeState();
}

class _GmtClockBadgeState extends State<GmtClockBadge> {
  Timer? _timer;
  DateTime _nowUtc = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() => _nowUtc = DateTime.now().toUtc());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = _nowUtc.hour.toString().padLeft(2, '0');
    final mm = _nowUtc.minute.toString().padLeft(2, '0');
    final appColors = context.appColors;
    return Container(
      key: const Key('header_gmt_clock'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: appColors.primarySoft,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: appColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        'GMT $hh:$mm',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: appColors.textPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
