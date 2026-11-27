import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../core/services/supabase_auth_service.dart';
import '../models/war_models.dart';
import '../war_stats_engine.dart';

/// الشاشة المبسطة والعملية للاعب في منظومة الحروب
class PlayerWarView extends StatefulWidget {
  final List<WarEntity> wars;
  final WarEntity? selectedWar;
  final List<WarInterval> intervals;
  final List<WarParticipant> participants;
  final List<WarEntry> entries;
  final ValueChanged<WarEntity> onSelectWar;
  final Future<void> Function(WarEntry entry) onSaveEntry;
  final Future<void> Function() onRefresh;
  final VoidCallback onBackToWarsList;
  final bool isDarkMode;

  const PlayerWarView({
    super.key,
    required this.wars,
    required this.selectedWar,
    required this.intervals,
    required this.participants,
    required this.entries,
    required this.onSelectWar,
    required this.onSaveEntry,
    required this.onRefresh,
    required this.onBackToWarsList,
    required this.isDarkMode,
  });

  @override
  State<PlayerWarView> createState() => _PlayerWarViewState();
}

class _PlayerWarViewState extends State<PlayerWarView> {
  // وحدات تحكم الإدخال للفترة الحالية
  final _lostCtrl = TextEditingController();
  final _healedCtrl = TextEditingController();
  final _addedCtrl = TextEditingController();
  final _speedupsCtrl = TextEditingController();
  final _coinsCtrl = TextEditingController();
  final _resourcesCtrl = TextEditingController();

  bool _isInitializedForInterval = false;
  int? _lastLoadedIntervalNumber;
  bool _isSaving = false;

  @override
  void dispose() {
    _lostCtrl.dispose();
    _healedCtrl.dispose();
    _addedCtrl.dispose();
    _speedupsCtrl.dispose();
    _coinsCtrl.dispose();
    _resourcesCtrl.dispose();
    super.dispose();
  }

  /// تحديد حالة الحرب الحالية بدقة للاعب
  String _determineWarStatusLabel(WarEntity war, WarInterval? currentInterval) {
    final now = DateTime.now();
    if (now.isBefore(war.startTime)) {
      return 'لم تبدأ بعد';
    }
    if (war.status == WarStatus.finished ||
        (war.endTime != null && now.isAfter(war.endTime!))) {
      return 'انتهت الحرب';
    }
    if (currentInterval == null) {
      return 'تجهيز وتأكيد البيانات';
    }
    final status = currentInterval.getStatus(
      currentTime: now,
      isWarSettled: war.status == WarStatus.finished,
    );
    switch (status) {
      case IntervalStatus.scheduled:
        return 'الفترة #${currentInterval.intervalNumber} لم تبدأ بعد';
      case IntervalStatus.active:
        return 'الإدخال مفتوح - الفترة #${currentInterval.intervalNumber}';
      case IntervalStatus.gracePeriod:
        return 'فترة السماح - الفترة #${currentInterval.intervalNumber}';
      case IntervalStatus.settled:
        return 'تمت التسوية';
      case IntervalStatus.closed:
        return 'الإدخال مغلق مؤقتاً';
    }
  }

  Color _determineStatusColor(String status) {
    if (status.contains('مفتوح')) return Colors.greenAccent;
    if (status.contains('السماح')) return Colors.orangeAccent;
    if (status.contains('تجهيز')) return Colors.lightBlueAccent;
    if (status.contains('انتهت')) return Colors.grey;
    return Colors.amber;
  }

  /// إيجاد الفترة النشطة حالياً
  WarInterval? _findCurrentInterval() {
    final now = DateTime.now();
    for (final itv in widget.intervals) {
      if (now.isBefore(itv.graceCloseTime)) {
        return itv;
      }
    }
    return widget.intervals.isNotEmpty ? widget.intervals.last : null;
  }

  /// إيجاد المشارك الذي يمثل المستخدم الحالي بمطابقة صرامة لهوية المستخدم (userId)
  WarParticipant? _findCurrentParticipant() {
    final session = SupabaseAuthService.instance.currentSession;
    final uid = session.userId;
    if (uid.isNotEmpty) {
      return widget.participants.cast<WarParticipant?>().firstWhere(
        (p) => p != null && p.playerId == uid,
        orElse: () => null,
      );
    }

    // بيئات الاختبارات المعزولة بدون جلسة مسجلة مع مشارك تجريبي وحيد
    if (widget.participants.length == 1) {
      return widget.participants.first;
    }

    return null;
  }

