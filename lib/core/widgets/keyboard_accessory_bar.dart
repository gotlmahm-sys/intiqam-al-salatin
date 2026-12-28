import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';

/// شريط أدوات علوي للوحة المفاتيح (السابق / التالي / مسح / تم مع علامة صح) متوافق مع RTL و LTR
class KeyboardAccessoryBar extends StatelessWidget {
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onClear;
  final VoidCallback onDone;
  final String doneLabel;
  final String previousLabel;
  final String nextLabel;
  final String clearLabel;

  const KeyboardAccessoryBar({
    super.key,
    this.onPrevious,
    this.onNext,
    this.onClear,
    required this.onDone,
    this.doneLabel = 'تم',
    this.previousLabel = 'السابق',
    this.nextLabel = 'التالي',
    this.clearLabel = 'مسح',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xFF1F2937) : const Color(0xFFF1F5F9),
      elevation: 3,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.6)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onPrevious != null)
                      _AccessoryButton(
                        key: const Key('keyboard_accessory_prev_btn'),
                        onPressed: onPrevious!,
                        icon: Icons.keyboard_arrow_up,
                        label: previousLabel,
                      ),
                    if (onNext != null)
                      _AccessoryButton(
                        key: const Key('keyboard_accessory_next_btn'),
                        onPressed: onNext!,
                        icon: Icons.keyboard_arrow_down,
                        label: nextLabel,
                      ),
                    if (onClear != null)
                      _AccessoryButton(
                        key: const Key('keyboard_accessory_clear_btn'),
                        onPressed: onClear!,
                        icon: Icons.backspace_outlined,
                        label: clearLabel,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 64),
              child: FilledButton.icon(
                key: const Key('keyboard_accessory_done_btn'),
                onPressed: onDone,
                icon: const Icon(Icons.check, size: 18),
                label: Text(
                  doneLabel,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccessoryButton extends StatelessWidget {
  final VoidCallback onPressed;
  final IconData icon;
  final String label;

  const _AccessoryButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
      child: TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 12)),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

/// منسق إدخال رقمي يدعم الأرقام العربية، فاصل الآلاف للجزء الصحيح، والفاصلة العشرية الاختيارية
/// مع الحفاظ على موضع المؤشر أثناء الكتابة.
class SingleDecimalTextInputFormatter extends TextInputFormatter {
  final bool allowDecimal;
  final bool formatThousands;

  SingleDecimalTextInputFormatter({
    this.allowDecimal = true,
    this.formatThousands = true,
  });

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) {
      return newValue.copyWith(text: '');
    }

    // تطبيع الأرقام العربية/الهندية والفاصلة العشرية العربية (٫) وإزالة فواصل الآلاف القديمة
    var normalized = raw.replaceAll('٫', '.');
    DecimalInputParser._arabicDigits.forEach(
      (ar, en) => normalized = normalized.replaceAll(ar, en),
    );
    if (formatThousands) {
      normalized = normalized.replaceAll(',', '');
    } else {
      normalized = normalized.replaceAll(',', '.');
    }

    final pattern = allowDecimal ? r'^\d*\.?\d*$' : r'^\d*$';
    if (!RegExp(pattern).hasMatch(normalized)) {
      return oldValue;
    }

    if (!formatThousands) {
      final offset = newValue.selection.baseOffset.clamp(0, normalized.length);
      return TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: offset),
      );
    }

    // حساب عدد الخانات الرقمية (والنقطة) قبل المؤشر في النص الجديد غير المنسق
    final rawCursor = newValue.selection.baseOffset.clamp(0, raw.length);
    var nonCommaBeforeCursor = 0;
    for (var i = 0; i < rawCursor; i++) {
      if (raw[i] != ',') {
        nonCommaBeforeCursor++;
      }
    }

    final dotIndex = normalized.indexOf('.');
    final intPart = dotIndex >= 0 ? normalized.substring(0, dotIndex) : normalized;
    final fracPart = dotIndex >= 0 ? normalized.substring(dotIndex) : '';
    final formattedInt = _insertThousandsCommas(intPart);
    final formatted = '$formattedInt$fracPart';

    var targetCursor = 0;
    var seenNonComma = 0;
    while (targetCursor < formatted.length &&
        seenNonComma < nonCommaBeforeCursor) {
      if (formatted[targetCursor] != ',') {
        seenNonComma++;
      }
      targetCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: targetCursor.clamp(0, formatted.length),
      ),
    );
  }

  static String _insertThousandsCommas(String digits) {
    if (digits.length <= 3) return digits;
    final buf = StringBuffer();
    var count = 0;
    for (var i = digits.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) {
        buf.write(',');
      }
      buf.write(digits[i]);
      count++;
    }
    return buf.toString().split('').reversed.join();
  }
}

