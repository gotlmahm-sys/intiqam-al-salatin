import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../profile/services/pending_armor_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/war_models.dart';
import '../services/war_operations_hub_service.dart';

class WarActionsPanel extends StatefulWidget {
  final WarEntity war;
  final List<WarParticipant> participants;
  final AppRole role;
  const WarActionsPanel({
    super.key,
    required this.war,
    required this.participants,
    required this.role,
  });
  @override
  State<WarActionsPanel> createState() => _ActionsState();
}

class _ActionsState extends State<WarActionsPanel> {
  final hub = WarOperationsHubService.instance;
  final uid = SupabaseAuthService.instance.currentSession.userId;
  final kingdom = ActiveKingdomService.instance.activeKingdomNumber;
  static const types = {
    TacticalOrderType.taflil: 'التفليل',
    TacticalOrderType.tasqeet: 'التسقيط',
    TacticalOrderType.reinforce: 'التعزيز',
    TacticalOrderType.rally: 'الحشود',
  };
  bool get player => widget.role == AppRole.player;
  bool get active => widget.war.status == WarStatus.active;
  bool busy = false, ready = false;
  List<WarTacticalOrder> orders = [];
  List<WarOrderAttempt> attempts = [];
  Set<String> settled = {};
  bool get allowed =>
      SupabaseAuthService.instance.currentSession.userId == uid &&
      SupabaseAuthService.instance.currentSession.primaryRole == widget.role &&
      kingdom != null &&
      kingdom == ActiveKingdomService.instance.activeKingdomNumber &&
      (widget.war.kingdomNumber == null ||
          widget.war.kingdomNumber == kingdom) &&
      (player
          ? widget.participants.any((p) => p.playerId == uid && !p.isExternal)
          : [AppRole.coordinator, AppRole.kingdomOwner].contains(widget.role));
  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy || !allowed) return;
    setState(() => busy = true);
    try {
      await action();
      final id = widget.war.id;
      orders = (await hub.getTacticalOrders(id))
          .where(
            (o) =>
                !player || o.targetScope == 'all' || o.targetIds.contains(uid),
          )
          .toList();
      attempts = (await hub.getOrderAttempts(id))
          .where((a) => !player || a.playerId == uid)
          .toList();
      settled = await hub.settledPlayers(id);
      ready = true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر إتمام العملية. راجع البيانات وأعد المحاولة'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _order() async {
    var type = types.keys.first;
    String target = '', notes = '', troop = '';
    double? count;
    DateTime? at;
    final ids = <String>{};
    final groups = DynamicWarTablesService.instance.groups.where(
      (g) =>
          g.sideType == DynamicTableType.kingdom &&
          (g.warId == widget.war.id || g.warId == 'kingdom_$kingdom'),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('توزيع مهمة'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  DropdownButton<TacticalOrderType>(
                    value: type,
                    isExpanded: true,
                    items: [
                      for (final e in types.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) => refresh(() => type = v!),
                  ),
                  TextField(
                    decoration: const InputDecoration(labelText: 'الهدف'),
                    onChanged: (v) => refresh(() => target = v.trim()),
                  ),
                  TextField(
                    decoration: const InputDecoration(labelText: 'نوع الجيش'),
                    onChanged: (v) => troop = v,
                  ),
                  UnifiedQuantityField(
                    label: 'الكمية',
                    value: count,
                    onChanged: (v) => refresh(() => count = v),
                  ),
                  TextField(
                    decoration: const InputDecoration(labelText: 'التعليمات'),
                    onChanged: (v) => notes = v,
                  ),
                  TextButton(
                    onPressed: () async {
                      final now = DateTime.now();
                      final day = await showDatePicker(
                        context: ctx,
                        firstDate: DateUtils.dateOnly(now),
                        lastDate: DateTime(2100),
                        initialDate: now,
                      );
                      if (day == null || !ctx.mounted) return;
                      final time = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.now(),
                      );
                      if (time != null && ctx.mounted) {
                        refresh(
                          () => at = DateTime(
                            day.year,
                            day.month,
                            day.day,
                            time.hour,
                            time.minute,
                          ).toUtc(),
                        );
                      }
                    },
                    child: Text(at == null ? 'تحديد الموعد' : at.toString()),
                  ),
                  for (final g in groups)
                    ActionChip(
                      label: Text(g.name),
                      onPressed: () => refresh(
                        () => ids.addAll(
                          widget.participants
                              .where(
                                (p) =>
                                    g.memberNames.contains(p.playerId) ||
                                    g.memberNames.contains(p.playerName),
                              )
                              .map((p) => p.playerId),
                        ),
                      ),
                    ),
                  for (final p in widget.participants.where(
                    (p) => !p.isExternal,
                  ))
                    CheckboxListTile(
                      dense: true,
                      value: ids.contains(p.playerId),
                      title: Text(p.playerName),
                      onChanged: (v) => refresh(() {
                        if (v == true) {
                          ids.add(p.playerId);
                        } else {
                          ids.remove(p.playerId);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed:
                  target.isEmpty ||
                      ids.isEmpty ||
                      (count != null &&
                          (count! <= 0 || count != count!.roundToDouble()))
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('إسناد المهمة'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted || !active || !allowed) return;
    await hub.saveTacticalOrder(
      WarTacticalOrder(
        orderId: 'task_${DateTime.now().microsecondsSinceEpoch}',
        warId: widget.war.id,
        title: target,
        orderType: type,
        description: notes,
        targetScope: 'player',
        targetIds: ids.toList(),
        troopType: troop,
        troopCount: count?.toInt(),
        executeAtUtc: at,
      ),
      actorRole: widget.role,
    );
  }

  Future<void> _attempt(WarTacticalOrder o) async {
    String notes = '';
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل نتيجة المحاولة'),
        content: TextField(
          decoration: const InputDecoration(labelText: 'تفاصيل النتيجة'),
          onChanged: (v) => notes = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('لم تنجح'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('نجحت'),
          ),
        ],
      ),
    );
    if (result == null || !mounted || !allowed || !active) return;
    final now = DateTime.now().toUtc();
    await hub.recordOrderAttempt(
      widget.war.id,
      WarOrderAttempt(
        attemptId: 'try_${now.microsecondsSinceEpoch}',
        orderId: o.orderId,
        playerId: uid,
        success: result,
        notes: notes,
        recordedAtUtc: now,
      ),
    );
  }

  String _arabicTierLabel(String tier) {
    switch (tier) {
      case 'gilded':
        return 'مذهب';
      case 'armored':
        return 'مدرع';
      case 'super12':
        return 'خارق 12';
      case 'super11':
        return 'خارق 11';
      case 'tier10':
        return 'عادي 10';
      case 'tier9':
        return 'عادي 9';
      case 'tier8':
        return 'عادي 8';
      case 'tier7':
        return 'عادي 7';
      case 'tier6':
        return 'عادي 6';
      case 'tier5':
        return 'عادي 5';
      case 'tier4':
        return 'عادي 4';
      case 'tier3':
        return 'عادي 3';
      case 'tier2':
        return 'عادي 2';
      case 'tier1':
        return 'عادي 1';
      default:
        return tier;
    }
  }

  Future<void> _settle() async {
    final repo = LocalPlayerProfileRepository(scopedUserId: uid);
    final profile = await repo.getProfile(userId: uid, kingdomNumber: kingdom);
    if (!mounted) return;
    final troops = profile.troops;
    final rows = {
      'مشاة': {...troops.infantryByTier},
      'رماة': {...troops.archersByTier},
      'فرسان': {...troops.cavalryByTier},
      'عربات': {...troops.chariotsByTier},
    };
    final invalid = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('تأكيد عودة الجيش'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const Text(
                    'راجع كامل جيش القلعة بعد العودة. لا تُخصم خسائر تلقائيًا. التأكيد نهائي.',
                  ),
                  if (rows.values.every((r) => r.isEmpty))
                    const Text('أدخل الجيش في بياناتي أولًا'),
                  for (final r in rows.entries)
                    for (final tier in r.value.keys)
                      UnifiedQuantityField(
                        label: '${r.key} • ${_arabicTierLabel(tier)}',
                        value: r.value[tier]!.toDouble(),
                        onChanged: (v) => refresh(() {
                          final key = '${r.key}/$tier';
                          if (v == null || v < 0 || v != v.roundToDouble()) {
                            invalid.add(key);
                          } else {
                            invalid.remove(key);
                            r.value[tier] = v.toInt();
                          }
                        }),
                      ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed:
                  invalid.isNotEmpty || rows.values.every((r) => r.isEmpty)
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('تأكيد التسوية'),
            ),
          ],
        ),
      ),
    );
    if (ok != true ||
        !mounted ||
        !allowed ||
        widget.war.status != WarStatus.finished) {
      return;
    }
    final armor = PendingArmorService.instance;
    await armor.loadForScope(
      userId: uid,
      kingdomNumber: kingdom,
      forceReload: true,
    );
    for (final r in rows.entries) {
      if ((r.value['خارق 12'] ?? r.value['super12'] ?? 0) <
          armor.reservedUnitsFor(uid, r.key, kingdomNumber: kingdom)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('العدد أقل من المحجوز للتدريع')),
          );
        }
        return;
      }
    }
    final result = await hub.confirmAndSettlePlayerArmy(
      warId: widget.war.id,
      playerUserId: uid,
      kingdomNumber: kingdom!,
      idempotencyKey: '${widget.war.id}/$uid',
      warEndedAtUtc: widget.war.endTime ?? profile.updatedAt,
      reviewedAt: profile.updatedAt,
      forceOverwriteConflict: true,
      finalConfirmedTroops: CastleTroopInventory(
        infantryByTier: rows['مشاة']!,
        archersByTier: rows['رماة']!,
        cavalryByTier: rows['فرسان']!,
        chariotsByTier: rows['عربات']!,
      ),
      profileRepo: repo,
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.messageArabic)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) return const SizedBox.shrink();
    return Card(
      child: Column(
        children: [
          if (busy) const LinearProgressIndicator(),
          if (ready && widget.war.status == WarStatus.finished)
            player
                ? (settled.contains(uid)
                      ? const Text('تم تأكيد تسوية الجيش')
                      : FilledButton(
                          onPressed: busy ? null : () => _run(_settle),
                          child: const Text('مراجعة الجيش وتأكيد التسوية'),
                        ))
                : Text(
                    'تأكيد العودة • ${settled.length} من ${widget.participants.where((p) => !p.isExternal).length}',
                  ),
          ExpansionTile(
            title: Text('المهام • ${orders.length}'),
            children: [
              if (!player && active)
                TextButton.icon(
                  onPressed: busy ? null : () => _run(_order),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('توزيع مهمة'),
                ),
              for (final o in orders)
                ListTile(
                  title: Text('${types[o.orderType] ?? "مهمة"} • ${o.title}'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          o.description,
                          o.troopType ?? '',
                          o.troopCount?.toString() ?? '',
                          o.executeAtUtc?.toString() ?? '',
                          if (!player)
                            widget.participants
                                .where((p) => o.targetIds.contains(p.playerId))
                                .map((p) => p.playerName)
                                .join('، '),
                        ].where((s) => s.isNotEmpty).join(' • '),
                      ),
                      for (final a in attempts.where(
                        (a) => a.orderId == o.orderId,
                      ))
                        Text(
                          '${a.playerId} • ${a.success ? "نجحت" : "لم تنجح"} • ${a.notes ?? ""} • ${a.recordedAtUtc}',
                        ),
                      if (player && active)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => _run(() => _attempt(o)),
                          child: const Text('تسجيل محاولة'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
