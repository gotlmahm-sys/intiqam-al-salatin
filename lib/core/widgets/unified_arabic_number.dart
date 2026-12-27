import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import 'keyboard_accessory_bar.dart';

/// وحدات الكميات العربية المعتمدة (بدون K/M/B)
enum ArabicQuantityUnit {
  one(1, '×1'),
  thousand(1000, 'ألف'),
  million(1000000, 'مليون'),
  billion(1000000000, 'مليار');

  final int factor;
  final String label;
  const ArabicQuantityUnit(this.factor, this.label);
}

/// منسّق الأرقام العربية والوحدات مع الحفاظ على الدقة الداخلية وتمييز Null عن الصفر
class ArabicNumberFormatter {
  ArabicNumberFormatter._();

  static const Color unitColorLight = Color(0xFF476DA8);
  static const Color unitColorDark = Color(0xFF7CA5E8);

  /// اختيار أفضل وحدة عرض تلقائياً أو استخدام الوحدة المختارة
  static ArabicQuantityUnit bestUnitFor(double value) {
    final absVal = value.abs();
    if (absVal >= 1000000000) return ArabicQuantityUnit.billion;
    if (absVal >= 1000000) return ArabicQuantityUnit.million;
    if (absVal >= 1000) return ArabicQuantityUnit.thousand;
    return ArabicQuantityUnit.one;
  }

  /// تنسيق الرقم إلى جزأين: (الرقم، الوحدة العربية)
  static ({String numberText, String unitLabel}) formatParts(
    double? value, {
    ArabicQuantityUnit? displayUnit,
    int maxDecimals = 2,
  }) {
    if (value == null) {
      return (numberText: '—', unitLabel: '');
    }
    if (value == 0) {
      return (numberText: '0', unitLabel: '');
    }

    final unit = displayUnit ?? bestUnitFor(value);
    final scaled = value / unit.factor;
    final numStr = _formatCleanNumber(scaled, maxDecimals: maxDecimals);
    return (
      numberText: numStr,
      unitLabel: unit == ArabicQuantityUnit.one ? '' : unit.label,
    );
  }

  static String _formatCleanNumber(double value, {int maxDecimals = 2}) {
    if ((value - value.roundToDouble()).abs() < 1e-9) {
      return _addThousandsCommas(value.round().toString());
    }
    final fixed = value.toStringAsFixed(maxDecimals);
    final trimmed = fixed.replaceFirst(RegExp(r'\.?0+$'), '');
    final parts = trimmed.split('.');
    final intPart = _addThousandsCommas(parts[0]);
    return parts.length > 1 ? '$intPart.${parts[1]}' : intPart;
  }

  static String _addThousandsCommas(String intStr) {
    final neg = intStr.startsWith('-');
    final digits = neg ? intStr.substring(1) : intStr;
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final idxFromEnd = digits.length - i;
      buf.write(digits[i]);
      if (idxFromEnd > 1 && idxFromEnd % 3 == 1) {
        buf.write(',');
      }
    }
    return neg ? '-${buf.toString()}' : buf.toString();
  }
}

/// عرض الكمية الموحد بدون إطار إدخال (الرقم بالأسود يساراً، الوحدة العربية يميناً)
class UnifiedQuantityDisplay extends StatelessWidget {
  final double? value;
  final ArabicQuantityUnit? displayUnit;
  final double numberFontSize;
  final double unitFontSize;
  final FontWeight numberFontWeight;

