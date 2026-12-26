import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/workflow_back_button.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../../evolution/models/knowledge_base_models.dart';
import '../../evolution/services/evolution_image_extraction_engine.dart';
import '../../evolution/services/evolution_table_repository.dart';
import '../../evolution/services/knowledge_image_picker_service.dart';
import '../../evolution/services/supabase_knowledge_repository.dart';
import '../../evolution/widgets/reference_image_viewer_dialog.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import 'owner_knowledge_management_screen.dart'
    show ImageExtractionProcessState;
import '../../evolution/services/seed_titan_300_table_data.dart';
import '../../evolution/services/unified_table_data_import_service.dart';
import '../../evolution/widgets/image_cropper_dialog.dart';

/// شاشة محرر ومراجع جداول التطوير لمالك النظام (Owner Evolution Table Editor)
/// تدعم:
/// 1. استخراج الأرقام والجداول والنسب المئوية عبر OCR مع دعم الأرقام العربية والإنجليزية.
/// 2. عرض جدول منظم قابل للتعديل المباشر قبل الحفظ والاعتماد.
/// 3. نسخ قيمة الخلية إلى الخلية المناظرة في الصف التالي مع تحديث القيم المرتبطة تلقائياً دون تكرار.
/// 4. التعامل مع الأرقام المخفضة وإرجاعها إلى 100%، مع التمييز الصارم بين الأصل المعروف والطلب الصريح عند الجهل.
/// 5. إظهار معاينة للصورة الأصلية جنباً إلى جنب مع الجدول لمقارنة القيم بالصورة الحقيقية.
/// 6. حذف وإضافة أي بند مع حفظ التعديلات اليدوية ومنع الحفظ التلقائي قبل الاعتماد.
class EvolutionTableEditorScreen extends StatefulWidget {
  final EvolutionTable? initialTable;
  final List<EvolutionCategory> categories;
  final EvolutionTableRepository repository;
  final VoidCallback onSaved;
  final KnowledgeImagePickerService? imagePickerService;
  final bool openUnifiedImportOnStart;

  const EvolutionTableEditorScreen({
    super.key,
    this.initialTable,
    required this.categories,
    required this.repository,
    required this.onSaved,
    this.imagePickerService,
    this.openUnifiedImportOnStart = false,
  });

  @override
  State<EvolutionTableEditorScreen> createState() =>
      _EvolutionTableEditorScreenState();
}

