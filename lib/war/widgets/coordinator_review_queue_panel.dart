import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../war_stats_engine.dart';

/// مرشحات قائمة مراجعة المنسق في مساحة العمل الميدانية
enum CoordinatorReviewFilter {
  all,
  pendingReview,
  needsCorrection,
  approved,
  rejected,
  notSubmitted,
}

/// مساحة عمل المنسق لمراجعة إدخالات اللاعبين ومتابعة حالة كل فترة ولاعب
/// تدعم التصفية حسب الحالة والفترة والبحث مع حماية الصلاحيات وعرض المقارنات
class CoordinatorReviewQueuePanel extends StatefulWidget {
  final WarEntity war;
  final List<WarInterval> intervals;
  final List<WarParticipant> participants;
  final List<WarEntry> entries;
  final AppRole currentRole;
  final bool canManageParticipants;
  final bool canReviewAndApprove;
  final bool canInputOnBehalf;
  final bool canManageIntervals;
  final Widget kpiBar;
  final Future<void> Function(WarEntry entry) onApproveEntry;
  final void Function(WarEntry entry, WarParticipant participant) onRejectEntry;
  final void Function(WarInterval interval, WarParticipant participant)
  onEditOrInputEntry;
  final void Function(
    WarInterval interval,
    WarParticipant participant,
    List<WarEntry> history,
  )
  onShowHistory;
  final Future<void> Function(WarInterval interval)? onCloseInterval;
  final String Function(DateTime time) formatTime;

  const CoordinatorReviewQueuePanel({
    super.key,
    required this.war,
    required this.intervals,
    required this.participants,
    required this.entries,
    required this.currentRole,
    required this.canManageParticipants,
    required this.canReviewAndApprove,
    required this.canInputOnBehalf,
    required this.canManageIntervals,
    required this.kpiBar,
    required this.onApproveEntry,
    required this.onRejectEntry,
    required this.onEditOrInputEntry,
    required this.onShowHistory,
    required this.formatTime,
    this.onCloseInterval,
  });

  @override
  State<CoordinatorReviewQueuePanel> createState() =>
      _CoordinatorReviewQueuePanelState();
}

