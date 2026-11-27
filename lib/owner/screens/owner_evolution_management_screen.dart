import 'package:flutter/material.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../../evolution/services/evolution_table_repository.dart';
import '../../evolution/widgets/reference_image_viewer_dialog.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import 'evolution_table_editor_screen.dart';

/// الشاشة الإدارية الرئيسية لإدارة جداول التطوير لمالك النظام (Owner Evolution Management)
class OwnerEvolutionManagementScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final EvolutionTableRepository? repository;
  final AppRole? overrideRole;

  const OwnerEvolutionManagementScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.overrideRole,
  });

  @override
  State<OwnerEvolutionManagementScreen> createState() =>
      _OwnerEvolutionManagementScreenState();
}

class _OwnerEvolutionManagementScreenState
    extends State<OwnerEvolutionManagementScreen> {
  late final EvolutionTableRepository _repo;
  bool _isLoading = true;
  bool _isAuthorized = false;

  List<EvolutionCategory> _categories = [];
  List<EvolutionTable> _allTables = [];
  String? _selectedCategoryId;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalEvolutionTableRepository();
    _verifyAccessAndLoad();
  }

  Future<void> _verifyAccessAndLoad() async {
    setState(() => _isLoading = true);

    try {
      final role =
          widget.overrideRole ??
          await SupabaseAuthService.instance.getEffectiveRole();
      if (role != AppRole.owner) {
        setState(() {
          _isAuthorized = false;
          _isLoading = false;
        });
        return;
      }

      final cats = await _repo.getCategories(includeInactive: true);
      final tables = await _repo.getAllTables(callerRole: AppRole.owner);

      setState(() {
        _isAuthorized = true;
        _categories = cats;
        _allTables = tables;
        if (_selectedCategoryId == null && cats.isNotEmpty) {
          _selectedCategoryId = cats.first.id;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (e is UnauthorizedOperationException) {
        setState(() {
          _isAuthorized = false;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    }
  }

  // --- نافذة إنشاء قسم تطوير جديد ديناميكياً ---
  void _showCreateCategoryDialog() {
    final nameController = TextEditingController();
    final descController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.category, color: AppColors.primaryGold),
              SizedBox(width: 8),
              Text('إنشاء قسم تطوير جديد'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('category_name_input'),
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'اسم القسم *',
                  hintText: 'مثال: تطوير مقام البطل، تطوير القلاع',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                decoration: const InputDecoration(
                  labelText: 'وصف اختياري للقسم',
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
              key: const Key('submit_create_category_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
              ),
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;

                final now = DateTime.now().toUtc();
                final newCat = EvolutionCategory(
                  id: 'cat_${now.millisecondsSinceEpoch}',
                  name: name,
                  description: descController.text.trim(),
                  isActive: true,
                  createdAt: now,
                  updatedAt: now,
                );

                await _repo.saveCategory(newCat, callerRole: AppRole.owner);
                if (ctx.mounted) Navigator.of(ctx).pop();
                _verifyAccessAndLoad();
              },
              child: const Text(
                'إنشاء القسم',
                style: TextStyle(color: Colors.black),
              ),
            ),
          ],
        );
      },
    );
  }

  // --- تبديل حالة النشر ---
  Future<void> _togglePublishStatus(EvolutionTable table) async {
    final newStatus = table.isPublished
        ? EvolutionTableStatus.hidden
        : EvolutionTableStatus.published;

    await _repo.updateTableStatus(
      table.id,
      newStatus,
      callerRole: AppRole.owner,
    );
    _verifyAccessAndLoad();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus == EvolutionTableStatus.published
                ? 'تم نشر "${table.tableName}" في حاسبات اللاعبين!'
                : 'تم إخفاء "${table.tableName}" من حاسبات اللاعبين.',
          ),
          backgroundColor: newStatus == EvolutionTableStatus.published
              ? AppColors.statusSuccess
              : Colors.blueGrey,
        ),
      );
    }
  }

  String _normalizeArabic(String text) {
    var s = text.trim().toLowerCase();
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    s = s.replaceAll(RegExp(r'[أإآ]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll('ى', 'ي');
    s = s.replaceAll('ليفيل', 'ليفل');
    return s;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primaryGold),
        ),
      );
    }

    if (!_isAuthorized) {
      return Scaffold(
        appBar: AppBar(title: const Text('غير مصرح')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24.0),
            child: Text(
              'الوصول محجوب: إدارة جداول التطوير مخصصة لمالك النظام (Owner) فقط.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ),
      );
    }

    // تصفية الجداول حسب القسم والبحث
    var filteredTables = _allTables;
    if (_selectedCategoryId != null && _selectedCategoryId!.isNotEmpty) {
      filteredTables = filteredTables
          .where((t) => t.categoryId == _selectedCategoryId)
          .toList();
    }
    if (_searchQuery.trim().isNotEmpty) {
      final q = _normalizeArabic(_searchQuery.trim());
      filteredTables = filteredTables.where((t) {
        final name = _normalizeArabic(t.tableName);
        final evoType = _normalizeArabic(t.evolutionType);
        final desc = _normalizeArabic(t.description ?? '');
        final kwMatch = t.keywords.any((k) => _normalizeArabic(k).contains(q));
        final resMatch = t.resources.any(
          (r) => _normalizeArabic(r).contains(q),
        );
        return name.contains(q) ||
            evoType.contains(q) ||
            desc.contains(q) ||
            kwMatch ||
            resMatch;
      }).toList();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة جداول التطوير والتكاليف'),
        actions: [
          ElevatedButton.icon(
            key: const Key('owner_evolution_open_unified_import_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EvolutionTableEditorScreen(
                    categories: _categories,
                    repository: _repo,
                    onSaved: _verifyAccessAndLoad,
                    openUnifiedImportOnStart: true,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.input_rounded, size: 16),
            label: const Text(
              'مركز الاستيراد',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('create_new_evolution_table_fab'),
        backgroundColor: AppColors.primaryGold,
        icon: const Icon(Icons.input_rounded, color: Colors.black),
        label: const Text(
          'مركز استيراد وإضافة جدول (نص / JSON / صورة)',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => EvolutionTableEditorScreen(
                categories: _categories,
                repository: _repo,
                onSaved: _verifyAccessAndLoad,
                openUnifiedImportOnStart: true,
              ),
            ),
          );
        },
      ),
      body: Column(
        children: [
          // شريط الأقسام والبحث
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AppColors.darkSurface,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('owner_search_tables_input'),
                        decoration: InputDecoration(
                          hintText: 'البحث في جداول التطوير أو الموارد...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onChanged: (val) => setState(() => _searchQuery = val),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      key: const Key('create_category_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBronze,
                      ),
                      onPressed: _showCreateCategoryDialog,
                      icon: const Icon(Icons.create_new_folder, size: 16),
                      label: const Text('قسم جديد'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // شريط أقسام التطوير
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FilterChip(
                          label: const Text('كافة الأقسام'),
                          selected:
                              _selectedCategoryId == null ||
                              _selectedCategoryId!.isEmpty,
                          onSelected: (_) =>
                              setState(() => _selectedCategoryId = ''),
                          selectedColor: AppColors.primaryGold.withValues(
                            alpha: 0.3,
                          ),
                        ),
                      ),
                      for (final cat in _categories)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FilterChip(
                            label: Text(cat.name),
                            selected: _selectedCategoryId == cat.id,
                            onSelected: (_) =>
                                setState(() => _selectedCategoryId = cat.id),
                            selectedColor: AppColors.primaryGold.withValues(
                              alpha: 0.3,
                            ),
                            deleteIcon: const Icon(
                              Icons.delete_outline,
                              size: 14,
                              color: Colors.redAccent,
                            ),
                            onDeleted: () => _confirmDeleteCategory(cat),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // قائمة الجداول
          Expanded(
            child: filteredTables.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.table_chart_outlined,
                          size: 48,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 12),
                        const Text('لا توجد جداول تطوير في هذا القسم حتى الآن'),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          key: const Key('create_first_evolution_table_btn'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryGold,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => EvolutionTableEditorScreen(
                                  categories: _categories,
                                  repository: _repo,
                                  onSaved: _verifyAccessAndLoad,
                                  openUnifiedImportOnStart: true,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.input_rounded),
                          label: const Text(
                            'فتح مركز استيراد وإضافة جدول جديد',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                    itemCount: filteredTables.length,
                    itemBuilder: (context, index) {
                      final table = filteredTables[index];
                      return _buildTableCard(table);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteTable(EvolutionTable table) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('حذف الجدول نهائياً'),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف جدول "${table.tableName}" نهائياً من الواجهة والباك إند؟ لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _repo.deleteTable(
        table.id,
        callerRole: AppRole.owner,
        permanent: true,
      );
      setState(() {
        _allTables.removeWhere((t) => t.id == table.id);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم حذف جدول "${table.tableName}" نهائياً بنجاح.'),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteCategory(EvolutionCategory cat) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('حذف القسم نهائياً'),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف قسم "${cat.name}" نهائياً من الواجهة والباك إند؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _repo.deleteCategory(
        cat.id,
        callerRole: AppRole.owner,
        permanent: true,
      );
      setState(() {
        _categories.removeWhere((c) => c.id == cat.id);
        if (_selectedCategoryId == cat.id) _selectedCategoryId = '';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم حذف قسم "${cat.name}" نهائياً بنجاح.'),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    }
  }

  Widget _buildTableCard(EvolutionTable table) {
    Color statusColor;
    switch (table.status) {
      case EvolutionTableStatus.published:
        statusColor = AppColors.statusSuccess;
        break;
      case EvolutionTableStatus.approved:
        statusColor = Colors.blue;
        break;
      case EvolutionTableStatus.draft:
        statusColor = Colors.orange;
        break;
      case EvolutionTableStatus.hidden:
        statusColor = Colors.grey;
        break;
    }

    return Card(
      key: Key('table_card_${table.id}'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: AppColors.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: table.isPublished
              ? AppColors.primaryGold.withValues(alpha: 0.6)
              : Colors.white12,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              table.tableName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: statusColor,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              table.status.labelArabic,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'نوع التطوير: ${table.evolutionType} | المستويات: ${table.minLevel} إلى ${table.maxLevel} (${table.rows.length} صفاً)',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                // زر عرض الصورة المرجعية
                IconButton(
                  tooltip: 'عرض الصورة المرجعية الأصلية',
                  icon: const Icon(
                    Icons.photo_library_outlined,
                    color: AppColors.primaryGold,
                  ),
                  onPressed: () {
                    ReferenceImageViewerDialog.show(
                      context,
                      title: table.tableName,
                      imageFileName: table.imageFileName,
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (table.description != null && table.description!.isNotEmpty)
              Text(
                table.description!,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final res in table.resources)
                  Chip(
                    avatar: const Icon(
                      Icons.monetization_on_outlined,
                      size: 14,
                      color: AppColors.primaryGold,
                    ),
                    label: Text(res, style: const TextStyle(fontSize: 11)),
                    backgroundColor: AppColors.darkSurfaceSubtle,
                    visualDensity: VisualDensity.compact,
                  ),
                for (final rate in table.rates)
                  Chip(
                    label: Text(
                      rate.name,
                      style: const TextStyle(fontSize: 11),
                    ),
                    backgroundColor: Colors.white10,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const Divider(color: Colors.white12, height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    // زر تعديل ومراجعة
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_note, size: 16),
                      label: const Text('تعديل ومراجعة البيانات'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => EvolutionTableEditorScreen(
                              initialTable: table,
                              categories: _categories,
                              repository: _repo,
                              onSaved: _verifyAccessAndLoad,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    // زر حذف الجدول نهائياً
                    IconButton(
                      key: Key('delete_table_btn_${table.id}'),
                      icon: const Icon(
                        Icons.delete_forever,
                        color: Colors.redAccent,
                        size: 20,
                      ),
                      tooltip: 'حذف الجدول نهائياً من الواجهة والباك إند',
                      onPressed: () => _confirmDeleteTable(table),
                    ),
                  ],
                ),

                // زر النشر / إخفاء
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: table.isPublished
                        ? Colors.blueGrey
                        : AppColors.primaryGold,
                  ),
                  onPressed: () => _togglePublishStatus(table),
                  icon: Icon(
                    table.isPublished ? Icons.visibility_off : Icons.publish,
                    color: table.isPublished ? Colors.white : Colors.black,
                    size: 16,
                  ),
                  label: Text(
                    table.isPublished ? 'إخفاء من اللاعبين' : 'نشر للحاسبات',
                    style: TextStyle(
                      color: table.isPublished ? Colors.white : Colors.black,
                      fontWeight: FontWeight.bold,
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
}