class _EvolutionTableEditorScreenState
    extends State<EvolutionTableEditorScreen> {
  final _extractionEngine = LocalEvolutionImageExtractionEngine();
  late final KnowledgeImagePickerService _imagePickerService;

  late TextEditingController _tableNameController;
  late TextEditingController _publisherController;
  late TextEditingController _sourceUrlController;
  late TextEditingController _evolutionTypeController;
  late TextEditingController _descriptionController;
  late TextEditingController _keywordsController;
  late TextEditingController _synonymsController;
  late TextEditingController _milestoneResourceNameController;
  late TextEditingController _sortOrderController;
  late TextEditingController _targetKingdomsController;
  late TextEditingController _targetPlayersController;

  late List<EvolutionCategory> _categories;
  late String _selectedCategoryId;
  late LevelCostMeaning _selectedLevelMeaning;
  late List<String> _resources;
  late List<TableResourceDefinition> _resourceDefinitions;
  late List<TableFieldDefinition> _fieldDefinitions;
  late List<TableCalculationMethod> _supportedCalculationMethods;
  late List<EvolutionRate> _rates;
  late List<EvolutionTableRow> _rows;
  late List<int> _explicitZeroCostLevels;
  late EvolutionTableStatus _status;

  Uint8List? _uploadedImageBytes;
  String _imageFileName = 'table_reference.jpg';
  double _fileSizeKb = 0.0;
  bool _isExtracting = false;
  bool _hasUnsavedChanges = false;
  bool _showImagePreview = true;
  String? _extractionErrorMessage;
  double? _originalDiscountPercentage;

  ImageExtractionProcessState _processState =
      ImageExtractionProcessState.noImage;

  @override
  void initState() {
    super.initState();
    _imagePickerService =
        widget.imagePickerService ?? KnowledgeImagePickerService();

    final t = widget.initialTable;

    _categories = List<EvolutionCategory>.from(widget.categories);
    _tableNameController = TextEditingController(text: t?.tableName ?? '');
    _publisherController = TextEditingController(
      text: t?.publisherName ?? 'الموقع',
    );
    _sourceUrlController = TextEditingController(text: t?.sourceUrl ?? '');
    _evolutionTypeController = TextEditingController(
      text: t?.evolutionType ?? '',
    );
    _descriptionController = TextEditingController(text: t?.description ?? '');
    _keywordsController = TextEditingController(
      text: (t?.keywords ?? []).join(', '),
    );
    _synonymsController = TextEditingController(
      text: (t?.synonyms ?? []).join(', '),
    );
    _sortOrderController = TextEditingController(
      text: (t?.sortOrder ?? 0).toString(),
    );
    _targetKingdomsController = TextEditingController(
      text: (t?.targetKingdomNumbers ?? []).join(', '),
    );
    _targetPlayersController = TextEditingController(
      text: (t?.targetPlayerIds ?? []).join(', '),
    );
    _explicitZeroCostLevels = List<int>.from(t?.explicitZeroCostLevels ?? []);

    _selectedCategoryId =
        t?.categoryId ?? (_categories.isNotEmpty ? _categories.first.id : '');
    _selectedLevelMeaning =
        t?.levelMeaning ?? LevelCostMeaning.transitionToLevel;
    _resources = List<String>.from(t?.resources ?? ['لهب']);
    _resourceDefinitions = List<TableResourceDefinition>.from(
      t?.resourceDefinitions ?? [],
    );
    if (_resourceDefinitions.isEmpty) {
      _resourceDefinitions = _resources
          .map((r) => TableResourceDefinition(id: r, displayName: r))
          .toList();
    }
    _supportedCalculationMethods = List<TableCalculationMethod>.from(
      t?.supportedCalculationMethods ??
          [
            TableCalculationMethod.rangeCost,
            TableCalculationMethod.reachableLevel,
            TableCalculationMethod.discountDiscovery,
          ],
    );
    _fieldDefinitions = List<TableFieldDefinition>.from(
      t?.fieldDefinitions ?? [],
    );

    final defaultMilestone = _resources.firstWhere(
      (r) => r != 'لهب' && r != 'اللهب' && r != 'gold_cost',
      orElse: () => SeedTitan300TableData.defaultMilestoneResourceName,
    );
    _milestoneResourceNameController = TextEditingController(
      text: defaultMilestone,
    );

    _rates = List<EvolutionRate>.from(
      t?.rates ??
          [
            const EvolutionRate(
              id: 'r_std',
              name: 'بدون تخفيض',
              rateType: EvolutionRateType.calculatedDiscount,
              discountPercentage: 0.0,
            ),
            const EvolutionRate(
              id: 'r_d20',
              name: 'تخفيض 20%',
              rateType: EvolutionRateType.calculatedDiscount,
              discountPercentage: 20.0,
            ),
          ],
    );
    _rows = List<EvolutionTableRow>.from(t?.rows ?? []);
    _status = t?.status ?? EvolutionTableStatus.draft;
    _imageFileName = t?.imageFileName ?? 'titan_discount_350.jpg';
    _originalDiscountPercentage = t?.originalDiscountPercentage;

    if (t != null && t.rows.isNotEmpty) {
      _processState = ImageExtractionProcessState.completed;
    }

    if (_categories.isEmpty) {
      widget.repository.getCategories().then((cats) {
        if (mounted && cats.isNotEmpty) {
          setState(() {
            _categories = cats;
            if (_selectedCategoryId.isEmpty) {
              _selectedCategoryId = cats.first.id;
            }
          });
        }
      });
    }

    if (widget.openUnifiedImportOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showUnifiedImportDialog();
        }
      });
    }
  }

  @override
  void dispose() {
    _tableNameController.dispose();
    _publisherController.dispose();
    _sourceUrlController.dispose();
    _evolutionTypeController.dispose();
    _descriptionController.dispose();
    _keywordsController.dispose();
    _synonymsController.dispose();
    _milestoneResourceNameController.dispose();
    _sortOrderController.dispose();
    _targetKingdomsController.dispose();
    _targetPlayersController.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_hasUnsavedChanges) {
      setState(() => _hasUnsavedChanges = true);
    }
  }

  /// تغيير اسم المورد المفصلي وتحديث جميع السجلات والصفوف وأسماء الأعمدة فوراً
  void _updateMilestoneResourceName(String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final oldName = _milestoneResourceNameController.text.trim();
    if (oldName == trimmed) return;

    setState(() {
      final idx = _resources.indexOf(oldName);
      if (idx != -1) {
        _resources[idx] = trimmed;
      } else if (!_resources.contains(trimmed)) {
        _resources.add(trimmed);
      }

      _rows = _rows.map((row) {
        final updatedCosts = Map<String, num>.from(row.costs);
        if (updatedCosts.containsKey(oldName)) {
          final val = updatedCosts.remove(oldName)!;
          updatedCosts[trimmed] = val;
        }
        final updatedOrig = Map<String, num>.from(row.originalCosts);
        if (updatedOrig.containsKey(oldName)) {
          final val = updatedOrig.remove(oldName)!;
          updatedOrig[trimmed] = val;
        }
        final updatedText = Map<String, String>.from(row.textValues);
        if (updatedText.containsKey(oldName)) {
          final val = updatedText.remove(oldName)!;
          updatedText[trimmed] = val;
        }
        return row.copyWith(
          costs: updatedCosts,
          originalCosts: updatedOrig,
          textValues: updatedText,
        );
      }).toList();
      _markDirty();
    });
  }

  // --- سجل التراجع (Undo History Stack) ---
  final List<List<EvolutionTableRow>> _undoStack = [];

  void _saveSnapshotForUndo() {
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
    if (_undoStack.length > 25) {
      _undoStack.removeAt(0);
    }
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _rows = _undoStack.removeLast();
      _markDirty();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم التراجع عن آخر تعديل في الجدول بنجاح.'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  /// إضافة عمود / مورد جديد للجدول بتعريف متكامل
  void _promptAddColumn() {
    final colController = TextEditingController();
    final idController = TextEditingController();
    final unitController = TextEditingController();
    bool isRequiredInCalc = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.view_column, color: AppColors.primaryGold),
              SizedBox(width: 8),
              Text('إضافة مورد أو عمود جديد'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('new_column_name_input'),
                  controller: colController,
                  decoration: const InputDecoration(
                    labelText: 'اسم المورد الظاهر للاعب (مثل: حجر النجم، الصلب، اللهب) *',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('new_column_id_input'),
                  controller: idController,
                  decoration: const InputDecoration(
                    labelText: 'معرّف ثابت للمورد (اختياري - مثل: star_stone)',
                    hintText: 'يتم توليده تلقائياً إن تُرِك فارغاً',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('new_column_unit_input'),
                  controller: unitController,
                  decoration: const InputDecoration(
                    labelText: 'وحدة القياس (اختياري - مثل: حجر، شعلة، قطعة)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'مورد استهلاك مطلوب في الحساب التراكمي',
                    style: TextStyle(fontSize: 13),
                  ),
                  value: isRequiredInCalc,
                  activeColor: AppColors.primaryGold,
                  onChanged: (val) =>
                      setDlgState(() => isRequiredInCalc = val ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_add_column_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
                foregroundColor: Colors.black,
              ),
              onPressed: () {
                final name = colController.text.trim();
                if (name.isNotEmpty && !_resources.contains(name)) {
                  final rawId = idController.text.trim();
                  final id = rawId.isNotEmpty
                      ? rawId
                      : name.toLowerCase().replaceAll(' ', '_');
                  final unit = unitController.text.trim().isNotEmpty
                      ? unitController.text.trim()
                      : null;

                  _saveSnapshotForUndo();
                  setState(() {
                    _resources.add(name);
                    _resourceDefinitions.add(
                      TableResourceDefinition(
                        id: id,
                        displayName: name,
                        unit: unit,
                        isRequiredInCalculation: isRequiredInCalc,
                        displayOrder: _resourceDefinitions.length,
                      ),
                    );
                    _rows = _rows.map((r) {
                      final updatedCosts = Map<String, num>.from(r.costs);
                      updatedCosts.putIfAbsent(name, () => 0);
                      return r.copyWith(costs: updatedCosts);
                    }).toList();
                    _markDirty();
                  });
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('تمت إضافة مورد "$name" بنجاح.'),
                      backgroundColor: AppColors.statusSuccess,
                    ),
                  );
                } else if (_resources.contains(name)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('هذا المورد موجود بالفعل في الجدول.'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }

  /// حذف عمود / مورد من الجدول
  void _promptDeleteColumn(String resource) {
    if (_resources.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يمكن حذف العمود الوحيد في الجدول.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حذف العمود'),
        content: Text(
          'هل أنت متأكد من حذف عمود "$resource" وجميع قيمه في كافة الصفوف؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              _saveSnapshotForUndo();
              setState(() {
                _resources.remove(resource);
                _rows = _rows.map((r) {
                  final updatedCosts = Map<String, num>.from(r.costs)
                    ..remove(resource);
                  final updatedOrig = Map<String, num>.from(r.originalCosts)
                    ..remove(resource);
                  final updatedText = Map<String, String>.from(r.textValues)
                    ..remove(resource);
                  return r.copyWith(
                    costs: updatedCosts,
                    originalCosts: updatedOrig,
                    textValues: updatedText,
                  );
                }).toList();
                _markDirty();
              });
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('تم حذف عمود "$resource" بنجاح.')),
              );
            },
            child: const Text('تأكيد الحذف'),
          ),
        ],
      ),
    );
  }

  /// إعادة تسمية عمود / مورد وتحديث جميع قيم الصفوف المرتبطة به
  void _promptRenameColumn(String oldResource) {
    final renameController = TextEditingController(text: oldResource);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.edit, color: AppColors.primaryGold),
            const SizedBox(width: 8),
            Text('تعديل اسم عمود "$oldResource"'),
          ],
        ),
        content: TextField(
          key: const Key('rename_column_input'),
          controller: renameController,
          decoration: const InputDecoration(
            labelText: 'الاسم الجديد للمورد',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            key: const Key('confirm_rename_column_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGold,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              final newName = renameController.text.trim();
              if (newName.isEmpty || newName == oldResource) {
                Navigator.of(ctx).pop();
                return;
              }
              if (_resources.contains(newName)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('المورد "$newName" موجود بالفعل في الجدول.'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              _saveSnapshotForUndo();
              setState(() {
                final idx = _resources.indexOf(oldResource);
                if (idx != -1) {
                  _resources[idx] = newName;
                }
                _rows = _rows.map((r) {
                  final updatedCosts = Map<String, num>.from(r.costs);
                  if (updatedCosts.containsKey(oldResource)) {
                    final val = updatedCosts.remove(oldResource)!;
                    updatedCosts[newName] = val;
                  }
                  final updatedOrig = Map<String, num>.from(r.originalCosts);
                  if (updatedOrig.containsKey(oldResource)) {
                    final val = updatedOrig.remove(oldResource)!;
                    updatedOrig[newName] = val;
                  }
                  final updatedTexts = Map<String, String>.from(r.textValues);
                  if (updatedTexts.containsKey(oldResource)) {
                    final val = updatedTexts.remove(oldResource)!;
                    updatedTexts[newName] = val;
                  }
                  return r.copyWith(
                    costs: updatedCosts,
                    originalCosts: updatedOrig,
                    textValues: updatedTexts,
                  );
                }).toList();
                _markDirty();
              });
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('تمت إعادة تسمية العمود إلى "$newName" بنجاح.'),
                  backgroundColor: AppColors.statusSuccess,
                ),
              );
            },
            child: const Text('حفظ التعديل'),
          ),
        ],
      ),
    );
  }

  /// إضافة مجموعة أعمدة دفعة واحدة
  void _promptBatchAddColumns() {
    final batchColController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.view_week, color: AppColors.primaryGold),
            SizedBox(width: 8),
            Text('إضافة عدة أعمدة دفعة واحدة'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أدخل أسماء الموارد أو الأعمدة مفصولة بفواصل أو أسطر جديدة:',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('batch_add_columns_input'),
              controller: batchColController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'مثال: رماد، بلور، حديد، خشب',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            key: const Key('confirm_batch_add_columns_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGold,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              final text = batchColController.text.trim();
              if (text.isEmpty) {
                Navigator.of(ctx).pop();
                return;
              }
              final newCols = text
                  .split(RegExp(r'[,،\n]+'))
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty && !_resources.contains(s))
                  .toSet()
                  .toList();

              if (newCols.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'لم يتم إدخال أعمدة جديدة أو الأعمدة مضافة بالفعل.',
                    ),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }

              _saveSnapshotForUndo();
              setState(() {
                _resources.addAll(newCols);
                _rows = _rows.map((r) {
                  final updatedCosts = Map<String, num>.from(r.costs);
                  for (final c in newCols) {
                    updatedCosts.putIfAbsent(c, () => 0);
                  }
                  return r.copyWith(costs: updatedCosts);
                }).toList();
                _markDirty();
              });
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'تمت إضافة ${newCols.length} أعمدة جديدة بنجاح (${newCols.join(", ")}).',
                  ),
                  backgroundColor: AppColors.statusSuccess,
                ),
              );
            },
            child: const Text('إضافة الأعمدة'),
          ),
        ],
      ),
    );
  }

  /// إضافة عدد يحدده المستخدم من الصفوف دفعة واحدة
  void _promptBatchAddRows() {
    final countController = TextEditingController(text: '5');
    final startLevel = _rows.isEmpty
        ? 1
        : (_rows.map((r) => r.level).reduce((a, b) => a > b ? a : b) + 1);
    final startLevelController = TextEditingController(
      text: startLevel.toString(),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.playlist_add, color: AppColors.primaryGold),
            SizedBox(width: 8),
            Text('إضافة عدة صفوف دفعة واحدة'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('batch_add_rows_count_input'),
              controller: countController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'عدد الصفوف المطلوب إضافتها',
                hintText: 'مثلاً: 5 أو 10 أو 50',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('batch_add_rows_start_level_input'),
              controller: startLevelController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'رقم مستوى البداية',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            key: const Key('confirm_batch_add_rows_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGold,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              final count = int.tryParse(countController.text.trim()) ?? 0;
              final start = int.tryParse(startLevelController.text.trim()) ?? 1;

              if (count <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('يرجى إدخال عدد صفوف صحيح أكبر من صفر.'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
                return;
              }

              _saveSnapshotForUndo();
              setState(() {
                for (int i = 0; i < count; i++) {
                  final lvl = start + i;
                  _rows.add(
                    EvolutionTableRow(
                      level: lvl,
                      costs: {for (final r in _resources) r: 0},
                      isConfirmed: true,
                    ),
                  );
                }
                _markDirty();
              });
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'تمت إضافة $count صفوف بنجاح (المستويات من $start إلى ${start + count - 1}).',
                  ),
                  backgroundColor: AppColors.statusSuccess,
                ),
              );
            },
            child: const Text('إضافة الصفوف'),
          ),
        ],
      ),
    );
  }

  /// إعادة ترتيب ونقل صف لأعلى أو لأسفل
  void _moveRow(int fromIndex, int offset) {
    final toIndex = fromIndex + offset;
    if (toIndex < 0 || toIndex >= _rows.length) return;
    _saveSnapshotForUndo();
    setState(() {
      final item = _rows.removeAt(fromIndex);
      _rows.insert(toIndex, item);
      _markDirty();
    });
  }

  /// اعتماد المستويات الناقصة كصفر معتمد صراحة
  void _confirmMissingLevelsAsZero(List<int> missing) {
    if (missing.isEmpty) return;
    setState(() {
      for (final m in missing) {
        if (!_explicitZeroCostLevels.contains(m)) {
          _explicitZeroCostLevels.add(m);
        }
      }
      _markDirty();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم اعتماد المستويات (${missing.join(", ")}) صراحة كمتطلبات صفرية.',
        ),
        backgroundColor: AppColors.statusSuccess,
      ),
    );
  }

  /// البحث والاستبدال الجماعي في الجدول
  void _promptFindAndReplace() {
    final searchCtrl = TextEditingController();
    final replaceCtrl = TextEditingController();
    String selectedCol = 'ALL';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          int matchCount = 0;
          final query = searchCtrl.text.trim();
          if (query.isNotEmpty) {
            for (final r in _rows) {
              final colsToCheck = selectedCol == 'ALL'
                  ? _resources
                  : [selectedCol];
              for (final col in colsToCheck) {
                final costStr = (r.costs[col] ?? 0).toString();
                final textStr = r.textValues[col] ?? '';
                if (costStr == query || textStr == query) {
                  matchCount++;
                }
              }
            }
          }

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.find_replace, color: AppColors.primaryGold),
                SizedBox(width: 8),
                Text('بحث واستبدال جماعي في الجدول'),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedCol,
                    decoration: const InputDecoration(
                      labelText: 'نطاق البحث',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'ALL',
                        child: Text('جميع الأعمدة والموارد'),
                      ),
                      ..._resources.map(
                        (r) =>
                            DropdownMenuItem(value: r, child: Text('عمود: $r')),
                      ),
                    ],
                    onChanged: (val) =>
                        setDlgState(() => selectedCol = val ?? 'ALL'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('find_replace_search_input'),
                    controller: searchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'القيمة المراد البحث عنها',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('find_replace_replacement_input'),
                    controller: replaceCtrl,
                    decoration: const InputDecoration(
                      labelText: 'القيمة البديلة الجديدة',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    query.isEmpty
                        ? 'أدخل القيمة لمعاينة عدد التطابقات.'
                        : 'عدد الخلايا المطابقة: $matchCount خلية.',
                    style: TextStyle(
                      fontSize: 12,
                      color: matchCount > 0
                          ? AppColors.primaryGold
                          : Colors.white60,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إلغاء'),
              ),
              ElevatedButton.icon(
                key: const Key('apply_find_replace_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGold,
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('استبدال الكل'),
                onPressed: matchCount == 0
                    ? null
                    : () {
                        final searchVal = searchCtrl.text.trim();
                        final repVal = replaceCtrl.text.trim();
                        final numRep = num.tryParse(repVal);

                        _saveSnapshotForUndo();
                        setState(() {
                          _rows = _rows.map((r) {
                            final updatedCosts = Map<String, num>.from(r.costs);
                            final updatedText = Map<String, String>.from(
                              r.textValues,
                            );
                            final colsToCheck = selectedCol == 'ALL'
                                ? _resources
                                : [selectedCol];

                            for (final col in colsToCheck) {
                              final costStr = (updatedCosts[col] ?? 0)
                                  .toString();
                              final textStr = updatedText[col] ?? '';

                              if (costStr == searchVal) {
                                if (numRep != null) {
                                  updatedCosts[col] = numRep;
                                  updatedText.remove(col);
                                } else {
                                  updatedCosts[col] = 0;
                                  updatedText[col] = repVal;
                                }
                              } else if (textStr == searchVal) {
                                if (numRep != null) {
                                  updatedCosts[col] = numRep;
                                  updatedText.remove(col);
                                } else {
                                  updatedText[col] = repVal;
                                }
                              }
                            }
                            return r.copyWith(
                              costs: updatedCosts,
                              textValues: updatedText,
                            );
                          }).toList();
                          _markDirty();
                        });
                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('تم استبدال $matchCount خلية بنجاح.'),
                            backgroundColor: AppColors.statusSuccess,
                          ),
                        );
                      },
              ),
            ],
          );
        },
      ),
    );
  }

  /// تعديل قيم عمود جماعياً (ضرب بمعامل، إضافة ثابت، أو تعيين قيمة)
  void _promptBulkAdjustColumn(String resource) {
    String mode = 'multiply';
    final valCtrl = TextEditingController(text: '1.0');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.tune, color: AppColors.primaryGold),
              const SizedBox(width: 8),
              Text('تعديل عمود "$resource" جماعياً'),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  decoration: const InputDecoration(
                    labelText: 'نوع العملية الجماعية',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'multiply',
                      child: Text(
                        'ضرب في معامل (مثال: 1.2 لزيادة 20%، 0.8 لخصم 20%)',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'add',
                      child: Text('إضافة / طرح قيمة ثابتة (+ / -)'),
                    ),
                    DropdownMenuItem(
                      value: 'setConstant',
                      child: Text('تعيين قيمة ثابتة لجميع الصفوف'),
                    ),
                  ],
                  onChanged: (val) =>
                      setDlgState(() => mode = val ?? 'multiply'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('bulk_adjust_value_input'),
                  controller: valCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'القيمة أو المعامل *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('apply_bulk_adjust_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
                foregroundColor: Colors.black,
              ),
              onPressed: () {
                final param = num.tryParse(valCtrl.text.trim());
                if (param == null) return;

                _saveSnapshotForUndo();
                setState(() {
                  _rows = _rows.map((r) {
                    final updatedCosts = Map<String, num>.from(r.costs);
                    final cur = updatedCosts[resource] ?? 0;
                    num newVal = cur;
                    if (mode == 'multiply') {
                      newVal = (cur * param).round();
                    } else if (mode == 'add') {
                      newVal = cur + param;
                      if (newVal < 0) newVal = 0;
                    } else if (mode == 'setConstant') {
                      newVal = param;
                    }
                    updatedCosts[resource] = newVal;
                    return r.copyWith(costs: updatedCosts);
                  }).toList();
                  _markDirty();
                });
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم تطبيق التعديل الجماعي على عمود "$resource" بنجاح.',
                    ),
                    backgroundColor: AppColors.statusSuccess,
                  ),
                );
              },
              child: const Text('تطبيق التعديل'),
            ),
          ],
        ),
      ),
    );
  }

  /// نافذة مركز استيراد البيانات الموحد (نص / JSON / OCR)
  void _showUnifiedImportDialog({int initialTab = 0}) {
    int activeTab = initialTab;
    final textController = TextEditingController();
    final jsonController = TextEditingController();
    final milestoneNameController = TextEditingController(
      text: _milestoneResourceNameController.text.trim().isNotEmpty
          ? _milestoneResourceNameController.text.trim()
          : SeedTitan300TableData.defaultMilestoneResourceName,
    );
    String? dialogError;
    String? dialogOcrSuccessMessage;
    bool isDialogExtracting = false;
    ExtractedTableCandidate? dialogCandidate;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.input_rounded,
                    color: AppColors.primaryGold,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'مركز استيراد البيانات الموحد',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // التبويبات الثلاثة الرئيسية البارزة مع مفاتيح واضحة
              Container(
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.primaryGold.withValues(alpha: 0.3),
                  ),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        key: const Key('unified_import_tab_text'),
                        onTap: () => setDialogState(() {
                          activeTab = 0;
                          dialogError = null;
                        }),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: activeTab == 0
                                ? AppColors.primaryGold
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.paste,
                                size: 16,
                                color: activeTab == 0
                                    ? Colors.black
                                    : Colors.white70,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'لصق نص',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: activeTab == 0
                                      ? Colors.black
                                      : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: InkWell(
                        key: const Key('unified_import_tab_json'),
                        onTap: () => setDialogState(() {
                          activeTab = 1;
                          dialogError = null;
                        }),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: activeTab == 1
                                ? AppColors.primaryGold
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.data_object,
                                size: 16,
                                color: activeTab == 1
                                    ? Colors.black
                                    : Colors.white70,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'JSON',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: activeTab == 1
                                      ? Colors.black
                                      : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: InkWell(
                        key: const Key('unified_import_tab_image'),
                        onTap: () => setDialogState(() {
                          activeTab = 2;
                          dialogError = null;
                        }),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: activeTab == 2
                                ? AppColors.primaryGold
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.image_search,
                                size: 16,
                                color: activeTab == 2
                                    ? Colors.black
                                    : Colors.white70,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'صورة',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: activeTab == 2
                                      ? Colors.black
                                      : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // --- التبويب 0: لصق نص مجدول ---
                  if (activeTab == 0) ...[
                    const Text(
                      'ألصق نص جدول منسقاً بعلامات جدولة (Excel / Sheets)، أو خطوط رأسية (|)، أو فواصل (CSV):\n'
                      '• السطر الأول يمكن أن يحتوي على ترويسة أسماء الموارد أو يبدأ بالبيانات مباشرة.\n'
                      '• العمود الأول يمثل رقم المستوى تلقائياً، والأعمدة التالية تمثل التكاليف.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 300,
                          child: TextField(
                            key: const Key('dialog_text_milestone_name_input'),
                            controller: milestoneNameController,
                            decoration: const InputDecoration(
                              labelText:
                                  'اسم المورد المفصلي للمستويات (10..300)',
                              hintText: 'مورد مفصلي',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('load_sample_tsv_btn'),
                          onPressed: () {
                            setDialogState(() {
                              textController.text = "المستوى\tلهب\tمورد مفصلي\n1\t0\t0\n2\t90\t0\n3\t99\t0\n10\t198\t30";
                              dialogError = null;
                            });
                          },
                          icon: const Icon(Icons.playlist_add, size: 16),
                          label: const Text(
                            'تحميل نموذج تجريبي (TSV)',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('pasted_text_input_field'),
                      controller: textController,
                      maxLines: 8,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                      decoration: const InputDecoration(
                        labelText: 'ألصق النص المجدول هنا *',
                        hintText: "المستوى\tلهب\tذهب\n1\t90\t500\n2\t100\t600",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],

                  // --- التبويب 1: استيراد JSON ---
                  if (activeTab == 1) ...[
                    const Text(
                      'استيراد بيانات المستويات من JSON (1 إلى 300)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.primaryGold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'يدعم هذا المعالج استيراد بيانات المستويات من JSON مباشرة (عام أو مارد 1-300):\n'
                      '• يدعم مصفوفة الكائنات العادية [{"level": 1, "resourceA": 100}].\n'
                      '• يدعم بنية المارد 300 واستخراج gold_cost وفصل المورد المفصلي تلقائياً.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 300,
                          child: TextField(
                            key: const Key('dialog_milestone_name_input'),
                            controller: milestoneNameController,
                            decoration: const InputDecoration(
                              labelText:
                                  'اسم المورد المفصلي للمستويات (10..300)',
                              hintText: 'مورد مفصلي',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('load_seed_json_btn'),
                          onPressed: () {
                            setDialogState(() {
                              jsonController.text = jsonEncode(
                                SeedTitan300TableData.exportToJsonRecords(),
                              );
                              dialogError = null;
                            });
                          },
                          icon: const Icon(
                            Icons.file_download_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'تحميل بيانات 1-300 الجاهزة',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('json_input_field'),
                      controller: jsonController,
                      maxLines: 8,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                      decoration: const InputDecoration(
                        labelText: 'ألصق بيانات JSON هنا *',
                        hintText: '[{"level": 1, "gold_cost": 0}, ...]',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],

                  // --- التبويب 2: صورة جدول (OCR) ---
                  if (activeTab == 2) ...[
                    const Text(
                      'استيراد واستخراج بيانات الجداول من الصور باستخدام التعرف الضوئي (OCR):',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.primaryGold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '• يدعم صور الجداول (PNG, JPG, WebP) مع تحليل الأرقام والنسب المئوية.\n'
                      '• يمكنك قص منطقة الجدول بدقة لتحسين جودة الاستخراج.\n'
                      '• يتم نقل البيانات المستخرجة إلى محرر الجدول للمراجعة والتعديل قبل الاعتماد دون حفظ تلقائي.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_uploadedImageBytes == null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.blueGrey.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.blueGrey.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 48,
                              color: Colors.white70,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'لم يتم اختيار صورة بعد. اختر صورة جدول من جهازك للبدء.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              key: const Key('dialog_pick_image_btn'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryGold,
                                foregroundColor: Colors.black,
                              ),
                              onPressed: () async {
                                final res = await _imagePickerService
                                    .pickImage();
                                if (res.isSuccess && res.bytes != null) {
                                  setState(() {
                                    _uploadedImageBytes = res.bytes;
                                    _imageFileName =
                                        res.fileName ?? 'table_reference.png';
                                    _fileSizeKb = res.fileSizeKb;
                                    _processState = ImageExtractionProcessState
                                        .imageSelected;
                                    _extractionErrorMessage = null;
                                    _showImagePreview = true;
                                    if (_tableNameController.text
                                            .trim()
                                            .isEmpty &&
                                        res.fileName != null) {
                                      final dotIdx = res.fileName!.lastIndexOf(
                                        '.',
                                      );
                                      _tableNameController.text = dotIdx > 0
                                          ? res.fileName!.substring(0, dotIdx)
                                          : res.fileName!;
                                    }
                                  });
                                  setDialogState(() {
                                    dialogError = null;
                                    dialogOcrSuccessMessage =
                                        'تم اختيار الصورة "${res.fileName}" بنجاح (${res.fileSizeKb.toStringAsFixed(1)} KB).';
                                  });
                                } else if (res.errorMessageArabic != null &&
                                    !res.errorMessageArabic!.contains(
                                      'إلغاء',
                                    )) {
                                  setDialogState(
                                    () => dialogError = res.errorMessageArabic,
                                  );
                                }
                              },
                              icon: const Icon(Icons.upload_file, size: 18),
                              label: const Text(
                                'اختيار صورة جدول من الجهاز',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // معاينة الصورة وإجراءات الاستخراج
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.primaryGold.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.memory(
                                    _uploadedImageBytes!,
                                    width: 75,
                                    height: 75,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _imageFileName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'الحجم: ${_fileSizeKb.toStringAsFixed(1)} KB',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.white70,
                                        ),
                                      ),
                                      if (dialogCandidate != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'تم استخراج ${dialogCandidate!.totalRowsCount} صفاً (درجة الثقة: ${(dialogCandidate!.confidenceScore * 100).toInt()}%)',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.greenAccent,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key('dialog_repick_image_btn'),
                                  onPressed: isDialogExtracting
                                      ? null
                                      : () async {
                                          final res = await _imagePickerService
                                              .pickImage();
                                          if (res.isSuccess &&
                                              res.bytes != null) {
                                            setState(() {
                                              _uploadedImageBytes = res.bytes;
                                              _imageFileName =
                                                  res.fileName ??
                                                  'table_reference.png';
                                              _fileSizeKb = res.fileSizeKb;
                                              _processState =
                                                  ImageExtractionProcessState
                                                      .imageSelected;
                                            });
                                            setDialogState(() {
                                              dialogCandidate = null;
                                              dialogError = null;
                                              dialogOcrSuccessMessage =
                                                  'تم تحديث الصورة: ${res.fileName}';
                                            });
                                          }
                                        },
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text(
                                    'تغيير الصورة',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('dialog_crop_image_btn'),
                                  onPressed: isDialogExtracting
                                      ? null
                                      : () async {
                                          final cropResult =
                                              await ImageCropperDialog.show(
                                                context,
                                                imageBytes:
                                                    _uploadedImageBytes!,
                                                fileName: _imageFileName,
                                              );
                                          if (cropResult != null &&
                                              cropResult
                                                  .croppedBytes
                                                  .isNotEmpty) {
                                            setState(() {
                                              _uploadedImageBytes =
                                                  cropResult.croppedBytes;
                                            });
                                            setDialogState(() {
                                              dialogCandidate = null;
                                              dialogOcrSuccessMessage = 'تم قص وتحديد منطقة الجدول بنجاح.';
                                            });
                                          }
                                        },
                                  icon: const Icon(Icons.crop, size: 16),
                                  label: const Text(
                                    'قص وتحديد الجدول',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                ElevatedButton.icon(
                                  key: const Key('dialog_run_ocr_btn'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.pink.shade700,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: isDialogExtracting
                                      ? null
                                      : () async {
                                          setDialogState(() {
                                            isDialogExtracting = true;
                                            dialogError = null;
                                            dialogOcrSuccessMessage = null;
                                          });
                                          try {
                                            final cand = await _extractionEngine
                                                .extractTableFromImage(
                                                  imageBytes:
                                                      _uploadedImageBytes!,
                                                  fileName: _imageFileName,
                                                  hintText:
                                                      '${_tableNameController.text} ${_evolutionTypeController.text}',
                                                );
                                            if (cand.hasError ||
                                                (cand.extractedRows.isEmpty &&
                                                    cand.confidenceScore ==
                                                        0.0)) {
                                              setDialogState(() {
                                                isDialogExtracting = false;
                                                dialogError =
                                                    cand.errorMessage ??
                                                    cand.rawOcrText;
                                              });
                                            } else {
                                              setDialogState(() {
                                                isDialogExtracting = false;
                                                dialogCandidate = cand;
                                                dialogOcrSuccessMessage =
                                                    'تم استخراج ${cand.totalRowsCount} صفاً بنجاح (درجة الثقة: ${(cand.confidenceScore * 100).toInt()}%). انقر على "تطبيق البيانات في المحرر" لمراجعتها.';
                                              });
                                            }
                                          } catch (e) {
                                            setDialogState(() {
                                              isDialogExtracting = false;
                                              dialogError =
                                                  'خطأ أثناء استخراج البيانات: $e';
                                            });
                                          }
                                        },
                                  icon: isDialogExtracting
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.auto_awesome,
                                          size: 16,
                                        ),
                                  label: Text(
                                    isDialogExtracting
                                        ? 'جارٍ التحليل...'
                                        : 'تشغيل استخراج OCR الآن',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],

                  if (dialogOcrSuccessMessage != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.greenAccent),
                      ),
                      child: Text(
                        dialogOcrSuccessMessage!,
                        style: const TextStyle(
                          color: Colors.greenAccent,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],

                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Text(
                        dialogError!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            if (activeTab == 0)
              ElevatedButton.icon(
                key: const Key('confirm_text_import_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGold,
                  foregroundColor: Colors.black,
                ),
                onPressed: () {
                  final raw = textController.text.trim();
                  if (raw.isEmpty) {
                    setDialogState(
                      () => dialogError = 'يرجى لصق النص المجدول أولاً.',
                    );
                    return;
                  }
                  final milestoneName =
                      milestoneNameController.text.trim().isNotEmpty
                      ? milestoneNameController.text.trim()
                      : SeedTitan300TableData.defaultMilestoneResourceName;

                  final result =
                      UnifiedTableDataImportService.importFromDelimitedText(
                        raw,
                        milestoneResourceName: milestoneName,
                        tableName: _tableNameController.text.trim().isNotEmpty
                            ? _tableNameController.text.trim()
                            : null,
                      );

                  if (!result.isValid || result.table == null) {
                    setDialogState(
                      () => dialogError = result.errors.isNotEmpty
                          ? result.errors.join('\n')
                          : 'فشل تحليل النص المجدول.',
                    );
                    return;
                  }

                  Navigator.of(ctx).pop();
                  _saveSnapshotForUndo();

                  setState(() {
                    _rows = List<EvolutionTableRow>.from(result.table!.rows);
                    _resources = List<String>.from(result.table!.resources);
                    _milestoneResourceNameController.text = milestoneName;
                    if (_tableNameController.text.trim().isEmpty) {
                      _tableNameController.text = result.table!.tableName;
                    }
                    _processState = ImageExtractionProcessState.completed;
                    _hasUnsavedChanges = true;
                  });

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'تم استيراد ${result.rows.length} مستوى بنجاح من النص (الموارد: ${_resources.join("، ")}).',
                      ),
                      backgroundColor: AppColors.statusSuccess,
                    ),
                  );
                },
                icon: const Icon(Icons.check, size: 18),
                label: const Text('استيراد وتطبيق النص'),
              ),
            if (activeTab == 1)
              ElevatedButton.icon(
                key: const Key('confirm_json_import_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGold,
                  foregroundColor: Colors.black,
                ),
                onPressed: () {
                  final rawText = jsonController.text.trim();
                  if (rawText.isEmpty) {
                    setDialogState(
                      () => dialogError = 'يرجى لصق بيانات JSON أو النقر على "تحميل بيانات 1-300 الجاهزة".',
                    );
                    return;
                  }

                  final milestoneName =
                      milestoneNameController.text.trim().isNotEmpty
                      ? milestoneNameController.text.trim()
                      : SeedTitan300TableData.defaultMilestoneResourceName;

                  final result = UnifiedTableDataImportService.importFromJson(
                    rawText,
                    milestoneResourceName: milestoneName,
                    tableName: _tableNameController.text.trim().isNotEmpty
                        ? _tableNameController.text.trim()
                        : SeedTitan300TableData.tableName,
                  );

                  if (!result.isValid || result.table == null) {
                    setDialogState(
                      () => dialogError = result.errors.isNotEmpty
                          ? result.errors.join('\n')
                          : 'بيانات JSON غير صالحة.',
                    );
                    return;
                  }

                  Navigator.of(ctx).pop();
                  _saveSnapshotForUndo();

                  setState(() {
                    _rows = List<EvolutionTableRow>.from(result.table!.rows);
                    _resources = List<String>.from(result.table!.resources);
                    _milestoneResourceNameController.text = milestoneName;

                    if (_tableNameController.text.trim().isEmpty) {
                      _tableNameController.text = result.table!.tableName;
                    }
                    if (_evolutionTypeController.text.trim().isEmpty) {
                      _evolutionTypeController.text = 'تطوير المارد بالتخفيض';
                    }
                    final ayooshCat = _categories
                        .where((c) => c.id == SeedTitan300TableData.categoryId)
                        .firstOrNull;
                    if (ayooshCat != null) {
                      _selectedCategoryId = ayooshCat.id;
                    }
                    if (_keywordsController.text.trim().isEmpty) {
                      _keywordsController.text = SeedTitan300TableData
                          .tableKeywords
                          .join(', ');
                    }
                    _processState = ImageExtractionProcessState.completed;
                    _hasUnsavedChanges = true;
                  });

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'تم استيراد ${result.table!.rows.length} مستوى بنجاح (${result.milestoneLevels.length} مستوى مفصلي، الموارد: ${_resources.join("، ")}).',
                      ),
                      backgroundColor: result.warnings.isNotEmpty
                          ? Colors.orange
                          : AppColors.statusSuccess,
                    ),
                  );
                },
                icon: const Icon(Icons.check, size: 18),
                label: const Text('استيراد وتطبيق على الجدول'),
              ),
            if (activeTab == 2)
              ElevatedButton.icon(
                key: const Key('confirm_image_ocr_import_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGold,
                  foregroundColor: Colors.black,
                ),
                onPressed: dialogCandidate == null
                    ? null
                    : () {
                        final cand = dialogCandidate!;
                        Navigator.of(ctx).pop();
                        _saveSnapshotForUndo();

                        setState(() {
                          if (_tableNameController.text.trim().isEmpty) {
                            _tableNameController.text = cand.detectedTableName;
                          }
                          if (_evolutionTypeController.text.trim().isEmpty) {
                            _evolutionTypeController.text =
                                cand.detectedEvolutionType;
                          }
                          _resources = List<String>.from(
                            cand.detectedResources,
                          );
                          _selectedLevelMeaning = cand.detectedLevelMeaning;
                          _rates = List<EvolutionRate>.from(cand.detectedRates);
                          _rows = List<EvolutionTableRow>.from(
                            cand.extractedRows,
                          );
                          if (cand.detectedDiscountPercentage != null &&
                              cand.detectedDiscountPercentage! > 0) {
                            _originalDiscountPercentage =
                                cand.detectedDiscountPercentage;
                          }
                          _processState = ImageExtractionProcessState.completed;
                          _hasUnsavedChanges = true;
                        });

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'تم نقل ${cand.totalRowsCount} صفاً بنجاح إلى المحرر للمراجعة قبل الحفظ والاعتماد.',
                            ),
                            backgroundColor: AppColors.statusSuccess,
                          ),
                        );
                      },
                icon: const Icon(Icons.check, size: 18),
                label: const Text('تطبيق البيانات في المحرر للمراجعة'),
              ),
          ],
        ),
      ),
    );
  }

  /// نافذة استيراد بيانات المستويات 1 إلى 300 من ملف أو نص JSON (متوافقة بالكامل)
  void _showJsonImportDialog() => _showUnifiedImportDialog(initialTab: 1);

  // --- اختيار صورة من الجهاز ---
  Future<void> _pickImageFromDevice() async {
    try {
      final res = await _imagePickerService.pickImage();
      if (res.isSuccess && res.bytes != null) {
        setState(() {
          _uploadedImageBytes = res.bytes;
          _imageFileName =
              res.fileName ?? 'table_image.${res.extension ?? "png"}';
          _fileSizeKb = res.fileSizeKb;
          _processState = ImageExtractionProcessState.imageSelected;
          _extractionErrorMessage = null;
          _showImagePreview = true;
          _markDirty();

          if (_tableNameController.text.trim().isEmpty &&
              res.fileName != null) {
            final dotIdx = res.fileName!.lastIndexOf('.');
            final base = dotIdx > 0
                ? res.fileName!.substring(0, dotIdx)
                : res.fileName!;
            _tableNameController.text = base;
          }
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'تم اختيار الصورة "$_imageFileName" بنجاح. انقر على "استخراج البيانات من الصورة الآن".',
              ),
              backgroundColor: AppColors.statusSuccess,
            ),
          );
        }
      } else if (res.errorMessageArabic != null &&
          !res.errorMessageArabic!.contains('إلغاء')) {
        setState(() {
          _extractionErrorMessage = res.errorMessageArabic;
          _processState = ImageExtractionProcessState.failed;
        });
      }
    } catch (e) {
      setState(() {
        _extractionErrorMessage = 'خطأ أثناء اختيار الصورة: $e';
        _processState = ImageExtractionProcessState.failed;
      });
    }
  }

  // --- تشغيل استخراج البيانات التلقائي من الصورة ---
  Future<void> _extractFromImage() async {
    final bytes = _uploadedImageBytes;
    if (bytes == null) {
      setState(() {
        _extractionErrorMessage =
            'يرجى اختيار صورة من جهازك أولاً لبدء التحليل.';
        _processState = ImageExtractionProcessState.failed;
      });
      return;
    }

    setState(() {
      _isExtracting = true;
      _processState = ImageExtractionProcessState.analyzing;
      _extractionErrorMessage = null;
    });

    try {
      final candidate = await _extractionEngine.extractTableFromImage(
        imageBytes: bytes,
        fileName: _imageFileName,
        hintText:
            '${_tableNameController.text} ${_evolutionTypeController.text}',
      );

      if (candidate.hasError ||
          (candidate.extractedRows.isEmpty &&
              candidate.confidenceScore == 0.0)) {
        setState(() {
          _isExtracting = false;
          _processState = ImageExtractionProcessState.failed;
          _extractionErrorMessage =
              candidate.errorMessage ?? candidate.rawOcrText;
        });
        return;
      }

      setState(() {
        if (_tableNameController.text.trim().isEmpty) {
          _tableNameController.text = candidate.detectedTableName;
        }
        if (_evolutionTypeController.text.trim().isEmpty) {
          _evolutionTypeController.text = candidate.detectedEvolutionType;
        }
        _resources = List<String>.from(candidate.detectedResources);
        _selectedLevelMeaning = candidate.detectedLevelMeaning;
        _rates = List<EvolutionRate>.from(candidate.detectedRates);
        _rows = List<EvolutionTableRow>.from(candidate.extractedRows);
        if (candidate.detectedDiscountPercentage != null &&
            candidate.detectedDiscountPercentage! > 0) {
          _originalDiscountPercentage = candidate.detectedDiscountPercentage;
        }
        _isExtracting = false;
        _processState = ImageExtractionProcessState.completed;
        _hasUnsavedChanges = true;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم استخراج ${candidate.totalRowsCount} صفاً بنجاح (درجة الثقة: ${(candidate.confidenceScore * 100).toInt()}%). '
              '${candidate.unconfirmedCount > 0 ? "توجد ${candidate.unconfirmedCount} خلايا بحاجة للمراجعة." : "جميع البيانات مؤكدة."}',
            ),
            backgroundColor: candidate.unconfirmedCount > 0
                ? Colors.orange
                : AppColors.statusSuccess,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isExtracting = false;
        _processState = ImageExtractionProcessState.failed;
        _extractionErrorMessage = 'خطأ في استخراج البيانات: $e';
      });
    }
  }

  // --- نسخ قيمة خلية إلى الصف التالي مع تحديث القيم التابعة دون تكرار الحساب ---
  void _copyResourceToNextRow(int rowIndex, String resourceName) {
    if (rowIndex + 1 >= _rows.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يوجد صف تالٍ للنسخ إليه.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final sourceRow = _rows[rowIndex];
    final targetRow = _rows[rowIndex + 1];
    final sourceVal = sourceRow.costs[resourceName];
    final sourceText = sourceRow.textValues[resourceName];

    final updatedCosts = Map<String, num>.from(targetRow.costs);
    final updatedText = Map<String, String>.from(targetRow.textValues);

    if (sourceVal != null) {
      updatedCosts[resourceName] = sourceVal;
      updatedText.remove(resourceName);
    } else if (sourceText != null) {
      updatedCosts.remove(resourceName);
      updatedText[resourceName] = sourceText;
    }

    // تحديث القيمة الأصلية المناظرة إن كانت نسبة الخصم معروفة دون تكرار أو مضاعفة
    final updatedOrig = Map<String, num>.from(targetRow.originalCosts);
    if (_originalDiscountPercentage != null &&
        _originalDiscountPercentage! > 0 &&
        sourceVal != null) {
      final factor = 1.0 - (_originalDiscountPercentage! / 100.0);
      if (factor > 0) {
        updatedOrig[resourceName] = (sourceVal / factor).round();
      }
    }

    setState(() {
      _rows[rowIndex + 1] = targetRow.copyWith(
        costs: updatedCosts,
        originalCosts: updatedOrig,
        textValues: updatedText,
        isConfirmed: true,
      );
      _markDirty();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم نسخ قيمة $resourceName (${sourceRow.formatResourceDisplay(resourceName)}) إلى مستوى ${targetRow.level} وتحديث القيم المرتبطة بنجاح.',
        ),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  // --- استعادة القيمة الأصلية بنسبة 100% ---
  Future<void> _restoreTo100Percent() async {
    // التمييز الصارم: إذا كانت نسبة التخفيض غير معروفة، لا نخمن ولا نفترض 100% تلقائياً
    double discount = _originalDiscountPercentage ?? 0.0;
    if (discount <= 0.0) {
      final entered = await _promptForDiscountPercentage();
      if (entered == null || entered <= 0.0) {
        return;
      }
      discount = entered;
      setState(() => _originalDiscountPercentage = discount);
    }

    final factor = 1.0 - (discount / 100.0);
    if (factor <= 0) return;

    setState(() {
      _rows = _rows.map((row) {
        final restoredCosts = <String, num>{};
        final savedOriginals = Map<String, num>.from(row.originalCosts);

        row.costs.forEach((res, val) {
          // الحالة 1: القيمة الأصلية محفوظة مسبقاً بدقة
          if (row.originalCosts.containsKey(res) &&
              row.originalCosts[res]! > 0) {
            restoredCosts[res] = row.originalCosts[res]!;
          } else {
            // الحالة 2: الحساب الدقيق = القيمة الظاهرة ÷ (1 - نسبة الخصم)
            final original = (val / factor).round();
            restoredCosts[res] = original;
            savedOriginals[res] = original;
          }
        });

        return row.copyWith(
          costs: restoredCosts,
          originalCosts: savedOriginals,
          isConfirmed: true,
        );
      }).toList();
      _markDirty();
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم إرجاع كافة قيم الجدول إلى 100% الأصلية بناءً على نسبة تخفيض ${discount.toInt()}%.',
          ),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  // --- نافذة طلب نسبة التخفيض عند جهلها ---
  Future<double?> _promptForDiscountPercentage() async {
    final controller = TextEditingController(text: '20');
    return showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.percent_rounded, color: AppColors.primaryGold),
            SizedBox(width: 8),
            Text('تحديد نسبة التخفيض الأصلية'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'لا توجد نسبة تخفيض أو قيمة أصلية معروفة مسبقاً لهذا الجدول.\n'
              'يرجى إدخال نسبة التخفيض التي تظهر بها الأرقام في الصورة (مثلاً: 20% لتكون الأرقام 80% من الأصل) لاستعادة قيم 100% بدقة:',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'نسبة التخفيض %',
                hintText: 'مثال: 20',
                suffixText: '%',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGold,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              final val = double.tryParse(controller.text.trim());
              if (val != null && val > 0 && val < 100) {
                Navigator.of(ctx).pop(val);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('يرجى إدخال نسبة صحيحة بين 1% و 99%'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            child: const Text('استعادة إلى 100%'),
          ),
        ],
      ),
    );
  }

  // --- إضافة صف يدوي جديد ---
  void _addNewRow() {
    final nextLevel = _rows.isEmpty
        ? 1
        : (_rows.map((r) => r.level).reduce((a, b) => a > b ? a : b) + 1);
    final costs = <String, num>{for (final r in _resources) r: 0};
    setState(() {
      _rows.add(
        EvolutionTableRow(
          level: nextLevel,
          costs: costs,
          isMilestone: false,
          isConfirmed: true,
        ),
      );
      _markDirty();
    });
  }

  // --- التحقق من صحة واكتمال الجدول ---
  Map<String, dynamic> _validateTable() {
    // 1. تجميع الصفوف حسب المستوى
    final rowsByLevel = <int, List<EvolutionTableRow>>{};
    for (final r in _rows) {
      rowsByLevel.putIfAbsent(r.level, () => []).add(r);
    }

    final suspiciousDuplicates = <int>[]; // تكرار لنفس المورد
    final validAdditionalDuplicates =
        <int>[]; // تكرار بموارد إضافية مختلفة (مقبول ومعتمد)
    final duplicateDetails = <Map<String, dynamic>>[];

    rowsByLevel.forEach((level, levelRows) {
      if (levelRows.length > 1) {
        final seenResources = <String>{};
        bool hasConflict = false;
        String? conflictResource;

        for (final r in levelRows) {
          for (final res in r.costs.keys) {
            if (seenResources.contains(res)) {
              hasConflict = true;
              conflictResource = res;
              break;
            }
            seenResources.add(res);
          }
          if (hasConflict) break;
        }

        if (hasConflict) {
          suspiciousDuplicates.add(level);
          duplicateDetails.add({
            'level': level,
            'isSuspicious': true,
            'resource': conflictResource,
            'message':
                'تكرار مشبوه لنفس المورد ($conflictResource) عند المستوى $level',
          });
        } else {
          validAdditionalDuplicates.add(level);
          duplicateDetails.add({
            'level': level,
            'isSuspicious': false,
            'resources': seenResources.toList(),
            'message':
                'متطلب موارد إضافية (${seenResources.join(", ")}) عند المستوى $level (مدمج ومعتمد)',
          });
        }
      }
    });

    // 2. كشف الفجوات في تسلسل المستويات (المستويات الناقصة)
    final missingLevels = <int>[];
    if (_rows.isNotEmpty) {
      final levels = _rows.map((r) => r.level).toSet();
      final minL = levels.reduce((a, b) => a < b ? a : b);
      final maxL = levels.reduce((a, b) => a > b ? a : b);

      for (int l = minL; l <= maxL; l++) {
        if (!levels.contains(l) && !_explicitZeroCostLevels.contains(l)) {
          missingLevels.add(l);
        }
      }
    }

    final unconfirmed = _rows.where((r) => !r.isConfirmed).length;
    final milestones = _rows.where((r) => r.isMilestone).length;

    return {
      'hasDuplicates': suspiciousDuplicates.isNotEmpty,
      'duplicateLevels': suspiciousDuplicates,
      'hasSuspiciousDuplicates': suspiciousDuplicates.isNotEmpty,
      'suspiciousDuplicates': suspiciousDuplicates,
      'hasValidAdditionalDuplicates': validAdditionalDuplicates.isNotEmpty,
      'validAdditionalDuplicates': validAdditionalDuplicates,
      'hasMissingLevels': missingLevels.isNotEmpty,
      'missingLevels': missingLevels,
      'duplicateDetails': duplicateDetails,
      'unconfirmedCount': unconfirmed,
      'milestonesCount': milestones,
      'totalRows': _rows.length,
    };
  }

  // --- حفظ الجدول بالوضع المطلوب (لا يتم الحفظ إلا بعد ضغط زر الحفظ صراحة) ---
  Future<void> _saveTable(EvolutionTableStatus targetStatus) async {
    final name = _tableNameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال اسم الجدول'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final val = _validateTable();
    final missing = val['missingLevels'] as List<int>;
    final suspicious = val['suspiciousDuplicates'] as List<int>;

    if (suspicious.isNotEmpty && targetStatus != EvolutionTableStatus.draft) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange),
              SizedBox(width: 8),
              Text('تنبيه تكرار مشبوه في المستويات'),
            ],
          ),
          content: Text(
            'يوجد تكرار مشبوه لنفس المورد عند المستويات (${suspicious.join(", ")}). '
            'هل تود المتابعة والاعتماد مع دمج البيانات، أم التراجع لتصحيح التكرار؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تراجع للتصحيح'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.black,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('متابعة واعتماد'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    if (missing.isNotEmpty && targetStatus != EvolutionTableStatus.draft) {
      if (!mounted) return;
      final confirmZero = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.help_outline, color: AppColors.primaryGold),
              SizedBox(width: 8),
              Text('مستويات ناقصة في الجدول'),
            ],
          ),
          content: Text(
            'المستويات (${missing.join(", ")}) غير موجودة في البيانات. '
            'هل هذه المستويات متطلباتها وتكلفتها صفر (مجانية) بشكل معتمد صراحة؟\n\n'
            'في حال تأكيدك، سيتم تسجيلها كصفر معتمد في الجدول ومحرك الحسابات.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تراجع لتعديل البيانات'),
            ),
            ElevatedButton(
              key: const Key('dialog_confirm_missing_as_zero_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
                foregroundColor: Colors.black,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('نعم، متطلباتها صفر'),
            ),
          ],
        ),
      );
      if (confirmZero == true) {
        _confirmMissingLevelsAsZero(missing);
      } else {
        return;
      }
    }

    final currentUserId = SupabaseAuthService.instance.currentSession.userId;
    final now = DateTime.now().toUtc();

    final keywords = _keywordsController.text
        .split(RegExp(r'[,،\n]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final synonyms = _synonymsController.text
        .split(RegExp(r'[,،\n]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final publisherName = _publisherController.text.trim().isNotEmpty
        ? _publisherController.text.trim()
        : 'الموقع';
    final sourceUrl = _sourceUrlController.text.trim().isNotEmpty
        ? _sourceUrlController.text.trim()
        : null;

    // مزامنة تعريفات الموارد مع الأعمدة الحالية
    final finalResDefs = <TableResourceDefinition>[];
    for (final res in _resources) {
      final existing = _resourceDefinitions
          .where((d) => d.displayName == res || d.id == res)
          .firstOrNull;
      if (existing != null) {
        finalResDefs.add(existing);
      } else {
        finalResDefs.add(TableResourceDefinition(id: res, displayName: res));
      }
    }
    final sortOrder = int.tryParse(_sortOrderController.text.trim()) ?? 0;
    final targetKingdomNumbers = _targetKingdomsController.text
        .split(RegExp(r'[,،\s]+'))
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .where((n) => n >= 1)
        .toList();
    final targetPlayerIds = _targetPlayersController.text
        .split(RegExp(r'[,،\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final table = EvolutionTable(
      id: widget.initialTable?.id ?? 'table_${now.millisecondsSinceEpoch}',
      categoryId: _selectedCategoryId,
      tableName: name,
      evolutionType: _evolutionTypeController.text.trim().isNotEmpty
          ? _evolutionTypeController.text.trim()
          : 'تطوير',
      publisherName: publisherName,
      sourceUrl: sourceUrl,
      description: _descriptionController.text.trim(),
      keywords: keywords,
      synonyms: synonyms,
      imageFileName: _imageFileName,
      status: targetStatus,
      levelMeaning: _selectedLevelMeaning,
      resources: _resources,
      rates: _rates,
      rows: _rows,
      explicitZeroCostLevels: _explicitZeroCostLevels,
      originalDiscountPercentage: _originalDiscountPercentage,
      resourceDefinitions: finalResDefs,
      fieldDefinitions: _fieldDefinitions,
      supportedCalculationMethods: _supportedCalculationMethods,
      sortOrder: sortOrder,
      targetKingdomNumbers: targetKingdomNumbers,
      targetPlayerIds: targetPlayerIds,
      schemaVersion: 2,
      createdAt: widget.initialTable?.createdAt ?? now,
      updatedAt: now,
      ownerUserId: widget.initialTable?.ownerUserId ?? currentUserId,
    );

    // التحقق من اكتمال وصحة تعريف الجدول قبل الاعتماد والنشر
    final validationErrors = table.validateDefinition();
    if (validationErrors.isNotEmpty &&
        targetStatus == EvolutionTableStatus.published) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'لا يمكن نشر الجدول:\n${validationErrors.join("\n")}',
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    try {
      final knowledgeRepo = KnowledgeRepositoryFactory.create();
      final hasValidUuid = SupabaseKnowledgeRepository.isValidUuid(
        currentUserId,
      );
      final isRealCloudAuthed =
          knowledgeRepo is SupabaseKnowledgeRepository &&
          knowledgeRepo.isCloudAvailable &&
          hasValidUuid;

      // 1. حفظ بيانات الجدول محلياً/سحابياً في المستودع أولاً لضمان عدم ضياع التعديلات
      await widget.repository.saveTable(table);
      if (targetStatus == EvolutionTableStatus.published) {
        await widget.repository.publishTableVersion(
          table.id,
          changelog: 'نشر من محرر جداول التطوير',
        );
      }

      // 2. معالجة حفظ المنشور ورفع الصورة
      String? storagePath;
      if (isRealCloudAuthed && _uploadedImageBytes != null) {
        final ext = _imageFileName.contains('.')
            ? _imageFileName.split('.').last.toLowerCase()
            : 'png';
        final uploadRes = await knowledgeRepo.uploadImage(
          bytes: _uploadedImageBytes!,
          fileName: _imageFileName,
          postId: table.id,
          extension: ext,
        );
        if (uploadRes.isSuccess) {
          storagePath = uploadRes.storagePath;
        }
      }

      if (knowledgeRepo is SupabaseKnowledgeRepository) {
        final post = KnowledgePost(
          id: 'post_${table.id}',
          title: table.tableName,
          description: table.description ?? '',
          publisherName: publisherName,
          categoryId: table.categoryId,
          contentType: KnowledgeContentType.evolutionTable,
          tableId: table.id,
          workingTable: table,
          keywords: keywords,
          status: targetStatus,
          imageFileName: _imageFileName,
          imageFingerprint: storagePath != null ? 'storage:$storagePath' : null,
          originalDiscountPercentage: _originalDiscountPercentage,
          rawOcrText: _extractionErrorMessage ?? '',
          createdAt: table.createdAt,
          updatedAt: now,
          ownerUserId: isRealCloudAuthed ? currentUserId : 'local_owner',
        );

        if (targetStatus == EvolutionTableStatus.published &&
            !isRealCloudAuthed) {
          // حفظ محلي كمسودة آمنة عند غياب جلسة سحابية موثقة
          final draftPost = post.copyWith(status: EvolutionTableStatus.draft);
          await knowledgeRepo.savePost(draftPost, callerRole: AppRole.owner);

          setState(() {
            _hasUnsavedChanges = false;
            _status = EvolutionTableStatus.draft;
          });
          widget.onSaved();

          if (mounted) {
            await showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.check_circle_outline, color: Colors.green),
                    SizedBox(width: 8),
                    Text('تم حفظ المسودة محلياً بأمان'),
                  ],
                ),
                content: Text(
                  'تم حفظ جدول "$name" وجميع تعديلاته بنجاح كمسودة محلية على هذا الجهاز لمنع فقدان بياناتك.\n\n'
                  'تنبيه النشر السحابي: لا توجد جلسة موثقة لمالك النظام بمعرّف UUID صالح في Supabase. '
                  'الجلسة الحالية ($currentUserId) محددة كحساب محلي أو تجريبي.\n\n'
                  'لنشر الجدول سحابياً لجميع اللاعبين، يرجى تسجيل الدخول الفعلي بحساب المالك السحابي الموثق.',
                ),
                actions: [
                  ElevatedButton(
                    key: const Key('confirm_local_draft_saved_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('موافق (إبقاء كمسودة محلياً)'),
                  ),
                ],
              ),
            );
            if (mounted) Navigator.of(context).pop();
          }
          return;
        } else {
          await knowledgeRepo.savePost(post, callerRole: AppRole.owner);
        }
      }

      setState(() {
        _hasUnsavedChanges = false;
        _status = targetStatus;
      });
      widget.onSaved();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              targetStatus == EvolutionTableStatus.published
                  ? 'تم اعتماد ونشر الجدول بنجاح في قاعدة بيانات Supabase وحاسبات اللاعبين!'
                  : (targetStatus == EvolutionTableStatus.approved
                        ? 'تم اعتماد الجدول محلياً بنجاح (غير منشور للاعبين بعد).'
                        : 'تم حفظ الجدول كمسودة محلية بنجاح.'),
            ),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ في حفظ الجدول أو رفع الصورة: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final validation = _validateTable();
    final hasDuplicates = validation['hasDuplicates'] as bool;
    final unconfirmedCount = validation['unconfirmedCount'] as int;
    final missingLevels = (validation['missingLevels'] as List<int>?) ?? [];
    final suspicious = (validation['suspiciousDuplicates'] as List<int>?) ?? [];

    return WorkflowPopScope(
      hasUnsavedChanges: _hasUnsavedChanges,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.initialTable == null
                ? 'إنشاء جدول تطوير جديد'
                : 'مراجعة وتعديل الجدول (${_status.labelArabic})',
          ),
          actions: [
            IconButton(
              key: const Key('editor_unified_import_appbar_btn'),
              tooltip: 'مركز استيراد البيانات الموحد (نص / JSON / صورة)',
              icon: const Icon(
                Icons.input_rounded,
                color: AppColors.primaryGold,
              ),
              onPressed: () => _showUnifiedImportDialog(initialTab: 0),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              key: const Key('save_draft_table_btn'),
              onPressed: () => _saveTable(EvolutionTableStatus.draft),
              icon: const Icon(
                Icons.save_outlined,
                color: Colors.white70,
                size: 18,
              ),
              label: const Text(
                'حفظ كمسودة',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('approve_table_btn'),
              onPressed: () => _saveTable(EvolutionTableStatus.approved),
              icon: const Icon(
                Icons.check_circle_outline,
                color: AppColors.primaryGold,
                size: 18,
              ),
              label: const Text(
                'اعتماد فقط',
                style: TextStyle(color: AppColors.primaryGold),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              key: const Key('publish_table_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
              ),
              onPressed: () => _saveTable(EvolutionTableStatus.published),
              icon: const Icon(
                Icons.rocket_launch,
                color: Colors.black,
                size: 18,
              ),
              label: const Text(
                'اعتماد ونشر',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. بطاقة الصورة المرجعية والاستخراج الآلي وعرض الحالة
              _buildImageReferenceCard(),
              const SizedBox(height: 16),

              // 2. بطاقة معلومات الجدول الأساسية
              _buildGeneralInfoCard(),
              const SizedBox(height: 16),

              // 3. بطاقة تعريف معنى المستوى وطريقة الحساب
              _buildLevelMeaningCard(),
              const SizedBox(height: 16),

              // 4. بطاقة إدارة معدلات التخفيض المدعومة
              _buildRatesManagerCard(),
              const SizedBox(height: 16),

              // 5. بطاقة إدارة الحقول والمدخلات الإضافية المخصصة
              _buildCustomFieldsCard(),
              const SizedBox(height: 16),

              // 6. شريط تنبيهات التحقق من صحة البيانات
              if (hasDuplicates ||
                  unconfirmedCount > 0 ||
                  missingLevels.isNotEmpty ||
                  suspicious.isNotEmpty)
                _buildValidationAlert(validation),

              // 7. شبكة صفوف المستويات القابلة للتحرير المباشر ومقارنة الصورة
              _buildEditableDataGrid(),
            ],
          ),
        ),
      ),
    );
  }

  // --- مؤشر حالة معالجة واستخراج الصورة ---
  Widget _buildProcessStatusBanner() {
    Color bg;
    Color border;
    IconData icon;
    String title;
    String subtitle;

    switch (_processState) {
      case ImageExtractionProcessState.noImage:
        bg = Colors.blueGrey.withValues(alpha: 0.15);
        border = Colors.blueGrey.withValues(alpha: 0.4);
        icon = Icons.info_outline;
        title = 'لم يتم اختيار صورة بعد';
        subtitle = 'اختر صورة جدول من جهازك لتحليلها واستخراج الصفوف والأعمدة، أو ابدأ بالإدخال اليدوي المباشر.';
        break;

      case ImageExtractionProcessState.imageSelected:
        bg = AppColors.statusWarning.withValues(alpha: 0.15);
        border = AppColors.statusWarning.withValues(alpha: 0.5);
        icon = Icons.image_search;
        title =
            'تم اختيار صورة: $_imageFileName (${_fileSizeKb.toStringAsFixed(1)} KB)';
        subtitle = 'الصورة جاهزة للتحليل. انقر على "استخراج البيانات من الصورة الآن" لبدء التحليل البصري.';
        break;

      case ImageExtractionProcessState.analyzing:
        bg = Colors.purple.withValues(alpha: 0.15);
        border = Colors.purple.withValues(alpha: 0.5);
        icon = Icons.psychology;
        title = 'جارٍ فحص وتحليل الصورة واستخراج الجداول...';
        subtitle =
            'يتم الآن تفكيك الأعمدة والمستويات والنسب والتكاليف الرقمية.';
        break;

      case ImageExtractionProcessState.completed:
        bg = Colors.green.withValues(alpha: 0.15);
        border = Colors.green.withValues(alpha: 0.5);
        icon = Icons.check_circle_outline;
        title = 'اكتمل استخراج البيانات بنجاح (${_rows.length} مستوى)';
        subtitle = 'تم استخراج البيانات في جدول المراجعة أدناه. يمكنك تعديل أي خلية، نسخ القيم، أو استعادة الأصل 100% قبل الحفظ.';
        break;

      case ImageExtractionProcessState.failed:
        bg = Colors.red.withValues(alpha: 0.15);
        border = Colors.red.withValues(alpha: 0.6);
        icon = Icons.error_outline;
        title = 'تعذر استخراج البيانات من الصورة';
        subtitle = _extractionErrorMessage ?? 'يرجى مراجعة تباين الصورة أو استخدام زر "إضافة صف يدوياً" للإدخال المباشر.';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: border, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: border,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ),
          if (_processState == ImageExtractionProcessState.failed &&
              _uploadedImageBytes != null)
            TextButton.icon(
              onPressed: _extractFromImage,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('إعادة المحاولة'),
            ),
        ],
      ),
    );
  }

  // --- بطاقة الصورة المرجعية والاستخراج الآلي ---
  Widget _buildImageReferenceCard() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.primaryGold, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.image, color: AppColors.primaryGold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'الصورة المرجعية لجدول التطوير واستخراج البيانات',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                if (_uploadedImageBytes != null)
                  IconButton(
                    icon: Icon(
                      _showImagePreview
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: Colors.white70,
                    ),
                    tooltip: _showImagePreview
                        ? 'إخفاء معاينة الصورة'
                        : 'إظهار معاينة الصورة',
                    onPressed: () =>
                        setState(() => _showImagePreview = !_showImagePreview),
                  ),
                TextButton.icon(
                  key: const Key('view_reference_image_btn'),
                  onPressed: () {
                    ReferenceImageViewerDialog.show(
                      context,
                      title: _tableNameController.text.isNotEmpty
                          ? _tableNameController.text
                          : _imageFileName,
                      imageFileName: _imageFileName,
                    );
                  },
                  icon: const Icon(
                    Icons.zoom_in,
                    color: AppColors.primaryGold,
                    size: 18,
                  ),
                  label: const Text(
                    'تكبير ملء الشاشة',
                    style: TextStyle(color: AppColors.primaryGold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // شريط حالة العملية
            _buildProcessStatusBanner(),

            // معاينة الصورة المرفوعة إن وجدت
            if (_uploadedImageBytes != null && _showImagePreview)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                constraints: const BoxConstraints(maxHeight: 220),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.primaryGold.withValues(alpha: 0.4),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Center(
                  child: Image.memory(
                    _uploadedImageBytes!,
                    fit: BoxFit.contain,
                  ),
                ),
              ),

            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                // زر اختيار صورة حقيقية من جهاز المستخدم
                ElevatedButton.icon(
                  key: const Key('pick_table_image_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBronze,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _isExtracting ? null : _pickImageFromDevice,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('اختيار صورة جدول من الجهاز'),
                ),

                // زر مركز استيراد البيانات الموحد (نص / JSON / OCR)
                ElevatedButton.icon(
                  key: const Key('open_unified_import_dialog_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade800,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _showUnifiedImportDialog(initialTab: 0),
                  icon: const Icon(Icons.input_rounded, size: 18),
                  label: const Text(
                    'مركز استيراد البيانات (نص/JSON/صورة)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),

                // زر استيراد جدول المارد 1-300 من JSON
                ElevatedButton.icon(
                  key: const Key('import_json_data_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: _showJsonImportDialog,
                  icon: const Icon(Icons.data_object, size: 18),
                  label: const Text(
                    'استيراد جدول المارد 300 من JSON',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),

                // زر استخراج البيانات
                ElevatedButton.icon(
                  key: const Key('run_ocr_extraction_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.pink.shade700,
                  ),
                  onPressed: _isExtracting ? null : _extractFromImage,
                  icon: _isExtracting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.auto_awesome,
                          color: Colors.white,
                          size: 18,
                        ),
                  label: Text(
                    _isExtracting
                        ? 'جارٍ تحليل الصورة...'
                        : 'استخراج البيانات من الصورة الآن',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),

                // زر إضافة صف يدوياً (بديل موثوق متاح دائماً)
                OutlinedButton.icon(
                  key: const Key('add_row_manually_btn'),
                  onPressed: _addNewRow,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('إضافة صف يدوياً'),
                ),

                // زر استعادة القيم إلى 100%
                OutlinedButton.icon(
                  key: const Key('restore_100_percent_btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryGold,
                    side: const BorderSide(color: AppColors.primaryGold),
                  ),
                  onPressed: _rows.isEmpty ? null : _restoreTo100Percent,
                  icon: const Icon(Icons.restore, size: 18),
                  label: Text(
                    _originalDiscountPercentage != null &&
                            _originalDiscountPercentage! > 0
                        ? 'إرجاع إلى 100% الأصلية (-${_originalDiscountPercentage!.toInt()}%)'
                        : 'إرجاع إلى 100% الأصلية',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGeneralInfoCard() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'المعلومات الأساسية للجدول',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppColors.primaryGold,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('table_name_input'),
                    controller: _tableNameController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'اسم الجدول *',
                      hintText: 'مثال: جدول المارد بالتخفيض لـ 350',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 1,
                  child: TextField(
                    key: const Key('table_publisher_input'),
                    controller: _publisherController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'الناشر / صاحب المصدر',
                      hintText: 'مثال: مالك النظام',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 1,
                  child: Builder(
                    builder: (context) {
                      final effectiveCategories = List<EvolutionCategory>.from(
                        _categories,
                      );
                      if (_selectedCategoryId.isNotEmpty &&
                          !effectiveCategories.any(
                            (c) => c.id == _selectedCategoryId,
                          )) {
                        effectiveCategories.add(
                          EvolutionCategory(
                            id: _selectedCategoryId,
                            name: _selectedCategoryId,
                            publisherName: 'النظام',
                            createdAt: DateTime.now(),
                            updatedAt: DateTime.now(),
                          ),
                        );
                      }
                      final effectiveVal =
                          _selectedCategoryId.isNotEmpty &&
                              effectiveCategories.any(
                                (c) => c.id == _selectedCategoryId,
                              )
                          ? _selectedCategoryId
                          : (effectiveCategories.isNotEmpty
                                ? effectiveCategories.first.id
                                : null);
                      return DropdownButtonFormField<String>(
                        key: const Key('table_category_dropdown'),
                        isExpanded: true,
                        initialValue: effectiveVal,
                        decoration: const InputDecoration(
                          labelText: 'القسم التابع له',
                          border: OutlineInputBorder(),
                        ),
                        items: effectiveCategories.map((c) {
                          return DropdownMenuItem(
                            value: c.id,
                            child: Text(c.name),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedCategoryId = val);
                            _markDirty();
                          }
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('table_target_kingdoms_input'),
                    controller: _targetKingdomsController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'استهداف ممالك محددة (أرقام مفصولة بفواصل، فارغ = للجميع)',
                      hintText: 'مثال: 1001, 1002',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('table_target_players_input'),
                    controller: _targetPlayersController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'استهداف لاعبين محددين (UID مفصولة بفواصل، فارغ = للجميع)',
                      hintText: 'اختياري',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('table_source_url_input'),
                    controller: _sourceUrlController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'رابط المصدر أو التوثيق (URL)',
                      hintText: 'https://...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('table_synonyms_input'),
                    controller: _synonymsController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'المرادفات البديلة للبحث (مفصولة بفاصلة)',
                      hintText: 'مارد, وحش, عملاق',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(
                labelText: 'وصف أو ملاحظات تكتيكية للجدول',
                hintText: 'مثال: جدول اللهب الفعلي للمارد الجديد حتى 300',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const Key('table_keywords_input'),
                    controller: _keywordsController,
                    onChanged: (_) => _markDirty(),
                    decoration: const InputDecoration(
                      labelText: 'الكلمات المفتاحية (مفصولة بفاصلة)',
                      hintText: 'المارد, المارد الجديد, عيوش, ليفل, ليفيل',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('milestone_resource_name_input'),
                    controller: _milestoneResourceNameController,
                    onChanged: (val) => _updateMilestoneResourceName(val),
                    decoration: const InputDecoration(
                      labelText: 'اسم المورد المفصلي (تحديث فوري)',
                      hintText: 'مورد مفصلي',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLevelMeaningCard() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'تحديد معنى رقم المستوى في هذا الجدول (قاعدة الحساب الإلزامية)',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppColors.primaryGold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'يحدد النظام من خلال هذا الخيار كيفية تفسير نطاق المستويات عند حساب التكلفة (مثال: الانتقال من 1 إلى 20):',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(height: 10),
            // ignore: deprecated_member_use
            RadioListTile<LevelCostMeaning>(
              key: const Key('meaning_transition_radio'),
              title: const Text(
                'تكلفة الوصول إلى هذا المستوى (من المستوى السابق)',
              ),
              subtitle: const Text(
                'المستوى 20 يمثل الانتقال من 19 إلى 20 (يشمل المستوى المستهدف بالكامل).',
              ),
              value: LevelCostMeaning.transitionToLevel,
              // ignore: deprecated_member_use
              groupValue: _selectedLevelMeaning,
              activeColor: AppColors.primaryGold,
              // ignore: deprecated_member_use
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedLevelMeaning = val);
                  _markDirty();
                }
              },
            ),
            // ignore: deprecated_member_use
            RadioListTile<LevelCostMeaning>(
              key: const Key('meaning_itself_radio'),
              title: const Text('تكلفة تطوير هذا المستوى نفسه للبدء'),
              subtitle: const Text('المستوى 20 يمثل تكلفة المستوى نفسه.'),
              value: LevelCostMeaning.costOfLevelItself,
              // ignore: deprecated_member_use
              groupValue: _selectedLevelMeaning,
              activeColor: AppColors.primaryGold,
              // ignore: deprecated_member_use
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedLevelMeaning = val);
                  _markDirty();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRatesManagerCard() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  'معدلات التطوير المدعومة (تعدد المعدلات داخل القسم)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.primaryGold,
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _rates.add(
                        EvolutionRate(
                          id: 'rate_${DateTime.now().millisecondsSinceEpoch}',
                          name: 'تخفيض مخصص ${_rates.length * 10}%',
                          rateType: EvolutionRateType.calculatedDiscount,
                          discountPercentage: (_rates.length * 10).toDouble(),
                        ),
                      );
                      _markDirty();
                    });
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('إضافة معدل تخفيض'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _rates.map((rate) {
                return Chip(
                  label: Text(
                    rate.name +
                        (rate.discountPercentage > 0
                            ? ' (-${rate.discountPercentage.toInt()}%)'
                            : ''),
                    style: const TextStyle(fontSize: 12),
                  ),
                  backgroundColor: AppColors.darkSurfaceSubtle,
                  deleteIcon: const Icon(Icons.close, size: 14),
                  onDeleted: _rates.length > 1
                      ? () {
                          setState(() {
                            _rates.remove(rate);
                            _markDirty();
                          });
                        }
                      : null,
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomFieldsCard() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.input_rounded,
                      color: AppColors.primaryGold,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'حقول ومدخلات إضافية مخصصة للجدول (Custom Fields)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.primaryGold,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  key: const Key('add_custom_field_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () => _promptAddOrEditField(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text(
                    'إضافة حقل جديد',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'يمكن للمالك تعريف حقول ومدخلات إضافية يحتاجها اللاعب مع هذا الجدول (مثل: نسبة خصم إضافية، قيمة نصية، خيار من قائمة، أو شرط منطقي).',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            if (_fieldDefinitions.isEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Center(
                  child: Text(
                    'لا توجد حقول إضافية معرّفة حالياً (يستخدم الجدول الحقول الافتراضية: مستوى البداية والمستوى الهدف).',
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                ),
              )
            else
              Column(
                children: _fieldDefinitions.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final field = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    field.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryGold.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      field.dataType.labelArabic,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: AppColors.primaryGold,
                                      ),
                                    ),
                                  ),
                                  if (field.isRequired) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red.withValues(
                                          alpha: 0.2,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'إلزامي',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'المعرّف الثابت: ${field.id}'
                                '${field.minValue != null ? " | أدنى: ${field.minValue}" : ""}'
                                '${field.maxValue != null ? " | أقصى: ${field.maxValue}" : ""}'
                                '${field.defaultValue != null ? " | الافتراضي: ${field.defaultValue}" : ""}'
                                '${field.dropdownOptions != null && field.dropdownOptions!.isNotEmpty ? " | الخيارات: [${field.dropdownOptions!.join(", ")}]" : ""}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: Key('edit_custom_field_${field.id}'),
                          icon: const Icon(
                            Icons.edit,
                            size: 18,
                            color: Colors.white70,
                          ),
                          onPressed: () => _promptAddOrEditField(
                            existingField: field,
                            index: idx,
                          ),
                          tooltip: 'تعديل الحقل',
                        ),
                        IconButton(
                          key: Key('delete_custom_field_${field.id}'),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Colors.redAccent,
                          ),
                          onPressed: () {
                            setState(() {
                              _fieldDefinitions.removeAt(idx);
                              _markDirty();
                            });
                          },
                          tooltip: 'حذف الحقل',
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }

  void _promptAddOrEditField({
    TableFieldDefinition? existingField,
    int? index,
  }) {
    final isEditing = existingField != null;
    final labelCtrl = TextEditingController(text: existingField?.label ?? '');
    final idCtrl = TextEditingController(text: existingField?.id ?? '');
    final defaultCtrl = TextEditingController(
      text: existingField?.defaultValue?.toString() ?? '',
    );
    final minCtrl = TextEditingController(
      text: existingField?.minValue?.toString() ?? '',
    );
    final maxCtrl = TextEditingController(
      text: existingField?.maxValue?.toString() ?? '',
    );
    final optionsCtrl = TextEditingController(
      text: existingField?.dropdownOptions?.join(', ') ?? '',
    );
    final helpCtrl = TextEditingController(text: existingField?.helpText ?? '');
    var selectedType = existingField?.dataType ?? FieldDataType.integer;
    var isRequired = existingField?.isRequired ?? true;
    var isVisible = existingField?.isVisible ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.input_rounded, color: AppColors.primaryGold),
              const SizedBox(width: 8),
              Text(isEditing ? 'تعديل حقل الإدخال' : 'إضافة حقل إدخال جديد'),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 450,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('custom_field_label_input'),
                    controller: labelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الحقل الظاهر للاعب (Label) *',
                      border: OutlineInputBorder(),
                    ),
                    autofocus: true,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('custom_field_id_input'),
                    controller: idCtrl,
                    decoration: const InputDecoration(
                      labelText: 'معرّف ثابت للحقل (ID) *',
                      hintText: 'مثال: custom_discount, player_condition',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<FieldDataType>(
                    key: const Key('custom_field_type_dropdown'),
                    // ignore: deprecated_member_use
                    value: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'نوع البيانات *',
                      border: OutlineInputBorder(),
                    ),
                    items: FieldDataType.values.map((type) {
                      return DropdownMenuItem<FieldDataType>(
                        value: type,
                        child: Text(type.labelArabic),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setDlgState(() => selectedType = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    key: const Key('custom_field_is_required_chk'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'حقل إلزامي للاعب',
                      style: TextStyle(fontSize: 13),
                    ),
                    value: isRequired,
                    activeColor: AppColors.primaryGold,
                    onChanged: (val) =>
                        setDlgState(() => isRequired = val ?? true),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('custom_field_default_value_input'),
                    controller: defaultCtrl,
                    decoration: const InputDecoration(
                      labelText: 'القيمة الافتراضية (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (selectedType == FieldDataType.integer ||
                      selectedType == FieldDataType.decimal ||
                      selectedType == FieldDataType.percentage ||
                      selectedType == FieldDataType.durationMinutes) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('custom_field_min_input'),
                            controller: minCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'الحد الأدنى',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            key: const Key('custom_field_max_input'),
                            controller: maxCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'الحد الأقصى',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (selectedType == FieldDataType.dropdown) ...[
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('custom_field_dropdown_options_input'),
                      controller: optionsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'خيارات القائمة (مفصولة بفواصل) *',
                        hintText: 'مثال: خيار 1, خيار 2, خيار 3',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('custom_field_help_text_input'),
                    controller: helpCtrl,
                    decoration: const InputDecoration(
                      labelText: 'نص إرشادي مساعد (Help text)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    key: const Key('custom_field_is_visible_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('إظهار الحقل للاعب في الحاسبة (isVisible)'),
                    value: isVisible,
                    onChanged: (v) => setDlgState(() => isVisible = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_custom_field_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
                foregroundColor: Colors.black,
              ),
              onPressed: () {
                final label = labelCtrl.text.trim();
                if (label.isEmpty) return;

                final rawId = idCtrl.text.trim();
                final id = rawId.isNotEmpty
                    ? rawId
                    : label.toLowerCase().replaceAll(' ', '_');

                final minVal = num.tryParse(minCtrl.text.trim());
                final maxVal = num.tryParse(maxCtrl.text.trim());
                dynamic defaultVal = defaultCtrl.text.trim().isNotEmpty
                    ? defaultCtrl.text.trim()
                    : null;
                if (defaultVal != null &&
                    (selectedType == FieldDataType.integer ||
                        selectedType == FieldDataType.decimal ||
                        selectedType == FieldDataType.percentage ||
                        selectedType == FieldDataType.durationMinutes)) {
                  defaultVal = num.tryParse(defaultVal as String) ?? defaultVal;
                }

                List<String>? dropdownOpts;
                if (selectedType == FieldDataType.dropdown &&
                    optionsCtrl.text.trim().isNotEmpty) {
                  dropdownOpts = optionsCtrl.text
                      .split(RegExp(r'[,،\n]+'))
                      .map((s) => s.trim())
                      .where((s) => s.isNotEmpty)
                      .toList();
                }

                final newField = TableFieldDefinition(
                  id: id,
                  label: label,
                  dataType: selectedType,
                  isRequired: isRequired,
                  isVisible: isVisible,
                  defaultValue: defaultVal,
                  minValue: minVal,
                  maxValue: maxVal,
                  dropdownOptions: dropdownOpts,
                  displayOrder: isEditing
                      ? (existingField.displayOrder)
                      : _fieldDefinitions.length,
                  helpText: helpCtrl.text.trim().isNotEmpty
                      ? helpCtrl.text.trim()
                      : null,
                );

                setState(() {
                  if (isEditing &&
                      index != null &&
                      index < _fieldDefinitions.length) {
                    _fieldDefinitions[index] = newField;
                  } else {
                    _fieldDefinitions.add(newField);
                  }
                  _markDirty();
                });

                Navigator.of(ctx).pop();
              },
              child: Text(isEditing ? 'حفظ التعديل' : 'إضافة الحقل'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildValidationAlert(Map<String, dynamic> val) {
    final suspicious = (val['suspiciousDuplicates'] as List<int>?) ?? [];
    final validAdditional =
        (val['validAdditionalDuplicates'] as List<int>?) ?? [];
    final missing = (val['missingLevels'] as List<int>?) ?? [];
    final unconfirmed = (val['unconfirmedCount'] as int?) ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.orange),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'تنبيهات التدقيق والتحقق من صحة البيانات:',
                  style: TextStyle(
                    color: Colors.orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              if (unconfirmed > 0)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _rows = _rows
                          .map((r) => r.copyWith(isConfirmed: true))
                          .toList();
                      _markDirty();
                    });
                  },
                  child: const Text(
                    'تأكيد جميع الخلايا',
                    style: TextStyle(color: Colors.orange),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (suspicious.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.0),
              child: Text(
                '• تكرار مشبوه لنفس المورد عند المستويات: (${suspicious.join(', ')}). يستلزم المراجعة.',
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          if (validAdditional.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.0),
              child: Text(
                '• مستويات تحتوي على موارد إضافية مختلفة (مقبولة ومدمجة تلقائياً): (${validAdditional.join(', ')}).',
                style: const TextStyle(color: Colors.greenAccent, fontSize: 12),
              ),
            ),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '• مستويات ناقصة في التسلسل (${missing.join(', ')}): لا تُعتبر صفرية إلا بتأكيد صريح.',
                      style: const TextStyle(
                        color: AppColors.statusWarning,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('confirm_missing_as_zero_btn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryGold,
                      side: const BorderSide(color: AppColors.primaryGold),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                    icon: const Icon(Icons.check, size: 14),
                    label: const Text(
                      'اعتمادها كصفر صريح',
                      style: TextStyle(fontSize: 11),
                    ),
                    onPressed: () => _confirmMissingLevelsAsZero(missing),
                  ),
                ],
              ),
            ),
          if (unconfirmed > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.0),
              child: Text(
                '• يوجد $unconfirmed خلية بحاجة لتأكيدك (مميزة باللون البرتقالي).',
                style: const TextStyle(color: Colors.orange, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  // --- جدول مراجعة وتعديل النتائج قبل الحفظ ---
  Widget _buildEditableDataGrid() {
    return Card(
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'جدول مراجعة وتعديل النتائج (${_rows.length} مستوى)',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.primaryGold,
                  ),
                ),
                Wrap(
                  spacing: 4,
                  children: [
                    if (_undoStack.isNotEmpty)
                      TextButton.icon(
                        key: const Key('undo_table_edit_btn'),
                        icon: const Icon(
                          Icons.undo,
                          size: 16,
                          color: AppColors.statusWarning,
                        ),
                        label: const Text(
                          'تراجع',
                          style: TextStyle(
                            color: AppColors.statusWarning,
                            fontSize: 12,
                          ),
                        ),
                        onPressed: _undo,
                      ),
                    TextButton.icon(
                      key: const Key('open_find_replace_dialog_btn'),
                      icon: const Icon(
                        Icons.find_replace,
                        size: 16,
                        color: AppColors.primaryGold,
                      ),
                      label: const Text(
                        'بحث واستبدال',
                        style: TextStyle(
                          color: AppColors.primaryGold,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: _rows.isEmpty ? null : _promptFindAndReplace,
                    ),
                    TextButton.icon(
                      key: const Key('add_resource_column_btn'),
                      icon: const Icon(
                        Icons.view_column_outlined,
                        size: 16,
                        color: Colors.cyanAccent,
                      ),
                      label: const Text(
                        'إضافة عمود',
                        style: TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: _promptAddColumn,
                    ),
                    TextButton.icon(
                      key: const Key('batch_add_cols_btn'),
                      icon: const Icon(
                        Icons.playlist_add,
                        size: 16,
                        color: Colors.tealAccent,
                      ),
                      label: const Text(
                        'إضافة عدة أعمدة',
                        style: TextStyle(
                          color: Colors.tealAccent,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: _promptBatchAddColumns,
                    ),
                    TextButton.icon(
                      key: const Key('batch_add_rows_btn'),
                      icon: const Icon(
                        Icons.format_list_numbered,
                        size: 16,
                        color: Colors.lightGreenAccent,
                      ),
                      label: const Text(
                        'إضافة عدة صفوف',
                        style: TextStyle(
                          color: Colors.lightGreenAccent,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: _promptBatchAddRows,
                    ),
                    TextButton.icon(
                      icon: const Icon(
                        Icons.restore,
                        size: 16,
                        color: AppColors.primaryGold,
                      ),
                      label: const Text(
                        'استعادة 100% الأصلية',
                        style: TextStyle(
                          color: AppColors.primaryGold,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: _rows.isEmpty ? null : _restoreTo100Percent,
                    ),
                    TextButton.icon(
                      key: const Key('add_single_row_btn'),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text(
                        'إضافة صف',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: _addNewRow,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // شريط إدارة الأعمدة والموارد الحالية
            if (_resources.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      const Text(
                        'الأعمدة: ',
                        style: TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                      for (final res in _resources) ...[
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                res,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                key: Key('rename_col_btn_$res'),
                                icon: const Icon(
                                  Icons.edit,
                                  size: 14,
                                  color: Colors.cyanAccent,
                                ),
                                tooltip: 'إعادة تسمية عمود "$res"',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => _promptRenameColumn(res),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                key: Key('bulk_adjust_btn_$res'),
                                icon: const Icon(
                                  Icons.tune,
                                  size: 14,
                                  color: AppColors.primaryGold,
                                ),
                                tooltip: 'تعديل قيم عمود "$res" جماعياً',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => _promptBulkAdjustColumn(res),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                key: Key('delete_col_btn_$res'),
                                icon: const Icon(
                                  Icons.close,
                                  size: 14,
                                  color: Colors.redAccent,
                                ),
                                tooltip: 'حذف عمود "$res"',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => _promptDeleteColumn(res),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxHeight: 520),
              child: _rows.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24.0),
                        child: Text(
                          'لا توجد صفوف حتى الآن.\n'
                          'اختر صورة وانقر على "استخراج البيانات من الصورة الآن" أو انقر على "إضافة صف يدوياً".',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _rows.length,
                      itemBuilder: (context, idx) {
                        final row = _rows[idx];
                        final isUnconfirmed = !row.isConfirmed;

                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: row.isMilestone
                                ? Colors.pink.withValues(alpha: 0.15)
                                : (isUnconfirmed
                                      ? Colors.orange.withValues(alpha: 0.1)
                                      : AppColors.darkSurfaceSubtle),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isUnconfirmed
                                  ? Colors.orange
                                  : (row.isMilestone
                                        ? Colors.pinkAccent
                                        : Colors.white12),
                            ),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: 980,
                              child: Row(
                                children: [
                                  // أزرار إعادة الترتيب
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        key: Key('move_up_row_$idx'),
                                        icon: const Icon(
                                          Icons.arrow_drop_up,
                                          size: 18,
                                          color: Colors.white70,
                                        ),
                                        tooltip: 'تحريك الصف لأعلى',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: idx > 0
                                            ? () => _moveRow(idx, -1)
                                            : null,
                                      ),
                                      IconButton(
                                        key: Key('move_down_row_$idx'),
                                        icon: const Icon(
                                          Icons.arrow_drop_down,
                                          size: 18,
                                          color: Colors.white70,
                                        ),
                                        tooltip: 'تحريك الصف لأسفل',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: idx < _rows.length - 1
                                            ? () => _moveRow(idx, 1)
                                            : null,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 4),

                                  // رقم المستوى قابل للتعديل المباشر
                                  SizedBox(
                                    width: 80,
                                    child: TextFormField(
                                      key: Key('row_level_input_$idx'),
                                      initialValue: '${row.level}',
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: row.isMilestone
                                            ? Colors.pinkAccent
                                            : Colors.white,
                                      ),
                                      decoration: const InputDecoration(
                                        labelText: 'المستوى',
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 6,
                                        ),
                                        border: OutlineInputBorder(),
                                      ),
                                      onChanged: (val) {
                                        final lvl = int.tryParse(val.trim());
                                        if (lvl != null && lvl != row.level) {
                                          _rows[idx] = row.copyWith(level: lvl);
                                          _markDirty();
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),

                                  // مسمى الصف / وصف البند (اختياري)
                                  SizedBox(
                                    width: 100,
                                    child: TextFormField(
                                      key: Key('row_label_input_$idx'),
                                      initialValue: row.rowLabel ?? '',
                                      style: const TextStyle(fontSize: 11),
                                      decoration: const InputDecoration(
                                        labelText: 'مسمى الصف',
                                        hintText: 'فرعي/إضافي',
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 6,
                                        ),
                                        border: OutlineInputBorder(),
                                      ),
                                      onChanged: (val) {
                                        final trimmed = val.trim();
                                        _rows[idx] = row.copyWith(
                                          rowLabel: trimmed.isEmpty
                                              ? null
                                              : trimmed,
                                        );
                                        _markDirty();
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),

                                  // مدخلات التكاليف لكل مورد مع زر النسخ للصف التالي
                                  for (final res in _resources) ...[
                                    Expanded(
                                      child: TextFormField(
                                        key: Key('row_${idx}_$res'),
                                        initialValue: row.formatResourceDisplay(
                                          res,
                                        ),
                                        style: const TextStyle(fontSize: 12),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          labelText: res,
                                          helperText:
                                              row.originalCosts.containsKey(
                                                    res,
                                                  ) &&
                                                  row.originalCosts[res]! > 0
                                              ? 'الأصل: ${row.originalCosts[res]}'
                                              : null,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 8,
                                              ),
                                          border: const OutlineInputBorder(),
                                        ),
                                        onChanged: (val) {
                                          final numVal = num.tryParse(val);
                                          final updatedCosts =
                                              Map<String, num>.from(row.costs);
                                          final updatedText =
                                              Map<String, String>.from(
                                                row.textValues,
                                              );

                                          if (numVal != null) {
                                            updatedCosts[res] = numVal;
                                            updatedText.remove(res);
                                          } else {
                                            updatedCosts.remove(res);
                                            updatedText[res] = val;
                                          }

                                          _rows[idx] = row.copyWith(
                                            costs: updatedCosts,
                                            textValues: updatedText,
                                            isConfirmed: true,
                                          );
                                          _markDirty();
                                        },
                                      ),
                                    ),
                                    // زر نسخ قيمة هذا المورد للصف التالي مباشرة
                                    IconButton(
                                      key: Key('copy_next_${idx}_$res'),
                                      icon: const Icon(
                                        Icons.arrow_downward,
                                        size: 16,
                                        color: AppColors.primaryGold,
                                      ),
                                      tooltip:
                                          'نسخ هذه القيمة إلى الصف التالي (مستوى ${_rows.length > idx + 1 ? _rows[idx + 1].level : idx + 2})',
                                      onPressed: idx + 1 < _rows.length
                                          ? () =>
                                                _copyResourceToNextRow(idx, res)
                                          : null,
                                    ),
                                    const SizedBox(width: 4),
                                  ],

                                  // تمييز كمحطة / إجمالي
                                  Tooltip(
                                    message: 'تحديد كصف إجمالي أو محطة مستبعدة من الحساب التراكمي',
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Checkbox(
                                          value: row.isMilestone,
                                          activeColor: Colors.pinkAccent,
                                          onChanged: (val) {
                                            setState(() {
                                              _rows[idx] = row.copyWith(
                                                isMilestone: val ?? false,
                                              );
                                              _markDirty();
                                            });
                                          },
                                        ),
                                        const Text(
                                          'إجمالي/محطة',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.white60,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // زر حذف الصف الفردي
                                  IconButton(
                                    key: Key('delete_row_$idx'),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 16,
                                      color: Colors.redAccent,
                                    ),
                                    tooltip: 'حذف هذا الصف',
                                    onPressed: () {
                                      setState(() {
                                        _rows.removeAt(idx);
                                        _markDirty();
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
