import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import 'keyboard_accessory_bar.dart';

/// حقل إدخال رقمي موحد يدعم:
/// - الأرقام العشرية أو الصحيحة
/// - تمييز القيمة الفارغة (null) عن الصفر الصريح (0) دون وضع hintText: '0'
/// - اتجاه LTR للأرقام وخط Tabular Figures وأرقام سوداء في الوضع الفاتح
/// - زر Done / ✓ على لوحة مفاتيح الهاتف
class UnifiedNumericField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool allowDecimal;
  final ValueChanged<double?>? onChanged;
  final FocusNode? focusNode;
  final VoidCallback? onDone;
  final Widget? suffix;
  final bool readOnly;

  const UnifiedNumericField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.allowDecimal = true,
    this.onChanged,
    this.focusNode,
    this.onDone,
    this.suffix,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        readOnly: readOnly,
        textAlign: TextAlign.start,
        keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
        textInputAction: TextInputAction.done,
        onEditingComplete: onDone ?? () => FocusScope.of(context).unfocus(),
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
          labelText: label,
          hintText: hint,
          suffixIcon: suffix,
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