/// محلل الأرقام العشرية مع دعم الفاصلة العربية (٫) والأرقام الهندية وفواصل الآلاف ومنع التصفير الصامت
class DecimalInputParser {
  DecimalInputParser._();

  static const _arabicDigits = <String, String>{
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
  };

  static String normalize(String raw) {
    var out = raw.trim().replaceAll('٫', '.');
    _arabicDigits.forEach((ar, en) => out = out.replaceAll(ar, en));
    // إذا كانت الفاصلة مستخدمة كفاصل آلاف (مثل 1,000 أو 1,250,000.50) تُزال
    if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(out)) {
      out = out.replaceAll(',', '');
    } else {
      out = out.replaceAll(',', '.');
    }
    return out;
  }

  /// تنسيق رقم للعرض بفاصل آلاف مع الحفاظ على الكسور دون تقريب قسري
  static String formatWithSeparators(num value, {int maxDecimals = 2}) {
    final isNegative = value < 0;
    final absVal = value.abs();
    final rawStr = absVal == absVal.roundToDouble()
        ? absVal.round().toString()
        : absVal
            .toStringAsFixed(maxDecimals)
            .replaceFirst(RegExp(r'\.?0+$'), '');
    final parts = rawStr.split('.');
    final formattedInt = SingleDecimalTextInputFormatter._insertThousandsCommas(
      parts[0],
    );
    final result = parts.length > 1 ? '$formattedInt.${parts[1]}' : formattedInt;
    return isNegative ? '-$result' : result;
  }

  /// يعيد null إذا كان الإدخال فارغاً أو يحتوي على أكثر من فاصلة عشرية أو رموز غير صالحة
  static double? parse(String raw) {
    final norm = normalize(raw);
    if (norm.isEmpty || norm == '.') return null;
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(norm)) return null;
    return double.tryParse(norm);
  }

  static int? tryApplyDecimalMultiplier(String rawInput, double multiplier) {
    final val = parse(rawInput);
    if (val == null) return null;
    return (val * multiplier).round();
  }

  static int applyDecimalMultiplier(String rawInput, double multiplier) {
    return tryApplyDecimalMultiplier(rawInput, multiplier) ?? 0;
  }
}

/// بيانات حقل مسجل داخل نطاق لوحة المفاتيح الموحد
class KeyboardFieldEntry {
  final FocusNode focusNode;
  final TextEditingController controller;
  final VoidCallback? onCleared;

  const KeyboardFieldEntry({
    required this.focusNode,
    required this.controller,
    this.onCleared,
  });
}

/// نطاق موحد يعرض KeyboardAccessoryBar تلقائياً عند التركيز على أي حقل مسجل
class KeyboardAwareFormScope extends StatefulWidget {
  final List<KeyboardFieldEntry> fields;
  final Widget child;
  final VoidCallback? onDoneCallback;

  const KeyboardAwareFormScope({
    super.key,
    required this.fields,
    required this.child,
    this.onDoneCallback,
  });

  @override
  State<KeyboardAwareFormScope> createState() => _KeyboardAwareFormScopeState();
}

class _KeyboardAwareFormScopeState extends State<KeyboardAwareFormScope> {
  int _focusedIndex = -1;

  @override
  void initState() {
    super.initState();
    _attachListeners(widget.fields);
  }

