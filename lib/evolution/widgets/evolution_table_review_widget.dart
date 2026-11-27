import 'package:flutter/material.dart';

import '../models/evolution_table_models.dart';
import '../services/evolution_image_extraction_engine.dart';
import '../services/ocr_text_parser.dart';
import '../../theme.dart';

/// ويدجت متكامل لمراجعة وتعديل ومحاذاة جداول التطوير المستخرجة بواسطة OCR
class EvolutionTableReviewWidget extends StatefulWidget {
  final ExtractedTableCandidate tableCandidate;
  final ValueChanged<ExtractedTableCandidate> onTableChanged;
  final LevelCostMeaning levelCostMeaning;
  final ValueChanged<LevelCostMeaning> onLevelMeaningChanged;
  final String rawOcrText;
  final ValueChanged<String>? onRawOcrTextChanged;

  const EvolutionTableReviewWidget({
    super.key,
    required this.tableCandidate,
    required this.onTableChanged,
    required this.levelCostMeaning,
    required this.onLevelMeaningChanged,
    this.rawOcrText = '',
    this.onRawOcrTextChanged,
  });

  @override
  State<EvolutionTableReviewWidget> createState() =>
      _EvolutionTableReviewWidgetState();
}

class _EvolutionTableReviewWidgetState
    extends State<EvolutionTableReviewWidget> {
  late String _tableName;
  late List<String> _resources;
  late List<EvolutionTableRow> _rows;
  late LevelCostMeaning _levelMeaning;
  late final TextEditingController _rawOcrController;

  // سجل التراجع (Undo History Stack)
  final List<List<EvolutionTableRow>> _undoStack = [];
  String? _selectedResourceForShift;
  final bool _showRawOcr = false;

  @override
  void initState() {
    super.initState();
    _tableName = widget.tableCandidate.detectedTableName;
    _resources = List<String>.from(widget.tableCandidate.detectedResources);
    if (_resources.isEmpty) _resources.add('اللهب');
    _rows = List<EvolutionTableRow>.from(widget.tableCandidate.extractedRows);
    _levelMeaning = widget.levelCostMeaning;
    _selectedResourceForShift = _resources.first;
    _rawOcrController = TextEditingController(
      text: widget.rawOcrText.isNotEmpty
          ? widget.rawOcrText
          : widget.tableCandidate.rawOcrText,
    );
  }

  @override
  void dispose() {
    _rawOcrController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant EvolutionTableReviewWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tableCandidate != widget.tableCandidate) {
      setState(() {
        _tableName = widget.tableCandidate.detectedTableName;
        _resources = List<String>.from(widget.tableCandidate.detectedResources);
        if (_resources.isEmpty) _resources.add('اللهب');
        _rows = List<EvolutionTableRow>.from(
          widget.tableCandidate.extractedRows,
        );
        _selectedResourceForShift = _resources.first;
      });
    }
    if (oldWidget.rawOcrText != widget.rawOcrText &&
        widget.rawOcrText != _rawOcrController.text) {
      _rawOcrController.text = widget.rawOcrText;
    }
  }

  void _saveSnapshotForUndo() {
    // حفظ نسخة عميقة من الصفوف
    final snapshot = _rows
        .map(
          (r) => EvolutionTableRow(
            level: r.level,
            costs: Map<String, num>.from(r.costs),
            originalCosts: Map<String, num>.from(r.originalCosts),
            textValues: Map<String, String>.from(r.textValues),
            isMilestone: r.isMilestone,
            isConfirmed: r.isConfirmed,
            notes: r.notes,
          ),
        )
        .toList();
    _undoStack.add(snapshot);
    if (_undoStack.length > 20) {
      _undoStack.removeAt(0);
    }
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _rows = _undoStack.removeLast();
      _notifyChanged();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم التراجع عن آخر تعديل في الجدول.'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _notifyChanged() {
    final updatedCandidate = ExtractedTableCandidate(
      detectedTableName: _tableName,
      detectedResources: _resources,
      extractedRows: _rows,
      confidenceScore: widget.tableCandidate.confidenceScore,
      unconfirmedCount: _rows.where((r) => !r.isConfirmed).length,
      rawOcrText: _rawOcrController.text.isNotEmpty
          ? _rawOcrController.text
          : (widget.rawOcrText.isNotEmpty
                ? widget.rawOcrText
                : widget.tableCandidate.rawOcrText),
    );
    widget.onTableChanged(updatedCandidate);
  }

  /// إزاحة قيم عمود معين لأعلى أو لأسفل بمقدار صف واحد دون تغيير أرقام المستويات
  void _shiftColumnValues(String resource, int offset) {
    if (_rows.length < 2) return;
    _saveSnapshotForUndo();

    setState(() {
      // استخراج القيم الحالية بالترتيب
      final values = _rows.map((r) => r.costs[resource]).toList();
      final textVals = _rows.map((r) => r.textValues[resource]).toList();

      final newRows = <EvolutionTableRow>[];
      for (int i = 0; i < _rows.length; i++) {
        final srcIndex = i - offset;
        num? shiftedCost;
        String? shiftedText;

        if (srcIndex >= 0 && srcIndex < values.length) {
          shiftedCost = values[srcIndex];
          shiftedText = textVals[srcIndex];
        }

        final currentRow = _rows[i];
        final newCosts = Map<String, num>.from(currentRow.costs);
        final newTextVals = Map<String, String>.from(currentRow.textValues);

        if (shiftedCost != null) {
          newCosts[resource] = shiftedCost;
        } else {
          newCosts.remove(resource);
        }

        if (shiftedText != null) {
          newTextVals[resource] = shiftedText;
        } else {
          newTextVals.remove(resource);
        }

        newRows.add(
          currentRow.copyWith(costs: newCosts, textValues: newTextVals),
        );
      }

      _rows = newRows;
      _notifyChanged();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          offset > 0
              ? 'تمت إزاحة قيم عمود "$resource" لأسفل (+1 صف)'
              : 'تمت إزاحة قيم عمود "$resource" لأعلى (-1 صف)',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// تحريك ترتيب العمود لليمين أو اليسار
  void _moveColumn(int fromIndex, int toIndex) {
    if (fromIndex < 0 ||
        fromIndex >= _resources.length ||
        toIndex < 0 ||
        toIndex >= _resources.length)
      return;
    _saveSnapshotForUndo();
    setState(() {
      final res = _resources.removeAt(fromIndex);
      _resources.insert(toIndex, res);
      _notifyChanged();
    });
  }

  /// إضافة صف جديد
  void _addNewRow() {
    _saveSnapshotForUndo();
    setState(() {
      final nextLevel = _rows.isEmpty
          ? 1
          : _rows.map((r) => r.level).reduce((a, b) => a > b ? a : b) + 1;
      final newCosts = <String, num>{};
      for (final res in _resources) {
        newCosts[res] = 0;
      }
      _rows.add(
        EvolutionTableRow(level: nextLevel, costs: newCosts, isConfirmed: true),
      );
      _rows.sort((a, b) => a.level.compareTo(b.level));
      _notifyChanged();
    });
  }

  /// إضافة عمود/مورد جديد
  void _promptAddResource() {
    final resCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة عمود مورد جديد'),
        content: TextField(
          controller: resCtrl,
          decoration: const InputDecoration(
            labelText: 'اسم المورد (مثل: الذهب، الصلب، اللهب، شارات الشجاعة)',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = resCtrl.text.trim();
              if (name.isNotEmpty && !_resources.contains(name)) {
                _saveSnapshotForUndo();
                setState(() {
                  _resources.add(name);
                  _selectedResourceForShift = name;
                  _notifyChanged();
                });
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primaryGold.withValues(alpha: 0.4)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. عنوان الجدول ومعنى المستوى
          Row(
            children: [
              const Icon(
                Icons.table_chart,
                color: AppColors.primaryGold,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'مراجعة وتعديل الجدول المستخرج بواسطة OCR:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.primaryGold,
                ),
              ),
              const Spacer(),
              if (_undoStack.isNotEmpty)
                IconButton(
                  key: const Key('undo_table_edit_btn'),
                  icon: const Icon(
                    Icons.undo,
                    color: Colors.amberAccent,
                    size: 20,
                  ),
                  tooltip: 'تراجع عن آخر تعديل',
                  onPressed: _undo,
                ),
            ],
          ),
          const SizedBox(height: 8),

          TextFormField(
            key: const Key('review_table_name_input'),
            initialValue: _tableName,
            decoration: const InputDecoration(
              labelText: 'اسم الجدول *',
              hintText: 'مثل: جدول تطوير اللهب والذهب',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            onChanged: (val) {
              _tableName = val;
              _notifyChanged();
            },
          ),
          const SizedBox(height: 8),

          // تفسير معنى رقم المستوى
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.blueGrey.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.blueGrey.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'معنى رقم المستوى في هذا الجدول (لتفسير الحاسبات بدقة):',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                DropdownButton<LevelCostMeaning>(
                  isExpanded: true,
                  value: _levelMeaning,
                  underline: const SizedBox.shrink(),
                  items: LevelCostMeaning.values.map((m) {
                    return DropdownMenuItem(
                      value: m,
                      child: Text(
                        '${m.labelArabic} (${m.shortDescriptionArabic})',
                        style: const TextStyle(fontSize: 12),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _levelMeaning = val);
                      widget.onLevelMeaningChanged(val);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 2. شريط أدوات معالجة انزياح الصفوف والأعمدة (Alignment Tools)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.tune, size: 16, color: AppColors.primaryGold),
                    SizedBox(width: 6),
                    Text(
                      'أدوات معالجة انزياح ومحاذاة الأعمدة (Alignment Tools):',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'العمود المراد إزاحته:',
                      style: TextStyle(fontSize: 11),
                    ),
                    DropdownButton<String>(
                      value: _resources.contains(_selectedResourceForShift)
                          ? _selectedResourceForShift
                          : _resources.first,
                      isDense: true,
                      items: _resources
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(
                                r,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => _selectedResourceForShift = val),
                    ),
                    OutlinedButton.icon(
                      key: const Key('shift_column_down_btn'),
                      icon: const Icon(Icons.arrow_downward, size: 14),
                      label: const Text(
                        'إزاحة لأسفل (+1)',
                        style: TextStyle(fontSize: 11),
                      ),
                      onPressed: () {
                        if (_selectedResourceForShift != null) {
                          _shiftColumnValues(_selectedResourceForShift!, 1);
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      key: const Key('shift_column_up_btn'),
                      icon: const Icon(Icons.arrow_upward, size: 14),
                      label: const Text(
                        'إزاحة لأعلى (-1)',
                        style: TextStyle(fontSize: 11),
                      ),
                      onPressed: () {
                        if (_selectedResourceForShift != null) {
                          _shiftColumnValues(_selectedResourceForShift!, -1);
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      key: const Key('add_resource_col_btn'),
                      icon: const Icon(Icons.add, size: 14),
                      label: const Text(
                        'إضافة عمود مورد',
                        style: TextStyle(fontSize: 11),
                      ),
                      onPressed: _promptAddResource,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 3. جدول البيانات المنظم القابل للتعديل
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'الصفوف المستخرجة (${_rows.length} صفوف):',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              TextButton.icon(
                key: const Key('add_table_row_btn'),
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text(
                  'إضافة صف يدوياً',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: _addNewRow,
              ),
            ],
          ),

          if (_rows.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              alignment: Alignment.center,
              child: const Text(
                'لا توجد صفوف مستخرجة. انقر على «إضافة صف يدوياً» لتسجيل البيانات.',
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 48,
                columnSpacing: 16,
                columns: [
                  const DataColumn(
                    label: Text(
                      'المستوى',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  ..._resources.map((res) {
                    final idx = _resources.indexOf(res);
                    return DataColumn(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            res,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          if (_resources.length > 1) ...[
                            if (idx > 0)
                              InkWell(
                                child: const Icon(Icons.chevron_left, size: 16),
                                onTap: () => _moveColumn(idx, idx - 1),
                              ),
                            if (idx < _resources.length - 1)
                              InkWell(
                                child: const Icon(
                                  Icons.chevron_right,
                                  size: 16,
                                ),
                                onTap: () => _moveColumn(idx, idx + 1),
                              ),
                          ],
                        ],
                      ),
                    );
                  }),
                  const DataColumn(
                    label: Text(
                      'إجراءات',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                rows: _rows.asMap().entries.map((entry) {
                  final rowIndex = entry.key;
                  final row = entry.value;
                  final isUnconfirmed = !row.isConfirmed;

                  return DataRow(
                    color: isUnconfirmed
                        ? WidgetStateProperty.all(
                            Colors.amber.withValues(alpha: 0.12),
                          )
                        : null,
                    cells: [
                      // المستوى
                      DataCell(
                        SizedBox(
                          width: 55,
                          child: TextFormField(
                            key: Key('row_level_input_$rowIndex'),
                            initialValue: row.level.toString(),
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                            ),
                            onChanged: (val) {
                              final p = int.tryParse(val);
                              if (p != null) {
                                _saveSnapshotForUndo();
                                _rows[rowIndex] = row.copyWith(level: p);
                                _notifyChanged();
                              }
                            },
                          ),
                        ),
                      ),
                      // الموارد
                      ..._resources.map((res) {
                        final val = row.costs[res];
                        final textVal = row.textValues[res];
                        final displayVal = val != null
                            ? val.toString()
                            : (textVal ?? '');
                        final hasValue = val != null || textVal != null;

                        return DataCell(
                          SizedBox(
                            width: 85,
                            child: TextFormField(
                              key: Key('row_${rowIndex}_${res}_input'),
                              initialValue: displayVal,
                              keyboardType: TextInputType.text,
                              style: TextStyle(
                                fontSize: 12,
                                color: hasValue ? null : Colors.grey,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                hintText: '-',
                                enabledBorder: isUnconfirmed
                                    ? const OutlineInputBorder(
                                        borderSide: BorderSide(
                                          color: Colors.amber,
                                          width: 0.8,
                                        ),
                                      )
                                    : null,
                              ),
                              onChanged: (newText) {
                                _saveSnapshotForUndo();
                                final pNum = num.tryParse(newText);
                                final newCosts = Map<String, num>.from(
                                  row.costs,
                                );
                                final newTextVals = Map<String, String>.from(
                                  row.textValues,
                                );

                                if (pNum != null) {
                                  newCosts[res] = pNum;
                                  newTextVals.remove(res);
                                } else if (newText.trim().isNotEmpty) {
                                  newTextVals[res] = newText.trim();
                                  newCosts.remove(res);
                                } else {
                                  newCosts.remove(res);
                                  newTextVals.remove(res);
                                }

                                _rows[rowIndex] = row.copyWith(
                                  costs: newCosts,
                                  textValues: newTextVals,
                                  isConfirmed: true, // تأكيد التعديل اليدوي
                                );
                                _notifyChanged();
                              },
                            ),
                          ),
                        );
                      }),
                      // حذف وتأكيد
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: Key('toggle_confirm_row_$rowIndex'),
                              icon: Icon(
                                row.isConfirmed
                                    ? Icons.check_circle
                                    : Icons.warning_amber_rounded,
                                size: 18,
                                color: row.isConfirmed
                                    ? Colors.green
                                    : Colors.amber,
                              ),
                              tooltip: row.isConfirmed
                                  ? 'صف مؤكد'
                                  : 'صف غير مؤكد - انقر للتأكيد',
                              onPressed: () {
                                setState(() {
                                  _rows[rowIndex] = row.copyWith(
                                    isConfirmed: !row.isConfirmed,
                                  );
                                  _notifyChanged();
                                });
                              },
                            ),
                            IconButton(
                              key: Key('delete_table_row_$rowIndex'),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              tooltip: 'حذف هذا الصف',
                              onPressed: () {
                                _saveSnapshotForUndo();
                                setState(() {
                                  _rows.removeAt(rowIndex);
                                  _notifyChanged();
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 10),

          // 4. قسم استعراض وتعديل النص الخام لـ OCR
          Material(
            color: Colors.transparent,
            child: ExpansionTile(
              key: const Key('raw_ocr_expansion_tile'),
              initiallyExpanded: _showRawOcr,
              title: const Text(
                'النص الخام المستخرج من بكسلات الصورة (OCR Text):',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('raw_ocr_editable_input'),
                        controller: _rawOcrController,
                        maxLines: 8,
                        minLines: 3,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'النص الخام المستخرج عبر OCR (يمكنك تعديل أي أسطر أو أرقام قبل الاعتماد)',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (text) {
                          widget.onRawOcrTextChanged?.call(text);
                          _notifyChanged();
                        },
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const Key('reparse_table_from_raw_ocr_btn'),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text(
                            'إعادة استخراج الجدول من النص المعدل',
                            style: TextStyle(fontSize: 11),
                          ),
                          onPressed: () {
                            _saveSnapshotForUndo();
                            final reParsed = OcrTabularGridParser.parseTable(
                              ocrText: _rawOcrController.text,
                              hintText: _tableName,
                            );
                            setState(() {
                              if (reParsed.detectedResources.isNotEmpty) {
                                _resources = List<String>.from(
                                  reParsed.detectedResources,
                                );
                                _selectedResourceForShift = _resources.first;
                              }
                              if (reParsed.extractedRows.isNotEmpty) {
                                _rows = List<EvolutionTableRow>.from(
                                  reParsed.extractedRows,
                                );
                              }
                              _notifyChanged();
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'تمت إعادة استخراج وتحديث الجدول من النص المعدل.',
                                ),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
