import 'package:flutter/material.dart';

import '../../calculators/screens/evolution_calculator_screen.dart';
import '../../core/widgets/unified_data_table.dart';
import '../../theme.dart';
import '../services/owner_dynamic_tables_service.dart';
import 'hero_knowledge_library_screen.dart';
import 'unified_reference_catalog_screen.dart';

/// واجهة التطوير الموحدة للاعب: تدمج جداول المعلومات والتطوير ومراحل التطوير والأبحاث والمشاهير والمكتبات (§36–§41)
class PublishedTablesExplorerScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const PublishedTablesExplorerScreen({
    super.key,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<PublishedTablesExplorerScreen> createState() =>
      _PublishedTablesExplorerScreenState();
}

class _PublishedTablesExplorerScreenState
    extends State<PublishedTablesExplorerScreen> {
  final _service = OwnerDynamicTablesService.instance;
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedSection = 'كافة الأقسام';
  String? _selectedSourceId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await _service.ensureLoaded(forceReload: true);
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final published = _service.publishedTables;
    final enabledSources = _service.enabledSources;
    final hasCelebrityContent = enabledSources.isNotEmpty ||
        published.any((t) => t.ownerOrExpertName.trim().isNotEmpty);
    final sections = <String>[
      'كافة الأقسام',
      'أقسام التطوير',
      if (hasCelebrityContent) 'المشاهير',
    ];
    if (!sections.contains(_selectedSection)) {
      _selectedSection = 'كافة الأقسام';
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = published.where((t) {
      if (_selectedSection == 'المشاهير') {
        if (_selectedSourceId != null) {
          final srcName = enabledSources
              .where((s) => s.id == _selectedSourceId)
              .firstOrNull
              ?.name;
          if (t.sourceId != _selectedSourceId &&
              (srcName == null || t.ownerOrExpertName != srcName)) {
            return false;
          }
        } else if (t.sourceId == null && t.ownerOrExpertName.trim().isEmpty) {
          return false;
        }
      }
      if (_selectedSection == 'أقسام التطوير' &&
          t.category != 'أقسام التطوير') {
        return false;
      }
      if (q.isNotEmpty &&
          !t.name.toLowerCase().contains(q) &&
          !t.description.toLowerCase().contains(q) &&
          !t.ownerOrExpertName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('معلومات وتطوير القلعة'),
        actions: [
          TextButton.icon(
            key: const Key('open_evolution_calculator_btn'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EvolutionCalculatorScreen(
                  onToggleTheme: widget.onToggleTheme ?? () {},
                  isDarkMode: widget.isDarkMode,
                ),
              ),
            ),
            icon: const Icon(Icons.calculate_outlined, size: 18),
            label: const Text('حاسبة التطوير', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: sections.map((s) {
                    return ChoiceChip(
                      label: Text(s, style: const TextStyle(fontSize: 12)),
                      selected: _selectedSection == s,
                      onSelected: (_) => setState(() {
                        _selectedSection = s;
                        if (s != 'المشاهير') _selectedSourceId = null;
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      key: const Key('all_sections_heroes_chip'),
                      avatar: const Icon(Icons.person_outline, size: 16),
                      label: const Text('مكتبة الأبطال', style: TextStyle(fontSize: 12)),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HeroKnowledgeLibraryScreen(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      ),
                    ),
                    ActionChip(
                      key: const Key('all_sections_weapons_cards_chip'),
                      avatar: const Icon(Icons.style_outlined, size: 16),
                      label: const Text('الأسلحة والبطاقات', style: TextStyle(fontSize: 12)),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => UnifiedReferenceCatalogScreen(
                            onToggleTheme: widget.onToggleTheme,
                            isDarkMode: widget.isDarkMode,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_selectedSection == 'المشاهير' && enabledSources.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('كل المشاهير', style: TextStyle(fontSize: 11.5)),
                        selected: _selectedSourceId == null,
                        onSelected: (_) => setState(() => _selectedSourceId = null),
                      ),
                      for (final src in enabledSources)
                        ChoiceChip(
                          key: Key('celebrity_chip_${src.id}'),
                          label: Text(src.name, style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedSourceId == src.id,
                          onSelected: (_) =>
                              setState(() => _selectedSourceId = src.id),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  key: const Key('published_tables_search_field'),
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'ابحث عن جدول...',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'لا توجد جداول منشورة مطابقة حالياً.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                else
                  for (final t in filtered)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        key: Key('pub_tbl_${t.id}'),
                        title: Text(
                          t.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          [
                            t.tableType.labelArabic,
                            if (t.ownerOrExpertName.isNotEmpty)
                              'الخبير: ${t.ownerOrExpertName}',
                            if (t.source.isNotEmpty) 'المصدر: ${t.source}',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: const Icon(Icons.chevron_left, size: 18),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                OwnerDynamicTableDetailScreen(table: t),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}

/// شاشة عرض الجدول الموحد (مناسبة للهاتف والكمبيوتر — دون أزرار حاسبة للجداول المرجعية)
class OwnerDynamicTableDetailScreen extends StatelessWidget {
  final OwnerDynamicTableDef table;

  const OwnerDynamicTableDetailScreen({super.key, required this.table});

  @override
  Widget build(BuildContext context) {
    final visibleCols = table.columns.where((c) => c.visibleToPlayer).toList();
    return Scaffold(
      appBar: AppBar(title: Text(table.name)),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    table.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      table.tableType.labelArabic,
                      if (table.source.isNotEmpty) 'المصدر: ${table.source}',
                      if (table.ownerOrExpertName.isNotEmpty)
                        'الخبير: ${table.ownerOrExpertName}',
                      'تحديث: ${table.lastUpdatedUtc.toIso8601String().substring(0, 10)}',
                    ].join(' • '),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  if (table.notes.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(table.notes, style: const TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (table.textBody.isNotEmpty) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  table.textBody,
                  style: const TextStyle(fontSize: 13.5, height: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (visibleCols.isEmpty && table.textBody.isEmpty)
            const Center(child: Text('لا توجد أعمدة مضافة في هذا الجدول بعد.'))
          else if (visibleCols.isNotEmpty)
            UnifiedDataTable<OwnerTableRowDef>(
              key: Key('detail_unified_table_${table.id}'),
              items: table.rows,
              pinFirstColumn: true,
              columns: visibleCols.map((c) {
                return UnifiedTableColumn<OwnerTableRowDef>(
                  id: c.columnKey,
                  label: c.unit.isNotEmpty ? '${c.name} (${c.unit})' : c.name,
                  width: 115,
                  isNumeric: c.dataType.isNumeric,
                  sortValue: c.sortable
                      ? (r) {
                          final v = r.cells[c.columnKey];
                          return v is num ? v.toDouble() : null;
                        }
                      : null,
                  cellBuilder: (_, r) {
                    final v = r.cells[c.columnKey];
                    if (v == null) {
                      return Text(
                        c.missingValueDisplay,
                        style: const TextStyle(fontSize: 12),
                      );
                    }
                    if (v is bool) {
                      return Text(v ? 'نعم' : 'لا',
                          style: const TextStyle(fontSize: 12));
                    }
                    if (c.dataType.isNumeric) {
                      final str = v is num && (v - v.roundToDouble()).abs() < 0.001
                          ? v.round().toString()
                          : v.toString();
                      return Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          str,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.lightNumericText,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      );
                    }
                    return Text(v.toString(), style: const TextStyle(fontSize: 12));
                  },
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
