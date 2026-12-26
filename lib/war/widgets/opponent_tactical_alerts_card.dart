import 'package:flutter/material.dart';

import '../../theme.dart';
import '../models/opponent_tactical_alert.dart';
import '../models/war_models.dart';

/// بطاقة إدارة وعرض الشروط والتنبيهات التكتيكية المرتبطة بالخصوم
class OpponentTacticalAlertsCard extends StatefulWidget {
  final String warId;
  final List<WarOpponentKingdom> opponents;
  final bool canManage;
  final List<OpponentTacticalAlert> initialAlerts;
  final ValueChanged<List<OpponentTacticalAlert>>? onAlertsChanged;

  const OpponentTacticalAlertsCard({
    super.key,
    required this.warId,
    required this.opponents,
    required this.canManage,
    this.initialAlerts = const [],
    this.onAlertsChanged,
  });

  @override
  State<OpponentTacticalAlertsCard> createState() =>
      _OpponentTacticalAlertsCardState();
}

class _OpponentTacticalAlertsCardState
    extends State<OpponentTacticalAlertsCard> {
  late List<OpponentTacticalAlert> _alerts;

  @override
  void initState() {
    super.initState();
    _alerts = List.from(widget.initialAlerts);
    if (_alerts.isEmpty && widget.opponents.isNotEmpty) {
      // شروط استرشادية افتراضية للمملكة الخصم
      final firstOpp = widget.opponents.first;
      _alerts = [
        OpponentTacticalAlert(
          id: 'alert_march_${firstOpp.id}',
          warId: widget.warId,
          opponentKingdomNumber: firstOpp.kingdomNumber,
          opponentLeaderName: firstOpp.leaderName,
          conditionType: OpponentConditionType.marchLaunched,
          thresholdValue: 1.0,
          alertMessage:
              'انطلاق مسيرة هجومية من الخصم مملكة #${firstOpp.kingdomNumber}',
          suggestedAction: 'تفعيل درع الحماية وتحضير تعزيزات القصر',
          isTriggered: firstOpp.marchStatus == MarchStatus.marching,
          createdAt: DateTime.now().toUtc(),
          triggeredAt: firstOpp.marchStatus == MarchStatus.marching
              ? DateTime.now().toUtc()
              : null,
        ),
        OpponentTacticalAlert(
          id: 'alert_trait_${firstOpp.id}',
          warId: widget.warId,
          opponentKingdomNumber: firstOpp.kingdomNumber,
          opponentLeaderName: firstOpp.leaderName,
          conditionType: OpponentConditionType.traitDroppedBelow,
          thresholdValue: 2.0,
          traitName: 'infantry',
          alertMessage: 'انخفاض مشاة الخصم إلى أقل من 2 نقاط',
          suggestedAction: 'فرصة للهجوم التكتيكي بفرسان المملكة',
          isTriggered: firstOpp.currentTraits.infantry < 2,
          createdAt: DateTime.now().toUtc(),
          triggeredAt: firstOpp.currentTraits.infantry < 2
              ? DateTime.now().toUtc()
              : null,
        ),
      ];
    }
    _evaluateAlerts();
  }

  @override
  void didUpdateWidget(covariant OpponentTacticalAlertsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _evaluateAlerts();
  }

  void _evaluateAlerts() {
    bool changed = false;
    final updated = _alerts.map((alert) {
      final opp = widget.opponents.cast<WarOpponentKingdom?>().firstWhere(
        (o) => o?.kingdomNumber == alert.opponentKingdomNumber,
        orElse: () => null,
      );
      if (opp == null) return alert;

      bool triggered = false;
      switch (alert.conditionType) {
        case OpponentConditionType.marchLaunched:
          triggered = opp.marchStatus == MarchStatus.marching;
          break;
        case OpponentConditionType.traitDroppedBelow:
          int val = opp.currentTraits.total;
          if (alert.traitName == 'infantry') val = opp.currentTraits.infantry;
          if (alert.traitName == 'archers') val = opp.currentTraits.archers;
          if (alert.traitName == 'cavalry') val = opp.currentTraits.cavalry;
          triggered = val <= alert.thresholdValue;
          break;
        case OpponentConditionType.armyThresholdExceeded:
        case OpponentConditionType.customRule:
          triggered = opp.currentTraits.total <= alert.thresholdValue;
          break;
      }

      if (triggered != alert.isTriggered) {
        changed = true;
        return alert.copyWith(
          isTriggered: triggered,
          triggeredAt: triggered ? DateTime.now().toUtc() : null,
        );
      }
      return alert;
    }).toList();

    if (changed) {
      setState(() => _alerts = updated);
      widget.onAlertsChanged?.call(updated);
    }
  }

  void _showAddConditionDialog() {
    if (widget.opponents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يرجى إضافة مملكة خصم أولاً لربط الشروط والتنبيهات بها.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    WarOpponentKingdom selectedOpp = widget.opponents.first;
    OpponentConditionType selectedType =
        OpponentConditionType.armyThresholdExceeded;
    final thresholdCtrl = TextEditingController(text: '3');
    final messageCtrl = TextEditingController(
      text: 'تنبيه تكتيكي: تحقق شرط الخصم!',
    );
    final actionCtrl = TextEditingController(
      text: 'تفعيل درع الحماية واستدعاء الحشد الدفاعي',
    );
    String selectedTrait = 'infantry';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.add_alert, color: AppColors.primaryGold),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'إعداد شرط وتنبيه تكتيكي للخصم',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<WarOpponentKingdom>(
                    isExpanded: true,
                    initialValue: selectedOpp,
                    decoration: const InputDecoration(
                      labelText: 'مملكة الخصم المستهدفة',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.opponents.map((o) {
                      return DropdownMenuItem(
                        value: o,
                        child: Text(
                          'مملكة #${o.kingdomNumber} (${o.leaderName})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setDlgState(() => selectedOpp = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<OpponentConditionType>(
                    isExpanded: true,
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'نوع الشرط التكتيكي',
                      border: OutlineInputBorder(),
                    ),
                    items: OpponentConditionType.values.map((t) {
                      return DropdownMenuItem(
                        value: t,
                        child: Text(t.label, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDlgState(() {
                          selectedType = val;
                          if (val == OpponentConditionType.marchLaunched) {
                            messageCtrl.text =
                                'رصد انطلاق مسيرة خصم نحو المملكة!';
                            actionCtrl.text =
                                'تجهيز حشد الدعم السريع وتفعيل القدرة الخارقة';
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (selectedType ==
                      OpponentConditionType.traitDroppedBelow) ...[
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: selectedTrait,
                      decoration: const InputDecoration(
                        labelText: 'الخاصية المستهدفة',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'infantry',
                          child: Text('مشاة الخصم'),
                        ),
                        DropdownMenuItem(
                          value: 'archers',
                          child: Text('رماة الخصم'),
                        ),
                        DropdownMenuItem(
                          value: 'cavalry',
                          child: Text('فرسان الخصم'),
                        ),
                        DropdownMenuItem(
                          value: 'total',
                          child: Text('إجمالي الخاصيات'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setDlgState(() => selectedTrait = v);
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (selectedType != OpponentConditionType.marchLaunched) ...[
                    TextFormField(
                      controller: thresholdCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'القيمة العتبية للشرط (الحد المستهدف)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: messageCtrl,
                    decoration: const InputDecoration(
                      labelText: 'نص التنبيه عند تحقق الشرط',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: actionCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الإجراء أو التذكير المقترح للمنسق',
                      border: OutlineInputBorder(),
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
              ElevatedButton.icon(
                key: const Key('confirm_add_opponent_condition_btn'),
                icon: const Icon(Icons.check),
                label: const Text('حفظ الشرط'),
                onPressed: () {
                  final newAlert = OpponentTacticalAlert(
                    id: 'alert_${DateTime.now().millisecondsSinceEpoch}',
                    warId: widget.warId,
                    opponentKingdomNumber: selectedOpp.kingdomNumber,
                    opponentLeaderName: selectedOpp.leaderName,
                    conditionType: selectedType,
                    thresholdValue:
                        double.tryParse(thresholdCtrl.text.trim()) ?? 0.0,
                    traitName: selectedTrait,
                    alertMessage: messageCtrl.text.trim(),
                    suggestedAction: actionCtrl.text.trim(),
                    isTriggered: false,
                    createdAt: DateTime.now().toUtc(),
                  );

                  setState(() {
                    _alerts.add(newAlert);
                  });
                  _evaluateAlerts();
                  widget.onAlertsChanged?.call(_alerts);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final triggeredAlerts = _alerts.where((a) => a.isTriggered).toList();

    return Card(
      key: const Key('opponent_tactical_alerts_card'),
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active,
                  color: Colors.orangeAccent,
                  size: 22,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'شروط وتنبيهات الخصم التكتيكية',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                if (triggeredAlerts.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.redAccent),
                    ),
                    child: Text(
                      '${triggeredAlerts.length} تنبيه نشط!',
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                if (widget.canManage) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    key: const Key('add_opponent_condition_btn'),
                    icon: const Icon(
                      Icons.add_alert,
                      color: AppColors.primaryGold,
                    ),
                    tooltip: 'إضافة شرط وتنبيه جديد',
                    onPressed: _showAddConditionDialog,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            if (triggeredAlerts.isNotEmpty) ...[
              const Text(
                '⚡ تنبيهات متحققة حالياً تتطلب اتخاذ قرار:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              ...triggeredAlerts.map((alert) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.redAccent,
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              alert.alertMessage,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'الإجراء المقترح: ${alert.suggestedAction}',
                              style: const TextStyle(
                                color: AppColors.statusWarning,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'مملكة #${alert.opponentKingdomNumber} (${alert.opponentLeaderName}) | شرط: ${alert.conditionType.label}',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم تسجيل تنفيذ الإجراء: ${alert.suggestedAction}',
                              ),
                              backgroundColor: Colors.teal,
                            ),
                          );
                        },
                        child: const Text(
                          'تنفيذ',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 16),
            ],
            // قائمة كافة الشروط المرصودة
            Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'قائمة الشروط المجهزة (${_alerts.length} شروط)',
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
                children: _alerts.map((alert) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      alert.isTriggered
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: alert.isTriggered ? Colors.redAccent : Colors.grey,
                      size: 18,
                    ),
                    title: Text(alert.alertMessage),
                    subtitle: Text(
                      'الخصم: #${alert.opponentKingdomNumber} | الإجراء: ${alert.suggestedAction}',
                    ),
                    trailing: widget.canManage
                        ? IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: Colors.grey,
                            ),
                            tooltip: 'حذف الشرط',
                            onPressed: () {
                              setState(
                                () => _alerts.removeWhere(
                                  (a) => a.id == alert.id,
                                ),
                              );
                              widget.onAlertsChanged?.call(_alerts);
                            },
                          )
                        : null,
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
