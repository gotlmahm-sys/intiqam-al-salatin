import 'package:flutter/material.dart';

import '../services/offline_first_war_repository.dart';

/// شارة بصرية تفاعلية تعرض الحالة الفعلية للمزامنة السحابية للحروب (WarSyncBadge)
/// تعكس الحالات الخمس الصريحة:
/// 1. محفوظ محلياً، بانتظار المزامنة (Pending Sync)
/// 2. جارٍ تنفيذ المزامنة (Syncing)
/// 3. متزامن سحابياً بعد تأكيد النجاح (Synced)
/// 4. غير متصل (Offline-First)
/// 5. فشلت المزامنة (Sync Failed / Error)
class WarSyncBadge extends StatelessWidget {
  final WarSyncStatusInfo statusInfo;
  final VoidCallback? onSyncTap;

  const WarSyncBadge({super.key, required this.statusInfo, this.onSyncTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color bg;
    Color fg;
    IconData icon;
    String label;
    String? tooltip = statusInfo.lastError;

    if (!statusInfo.isOnline || statusInfo.phase == WarSyncPhase.offline) {
      bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      fg = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF1E293B);
      icon = Icons.cloud_off_outlined;
      label = 'غير متصل (محلي فقط)';
    } else {
      switch (statusInfo.phase) {
        case WarSyncPhase.syncing:
          bg = isDark ? const Color(0xFF172554) : const Color(0xFFE8F1FE);
          fg = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
          icon = Icons.sync;
          label = 'جارٍ تنفيذ المزامنة...';
          break;
        case WarSyncPhase.synced:
          bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5);
          fg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
          icon = Icons.cloud_done_outlined;
          label = 'متزامن سحابياً';
          break;
        case WarSyncPhase.error:
          bg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2);
          fg = isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B);
          icon = Icons.sync_problem;
          label = 'فشلت المزامنة (انقر للمحاولة)';
          break;
        case WarSyncPhase.idle:
          if (statusInfo.pendingCount > 0) {
            bg = isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);
            fg = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E40AF);
            icon = Icons.cloud_upload_outlined;
            label =
                'محفوظ محلياً، بانتظار المزامنة (${statusInfo.pendingCount})';
          } else {
            bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5);
            fg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
            icon = Icons.cloud_done_outlined;
            label = 'متزامن سحابياً';
          }
          break;
        case WarSyncPhase.offline:
          bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
          fg = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF1E293B);
          icon = Icons.cloud_off_outlined;
          label = 'غير متصل';
          break;
      }
    }

    Widget content = Container(
      key: const Key('war_sync_status_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.5), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (statusInfo.phase == WarSyncPhase.syncing)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          else
            Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    if (tooltip != null && tooltip.isNotEmpty) {
      content = Tooltip(message: tooltip, child: content);
    }

    if (onSyncTap != null && statusInfo.phase != WarSyncPhase.syncing) {
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onSyncTap,
        child: content,
      );
    }

    return content;
  }
}
