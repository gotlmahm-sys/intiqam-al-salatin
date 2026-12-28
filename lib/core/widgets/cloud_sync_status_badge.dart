import 'package:flutter/material.dart';

import '../config/demo_mode_config.dart';
import '../config/supabase_config.dart';
import '../services/supabase_auth_service.dart';
import '../../theme.dart';

/// مؤشر مرئي لحالة الاتصال بالسحابة ومزامنة الحساب
class CloudSyncStatusBadge extends StatelessWidget {
  final bool compact;

  const CloudSyncStatusBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UserSessionState>(
      valueListenable: SupabaseAuthService.instance.sessionNotifier,
      builder: (context, session, _) {
        final isDemoMode = DemoModeConfig.isEnabled;
        final isConfigured = SupabaseConfig.isConfigured;
        final isAvailable = SupabaseAuthService.instance.isAvailable;
        final isAuthenticated = session.isAuthenticated;

        Color badgeColor;
        IconData badgeIcon;
        String statusLabel;
        String detailedDescription;

        if (isDemoMode) {
          badgeColor = AppColors.lightPrimary;
          badgeIcon = Icons.science_outlined;
          statusLabel = 'وضع المعاينة المحلية';
          detailedDescription =
              'وضع المعاينة المحلية نشط: البيانات تجريبية ومحلية فقط، والاتصال الفعلي بـ Supabase معطل تماماً.';
        } else if (isConfigured && isAvailable) {
          if (isAuthenticated) {
            badgeColor = AppColors.statusSuccess;
            badgeIcon = Icons.cloud_done_outlined;
            statusLabel = 'سحابي متصل';
            detailedDescription =
                'متصل بمشروع Supabase (${SupabaseConfig.projectId}) بنجاح. الحساب والبيانات متزامنة مع السحابة.';
          } else {
            badgeColor = Colors.blueAccent;
            badgeIcon = Icons.cloud_queue_outlined;
            statusLabel = 'السحابة جاهزة';
            detailedDescription =
                'مشروع Supabase (${SupabaseConfig.projectId}) نشط وجاهز لتسجيل الدخول والمزامنة.';
          }
        } else {
          badgeColor = Colors.orange.shade700;
          badgeIcon = Icons.cloud_off_outlined;
          statusLabel = 'وضع محلي';
          detailedDescription = 'التطبيق يعمل في وضع التخزين المحلي دون اتصال سحابي نشط. البيانات مخزنة على هذا الجهاز.';
        }

        if (compact) {
          return Tooltip(
            message: '$statusLabel: $detailedDescription',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: badgeColor.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(badgeIcon, size: 14, color: badgeColor),
                  const SizedBox(width: 4),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: badgeColor,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return InkWell(
          onTap: () {
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Row(
                  children: [
                    Icon(badgeIcon, color: badgeColor),
                    const SizedBox(width: 8),
                    Text(statusLabel, style: const TextStyle(fontSize: 14)),
                  ],
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detailedDescription,
                      style: const TextStyle(fontSize: 12, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'المشروع المستهدف: ${SupabaseConfig.projectId}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                    Text(
                      'العنوان: ${SupabaseConfig.projectUrl}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('حسناً'),
                  ),
                ],
              ),
            );
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(badgeIcon, size: 16, color: badgeColor),
                const SizedBox(width: 6),
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
