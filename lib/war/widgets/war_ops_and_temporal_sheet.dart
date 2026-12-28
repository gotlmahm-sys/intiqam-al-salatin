import '../../features/services/dynamic_war_tables_service.dart';

import 'package:flutter/material.dart';

import '../../core/widgets/unified_arabic_number.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../services/war_allocation_and_temporal_service.dart';
import '../services/war_operations_hub_service.dart';

/// نافذة غرفة العمليات والتخصيص الزمني وإعداد حقول الحرب للمنسق (3C-3)
class WarOpsAndTemporalSheet extends StatefulWidget {
  final WarEntity war;
  final List<WarOpponentKingdom> opponents;
  final List<WarParticipant> participants;
  final List<WarEntry> entries;
  final bool canManageWar;

  const WarOpsAndTemporalSheet({
    super.key,
    required this.war,
    this.opponents = const [],
    required this.participants,
    required this.entries,
    required this.canManageWar,
  });

  @override
  State<WarOpsAndTemporalSheet> createState() => _WarOpsAndTemporalSheetState();
}

class _WarOpsAndTemporalSheetState extends State<WarOpsAndTemporalSheet> {
  List<WarFieldConfig> _fields = [];
  List<WarTacticalOrder> _orders = [];
  String _scope = 'all', _enemyField = 'army';
  bool get _enemy => _scope.startsWith('enemy:');
  DateTime? _last;
  String _confidence = '';
  String _selectedRange = 'last1h';
  String _selectedFieldKey = 'resources_wheat';
  List<WarNoChangeConfirmation> confirmations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cfg = await WarAllocationAndConfirmationService.instance
        .getWarFieldConfigs(widget.war.id);
    final orders = await WarOperationsHubService.instance.getTacticalOrders(
      widget.war.id,
    );
    final groups = await Future.wait(
      widget.participants.map(
        (p) => WarAllocationAndConfirmationService.instance
            .getNoChangeConfirmations(widget.war.id, p.playerId),
      ),
    );
    confirmations = groups.expand((g) => g).toList();
    if (!mounted) return;
    setState(() {
      _fields = cfg;
      if (!cfg.any(
            (f) => f.includeInStats && f.fieldKey == _selectedFieldKey,
          ) &&
          cfg.any((f) => f.includeInStats)) {
        _selectedFieldKey = cfg.firstWhere((f) => f.includeInStats).fieldKey;
      }
      _orders = orders;
      _loading = false;
    });
  }

  DateTime _rangeStartUtc(DateTime nowUtc) {
    switch (_selectedRange) {
      case 'last15m':
        return nowUtc.subtract(const Duration(minutes: 15));
      case 'last30m':
        return nowUtc.subtract(const Duration(minutes: 30));
      case 'last1h':
        return nowUtc.subtract(const Duration(hours: 1));
      case 'last2h':
        return nowUtc.subtract(const Duration(hours: 2));
      default:
        return widget.war.startTime.toUtc();
    }
  }

  WarTemporalStatResult _computeTemporalStats() {
    final nowUtc =
        (widget.war.status == WarStatus.archived ||
            widget.war.status == WarStatus.finished)
        ? widget.war.endTime?.toUtc() ?? DateTime.now().toUtc()
        : DateTime.now().toUtc();
    final startUtc = _rangeStartUtc(nowUtc);
    final group = DynamicWarTablesService.instance.groups
        .where((g) => 'group:${g.id}' == _scope)
        .firstOrNull;
    final playerIds = widget.participants
        .where(
          (p) =>
              _scope == 'all' ||
              _scope == 'player:${p.playerId}' ||
              group?.memberNames.contains(p.playerId) == true ||
              group?.memberNames.contains(p.playerName) == true,
        )
        .map((p) => p.playerId)
        .toList();
    _last = null;
    if (_enemy) {
      final o = widget.opponents.firstWhere((o) => 'enemy:${o.id}' == _scope);
      final points = <WarTemporalSample>[];
      for (final r in o.estimates) {
        final value = r[_enemyField];
        final at = DateTime.tryParse(r['at']?.toString() ?? '');
        if (value is! num || at == null || at.isAfter(nowUtc)) continue;
        _last = at;
        _confidence = r['confirmed'] == true ? 'مؤكد' : 'تقديري';
        points.add(
          WarTemporalSample(
            playerId: o.id,
            fieldKey: _enemyField,
            timestampUtc: at,
            value: value.toDouble(),
            eventType: WarTemporalEventType.observation,
          ),
        );
      }
      return WarTemporalAnalyticsEngine.analyze(
        fieldKey: _enemyField,
        scopedPlayerIds: [o.id],
        samples: points,
        rangeStartUtc: startUtc,
        rangeEndUtc: nowUtc,
      );
    }
    final samples = <WarTemporalSample>[];
    for (final e in widget.entries) {
      if (!e.isApproved && e.reviewStatus != EntryReviewStatus.approved) {
        continue;
      }
      final values = e.customFieldValues['shared_balances'];
      if (values is! Map) continue;
      final val = values[_selectedFieldKey];
      if (val is! num || !val.isFinite || val < 0) continue;
      if (!playerIds.contains(e.playerId)) continue;
      if (_last == null || e.recordedAt.isAfter(_last!)) {
        _last = e.recordedAt.toUtc();
      }
      samples.add(
        WarTemporalSample(
          playerId: e.playerId,
          fieldKey: _selectedFieldKey,
          timestampUtc: e.recordedAt.toUtc(),
          value: val.toDouble(),
          eventType: WarTemporalEventType.observation,
        ),
      );
    }

    return WarTemporalAnalyticsEngine.analyze(
      fieldKey: _selectedFieldKey,
      scopedPlayerIds: playerIds,
      samples: samples,
      confirmations: confirmations,
      rangeStartUtc: startUtc,
      rangeEndUtc: nowUtc,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stat = _computeTemporalStats();
    final orders = _orders;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.82,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (ctx, scrollCtrl) {
          return Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.analytics_outlined,
                            color: AppColors.lightPrimary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'غرفة العمليات والتخصيص الزمني للحرب',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '1. الاستعلام الزمني وتوقعات الاستهلاك',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final r in const [
                            ('last15m', 'آخر 15 د'),
                            ('last30m', 'آخر 30 د'),
                            ('last1h', 'آخر ساعة'),
                            ('last2h', 'آخر ساعتين'),
                            ('sinceStart', 'منذ البداية'),
                          ])
                            ChoiceChip(
                              label: Text(r.$2),
                              selected: _selectedRange == r.$1,
                              onSelected: (_) =>
                                  setState(() => _selectedRange = r.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _scope,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'نطاق التحليل',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'all',
                            child: Text('المملكة'),
                          ),
                          for (final p in widget.participants)
                            DropdownMenuItem(
                              value: 'player:${p.playerId}',
                              child: Text(p.playerName),
                            ),
                          for (final g
                              in DynamicWarTablesService.instance.groups.where(
                                (g) =>
                                    g.sideType == DynamicTableType.kingdom &&
                                    (g.warId == widget.war.id ||
                                        g.warId ==
                                            'kingdom_${widget.war.kingdomNumber}'),
                              ))
                            DropdownMenuItem(
                              value: 'group:${g.id}',
                              child: Text('مجموعة • ${g.name}'),
                            ),
                          for (final o in widget.opponents)
                            DropdownMenuItem(
                              value: 'enemy:${o.id}',
                              child: Text('خصم • ${o.leaderName}'),
                            ),
                        ],
                        onChanged: (v) => setState(() => _scope = v!),
                      ),
                      if (_enemy)
                        DropdownButtonFormField<String>(
                          key: const Key('enemy_field'),
                          initialValue: _enemyField,
                          items: [
                            for (final e in const {
                              'army': 'الجيش',
                              'power': 'القوة',
                              'resources': 'الموارد',
                              'speedups': 'التسريعات',
                            }.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                          ],
                          onChanged: (v) => setState(() => _enemyField = v!),
                        )
                      else
                        DropdownButtonFormField<String>(
                          initialValue: _selectedFieldKey,
                          decoration: const InputDecoration(
                            labelText: 'الحقل المطلوب تحليله',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            for (final f in _fields.where(
                              (f) => f.includeInStats,
                            ))
                              DropdownMenuItem(
                                value: f.fieldKey,
                                child: Text(f.labelArabic),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _selectedFieldKey = v);
                            }
                          },
                        ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkBackground
                              : AppColors.lightBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'المحدّثون: ${stat.updatedPlayersCount} • غير المحدّثين: ${stat.notUpdatedPlayersCount} (لا يُعتبرون صفراً)',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'البداية ${stat.startValue ?? "—"} • النهاية ${stat.currentValue ?? "—"}',
                            ),
                            if (stat.currentValue != null)
                              Text(
                                'صافي التغير ${stat.netChange} • ${stat.changePercent == null ? "—" : "${stat.changePercent!.toStringAsFixed(2)}%"}',
                              ),
                            if (_last != null)
                              Text(
                                'آخر تحديث ${_last!.toUtc()} ${_enemy ? _confidence : ""}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            if (stat.avgConsumptionPerHour <= 0)
                              const Text(
                                'لا تتوفر عينة استهلاك مؤكدة لحساب الكفاية',
                              )
                            else
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('متوسط الاستهلاك/ساعة:'),
                                  UnifiedQuantityDisplay(
                                    value: stat.avgConsumptionPerHour,
                                  ),
                                ],
                              ),
                            if (stat.estimatedRemainingHours != null)
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('المدة التقديرية للكفاية:'),
                                  Text(
                                    '${stat.estimatedRemainingHours!.toStringAsFixed(1)} ساعة',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        '2. حقول الحرب الديناميكية (إعداد المنسق)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ..._fields.map((f) {
                        return SwitchListTile(
                          dense: true,
                          title: Text(f.labelArabic),
                          subtitle: Text(
                            f.allocatable
                                ? 'قابل لتخصيص جزء خارج الحرب'
                                : 'يشارك بالكامل وفق القواعد المعتمدة',
                            style: const TextStyle(fontSize: 11),
                          ),
                          value: f.includeInWar,
                          onChanged: !widget.canManageWar
                              ? null
                              : (val) async {
                                  final next = _fields
                                      .map(
                                        (x) => x.fieldKey == f.fieldKey
                                            ? x.copyWith(includeInWar: val)
                                            : x,
                                      )
                                      .toList();
                                  setState(() => _fields = next);
                                  await WarAllocationAndConfirmationService
                                      .instance
                                      .saveWarFieldConfigs(widget.war.id, next);
                                },
                        );
                      }),
                      const SizedBox(height: 10),
                      Text(
                        '3. التعليمات الحربية النشطة (${orders.length})',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (orders.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'لا توجد تعليمات حربية مسجلة حالياً.',
                            style: TextStyle(fontSize: 12),
                          ),
                        )
                      else
                        ...orders.map(
                          (o) => ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.campaign_outlined,
                              size: 18,
                            ),
                            title: Text(o.title),
                            subtitle: Text(o.description),
                          ),
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}
