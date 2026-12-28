import 'package:flutter/material.dart';

import '../../core/services/dynamic_definition_service.dart';
import '../../evolution/screens/published_tables_explorer_screen.dart';
import '../../evolution/services/owner_dynamic_tables_service.dart';
import '../../profile/models/dynamic_inventory_engine.dart';
import '../../profile/services/dynamic_inventory_repository.dart';
import '../../theme.dart';

/// شاشة المالك لإنشاء وإدارة جداول المعلومات والتطوير القابلة للتوسع (§5–§12)
class OwnerTablesManagerScreen extends StatefulWidget {
  const OwnerTablesManagerScreen({super.key});

  @override
  State<OwnerTablesManagerScreen> createState() =>
      _OwnerTablesManagerScreenState();
}

class _OwnerTablesManagerScreenState extends State<OwnerTablesManagerScreen> {
  final _service = OwnerDynamicTablesService.instance;
  final _invRepo = DynamicInventoryRepository();
  final _defService = DynamicDefinitionService.instance;
  List<DynamicInventoryItemDef> _bagItems = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await _service.ensureLoaded(forceReload: true);
    await _defService.ensureLoaded();
    final bag = await _invRepo.getPublishedItems();
    if (!mounted) return;
    setState(() {
      _bagItems = bag;
      _loading = false;
    });
  }

  Future<void> _showCreateOrEditTableDialog([OwnerDynamicTableDef? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final catCtrl = TextEditingController(
      text: existing?.category ?? 'أقسام التطوير',
    );
    final subCtrl = TextEditingController(text: existing?.subcategory ?? '');
    final sourceCtrl = TextEditingController(text: existing?.source ?? '');
    final expertCtrl = TextEditingController(
      text: existing?.ownerOrExpertName ?? '',
    );
    final orderCtrl = TextEditingController(
      text: '${existing?.displayOrder ?? 10}',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var tableType = existing?.tableType ?? OwnerTableType.referenceInfo;
    var usableInCalc = existing?.usableInCalculations ?? false;
    var selectedSourceId = existing?.sourceId;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'إنشاء جدول جديد' : 'تعديل بيانات الجدول'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('owner_tbl_name_input'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الجدول',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الوصف',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<OwnerTableType>(
                  key: const Key('owner_tbl_type_dd'),
                  initialValue: tableType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'نوع الجدول',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: OwnerTableType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.labelArabic),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDlg(() {
                        tableType = v;
                        if (v.isReferenceOnly) usableInCalc = false;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: catCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الفئة',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: subCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الفئة الفرعية',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  key: const Key('owner_tbl_source_dd'),
                  initialValue: _service.enabledSources.any((s) => s.id == selectedSourceId)
                      ? selectedSourceId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'المصدر / المشهور',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون مصدر محدد'),
                    ),
                    ..._service.enabledSources.map(
                      (s) => DropdownMenuItem<String?>(
                        value: s.id,
                        child: Text(s.name),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setDlg(() {
                      selectedSourceId = v;
                      if (v != null) {
                        final src = _service.enabledSources
                            .where((s) => s.id == v)
                            .firstOrNull;
                        if (src != null) expertCtrl.text = src.name;
                      }
                    });
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: sourceCtrl,
                        decoration: const InputDecoration(
                          labelText: 'مرجع المصدر',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: expertCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الخبير / المشهور',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: orderCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'ترتيب الظهور',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (!tableType.isReferenceOnly)
                  SwitchListTile(
                    dense: true,
                    title: const Text('قابل للاستخدام في الحسابات مستقبلاً'),
                    value: usableInCalc,
                    onChanged: (v) => setDlg(() => usableInCalc = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('owner_tbl_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    final tbl = (existing ??
            OwnerDynamicTableDef(
              id: 'tbl_${DateTime.now().microsecondsSinceEpoch}',
              name: nameCtrl.text.trim(),
              lastUpdatedUtc: DateTime.now().toUtc(),
            ))
        .copyWith(
      name: nameCtrl.text.trim(),
      description: descCtrl.text.trim(),
      category: catCtrl.text.trim().isEmpty ? 'أقسام التطوير' : catCtrl.text.trim(),
      subcategory: subCtrl.text.trim(),
      tableType: tableType,
      source: sourceCtrl.text.trim(),
      sourceId: selectedSourceId,
      ownerOrExpertName: expertCtrl.text.trim(),
      displayOrder: int.tryParse(orderCtrl.text.trim()) ?? 10,
      notes: notesCtrl.text.trim(),
      usableInCalculations: tableType.isReferenceOnly ? false : usableInCalc,
    );
    await _service.saveTable(tbl, bumpVersion: existing != null && tbl.usableInCalculations);
    await _load();
  }

  Future<void> _openTableEditor(OwnerDynamicTableDef table) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _OwnerTableDetailEditor(
          tableId: table.id,
          bagItems: _bagItems,
          playerFields: _defService.fields,
        ),
      ),
    );
    await _load();
  }

  Future<void> _showSourcesManagerDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إدارة المصادر والمشاهير'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in _service.sources)
                    SwitchListTile(
                      dense: true,
                      title: Text(s.name),
                      subtitle: Text(
                        s.description.isNotEmpty ? s.description : 'مصدر معتمد',
                        style: const TextStyle(fontSize: 11),
                      ),
                      value: s.isEnabled,
                      onChanged: (v) async {
                        await _service.toggleSource(s.id, v);
                        setDlg(() {});
                      },
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final nameCtrl = TextEditingController();
                final descCtrl = TextEditingController();
                final addOk = await showDialog<bool>(
                  context: ctx,
                  builder: (c2) => AlertDialog(
                    title: const Text('إضافة مصدر / مشهور جديد'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'الاسم',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: descCtrl,
                          decoration: const InputDecoration(
                            labelText: 'الوصف (اختياري)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c2, false),
                        child: const Text('إلغاء'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(c2, true),
                        child: const Text('حفظ'),
                      ),
                    ],
                  ),
                );
                if (addOk == true && nameCtrl.text.trim().isNotEmpty) {
                  await _service.saveSource(
                    OwnerInfoSourceDef(
                      id: 'src_${DateTime.now().microsecondsSinceEpoch}',
                      name: nameCtrl.text.trim(),
                      description: descCtrl.text.trim(),
                      order: _service.sources.length + 1,
                    ),
                  );
                  setDlg(() {});
                }
              },
              child: const Text('+ إضافة مصدر'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
    await _load();
  }

  Future<void> _showBatchImportDialog() async {
    final contentCtrl = TextEditingController();
    var format = 'json';
    ImportPreviewResult? preview;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('استيراد جداول ومعلومات (JSON / CSV / Excel XML)'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('owner_import_format_dd'),
                    initialValue: format,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'صيغة الاستيراد',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'json', child: Text('JSON')),
                      DropdownMenuItem(value: 'csv', child: Text('CSV')),
                      DropdownMenuItem(value: 'tsv', child: Text('TSV / Excel Paste')),
                      DropdownMenuItem(value: 'excel_xml', child: Text('Excel XML')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlg(() => format = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('owner_import_content_field'),
                    controller: contentCtrl,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'ألصق محتوى الملف هنا',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (preview != null) ...[
                    const Divider(height: 16),
                    if (preview!.isDuplicateFile)
                      const Text(
                        'تنبيه: هذا الملف تم استيراده مسبقاً!',
                        style: TextStyle(
                          color: AppColors.statusDanger,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    if (preview!.globalErrors.isNotEmpty)
                      Text(
                        preview!.globalErrors.join('\n'),
                        style: const TextStyle(
                          color: AppColors.statusDanger,
                          fontSize: 12,
                        ),
                      ),
                    Text(
                      'معاينة: ${preview!.items.length} عنصر/جدول جاهز للحفظ كمسودة',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                    for (final item in preview!.items)
                      ListTile(
                        dense: true,
                        title: Text(item.table.name),
                        subtitle: Text(
                          '${item.table.tableType.labelArabic} • ${item.table.columns.length} عمود • ${item.table.rows.length} صف'
                          '${item.duplicateOfTableId != null ? " • تعارض اسم" : ""}'
                          '${item.unlinkedMaterials.isNotEmpty ? " • مواد غير مرتبطة: ${item.unlinkedMaterials.join('، ')}" : ""}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
            OutlinedButton(
              key: const Key('owner_import_preview_btn'),
              onPressed: () async {
                final res = await _service.previewImportBundle(
                  contentCtrl.text,
                  format: format,
                  knownBagItemKeys: _bagItems.map((b) => b.itemKey).toList(),
                );
                setDlg(() => preview = res);
              },
              child: const Text('معاينة'),
            ),
            if (preview != null && preview!.items.isNotEmpty)
              FilledButton(
                key: const Key('owner_import_commit_btn'),
                onPressed: () async {
                  final report = await _service.commitImportBundle(
                    preview!,
                    allowDuplicateFile: preview!.isDuplicateFile,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'تقرير الاستيراد: ${report.importedTablesCount} جدول، ${report.importedInfoCount} معلومة، ${report.totalRows} صف، ${report.duplicates.length} تعارض.',
                      ),
                    ),
                  );
                  await _load();
                },
                child: const Text('اعتماد كمسودات'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tables = _service.tables;
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة جداول المعلومات والتطوير'),
        actions: [
          IconButton(
            key: const Key('owner_sources_mgr_btn'),
            tooltip: 'إدارة المصادر والمشاهير',
            icon: const Icon(Icons.star_outline),
            onPressed: _showSourcesManagerDialog,
          ),
          IconButton(
            key: const Key('owner_batch_import_btn'),
            tooltip: 'استيراد بيانات (JSON/CSV/Excel)',
            icon: const Icon(Icons.upload_file_outlined),
            onPressed: _showBatchImportDialog,
          ),
          IconButton(
            tooltip: 'إضافة أمثلة تجريبية (مسودة)',
            icon: const Icon(Icons.science_outlined),
            onPressed: () async {
              await _service.seedExperimentalExamples();
              await _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('owner_create_table_fab'),
        onPressed: () => _showCreateOrEditTableDialog(),
        icon: const Icon(Icons.add),
        label: const Text('جدول جديد'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : tables.isEmpty
              ? const Center(
                  child: Text('لا توجد جداول بعد. اضغط + لإنشاء جدول جديد.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: tables.length,
                  itemBuilder: (_, i) {
                    final t = tables[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(
                          t.name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '${t.tableType.labelArabic} • ${t.status.labelArabic} • إصدار ${t.version} • ${t.columns.length} عمود • ${t.rows.length} صف',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: PopupMenuButton<String>(
                          key: Key('owner_tbl_menu_${t.id}'),
                          onSelected: (act) async {
                            switch (act) {
                              case 'edit_cells':
                                await _openTableEditor(t);
                              case 'edit_meta':
                                await _showCreateOrEditTableDialog(t);
                              case 'preview':
                                if (!mounted) return;
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        OwnerDynamicTableDetailScreen(table: t),
                                  ),
                                );
                              case 'publish':
                                await _service.setStatus(
                                    t.id, OwnerTableStatus.published);
                                await _load();
                              case 'disable':
                                await _service.setStatus(
                                    t.id, OwnerTableStatus.disabled);
                                await _load();
                              case 'copy':
                                await _service.duplicateTable(t.id);
                                await _load();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit_cells',
                              child: Text('الأعمدة والصفوف والخصومات'),
                            ),
                            PopupMenuItem(
                              value: 'edit_meta',
                              child: Text('تعديل بيانات الجدول'),
                            ),
                            PopupMenuItem(
                              value: 'preview',
                              child: Text('معاينة الجدول'),
                            ),
                            PopupMenuItem(
                              value: 'publish',
                              child: Text('نشر للاعبين'),
                            ),
                            PopupMenuItem(
                              value: 'disable',
                              child: Text('تعطيل'),
                            ),
                            PopupMenuItem(
                              value: 'copy',
                              child: Text('نسخ الجدول'),
                            ),
                          ],
                        ),
                        onTap: () => _openTableEditor(t),
                      ),
                    );
                  },
                ),
    );
  }
}

class _OwnerTableDetailEditor extends StatefulWidget {
  final String tableId;
  final List<DynamicInventoryItemDef> bagItems;
  final List<DynamicFieldDef> playerFields;

  const _OwnerTableDetailEditor({
    required this.tableId,
    required this.bagItems,
    required this.playerFields,
  });

  @override
  State<_OwnerTableDetailEditor> createState() =>
      _OwnerTableDetailEditorState();
}

class _OwnerTableDetailEditorState extends State<_OwnerTableDetailEditor> {
  final _service = OwnerDynamicTablesService.instance;

  OwnerDynamicTableDef get _table =>
      _service.tables.firstWhere((t) => t.id == widget.tableId);

  Future<void> _addColumnDialog([OwnerTableColumnDef? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final unitCtrl = TextEditingController(text: existing?.unit ?? '');
    final optionsCtrl = TextEditingController(
      text: existing?.options.join(', ') ?? '',
    );
    var dataType = existing?.dataType ?? OwnerTableColumnDataType.integer;
    var role = existing?.roleInCalculation ?? OwnerTableColumnCalcRole.none;
    var summable = existing?.summable ?? false;
    var calculable = existing?.calculable ?? false;
    var allowDecimal = existing?.allowDecimal ?? false;
    var linkedBag = existing?.linkedBagItemKey;
    var linkedField = existing?.linkedPlayerFieldKey;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'إضافة عمود' : 'تعديل عمود'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('owner_col_name_input'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم العمود',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<OwnerTableColumnDataType>(
                  key: const Key('owner_col_type_dd'),
                  initialValue: dataType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'نوع البيانات',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: OwnerTableColumnDataType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.labelArabic),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => dataType = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: unitCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الوحدة (اختياري)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<OwnerTableColumnCalcRole>(
                  initialValue: role,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'دور العمود في الحسابات',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: OwnerTableColumnCalcRole.values
                      .map(
                        (r) => DropdownMenuItem(
                          value: r,
                          child: Text(r.labelArabic),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => role = v);
                  },
                ),
                if (widget.bagItems.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: linkedBag,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'ربط بعنصر حقيبة / مادة',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('بدون ربط'),
                      ),
                      ...widget.bagItems.map(
                        (b) => DropdownMenuItem<String?>(
                          value: b.itemKey,
                          child: Text(b.titleArabic),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDlg(() => linkedBag = v),
                  ),
                ],
                if (widget.playerFields.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: linkedField,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'ربط بحقل بيانات اللاعب',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('بدون ربط'),
                      ),
                      ...widget.playerFields.map(
                        (f) => DropdownMenuItem<String?>(
                          value: f.fieldKey,
                          child: Text(f.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDlg(() => linkedField = v),
                  ),
                ],
                if (dataType == OwnerTableColumnDataType.choice) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: optionsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الخيارات (مفصولة بفاصلة)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                SwitchListTile(
                  dense: true,
                  title: const Text('قابل للجمع'),
                  value: summable,
                  onChanged: (v) => setDlg(() => summable = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('قابل للحساب'),
                  value: calculable,
                  onChanged: (v) => setDlg(() => calculable = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('يدعم الكسور'),
                  value: allowDecimal,
                  onChanged: (v) => setDlg(() => allowDecimal = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('owner_col_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    final col = OwnerTableColumnDef(
      columnKey:
          existing?.columnKey ?? 'col_${DateTime.now().microsecondsSinceEpoch}',
      name: nameCtrl.text.trim(),
      dataType: dataType,
      unit: unitCtrl.text.trim(),
      allowDecimal: allowDecimal,
      options: optionsCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      summable: summable,
      calculable: calculable,
      linkedBagItemKey: linkedBag,
      linkedPlayerFieldKey: linkedField,
      roleInCalculation: role,
    );
    final cols = List<OwnerTableColumnDef>.from(_table.columns);
    final idx = cols.indexWhere((c) => c.columnKey == col.columnKey);
    if (idx >= 0) {
      cols[idx] = col;
    } else {
      cols.add(col);
    }
    await _service.saveTable(
      _table.copyWith(columns: cols),
      bumpVersion: _table.usableInCalculations,
    );
    if (mounted) setState(() {});
  }

  Future<void> _addRowDialog([OwnerTableRowDef? existing]) async {
    if (_table.columns.isEmpty) return;
    final ctrls = <String, TextEditingController>{
      for (final c in _table.columns)
        c.columnKey: TextEditingController(
          text: existing?.cells[c.columnKey]?.toString() ?? '',
        ),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة صف' : 'تعديل صف'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in _table.columns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    key: Key('owner_row_cell_${c.columnKey}'),
                    controller: ctrls[c.columnKey],
                    keyboardType: c.dataType.isNumeric
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.text,
                    decoration: InputDecoration(
                      labelText: c.unit.isNotEmpty ? '${c.name} (${c.unit})' : c.name,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('owner_row_save_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final cells = <String, dynamic>{};
    for (final c in _table.columns) {
      final raw = ctrls[c.columnKey]!.text.trim();
      if (raw.isEmpty) {
        cells[c.columnKey] = null; // مفقود وليس صفراً
      } else if (c.dataType.isNumeric) {
        cells[c.columnKey] = double.tryParse(raw) ?? raw;
      } else {
        cells[c.columnKey] = raw;
      }
    }
    final rows = List<OwnerTableRowDef>.from(_table.rows);
    if (existing == null) {
      rows.add(
        OwnerTableRowDef(
          id: 'row_${DateTime.now().microsecondsSinceEpoch}',
          order: rows.length + 1,
          cells: cells,
        ),
      );
    } else {
      final idx = rows.indexWhere((r) => r.id == existing.id);
      if (idx >= 0) rows[idx] = existing.copyWith(cells: cells);
    }
    await _service.saveTable(
      _table.copyWith(rows: rows),
      bumpVersion: _table.usableInCalculations,
    );
    if (mounted) setState(() {});
  }

  Future<void> _pasteRowsDialog() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('لصق صفوف جدولية (TSV / CSV)'),
        content: TextField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'ألصق الصفوف هنا (كل سطر صف، الأعمدة بـ Tab أو فاصلة)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('استيراد'),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    final parsed = OwnerDynamicTablesService.parseTabularPaste(
      ctrl.text,
      _table.columns,
      startOrder: _table.rows.length + 1,
    );
    await _service.saveTable(
      _table.copyWith(rows: [..._table.rows, ...parsed]),
      bumpVersion: _table.usableInCalculations,
    );
    if (mounted) setState(() {});
  }

  Future<void> _addDiscountDialog() async {
    if (_table.columns.isEmpty) return;
    final nameCtrl = TextEditingController();
    final pctCtrl = TextEditingController();
    final condCtrl = TextEditingController();
    var colKey = _table.columns.first.columnKey;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('إضافة خصم مشروط (دون تعديل التكلفة الأساسية)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم الخصم',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: colKey,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'العمود / المادة المتأثرة',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: _table.columns
                    .map((c) =>
                        DropdownMenuItem(value: c.columnKey, child: Text(c.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => colKey = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pctCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'النسبة %',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: condCtrl,
                decoration: const InputDecoration(
                  labelText: 'شرط التطبيق',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    final d = OwnerTableDiscountDef(
      id: 'disc_${DateTime.now().microsecondsSinceEpoch}',
      name: nameCtrl.text.trim(),
      affectedColumnKey: colKey,
      percentage: double.tryParse(pctCtrl.text.trim()) ?? 0,
      conditionText: condCtrl.text.trim(),
    );
    await _service.saveTable(
      _table.copyWith(discounts: [..._table.discounts, d]),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = _table;
    return Scaffold(
      appBar: AppBar(
        title: Text('${t.name} (v${t.version})'),
        actions: [
          IconButton(
            tooltip: 'معاينة',
            icon: const Icon(Icons.visibility_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OwnerDynamicTableDetailScreen(table: t),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'الأعمدة',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                      ),
                      FilledButton.icon(
                        key: const Key('owner_add_col_btn'),
                        onPressed: () => _addColumnDialog(),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('عمود', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final c in t.columns)
                    ListTile(
                      dense: true,
                      title: Text('${c.name} (${c.columnKey})'),
                      subtitle: Text(
                        '${c.dataType.labelArabic}${c.unit.isNotEmpty ? " • ${c.unit}" : ""}${c.linkedBagItemKey != null ? " • مرتبط بحقيبة" : ""}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _addColumnDialog(c),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        'الصفوف (${t.rows.length})',
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _pasteRowsDialog,
                            icon: const Icon(Icons.paste_outlined, size: 16),
                            label: const Text('لصق', style: TextStyle(fontSize: 12)),
                          ),
                          const SizedBox(width: 6),
                          FilledButton.icon(
                            key: const Key('owner_add_row_btn'),
                            onPressed: () => _addRowDialog(),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('صف', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final r in t.rows)
                    ListTile(
                      dense: true,
                      title: Text(
                        t.columns
                            .map((c) => '${c.name}: ${r.cells[c.columnKey] ?? "—"}')
                            .join(' • '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _addRowDialog(r),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: AppColors.statusDanger),
                            onPressed: () async {
                              await _service.deleteUnusedRow(t.id, r.id);
                              if (mounted) setState(() {});
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'الخصومات المشروطة',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _addDiscountDialog,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('خصم', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  for (final d in t.discounts)
                    ListTile(
                      dense: true,
                      title: Text('${d.name} (${d.percentage}%)'),
                      subtitle: Text(d.conditionText, style: const TextStyle(fontSize: 11.5)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