  @override
  void didUpdateWidget(covariant KeyboardAwareFormScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fields != widget.fields) {
      _detachListeners(oldWidget.fields);
      _attachListeners(widget.fields);
      _recomputeFocus();
    }
  }

  @override
  void dispose() {
    _detachListeners(widget.fields);
    super.dispose();
  }

  void _attachListeners(List<KeyboardFieldEntry> list) {
    for (final entry in list) {
      entry.focusNode.addListener(_recomputeFocus);
    }
  }

  void _detachListeners(List<KeyboardFieldEntry> list) {
    for (final entry in list) {
      entry.focusNode.removeListener(_recomputeFocus);
    }
  }

  void _recomputeFocus() {
    if (!mounted) return;
    final idx = widget.fields.indexWhere((f) => f.focusNode.hasFocus);
    if (idx != _focusedIndex) {
      setState(() => _focusedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasFocused =
        _focusedIndex >= 0 && _focusedIndex < widget.fields.length;
    if (!hasFocused) {
      return widget.child;
    }

    final currentEntry = widget.fields[_focusedIndex];
    final canPrev = _focusedIndex > 0;
    final canNext = _focusedIndex < widget.fields.length - 1;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Stack(
      children: [
        widget.child,
        Positioned(
          left: 0,
          right: 0,
          bottom: bottomInset,
          child: SafeArea(
            top: false,
            child: KeyboardAccessoryBar(
              onPrevious: canPrev
                  ? () => widget.fields[_focusedIndex - 1].focusNode
                      .requestFocus()
                  : null,
              onNext: canNext
                  ? () => widget.fields[_focusedIndex + 1].focusNode
                      .requestFocus()
                  : null,
              onClear: () {
                currentEntry.controller.clear();
                currentEntry.onCleared?.call();
              },
              onDone: () {
                currentEntry.focusNode.unfocus();
                FocusScope.of(context).unfocus();
                SystemChannels.textInput.invokeMethod('TextInput.hide');
                widget.onDoneCallback?.call();
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// حقل إدخال عشري موحد يدعم (.) و (٫) ويرفض الإدخالات الخاطئة برسالة واضحة دون تصفير القيمة
class UnifiedDecimalField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? labelText;
  final String? hintText;
  final String? helperText;
  final bool allowDecimal;
  final bool formatThousands;
  final ValueChanged<double?>? onValidChanged;
  final bool isDense;
  final Widget? suffixIcon;

  const UnifiedDecimalField({
    super.key,
    required this.controller,
    this.focusNode,
    this.labelText,
    this.hintText,
    this.helperText,
    this.allowDecimal = true,
    this.formatThousands = true,
    this.onValidChanged,
    this.isDense = true,
    this.suffixIcon,
  });

  @override
  State<UnifiedDecimalField> createState() => _UnifiedDecimalFieldState();
}

class _UnifiedDecimalFieldState extends State<UnifiedDecimalField> {
  String? _errorText;

  void _handleChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (_errorText != null) setState(() => _errorText = null);
      widget.onValidChanged?.call(null);
      return;
    }

    final norm = DecimalInputParser.normalize(trimmed);
    if (!widget.allowDecimal && norm.contains('.')) {
      setState(() => _errorText = 'يرجى إدخال رقم صحيح بدون فاصلة عشرية');
      return;
    }

    final parsed = DecimalInputParser.parse(trimmed);
    if (parsed == null) {
      setState(() => _errorText = 'أدخل قيمة رقمية صحيحة (مثال: 1.5 أو 5٫5)');
      return;
    }

    if (_errorText != null) setState(() => _errorText = null);
    widget.onValidChanged?.call(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // منع عرض '0' كـ hintText افتراضي لعدم الخلط بين الحقل الفارغ والصفر
    final effectiveHint = widget.hintText == '0' ? null : widget.hintText;

    return TextFormField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.start,
      keyboardType: TextInputType.numberWithOptions(decimal: widget.allowDecimal),
      inputFormatters: [
        SingleDecimalTextInputFormatter(
          allowDecimal: widget.allowDecimal,
          formatThousands: widget.formatThousands,
        ),
      ],
      onChanged: _handleChanged,textInputAction:TextInputAction.done,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.normal,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: isDark ? AppColors.darkNumericText : AppColors.lightNumericText,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: isDark
            ? AppColors.darkSurfaceSubtle
            : AppColors.lightSurfaceSubtle,
        isDense: widget.isDense,
        labelText: widget.labelText,
        hintText: effectiveHint,
        helperText: _errorText == null ? widget.helperText : null,
        errorText: _errorText,
        suffixIcon: widget.suffixIcon,
        constraints: const BoxConstraints(minHeight: 44),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1.0,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1.0,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: isDark
                ? const Color(0xFF5A9DF2)
                : AppColors.lightPrimaryActive,
            width: 1.6,
          ),
        ),
      ),
    );
  }
}
