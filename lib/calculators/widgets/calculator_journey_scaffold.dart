import 'package:flutter/material.dart';

import '../../core/widgets/app_state_view.dart';
import '../../theme.dart';

/// هيكل موحد لرحلة الحاسبات التكتيكية (6 مراحل واضحة في شاشة واحدة مضغوطة):
/// 1. تحديد الهدف / الوضع
/// 2. مصدر البيانات (مستقل أو مرتبط بمخزون اللاعب - قراءة فقط)
/// 3. اختيار المعدل أو الخصم
/// 4. مدخلات الحساب
/// 5. ملخص النتائج الجدولي (أرقام بالأسود الداكن + تمييز العجز/المتبقي)
/// 6. حفظ النتيجة في السجل أو الاعتماد الاختياري الصريح
class CalculatorJourneySection extends StatelessWidget {
  final int stepNumber;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;

  const CalculatorJourneySection({
    super.key,
    required this.stepNumber,
    required this.title,
    this.subtitle,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final muted =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceSubtle
                      : AppColors.lightPrimarySoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '$stepNumber',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFF5A9DF2)
                          : AppColors.lightPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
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
          const Divider(height: 14),
          child,
        ],
      ),
    );
  }
}

/// جدول موحد لعرض نتائج الحاسبات (التكلفة، المتاح، العجز، المتبقي) بأرقام داكنة واضحة
class CalculatorResultTable extends StatelessWidget {
  final List<String> headers;
  final List<List<String>> rows;
  final String? statusBanner;
  final bool isSuccess;

  const CalculatorResultTable({
    super.key,
    required this.headers,
    required this.rows,
    this.statusBanner,
    this.isSuccess = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (statusBanner != null && statusBanner!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isSuccess
                  ? AppColorsExtension.light.successSoft
                  : AppColorsExtension.light.dangerSoft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSuccess
                    ? AppColors.statusSuccess.withValues(alpha: 0.4)
                    : AppColors.statusDanger.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              statusBanner!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSuccess
                    ? AppColors.statusSuccess
                    : AppColors.statusDanger,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        CompactSummaryTable(headers: headers, rows: rows),
      ],
    );
  }
}