  const UnifiedQuantityDisplay({
    super.key,
    required this.value,
    this.displayUnit,
    this.numberFontSize = 14,
    this.unitFontSize = 10.5,
    this.numberFontWeight = FontWeight.w600,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unitColor = isDark
        ? ArabicNumberFormatter.unitColorDark
        : ArabicNumberFormatter.unitColorLight;
    final parts = ArabicNumberFormatter.formatParts(
      value,
      displayUnit: displayUnit,
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(
            child: Text(
              parts.numberText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.numericStyle(
                context,
                fontSize: numberFontSize,
                fontWeight: numberFontWeight,
              ),
            ),
          ),
          if (parts.unitLabel.isNotEmpty) ...[
            const SizedBox(width: 4),
            Text(
              parts.unitLabel,
              maxLines: 1,
              style: TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontSize: unitFontSize,
                fontWeight: FontWeight.w500,
                color: unitColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// حقل الإدخال الرقمي الموحد للكميات (ارتفاع 32px، مستطيل أفقي، فارغ قبل الإدخال،
/// يعرض الرقم يساراً والوحدة العربية يميناً داخل نفس الحقل دون تغيير القيمة الأساسية)
class UnifiedQuantityField extends StatefulWidget {
  final double? value;
  final ValueChanged<double?> onChanged;
  final String? label;
  final bool allowDecimal;
  final bool enableUnitSelector;
  final ArabicQuantityUnit initialUnit;
  final FocusNode? focusNode;
  final VoidCallback? onNext;
  final VoidCallback? onDone;

  const UnifiedQuantityField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.allowDecimal = true,
    this.enableUnitSelector = true,
    this.initialUnit = ArabicQuantityUnit.one,
    this.focusNode,
    this.onNext,
    this.onDone,
  });

  @override
  State<UnifiedQuantityField> createState() => _UnifiedQuantityFieldState();
}

class _UnifiedQuantityFieldState extends State<UnifiedQuantityField> {
  late final TextEditingController _ctrl;
  FocusNode? _ownedFocusNode;
  FocusNode get _focusNode => widget.focusNode ?? _ownedFocusNode!;
  late ArabicQuantityUnit _inputUnit;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _inputUnit = widget.initialUnit;
    _ctrl = TextEditingController();
    if (widget.focusNode == null) {
      _ownedFocusNode = FocusNode();
    }
    _focusNode.addListener(_handleFocusChange);
    _syncControllerFromValue();
  }

  @override
  void didUpdateWidget(covariant UnifiedQuantityField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_handleFocusChange);
      if (widget.focusNode != null && _ownedFocusNode != null) {
        _ownedFocusNode!.removeListener(_handleFocusChange);
        _ownedFocusNode!.dispose();
        _ownedFocusNode = null;
      } else if (widget.focusNode == null && _ownedFocusNode == null) {
        _ownedFocusNode = FocusNode();
      }
      _focusNode.addListener(_handleFocusChange);
    }
    if (!_isEditing && oldWidget.value != widget.value) {
      _syncControllerFromValue();
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _ownedFocusNode?.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus) {
      setState(() {
        _isEditing = true;
        _syncControllerFromValue();
      });
    } else {
      setState(() => _isEditing = false);
    }
  }

  void _syncControllerFromValue() {
    if (widget.value == null) {
      _ctrl.clear();
      return;
    }
    if (widget.value == 0) {
      _ctrl.text = '0';
      return;
    }
    final scaled = widget.value! / _inputUnit.factor;
    if ((scaled - scaled.roundToDouble()).abs() < 1e-9) {
      _ctrl.text = scaled.round().toString();
    } else {
      _ctrl.text = scaled
          .toStringAsFixed(4)
          .replaceFirst(RegExp(r'\.?0+$'), '');
    }
  }

  void _onTextChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      widget.onChanged(null);
      return;
    }
    final parsed = DecimalInputParser.parse(trimmed);
    if (parsed == null) return;
    widget.onChanged(parsed * _inputUnit.factor);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark ? AppColors.darkSurfaceSubtle : AppColors.lightSurfaceSubtle;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final activeBorder = AppColors.lightPrimaryActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 3),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: InkWell(
            onTap: () {
              if (!_isEditing) {
                setState(() => _isEditing = true);
                _focusNode.requestFocus();
              }
            },
            borderRadius: BorderRadius.circular(5),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: _isEditing ? activeBorder : border,
                  width: _isEditing ? 1.4 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _isEditing || widget.value == null
                        ? Directionality(
                            textDirection: TextDirection.ltr,
                            child: TextField(
                              controller: _ctrl,
                              focusNode: _focusNode,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: widget.allowDecimal,
                              ),
                              textInputAction: widget.onNext != null
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              onEditingComplete: () {
                                if (widget.onNext != null) {
                                  widget.onNext!();
                                } else if (widget.onDone != null) {
                                  widget.onDone!();
                                } else {
                                  _focusNode.unfocus();
                                }
                              },
                              onChanged: _onTextChanged,
                              inputFormatters: [
                                if (widget.allowDecimal)
                                  SingleDecimalTextInputFormatter()
                                else
                                  FilteringTextInputFormatter.digitsOnly,
                              ],
                              style: AppTheme.numericStyle(
                                context,
                                fontSize: 14,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          )
                        : Directionality(
                            textDirection: TextDirection.ltr,
                            child: Builder(
                              builder: (ctx) {
                                final parts = ArabicNumberFormatter.formatParts(
                                  widget.value,
                                  displayUnit:
                                      _inputUnit == ArabicQuantityUnit.one
                                          ? null
                                          : _inputUnit,
                                );
                                final unitColor = isDark
                                    ? ArabicNumberFormatter.unitColorDark
                                    : ArabicNumberFormatter.unitColorLight;
                                return Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        parts.numberText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.numericStyle(
                                          ctx,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    if (!widget.enableUnitSelector &&
                                        parts.unitLabel.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        parts.unitLabel,
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontFamily: AppTheme.fontFamily,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: unitColor,
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ),
                  ),
                  if (widget.enableUnitSelector)
                    PopupMenuButton<ArabicQuantityUnit>(
                      tooltip: 'وحدة الإدخال والعرض',
                      padding: EdgeInsets.zero,
                      initialValue: _inputUnit,
                      onSelected: (unit) {
                        setState(() {
                          _inputUnit = unit;
                          if (_isEditing) _syncControllerFromValue();
                        });
                      },
                      itemBuilder: (_) => ArabicQuantityUnit.values
                          .map(
                            (u) => PopupMenuItem<ArabicQuantityUnit>(
                              value: u,
                              height: 32,
                              child: Text(
                                u.label,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )
                          .toList(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          _inputUnit.label,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? ArabicNumberFormatter.unitColorDark
                                : ArabicNumberFormatter.unitColorLight,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
