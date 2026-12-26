part of '../war_management_screen.dart';

extension _WarParticipantsAndEntriesPart on _WarManagementScreenState {
  Widget _buildParticipantsTab() {
    if (_selectedWar == null) {
      return const Center(
        child: Text('يرجى اختيار أو إنشاء حرب لعرض المشاركين'),
      );
    }
    if (_participants.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.person_off, size: 64, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('لا يوجد مشاركون مسجلون في هذه الحرب حتى الآن'),
            const SizedBox(height: 12),
            if (_canManageParticipants) ...[
              ElevatedButton(
                key: const Key('add_first_participant_btn'),
                onPressed: _showAddParticipantDialog,
                child: const Text('إضافة مشارك وتثبيت لقطة الميزانية'),
              ),
            ] else
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'إضافة المشاركين مقتصرة على منسق الحرب ومساعد إدارة المشاركين المفوض. يمكنك التبديل إلى دور المنسق من الشاشة الرئيسية للاختبار.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _participants.length,
      itemBuilder: (ctx, i) {
        final p = _participants[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: p.isExternal
                  ? Colors.orange
                  : AppColors.primaryGold,
              child: Text(
                p.tacticalDisplayName.isNotEmpty
                    ? p.tacticalDisplayName[0]
                    : 'P',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    (_canManageParticipants ||
                            _currentRole == AppRole.owner ||
                            _currentRole == AppRole.kingdomOwner)
                        ? p.authorizedDisplayName
                        : p.tacticalDisplayName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (p.hasCustomAlias) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'اسم تكتيكي',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.purpleAccent,
                      ),
                    ),
                  ),
                ],
                if (p.isExternal) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'حليف خارجي',
                      style: TextStyle(fontSize: 10, color: Colors.orange),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Text(
              (_canManageParticipants ||
                      _currentRole == AppRole.owner ||
                      _currentRole == AppRole.kingdomOwner)
                  ? 'UID: ${p.playerId} • مشارك معتمد'
                  : 'مشارك معتمد',
            ),
            trailing: const Icon(Icons.chevron_left),
          ),
        );
      },
    );
  }

  Widget _buildCoordinatorKpiBar() {
    final war = _selectedWar;
    if (war == null) return const SizedBox.shrink();

    final now = DateTime.now();
    WarInterval? activeIntv;
    for (final itv in _intervals) {
      if (now.isBefore(itv.graceCloseTime)) {
        activeIntv = itv;
        break;
      }
    }
    activeIntv ??= _intervals.isNotEmpty ? _intervals.last : null;

    final int activeNumber = activeIntv?.intervalNumber ?? 1;
    final int totalParticipants = _participants.length;

    // الإدخالات في هذه الفترة
    final activeEntries = _entries
        .where((e) => e.intervalNumber == activeNumber)
        .toList();
    final Set<String> submittedPlayerIds = activeEntries
        .map((e) => e.playerId)
        .toSet();
    final int submittedCount = submittedPlayerIds.length;
    final int pendingReviewCount = activeEntries
        .where(
          (e) =>
              !e.isApproved &&
              e.syncStatus != EntrySyncStatus.authoritativeApproved &&
              e.syncStatus != EntrySyncStatus.rejectedIntervalClosed,
        )
        .length;
    final int missingCount = totalParticipants > submittedCount
        ? totalParticipants - submittedCount
        : 0;

    String countdown = '00:00';
    if (activeIntv != null) {
      final diff = activeIntv.closeTime.difference(now).inSeconds;
      if (diff > 0) {
        countdown = WarStatsEngine.formatSecondsToCountdown(diff);
      } else {
        final graceDiff = activeIntv.graceCloseTime.difference(now).inSeconds;
        countdown = graceDiff > 0
            ? 'سماح: ${WarStatsEngine.formatSecondsToCountdown(graceDiff)}'
            : 'مغلق';
      }
    }

    return Card(
      key: const Key('coordinator_kpi_summary_bar'),
      elevation: 2,
      color: Colors.blueGrey.withValues(alpha: 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.primaryGold, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.dashboard_customize,
                  color: AppColors.primaryGold,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لوحة متابعة الحرب — الفترة #$activeNumber (${activeIntv != null ? _formatTime(activeIntv.openTime) : ''} إلى ${activeIntv != null ? _formatTime(activeIntv.closeTime) : ''})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber),
                  ),
                  child: Text(
                    'المتبقي: $countdown',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.amberAccent,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceAround,
              children: [
                _buildKpiItem(
                  'إجمالي المشاركين',
                  totalParticipants.toString(),
                  Colors.white,
                ),
                _buildKpiItem(
                  'أرسلوا إدخالاتهم',
                  '$submittedCount / $totalParticipants',
                  Colors.greenAccent,
                ),
                _buildKpiItem(
                  'بانتظار المراجعة',
                  pendingReviewCount.toString(),
                  Colors.orangeAccent,
                ),
                _buildKpiItem(
                  'ناقص أو متأخر',
                  missingCount.toString(),
                  missingCount > 0 ? Colors.redAccent : Colors.grey,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiItem(String title, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(title, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }

  // 3. Entries Grid Tab
  Widget _buildEntriesGridTab() {
    if (_selectedWar == null) {
      return const Center(
        child: Text('يرجى اختيار أو إنشاء حرب لعرض الفترات الزمنية'),
      );
    }
    if (_intervals.isEmpty) {
      return Center(
        child: ElevatedButton(
          onPressed: () async {
            if (_selectedWar != null) {
              await _repository.generateDefaultIntervals(_selectedWar!);
              await _loadWarDetails(_selectedWar!.id);
            }
          },
          child: const Text('توليد فترات الإدخال للحرب'),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _buildCoordinatorKpiBar(),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'الفترات الزمنية المعتمدة (${_intervals.length} فترات):',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Wrap(
              spacing: 6,
              children: [
                _buildLegendBadge(EntrySource.onTime, Colors.green),
                _buildLegendBadge(EntrySource.late, Colors.orange),
                _buildLegendBadge(EntrySource.inherited, Colors.blue),
                _buildLegendBadge(
                  EntrySource.coordinatorOverride,
                  Colors.purple,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        _buildEntriesSearchAndFilterBar(),
        const SizedBox(height: 10),
        ..._intervals.map((interval) {
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              initiallyExpanded: interval.intervalNumber == 1,
              title: Text(
                'الفترة #${interval.intervalNumber} (${_formatTime(interval.openTime)} إلى ${_formatTime(interval.closeTime)})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'نافذة السماح حتى: ${_formatTime(interval.graceCloseTime)}',
              ),
              children: [
                if (_participants.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'يرجى إضافة مشاركين أولاً لتسجيل إدخالات هذه الفترة',
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 768) {
                        return _buildDesktopEntriesGrid(interval);
                      }
                      return _buildMobilePriorityCards(interval);
                    },
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  ({
    WarParticipant participant,
    WarEntry? explicitEntry,
    List<WarEntry> playerEntries,
    WarEntry? previousValid,
    WarEntry resolved,
  })
  _resolveSlotForParticipant(WarInterval interval, WarParticipant p) {
    final playerEntries =
        _entries
            .where(
              (e) => e.intervalId == interval.id && e.playerId == p.playerId,
            )
            .toList()
          ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));

    final explicitEntry = playerEntries.cast<WarEntry?>().firstWhere(
      (e) =>
          e != null &&
          (e.isApproved ||
              e.syncStatus == EntrySyncStatus.authoritativeApproved),
      orElse: () => playerEntries.isNotEmpty ? playerEntries.first : null,
    );

    final priorEntries =
        _entries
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
      warId: _selectedWar!.id,
      intervalId: interval.id,
      intervalNumber: interval.intervalNumber,
      playerId: p.playerId,
      currentEntry: explicitEntry,
      previousValidEntry: previousValid,
    );

    return (
      participant: p,
      explicitEntry: explicitEntry,
      playerEntries: playerEntries,
      previousValid: previousValid,
      resolved: resolved,
    );
  }

  Widget _buildEntriesSearchAndFilterBar() {
    const filters = <({String key, String label})>[
      (key: 'all', label: 'الكل'),
      (key: 'noData', label: 'غير مدخل'),
      (key: 'pending', label: 'معلق للمراجعة'),
      (key: 'approved', label: 'معتمد'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('war_entries_search_field'),
          onChanged: (v) => _rebuild(() => _entrySearchQuery = v.trim()),
          decoration: const InputDecoration(
            hintText: 'بحث باسم اللاعب أو المعرف...',
            prefixIcon: Icon(Icons.search, size: 18),
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: filters.map((f) {
              final selected = _entryStatusFilter == f.key;
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  key: Key('war_entry_filter_${f.key}'),
                  label: Text(f.label, style: const TextStyle(fontSize: 11)),
                  selected: selected,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      _rebuild(() => _entryStatusFilter = f.key),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  List<
    ({
      WarParticipant participant,
      WarEntry? explicitEntry,
      List<WarEntry> playerEntries,
      WarEntry? previousValid,
      WarEntry resolved,
    })
  >
  _filteredSlotsForInterval(WarInterval interval) {
    final all = _participants
        .map((p) => _resolveSlotForParticipant(interval, p))
        .toList();
    final q = _entrySearchQuery.toLowerCase();
    return all.where((s) {
      if (q.isNotEmpty) {
        final nameMatch =
            s.participant.authorizedDisplayName.toLowerCase().contains(q) ||
            s.participant.tacticalDisplayName.toLowerCase().contains(q) ||
            s.participant.playerId.toLowerCase().contains(q);
        if (!nameMatch) return false;
      }
      switch (_entryStatusFilter) {
        case 'noData':
          return s.resolved.entrySource == EntrySource.noData;
        case 'pending':
          return s.explicitEntry != null &&
              !(s.explicitEntry!.isApproved ||
                  s.explicitEntry!.syncStatus ==
                      EntrySyncStatus.authoritativeApproved);
        case 'approved':
          return s.explicitEntry != null &&
              (s.explicitEntry!.isApproved ||
                  s.explicitEntry!.syncStatus ==
                      EntrySyncStatus.authoritativeApproved);
        default:
          return true;
      }
    }).toList();
  }

  /// واجهة المنسق للكمبيوتر (>= 768px): عمود اللاعب مثبت أفقياً + جدول مقارنات متعدد الأعمدة + إجماليات
  Widget _buildDesktopEntriesGrid(WarInterval interval) {
    final slots = _filteredSlotsForInterval(interval);

    int sumLost = 0;
    int sumHealed = 0;
    int sumAdded = 0;
    double sumSpeedups = 0;
    double sumCoins = 0;
    double sumResources = 0;
    for (final s in slots) {
      if (s.resolved.entrySource != EntrySource.noData) {
        sumLost += s.resolved.armyLost;
        sumHealed += s.resolved.armyHealed;
        sumAdded += s.resolved.armyAdded;
        sumSpeedups += s.resolved.speedupsUsed;
        sumCoins += s.resolved.coinsUsed;
        sumResources += s.resolved.resourcesUsed;
      }
    }

    const numStyle = TextStyle(
      fontSize: 13,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    if (slots.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('لا توجد نتائج مطابقة للبحث أو الفلتر.'),
      );
    }

    return Row(
      key: Key('coordinator_desktop_entries_grid_${interval.intervalNumber}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // عمود اللاعب مثبت أفقياً (Sticky Player Column)
        DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 44,
          dataRowMaxHeight: 54,
          columnSpacing: 12,
          columns: const [DataColumn(label: Text('اللاعب'))],
          rows: [
            ...slots.map((s) {
              final p = s.participant;
              final name = (_canManageParticipants ||
                      _currentRole == AppRole.owner ||
                      _currentRole == AppRole.kingdomOwner)
                  ? p.authorizedDisplayName
                  : p.tacticalDisplayName;
              return DataRow(
                cells: [
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              );
            }),
            DataRow(
              color: WidgetStatePropertyAll(
                AppColors.lightPrimary.withValues(alpha: 0.06),
              ),
              cells: const [
                DataCell(
                  Text(
                    'إجمالي المملكة',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
        const VerticalDivider(width: 1, thickness: 1),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 40,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 54,
              columnSpacing: 18,
              columns: const [
                DataColumn(label: Text('الحالة')),
                DataColumn(label: Text('فقد'), numeric: true),
                DataColumn(label: Text('علاج'), numeric: true),
                DataColumn(label: Text('مضاف'), numeric: true),
                DataColumn(label: Text('تسريع (س)'), numeric: true),
                DataColumn(label: Text('عملات'), numeric: true),
                DataColumn(label: Text('موارد'), numeric: true),
                DataColumn(label: Text('إجراءات')),
              ],
              rows: [
                ...slots.map((s) {
                  final p = s.participant;
                  final r = s.resolved;
                  final hasData = r.entrySource != EntrySource.noData;

                  return DataRow(
                    cells: [
                      DataCell(_buildEntrySourceChip(r.entrySource)),
                      DataCell(
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            hasData ? '${r.armyLost}' : '—',
                            style: numStyle,
                          ),
                        ),
                      ),
                      DataCell(
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            hasData ? '${r.armyHealed}' : '—',
                            style: numStyle,
                          ),
                        ),
                      ),
                      DataCell(
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            hasData ? '${r.armyAdded}' : '—',
                            style: numStyle,
                          ),
                        ),
                      ),
                      DataCell(
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            hasData ? r.speedupsUsed.toStringAsFixed(1) : '—',
                            style: numStyle,
                          ),
                        ),
                      ),
                      DataCell(
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            hasData ? r.coinsUsed.toStringAsFixed(0) : '—',
                            style: numStyle,
                          ),
                        ),
                      ),
                      DataCell(
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            hasData ? r.resourcesUsed.toStringAsFixed(1) : '—',
                            style: numStyle,
                          ),
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (s.explicitEntry != null &&
                                !(s.explicitEntry!.isApproved ||
                                    s.explicitEntry!.syncStatus ==
                                        EntrySyncStatus
                                            .authoritativeApproved) &&
                                _canReviewAndApprove)
                              IconButton(
                                key: Key('approve_entry_${s.explicitEntry!.id}'),
                                icon: const Icon(
                                  Icons.check_circle_outline,
                                  color: AppColors.lightPrimary,
                                  size: 20,
                                ),
                                tooltip: 'اعتماد',
                                onPressed: () =>
                                    _approveSlotEntry(s.explicitEntry!, p),
                              ),
                            if (s.explicitEntry != null)
                              IconButton(
                                key: Key('reject_entry_${s.explicitEntry!.id}'),
                                icon: const Icon(
                                  Icons.cancel_outlined,
                                  color: AppColors.statusDanger,
                                  size: 20,
                                ),
                                tooltip: 'رفض',
                                onPressed: () =>
                                    _showRejectEntryDialog(s.explicitEntry!, p),
                              ),
                            IconButton(
                              icon: Icon(
                                s.explicitEntry != null
                                    ? Icons.edit
                                    : Icons.add_circle_outline,
                                color: AppColors.lightPrimary,
                                size: 20,
                              ),
                              tooltip: s.explicitEntry != null
                                  ? 'تعديل الإدخال'
                                  : 'إدخال بالنيابة',
                              onPressed: () => _showAddEntryDialog(interval, p),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
                DataRow(
                  color: WidgetStatePropertyAll(
                    AppColors.lightPrimary.withValues(alpha: 0.06),
                  ),
                  cells: [
                    const DataCell(Text('مجمع')),
                    DataCell(
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '$sumLost',
                          style: numStyle.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    DataCell(
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '$sumHealed',
                          style: numStyle.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    DataCell(
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '$sumAdded',
                          style: numStyle.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    DataCell(
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          sumSpeedups.toStringAsFixed(1),
                          style: numStyle.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    DataCell(
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          sumCoins.toStringAsFixed(0),
                          style: numStyle.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    DataCell(
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          sumResources.toStringAsFixed(1),
                          style: numStyle.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const DataCell(SizedBox.shrink()),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// واجهة المنسق للهاتف (< 768px): بطاقات أولوية (غير المدخل والمعلق أولاً) + BottomSheet للتفاصيل
  Widget _buildMobilePriorityCards(WarInterval interval) {
    final slots = _filteredSlotsForInterval(interval);
    if (slots.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('لا توجد نتائج مطابقة للبحث أو الفلتر.'),
      );
    }

    // ترتيب الأولوية: غير مدخل (0) -> بانتظار المراجعة (1) -> موروث/معتمد (2)
    int priorityWeight(
      ({
        WarParticipant participant,
        WarEntry? explicitEntry,
        List<WarEntry> playerEntries,
        WarEntry? previousValid,
        WarEntry resolved,
      }) s,
    ) {
      if (s.resolved.entrySource == EntrySource.noData) return 0;
      if (s.explicitEntry != null &&
          !(s.explicitEntry!.isApproved ||
              s.explicitEntry!.syncStatus ==
                  EntrySyncStatus.authoritativeApproved)) {
        return 1;
      }
      return 2;
    }

    slots.sort((a, b) => priorityWeight(a).compareTo(priorityWeight(b)));

    return Column(
      key: Key('coordinator_mobile_priority_cards_${interval.intervalNumber}'),
      children: slots.map((s) {
        final p = s.participant;
        final r = s.resolved;
        final hasData = r.entrySource != EntrySource.noData;
        final name = (_canManageParticipants ||
                _currentRole == AppRole.owner ||
                _currentRole == AppRole.kingdomOwner)
            ? p.authorizedDisplayName
            : p.tacticalDisplayName;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _buildEntrySourceChip(r.entrySource),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                hasData
                    ? 'فقد: ${r.armyLost}  •  علاج: ${r.armyHealed}'
                    : 'غير مدخل — بانتظار الإدخال',
                style: const TextStyle(
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () => _showMobileSlotDetailsSheet(interval, s),
                      icon: const Icon(Icons.info_outline, size: 16),
                      label: const Text('التفاصيل'),
                    ),
                  ),
                  SizedBox(
                    height: 44,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.lightPrimary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _showAddEntryDialog(interval, p),
                      icon: Icon(
                        s.explicitEntry != null ? Icons.edit : Icons.add,
                        size: 16,
                      ),
                      label: Text(
                        s.explicitEntry != null ? 'تعديل' : 'إدخال',
                      ),
                    ),
                  ),
                  if (s.explicitEntry != null &&
                      !(s.explicitEntry!.isApproved ||
                          s.explicitEntry!.syncStatus ==
                              EntrySyncStatus.authoritativeApproved) &&
                      _canReviewAndApprove)
                    SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        key: Key('approve_entry_${s.explicitEntry!.id}'),
                        onPressed: () => _approveSlotEntry(s.explicitEntry!, p),
                        icon: const Icon(
                          Icons.check_circle_outline,
                          size: 16,
                        ),
                        label: const Text('اعتماد'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Future<void> _approveSlotEntry(WarEntry entry, WarParticipant p) async {
    await _repository.approveEntry(
      entry.id,
      coordinatorId: SupabaseAuthService.instance.currentSession.userId,
      warId: _selectedWar!.id,
      callerPermissions: _assistantPermissions,
      kingdomNumber: _effectiveKingdomNumber,
    );
    await _loadWarDetails(_selectedWar!.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم اعتماد إدخال ${p.playerName} رسمياً.'),
          backgroundColor: AppColors.lightPrimary,
        ),
      );
    }
  }

  void _showMobileSlotDetailsSheet(
    WarInterval interval,
    ({
      WarParticipant participant,
      WarEntry? explicitEntry,
      List<WarEntry> playerEntries,
      WarEntry? previousValid,
      WarEntry resolved,
    }) s,
  ) {
    final p = s.participant;
    final r = s.resolved;
    final hasData = r.entrySource != EntrySource.noData;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'تفاصيل ${p.tacticalDisplayName} — الفترة #${interval.intervalNumber}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              if (!hasData)
                const Text('لا توجد بيانات مسجلة حتى الآن.')
              else ...[
                Text('الجيش المفقود: ${r.armyLost}'),
                Text('العلاج: ${r.armyHealed}'),
                Text('المضاف: ${r.armyAdded}'),
                Text('التسريعات: ${r.speedupsUsed} ساعة'),
                Text('العملات: ${r.coinsUsed}'),
                Text('الموارد: ${r.resourcesUsed}'),
              ],
              const SizedBox(height: 12),
              if (s.playerEntries.length > 1)
                SizedBox(
                  height: 44,
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showEntryHistoryDialog(interval, p, s.playerEntries);
                    },
                    icon: const Icon(Icons.history),
                    label: Text('سجل التعديلات (${s.playerEntries.length})'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEntryHistoryDialog(
    WarInterval interval,
    WarParticipant participant,
    List<WarEntry> history,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.history, color: AppColors.primaryBronze),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'سجل تعديلات ${participant.tacticalDisplayName} (فترة #${interval.intervalNumber})',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: history.isEmpty
                ? const Text('لا توجد تعديلات مسجلة لهذه الفترة.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: history.length,
                    separatorBuilder: (_, _) =>
                        const Divider(color: Colors.white24),
                    itemBuilder: (context, index) {
                      final entry = history[index];
                      final isApproved =
                          entry.isApproved ||
                          entry.syncStatus ==
                              EntrySyncStatus.authoritativeApproved;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: isApproved
                              ? Colors.green.withValues(alpha: 0.2)
                              : Colors.amber.withValues(alpha: 0.2),
                          child: Text(
                            '${history.length - index}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isApproved
                                  ? Colors.greenAccent
                                  : AppColors.primaryGold,
                            ),
                          ),
                        ),
                        title: Text(
                          'فقد: ${entry.armyLost} | علاج: ${entry.armyHealed} | مضاف: ${entry.armyAdded} | تسريع: ${entry.speedupsUsed}س',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.white,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(
                              'التوقيت: ${entry.recordedAt.toUtc().toString().substring(0, 19)} UTC'
                              '${entry.coordinatorId != null ? ' | بواسطة: ${entry.coordinatorId}' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[400],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _buildEntrySourceChip(entry.entrySource),
                                const SizedBox(width: 6),
                                _buildEntrySyncStatusChip(entry.syncStatus),
                                if (isApproved) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.verified,
                                    size: 14,
                                    color: Colors.greenAccent,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    'معتمد (${entry.approvedBy ?? 'منسق'})',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.greenAccent,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'إغلاق',
                style: TextStyle(color: AppColors.primaryGold),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showRejectEntryDialog(WarEntry entry, WarParticipant participant) {
    final reasonCtrl = TextEditingController(
      text: 'أرقام الاستهلاك غير مطابقة للمسيرات المسجلة',
    );

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.cancel_outlined, color: Colors.redAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'رفض إدخال الفترة #${entry.intervalNumber} - ${participant.playerName}',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'سيتم توثيق الرفض مع الاحتفاظ بالبيانات كاملة في قاعدة البيانات (دون حذف):',
                style: TextStyle(fontSize: 12, color: Colors.white70),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('rejection_reason_input'),
                controller: reasonCtrl,
                maxLines: 2,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'سبب الرفض والتوثيق',
                  labelStyle: TextStyle(color: Colors.amberAccent),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: Key('confirm_reject_entry_btn_${entry.id}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final currentUid =
                    SupabaseAuthService.instance.currentSession.userId;
                final rejectedEntry = entry.copyWith(
                  isApproved: false,
                  reviewStatus: EntryReviewStatus.rejected,
                  rejectionReason: reasonCtrl.text.trim(),
                  syncStatus: EntrySyncStatus.rejectedIntervalClosed,
                  overrideReason: reasonCtrl.text.trim(),
                  coordinatorId: currentUid,
                  approvedBy: currentUid,
                  approvedAt: DateTime.now().toUtc(),
                );
                await _repository.saveEntry(rejectedEntry);

                // تسجيل في سجل تدقيق المنسق
                final audit = CoordinatorAuditLog(
                  id: 'log_${DateTime.now().millisecondsSinceEpoch}',
                  warId: _selectedWar!.id,
                  coordinatorId: currentUid,
                  action: 'رفض إدخال الفترة #${entry.intervalNumber}',
                  targetPlayerId: participant.playerId,
                  fieldChanged: 'approval_status',
                  oldValue: entry.syncStatus.name,
                  newValue: EntrySyncStatus.rejectedIntervalClosed.name,
                  reason: reasonCtrl.text.trim(),
                  timestamp: DateTime.now().toUtc(),
                );
                await _repository.logCoordinatorAction(audit);

                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted && _selectedWar != null) {
                  await _loadWarDetails(_selectedWar!.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'تم تسجيل رفض إدخال ${participant.playerName} مع توثيق السبب.',
                        ),
                        backgroundColor: Colors.redAccent,
                      ),
                    );
                  }
                }
              },
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------- Objectives System -------------------------

  void _showAddObjectiveDialog() {
    if (_selectedWar == null) return;
    final nameController = TextEditingController(text: 'معلم استراتيجي');
    final kingdomController = TextEditingController(
      text: _selectedWar!.opponentKingdomNumber.toString(),
    );
    final instructionsController = TextEditingController(
      text: 'التركيز على الحشد والتثبيت',
    );
    ObjectiveType selectedType = ObjectiveType.custom;
    ObjectiveRole selectedRole = ObjectiveRole.attack;
    ObjectiveStatus selectedStatus = ObjectiveStatus.active;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('إضافة مبنى أو هدف تكتيكي جديد'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم المبنى / الهدف',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveType>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'نوع المعلم / البناء',
                      border: OutlineInputBorder(),
                    ),
                    items: ObjectiveType.values
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedType = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'الدور المطلوب (هجوم / دفاع / حشد)',
                      border: OutlineInputBorder(),
                    ),
                    items: ObjectiveRole.values
                        .map(
                          (r) =>
                              DropdownMenuItem(value: r, child: Text(r.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedRole = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveStatus>(
                    initialValue: selectedStatus,
                    decoration: const InputDecoration(
                      labelText: 'حالة الهدف الميدانية',
                      border: OutlineInputBorder(),
                    ),
                    items: ObjectiveStatus.values
                        .map(
                          (s) =>
                              DropdownMenuItem(value: s, child: Text(s.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedStatus = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: kingdomController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'رقم المملكة المستهدفة (#)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: instructionsController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'تعليمات وإرشادات الهدف',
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
              ElevatedButton(
                onPressed: () async {
                  final nowMs = DateTime.now().millisecondsSinceEpoch;
                  final newObj = WarBuildingObjective(
                    id: 'obj_${_selectedWar!.id}_$nowMs',
                    warId: _selectedWar!.id,
                    name: nameController.text.trim().isEmpty
                        ? 'هدف تكتيكي'
                        : nameController.text.trim(),
                    type: selectedType,
                    role: selectedRole,
                    status: selectedStatus,
                    targetKingdomNumber: int.tryParse(
                      kingdomController.text.trim(),
                    ),
                    instructions: instructionsController.text.trim(),
                    createdAt: DateTime.now(),
                  );
                  await _repository.saveObjective(newObj);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تمت إضافة الهدف بنجاح'),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  }
                },
                child: const Text('حفظ الهدف'),
              ),
            ],
          ),
        ),
      ),
    );
  }


}
