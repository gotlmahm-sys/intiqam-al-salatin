import 'package:flutter/material.dart';

import '../../core/widgets/unified_data_table.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';

/// لوحة إدارة اللاعبين والمجموعات خارج الحرب للمنسق (تدعم 300+ لاعب):
/// - البحث بالاسم أو UID، الفرز والتصفية بالمجموعة
/// - إنشاء وتعديل المجموعات وإضافة/إزالة اللاعبين دون تكرار بيانات اللاعب
/// - فتح بيانات اللاعب المصرح بها فقط في سياق الصلاحيات
class CoordinatorPlayersGroupsPanel extends StatefulWidget {
  final String coordinatorUserId;
  final AppRole coordinatorRole;
  final int kingdomNumber;
  final List<({String userId, String name})> players;

  const CoordinatorPlayersGroupsPanel({
    super.key,
    required this.coordinatorUserId,
    required this.coordinatorRole,
    required this.kingdomNumber,
    required this.players,
  });

  @override
  State<CoordinatorPlayersGroupsPanel> createState() =>
      _CoordinatorPlayersGroupsPanelState();
}

enum _PlayerSortMode { nameAsc, uidAsc, powerDesc }

class _CoordinatorPlayersGroupsPanelState
    extends State<CoordinatorPlayersGroupsPanel> {
  final _tableService = DynamicWarTablesService.instance;
  final _featureService = UnifiedFeatureService.instance;
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedGroupId;
  _PlayerSortMode _sortMode = _PlayerSortMode.nameAsc;
  int _currentPage = 0;
  static const int _pageSize = 50;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<({String userId, String name, String uid, double? power, List<String> groups})>
      _buildRows() {
    final allGroups = _tableService.groups;
    final statuses = _featureService.getCoordinatorOverviewForFeature(
      coordinatorUserId: widget.coordinatorUserId,
      coordinatorRole: widget.coordinatorRole,
      kingdomNumber: widget.kingdomNumber,
      featureKey: 'combat_power',
      kingdomPlayers: widget.players,
    );
    final powerByUser = <String, double?>{
      for (final s in statuses)
        s.playerUserId:
            s.state == CoordinatorAccessState.allowed ? s.canonicalValue : null,
    };

    // دمج قائمة الأعضاء من المملكة مع السجل الموحد دون تكرار
    final mergedById = <String, ({String userId, String name})>{
      for (final p in widget.players) p.userId: p,
    };
    for (final s in statuses) {
      mergedById.putIfAbsent(
        s.playerUserId,
        () => (userId: s.playerUserId, name: s.playerName),
      );
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final rows = mergedById.values.map((p) {
      final memberGroups = allGroups
          .where(
            (g) =>
                g.memberNames.contains(p.name) ||
                g.memberNames.contains(p.userId),
          )
          .map((g) => g.id)
          .toList();
      return (
        userId: p.userId,
        name: p.name,
        uid: p.userId=='demo_player'?'DEMO-1001':p.userId,
        power: powerByUser[p.userId],
        groups: memberGroups,
      );
    }).where((row) {
      if (q.isNotEmpty &&
          !row.name.toLowerCase().contains(q) &&
          !row.uid.toLowerCase().contains(q)) {
        return false;
      }
      if (_selectedGroupId != null && !row.groups.contains(_selectedGroupId)) {
        return false;
      }
      return true;
    }).toList();

    rows.sort((a, b) {
      return switch (_sortMode) {
        _PlayerSortMode.nameAsc => a.name.compareTo(b.name),
        _PlayerSortMode.uidAsc => a.uid.compareTo(b.uid),
        _PlayerSortMode.powerDesc => (b.power ?? -1).compareTo(a.power ?? -1),
      };
    });
    return rows;
  }

  Future<void> _showCreateOrEditGroupDialog([WarGroupDef? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final selectedMembers = Set<String>.from(existing?.memberNames ?? const []);
    final allRows = _buildRows();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'إنشاء مجموعة جديدة' : 'تعديل المجموعة'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('coord_group_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المجموعة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'اختيار اللاعبين (مصدر موحد دون تكرار):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: allRows.length,
                    itemBuilder: (_, i) {
                      final r = allRows[i];
                      final isChecked = selectedMembers.contains(r.name) ||
                          selectedMembers.contains(r.userId);
                      return CheckboxListTile(
                        dense: true,
                        value: isChecked,
                        title: Text(r.name, style: const TextStyle(fontSize: 13)),
                        subtitle: Text('UID: ${r.uid}', style: const TextStyle(fontSize: 11)),
                        onChanged: (val) {
                          setDlg(() {
                            if (val == true) {
                              selectedMembers.add(r.userId);
                            } else {
                              selectedMembers.remove(r.name);
                              selectedMembers.remove(r.userId);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('coord_group_save_btn'),
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                if (existing == null) {
                  _tableService.createGroup(
                    warId: 'kingdom_${widget.kingdomNumber}',
                    name: name,
                    sideType: DynamicTableType.kingdom,
                    memberNames: selectedMembers.toList(),
                  );
                } else {
                  _tableService.updateGroup(
                    groupId: existing.id,
                    name: name,
                    memberNames: selectedMembers.toList(),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                setState(() {});
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  void _openPlayerPermittedView(String userId, String name) {
    final specs = UnifiedFeatureService.defaultSpecs;
    final visibleEntries = <({String label, String value})>[];
    for (final spec in specs) {
      final list = _featureService.getCoordinatorOverviewForFeature(
        coordinatorUserId: widget.coordinatorUserId,
        coordinatorRole: widget.coordinatorRole,
        kingdomNumber: widget.kingdomNumber,
        featureKey: spec.featureKey,
        kingdomPlayers: [(userId: userId, name: name)],
      );
      final st = list.firstOrNull;
      if (st == null || st.state != CoordinatorAccessState.allowed) continue;
      final valStr = st.canonicalValue == null
          ? 'غير مدخل'
          : '${st.canonicalValue} ${st.canonicalUnit ?? spec.canonicalUnit}';
      visibleEntries.add((label: spec.displayName, value: valStr));
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('بيانات اللاعب المصرح بها: $name'),
        content: SizedBox(
          width: 400,
          child: visibleEntries.isEmpty
              ? const Text(
                  'لا توجد حقول مصرح بعرضها لهذا اللاعب حالياً (القراءة مقيدة بالصلاحيات المعتمدة).',
                  style: TextStyle(fontSize: 13),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: visibleEntries
                        .map(
                          (e) => ListTile(
                            dense: true,
                            title: Text(e.label, style: const TextStyle(fontSize: 13)),
                            trailing: Text(
                              e.value,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.lightNumericText,
                              ),
                            ),
                          ),
                        )
                        .toList(),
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

  @override
  Widget build(BuildContext context) {
    final groups = _tableService.groups;
    final rows = _buildRows();
    final isDesktop = MediaQuery.of(context).size.width >= 900;

    return Card(
      key: const Key('coord_players_groups_panel'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'إدارة اللاعبين والمجموعات (${rows.length} لاعب • ${groups.length} مجموعة)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                FilledButton.icon(
                  key: const Key('coord_new_group_btn'),
                  onPressed: () => _showCreateOrEditGroupDialog(),
                  icon: const Icon(Icons.group_add_outlined, size: 16),
                  label: const Text('مجموعة جديدة', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (groups.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('الكل', style: TextStyle(fontSize: 12)),
                    selected: _selectedGroupId == null,
                    onSelected: (_) => setState(() => _selectedGroupId = null),
                  ),
                  ...groups.map(
                    (g) => InputChip(
                      key: Key('coord_group_chip_${g.id}'),
                      label: Text(
                        '${g.name} (${g.memberNames.length})',
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _selectedGroupId == g.id,
                      onSelected: (_) => setState(
                        () => _selectedGroupId =
                            _selectedGroupId == g.id ? null : g.id,
                      ),
                      onDeleted: () => setState(() {
                        if (_selectedGroupId == g.id) _selectedGroupId = null;
                        _tableService.deleteGroup(g.id);
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const Key('coord_players_search_field'),
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'بحث بالاسم أو UID...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<_PlayerSortMode>(
                    key: const Key('coord_players_sort_dd'),
                    initialValue: _sortMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الفرز',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: _PlayerSortMode.nameAsc,
                        child: Text('الاسم (أ-ي)'),
                      ),
                      DropdownMenuItem(
                        value: _PlayerSortMode.uidAsc,
                        child: Text('UID'),
                      ),
                      DropdownMenuItem(
                        value: _PlayerSortMode.powerDesc,
                        child: Text('القوة الأعلى'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _sortMode = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: Text(
                    'لا يوجد لاعبون مطابقون للبحث أو المجموعة المختارة.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              )
            else ...[
              Builder(
                builder: (_) {
                  final totalPages = (rows.length / _pageSize).ceil();
                  final safePage = _currentPage.clamp(0, totalPages - 1);
                  final startIndex = safePage * _pageSize;
                  final endIndex = (startIndex + _pageSize).clamp(0, rows.length);
                  final pageItems = rows.sublist(startIndex, endIndex);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      UnifiedDataTable<
                        ({String userId, String name, String uid, double? power, List<String> groups})
                      >(
                        key: isDesktop
                            ? const Key('coord_players_desktop_table')
                            : const Key('coord_players_mobile_table'),
                        items: pageItems,
                        pinFirstColumn: true,
                        columns: [
                          UnifiedTableColumn(
                            id: 'name',
                            label: 'اللاعب',
                            width: isDesktop ? 170 : 120,
                            cellBuilder: (_, r) => Text(
                              r.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          UnifiedTableColumn(
                            id: 'uid',
                            label: 'UID',
                            width: 110,
                            isNumeric: true,
                            cellBuilder: (_, r) => Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                r.uid,
                                style: const TextStyle(
                                  color: AppColors.lightNumericText,
                                  fontWeight: FontWeight.w400,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                          UnifiedTableColumn(
                            id: 'power',
                            label: 'القوة',
                            width: 115,
                            isNumeric: true,
                            cellBuilder: (_, r) => Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                r.power != null ? r.power!.toStringAsFixed(0) : '—',
                                style: const TextStyle(
                                  color: AppColors.lightNumericText,
                                  fontWeight: FontWeight.w400,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                          UnifiedTableColumn(
                            id: 'participation',
                            label: 'المشاركة',
                            width: 85,
                            cellBuilder: (_, r) => Text(
                              r.power != null ? 'متاح' : 'محجوب',
                              style: TextStyle(
                                fontSize: 12,
                                color: r.power != null
                                    ? AppColors.statusSuccess
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          UnifiedTableColumn(
                            id: 'actions',
                            label: 'إجراء',
                            width: 95,
                            cellBuilder: (_, r) => TextButton(
                              onPressed: () => _openPlayerPermittedView(r.userId, r.name),
                              child: const Text('عرض المصرح', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            'عرض ${startIndex + 1}–$endIndex من أصل ${rows.length} (صفحة ${safePage + 1} من $totalPages)',
                            key: const Key('coord_players_pagination_summary'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w400,
                              fontFeatures: [FontFeature.tabularFigures()],
                              color: AppColors.lightNumericText,
                            ),
                          ),
                          if (totalPages > 1)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OutlinedButton(
                                  key: const Key('coord_players_prev_page_btn'),
                                  onPressed: safePage > 0
                                      ? () => setState(() => _currentPage = safePage - 1)
                                      : null,
                                  child: const Text('السابق', style: TextStyle(fontSize: 12)),
                                ),
                                const SizedBox(width: 6),
                                OutlinedButton(
                                  key: const Key('coord_players_next_page_btn'),
                                  onPressed: safePage < totalPages - 1
                                      ? () => setState(() => _currentPage = safePage + 1)
                                      : null,
                                  child: const Text('التالي', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