class _CoordinatorReviewQueuePanelState
    extends State<CoordinatorReviewQueuePanel> {
  CoordinatorReviewFilter _filter = CoordinatorReviewFilter.all;
  String? _selectedIntervalId; // null => جميع الفترات
  String _searchQuery = '';
  final Set<String> _busyEntryIds = {};

  bool get _isWarLocked =>
      widget.war.isSettled || widget.war.status == WarStatus.archived;

  @override
  Widget build(BuildContext context) {
    final visibleIntervals = _selectedIntervalId == null
        ? widget.intervals
        : widget.intervals.where((i) => i.id == _selectedIntervalId).toList();

    final summary = _computeQueueCounts(visibleIntervals);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        widget.kpiBar,
        const SizedBox(height: 12),
        _buildFilterControlsCard(summary),
        const SizedBox(height: 12),
        if (widget.participants.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'يرجى إضافة مشاركين أولاً لعرض قائمة المراجعة والإدخالات.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            ),
          )
        else
          ...visibleIntervals.map(
            (interval) => _buildIntervalSection(context, interval),
          ),
      ],
    );
  }

  _QueueSummary _computeQueueCounts(List<WarInterval> intervals) {
    int pending = 0;
    int needsCorrection = 0;
    int approved = 0;
    int rejected = 0;
    int missing = 0;

    for (final interval in intervals) {
      for (final p in widget.participants) {
        final explicit = _findExplicitEntry(interval.id, p.playerId);
        if (explicit == null) {
          missing++;
        } else if (explicit.isApproved ||
            explicit.reviewStatus == EntryReviewStatus.approved) {
          approved++;
        } else if (explicit.reviewStatus == EntryReviewStatus.needsCorrection) {
          needsCorrection++;
        } else if (explicit.reviewStatus == EntryReviewStatus.rejected ||
            explicit.syncStatus == EntrySyncStatus.rejectedIntervalClosed) {
          rejected++;
        } else {
          pending++;
        }
      }
    }

    return _QueueSummary(
      pending: pending,
      needsCorrection: needsCorrection,
      approved: approved,
      rejected: rejected,
      missing: missing,
    );
  }

  Widget _buildFilterControlsCard(_QueueSummary summary) {
    return Card(
      key: const Key('coordinator_review_queue_filters'),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.fact_check_outlined,
                  color: AppColors.primaryGold,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'مساحة مراجعة الإدخالات ومتابعة اللاعبين',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                if (widget.intervals.length > 1)
                  DropdownButton<String?>(
                    key: const Key('coordinator_interval_filter_dropdown'),
                    value: _selectedIntervalId,
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('كل الفترات'),
                      ),
                      ...widget.intervals.map(
                        (i) => DropdownMenuItem<String?>(
                          value: i.id,
                          child: Text('الفترة #${i.intervalNumber}'),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _selectedIntervalId = v),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('coordinator_review_search_input'),
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                hintText: 'بحث باسم اللاعب أو المعرّف...',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) =>
                  setState(() => _searchQuery = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildFilterChip(
                  CoordinatorReviewFilter.all,
                  'الكل (${summary.total})',
                  Colors.blueGrey,
                ),
                _buildFilterChip(
                  CoordinatorReviewFilter.pendingReview,
                  'بانتظار المراجعة (${summary.pending})',
                  AppColors.statusWarning,
                ),
                _buildFilterChip(
                  CoordinatorReviewFilter.needsCorrection,
                  'يحتاج تصحيح (${summary.needsCorrection})',
                  Colors.deepOrangeAccent,
                ),
                _buildFilterChip(
                  CoordinatorReviewFilter.approved,
                  'مقبول (${summary.approved})',
                  Colors.green,
                ),
                _buildFilterChip(
                  CoordinatorReviewFilter.rejected,
                  'مرفوض (${summary.rejected})',
                  Colors.redAccent,
                ),
                _buildFilterChip(
                  CoordinatorReviewFilter.notSubmitted,
                  'لم يُرسل (${summary.missing})',
                  Colors.grey,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    CoordinatorReviewFilter filter,
    String label,
    Color color,
  ) {
    final selected = _filter == filter;
    return ChoiceChip(
      key: Key('review_filter_${filter.name}'),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: selected,
      selectedColor: color.withValues(alpha: 0.25),
      onSelected: (_) => setState(() => _filter = filter),
    );
  }

  WarEntry? _findExplicitEntry(String intervalId, String playerId) {
    final playerEntries = _entriesFor(intervalId, playerId);
    if (playerEntries.isEmpty) return null;
    for (final e in playerEntries) {
      if (e.isApproved || e.reviewStatus == EntryReviewStatus.approved) {
        return e;
      }
    }
    return playerEntries.first;
  }

  List<WarEntry> _entriesFor(String intervalId, String playerId) {
    final list = widget.entries
        .where((e) => e.intervalId == intervalId && e.playerId == playerId)
        .toList();
    list.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return list;
  }

  bool _matchesFilter(WarEntry? explicit) {
    switch (_filter) {
      case CoordinatorReviewFilter.all:
        return true;
      case CoordinatorReviewFilter.notSubmitted:
        return explicit == null;
      case CoordinatorReviewFilter.approved:
        return explicit != null &&
            (explicit.isApproved ||
                explicit.reviewStatus == EntryReviewStatus.approved);
      case CoordinatorReviewFilter.needsCorrection:
        return explicit != null &&
            explicit.reviewStatus == EntryReviewStatus.needsCorrection;
      case CoordinatorReviewFilter.rejected:
        return explicit != null &&
            (explicit.reviewStatus == EntryReviewStatus.rejected ||
                explicit.syncStatus == EntrySyncStatus.rejectedIntervalClosed);
      case CoordinatorReviewFilter.pendingReview:
        return explicit != null &&
            !explicit.isApproved &&
            explicit.reviewStatus != EntryReviewStatus.approved &&
            explicit.reviewStatus != EntryReviewStatus.needsCorrection &&
            explicit.reviewStatus != EntryReviewStatus.rejected &&
            explicit.syncStatus != EntrySyncStatus.rejectedIntervalClosed;
    }
  }

  Widget _buildIntervalSection(BuildContext context, WarInterval interval) {
    final intervalStatus = interval.getStatus(isWarSettled: _isWarLocked);
    final filteredParticipants = widget.participants.where((p) {
      if (_searchQuery.isNotEmpty) {
        final hay =
            '${p.playerName} ${p.playerId} ${p.authorizedDisplayName} ${p.tacticalDisplayName}'
                .toLowerCase();
        if (!hay.contains(_searchQuery)) return false;
      }
      final explicit = _findExplicitEntry(interval.id, p.playerId);
      return _matchesFilter(explicit);
    }).toList();

    if (filteredParticipants.isEmpty &&
        (_filter != CoordinatorReviewFilter.all || _searchQuery.isNotEmpty)) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded:
            interval.intervalNumber == 1 || _selectedIntervalId != null,
        title: Row(
          children: [
            Expanded(
              child: Text(
                'الفترة #${interval.intervalNumber} (${widget.formatTime(interval.openTime)} → ${widget.formatTime(interval.closeTime)})',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            _buildIntervalBadge(intervalStatus),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'السماح حتى: ${widget.formatTime(interval.graceCloseTime)}',
                style: const TextStyle(fontSize: 11),
              ),
              if (widget.canManageIntervals &&
                  !_isWarLocked &&
                  intervalStatus != IntervalStatus.closed &&
                  intervalStatus != IntervalStatus.settled &&
                  widget.onCloseInterval != null)
                TextButton.icon(
                  key: Key('close_interval_btn_${interval.id}'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.redAccent,
                  ),
                  icon: const Icon(Icons.lock_outline, size: 14),
                  label: const Text(
                    'إغلاق الفترة الآن',
                    style: TextStyle(fontSize: 11),
                  ),
                  onPressed: () => widget.onCloseInterval!(interval),
                ),
            ],
          ),
        ),
        children: [
          if (filteredParticipants.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'لا توجد نتائج مطابقة لهذا المرشح.',
                style: TextStyle(color: Colors.grey),
              ),
            )
          else
            ...filteredParticipants.map(
              (p) => _buildParticipantEntryTile(context, interval, p),
            ),
        ],
      ),
    );
  }

  Widget _buildIntervalBadge(IntervalStatus status) {
    final Color color;
    switch (status) {
      case IntervalStatus.scheduled:
        color = Colors.blueGrey;
        break;
      case IntervalStatus.active:
        color = Colors.green;
        break;
      case IntervalStatus.gracePeriod:
        color = Colors.orange;
        break;
      case IntervalStatus.closed:
        color = Colors.redAccent;
        break;
      case IntervalStatus.settled:
        color = Colors.teal;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildParticipantEntryTile(
    BuildContext context,
    WarInterval interval,
    WarParticipant p,
  ) {
    final playerEntries = _entriesFor(interval.id, p.playerId);
    final explicitEntry = _findExplicitEntry(interval.id, p.playerId);

    final priorEntries =
        widget.entries
            .where(
              (e) =>
                  e.playerId == p.playerId &&
                  e.intervalNumber < interval.intervalNumber,
            )
            .toList()
          ..sort((a, b) {
            final cmp = b.intervalNumber.compareTo(a.intervalNumber);
            if (cmp != 0) return cmp;
            return b.recordedAt.compareTo(a.recordedAt);
          });
    final previousValid = priorEntries.isNotEmpty ? priorEntries.first : null;

    final resolved = WarStatsEngine.resolveEntryCarryForward(
      warId: widget.war.id,
      intervalId: interval.id,
      intervalNumber: interval.intervalNumber,
      playerId: p.playerId,
      currentEntry: explicitEntry,
      previousValidEntry: previousValid,
    );

    final hasData = resolved.entrySource != EntrySource.noData;
    final projectedNetArmy = math.max(
      0,
      p.baselineArmy -
          resolved.armyLost +
          resolved.armyHealed +
          resolved.armyAdded,
    );

    final displayName =
        (widget.canManageParticipants ||
            widget.currentRole == AppRole.owner ||
            widget.currentRole == AppRole.kingdomOwner)
        ? p.authorizedDisplayName
        : p.tacticalDisplayName;

    final isApproved =
        explicitEntry != null &&
        (explicitEntry.isApproved ||
            explicitEntry.reviewStatus == EntryReviewStatus.approved);
    final isBusy =
        explicitEntry != null && _busyEntryIds.contains(explicitEntry.id);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    if (explicitEntry != null)
                      _buildReviewStatusBadge(explicitEntry.reviewStatus)
                    else
                      _buildMissingBadge(),
                    if (explicitEntry != null && explicitEntry.enteredOnBehalf)
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('بالنيابة', style: TextStyle(fontSize: 10)),
                      ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (explicitEntry != null && !_isWarLocked) ...[
                    if (isApproved)
                      const Tooltip(
                        message: 'معتمد رسمياً من المنسق',
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(
                            Icons.verified,
                            size: 20,
                            color: Colors.greenAccent,
                          ),
                        ),
                      )
                    else if (widget.canReviewAndApprove)
                      IconButton(
                        key: Key('approve_entry_${explicitEntry.id}'),
                        icon: isBusy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.check_circle_outline,
                                color: Colors.greenAccent,
                              ),
                        tooltip: 'مراجعة واعتماد السجل رسمياً',
                        onPressed: isBusy
                            ? null
                            : () async {
                                setState(
                                  () => _busyEntryIds.add(explicitEntry.id),
                                );
                                try {
                                  await widget.onApproveEntry(explicitEntry);
                                } finally {
                                  if (mounted) {
                                    setState(
                                      () => _busyEntryIds.remove(
                                        explicitEntry.id,
                                      ),
                                    );
                                  }
                                }
                              },
                      ),
                    if (widget.canReviewAndApprove)
                      IconButton(
                        key: Key('reject_entry_${explicitEntry.id}'),
                        icon: const Icon(
                          Icons.cancel_outlined,
                          color: Colors.redAccent,
                        ),
                        tooltip: 'رفض أو طلب تصحيح الإدخال',
                        onPressed: () => widget.onRejectEntry(explicitEntry, p),
                      ),
                  ],
                  if (playerEntries.length > 1)
                    IconButton(
                      icon: const Icon(
                        Icons.history,
                        color: AppColors.statusWarning,
                      ),
                      tooltip:
                          'سجل التعديلات (${playerEntries.length} إدخالات)',
                      onPressed: () =>
                          widget.onShowHistory(interval, p, playerEntries),
                    ),
                  if (widget.canInputOnBehalf && !_isWarLocked)
                    IconButton(
                      icon: Icon(
                        explicitEntry != null ? Icons.edit : Icons.add_circle,
                        color: AppColors.primaryGold,
                      ),
                      tooltip: explicitEntry != null
                          ? 'تعديل / إدخال بالنيابة'
                          : 'إدخال بيانات بالنيابة',
                      onPressed: () => widget.onEditOrInputEntry(interval, p),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (hasData)
            Text(
              'فقد: ${WarStatsEngine.formatLargeNumber(resolved.armyLost)} | علاج: ${WarStatsEngine.formatLargeNumber(resolved.armyHealed)} | مضاف: ${WarStatsEngine.formatLargeNumber(resolved.armyAdded)} | تسريع: ${resolved.speedupsUsed}س • الصافي المتوقع: ${WarStatsEngine.formatLargeNumber(projectedNetArmy)}'
              '${resolved.entrySource == EntrySource.inherited ? ' [موروثة من #${previousValid?.intervalNumber ?? ''}]' : ''}',
              style: const TextStyle(fontSize: 12),
            )
          else
            Text(
              'لم يُرسل اللاعب بياناته لهذه الفترة بعد (الأساس: ${WarStatsEngine.formatLargeNumber(p.baselineArmy)})',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          if (previousValid != null && explicitEntry != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'مقارنة مع الفترة #${previousValid.intervalNumber}: الفقد السابق ${WarStatsEngine.formatLargeNumber(previousValid.armyLost)} ← الحالي ${WarStatsEngine.formatLargeNumber(explicitEntry.armyLost)}',
                style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
              ),
            ),
          if (explicitEntry != null &&
              (explicitEntry.rejectionReason ?? explicitEntry.overrideReason) !=
                  null &&
              (explicitEntry.rejectionReason ?? explicitEntry.overrideReason)!
                  .trim()
                  .isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                'ملاحظة المراجعة: ${explicitEntry.rejectionReason ?? explicitEntry.overrideReason}',
                style: const TextStyle(fontSize: 11, color: Colors.redAccent),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReviewStatusBadge(EntryReviewStatus status) {
    final Color color;
    switch (status) {
      case EntryReviewStatus.draft:
        color = Colors.grey;
        break;
      case EntryReviewStatus.submitted:
      case EntryReviewStatus.pendingReview:
        color = AppColors.statusWarning;
        break;
      case EntryReviewStatus.approved:
        color = Colors.green;
        break;
      case EntryReviewStatus.rejected:
        color = Colors.redAccent;
        break;
      case EntryReviewStatus.needsCorrection:
        color = Colors.deepOrangeAccent;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildMissingBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.4)),
      ),
      child: const Text(
        'لم يُرسل',
        style: TextStyle(fontSize: 10, color: Colors.grey),
      ),
    );
  }
}

class _QueueSummary {
  final int pending;
  final int needsCorrection;
  final int approved;
  final int rejected;
  final int missing;

  const _QueueSummary({
    required this.pending,
    required this.needsCorrection,
    required this.approved,
    required this.rejected,
    required this.missing,
  });

  int get total => pending + needsCorrection + approved + rejected + missing;
}
