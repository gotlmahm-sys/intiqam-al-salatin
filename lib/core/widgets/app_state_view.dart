import 'package:flutter/material.dart';

import '../../theme.dart';

enum AppViewState { loading, empty, error, offline, ready }

/// مكون موحد لحالات الواجهة (التحميل، الفراغ، الخطأ، انقطاع الاتصال)
class AppStateView extends StatelessWidget {
  final AppViewState state;
  final String title;
  final String? message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? child;

  const AppStateView({
    super.key,
    required this.state,
    this.title = '',
    this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (state == AppViewState.ready && child != null) {
      return child!;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final muted =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    if (state == AppViewState.loading) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title.isEmpty ? 'جاري تحميل البيانات...' : title,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    final Color accent;
    final IconData resolvedIcon;
    switch (state) {
      case AppViewState.error:
        accent = AppColors.statusDanger;
        resolvedIcon = icon ?? Icons.error_outline;
      case AppViewState.offline:
        accent = AppColors.statusWarning;
        resolvedIcon = icon ?? Icons.cloud_off_outlined;
      case AppViewState.empty:
      case AppViewState.ready:
      case AppViewState.loading:
        accent = isDark ? const Color(0xFF5A9DF2) : AppColors.lightPrimary;
        resolvedIcon = icon ?? Icons.inbox_outlined;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(resolvedIcon, size: 22, color: accent),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          if (message != null && message!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// عنوان قسم مضغوط موحد (15–16px) مع إجراء اختياري صغير
class CompactSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const CompactSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// جدول مضغوط لعرض الملخصات اللحظية أو النتائج برأس مميز وفواصل أفقية وأرقام LTR
class CompactSummaryTable extends StatelessWidget {
  final List<String> headers;
  final List<List<String>> rows;
  final bool highlightLastRow;

  const CompactSummaryTable({
    super.key,
    required this.headers,
    required this.rows,
    this.highlightLastRow = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final headerBg =
        isDark ? AppColors.darkSurfaceSubtle : AppColors.lightSurfaceSubtle;
    final rowBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final altBg =
        isDark ? const Color(0xFF192231) : const Color(0xFFFAFBFD);
    final numColor =
        isDark ? AppColors.darkNumericText : AppColors.lightNumericText;
    final labelColor =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Container(
      decoration: BoxDecoration(
        color: rowBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: headerBg,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                for (var i = 0; i < headers.length; i++)
                  Expanded(
                    flex: i == 0 ? 3 : 2,
                    child: Text(
                      headers[i],
                      textAlign: i == 0 ? TextAlign.start : TextAlign.end,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: labelColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: border),
          for (var r = 0; r < rows.length; r++) ...[
            Container(
              color: (highlightLastRow && r == rows.length - 1)
                  ? (isDark
                        ? AppColors.darkSurfaceSubtle
                        : AppColors.lightPrimarySoft)
                  : (r.isOdd ? altBg : rowBg),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  for (var c = 0; c < rows[r].length; c++)
                    Expanded(
                      flex: c == 0 ? 3 : 2,
                      child: c == 0
                          ? Text(
                              rows[r][c],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: (highlightLastRow &&
                                        r == rows.length - 1)
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            )
                          : Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                rows[r][c],
                                textAlign: TextAlign.left,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: numColor,
                                ),
                              ),
                            ),
                    ),
                ],
              ),
            ),
            if (r < rows.length - 1)
              Divider(height: 1, thickness: 1, color: border),
          ],
        ],
      ),
    );
  }
}
