import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../theme.dart';
import '../services/optional_box_engine.dart';

/// واجهة حاسبة الصناديق الاختيارية المربوطة مباشرة بمحرك [OptionalBoxEngine].
/// - تحاكي النتائج لحظيًا في الفرونت إند دون خصم أي رصيد محفوظ.
/// - تدعم وضع المخرج الواحد ووضع التوزيع المختلط بأعداد صحيحة فقط.
class OptionalBoxesCalculatorView extends StatefulWidget {
  final List<OptionalBoxDefinition> definitions;
  final Map<String, int> initialOwnedBoxes;
  final ValueChanged<Map<String, int>>? onSaveOwnedBoxes;

  const OptionalBoxesCalculatorView({
    super.key,
    this.definitions = kConfirmedOptionalBoxDefinitions,
    this.initialOwnedBoxes = const {},
    this.onSaveOwnedBoxes,
  });

  @override
  State<OptionalBoxesCalculatorView> createState() =>
      _OptionalBoxesCalculatorViewState();
}

class _OptionalBoxesCalculatorViewState
    extends State<OptionalBoxesCalculatorView> {
  final Map<String, TextEditingController> _countCtrls = {};
  final TextEditingController _primaryTargetCtrl = TextEditingController();
  bool _isMixedMode = false;
  String _primaryOutputId = 'flame_ember';
  String _secondaryOutputId = 'star_stone';

  @override
  void initState() {
    super.initState();
    for (final def in widget.definitions) {
      final initial = widget.initialOwnedBoxes[def.id];
      _countCtrls[def.id] = TextEditingController(
        text: (initial != null && initial > 0) ? '$initial' : '',
      );
    }
  }

  @override
  void dispose() {
    for (final c in _countCtrls.values) {
      c.dispose();
    }
    _primaryTargetCtrl.dispose();
    super.dispose();
  }

  Map<String, int> get _ownedBoxes {
    final map = <String, int>{};
    for (final def in widget.definitions) {
      final raw = _countCtrls[def.id]?.text.trim() ?? '';
      final parsed = int.tryParse(raw);
      if (parsed != null && parsed >= 0) {
        map[def.id] = parsed;
      }
    }
    return map;
  }

  String _outputName(String id) {
    for (final o in kDefaultOptionalBoxOutputs) {
      if (o.id == id) return o.name;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final numColor =
        isDark ? AppColors.darkNumericText : AppColors.lightNumericText;
    final owned = _ownedBoxes;

    final availableOutputIds = <String>{
      for (final d in widget.definitions) ...d.quantityPerBox.keys,
    }.toList();
    if (availableOutputIds.isNotEmpty &&
        !availableOutputIds.contains(_primaryOutputId)) {
      _primaryOutputId = availableOutputIds.first;
    }
    if (availableOutputIds.length > 1 &&
        (!availableOutputIds.contains(_secondaryOutputId) ||
            _secondaryOutputId == _primaryOutputId)) {
      _secondaryOutputId = availableOutputIds
          .firstWhere((id) => id != _primaryOutputId, orElse: () => _primaryOutputId);
    }

    final targetQty = int.tryParse(_primaryTargetCtrl.text.trim()) ?? 0;
    final result = _isMixedMode
        ? OptionalBoxEngine.calculateMixedDistribution(
            definitions: widget.definitions,
            ownedBoxes: owned,
            primaryOutputId: _primaryOutputId,
            primaryTargetQty: targetQty,
            secondaryOutputId: _secondaryOutputId,
          )
        : OptionalBoxEngine.calculateSingleOutput(
            definitions: widget.definitions,
            ownedBoxes: owned,
            targetOutputId: _primaryOutputId,
          );

    return Column(
      key: const Key('optional_boxes_calculator_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // جدول إدخال الصناديق الاختيارية المدمج
        Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(color: border),
              verticalInside: BorderSide(color: border),
            ),
            columnWidths: const {
              0: FlexColumnWidth(2.4),
              1: FixedColumnWidth(96),
            },
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceSubtle
                      : AppColors.lightPrimary,
                ),
                children: const [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Text(
                      'الصندوق',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Text(
                      'العدد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              for (final def in widget.definitions)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            def.name,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (def.description.isNotEmpty)
                            Text(
                              def.description,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.lightTextSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        key: Key('opt_box_count_${def.id}'),
                        controller: _countCtrls[def.id],
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: numColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // تبديل وضع الحاسبة: ناتج واحد | توزيع مختلط
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                key: const Key('opt_mode_single_chip'),
                label: const Center(child: Text('ناتج واحد')),
                selected: !_isMixedMode,
                onSelected: (_) => setState(() => _isMixedMode = false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                key: const Key('opt_mode_mixed_chip'),
                label: const Center(child: Text('توزيع مختلط')),
                selected: _isMixedMode,
                onSelected: (_) => setState(() => _isMixedMode = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const Key('opt_primary_output_dropdown'),
                initialValue: _primaryOutputId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'الناتج الأول',
                  isDense: true,
                ),
                items: availableOutputIds
                    .map(
                      (id) => DropdownMenuItem(
                        value: id,
                        child: Text(_outputName(id)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _primaryOutputId = v);
                },
              ),
            ),
            if (_isMixedMode) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 110,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    key: const Key('opt_primary_target_field'),
                    controller: _primaryTargetCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'المطلوب',
                      isDense: true,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_isMixedMode && availableOutputIds.length > 1) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('opt_secondary_output_dropdown'),
            initialValue: _secondaryOutputId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'تحويل المتبقي إلى',
              isDense: true,
            ),
            items: availableOutputIds
                .where((id) => id != _primaryOutputId)
                .map(
                  (id) => DropdownMenuItem(
                    value: id,
                    child: Text(_outputName(id)),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _secondaryOutputId = v);
            },
          ),
        ],
        const SizedBox(height: 10),

        // عرض النتيجة اللحظية (محاكاة دون خصم الرصيد)
        Container(
          key: const Key('opt_calculation_result_card'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in result.totalsByOutput.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _outputName(entry.key),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          DecimalInputParser.formatWithSeparators(
                            entry.value.toDouble(),
                          ),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: numColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'الصناديق المستخدمة: ${result.totalUsedBoxes}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Text(
                    'المتبقية: ${result.totalRemainingBoxes}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              if (_isMixedMode && (result.targetShortfall ?? 0) > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'العجز عن المطلوب: ${result.targetShortfall}',
                  key: const Key('opt_shortfall_text'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.statusDanger,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (widget.onSaveOwnedBoxes != null) ...[
          const SizedBox(height: 10),
          Center(
            child: ElevatedButton.icon(
              key: const Key('opt_save_boxes_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.confirmGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size(110, 40),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              ),
              onPressed: () => widget.onSaveOwnedBoxes!(_ownedBoxes),
              icon: const Icon(Icons.check_rounded, size: 17),
              label: const Text('حفظ الأعداد'),
            ),
          ),
        ],
      ],
    );
  }
}
