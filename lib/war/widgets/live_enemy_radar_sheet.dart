import '../../core/widgets/unified_arabic_number.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../services/unified_war_service.dart';

/// رادار الخصم المباشر (Live Enemy Radar):
/// يعرض صفاً واضحاً لكل خصم يتضمن:
/// - حالة المسيرة (`طالع الآن` / `قرب يوصل` / `لم يطلع`) + عداد تنازلي + زر `تجديد` عند `00:00:00` مع إبقاء الخصم ظاهراً.
/// - دقائق السوبر المتبقية + أزرار تفعيل سريعة.
/// - الخاصيات المتبقية (`0–5`).
class LiveEnemyRadarSheet extends StatefulWidget {
  final WarEntity war;
  final int kingdomNumber;
  final List<WarOpponentKingdom> opponents;
  final String actorUserId;
  final String actorName;
  final FutureOr<void> Function(WarOpponentKingdom)? onOpponentUpdated;

  const LiveEnemyRadarSheet({
    super.key,
    required this.war,
    required this.kingdomNumber,
    required this.opponents,
    required this.actorUserId,
    required this.actorName,
    this.onOpponentUpdated,
  });

  @override
  State<LiveEnemyRadarSheet> createState() => _LiveEnemyRadarSheetState();
}

class _LiveEnemyRadarSheetState extends State<LiveEnemyRadarSheet> {
  final _warSvc = UnifiedWarService.instance;
  Timer? _ticker;
  late List<WarOpponentKingdom> _opponents;
  final Map<String, DateTime?> _superEndsAt = {};

