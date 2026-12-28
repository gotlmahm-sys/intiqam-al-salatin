import '../../core/services/demo_data_seed_service.dart';
import '../../core/config/demo_mode_config.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../rbac/models/rbac_models.dart';

import 'package:flutter/material.dart';

import '../../core/widgets/platform_top_header.dart';
import '../../profile/models/player_profile_preferences.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';

/// مصمم الجداول الديناميكية للمملكة والخصم + إدخال الخصم المتجاوب للموبايل + سجل الخلية
class DynamicTableDesignerScreen extends StatefulWidget {
  final String warId;
  final int kingdomNumber;
  final String currentUserId;
  final String currentUserName;
  final bool isCoordinator;
  final DynamicTableType? initialTableType;
  final List<String> warFeatureKeys;
  final List<({String userId, String name})> kingdomPlayers;
  final String? kingdomId;
  final int opponentKingdomNumber;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const DynamicTableDesignerScreen({
    super.key,
    required this.warId,
    required this.kingdomNumber,
    required this.currentUserId,
    required this.currentUserName,
    this.isCoordinator = true,
    this.initialTableType,
    this.warFeatureKeys = const [],
    this.kingdomPlayers = const [],
    this.kingdomId,
    this.opponentKingdomNumber = 0,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<DynamicTableDesignerScreen> createState() =>
      _DynamicTableDesignerScreenState();
}

class _DynamicTableDesignerScreenState
    extends State<DynamicTableDesignerScreen> {
  final _service = DynamicWarTablesService.instance;
  final _featureSvc = UnifiedFeatureService.instance;
  final _tableNameCtrl = TextEditingController();

  DynamicTableType _selectedType = DynamicTableType.opponent;
  String _selectedFeatureKey = 'gold_count';
  double _selectedDefaultMult = 1.0;
  final Map<String, List<TextEditingController>> _rowNameCtrlsByTable = {};
  final Map<String, List<TextEditingController>> _rowUidCtrlsByTable = {};
  final Map<String, Map<String, TextEditingController>> _cellCtrlsByTable = {};
  final _groupNameCtrl = TextEditingController();
  final _oppNameCtrl = TextEditingController();
  final _oppUidCtrl = TextEditingController();
  final _oppRosterNameCtrl = TextEditingController(
    text: 'قائمة الخصم الأساسية',
  );
  final Set<String> _selectedKingdomMembers = {};
  final Set<String> _selectedOpponentRosterIds = {};

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialTableType ?? DynamicTableType.opponent;
    if (!DynamicWarTablesService.warSupportsResources(widget.warFeatureKeys)) {
      _selectedFeatureKey = 'troop_total';
    }
    _service.addListener(_refresh);
    _service.hydrate(
      warId: widget.warId,
      kingdomNumber: widget.kingdomNumber,
      kingdomId: widget.kingdomId,
    );
  }

  @override
  void dispose() {
    _service.removeListener(_refresh);
    _tableNameCtrl.dispose();
    _groupNameCtrl.dispose();
    _oppNameCtrl.dispose();
    _oppUidCtrl.dispose();
    _oppRosterNameCtrl.dispose();
    for (final list in _rowNameCtrlsByTable.values) {
      for (final c in list) {
        c.dispose();
      }
    }
    for (final list in _rowUidCtrlsByTable.values) {
      for (final c in list) {
        c.dispose();
      }
    }
    for (final map in _cellCtrlsByTable.values) {
      for (final c in map.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _addRowsToTable(String tableId, int count) {
    final list = _rowNameCtrlsByTable.putIfAbsent(tableId, () => []);
    final uidList = _rowUidCtrlsByTable.putIfAbsent(tableId, () => []);
    for (var i = 0; i < count; i++) {
      list.add(TextEditingController());
      uidList.add(TextEditingController());
    }
    setState(() {});
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  bool get _canBuild =>
      DemoModeConfig.isEnabled &&
      widget.isCoordinator &&
      widget.kingdomNumber == DemoModeConfig.demoKingdomNumber &&
      SupabaseAuthService.instance.currentSession.primaryRole ==
          AppRole.coordinator;
  final _query = <String, String>{}, _sort = <String, String>{};
  Future<void> _design([DynamicWarTableDef? base, bool copy = false]) async {
    if (!_canBuild) return;
    final roster = widget.kingdomPlayers;
    final keys = base?.columns.map((c) => c.featureKey).toList() ?? <String>[];
    final ids =
        base?.playerIds
            .where((id) => roster.any((p) => p.userId == id))
            .toSet() ??
        <String>{};
    String name = base?.name ?? '', filter = '';
    final options = DemoDataSeedService.shareLabels;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: FractionallySizedBox(
            heightFactor: .9,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      TextFormField(
                        initialValue: name,
                        decoration: const InputDecoration(
                          labelText: 'اسم جدول اللاعبين',
                        ),
                        onChanged: (v) => refresh(() => name = v),
                      ),
                      for (final k in keys)
                        ListTile(
                          dense: true,
                          title: Text(options[k] ?? k),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_upward, size: 17),
                                onPressed: keys.first == k
                                    ? null
                                    : () => refresh(() {
                                        final i = keys.indexOf(k);
                                        keys.removeAt(i);
                                        keys.insert(i - 1, k);
                                      }),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 17),
                                onPressed: () => refresh(() => keys.remove(k)),
                              ),
                            ],
                          ),
                        ),
                      Wrap(
                        spacing: 5,
                        children: [
                          for (final e in options.entries)
                            if (!keys.contains(e.key) &&
                                (e.key == 'combat_power' ||
                                    e.key == 'player_castle' ||
                                    DynamicWarTablesService.warSupportsResources(
                                      widget.warFeatureKeys,
                                    )))
                              ActionChip(
                                label: Text(e.value),
                                onPressed: () => refresh(() => keys.add(e.key)),
                              ),
                        ],
                      ),
                      const Divider(),
                      Text('المشاركون • ${ids.length}'),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final g in _service.groups.where(
                            (g) =>
                                g.sideType == DynamicTableType.kingdom &&
                                (g.warId == widget.warId ||
                                    g.warId ==
                                        'kingdom_${widget.kingdomNumber}'),
                          ))
                            ActionChip(
                              label: Text(g.name),
                              onPressed: () => refresh(
                                () => ids.addAll(
                                  roster
                                      .where(
                                        (p) =>
                                            g.memberNames.contains(p.userId) ||
                                            g.memberNames.contains(p.name),
                                      )
                                      .map((p) => p.userId),
                                ),
                              ),
                            ),
                        ],
                      ),
                      TextField(
                        decoration: const InputDecoration(
                          labelText: 'بحث بالاسم أو المعرّف',
                        ),
                        onChanged: (v) => refresh(() => filter = v.trim()),
                      ),
                      for (final p in roster)
                        if (p.name.contains(filter) ||
                            p.userId.contains(filter))
                          CheckboxListTile(
                            dense: true,
                            title: Text(p.name),
                            value: ids.contains(p.userId),
                            onChanged: (v) => refresh(() {
                              if (v == true) {
                                ids.add(p.userId);
                              } else {
                                ids.remove(p.userId);
                              }
                            }),
                          ),
                    ],
                  ),
                ),
                SafeArea(
                  child: FilledButton(
                    onPressed:
                        name.trim().isEmpty || keys.isEmpty || ids.isEmpty
                        ? null
                        : () async {
                            await _service.saveRosterTemplate(
                              warId: widget.warId,
                              kingdom: widget.kingdomNumber,
                              name: name,
                              ids: ids.toList(),
                              keys: keys,
                              editId: copy ? null : base?.id,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    child: const Text('حفظ الجدول كقالب'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rosterTable(DynamicWarTableDef t) {
    final q = _query[t.id] ?? '';
    final players = widget.kingdomPlayers
        .where(
          (p) =>
              t.playerIds.contains(p.userId) &&
              (p.name.contains(q) || p.userId.contains(q)),
        )
        .toList();
    final cells = <String, Map<String, double?>>{};
    for (final c in t.columns) {
      final statuses = _featureSvc.getCoordinatorOverviewForFeature(
        coordinatorUserId: SupabaseAuthService.instance.currentSession.userId,
        coordinatorRole: AppRole.coordinator,
        kingdomNumber: widget.kingdomNumber,
        featureKey: c.featureKey,
        kingdomPlayers: players,
      );
      cells[c.featureKey] = {
        for (final s in statuses)
          s.playerUserId: s.state == CoordinatorAccessState.allowed
              ? s.canonicalValue
              : null,
      };
    }
    final sort = cells[_sort[t.id]];
    if (sort != null) {
      players.sort(
        (a, b) => (sort[b.userId] ?? -1).compareTo(sort[a.userId] ?? -1),
      );
    }
    Widget cell(double? v) => Text(
      v == null ? '—' : v.toString().replaceFirst(RegExp(r'\.0$'), ''),
      textDirection: TextDirection.ltr,
      style: const TextStyle(
        color: Color(0xff111827),
        fontWeight: FontWeight.normal,
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${t.name} • ${players.length} لاعب'),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => _design(t),
                  child: const Text('تعديل'),
                ),
                TextButton(
                  onPressed: () => _design(t, true),
                  child: const Text('نسخ القالب'),
                ),
              ],
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'تصفية اللاعبين'),
              onChanged: (v) => setState(() => _query[t.id] = v.trim()),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                horizontalMargin: 6,
                columns: [
                  const DataColumn(label: Text('اللاعب')),
                  for (final c in t.columns)
                    DataColumn(
                      label: Text(c.columnLabel),
                      onSort: (_, _) =>
                          setState(() => _sort[t.id] = c.featureKey),
                    ),
                ],
                rows: [
                  for (final p in players)
                    DataRow(
                      cells: [
                        DataCell(Text(p.name)),
                        for (final c in t.columns)
                          DataCell(cell(cells[c.featureKey]?[p.userId])),
                      ],
                    ),
                  DataRow(
                    cells: [
                      const DataCell(Text('إجمالي المتاح')),
                      for (final c in t.columns)
                        DataCell(
                          cell(
                            c.featureKey == 'player_castle' ||
                                    cells[c.featureKey]!.values
                                        .whereType<double>()
                                        .isEmpty
                                ? null
                                : cells[c.featureKey]!.values
                                      .whereType<double>()
                                      .reduce((a, b) => a + b),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Text(
              '— غير مدخل أو غير مصرح • اضغط عنوان العمود للفرز',
              style: TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createQuickTable() async {
    final name = _tableNameCtrl.text.trim().isEmpty
        ? 'جدول ${_selectedType == DynamicTableType.opponent ? 'الخصم' : 'المملكة'}'
        : _tableNameCtrl.text.trim();
    final spec = _featureSvc.getSpec(_selectedFeatureKey)!;

    await _service.createTable(
      warId: widget.warId,
      kingdomNumber: widget.kingdomNumber,
      name: name,
      tableType: _selectedType,
      columns: [
        DynamicTableColumnDef(
          id: 'col_${spec.featureKey}',
          featureKey: spec.featureKey,
          columnLabel: spec.displayName,
          displayOrder: 1,
          defaultMultiplier: _selectedDefaultMult,
        ),
      ],
    );
    _tableNameCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final rawCols = _featureSvc.tableColumnFeaturesForWar('kingdom_war');
    final allowRes = DynamicWarTablesService.warSupportsResources(
      widget.warFeatureKeys,
    );
    final allowArmy = DynamicWarTablesService.warSupportsArmy(
      widget.warFeatureKeys,
    );
    final availableCols = rawCols.where((s) {
      if (!allowRes && s.category == 'resources') return false;
      if (!allowArmy && s.category == 'army') return false;
      return true;
    }).toList();
    if (availableCols.isNotEmpty &&
        !availableCols.any((s) => s.featureKey == _selectedFeatureKey)) {
      _selectedFeatureKey = availableCols.first.featureKey;
    }
    final warTables = _service.tables
        .where((t) => t.warId == widget.warId)
        .toList();
    final warGroups = _service.groups
        .where((g) => g.warId == widget.warId)
        .toList();
    final oppRoster = _service.opponentRosterForWar(widget.warId);
    final statSuggestions = DynamicWarTablesService.readyStatSuggestionsForWar(
      widget.warFeatureKeys,
    );

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'الجداول الديناميكية ومقارنات الحرب',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_canBuild)
            FilledButton.icon(
              onPressed: () => _design(),
              icon: const Icon(Icons.table_chart_outlined, size: 18),
              label: const Text('جدول من بيانات اللاعبين'),
            ),
          if (_canBuild &&
              _service.tables.any(
                (t) =>
                    t.kingdomNumber == widget.kingdomNumber &&
                    t.playerIds.isNotEmpty &&
                    t.warId != widget.warId,
              ))
            PopupMenuButton<DynamicWarTableDef>(
              onSelected: (t) => _design(t, true),
              itemBuilder: (_) => [
                for (final t in _service.tables.where(
                  (t) =>
                      t.kingdomNumber == widget.kingdomNumber &&
                      t.playerIds.isNotEmpty &&
                      t.warId != widget.warId,
                ))
                  PopupMenuItem(value: t, child: Text(t.name)),
              ],
              child: const ListTile(
                leading: Icon(Icons.copy, size: 18),
                title: Text('استخدام قالب من جدول آخر'),
              ),
            ),
          if (widget.isCoordinator)
            Card(
              key: const Key('dynamic_table_creator_card'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'إنشاء جدول جديد (من سجل الميزات)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('dynamic_table_name_field'),
                      controller: _tableNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم الجدول',
                        hintText: 'مثال: بيانات الخصم - الحرب الأولى',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SizedBox(
                          width: 140,
                          child: DropdownButtonFormField<DynamicTableType>(
                            key: const Key('dynamic_table_type_dd'),
                            isExpanded: true,
                            initialValue: _selectedType,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: DynamicTableType.opponent,
                                child: Text('جدول خصم'),
                              ),
                              DropdownMenuItem(
                                value: DynamicTableType.kingdom,
                                child: Text('جدول المملكة'),
                              ),
                              DropdownMenuItem(
                                value: DynamicTableType.comparison,
                                child: Text('جدول مقارنة'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _selectedType = v);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 175,
                          child: DropdownButtonFormField<String>(
                            key: const Key('dynamic_table_feature_dd'),
                            isExpanded: true,
                            initialValue: _selectedFeatureKey,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            items: availableCols
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s.featureKey,
                                    child: Text(
                                      s.displayName,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _selectedFeatureKey = v);
                              }
                            },
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: DropdownButtonFormField<double>(
                            key: const Key('dynamic_table_mult_dd'),
                            isExpanded: true,
                            initialValue: _selectedDefaultMult,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(value: 1.0, child: Text('×1')),
                              DropdownMenuItem(
                                value: 1000.0,
                                child: Text('×1,000'),
                              ),
                              DropdownMenuItem(
                                value: 1000000.0,
                                child: Text('×1,000,000'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _selectedDefaultMult = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const Key('create_dynamic_table_btn'),
                      onPressed: _createQuickTable,
                      icon: const Icon(Icons.add_chart),
                      label: const Text('حفظ الجدول'),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.isCoordinator) const SizedBox(height: 12),
          if (widget.isCoordinator)
            _buildThreeReadyPresetsCard(warGroups, statSuggestions),
          const SizedBox(height: 14),
          Text(
            'الجداول المرتبطة بالحرب (${warTables.length})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          if (warTables.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('لا توجد جداول ديناميكية مضافة لهذه الحرب بعد.'),
              ),
            )
          else
            ...warTables.map((t) {
              if (t.playerIds.isNotEmpty) {
                return _canBuild ? _rosterTable(t) : const SizedBox.shrink();
              }
              final visibleCols = _service.visibleColumnsForActor(
                table: t,
                actorUserId: widget.currentUserId,
                isCoordinatorOrManager: widget.isCoordinator,
              );
              final statusLabel = switch (t.publishStatus) {
                TablePublishStatus.draft => 'مسودة',
                TablePublishStatus.preview => 'معاينة',
                TablePublishStatus.published => 'منشور',
              };
              return Card(
                key: Key('dynamic_table_card_${t.id}'),
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (widget.isCoordinator)
                            PopupMenuButton<TablePublishStatus>(
                              key: Key('table_publish_menu_${t.id}'),
                              initialValue: t.publishStatus,
                              onSelected: (next) =>
                                  _service.setTablePublishStatus(
                                    tableId: t.id,
                                    status: next,
                                  ),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: TablePublishStatus.draft,
                                  child: Text('مسودة (Draft)'),
                                ),
                                PopupMenuItem(
                                  value: TablePublishStatus.preview,
                                  child: Text('معاينة (Preview)'),
                                ),
                                PopupMenuItem(
                                  value: TablePublishStatus.published,
                                  child: Text('نشر (Published)'),
                                ),
                              ],
                              child: Chip(
                                label: Text(
                                  '$statusLabel • v${t.schemaVersion}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            )
                          else
                            Chip(
                              label: Text(
                                '$statusLabel • v${t.schemaVersion}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          const SizedBox(width: 6),
                          Chip(
                            label: Text(
                              t.tableType == DynamicTableType.opponent
                                  ? 'خصم'
                                  : (t.tableType == DynamicTableType.comparison
                                        ? 'مقارنة'
                                        : 'مملكة'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (visibleCols.isEmpty)
                        const Text(
                          'لا توجد أعمدة مرئية لك في هذا الجدول.',
                          style: TextStyle(fontSize: 12),
                        )
                      else ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: visibleCols
                              .map(
                                (c) => InputChip(
                                  key: Key('table_col_chip_${t.id}_${c.id}'),
                                  label: Text(
                                    '${c.columnLabel} (×${formatNumberReadable(c.defaultMultiplier)})',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onDeleted: widget.isCoordinator
                                      ? () => _service.archiveTableColumn(
                                          tableId: t.id,
                                          columnId: c.id,
                                        )
                                      : null,
                                  deleteButtonTooltipMessage: 'أرشفة العمود',
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 8),
                        _buildExcelRowsColumnsGrid(t, visibleCols),
                      ],
                      if (t.archivedColumns.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'أعمدة مؤرشفة (السجل محفوظ): ${t.archivedColumns.map((a) => a.columnLabel).join('، ')}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),
          // مجموعات المملكة والخصم (قابلة للتعديل والحذف أثناء الحرب)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'مجموعات المملكة (تحديد بالـ Checkbox وحفظ بالاسم)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  if (widget.kingdomPlayers.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final p in widget.kingdomPlayers)
                          FilterChip(
                            key: Key('kingdom_member_cb_${p.userId}'),
                            label: Text(
                              p.name,
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: _selectedKingdomMembers.contains(p.name),
                            onSelected: (v) {
                              setState(() {
                                if (v) {
                                  _selectedKingdomMembers.add(p.name);
                                } else {
                                  _selectedKingdomMembers.remove(p.name);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('war_group_name_input'),
                          controller: _groupNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم المجموعة (مثال: مجموعة 1)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const Key('create_war_group_btn'),
                        onPressed: () {
                          _service.createGroup(
                            warId: widget.warId,
                            name: _groupNameCtrl.text,
                            sideType: _selectedType,
                            memberNames: _selectedKingdomMembers.toList(),
                          );
                          _groupNameCtrl.clear();
                          _selectedKingdomMembers.clear();
                        },
                        icon: const Icon(Icons.group_add_outlined, size: 16),
                        label: const Text(
                          'إضافة',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final grp in warGroups)
                    ListTile(
                      key: Key('war_group_tile_${grp.id}'),
                      dense: true,
                      leading: Icon(
                        grp.sideType == DynamicTableType.opponent
                            ? Icons.shield_outlined
                            : Icons.castle_outlined,
                        size: 18,
                      ),
                      title: Text(grp.name),
                      subtitle: Text(
                        '${grp.sideType == DynamicTableType.opponent ? 'مجموعة خصم' : 'مجموعة مملكة'} (${grp.memberNames.length} عضو)',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: IconButton(
                        key: Key('delete_war_group_${grp.id}'),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => _service.deleteGroup(grp.id),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('opponent_roster_card'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'قائمة الخصوم (الاسم | UID) وتقسيم المجموعات بنقرة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('opp_roster_name_input'),
                          controller: _oppNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'العمود 1: الاسم',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const Key('opp_roster_uid_input'),
                          controller: _oppUidCtrl,
                          decoration: const InputDecoration(
                            labelText: 'العمود 2: UID',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('opp_roster_group_label_input'),
                          controller: _oppRosterNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم قائمة الخصم',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const Key('add_opp_roster_btn'),
                        onPressed: () async {
                          if (_oppNameCtrl.text.trim().isEmpty &&
                              _oppUidCtrl.text.trim().isEmpty) {
                            return;
                          }
                          await _service.saveOpponentRosterEntry(
                            warId: widget.warId,
                            kingdomNumber: widget.kingdomNumber,
                            opponentKingdomNumber: widget.opponentKingdomNumber,
                            displayName: _oppNameCtrl.text,
                            uid: _oppUidCtrl.text,
                            rosterGroupName: _oppRosterNameCtrl.text,
                            kingdomId: widget.kingdomId,
                          );
                          _oppNameCtrl.clear();
                          _oppUidCtrl.clear();
                        },
                        icon: const Icon(Icons.person_add_alt_1, size: 16),
                        label: const Text(
                          'حفظ خصم',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  if (oppRoster.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final m in oppRoster)
                          FilterChip(
                            key: Key('opp_roster_chip_${m.id}'),
                            label: Text(
                              '${m.displayName} (${m.uid})',
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: _selectedOpponentRosterIds.contains(m.id),
                            onSelected: (v) {
                              setState(() {
                                if (v) {
                                  _selectedOpponentRosterIds.add(m.id);
                                } else {
                                  _selectedOpponentRosterIds.remove(m.id);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        key: const Key('split_opp_subgroup_btn'),
                        onPressed: () {
                          final picked = oppRoster
                              .where(
                                (m) =>
                                    _selectedOpponentRosterIds.isEmpty ||
                                    _selectedOpponentRosterIds.contains(m.id),
                              )
                              .map((m) => m.displayName)
                              .toList();
                          _service.splitOpponentRosterIntoGroup(
                            warId: widget.warId,
                            groupName:
                                'مجموعة خصم ${warGroups.where((g) => g.sideType == DynamicTableType.opponent).length + 1}',
                            memberNames: picked,
                          );
                          _selectedOpponentRosterIds.clear();
                        },
                        icon: const Icon(Icons.call_split, size: 16),
                        label: const Text(
                          'تقسيم كمجموعة خصم فرعية',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThreeReadyPresetsCard(
    List<WarGroupDef> warGroups,
    List<ReadyStatSuggestion> suggestions,
  ) {
    final kingdomGroups = warGroups
        .where((g) => g.sideType == DynamicTableType.kingdom)
        .toList();
    return Card(
      key: const Key('three_ready_presets_card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'القوالب الجاهزة بنقرة واحدة (مفلترة بميزات الحرب)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('preset_kingdom_group_btn'),
                  onPressed: () async {
                    final grp = kingdomGroups.isNotEmpty
                        ? kingdomGroups.first
                        : _service.createGroup(
                            warId: widget.warId,
                            name: 'مجموعة 1',
                            sideType: DynamicTableType.kingdom,
                          );
                    final tbl = await _service.applyKingdomGroupPreset(
                      warId: widget.warId,
                      kingdomNumber: widget.kingdomNumber,
                      group: grp,
                      warFeatureKeys: widget.warFeatureKeys,
                    );
                    if (grp.memberNames.isNotEmpty) {
                      final list = _rowNameCtrlsByTable.putIfAbsent(
                        tbl.id,
                        () => [],
                      );
                      for (final m in grp.memberNames) {
                        list.add(TextEditingController(text: m));
                      }
                      setState(() {});
                    }
                  },
                  icon: const Icon(Icons.castle_outlined, size: 16),
                  label: const Text(
                    'قالب مجموعة المملكة',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const Key('preset_opponent_btn'),
                  onPressed: () async {
                    final tbl = await _service.applyOpponentPreset(
                      warId: widget.warId,
                      kingdomNumber: widget.kingdomNumber,
                      warFeatureKeys: widget.warFeatureKeys,
                    );
                    final roster = _service.opponentRosterForWar(widget.warId);
                    if (roster.isNotEmpty) {
                      final list = _rowNameCtrlsByTable.putIfAbsent(
                        tbl.id,
                        () => [],
                      );
                      for (final m in roster) {
                        list.add(
                          TextEditingController(
                            text: '${m.displayName} (${m.uid})',
                          ),
                        );
                      }
                      setState(() {});
                    }
                  },
                  icon: const Icon(Icons.shield_outlined, size: 16),
                  label: const Text(
                    'قالب الخصم',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'قالب الإحصائيات باقتراحات جاهزة:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in suggestions)
                  ActionChip(
                    key: Key('preset_stat_chip_${s.key}'),
                    label: Text(s.label, style: const TextStyle(fontSize: 11)),
                    onPressed: () {
                      _service.applySuggestedStatPreset(suggestion: s);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('تم تفعيل: ${s.label}')),
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// جدول صفوف وأعمدة حقيقي (إكسل) متوافق مع الموبايل بتثبيت العمود الأول وخلايا إدخال فارغة
  Widget _buildExcelRowsColumnsGrid(
    DynamicWarTableDef table,
    List<DynamicTableColumnDef> visibleCols,
  ) {
    final rowCtrls = _rowNameCtrlsByTable.putIfAbsent(table.id, () => []);
    final uidCtrls = _rowUidCtrlsByTable.putIfAbsent(table.id, () => []);
    while (uidCtrls.length < rowCtrls.length) {
      uidCtrls.add(TextEditingController());
    }
    final cellMap = _cellCtrlsByTable.putIfAbsent(table.id, () => {});

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            OutlinedButton.icon(
              key: Key('add_table_row_btn_${table.id}'),
              onPressed: () => _addRowsToTable(table.id, 1),
              icon: const Icon(Icons.add, size: 15),
              label: const Text('+ إضافة صف', style: TextStyle(fontSize: 11)),
            ),
            OutlinedButton.icon(
              key: Key('add_multi_table_rows_btn_${table.id}'),
              onPressed: () => _addRowsToTable(table.id, 5),
              icon: const Icon(Icons.playlist_add, size: 15),
              label: const Text(
                '+ إضافة 5 صفوف',
                style: TextStyle(fontSize: 11),
              ),
            ),
            FilledButton.tonalIcon(
              key: Key('extract_table_stats_btn_${table.id}'),
              onPressed: () {
                final suggestions =
                    DynamicWarTablesService.readyStatSuggestionsForWar(
                      widget.warFeatureKeys,
                    );
                for (final s in suggestions.take(3)) {
                  _service.applySuggestedStatPreset(suggestion: s);
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم استخراج الإحصائيات الجاهزة لـ "${table.name}" (${rowCtrls.length} صفوف).',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.auto_graph, size: 15),
              label: const Text(
                'استخراج الإحصائيات الجاهزة',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (rowCtrls.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'لا توجد صفوف بعد — اضغط «+ إضافة صف» لإدخال أسماء اللاعبين أو الخصوم.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          )
        else
          Container(
            key: Key('dynamic_table_excel_grid_${table.id}'),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // العمود الأول المثبت (خانة نصية لإدخال اسم اللاعب/الخصم)
                SizedBox(
                  width: 130,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 38,
                        alignment: AlignmentDirectional.centerStart,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.08),
                        child: Text(
                          table.tableType == DynamicTableType.opponent
                              ? 'اسم الخصم'
                              : 'اسم اللاعب',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      for (var r = 0; r < rowCtrls.length; r++)
                        Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                color: Theme.of(context).dividerColor,
                              ),
                            ),
                          ),
                          child: TextField(
                            key: Key('table_row_name_input_${table.id}_$r'),
                            controller: rowCtrls[r],
                            style: const TextStyle(fontSize: 11),
                            decoration: const InputDecoration(
                              hintText: 'اكتب الاسم...',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 6,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // الأعمدة المتمررة أفقياً بخلايا إدخال فارغة
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowHeight: 38,
                      dataRowMinHeight: 42,
                      dataRowMaxHeight: 42,
                      columnSpacing: 12,
                      horizontalMargin: 8,
                      columns: [
                        const DataColumn(
                          label: Text(
                            'UID',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        ...visibleCols.map(
                          (c) => DataColumn(
                            label: Text(
                              c.columnLabel,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                      rows: List.generate(
                        rowCtrls.length,
                        (r) => DataRow(
                          cells: [
                            DataCell(
                              SizedBox(
                                width: 84,
                                child: TextField(
                                  key: Key(
                                    'table_row_uid_input_${table.id}_$r',
                                  ),
                                  controller: uidCtrls[r],
                                  style: const TextStyle(fontSize: 11),
                                  decoration: const InputDecoration(
                                    hintText: 'UID',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 6,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            ...visibleCols.map((c) {
                              final ctrl = cellMap.putIfAbsent(
                                '${r}_${c.id}',
                                () => TextEditingController(),
                              );
                              return DataCell(
                                SizedBox(
                                  width: 84,
                                  child: TextField(
                                    key: Key(
                                      'table_cell_input_${table.id}_${r}_${c.id}',
                                    ),
                                    controller: ctrl,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(fontSize: 11),
                                    decoration: const InputDecoration(
                                      hintText: '0',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 6,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
