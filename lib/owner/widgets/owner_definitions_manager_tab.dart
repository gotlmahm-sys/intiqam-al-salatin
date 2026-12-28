import 'package:flutter/material.dart';

import '../../core/services/dynamic_definition_service.dart';
import '../../profile/models/dynamic_inventory_engine.dart';
import '../../profile/services/dynamic_inventory_repository.dart';
import '../../theme.dart';
import 'owner_tables_manager_screen.dart';

/// تبويب المالك لإدارة تعريفات الفئات والحقول وعناصر الحقيبة (§7، §8، §9)
class OwnerDefinitionsManagerTab extends StatefulWidget {
  const OwnerDefinitionsManagerTab({super.key});

  @override
  State<OwnerDefinitionsManagerTab> createState() =>
      _OwnerDefinitionsManagerTabState();
}

class _OwnerDefinitionsManagerTabState
    extends State<OwnerDefinitionsManagerTab> {
  final _defService = DynamicDefinitionService.instance;
  final _invRepo = DynamicInventoryRepository();
  List<DynamicInventoryItemDef> _invItems = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await _defService.ensureLoaded(forceReload: true);
    final items = await _invRepo.getPublishedItems();
    if (!mounted) return;
    setState(() {
      _invItems = items;
      _loading = false;
    });
  }

  Future<void> _showCategoryDialog([DynamicCategoryDef? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final orderCtrl = TextEditingController(text: '${existing?.order ?? 10}');
    final subCtrl = TextEditingController(
      text: existing?.subcategories.join(', ') ?? '',
    );
    var isEnabled = existing?.isEnabled ?? true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'إنشاء فئة جديدة' : 'تعديل الفئة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('owner_cat_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الفئة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('owner_cat_desc_field'),
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'وصف الفئة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('owner_cat_order_field'),
                  controller: orderCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الترتيب',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: subCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الفئات الفرعية (مفصولة بفاصلة)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('مفعلة وظاهرة للاعب'),
                  value: isEnabled,
                  onChanged: (v) => setDlg(() => isEnabled = v),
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
              key: const Key('owner_cat_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    final subs = subCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    await _defService.saveCategory(
      DynamicCategoryDef(
        id: existing?.id ?? 'cat_${DateTime.now().microsecondsSinceEpoch}',
        name: nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
        order: int.tryParse(orderCtrl.text.trim()) ?? 10,
        isEnabled: isEnabled,
        subcategories: subs,
      ),
    );
    await _load();
  }

  Future<void> _showFieldDialog([DynamicFieldDef? existing]) async {
    final cats = _defService.categories;
    if (cats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أنشئ فئة أولاً قبل إضافة الحقول.')),
      );
      return;
    }
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final keyCtrl = TextEditingController(
      text: existing?.fieldKey ?? 'fld_${DateTime.now().millisecondsSinceEpoch}',
    );
    final unitCtrl = TextEditingController(text: existing?.unit ?? '');
    final optionsCtrl = TextEditingController(
      text: existing?.options.join(', ') ?? '',
    );
    var catId = existing?.categoryId ?? cats.first.id;
    var dataType = existing?.dataType ?? DynamicFieldDataType.integer;
    var allowDecimal = existing?.allowDecimal ?? false;
    var isShareable = existing?.isShareable ?? true;
    var usableInTables = existing?.usableInTables ?? true;
    var usableInStats = existing?.usableInStats ?? true;
    var usableInRanking = existing?.usableInRanking ?? false;
    var usableInComparison = existing?.usableInComparison ?? true;
    var usableInWar = existing?.usableInWar ?? false;
    var useMultipliers = (existing?.multipliers.length ?? 0) > 1;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'إنشاء حقل جديد' : 'تعديل الحقل'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('owner_field_name_input'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الحقل',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('owner_field_key_input'),
                  controller: keyCtrl,
                  enabled: existing == null,
                  decoration: const InputDecoration(
                    labelText: 'المعرف الداخلي الثابت',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: const Key('owner_field_cat_dd'),
                  initialValue: cats.any((c) => c.id == catId)
                      ? catId
                      : cats.first.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الفئة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: cats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => catId = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<DynamicFieldDataType>(
                  key: const Key('owner_field_type_dd'),
                  initialValue: dataType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'نوع البيانات',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: DynamicFieldDataType.values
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
                  key: const Key('owner_field_unit_input'),
                  controller: unitCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الوحدة (اختياري)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (dataType == DynamicFieldDataType.singleChoice ||
                    dataType == DynamicFieldDataType.multiChoice) ...[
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
                if (dataType.supportsMultiplier)
                  SwitchListTile(
                    dense: true,
                    title: const Text('تفعيل المضاعفات (1..1B)'),
                    value: useMultipliers,
                    onChanged: (v) => setDlg(() => useMultipliers = v),
                  ),
                if (dataType == DynamicFieldDataType.decimal)
                  SwitchListTile(
                    dense: true,
                    title: const Text('السماح بالكسور العشرية'),
                    value: allowDecimal,
                    onChanged: (v) => setDlg(() => allowDecimal = v),
                  ),
                SwitchListTile(
                  dense: true,
                  title: const Text('قابل للمشاركة مع المنسق'),
                  value: isShareable,
                  onChanged: (v) => setDlg(() => isShareable = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('يظهر في الجداول'),
                  value: usableInTables,
                  onChanged: (v) => setDlg(() => usableInTables = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('يظهر في الإحصائيات والمقارنة'),
                  value: usableInStats && usableInComparison,
                  onChanged: (v) => setDlg(() {
                    usableInStats = v;
                    usableInComparison = v;
                  }),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('قابل للترتيب (Ranking)'),
                  value: usableInRanking,
                  onChanged: (v) => setDlg(() => usableInRanking = v),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('مستخدم في الحرب'),
                  value: usableInWar,
                  onChanged: (v) => setDlg(() => usableInWar = v),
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
              key: const Key('owner_field_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty || keyCtrl.text.trim().isEmpty) {
      return;
    }
    await _defService.saveField(
      DynamicFieldDef(
        fieldKey: keyCtrl.text.trim(),
        name: nameCtrl.text.trim(),
        categoryId: catId,
        dataType: dataType,
        unit: unitCtrl.text.trim(),
        multipliers: (dataType.supportsMultiplier && useMultipliers)
            ? const [1, 10, 100, 1000, 10000, 100000, 1000000, 1000000000]
            : const [1],
        allowDecimal: allowDecimal || dataType == DynamicFieldDataType.decimal,
        options: optionsCtrl.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        isShareable: isShareable,
        usableInTables: usableInTables,
        usableInStats: usableInStats,
        usableInComparison: usableInComparison,
        usableInRanking: usableInRanking,
        usableInWar: usableInWar,
      ),
    );
    await _load();
  }

  Future<void> _showBagItemDialog() async {
    final nameCtrl = TextEditingController();
    final groupCtrl = TextEditingController(text: 'مواد التطوير');
    final unitCtrl = TextEditingController(text: 'قطعة');
    var calcLinked = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('تعريف عنصر حقيبة / مادة جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('owner_bag_name_input'),
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم العنصر',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('owner_bag_group_input'),
                controller: groupCtrl,
                decoration: const InputDecoration(
                  labelText: 'الفئة',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('owner_bag_unit_input'),
                controller: unitCtrl,
                decoration: const InputDecoration(
                  labelText: 'الوحدة',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              SwitchListTile(
                dense: true,
                title: const Text('قابل للربط بالتطوير / الحاسبات مستقبلاً'),
                value: calcLinked,
                onChanged: (v) => setDlg(() => calcLinked = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('owner_bag_save_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('نشر العنصر'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    await _invRepo.publishCustomItem(
      DynamicInventoryItemDef(
        itemKey: 'item_${DateTime.now().microsecondsSinceEpoch}',
        titleArabic: nameCtrl.text.trim(),
        groupArabic: groupCtrl.text.trim().isEmpty
            ? 'أخرى'
            : groupCtrl.text.trim(),
        entryType: DynamicInventoryEntryType.directCount,
        unitArabic: unitCtrl.text.trim().isEmpty
            ? 'قطعة'
            : unitCtrl.text.trim(),
        calculatorLinked: calcLinked,
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: ListTile(
            key: const Key('owner_open_tables_mgr_tile'),
            leading: const Icon(Icons.table_chart_outlined, color: AppColors.lightPrimary),
            title: const Text(
              'إدارة جداول المعلومات والتطوير القابلة للتوسع',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'إنشاء الجداول المرجعية، تكاليف التطوير، الانتقال بين الرتب، والخصومات المشروطة',
              style: TextStyle(fontSize: 11.5),
            ),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const OwnerTablesManagerScreen(),
              ),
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
                        '1. فئات بيانات اللاعبين',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('owner_add_cat_btn'),
                      onPressed: () => _showCategoryDialog(),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('فئة جديدة', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_defService.categories.isEmpty)
                  const Text('لا توجد فئات ديناميكية مضافة بعد.', style: TextStyle(fontSize: 12))
                else
                  for (final c in _defService.categories)
                    ListTile(
                      dense: true,
                      title: Text(c.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${c.isEnabled ? "مفعلة" : "معطلة"} • ترتيب ${c.order}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _showCategoryDialog(c),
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
                        '2. تعريف الحقول الديناميكية',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('owner_add_field_btn'),
                      onPressed: () => _showFieldDialog(),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('حقل جديد', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_defService.fields.isEmpty)
                  const Text('لا توجد حقول ديناميكية مضافة بعد.', style: TextStyle(fontSize: 12))
                else
                  for (final f in _defService.fields)
                    ListTile(
                      dense: true,
                      title: Text(
                        '${f.name} (${f.fieldKey})',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${f.dataType.labelArabic} • ${f.isShareable ? "قابل للمشاركة" : "خاص"} • ${f.usableInTables ? "بالجداول" : ""}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _showFieldDialog(f),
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
                        '3. عناصر الحقيبة والمواد المنشورة',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('owner_add_bag_item_btn'),
                      onPressed: _showBagItemDialog,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('عنصر جديد', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in _invItems)
                  ListTile(
                    dense: true,
                    title: Text(item.titleArabic, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${item.groupArabic} • الوحدة: ${item.unitArabic}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Icon(
                      item.calculatorLinked ? Icons.link : Icons.inventory_2_outlined,
                      size: 16,
                      color: AppColors.lightPrimary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