  @override
  void initState() {
    super.initState();
    _opponents = List.of(widget.opponents);
    _warSvc.addListener(_onWarSvcChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _warSvc.removeListener(_onWarSvcChanged);
    super.dispose();
  }

  void _onWarSvcChanged() {
    if (mounted) setState(() {});
  }

  String _formatHms(int totalSeconds) {
    final clamped = totalSeconds < 0 ? 0 : totalSeconds;
    final h = clamped ~/ 3600;
    final m = (clamped % 3600) ~/ 60;
    final s = clamped % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  static const labels = {
    'power': 'القوة',
    'army': 'الجيش',
    'resources': 'الموارد',
    'speedups': 'التسريعات بالساعات',
  };
  bool get _hasMarchPermission {
    final role = ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    if (role == AppRole.kingdomOwner || role == AppRole.coordinator) {
      return true;
    }
    if (role == AppRole.assistantCoordinator) {
      return widget.war.marchAllowedRoles.contains('assistant');
    }
    if (role == AppRole.player) {
      return widget.war.marchAllowedRoles.contains('player');
    }
    return false;
  }

  Future<void> _estimate(WarOpponentKingdom opp) async {
    if (!_hasMarchPermission) return;
    final last = opp.estimates.lastOrNull;
    final values = {
      for (final k in labels.keys) k: (last?[k] as num?)?.toDouble(),
    };
    String name = opp.leaderName, source = '', group = opp.opponentGroup;
    bool confirmed = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('بيانات الخصم'),
          content: SizedBox(
            width: 370,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextFormField(
                    initialValue: name,
                    decoration: const InputDecoration(labelText: 'اسم الخصم'),
                    onChanged: (v) => refresh(() => name = v.trim()),
                  ),
                  TextFormField(
                    initialValue: group,
                    decoration: const InputDecoration(labelText: 'المجموعة'),
                    onChanged: (v) => group = v.trim(),
                  ),
                  for (final e in labels.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: UnifiedQuantityField(
                        label: e.value,
                        value: values[e.key],
                        onChanged: (v) => refresh(() => values[e.key] = v),
                      ),
                    ),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'مصدر البيانات',
                    ),
                    onChanged: (v) => refresh(() => source = v.trim()),
                  ),
                  CheckboxListTile(
                    title: const Text('القيم مؤكدة'),
                    value: confirmed,
                    onChanged: (v) => refresh(() => confirmed = v == true),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed:
                  source.isEmpty ||
                      name.isEmpty ||
                      values['army'] != values['army']?.roundToDouble()
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true) return;
    await _save(
      WarOpponentKingdom.fromMap({
        ...opp.toMap(),
        'leader_name': name,
        'estimates': [
          ...opp.estimates,
          {
            ...values,
            'group': group,
            'source': source,
            'confirmed': confirmed,
            'actor': widget.actorUserId,
            'at': DateTime.now().toUtc().toIso8601String(),
          },
        ],
      }),
    );
  }

  String _query = '';
  Future<void> _launchOrRenewMarch(WarOpponentKingdom opp) async {
    final running = opp.marchStatus == MarchStatus.marching;
    int? seconds;
    final delta = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(running ? 'تعديل الوقت المتبقي' : 'بدء المسيرة'),
          content: TextField(
            autofocus: true,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'المدة بالثواني'),
            onChanged: (v) => refresh(() => seconds = int.tryParse(v)),
          ),
          actions: [
            if (!running)
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, widget.war.marchDefaultMinutes * 60),
                child: Text('${widget.war.marchDefaultMinutes} دقائق'),
              ),
            if (running)
              TextButton(
                onPressed: (seconds ?? 0) > 0
                    ? () => Navigator.pop(ctx, -seconds!)
                    : null,
                child: const Text('طرح'),
              ),
            FilledButton(
              onPressed: (seconds ?? 0) > 0
                  ? () => Navigator.pop(ctx, seconds)
                  : null,
              child: Text(running ? 'إضافة' : 'بدء'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || delta == null) return;
    try {
      final updated = opp.changeMarch(
        now: _warSvc.currentServerUtc,
        actor: widget.actorUserId,
        seconds: delta,
      );
      await _save(updated);
    } on ArgumentError {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تحقق من المدة ووقت الانتهاء')),
        );
      }
    }
  }

  Future<void> _save(WarOpponentKingdom updated) async {
    try {
      await widget.onOpponentUpdated?.call(updated);
      if (mounted) {
        setState(() {
          final idx = _opponents.indexWhere((o) => o.id == updated.id);
          if (idx >= 0) _opponents[idx] = updated;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذر حفظ التعديل')));
      }
    }
  }

  void _activateSuper(WarOpponentKingdom opp, int minutes) {
    final now = _warSvc.currentServerUtc;
    final currentEnd = _superEndsAt[opp.id];
    final base = (currentEnd != null && currentEnd.isAfter(now))
        ? currentEnd
        : now;
    final nextEnd = base.add(Duration(minutes: minutes));
    setState(() => _superEndsAt[opp.id] = nextEnd);
  }

  void _updateTraits(WarOpponentKingdom opp, int newCount) {
    final clamped = newCount.clamp(0, 5);
    final updated = WarOpponentKingdom(
      id: opp.id,
      warId: opp.warId,
      kingdomNumber: opp.kingdomNumber,
      leaderName: opp.leaderName,
      allianceTag: opp.allianceTag,
      initialTraits: opp.initialTraits,
      currentTraits: opp.currentTraits.copyWith(infantry: clamped),
      estimates: opp.estimates,
      marchHistory: opp.marchHistory,
      marchStatus: opp.marchStatus,
      marchDurationSeconds: opp.marchDurationSeconds,
      marchStartTime: opp.marchStartTime,
      marchArrivalTime: opp.marchArrivalTime,
      coordinatorNotes: opp.coordinatorNotes,
    );
    _save(updated);
  }

  @override
  Widget build(BuildContext context) {
    final now = _warSvc.currentServerUtc;
    final filtered = _opponents
        .where(
          (o) =>
              o.opponentGroup.contains(_query) ||
              o.leaderName.contains(_query) ||
              o.kingdomNumber.toString().contains(_query),
        )
        .toList();
    int order(WarOpponentKingdom o) => o.marchStatus == MarchStatus.marching
        ? o.marchArrivalTime?.millisecondsSinceEpoch ?? 9007199254740991
        : 9007199254740991;
    filtered.sort((a, b) => order(a).compareTo(order(b)));

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.radar, color: AppColors.statusDanger),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'رادار الخصم المباشر (المسيرة • السوبر • الخاصيات)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'الخصم أو المملكة أو المجموعة',
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            if (filtered.isEmpty && _opponents.isNotEmpty)
              const Text('لا توجد نتائج'),
            if (_opponents.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'لا يوجد خصوم مسجلون لهذه الحرب بعد. أضف أسماء الخصوم من جداول الخصم.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final opp = filtered[idx];
                    final oppName = opp.leaderName.trim().isNotEmpty
                        ? opp.leaderName.trim()
                        : 'مملكة #${opp.kingdomNumber}';

                    // آخر مسيرة للخصم (تظل ظاهرة حتى عند 00:00:00 لإمكانية التجديد الفوري)
                    final latestMarch = opp.marchStatus == MarchStatus.marching
                        ? opp.marchArrivalTime
                        : null;
                    final remainingSec = latestMarch == null
                        ? -1
                        : (latestMarch.difference(now).inMilliseconds / 1000)
                              .ceil();

                    final String marchLabel;
                    final Color marchColor;
                    if (latestMarch == null) {
                      marchLabel = opp.marchStatus == MarchStatus.arrived
                          ? 'وصول مؤكد'
                          : opp.marchStatus == MarchStatus.recalled
                          ? 'تم الاستدعاء'
                          : 'لم ينطلق';
                      marchColor = Colors.grey;
                    } else if (remainingSec <= 0) {
                      marchLabel = 'انتهى الوقت • بانتظار التأكيد';
                      marchColor = AppColors.statusWarning;
                    } else if (remainingSec <= 60) {
                      marchLabel = 'قرب يوصل (${_formatHms(remainingSec)})';
                      marchColor = AppColors.statusDanger;
                    } else {
                      marchLabel = 'طالع الآن (${_formatHms(remainingSec)})';
                      marchColor = Colors.redAccent;
                    }

                    final superEnd = _superEndsAt[opp.id];
                    final superSec = (superEnd != null && superEnd.isAfter(now))
                        ? superEnd.difference(now).inSeconds
                        : 0;
                    final traitVal = opp.currentTraits.infantry.clamp(0, 5);

                    return Card(
                      key: Key('radar_opp_row_${opp.id}'),
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  child: Text(
                                    '$oppName (#${opp.kingdomNumber})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: marchColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: marchColor.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    marchLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: marchColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                FilledButton.tonal(
                                  key: Key('radar_march_btn_${opp.id}'),
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    minimumSize: const Size(0, 28),
                                  ),
                                  onPressed: () => _launchOrRenewMarch(opp),
                                  child: Text(
                                    latestMarch != null ? 'تعديل' : 'انطلاق',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (widget.onOpponentUpdated != null)
                              TextButton.icon(
                                onPressed: () => _estimate(opp),
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                label: Text(
                                  opp.opponentGroup.isEmpty
                                      ? 'بيانات الخصم وتقديراته'
                                      : 'تعديل • ${opp.opponentGroup}',
                                ),
                              ),
                            if (opp.estimates.isNotEmpty)
                              ExpansionTile(
                                title: Text(
                                  'سجل البيانات • ${opp.estimates.length}',
                                ),
                                children: [
                                  for (final row in opp.estimates.reversed)
                                    ListTile(
                                      dense: true,
                                      title: Text(
                                        '${row["confirmed"] == true ? "مؤكد" : "تقديري"} • ${row["source"]}',
                                      ),
                                      subtitle: Text(
                                        [
                                          for (final e in labels.entries)
                                            if (row[e.key] != null)
                                              '${e.value} ${row[e.key]}',
                                          row['actor'],
                                          row['at'],
                                        ].join(' • '),
                                      ),
                                    ),
                                ],
                              ),
                            if (opp.marchHistory.isNotEmpty)
                              ExpansionTile(
                                title: const Text('سجل المسيرة UTC'),
                                children: [
                                  for (final line in opp.marchHistory.reversed)
                                    Text(
                                      line,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                ],
                              ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.flash_on,
                                      size: 15,
                                      color: AppColors.primaryBronze,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      superSec > 0
                                          ? 'سوبر: ${(superSec / 60).ceil()} د (${_formatHms(superSec)})'
                                          : 'سوبر: غير مفعل',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    const SizedBox(width: 6),
                                    ActionChip(
                                      key: Key('radar_super_5m_${opp.id}'),
                                      label: const Text(
                                        '+5د',
                                        style: TextStyle(fontSize: 10),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _activateSuper(opp, 5),
                                    ),
                                    const SizedBox(width: 4),
                                    ActionChip(
                                      key: Key('radar_super_15m_${opp.id}'),
                                      label: const Text(
                                        '+15د',
                                        style: TextStyle(fontSize: 10),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _activateSuper(opp, 15),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.tune,
                                      size: 15,
                                      color: Colors.teal,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      'الخاصيات: $traitVal/5',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    IconButton(
                                      key: Key('radar_trait_dec_${opp.id}'),
                                      icon: const Icon(
                                        Icons.remove_circle_outline,
                                        size: 16,
                                      ),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: traitVal > 0
                                          ? () =>
                                                _updateTraits(opp, traitVal - 1)
                                          : null,
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      key: Key('radar_trait_inc_${opp.id}'),
                                      icon: const Icon(
                                        Icons.add_circle_outline,
                                        size: 16,
                                      ),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: traitVal < 5
                                          ? () =>
                                                _updateTraits(opp, traitVal + 1)
                                          : null,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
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
