import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/platform_top_header.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/unified_feature_models.dart';
import '../services/unified_feature_service.dart';
import '../widgets/feature_shell_scaffold.dart';

/// شاشة «المسيرات الحالية والسابقة» (النوع الثالث: أحداث حية ومؤقتات UTC)
/// تعتمد target_end_utc مصدراً للحقيقة مع تحديث محلي للعداد دون استعلام كل ثانية.
class ActiveMarchesFeatureScreen extends StatefulWidget {
  final String viewerUserId;
  final String viewerUserName;
  final AppRole viewerRole;
  final int kingdomNumber;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const ActiveMarchesFeatureScreen({
    super.key,
    required this.viewerUserId,
    required this.viewerUserName,
    required this.viewerRole,
    required this.kingdomNumber,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<ActiveMarchesFeatureScreen> createState() =>
      _ActiveMarchesFeatureScreenState();
}

class _ActiveMarchesFeatureScreenState
    extends State<ActiveMarchesFeatureScreen> {
  final _service = UnifiedFeatureService.instance;
  final _titleCtrl = TextEditingController();
  final _minutesCtrl = TextEditingController(text: '5');

  late String _activeOwnerId;
  late String _activeOwnerName;
  Timer? _tickTimer;
  DateTime _nowUtc = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _activeOwnerId = widget.viewerUserId;
    _activeOwnerName = widget.viewerUserName;
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _nowUtc = DateTime.now().toUtc());
    });
    _service.addListener(_refresh);
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _service.removeListener(_refresh);
    _titleCtrl.dispose();
    _minutesCtrl.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _addMarch() async {
    final title = _titleCtrl.text.trim().isEmpty
        ? 'مسيرة تكتيكية'
        : _titleCtrl.text.trim();
    final mins = int.tryParse(_minutesCtrl.text.trim()) ?? 5;
    if (mins <= 0) return;

    await _service.createEventTimer(
      actorUserId: widget.viewerUserId,
      actorRole: widget.viewerRole,
      actorKingdomNumber: widget.kingdomNumber,
      ownerUserId: _activeOwnerId,
      ownerKingdomNumber: widget.kingdomNumber,
      featureKey: 'active_marches',
      title: title,
      duration: Duration(minutes: mins),
      startTimeUtc: _nowUtc,
    );
    _titleCtrl.clear();
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final access = _service.resolveAccess(
      viewerUserId: widget.viewerUserId,
      viewerRole: widget.viewerRole,
      viewerKingdomNumber: widget.kingdomNumber,
      ownerUserId: _activeOwnerId,
      ownerKingdomNumber: widget.kingdomNumber,
      featureKey: 'active_marches',
    );
    final timers = access.canView
        ? _service.getTimers(
            viewerUserId: widget.viewerUserId,
            viewerRole: widget.viewerRole,
            viewerKingdomNumber: widget.kingdomNumber,
            ownerUserId: _activeOwnerId,
            ownerKingdomNumber: widget.kingdomNumber,
            featureKey: 'active_marches',
          )
        : const <FeatureEventTimerRecord>[];

    final activeTimers = timers
        .where((t) => t.resolvedStatus(_nowUtc) == 'active')
        .toList();
    final completedTimers = timers
        .where((t) => t.resolvedStatus(_nowUtc) != 'active')
        .toList();

    final availableOwners = _service.accessibleOwnersForFeature(
      viewerUserId: widget.viewerUserId,
      viewerRole: widget.viewerRole,
      viewerKingdomNumber: widget.kingdomNumber,
      featureKey: 'active_marches',
    );

    return Scaffold(
      appBar: PlatformTopHeader(
        title: 'المسيرات الحالية والمؤقتات (UTC)',
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FeaturePermissionStatus(
                isOwnData: _activeOwnerId == widget.viewerUserId,
                canEdit: access.canEdit,
              ),
              FeatureOwnerSwitcher(
                currentOwnerId: _activeOwnerId,
                selfUserId: widget.viewerUserId,
                selfUserName: widget.viewerUserName,
                availableOwners: availableOwners,
                onSelectOwner: (o) => setState(() {
                  _activeOwnerId = o.userId;
                  _activeOwnerName = o.name;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'صاحب البيانات: $_activeOwnerName',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (access.canEdit)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'إنشاء مسيرة جديدة (توقيت UTC)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: const Key('march_title_field'),
                            controller: _titleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'وصف المسيرة',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            key: const Key('march_minutes_field'),
                            controller: _minutesCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'المدة (د)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('create_march_btn'),
                      onPressed: _addMarch,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('بدء المسيرة'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'المسيرات النشطة (${activeTimers.length})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          if (activeTimers.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('لا توجد مسيرات نشطة حالياً.'),
              ),
            )
          else
            ...activeTimers.map(
              (t) => Card(
                key: Key('active_march_${t.id}'),
                child: ListTile(
                  leading: const Icon(
                    Icons.directions_run,
                    color: AppColors.primaryBronze,
                  ),
                  title: Text(t.title),
                  subtitle: Text('بواسطة: ${t.createdByUserId}'),
                  trailing: Text(
                    _formatDuration(t.remaining(_nowUtc)),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          Text(
            'السجل السابق (${completedTimers.length})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          ...completedTimers.map(
            (t) => Card(
              key: Key('completed_march_${t.id}'),
              child: ListTile(
                leading: const Icon(
                  Icons.check_circle_outline,
                  color: AppColors.statusSuccess,
                ),
                title: Text(t.title),
                subtitle: Text('انتهت: ${t.targetEndUtc.toIso8601String()}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
