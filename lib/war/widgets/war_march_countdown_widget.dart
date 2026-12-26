import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../models/rally_timer_model.dart';
import '../services/unified_war_service.dart';

/// عداد المسيرة الحي (يعتمد على UTC المخزن ويحسب العد التنازلي محلياً دون polling كل ثانية)
class WarMarchCountdownWidget extends StatefulWidget {
  final String warId;
  final int kingdomNumber;
  final String currentUserId;
  final String currentUserName;
  final bool isManager;
  final bool allowCreate;

  const WarMarchCountdownWidget({
    super.key,
    required this.warId,
    required this.kingdomNumber,
    required this.currentUserId,
    required this.currentUserName,
    this.isManager = false,
    this.allowCreate = true,
  });

  @override
  State<WarMarchCountdownWidget> createState() =>
      _WarMarchCountdownWidgetState();
}

class _WarMarchCountdownWidgetState extends State<WarMarchCountdownWidget> {
  final _warSvc = UnifiedWarService.instance;
  Timer? _ticker;
  String _tacticalFilter = 'الكل';
  String _sideFilter = 'all'; // all | kingdom | opponent

  @override
  void initState() {
    super.initState();
    _warSvc.addListener(_refresh);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _warSvc.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatLocalTime(DateTime utc) {
    final local = utc.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  Future<void> _openLaunchDialog() async {
    final result = await showDialog<
        ({
          String target,
          WarMarchType type,
          int minutes,
          int? troops,
          String? tacticalRole,
          bool isOpponent,
        })>(
      context: context,
      builder: (_) => const _LaunchMarchDialog(),
    );

    if (result != null && result.target.isNotEmpty) {
      await _warSvc.launchMarch(
        warId: widget.warId,
        kingdomNumber: widget.kingdomNumber,
        senderUserId: widget.currentUserId,
        senderName: widget.currentUserName,
        targetName: result.target,
        marchType: result.type,
        duration: Duration(minutes: result.minutes > 0 ? result.minutes : 1),
        troopsCount: result.troops,
        tacticalClassification: result.tacticalRole,
        isOpponentRally: result.isOpponent,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final serverNow = _warSvc.currentServerUtc;
    final allMarches = _warSvc.getMarchesForWar(
      warId: widget.warId,
      filterSenderUserId: widget.isManager ? null : widget.currentUserId,
    );
    final marches = allMarches.where((m) {
      if (_sideFilter == 'kingdom' && m.isOpponentRally) return false;
      if (_sideFilter == 'opponent' && !m.isOpponentRally) return false;
      if (_tacticalFilter != 'الكل' &&
          m.tacticalClassification != _tacticalFilter) {
        return false;
      }
      return true;
    }).toList();

    const tacticalOptions = [
      'الكل',
      RallyTacticalClassification.attackPalace,
      RallyTacticalClassification.defensePalace,
      RallyTacticalClassification.lighthouse,
      RallyTacticalClassification.throne,
      RallyTacticalClassification.lion,
      RallyTacticalClassification.eagle,
    ];

    return Card(
      key: const Key('war_march_countdown_card'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: AppColors.primaryGold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'المسيرات والحشود الحية (${marches.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (widget.allowCreate)
                  OutlinedButton.icon(
                    key: const Key('launch_march_btn'),
                    onPressed: _openLaunchDialog,
                    icon: const Icon(Icons.send, size: 16),
                    label: const Text('مسيرة / حشد'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('الكل (طرفين)', style: TextStyle(fontSize: 11)),
                    selected: _sideFilter == 'all',
                    onSelected: (_) => setState(() => _sideFilter = 'all'),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('مملكتنا', style: TextStyle(fontSize: 11)),
                    selected: _sideFilter == 'kingdom',
                    onSelected: (_) => setState(() => _sideFilter = 'kingdom'),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('الخصم', style: TextStyle(fontSize: 11)),
                    selected: _sideFilter == 'opponent',
                    onSelected: (_) => setState(() => _sideFilter = 'opponent'),
                  ),
                  const SizedBox(width: 10),
                  ...tacticalOptions.map(
                    (opt) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        label: Text(opt, style: const TextStyle(fontSize: 11)),
                        selected: _tacticalFilter == opt,
                        onSelected: (_) => setState(() => _tacticalFilter = opt),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (marches.isEmpty)
              const Text(
                'لا توجد مسيرات أو حشود مسجلة لهذه الحرب حالياً.',
                style: TextStyle(fontSize: 12),
              )
            else
              ...marches.map((m) {
                final effStatus = m.effectiveStatus(serverNow);
                final rem = m.remainingAt(serverNow);
                final statusLabel = switch (effStatus) {
                  WarMarchStatus.active => 'نشطة • ${_formatDuration(rem)}',
                  WarMarchStatus.arrived => 'وصلت',
                  WarMarchStatus.cancelled => 'ملغاة',
                };
                final statusColor = switch (effStatus) {
                  WarMarchStatus.active => AppColors.primaryGold,
                  WarMarchStatus.arrived => AppColors.statusSuccess,
                  WarMarchStatus.cancelled => AppColors.statusDanger,
                };
                final canModify = effStatus == WarMarchStatus.active &&
                    (widget.isManager || m.senderUserId == widget.currentUserId);
                return Padding(
                  key: Key('march_tile_${m.id}'),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m.senderName} → ${m.targetName}'
                        '${m.tacticalClassification != null ? ' (${m.tacticalClassification})' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${m.isOpponentRally ? 'حشد خصم' : 'مسيرة مملكة'} • الوصول المحلي: ${_formatLocalTime(m.expectedArrivalUtc)}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Chip(
                            label: Text(
                              statusLabel,
                              style: TextStyle(
                                fontSize: 11,
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (effStatus == WarMarchStatus.active &&
                              rem.inSeconds <= 30)
                            Chip(
                              key: Key('march_alert_chip_${m.id}'),
                              backgroundColor: rem.inSeconds <= 20
                                  ? AppColors.statusDanger.withValues(alpha: 0.16)
                                  : Colors.orange.withValues(alpha: 0.16),
                              label: Text(
                                rem.inSeconds <= 20
                                    ? '⚠️ وصول وشيك (≤20ث)'
                                    : '⏰ اقتراب (≤30ث)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: rem.inSeconds <= 20
                                      ? AppColors.statusDanger
                                      : Colors.orange.shade800,
                                ),
                              ),
                            ),
                          if (canModify) ...[
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline, size: 17),
                              tooltip: '-10 ثواني',
                              onPressed: () => _warSvc.adjustMarchSeconds(
                                marchId: m.id,
                                deltaSeconds: -10,
                                actorUserId: widget.currentUserId,
                                isManager: widget.isManager,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline, size: 17),
                              tooltip: '+10 ثواني',
                              onPressed: () => _warSvc.adjustMarchSeconds(
                                marchId: m.id,
                                deltaSeconds: 10,
                                actorUserId: widget.currentUserId,
                                isManager: widget.isManager,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.cancel_outlined,
                                size: 18,
                                color: AppColors.statusDanger,
                              ),
                              tooltip: 'إلغاء المسيرة',
                              onPressed: () => _warSvc.cancelMarch(
                                marchId: m.id,
                                actorUserId: widget.currentUserId,
                                isManager: widget.isManager,
                              ),
                            ),
                          ],
                          if (effStatus == WarMarchStatus.arrived &&
                              (widget.isManager ||
                                  m.senderUserId == widget.currentUserId))
                            OutlinedButton.icon(
                              key: Key('march_renew_btn_${m.id}'),
                              onPressed: () => _warSvc.launchMarch(
                                warId: m.warId,
                                kingdomNumber: m.kingdomNumber,
                                senderUserId: widget.currentUserId,
                                senderName: widget.currentUserName,
                                targetName: m.targetName,
                                marchType: m.marchType,
                                duration: Duration(seconds: m.durationSeconds),
                                troopsCount: m.troopsCount,
                                tacticalClassification: m.tacticalClassification,
                                isOpponentRally: m.isOpponentRally,
                              ),
                              icon: const Icon(Icons.refresh, size: 14),
                              label: const Text('تجديد', style: TextStyle(fontSize: 11)),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _LaunchMarchDialog extends StatefulWidget {
  const _LaunchMarchDialog();

  @override
  State<_LaunchMarchDialog> createState() => _LaunchMarchDialogState();
}

class _LaunchMarchDialogState extends State<_LaunchMarchDialog> {
  final _targetCtrl = TextEditingController();
  final _minutesCtrl = TextEditingController(text: '5');
  final _troopsCtrl = TextEditingController();
  WarMarchType _marchType = WarMarchType.attack;
  String? _tacticalRole;
  bool _isOpponent = false;

  @override
  void dispose() {
    _targetCtrl.dispose();
    _minutesCtrl.dispose();
    _troopsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل مسيرة / حشد (UTC)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('march_target_field'),
              controller: _targetCtrl,
              decoration: const InputDecoration(labelText: 'الهدف / الخصم'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<WarMarchType>(
              initialValue: _marchType,
              decoration: const InputDecoration(labelText: 'نوع المسيرة'),
              items: const [
                DropdownMenuItem(value: WarMarchType.attack, child: Text('هجوم')),
                DropdownMenuItem(value: WarMarchType.reinforce, child: Text('تعزيز')),
                DropdownMenuItem(value: WarMarchType.rally, child: Text('حشد')),
                DropdownMenuItem(value: WarMarchType.gather, child: Text('جمع')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _marchType = v);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: _tacticalRole,
              decoration: const InputDecoration(labelText: 'التصنيف التكتيكي (اختياري)'),
              items: const [
                DropdownMenuItem<String?>(value: null, child: Text('بدون تصنيف')),
                DropdownMenuItem<String?>(value: RallyTacticalClassification.attackPalace, child: Text(RallyTacticalClassification.attackPalace)),
                DropdownMenuItem<String?>(value: RallyTacticalClassification.defensePalace, child: Text(RallyTacticalClassification.defensePalace)),
                DropdownMenuItem<String?>(value: RallyTacticalClassification.lighthouse, child: Text(RallyTacticalClassification.lighthouse)),
                DropdownMenuItem<String?>(value: RallyTacticalClassification.throne, child: Text(RallyTacticalClassification.throne)),
                DropdownMenuItem<String?>(value: RallyTacticalClassification.lion, child: Text(RallyTacticalClassification.lion)),
                DropdownMenuItem<String?>(value: RallyTacticalClassification.eagle, child: Text(RallyTacticalClassification.eagle)),
              ],
              onChanged: (v) => setState(() => _tacticalRole = v),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('حشد خصم'),
              value: _isOpponent,
              onChanged: (v) => setState(() => _isOpponent = v),
            ),
            TextField(
              key: const Key('march_minutes_field'),
              controller: _minutesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'المدة بالدقائق'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _troopsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'عدد القوات (اختياري)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          key: const Key('march_launch_submit_btn'),
          onPressed: () => Navigator.pop(context, (
            target: _targetCtrl.text.trim(),
            type: _marchType,
            minutes: int.tryParse(_minutesCtrl.text.trim()) ?? 5,
            troops: int.tryParse(_troopsCtrl.text.trim()),
            tacticalRole: _tacticalRole,
            isOpponent: _isOpponent,
          )),
          child: const Text('إطلاق'),
        ),
      ],
    );
  }
}
