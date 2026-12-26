import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';

/// مكوّن إدخال مدمج للأرقام الكبيرة مع دعم التحويل بالمضاعف (يدوي / 1K / 10K / 100K / 1M / 1B)
/// مصمم بدقة للشاشات الصغيرة دون التسبب بأي تمرير أفقي غير مرغوب فيه، ومع إظهار المضاعف بخط صغير وواضح.
class MultiplierInputField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final ValueChanged<int>? onChanged;
  final bool isDense;

  const MultiplierInputField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.onChanged,
    this.isDense = true,
  });

  @override
  State<MultiplierInputField> createState() => _MultiplierInputFieldState();
}

class _MultiplierInputFieldState extends State<MultiplierInputField> {
  // المضاعف الحالي (1 = يدوي، 1000 = ألف، 10000 = 10 آلاف، 100000 = 100 ألف، 1000000 = مليون، 1000000000 = مليار)
  int _currentMultiplier = 1;
  bool _hasInvalidInput = false;
  late final TextEditingController _displayController;

  static const _multipliers = <int, String>{
    1: '×1',
    1000: 'ألف',
    10000: '10 آلاف',
    100000: '100 ألف',
    1000000: 'مليون',
    1000000000: 'مليار',
  };

  @override
  void initState() {
    super.initState();
    _displayController = TextEditingController();
    _syncFromMaster();
    widget.controller.addListener(_syncFromMaster);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromMaster);
    _displayController.dispose();
    super.dispose();
  }

  void _syncFromMaster() {
    final rawText = widget.controller.text.trim();
    if (rawText.isEmpty) {
      if (_displayController.text.isNotEmpty) {
        _displayController.clear();
      }
      return;
    }

    final rawVal = int.tryParse(rawText) ?? 0;
    if (rawVal == 0) {
      if (_displayController.text != '0' &&
          _displayController.text.isNotEmpty) {
        _displayController.text = '0';
      }
      return;
    }

    if (_currentMultiplier > 1 && rawVal > 0) {
      final baseVal = rawVal / _currentMultiplier;
      final expectedText = baseVal == baseVal.toInt()
          ? baseVal.toInt().toString()
          : baseVal.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
      if (_displayController.text != expectedText &&
          DecimalInputParser.parse(_displayController.text) != baseVal) {
        _displayController.text = expectedText;
      }
    } else {
      if (_displayController.text != rawText) {
        _displayController.text = rawText;
      }
    }
  }

  void _onDisplayChanged(String val) {
    final trimmed = val.trim();
    if (trimmed.isEmpty) {
      if (_hasInvalidInput) setState(() => _hasInvalidInput = false);
      widget.controller.text = '';
      widget.onChanged?.call(0);
      return;
    }

    final parsed = DecimalInputParser.parse(trimmed);
    if (parsed == null) {
      if (!_hasInvalidInput) setState(() => _hasInvalidInput = true);
      return;
    }
    if (_hasInvalidInput) setState(() => _hasInvalidInput = false);
    final totalVal = (parsed * _currentMultiplier).round();
    widget.controller.text = totalVal.toString();
    widget.onChanged?.call(totalVal);
  }

  void _changeMultiplier(int newMultiplier) {
    setState(() {
      final rawText = widget.controller.text.trim();
      _currentMultiplier = newMultiplier;

      if (rawText.isEmpty) {
        _displayController.clear();
        return;
      }

      final currentTotal = int.tryParse(rawText) ?? 0;
      if (_currentMultiplier > 1 && currentTotal > 0) {
        final base = currentTotal / _currentMultiplier;
        if (base == base.toInt()) {
          _displayController.text = base.toInt().toString();
        } else {
          _displayController.text = (currentTotal ~/ _currentMultiplier)
              .toString();
          final updated =
              (currentTotal ~/ _currentMultiplier) * _currentMultiplier;
          widget.controller.text = updated > 0 ? updated.toString() : '';
          widget.onChanged?.call(updated);
        }
      } else {
        _displayController.text = currentTotal > 0
            ? currentTotal.toString()
            : '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                widget.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? const Color(0xFF909BB0)
                      : const Color(0xFF64748B),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // قائمة اختيار المضاعف المدمجة
            PopupMenuButton<int>(
              tooltip: 'اختيار المضاعف',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 90),
              icon: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: _currentMultiplier > 1
                      ? AppColors.primaryBronze.withValues(alpha: 0.18)
                      : (isDark ? Colors.white10 : Colors.black12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: _currentMultiplier > 1
                        ? AppColors.primaryBronze
                        : Colors.transparent,
                    width: 0.8,
                  ),
                ),
                child: Text(
                  _multipliers[_currentMultiplier] ?? '×1',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _currentMultiplier > 1
                        ? AppColors.lightPrimary
                        : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
              onSelected: _changeMultiplier,
              itemBuilder: (ctx) => _multipliers.entries.map((e) {
                return PopupMenuItem<int>(
                  value: e.key,
                  height: 32,
                  child: Text(
                    e.value,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: e.key == _currentMultiplier
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: e.key == _currentMultiplier
                          ? AppColors.primaryBronze
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        const SizedBox(height: 3),
        TextFormField(
          controller: _displayController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          inputFormatters: [SingleDecimalTextInputFormatter()],
          onChanged: _onDisplayChanged,
          style: AppTheme.numericStyle(context, fontSize: 14),
          decoration: InputDecoration(
            isDense: true,
            hintText: widget.hint,
            errorText: _hasInvalidInput ? 'أدخل رقماً عشرياً صحيحاً' : null,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(5)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: const BorderSide(
                color: AppColors.lightPrimaryActive,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