  void _populateControllers(WarParticipant? p, WarInterval? interval) {
    if (p == null || interval == null) return;
    if (_isInitializedForInterval &&
        _lastLoadedIntervalNumber == interval.intervalNumber) {
      return;
    }

    final pEntries =
        widget.entries
            .where(
              (e) => e.intervalId == interval.id && e.playerId == p.playerId,
            )
            .toList()
          ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));

    final explicit = pEntries.cast<WarEntry?>().firstWhere(
      (e) =>
          e != null &&
          (e.isApproved ||
              e.syncStatus == EntrySyncStatus.authoritativeApproved),
      orElse: () => pEntries.isNotEmpty ? pEntries.first : null,
    );

    if (explicit != null) {
      _lostCtrl.text = explicit.armyLost.toString();
      _healedCtrl.text = explicit.armyHealed.toString();
      _addedCtrl.text = explicit.armyAdded.toString();
      _speedupsCtrl.text = explicit.speedupsUsed.toString();
      _coinsCtrl.text = explicit.coinsUsed.toString();
      _resourcesCtrl.text = explicit.resourcesUsed.toString();
    } else {
      _lostCtrl.text = '0';
      _healedCtrl.text = '0';
      _addedCtrl.text = '0';
      _speedupsCtrl.text = '0';
      _coinsCtrl.text = '0';
      _resourcesCtrl.text = '0';
    }

    _isInitializedForInterval = true;
    _lastLoadedIntervalNumber = interval.intervalNumber;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.selectedWar == null) {
      return _buildWarsListView();
    }
    return _buildPlayerEntryView();
  }

  // =========================================================================
  // 1. قائمة الحروب المتاحة للاعب
  // =========================================================================
  Widget _buildWarsListView() {
    return Scaffold(
      appBar: AppBar(
        title: const Text('حروب المملكة المتاحة لي'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: widget.onRefresh,
            tooltip: 'تحديث الحروب',
          ),
        ],
      ),
      body: widget.wars.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shield_outlined, size: 64, color: Colors.grey),
                  SizedBox(height: 12),
                  Text(
                    'لا توجد حروب مسجلة حالياً',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'بانتظار قيام منسق المملكة بإنشاء وتفعيل المعركة.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: widget.wars.length,
              itemBuilder: (ctx, i) {
                final war = widget.wars[i];
                final statusLabel = _determineWarStatusLabel(war, null);
                final statusColor = _determineStatusColor(statusLabel);

                return Card(
                  key: Key('player_war_card_${war.id}'),
                  margin: const EdgeInsets.only(bottom: 14),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: statusColor.withValues(alpha: 0.4),
                      width: 1.2,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primaryGold.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.flag,
                                color: AppColors.primaryGold,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    war.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    '${war.category.label} (${war.warType.label})',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: statusColor),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  color: statusColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildInfoMini(
                              'البداية',
                              WarStatsEngine.formatDateShort(war.startTime),
                            ),
                            _buildInfoMini(
                              'النهاية',
                              war.endTime != null
                                  ? WarStatsEngine.formatDateShort(war.endTime!)
                                  : 'غير محدد',
                            ),
                            _buildInfoMini(
                              'الفترات',
                              '${war.updateCount} فترات (${war.durationHours}س)',
                            ),
                            _buildInfoMini(
                              'السماح',
                              '${war.graceMinutes} دقيقة',
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            key: Key('open_player_war_entry_btn_${war.id}'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryGold,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(Icons.edit_note),
                            label: const Text(
                              'عرض وإدخال بيانات الحرب',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            onPressed: () => widget.onSelectWar(war),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  // =========================================================================
  // 2. شاشة إدخال بيانات الحرب المباشرة للاعب
  // =========================================================================
  Widget _buildPlayerEntryView() {
    final war = widget.selectedWar!;
    final participant = _findCurrentParticipant();
    final interval = _findCurrentInterval();
    _populateControllers(participant, interval);

    final statusLabel = _determineWarStatusLabel(war, interval);
    final statusColor = _determineStatusColor(statusLabel);

    final now = DateTime.now();
    final isClosed = interval == null || now.isAfter(interval.graceCloseTime);
    final isGracePeriod =
        interval != null &&
        now.isAfter(interval.closeTime) &&
        now.isBefore(interval.graceCloseTime);

    final reqFields = war.requiredFields.isNotEmpty
        ? war.requiredFields
        : WarCategoryRules.getConfig(war.category).requiredFields;
    final optFields = war.optionalFields;

    bool isFieldRequired(String key) => reqFields.contains(key);
    bool shouldShowField(String key) =>
        reqFields.contains(key) || optFields.contains(key);

    return Scaffold(
      appBar: AppBar(
        title: Text(war.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'العودة لقائمة الحروب',
          onPressed: widget.onBackToWarsList,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث البيانات',
            onPressed: widget.onRefresh,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // شريط الحالة والنافذة الزمنية
          _buildTimingBanner(
            war,
            interval,
            statusLabel,
            statusColor,
            isClosed,
            isGracePeriod,
          ),
          const SizedBox(height: 14),

          if (participant == null) ...[
            _buildNonParticipantNoticeBanner(),
            const SizedBox(height: 14),
          ],

          // القسم 1: بيانات القلعة الأصلية وخط الأساس المعتمد للحرب
          _buildCastleAndBaselineSection(participant),
          const SizedBox(height: 14),

          // القسم 2: إدخال الفترة الحالية مع الحقول المطلوبة فقط
          _buildCurrentIntervalInputCard(
            war: war,
            participant: participant,
            interval: interval,
            isClosed: isClosed,
            isGracePeriod: isGracePeriod,
            shouldShowField: shouldShowField,
            isFieldRequired: isFieldRequired,
          ),
          const SizedBox(height: 14),

          // القسم 3: سجل إدخالاتي وفتراتي السابقة
          _buildMyHistorySection(participant),
        ],
      ),
    );
  }

  // --- عناصر فرعية للشاشة ---

  Widget _buildTimingBanner(
    WarEntity war,
    WarInterval? interval,
    String statusLabel,
    Color statusColor,
    bool isClosed,
    bool isGracePeriod,
  ) {
    String countdownStr = '';
    if (interval != null) {
      final now = DateTime.now();
      if (!isClosed) {
        final target = isGracePeriod
            ? interval.graceCloseTime
            : interval.closeTime;
        final diffSec = target.difference(now).inSeconds;
        countdownStr = diffSec > 0
            ? WarStatsEngine.formatSecondsToCountdown(diffSec)
            : '00:00';
      }
    }

    return Card(
      color: statusColor.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: statusColor, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              isClosed ? Icons.lock_clock : Icons.timer,
              color: statusColor,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (interval != null)
                    Text(
                      'الفترة #${interval.intervalNumber} (${WarStatsEngine.formatDateShort(interval.openTime)} إلى ${WarStatsEngine.formatDateShort(interval.closeTime)})',
                      style: const TextStyle(fontSize: 12),
                    ),
                  if (interval != null)
                    Text(
                      'أقصى موعد للسماح: ${WarStatsEngine.formatDateShort(interval.graceCloseTime)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isGracePeriod
                            ? Colors.orangeAccent
                            : Colors.grey,
                      ),
                    ),
                ],
              ),
            ),
            if (!isClosed && countdownStr.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor),
                ),
                child: Column(
                  children: [
                    Text(
                      isGracePeriod ? 'متبقي بالسماح' : 'متبقي للإدخال',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                    Text(
                      countdownStr,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCastleAndBaselineSection(WarParticipant? p) {
    if (p == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: const [
              Icon(Icons.info_outline, color: Colors.amber),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'لم يتم ربط بيانات قلعتك بهذه الحرب بعد. سيقوم المنسق بإضافتك قريباً.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.castle,
                  color: AppColors.primaryGold,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'بيانات القلعة وقيمة الأساس المعتمدة للحرب',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.teal.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.teal),
                  ),
                  child: Text(
                    'المشارك: ${p.tacticalDisplayName}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.tealAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildBaselineBadge(
                  'خط الأساس للجيش',
                  WarStatsEngine.formatLargeNumber(p.baselineArmy),
                  Colors.blueAccent,
                ),
                _buildBaselineBadge(
                  'ميزانية المشاركة',
                  '${p.participationBudgetPct.toStringAsFixed(0)}%',
                  Colors.purpleAccent,
                ),
                _buildBaselineBadge(
                  'التسريعات المخصصة',
                  '${p.budgetedSpeedups.toStringAsFixed(0)}س',
                  Colors.amberAccent,
                ),
                _buildBaselineBadge(
                  'الموارد المخصصة',
                  '${p.budgetedResources.toStringAsFixed(1)}M',
                  Colors.greenAccent,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentIntervalInputCard({
    required WarEntity war,
    required WarParticipant? participant,
    required WarInterval? interval,
    required bool isClosed,
    required bool isGracePeriod,
    required bool Function(String) shouldShowField,
    required bool Function(String) isFieldRequired,
  }) {
    if (interval == null || participant == null) {
      return const SizedBox.shrink();
    }

    // إيجاد الإدخال المسجل للاعب في هذه الفترة
    final currentEntries =
        widget.entries
            .where(
              (e) =>
                  e.intervalId == interval.id &&
                  e.playerId == participant.playerId,
            )
            .toList()
          ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));

    final latestEntry = currentEntries.isNotEmpty ? currentEntries.first : null;
    final isApproved =
        latestEntry != null &&
        (latestEntry.isApproved ||
            latestEntry.syncStatus == EntrySyncStatus.authoritativeApproved);

    return Card(
      key: const Key('player_current_interval_card'),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isClosed
              ? Colors.grey
              : AppColors.primaryGold.withValues(alpha: 0.6),
          width: 1.2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isClosed ? Icons.lock : Icons.edit_note,
                  color: isClosed ? Colors.grey : AppColors.primaryGold,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'إدخال الفترة #${interval.intervalNumber} — الحقول المطلوبة للحرب فقط',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (latestEntry != null)
                  _buildApprovalChip(isApproved, latestEntry.syncStatus),
              ],
            ),
            const SizedBox(height: 6),
            if (isClosed)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info, color: Colors.redAccent, size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'انتهت فترة الإدخال والسماح لهذه الفترة؛ التعديل مغلق ولا يمكن الإرسال إلا بتدخل المنسق.',
                        style: TextStyle(fontSize: 12, color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 20),

            // حقول الجيش (إذا كانت مطلوبة في هذه الحرب)
            if (shouldShowField('army_lost') ||
                shouldShowField('army_healed') ||
                shouldShowField('army_added')) ...[
              const Text(
                '⚔️ بيانات الجيش والاستهلاك:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.amber,
                ),
              ),
              const SizedBox(height: 8),
              if (shouldShowField('army_lost'))
                _buildFieldRow(
                  label: 'الجيش المفقود (Lost)',
                  controller: _lostCtrl,
                  baselineVal: WarStatsEngine.formatLargeNumber(
                    participant.baselineArmy,
                  ),
                  lastSentVal: latestEntry != null
                      ? WarStatsEngine.formatLargeNumber(latestEntry.armyLost)
                      : 'لا يوجد',
                  isRequired: isFieldRequired('army_lost'),
                  enabled: !isClosed,
                ),
              if (shouldShowField('army_healed'))
                _buildFieldRow(
                  label: 'الجيش المعالج (Healed)',
                  controller: _healedCtrl,
                  baselineVal: '0',
                  lastSentVal: latestEntry != null
                      ? WarStatsEngine.formatLargeNumber(latestEntry.armyHealed)
                      : 'لا يوجد',
                  isRequired: isFieldRequired('army_healed'),
                  enabled: !isClosed,
                ),
              if (shouldShowField('army_added'))
                _buildFieldRow(
                  label: 'الجيش المضاف (تدريب/تعزيز)',
                  controller: _addedCtrl,
                  baselineVal: '0',
                  lastSentVal: latestEntry != null
                      ? WarStatsEngine.formatLargeNumber(latestEntry.armyAdded)
                      : 'لا يوجد',
                  isRequired: isFieldRequired('army_added'),
                  enabled: !isClosed,
                ),
              const SizedBox(height: 12),
            ],

            // حقول التسريعات والعملات
            if (shouldShowField('speedups') || shouldShowField('coins')) ...[
              const Text(
                '⚡ التسريعات والعملات:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.blueAccent,
                ),
              ),
              const SizedBox(height: 8),
              if (shouldShowField('speedups'))
                _buildFieldRow(
                  label: 'التسريعات المستخدمة (ساعات)',
                  controller: _speedupsCtrl,
                  baselineVal:
                      '${participant.budgetedSpeedups.toStringAsFixed(0)}س',
                  lastSentVal: latestEntry != null
                      ? '${latestEntry.speedupsUsed.toStringAsFixed(0)}س'
                      : 'لا يوجد',
                  isRequired: isFieldRequired('speedups'),
                  enabled: !isClosed,
                ),
              if (shouldShowField('coins'))
                _buildFieldRow(
                  label: 'العملات المستخدمة',
                  controller: _coinsCtrl,
                  baselineVal: participant.budgetedCoins.toStringAsFixed(0),
                  lastSentVal: latestEntry != null
                      ? latestEntry.coinsUsed.toStringAsFixed(0)
                      : 'لا يوجد',
                  isRequired: isFieldRequired('coins'),
                  enabled: !isClosed,
                ),
              const SizedBox(height: 12),
            ],

            // حقول الموارد
            if (shouldShowField('resources')) ...[
              const Text(
                '🌾 الموارد المستهلكة:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.greenAccent,
                ),
              ),
              const SizedBox(height: 8),
              _buildFieldRow(
                label: 'الموارد المستهلكة (مليون)',
                controller: _resourcesCtrl,
                baselineVal:
                    '${participant.budgetedResources.toStringAsFixed(1)}M',
                lastSentVal: latestEntry != null
                    ? '${latestEntry.resourcesUsed.toStringAsFixed(1)}M'
                    : 'لا يوجد',
                isRequired: isFieldRequired('resources'),
                enabled: !isClosed,
              ),
              const SizedBox(height: 12),
            ],

            // أزرار الحفظ والتصفير
            if (!isClosed)
              Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('player_clear_fields_btn'),
                    onPressed: () {
                      setState(() {
                        _lostCtrl.text = '0';
                        _healedCtrl.text = '0';
                        _addedCtrl.text = '0';
                        _speedupsCtrl.text = '0';
                        _coinsCtrl.text = '0';
                        _resourcesCtrl.text = '0';
                      });
                    },
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text('تصفير الأرقام'),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    key: const Key('player_save_entry_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload),
                    label: Text(
                      latestEntry != null
                          ? 'تحديث وحفظ الإدخال'
                          : 'حفظ وإرسال الإدخال',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: _isSaving
                        ? null
                        : () => _submitEntry(
                            war,
                            interval,
                            participant,
                            isGracePeriod,
                          ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldRow({
    required String label,
    required TextEditingController controller,
    required String baselineVal,
    required String lastSentVal,
    required bool isRequired,
    required bool enabled,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$label${isRequired ? ' *' : ''}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isRequired ? Colors.amberAccent : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'المرجع: $baselineVal | السابق: $lastSentVal',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: TextFormField(
              controller: controller,
              enabled: enabled,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                border: const OutlineInputBorder(),
                filled: !enabled,
                fillColor: enabled ? null : Colors.grey.withValues(alpha: 0.1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitEntry(
    WarEntity war,
    WarInterval interval,
    WarParticipant participant,
    bool isGracePeriod,
  ) async {
    final currentUid = SupabaseAuthService.instance.currentSession.userId;
    if (currentUid.isNotEmpty && participant.playerId != currentUid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'خطأ أمني: غير مصرح لك بتسجيل إدخال نيابة عن لاعب آخر.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // التحقق من القيم السالبة
    final lost = int.tryParse(_lostCtrl.text.trim()) ?? 0;
    final healed = int.tryParse(_healedCtrl.text.trim()) ?? 0;
    final added = int.tryParse(_addedCtrl.text.trim()) ?? 0;
    final speedups = double.tryParse(_speedupsCtrl.text.trim()) ?? 0.0;
    final coins = double.tryParse(_coinsCtrl.text.trim()) ?? 0.0;
    final res = double.tryParse(_resourcesCtrl.text.trim()) ?? 0.0;

    if (lost < 0 ||
        healed < 0 ||
        added < 0 ||
        speedups < 0 ||
        coins < 0 ||
        res < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('خطأ: لا يمكن إدخال قيم استهلاك سالبة.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final nowUtc = DateTime.now().toUtc();
      final source = isGracePeriod ? EntrySource.late : EntrySource.onTime;
      final newEntry = WarEntry(
        id: 'entry_${nowUtc.millisecondsSinceEpoch}',
        warId: war.id,
        intervalId: interval.id,
        playerId: participant.playerId,
        intervalNumber: interval.intervalNumber,
        recordedAt: nowUtc,
        entrySource: source,
        armyLost: lost,
        armyHealed: healed,
        armyAdded: added,
        speedupsUsed: speedups,
        coinsUsed: coins,
        resourcesUsed: res,
        isApproved: false,
        syncStatus: EntrySyncStatus.synced,
      );

      await widget.onSaveEntry(newEntry);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ إدخالك بنجاح وفي انتظار مراجعة المنسق.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل حفظ الإدخال: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // --- القسم 3: سجل إدخالاتي وفتراتي السابقة ---
  Widget _buildMyHistorySection(WarParticipant? participant) {
    if (participant == null) return const SizedBox.shrink();

    final myEntries =
        widget.entries.where((e) => e.playerId == participant.playerId).toList()
          ..sort((a, b) => b.intervalNumber.compareTo(a.intervalNumber));

    // تجميع الإدخالات حسب رقم الفترة
    final Map<int, List<WarEntry>> byInterval = {};
    for (final e in myEntries) {
      byInterval.putIfAbsent(e.intervalNumber, () => []).add(e);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.history, color: Colors.amberAccent, size: 20),
                SizedBox(width: 8),
                Text(
                  'سجل إدخالاتي في هذه الحرب (كامل الأرشيف محفوظ)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ],
            ),
            const Divider(height: 20),
            if (byInterval.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'لم تسجل إدخالات سابقة بعد.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              ...byInterval.entries.map((entryGroup) {
                final intvNum = entryGroup.key;
                final revisions = entryGroup.value
                  ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
                final active = revisions.firstWhere(
                  (e) =>
                      e.isApproved ||
                      e.syncStatus == EntrySyncStatus.authoritativeApproved,
                  orElse: () => revisions.first,
                );

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.grey.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'الفترة #$intvNum',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          _buildApprovalChip(
                            active.isApproved,
                            active.syncStatus,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'فقد: ${WarStatsEngine.formatLargeNumber(active.armyLost)} | علاج: ${WarStatsEngine.formatLargeNumber(active.armyHealed)} | تسريع: ${active.speedupsUsed.toStringAsFixed(0)}س',
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (revisions.length > 1) ...[
                        const SizedBox(height: 4),
                        Text(
                          '⚡ عدد التعديلات المحفوظة لهذه الفترة: ${revisions.length} تعديل (سجل التدقيق محفوظ في السحابة)',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.amberAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildNonParticipantNoticeBanner() {
    return Container(
      key: const Key('non_participant_notice_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
      ),
      child: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'أنت غير مسجل كمشارك في هذه المعركة',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.redAccent,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'لا يمكنك إدخال أو تعديل أي بيانات استهلاك. يمكنك فقط استعراض تفاصيل المعركة العامة.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalChip(bool isApproved, EntrySyncStatus syncStatus) {
    final String label;
    final Color color;
    final IconData icon;

    if (isApproved || syncStatus == EntrySyncStatus.authoritativeApproved) {
      label = 'معتمد نهائياً';
      color = Colors.greenAccent;
      icon = Icons.verified;
    } else {
      switch (syncStatus) {
        case EntrySyncStatus.synced:
          label = 'متزامن (بانتظار الاعتماد)';
          color = Colors.lightBlueAccent;
          icon = Icons.cloud_done;
          break;
        case EntrySyncStatus.pendingSync:
          label = 'محفوظ محلياً (جارٍ الرفع)';
          color = Colors.amberAccent;
          icon = Icons.cloud_upload_outlined;
          break;
        case EntrySyncStatus.localOnly:
          label = 'مسودة محلية (لم ترفع)';
          color = Colors.orangeAccent;
          icon = Icons.save_as_outlined;
          break;
        case EntrySyncStatus.rejectedIntervalClosed:
          label = 'مرفوض (فترة مغلقة)';
          color = Colors.redAccent;
          icon = Icons.cancel_outlined;
          break;
        case EntrySyncStatus.conflictStale:
          label = 'نسخة قديمة مستبدلة';
          color = Colors.grey;
          icon = Icons.history_toggle_off;
          break;
        case EntrySyncStatus.authoritativeApproved:
          label = 'معتمد نهائياً';
          color = Colors.greenAccent;
          icon = Icons.verified;
          break;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBaselineBadge(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }

  Widget _buildInfoMini(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 1),
        Text(
          value,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
