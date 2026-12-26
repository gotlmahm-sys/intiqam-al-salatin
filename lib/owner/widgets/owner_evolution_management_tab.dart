import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../../evolution/models/expert_evolution_models.dart';
import '../../evolution/services/evolution_table_repository.dart';
import '../../theme.dart';

/// تبويب إدارة جداول التطوير الرقمية والمشاهير والخبراء وإصداراتها في لوحة المالك
/// - يستخدم EvolutionTableRepository وExpertProfile وpublishTableVersion
/// - لا يخترع تكاليف تطوير ولا يسمح بإدخال SQL أو معادلات برمجية
class OwnerEvolutionManagementTab extends StatefulWidget {
  final EvolutionTableRepository? repository;

  const OwnerEvolutionManagementTab({super.key, this.repository});

  @override
  State<OwnerEvolutionManagementTab> createState() =>
      _OwnerEvolutionManagementTabState();
}

class _OwnerEvolutionManagementTabState
    extends State<OwnerEvolutionManagementTab> {
  static const String _expertsStorageKey = 'owner_expert_profiles_v1';
  static const String _guidesStorageKey = 'owner_content_guides_v1';

  late final EvolutionTableRepository _repo;
  bool _isLoading = true;
  String? _errorMessage;
  List<EvolutionTable> _tables = [];
  List<ExpertProfile> _experts = [];
  List<({String title, String category, String body})> _guides = [];

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalEvolutionTableRepository();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final tables = await _repo.getAllTables();
      final prefs = await SharedPreferences.getInstance();
      final expertsRaw = prefs.getString(_expertsStorageKey);
      final loadedExperts = <ExpertProfile>[];
      if (expertsRaw != null && expertsRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(expertsRaw) as List<dynamic>;
        for (final item in decoded) {
          final m = item as Map<String, dynamic>;
          final id = m['id']?.toString() ?? '';
          final name = m['name']?.toString() ?? '';
          if (id.isEmpty || name.isEmpty) continue;
          final linked = tables
              .where((t) => t.publisherName == name)
              .map(
                (t) => ExpertEvolutionTableRef(
                  tableId: t.id,
                  title: t.tableName,
                  category: t.evolutionType,
                  tableVersion: t.publishedVersion > 0
                      ? t.publishedVersion
                      : t.contentVersion,
                  authorName: name,
                  sourceLabel: t.sourceUrl,
                ),
              )
              .toList();
          loadedExperts.add(
            ExpertProfile(
              id: id,
              name: name,
              pageBio: m['pageBio']?.toString() ?? '',
              publishedTables: linked,
            ),
          );
        }
      }

      final guidesRaw = prefs.getString(_guidesStorageKey);
      final loadedGuides = <({String title, String category, String body})>[];
      if (guidesRaw != null && guidesRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(guidesRaw) as List<dynamic>;
        for (final item in decoded) {
          final m = item as Map<String, dynamic>;
          loadedGuides.add((
            title: m['title']?.toString() ?? '',
            category: m['category']?.toString() ?? 'عام',
            body: m['body']?.toString() ?? '',
          ));
        }
      }

      if (!mounted) return;
      setState(() {
        _tables = tables;
        _experts = loadedExperts;
        _guides = loadedGuides;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر تحميل جداول التطوير: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _saveExpertsList(List<ExpertProfile> list) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      list
          .map((e) => {'id': e.id, 'name': e.name, 'pageBio': e.pageBio})
          .toList(),
    );
    await prefs.setString(_expertsStorageKey, encoded);
  }

  bool _containsUnsafeCode(String input) {
    final lower = input.toLowerCase();
    return lower.contains('select ') ||
        lower.contains('drop ') ||
        lower.contains('insert ') ||
        lower.contains('delete ') ||
        lower.contains(';') ||
        lower.contains('eval(') ||
        lower.contains('=>');
  }

  Future<void> _showAddExpertDialog() async {
    final nameCtrl = TextEditingController();
    final bioCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة خبير / صاحب محتوى'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('owner_expert_name_field'),
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'اسم الخبير أو المصدر',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('owner_expert_bio_field'),
              controller: bioCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'نبذة أو وصف المصدر (اختياري)',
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
            key: const Key('owner_save_expert_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty || _containsUnsafeCode(name)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال اسم خبير صالح دون رموز برمجية.'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
      return;
    }
    final next = [
      ..._experts,
      ExpertProfile(
        id: 'expert_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        pageBio: bioCtrl.text.trim(),
      ),
    ];
    await _saveExpertsList(next);
    await _loadAll();
  }

  Future<void> _showCreateOrEditTableDialog({EvolutionTable? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.tableName ?? '');
    final publisherCtrl = TextEditingController(
      text: existing?.publisherName ??
          (_experts.isNotEmpty ? _experts.first.name : ''),
    );
    final typeCtrl = TextEditingController(
      text: existing?.evolutionType ?? 'تطوير رقمي',
    );
    final materialsCtrl = TextEditingController(
      text: existing != null && existing.resources.isNotEmpty
          ? existing.resources.join('، ')
          : '',
    );

    final draftRows = existing != null
        ? List<EvolutionTableRow>.from(existing.rows)
        : <EvolutionTableRow>[];

    final levelCtrl = TextEditingController();
    final costsCtrl = TextEditingController();
    String? validationError;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'إنشاء مسودة جدول تطوير رقمي'
                : 'تعديل مسودة الجدول',
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('owner_evo_table_name_field'),
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم الجدول *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('owner_evo_publisher_field'),
                    controller: publisherCtrl,
                    decoration: const InputDecoration(
                      labelText: 'صاحب الجدول أو الخبير *',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('owner_evo_type_field'),
                    controller: typeCtrl,
                    decoration: const InputDecoration(labelText: 'نوع التطوير *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('owner_evo_materials_field'),
                    controller: materialsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'المواد المطلوبة (مفصولة بفاصلة) *',
                      hintText: 'مثال: جمرة اللهب، الرماد الأزرق',
                    ),
                  ),
                  const Divider(height: 20),
                  const Text(
                    'إضافة مستوى وتكاليفه (المستويات والتكاليف)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: const Key('owner_evo_row_level_field'),
                          controller: levelCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'المستوى',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 4,
                        child: TextField(
                          key: const Key('owner_evo_row_costs_field'),
                          controller: costsCtrl,
                          decoration: const InputDecoration(
                            labelText: 'التكاليف بالترتيب (مثال: 10، 5)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filled(
                        key: const Key('owner_evo_add_row_btn'),
                        tooltip: 'إضافة مستوى',
                        icon: const Icon(Icons.add, size: 18),
                        onPressed: () {
                          final mats = materialsCtrl.text
                              .split(RegExp(r'[,،]'))
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                          final lvl = int.tryParse(levelCtrl.text.trim());
                          final rawNums = costsCtrl.text
                              .split(RegExp(r'[,،]'))
                              .map((e) => num.tryParse(e.trim()))
                              .toList();

                          if (mats.isEmpty) {
                            setDialogState(
                              () => validationError =
                                  'أدخل المواد المطلوبة أولاً قبل إضافة المستويات.',
                            );
                            return;
                          }
                          if (lvl == null || lvl < 1) {
                            setDialogState(
                              () => validationError =
                                  'رقم المستوى يجب أن يكون عدداً صحيحاً موجباً.',
                            );
                            return;
                          }
                          if (rawNums.length != mats.length ||
                              rawNums.any((n) => n == null || n < 0)) {
                            setDialogState(
                              () => validationError =
                                  'يجب إدخال ${mats.length} تكاليف رقمية غير سالبة مطابقة للمواد.',
                            );
                            return;
                          }
                          final costMap = <String, num>{};
                          for (var i = 0; i < mats.length; i++) {
                            costMap[mats[i]] = rawNums[i]!;
                          }
                          setDialogState(() {
                            validationError = null;
                            draftRows.removeWhere((r) => r.level == lvl);
                            draftRows.add(
                              EvolutionTableRow(
                                level: lvl,
                                costs: costMap,
                                isConfirmed: true,
                              ),
                            );
                            draftRows.sort((a, b) => a.level.compareTo(b.level));
                            levelCtrl.clear();
                            costsCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  if (validationError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      validationError!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.statusDanger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'الصفوف المضافة: ${draftRows.length}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('owner_evo_save_draft_btn'),
              onPressed: () {
                final tName = nameCtrl.text.trim();
                final pName = publisherCtrl.text.trim();
                final eType = typeCtrl.text.trim();
                final mats = materialsCtrl.text
                    .split(RegExp(r'[,،]'))
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                if (tName.isEmpty ||
                    pName.isEmpty ||
                    eType.isEmpty ||
                    mats.isEmpty) {
                  setDialogState(
                    () => validationError =
                        'يرجى استكمال الاسم والخبير والنوع والمواد.',
                  );
                  return;
                }
                if (_containsUnsafeCode(tName) ||
                    _containsUnsafeCode(pName) ||
                    _containsUnsafeCode(eType)) {
                  setDialogState(
                    () => validationError =
                        'يُمنع إدخال أوامر SQL أو تعبيرات برمجية.',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ المسودة'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    final mats = materialsCtrl.text
        .split(RegExp(r'[,،]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final now = DateTime.now().toUtc();
    final uid = SupabaseAuthService.instance.currentSession.userId.isNotEmpty
        ? SupabaseAuthService.instance.currentSession.userId
        : 'owner';
    final table = EvolutionTable(
      id: existing?.id ?? 'evo_tbl_${now.millisecondsSinceEpoch}',
      categoryId: existing?.categoryId ?? 'titan_legacy',
      tableName: nameCtrl.text.trim(),
      evolutionType: typeCtrl.text.trim(),
      publisherName: publisherCtrl.text.trim(),
      status: EvolutionTableStatus.draft,
      resources: mats,
      rows: draftRows,
      contentVersion: (existing?.contentVersion ?? 0) + 1,
      publishedVersion: existing?.publishedVersion ?? 0,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      ownerUserId: uid,
    );
    try {
      await _repo.saveTable(table);
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر حفظ الجدول: $e'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    }
  }

  void _showPreviewDialog(EvolutionTable table) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('معاينة: ${table.tableName}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'الخبير/المصدر: ${table.publisherName} • النوع: ${table.evolutionType}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  'الحالة: ${table.status.labelArabic} • الإصدار المنشور: v${table.publishedVersion} (المحتوى: v${table.contentVersion})',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 10),
                if (table.rows.isEmpty)
                  const Text('لا توجد صفوف مستويات مدخلة في هذا الجدول بعد.')
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: [
                        const DataColumn(label: Text('المستوى')),
                        ...table.resources.map(
                          (res) => DataColumn(label: Text(res)),
                        ),
                      ],
                      rows: table.rows.take(50).map((row) {
                        return DataRow(
                          cells: [
                            DataCell(Text('${row.level}')),
                            ...table.resources.map(
                              (res) => DataCell(
                                Text(
                                  row.costs[res]?.toString() ?? '—',
                                  style: const TextStyle(
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _publishTable(EvolutionTable table) async {
    if (table.rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يمكن نشر جدول فارغ؛ أضف مستويات وتكاليف أولاً.'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
      return;
    }
    try {
      final ver = await _repo.publishTableVersion(
        table.id,
        changelog: 'نشر عبر لوحة المالك',
      );
      await _loadAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم نشر "${table.tableName}" بالإصدار v${ver.versionNumber}.',
          ),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر النشر: $e'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    }
  }

  Future<void> _showAddGuideDialog() async {
    final titleCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'شروحات ومعلومات');
    final bodyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة شرح / معلومة مرجعية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'العنوان'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: catCtrl,
              decoration: const InputDecoration(labelText: 'التصنيف'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: bodyCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'المحتوى التوضيحي'),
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
    );
    if (ok != true) return;
    final title = titleCtrl.text.trim();
    final body = bodyCtrl.text.trim();
    if (title.isEmpty ||
        body.isEmpty ||
        _containsUnsafeCode(title) ||
        _containsUnsafeCode(body)) {
      return;
    }
    final next = [
      ..._guides,
      (title: title, category: catCtrl.text.trim(), body: body),
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _guidesStorageKey,
      jsonEncode(
        next
            .map(
              (g) => {'title': g.title, 'category': g.category, 'body': g.body},
            )
            .toList(),
      ),
    );
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_errorMessage!),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _loadAll,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'جداول التطوير الرقمية وإصداراتها',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  key: const Key('owner_add_expert_btn'),
                  onPressed: _showAddExpertDialog,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                  label: const Text('إضافة خبير'),
                ),
                OutlinedButton.icon(
                  key: const Key('owner_add_guide_btn'),
                  onPressed: _showAddGuideDialog,
                  icon: const Icon(Icons.menu_book_outlined, size: 16),
                  label: const Text('إضافة شرح'),
                ),
                FilledButton.icon(
                  key: const Key('owner_create_evo_table_btn'),
                  onPressed: () => _showCreateOrEditTableDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('جدول جديد'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_tables.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: const Text(
              'لا توجد جداول تطوير حالياً. أنشئ مسودة جديدة لتغذية المنصة.',
            ),
          )
        else
          ..._tables.map(
            (t) => Container(
              key: Key('owner_evo_table_card_${t.id}'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.tableName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Chip(
                        label: Text(
                          '${t.status.labelArabic} • v${t.publishedVersion}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'الخبير/المصدر: ${t.publisherName} • النوع: ${t.evolutionType} • المواد: ${t.resources.join("، ")} • المستويات: ${t.rows.length}',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        key: Key('owner_preview_table_${t.id}'),
                        onPressed: () => _showPreviewDialog(t),
                        icon: const Icon(Icons.visibility_outlined, size: 15),
                        label: const Text('معاينة'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _showCreateOrEditTableDialog(existing: t),
                        icon: const Icon(Icons.edit_outlined, size: 15),
                        label: const Text('تعديل المسودة'),
                      ),
                      FilledButton.icon(
                        key: Key('owner_publish_table_${t.id}'),
                        onPressed: () => _publishTable(t),
                        icon: const Icon(Icons.publish_outlined, size: 15),
                        label: const Text('نشر إصدار'),
                      ),
                      if (t.status != EvolutionTableStatus.archived)
                        TextButton.icon(
                          onPressed: () async {
                            await _repo.archiveTable(t.id);
                            await _loadAll();
                          },
                          icon: const Icon(Icons.archive_outlined, size: 15),
                          label: const Text('أرشفة'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        const Text(
          'المشاهير والخبراء المعتمدون',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (_experts.isEmpty)
          Text(
            'لم يُضف خبراء بعد. استخدم زر "إضافة خبير" لبناء المكتبة تدريجياً.',
            style: TextStyle(fontSize: 12, color: textMuted),
          )
        else
          ..._experts.map(
            (e) => ListTile(
              dense: true,
              leading: const Icon(Icons.verified_outlined, size: 18),
              title: Text(e.name),
              subtitle: Text(
                'جداول منسوبة: ${e.publishedTables.length}${e.pageBio.isNotEmpty ? " • ${e.pageBio}" : ""}',
                style: TextStyle(fontSize: 11, color: textMuted),
              ),
            ),
          ),
        if (_guides.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            'المعلومات والشروحات المرجعية',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ..._guides.map(
            (g) => ListTile(
              dense: true,
              leading: const Icon(Icons.menu_book_outlined, size: 18),
              title: Text('${g.title} (${g.category})'),
              subtitle: Text(g.body, style: const TextStyle(fontSize: 11)),
            ),
          ),
        ],
      ],
    );
  }
}
