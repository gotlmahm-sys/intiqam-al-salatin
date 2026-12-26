import 'package:flutter/material.dart';

import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../profile/models/player_profile_preferences.dart';
import '../../theme.dart';
import '../models/kingdom_war_mvp_models.dart';
import '../services/kingdom_war_mvp_service.dart';

/// واجهة إدخال اللاعب أثناء حرب الممالك (Kingdom War MVP)
class KingdomWarPlayerEntryScreen extends StatefulWidget {
  final KingdomWarSession war;
  final KingdomWarPlayerRecord player;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const KingdomWarPlayerEntryScreen({
    super.key,
    required this.war,
    required this.player,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<KingdomWarPlayerEntryScreen> createState() =>
      _KingdomWarPlayerEntryScreenState();
}

class _KingdomWarPlayerEntryScreenState
    extends State<KingdomWarPlayerEntryScreen> {
  final _service = KingdomWarMvpService.instance;

  final _inCastleCtrl = TextEditingController();
  final _inHospitalCtrl = TextEditingController();
  final _inMarchCtrl = TextEditingController();
  final _trainedAddedCtrl = TextEditingController();
  final _healedAddedCtrl = TextEditingController();

  final _inCastleFocus = FocusNode();
  final _inHospitalFocus = FocusNode();
  final _inMarchFocus = FocusNode();
  final _trainedFocus = FocusNode();
  final _healedFocus = FocusNode();

  final Map<String, Map<String, TextEditingController>> _bdCtrls = {};
  final Map<String, Map<String, FocusNode>> _bdFocus = {};
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    for (final k in kApprovedArmyKinds) {
      _bdCtrls[k] = {};
      _bdFocus[k] = {};
      for (final s in kApprovedArmySubtypes) {
        _bdCtrls[k]![s] = TextEditingController();
        _bdFocus[k]![s] = FocusNode();
      }
    }
    _prefillFromLatest();
  }

  void _prefillFromLatest() {
    final summary = _service.computePlayerSummary(
      war: widget.war,
      player: widget.player,
    );
    final latest = summary.history.isNotEmpty ? summary.history.last : null;
    final base = _service.getBaselineForPlayer(
      widget.war.id,
      widget.player.playerId,
    );

    final castle = latest?.inCastle ?? base?.inCastle ?? widget.player.totalTroops;
    final hospital = latest?.inHospital ?? base?.inHospital ?? 0;
    final march = latest?.inMarch ?? base?.inMarch ?? 0;
    final bd = latest?.breakdown ?? base?.breakdown ?? widget.player.troops;

    _inCastleCtrl.text = castle > 0 ? '$castle' : '';
    _inHospitalCtrl.text = hospital > 0 ? '$hospital' : '';
    _inMarchCtrl.text = march > 0 ? '$march' : '';

    for (final k in kApprovedArmyKinds) {
      for (final s in kApprovedArmySubtypes) {
        final v = bd[k]?[s] ?? 0;
        _bdCtrls[k]![s]!.text = v > 0 ? '$v' : '';
      }
    }
  }

  @override
  void dispose() {
    _inCastleCtrl.dispose();
    _inHospitalCtrl.dispose();
    _inMarchCtrl.dispose();
    _trainedAddedCtrl.dispose();
    _healedAddedCtrl.dispose();
    _inCastleFocus.dispose();
    _inHospitalFocus.dispose();
    _inMarchFocus.dispose();
    _trainedFocus.dispose();
    _healedFocus.dispose();
    for (final m in _bdCtrls.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    for (final m in _bdFocus.values) {
      for (final f in m.values) {
        f.dispose();
      }
    }
    super.dispose();
  }

  String _statusLabel(WarPlayerEntryStatus s) {
    switch (s) {
      case WarPlayerEntryStatus.submitted:
        return 'تم إدخال الفترة الحالية';
      case WarPlayerEntryStatus.unchangedConfirmed:
        return 'معتمد دون تغيير';
      case WarPlayerEntryStatus.late:
        return 'متأخر (بيانات سابقة)';
      case WarPlayerEntryStatus.pending:
        return 'بانتظار الإدخال';
      case WarPlayerEntryStatus.needsReview:
        return 'يحتاج مراجعة (زيادة غير مفسرة)';
    }
  }

  Future<void> _handleConfirmUnchanged() async {
    setState(() => _isSaving = true);
    try {
      await _service.confirmUnchangedInterval(
        warId: widget.war.id,
        playerId: widget.player.playerId,
        intervalNumber: widget.war.currentIntervalNumber,
        isDemo: widget.player.isDemo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم اعتماد آخر إدخال للفترة الحالية بنجاح.'),
        ),
      );
      setState(() => _isSaving = false);
    } catch (e) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleSubmitEntry() async {
    final inCastle = int.tryParse(_inCastleCtrl.text.trim());
    final inHospital = int.tryParse(_inHospitalCtrl.text.trim());
    final inMarch = int.tryParse(_inMarchCtrl.text.trim());
    if ((_inCastleCtrl.text.trim().isNotEmpty && inCastle == null) ||
        (_inHospitalCtrl.text.trim().isNotEmpty && inHospital == null) ||
        (_inMarchCtrl.text.trim().isNotEmpty && inMarch == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال قيم رقمية صحيحة دون تصفير صامت.'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
      return;
    }

    if (_inCastleCtrl.text.trim().isEmpty &&
        _inHospitalCtrl.text.trim().isEmpty &&
        _inMarchCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أدخل بيانات الجيش أو اضغط «اعتماد آخر إدخال».'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
      return;
    }

    final trained = int.tryParse(_trainedAddedCtrl.text.trim()) ?? 0;
    final healed = int.tryParse(_healedAddedCtrl.text.trim()) ?? 0;

    final bd = <String, Map<String, int>>{};
    for (final k in kApprovedArmyKinds) {
      bd[k] = {};
      for (final s in kApprovedArmySubtypes) {
        bd[k]![s] = int.tryParse(_bdCtrls[k]![s]!.text.trim()) ?? 0;
      }
    }

    setState(() => _isSaving = true);
    try {
      final entry = await _service.submitIntervalEntry(
        warId: widget.war.id,
        playerId: widget.player.playerId,
        intervalNumber: widget.war.currentIntervalNumber,
        inCastle: inCastle ?? 0,
        inHospital: inHospital ?? 0,
        inMarch: inMarch ?? 0,
        trainedAdded: trained,
        healedAdded: healed,
        breakdown: bd,
        isDemo: widget.player.isDemo,
      );
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            entry.needsReview
                ? 'تم الحفظ ووُسم الإدخال للمراجعة (needs_review).'
                : 'تم حفظ تحديث الحرب للفترة الحالية بنجاح.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _service.computePlayerSummary(
      war: widget.war,
      player: widget.player,
    );
    final remaining = widget.war.endTimeUtc.difference(DateTime.now().toUtc());
    final remLabel = remaining.isNegative
        ? 'انتهى وقت الحرب'
        : '${remaining.inHours} س ${remaining.inMinutes % 60} د';

    final fields = [
      KeyboardFieldEntry(
        focusNode: _inCastleFocus,
        controller: _inCastleCtrl,
        onCleared: () => setState(() {}),
      ),
      KeyboardFieldEntry(
        focusNode: _inHospitalFocus,
        controller: _inHospitalCtrl,
        onCleared: () => setState(() {}),
      ),
      KeyboardFieldEntry(
        focusNode: _inMarchFocus,
        controller: _inMarchCtrl,
        onCleared: () => setState(() {}),
      ),
      KeyboardFieldEntry(
        focusNode: _trainedFocus,
        controller: _trainedAddedCtrl,
        onCleared: () => setState(() {}),
      ),
      KeyboardFieldEntry(
        focusNode: _healedFocus,
        controller: _healedAddedCtrl,
        onCleared: () => setState(() {}),
      ),
    ];

    return Scaffold(
      appBar: PlatformTopHeader(
        title: widget.war.name,
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        showKingdomSelector: false,
        showSyncBadge: false,
      ),
      body: KeyboardAwareFormScope(
        fields: fields,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // بطاقة معلومات الحرب والفترة الحالية
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.player.playerName} (${widget.player.uid})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          Chip(
                            label: Text(
                              'الفترة: ${widget.war.currentIntervalNumber}/${widget.war.intervalCount}',
                            ),
                          ),
                          Chip(label: Text('المتبقي: $remLabel')),
                          Chip(
                            label: Text(_statusLabel(summary.status)),
                          ),
                        ],
                      ),
                      if (summary.lastEntryAtUtc != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'آخر تحديث: ${summary.lastEntryAtUtc!.toIso8601String().substring(0, 16)} GMT',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // ملخص الاستهلاك والتوقع
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ملخص استهلاك الجيش',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          Text(
                            'جيش البداية: ${formatNumberReadable(summary.baselineArmy)}',
                          ),
                          Text(
                            'الجيش الحالي: ${formatNumberReadable(summary.currentArmy)}',
                          ),
                          Text(
                            'المستهلك: ${formatNumberReadable(summary.consumedArmy)}',
                          ),
                          Text(
                            'المتبقي: ${formatNumberReadable(summary.remainingArmy)}',
                          ),
                          Text(
                            'نسبة التغير: ${summary.changePercent.toStringAsFixed(1)}%',
                          ),
                          Text(
                            'التدريب المضاف: +${formatNumberReadable(summary.trainedAddedTotal)}',
                          ),
                          Text(
                            'العلاج المسجل: +${formatNumberReadable(summary.healedAddedTotal)}',
                          ),
                          Text(
                            'معدل الاستهلاك: ${summary.consumptionRatePerInterval != null ? formatNumberReadable(summary.consumptionRatePerInterval!.round()) : 'بيانات غير كافية'}',
                          ),
                          Text(
                            'التوقع لنهاية الحرب: ${summary.projectedEndArmy != null ? formatNumberReadable(summary.projectedEndArmy!) : 'بيانات غير كافية'}',
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: summary.byKind
                            .map(
                              (k) => Chip(
                                label: Text(
                                  '${k.kind}: بداية ${formatNumberReadable(k.baseline)} • حالي ${formatNumberReadable(k.current)} • مستهلك ${formatNumberReadable(k.consumed)}',
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // زر اعتماد آخر إدخال
              OutlinedButton.icon(
                key: const Key('confirm_unchanged_entry_btn'),
                onPressed: _isSaving ? null : _handleConfirmUnchanged,
                icon: const Icon(Icons.verified_outlined),
                label: const Text('اعتماد آخر إدخال (لم تتغير الأرقام)'),
              ),
              const SizedBox(height: 12),

              // إدخال مواقع الجيش + الزيادات
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'تحديث الفترة الحالية',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: UnifiedDecimalField(
                              key: const Key('war_in_castle_field'),
                              controller: _inCastleCtrl,
                              focusNode: _inCastleFocus,
                              allowDecimal: false,
                              labelText: 'داخل القلعة',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UnifiedDecimalField(
                              key: const Key('war_in_hospital_field'),
                              controller: _inHospitalCtrl,
                              focusNode: _inHospitalFocus,
                              allowDecimal: false,
                              labelText: 'في المستشفى',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: UnifiedDecimalField(
                              key: const Key('war_in_march_field'),
                              controller: _inMarchCtrl,
                              focusNode: _inMarchFocus,
                              allowDecimal: false,
                              labelText: 'في المسيرات',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UnifiedDecimalField(
                              key: const Key('war_trained_added_field'),
                              controller: _trainedAddedCtrl,
                              focusNode: _trainedFocus,
                              allowDecimal: false,
                              labelText: 'زيادة التدريب',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      UnifiedDecimalField(
                        key: const Key('war_healed_added_field'),
                        controller: _healedAddedCtrl,
                        focusNode: _healedFocus,
                        allowDecimal: false,
                        labelText: 'زيادة العلاج',
                      ),
                      const SizedBox(height: 14),
                      ...kApprovedArmyKinds.map(
                        (kind) => ExpansionTile(
                          title: Text('تفصيل $kind'),
                          children: kApprovedArmySubtypes
                              .map(
                                (sub) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: UnifiedDecimalField(
                                    key: Key('war_bd_${kind}_$sub'),
                                    controller: _bdCtrls[kind]![sub]!,
                                    focusNode: _bdFocus[kind]![sub],
                                    allowDecimal: false,
                                    labelText: sub,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        key: const Key('submit_war_entry_btn'),
                        onPressed: _isSaving ? null : _handleSubmitEntry,
                        icon: const Icon(Icons.check),
                        label: const Text('حفظ واعتماد تحديث الفترة'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
