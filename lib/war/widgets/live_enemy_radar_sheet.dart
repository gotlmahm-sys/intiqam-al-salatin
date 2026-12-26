import 'dart:async';

import 'package:flutter/material.dart';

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
  final ValueChanged<WarOpponentKingdom>? onOpponentUpdated;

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

  Future<void> _launchOrRenewMarch(WarOpponentKingdom opp, {int? minutes}) async {
    final durMin = minutes ?? widget.war.marchDefaultMinutes;
    final name = opp.leaderName.trim().isNotEmpty
        ? opp.leaderName.trim()
        : 'مملكة #${opp.kingdomNumber}';
    await _warSvc.launchMarch(
      warId: widget.war.id,
      kingdomNumber: widget.kingdomNumber,
      senderUserId: widget.actorUserId,
      senderName: widget.actorName,
      targetName: name,
      marchType: WarMarchType.rally,
      duration: Duration(minutes: durMin),
      isOpponentRally: true,
    );
    if (mounted) setState(() {});
  }

  void _activateSuper(WarOpponentKingdom opp, int minutes) {
    final now = _warSvc.currentServerUtc;
    final currentEnd = _superEndsAt[opp.id];
    final base = (currentEnd != null && currentEnd.isAfter(now)) ? currentEnd : now;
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
      marchStatus: opp.marchStatus,
      marchDurationSeconds: opp.marchDurationSeconds,
      marchStartTime: opp.marchStartTime,
      marchArrivalTime: opp.marchArrivalTime,
      coordinatorNotes: opp.coordinatorNotes,
    );
    setState(() {
      final idx = _opponents.indexWhere((o) => o.id == opp.id);
      if (idx >= 0) _opponents[idx] = updated;
    });
    widget.onOpponentUpdated?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final now = _warSvc.currentServerUtc;
    final allMarches = _warSvc.getMarchesForWar(warId: widget.war.id);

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
                  itemCount: _opponents.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final opp = _opponents[idx];
                    final oppName = opp.leaderName.trim().isNotEmpty
                        ? opp.leaderName.trim()
                        : 'مملكة #${opp.kingdomNumber}';

                    // آخر مسيرة للخصم (تظل ظاهرة حتى عند 00:00:00 لإمكانية التجديد الفوري)
                    final matchingMarches = allMarches
                        .where((m) => m.isOpponentRally && m.targetName == oppName)
                        .toList();
                    final latestMarch =
                        matchingMarches.isNotEmpty ? matchingMarches.first : null;
                    final remainingSec = latestMarch != null
                        ? latestMarch.expectedArrivalUtc.difference(now).inSeconds
                        : -1;

                    final String marchLabel;
                    final Color marchColor;
                    if (latestMarch == null) {
                      marchLabel = 'لم يطلع';
                      marchColor = Colors.grey;
                    } else if (remainingSec <= 0) {
                      marchLabel = '00:00:00 • وصل';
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
                            Row(
                              children: [
                                Expanded(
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
                                    latestMarch != null && remainingSec <= 0
                                        ? 'تجديد'
                                        : 'انطلاق',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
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
                                      label: const Text('+5د', style: TextStyle(fontSize: 10)),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _activateSuper(opp, 5),
                                    ),
                                    const SizedBox(width: 4),
                                    ActionChip(
                                      key: Key('radar_super_15m_${opp.id}'),
                                      label: const Text('+15د', style: TextStyle(fontSize: 10)),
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
                                      icon: const Icon(Icons.remove_circle_outline, size: 16),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: traitVal > 0
                                          ? () => _updateTraits(opp, traitVal - 1)
                                          : null,
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      key: Key('radar_trait_inc_${opp.id}'),
                                      icon: const Icon(Icons.add_circle_outline, size: 16),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: traitVal < 5
                                          ? () => _updateTraits(opp, traitVal + 1)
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
