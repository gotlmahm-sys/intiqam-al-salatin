import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import 'keyboard_accessory_bar.dart';
import 'unified_arabic_number.dart';

/// حقل إدخال رقمي موحد يدعم:
/// - الأرقام العشرية أو الصحيحة
/// - تمييز القيمة الفارغة (null) عن الصفر الصريح (0) دون وضع hintText: '0'
/// - اتجاه LTR للأرقام وخط Tabular Figures وأرقام سوداء في الوضع الفاتح
/// - زر التالي / تم ✓ على لوحة مفاتيح الهاتف
/// - إمكانية عرض الوحدة العربية (#476DA8) داخل الحقل يميناً والرقم يساراً
class UnifiedNumericField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? unitLabel;
  final bool allowDecimal;
  final bool compact;
  final ValueChanged<double?>? onChanged;
  final FocusNode? focusNode;
  final VoidCallback? onNext;
  final VoidCallback? onDone;
  final Widget? suffix;
  final bool readOnly;

  const UnifiedNumericField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.unitLabel,
    this.allowDecimal = true,
    this.compact = false,
    this.onChanged,
    this.focusNode,
    this.onNext,
    this.onDone,
    this.suffix,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unitColor = isDark
        ? ArabicNumberFormatter.unitColorDark
        : ArabicNumberFormatter.unitColorLight;

    final effectiveSuffix = suffix ??
        (unitLabel != null && unitLabel!.isNotEmpty
            ? Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      unitLabel!,
                      style: TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: unitColor,
                      ),
                    ),
                  ],
                ),
              )
            : null);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        readOnly: readOnly,
        textAlign: TextAlign.start,
        keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
        textInputAction:
            onNext != null ? TextInputAction.next : TextInputAction.done,
        onEditingComplete: onNext ??
            onDone ??
            () => FocusScope.of(context).unfocus(),
        style: AppTheme.numericStyle(context, fontSize: 14),
        inputFormatters: [
          if (allowDecimal)
            SingleDecimalTextInputFormatter()
          else
            FilteringTextInputFormatter.digitsOnly,
        ],
        onChanged: (val) {
          if (onChanged == null) return;
          final trimmed = val.trim();
          if (trimmed.isEmpty) {
            onChanged!(null);
            return;
          }
          onChanged!(DecimalInputParser.parse(trimmed));
        },
        decoration: InputDecoration(
          labelText: label.isEmpty ? null : label,
          hintText: hint,
          suffixIcon: effectiveSuffix,
          suffixIconConstraints: compact
              ? const BoxConstraints(minHeight: 32, maxHeight: 32)
              : null,
          constraints: compact
              ? const BoxConstraints(minHeight: 32, maxHeight: 36)
              : null,
          contentPadding: compact
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : null,
          isDense: true,
        ),
      ),
    );
  }
}

/// حقل نصي موحد مضغوط
class UnifiedTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextDirection? textDirection;
  final ValueChanged<String>? onChanged;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final bool readOnly;

  const UnifiedTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.textDirection,
    this.onChanged,
    this.prefixIcon,
    this.suffixIcon,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: controller,
      readOnly: readOnly,
      textInputAction: TextInputAction.done,
      onEditingComplete: () => FocusScope.of(context).unfocus(),
      onChanged: onChanged,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        isDense: true,
      ),
    );
    if (textDirection != null) {
      return Directionality(textDirection: textDirection!, child: field);
    }
    return field;
  }
}

/// قائمة منسدلة موحدة مضغوطة
class UnifiedDropdownField<T> extends StatelessWidget {
  final T? value;
  final String label;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const UnifiedDropdownField({
    super.key,
    required this.value,
    required this.label,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      items: items,
      onChanged: onChanged,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
      ),
      style: TextStyle(
        fontSize: 13,
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkTextPrimary
            : AppColors.lightTextPrimary,
      ),
    );
  }
}

/// زر موحد أساسي أو ثانوي بارتفاع لمس مريح (>= 44px)
enum UnifiedButtonVariant { primary, secondary, danger }

class UnifiedActionButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final UnifiedButtonVariant variant;
  final bool isLoading;

  const UnifiedActionButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = UnifiedButtonVariant.primary,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = isLoading
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          );

    if (variant == UnifiedButtonVariant.secondary) {
      return OutlinedButton(
        onPressed: isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
        ),
        child: child,
      );
    }

    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(44, 44),
        backgroundColor: variant == UnifiedButtonVariant.danger
            ? AppColors.statusDanger
            : AppColors.lightPrimary,
        foregroundColor: Colors.white,
      ),
      child: child,
    );
  }
}

/// نافذة تأكيد موحدة للعمليات الحساسة أو الحذف
class UnifiedConfirmDialog {
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'تأكيد',
    String cancelLabel = 'إلغاء',
    bool isDangerous = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(message, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isDangerous
                  ? AppColors.statusDanger
                  : AppColors.lightPrimary,
              foregroundColor: Colors.white,
            ),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

/// زر حفظ وتأكيد موحد باللون الأزرق الملكي عبر كافة واجهات اللاعب
class UnifiedSaveConfirmButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool fullWidth;

  const UnifiedSaveConfirmButton({
    super.key,
    this.label = 'حفظ',
    this.icon = Icons.check_rounded,
    this.onPressed,
    this.isLoading = false,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark
        ? AppColors.confirmGreenDark
        : AppColors.confirmGreen;
    final btn = ElevatedButton.icon(
      onPressed: isLoading ? null : onPressed,
      icon: isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(icon, size: 17),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: bgColor,
        foregroundColor: Colors.white,
        disabledBackgroundColor: bgColor.withValues(alpha: 0.45),
        disabledForegroundColor: Colors.white70,
        elevation: 0,
        minimumSize: const Size(96, 40),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );

    if (fullWidth) {
      return SizedBox(width: double.infinity, child: btn);
    }
    return Center(child: btn);
  }
}

/// شريط الإجراءات المشترك أسفل أقسام اللاعب (ترتيب المملكة / الإحصائيات / المشاركة والصلاحيات)
class UnifiedSectionActionsBar extends StatelessWidget {
  final VoidCallback onRanking;
  final VoidCallback onStats;
  final VoidCallback onSharing;
  final String rankingLabel;
  final String statsLabel;
  final String sharingLabel;

  const UnifiedSectionActionsBar({
    super.key,
    required this.onRanking,
    required this.onStats,
    required this.onSharing,
    this.rankingLabel = 'ترتيب المملكة',
    this.statsLabel = 'الإحصائيات',
    this.sharingLabel = 'المشاركة والصلاحيات',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor =
        isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final primaryColor =
        isDark ? const Color(0xFF5A9DF2) : AppColors.lightPrimary;
    final textColor =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onRanking,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                side: BorderSide(color: borderColor),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.leaderboard_outlined, size: 14, color: primaryColor),
                    const SizedBox(width: 3),
                    Text(
                      rankingLabel,
                      maxLines: 1,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: OutlinedButton(
              onPressed: onStats,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                side: BorderSide(color: borderColor),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.analytics_outlined, size: 14, color: primaryColor),
                    const SizedBox(width: 3),
                    Text(
                      statsLabel,
                      maxLines: 1,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: OutlinedButton(
              onPressed: onSharing,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                backgroundColor: isDark
                    ? const Color(0xFF1A2D4A)
                    : AppColors.lightPrimarySoft.withValues(alpha: 0.55),
                side: BorderSide(color: primaryColor, width: 1.4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.share_outlined, size: 14, color: primaryColor),
                    const SizedBox(width: 3),
                    Text(
                      sharingLabel,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// نافذة اختيار سفلية مناسبة للهاتف للفئات ذات الخيارات المحدودة
class UnifiedBottomSheetPicker {
  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required List<({T value, String label, String? subtitle})> options,
    T? selectedValue,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.65,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final opt = options[idx];
                      final isSelected = opt.value == selectedValue;
                      return ListTile(
                        title: Text(
                          opt.label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? AppColors.lightPrimary
                                : null,
                          ),
                        ),
                        subtitle: opt.subtitle != null
                            ? Text(opt.subtitle!, style: const TextStyle(fontSize: 12))
                            : null,
                        trailing: isSelected
                            ? const Icon(Icons.check_rounded, color: AppColors.lightPrimary)
                            : null,
                        onTap: () => Navigator.of(ctx).pop(opt.value),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
