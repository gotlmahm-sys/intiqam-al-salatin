import 'package:flutter/material.dart';

import '../../core/services/dynamic_definition_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_data_table.dart';
import '../../features/models/unified_feature_models.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../features/services/kingdom_statistics_engine.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';

/// شاشة جدول المملكة الموحد والإحصائيات وقوالب الجداول (تعمل خارج الحروب للمنسق وقائد المملكة)
class KingdomStatsTablesScreen extends StatefulWidget {
  final List<KingdomPlayerStatRecord>? overrideRecords;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const KingdomStatsTablesScreen({
    super.key,
    this.overrideRecords,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<KingdomStatsTablesScreen> createState() =>
      _KingdomStatsTablesScreenState();
}

class _KingdomStatsTablesScreenState extends State<KingdomStatsTablesScreen> {
  final _tableService = DynamicWarTablesService.instance;
  final _statsEngine = KingdomStatisticsEngine.instance;

  List<KingdomPlayerStatRecord> _records = [];
  List<KingdomTableTemplate> _templates = [];
  KingdomTableTemplate? _activeTemplate;
  String? _selectedGroupId;
  List<String> _selectedFieldKeys = ['combat_power', 'total_troops', 'wheat'];
  bool _loading = true;

  int get _kingdomNumber =>
      ActiveKingdomService.instance.activeKingdomNumber ?? 9901;

  bool get _isAuthorized {
    final role =
        ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    return role == AppRole.coordinator ||
        role == AppRole.kingdomOwner ||
        role == AppRole.assistantCoordinator;
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    await DynamicDefinitionService.instance.ensureLoaded();
    final templates = await _statsEngine.loadTemplates(
      kingdomNumber: _kingdomNumber,
    );

    List<KingdomPlayerStatRecord> recs;
    if (widget.overrideRecords != null) {
      recs = widget.overrideRecords!;
    } else {
      final session = SupabaseAuthService.instance.currentSession;
      final coordId = session.userId.isNotEmpty ? session.userId : 'coordinator';
      final coordRole = ActiveKingdomService.instance.activeRole ?? session.primaryRole;
      final profile = await LocalPlayerProfileRepository().getProfile(
        kingdomNumber: _kingdomNumber,
      );
      final dynFields = DynamicDefinitionService.instance.fields
          .where((f) => f.isEnabled && f.usableInTables)
          .toList();
      final dynAuthValues = <String, double?>{};
      final dynHidden = <String>{};
      for (final f in dynFields) {
        final stList = UnifiedFeatureService.instance.getCoordinatorOverviewForFeature(
          coordinatorUserId: coordId,
          coordinatorRole: coordRole,
          kingdomNumber: _kingdomNumber,
          featureKey: f.fieldKey,
          kingdomPlayers: [(userId: profile.id, name: profile.playerName)],
        );
        final st = stList.firstOrNull;
        if (st == null || st.state != CoordinatorAccessState.allowed) {
          dynHidden.add(f.fieldKey);
        } else {
          dynAuthValues[f.fieldKey] = st.canonicalValue;
        }
      }
      recs = [
        KingdomPlayerStatRecord(
          playerId: profile.id,
          playerName: profile.playerName.trim().isNotEmpty
              ? profile.playerName.trim()
              : 'اللاعب الحالي',
          playerUid: profile.playerUid,
          allianceName: profile.allianceTag,
          lastUpdatedUtc: profile.updatedAt.toUtc(),
          hiddenFieldKeys: dynHidden,
          authorizedValues: {
            'combat_power': profile.combatPower > 0 ? profile.combatPower : null,
            'total_troops': profile.troops.totalTroops > 0
                ? profile.troops.totalTroops.toDouble()
                : null,
            'wheat': profile.resources.wheat.total,
            'wood': profile.resources.wood.total,
            'iron': profile.resources.iron.total,
            'silver': profile.resources.silver.total,
            'universal_speedup_hours': profile.speedups.totalHours,
            'training_speedup_hours': 0.0,
            'healing_speedup_hours': 0.0,
            ...dynAuthValues,
          },
        ),
      ];
    }

    if (mounted) {
      setState(() {
        _templates = templates;
        _records = recs;
        _loading = false;
      });
    }
  }

  Future<void> _saveCurrentTemplateDialog() async {
    final nameCtrl = TextEditingController(
      text: _activeTemplate?.nameArabic ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حفظ قالب جدول المملكة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: TextField(
          key: const Key('kingdom_template_name_field'),
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'اسم القالب', isDense: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            key: const Key('kingdom_template_save_confirm_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok == true && name.isNotEmpty) {
      final tpl = KingdomTableTemplate(
        id: _activeTemplate?.id ?? 'k_tpl_${DateTime.now().millisecondsSinceEpoch}',
        nameArabic: name,
        selectedFieldKeys: List<String>.from(_selectedFieldKeys),
        groupId: _selectedGroupId,
        updatedAtUtc: DateTime.now().toUtc(),
      );
      await _statsEngine.saveTemplate(
        kingdomNumber: _kingdomNumber,
        template: tpl,
      );
      setState(() => _activeTemplate = tpl);
      _loadData();
    }
  }

  Future<void> _createGroupDialog() async {
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إنشاء مجموعة مملكة مستمرة', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: TextField(
          key: const Key('kingdom_group_name_field'),
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'اسم المجموعة', isDense: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            key: const Key('kingdom_group_save_btn'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إنشاء'),
          ),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok == true && name.isNotEmpty) {
      final group = _tableService.createGroup(
        warId: 'kingdom_$_kingdomNumber',
        name: name,
        sideType: DynamicTableType.kingdom,
      );
      setState(() => _selectedGroupId = group.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAuthorized) {
      return const Scaffold(
        body: Center(
          child: Text('غير مصرح: هذه اللوحة مخصصة للمنسق وقائد المملكة.'),
        ),
      );
    }

    final filteredRecords = _selectedGroupId == null
        ? _records
        : _records.where((r) {
            final grp = _tableService.groups
                .where((g) => g.id == _selectedGroupId)
                .firstOrNull;
            if (grp == null) return true;
            return grp.memberNames.contains(r.playerName) ||
                r.groupIds.contains(_selectedGroupId);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('جدول المملكة والإحصائيات'),
        actions: [
          IconButton(
            key: const Key('kingdom_create_group_btn'),
            tooltip: 'إنشاء مجموعة مستمرة',
            icon: const Icon(Icons.group_add_outlined, size: 20),
            onPressed: _createGroupDialog,
          ),
          IconButton(
            key: const Key('kingdom_save_template_btn'),
            tooltip: 'حفظ القالب',
            icon: const Icon(Icons.save_outlined, size: 20),
            onPressed: _saveCurrentTemplateDialog,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            key: const Key('kingdom_template_dd'),
                            initialValue: _activeTemplate?.id,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'القالب المحفوظ',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('قالب مخصص', style: TextStyle(fontSize: 12)),
                              ),
                              ..._templates.map(
                                (t) => DropdownMenuItem(
                                  value: t.id,
                                  child: Text(t.nameArabic, style: const TextStyle(fontSize: 12)),
                                ),
                              ),
                            ],
                            onChanged: (id) {
                              final tpl = _templates.where((t) => t.id == id).firstOrNull;
                              setState(() {
                                _activeTemplate = tpl;
                                if (tpl != null) {
                                  _selectedFieldKeys = List<String>.from(tpl.selectedFieldKeys);
                                  _selectedGroupId = tpl.groupId;
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            key: const Key('kingdom_group_filter_dd'),
                            initialValue: _selectedGroupId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'المجموعة',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('جميع اللاعبين', style: TextStyle(fontSize: 12)),
                              ),
                              ..._tableService.groups.map(
                                (g) => DropdownMenuItem(
                                  value: g.id,
                                  child: Text(
                                    '${g.name} (${g.memberNames.length})',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _selectedGroupId = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ...KingdomStatisticsEngine.availableColumns.entries.map((e) {
                          final selected = _selectedFieldKeys.contains(e.key);
                          return FilterChip(
                            key: Key('kingdom_col_chip_${e.key}'),
                            label: Text(e.value.label, style: const TextStyle(fontSize: 11)),
                            selected: selected,
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  if (!_selectedFieldKeys.contains(e.key)) {
                                    _selectedFieldKeys.add(e.key);
                                  }
                                } else if (_selectedFieldKeys.length > 1) {
                                  _selectedFieldKeys.remove(e.key);
                                }
                              });
                            },
                          );
                        }),
                        ...DynamicDefinitionService.instance.fields
                            .where((f) => f.isEnabled && f.usableInTables)
                            .map((f) {
                          final selected = _selectedFieldKeys.contains(f.fieldKey);
                          return FilterChip(
                            key: Key('kingdom_col_chip_${f.fieldKey}'),
                            label: Text(f.name, style: const TextStyle(fontSize: 11)),
                            selected: selected,
                            onSelected: (val) {
                              setState(() {
                                if (val) {
                                  if (!_selectedFieldKeys.contains(f.fieldKey)) {
                                    _selectedFieldKeys.add(f.fieldKey);
                                  }
                                } else if (_selectedFieldKeys.length > 1) {
                                  _selectedFieldKeys.remove(f.fieldKey);
                                }
                              });
                            },
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 10),
                    UnifiedDataTable<KingdomPlayerStatRecord>(
                      key: const Key('kingdom_unified_stats_table'),
                      items: filteredRecords,
                      pinFirstColumn: true,
                      searchable: true,
                      searchHint: 'ابحث باسم اللاعب أو UID...',
                      searchMatcher: (rec, q) =>
                          rec.playerName.toLowerCase().contains(q) ||
                          rec.playerUid.toLowerCase().contains(q),
                      showTotalsRow: true,
                      columns: [
                        UnifiedTableColumn(
                          id: 'name',
                          label: 'اللاعب',
                          width: 135,
                          sortValue: (r) => r.playerName,
                          cellBuilder: (_, r) => Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.playerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              if (r.playerUid.isNotEmpty)
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    r.playerUid,
                                    style: const TextStyle(fontSize: 10, color: AppColors.lightTextSecondary),
                                  ),
                                ),
                            ],
                          ),
                          footerText: 'الإجمالي (${filteredRecords.length})',
                        ),
                        ..._selectedFieldKeys.map((fk) {
                          final meta = KingdomStatisticsEngine.availableColumns[fk];
                          final spec = UnifiedFeatureService.instance.getSpec(fk);
                          final isNonNumeric = spec != null &&
                              (spec.dataType == FeatureDataType.text ||
                                  spec.dataType == FeatureDataType.boolean ||
                                  spec.dataType == FeatureDataType.enumType ||
                                  spec.dataType == FeatureDataType.timer);
                          final stats = _statsEngine.computeFeatureStats(
                            fieldKey: fk,
                            records: filteredRecords,
                          );
                          final validCount = filteredRecords
                              .where((r) =>
                                  !r.hiddenFieldKeys.contains(fk) &&
                                  r.authorizedValues[fk] != null)
                              .length;
                          final footerText = isNonNumeric
                              ? 'متاح: $validCount'
                              : () {
                                  final footerParts = stats.sum != null
                                      ? ArabicNumberFormatter.formatParts(stats.sum)
                                      : (numberText: '—', unitLabel: '');
                                  return '${footerParts.numberText} ${footerParts.unitLabel}'.trim();
                                }();
                          return UnifiedTableColumn<KingdomPlayerStatRecord>(
                            id: fk,
                            label: meta?.label ?? spec?.displayName ?? fk,
                            groupLabel: meta?.group ?? spec?.category,
                            width: 115,
                            isNumeric: !isNonNumeric,
                            sortValue: (r) =>
                                r.hiddenFieldKeys.contains(fk) ? null : r.authorizedValues[fk],
                            cellBuilder: (_, r) {
                              if (r.hiddenFieldKeys.contains(fk)) {
                                return const Text('محجوب', style: TextStyle(fontSize: 11.5));
                              }
                              final val = r.authorizedValues[fk];
                              if (isNonNumeric) {
                                if (val == null) {
                                  return const Text('—', style: TextStyle(fontSize: 12));
                                }
                                if (spec.dataType == FeatureDataType.boolean) {
                                  return Text(
                                    val > 0 ? 'مفعل' : 'غير مفعل',
                                    style: const TextStyle(fontSize: 12),
                                  );
                                }
                                return Text(
                                  '${val.toStringAsFixed(0)} ${spec.canonicalUnit}'.trim(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.lightNumericText,
                                  ),
                                );
                              }
                              return UnifiedQuantityDisplay(
                                value: val,
                                numberFontSize: 12.5,
                              );
                            },
                            footerText: footerText,
                          );
                        }),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
