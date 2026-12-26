part of '../war_management_screen.dart';

extension _WarAnalyticsAndChipsPart on _WarManagementScreenState {
  // 5. Analytics & Bottleneck Tab
  Widget _buildAnalyticsTab() {
    if (_selectedWar == null) return const SizedBox();

    // حساب إجمالي الخسائر والعلاج من الإدخالات المتاحة
    int totalLost = 0;
    int totalHealed = 0;
    int totalAdded = 0;
    double totalSpeedupsUsed = 0.0;
    double totalCoinsUsed = 0.0;
    double totalResourcesUsed = 0.0;

    // استخلاص أحدث إدخال صالح لكل لاعب في كل فترة لمنع تكرار الاحتساب عند وجود تعديلات متعددة
    final Map<String, WarEntry> activeEntriesBySlot = {};
    for (final e in _entries) {
      if (e.syncStatus == EntrySyncStatus.rejectedIntervalClosed) continue;
      final key = '${e.playerId}_${e.intervalId}';
      final existing = activeEntriesBySlot[key];
      if (existing == null) {
        activeEntriesBySlot[key] = e;
      } else {
        final isExistingApproved =
            existing.isApproved ||
            existing.syncStatus == EntrySyncStatus.authoritativeApproved;
        final isIncomingApproved =
            e.isApproved ||
            e.syncStatus == EntrySyncStatus.authoritativeApproved;
        if (isIncomingApproved && !isExistingApproved) {
          activeEntriesBySlot[key] = e;
        } else if (isIncomingApproved == isExistingApproved) {
          if (e.revisionVersion > existing.revisionVersion ||
              (e.revisionVersion == existing.revisionVersion &&
                  e.recordedAt.isAfter(existing.recordedAt))) {
            activeEntriesBySlot[key] = e;
          }
        }
      }
    }

    for (final e in activeEntriesBySlot.values) {
      totalLost += e.armyLost;
      totalHealed += e.armyHealed;
      totalAdded += e.armyAdded;
      totalSpeedupsUsed += e.speedupsUsed;
      totalCoinsUsed += e.coinsUsed;
      totalResourcesUsed += e.resourcesUsed;
    }

    final totalBaseline = _participants.fold<int>(
      0,
      (sum, p) => sum + p.baselineArmy,
    );
    final armyStats = WarStatsEngine.computeArmyStats(
      baselineArmy: totalBaseline,
      armyLost: totalLost,
      armyHealed: totalHealed,
      armyAdded: totalAdded,
    );

    // حساب قدرة العلاج التراكمية المشتركة (Bottleneck Engine)
    final totalSpeedupStock = _participants.fold<double>(
      0.0,
      (s, p) => s + p.budgetedSpeedups,
    );
    final totalCoinsStock = _participants.fold<double>(
      0.0,
      (s, p) => s + p.budgetedCoins,
    );
    final totalResStock = _participants.fold<double>(
      0.0,
      (s, p) => s + p.budgetedResources,
    );

    final healCapacity = WarStatsEngine.computeHealCapacity(
      warType: _selectedWar!.warType,
      speedupHoursAvailable: totalSpeedupStock,
      coinsAvailable: totalCoinsStock,
      resourcesMillionsAvailable: {
        'wheat': totalResStock / 2,
        'wood': totalResStock / 2,
      },
    );

    final expectedSlots = _participants.length * (_intervals.isEmpty ? 1 : _intervals.length);
    final actualSlots = activeEntriesBySlot.length;
    final isIncompleteData = expectedSlots == 0 || actualSlots < expectedSlots;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          color: (isIncompleteData ? AppColors.statusWarning : AppColors.statusSuccess)
              .withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(
                  isIncompleteData ? Icons.info_outline : Icons.verified_outlined,
                  color: isIncompleteData ? AppColors.statusWarning : AppColors.statusSuccess,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isIncompleteData
                        ? 'مصدر البيانات: إدخالات الحرب ($actualSlots من أصل $expectedSlots متوقعة) • الحالة: بيانات غير مكتملة (لا تُعامل الأرقام الناقصة كحقائق نهائية)'
                        : 'مصدر البيانات: إدخالات الحرب المعتمدة ($actualSlots/$expectedSlots) • الحالة: مكتملة',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        // بطاقة الجيش الصافي
        Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إحصائيات الجيش المركزي (معادلة المشروع المعتمدة)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                const Text(
                  'الجيش الحالي = الحد الأقصى(0، خط الأساس - الخسائر + المعالج + المضاف)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    color: Colors.blueGrey,
                  ),
                ),
                const Divider(height: 20),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    _buildStatPill(
                      'خط الأساس الكلي',
                      '$totalBaseline',
                      Colors.blue,
                    ),
                    _buildStatPill('إجمالي الخسائر', '$totalLost', Colors.red),
                    _buildStatPill(
                      'إجمالي المعالج',
                      '$totalHealed',
                      Colors.green,
                    ),
                    _buildStatPill(
                      'إجمالي المضاف',
                      '$totalAdded',
                      Colors.orange,
                    ),
                    _buildStatPill(
                      'التسريعات المستهلكة',
                      '${totalSpeedupsUsed.toStringAsFixed(1)} س',
                      Colors.indigo,
                    ),
                    _buildStatPill(
                      'العملات المستهلكة',
                      totalCoinsUsed.toStringAsFixed(0),
                      Colors.amber,
                    ),
                    _buildStatPill(
                      'الموارد المستهلكة',
                      '${totalResourcesUsed.toStringAsFixed(1)}M',
                      Colors.brown,
                    ),
                    _buildStatPill(
                      'الجيش الصافي الحالي',
                      '${armyStats.currentArmy}',
                      AppColors.primaryGold,
                    ),
                    _buildStatPill(
                      'نسبة الفقد',
                      '${armyStats.lossPct.toStringAsFixed(1)}%',
                      Colors.redAccent,
                    ),
                    _buildStatPill(
                      'المتبقي',
                      '${armyStats.remainingPct.toStringAsFixed(1)}%',
                      Colors.teal,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // بطاقة قدرة العلاج وعنق الزجاجة
        Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'محرك قدرة العلاج وتحديد المورد الحرج (عنق الزجاجة)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 10),
                if (!healCapacity.applicable)
                  const Text(
                    'هذا النمط من الحروب يعتمد على تناقص الجيش فقط ولا يتطلب علاجاً.',
                  )
                else ...[
                  ...healCapacity.factors.map((f) {
                    final isLimiting =
                        healCapacity.limitingFactor?.key == f.key;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isLimiting
                            ? Colors.red.withValues(alpha: 0.08)
                            : Colors.grey.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isLimiting
                              ? Colors.redAccent
                              : Colors.grey.withValues(alpha: 0.2),
                          width: isLimiting ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isLimiting
                                ? Icons.warning_amber_rounded
                                : Icons.check_circle_outline,
                            color: isLimiting ? Colors.redAccent : Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${f.label} (المتاح: ${f.available.toStringAsFixed(1)} ${f.unit})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text('القدرة على علاج: ${f.units} جندي'),
                              ],
                            ),
                          ),
                          if (isLimiting)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.redAccent,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'العامل المحدد (سينفد أولاً)',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Text(
                    'القدرة المشتركة الحقيقية على العلاج: ${healCapacity.healableUnits} جندي',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.teal,
                      fontSize: 15,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // سجل تدقيق المنسق
        if (_auditLogs.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'سجل تدقيق وتعديلات المنسق (سجل العمليات)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  ..._auditLogs.map((log) {
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.history_edu,
                        color: Colors.purple,
                      ),
                      title: Text('${log.action} - ${log.targetPlayerId}'),
                      subtitle: Text(
                        'السبب: ${log.reason} | القيمة: ${log.newValue}',
                      ),
                      trailing: Text(
                        _formatTime(log.timestamp),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _buildArmyDeclineChartCard(totalBaseline),
        const SizedBox(height: 12),
        _buildKingdomVsOpponentComparisonCard(armyStats),
        if (_selectedWar!.status == WarStatus.finished ||
            _selectedWar!.status == WarStatus.archived ||
            _selectedWar!.isSettled) ...[
          const SizedBox(height: 12),
          PostWarFeedbackPanel(
            warId: _selectedWar!.id,
            kingdomNumber: _effectiveKingdomNumber ?? 1205,
            currentUserId: SupabaseAuthService.instance.currentSession.userId
                .isNotEmpty
                ? SupabaseAuthService.instance.currentSession.userId
                : 'player_local',
            currentUserName:
                SupabaseAuthService.instance.currentSession.email.isNotEmpty
                    ? SupabaseAuthService.instance.currentSession.email
                        .split('@')
                        .first
                    : 'عضو المملكة',
            currentRole: _currentRole,
            assistantPermissions: _assistantPermissions,
          ),
        ],
      ],
    );
  }

  Widget _buildArmyDeclineChartCard(int totalBaseline) {
    final sortedIntervals = List<WarInterval>.from(_intervals)
      ..sort((a, b) => a.intervalNumber.compareTo(b.intervalNumber));
    final points = <({String label, int army})>[
      (label: 'البداية', army: totalBaseline),
    ];

    int runningArmy = totalBaseline;
    for (final itv in sortedIntervals) {
      int lost = 0;
      int healed = 0;
      int added = 0;
      for (final e in _entries) {
        if (e.intervalId == itv.id &&
            e.syncStatus != EntrySyncStatus.rejectedIntervalClosed) {
          lost += e.armyLost;
          healed += e.armyHealed;
          added += e.armyAdded;
        }
      }
      runningArmy = (runningArmy - lost + healed + added).clamp(0, 1 << 30);
      points.add((label: 'ف${itv.intervalNumber}', army: runningArmy));
    }

    return Card(
      key: const Key('war_army_decline_chart_card'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.show_chart, color: AppColors.lightPrimary, size: 20),
                SizedBox(width: 8),
                Text(
                  'منحنى تغير وانخفاض الجيش عبر الفترات',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              width: double.infinity,
              child: CustomPaint(
                painter: _ArmyTrendChartPainter(points: points),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: points
                  .map(
                    (pt) => Text(
                      '${pt.label}: ${WarStatsEngine.formatLargeNumber(pt.army)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKingdomVsOpponentComparisonCard(ArmyStatsComputation armyStats) {
    final activeMarches = _opponents
        .where((o) => o.marchStatus == MarchStatus.marching)
        .length;
    return Card(
      key: const Key('kingdom_vs_opponent_card'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'مقارنة المملكة بالخصم',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _buildStatPill(
                    'جيش المملكة الحالي',
                    WarStatsEngine.formatLargeNumber(armyStats.currentArmy),
                    AppColors.lightPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildStatPill(
                    'ممالك الخصم (${_opponents.length})',
                    activeMarches > 0
                        ? '$activeMarches مسيرة نشطة'
                        : (_opponents.isEmpty ? 'غير مدخل' : 'مستقر'),
                    AppColors.statusDanger,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------- Helper Widgets -------------------------

  Widget _buildStatusChip(WarStatus status) {
    Color color;
    switch (status) {
      case WarStatus.upcoming:
        color = Colors.blue;
        break;
      case WarStatus.active:
        color = Colors.green;
        break;
      case WarStatus.finished:
        color = Colors.redAccent;
        break;
      case WarStatus.archived:
        color = Colors.grey;
        break;
    }
    return Chip(
      label: Text(
        status.label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
      backgroundColor: color,
    );
  }

  Widget _buildInfoItem(String title, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(
          val,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildStatPill(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            val,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTraitButton(
    WarOpponentKingdom opp,
    String label,
    int count,
    VoidCallback onConsume,
  ) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: count > 0 ? onConsume : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: count > 0
                  ? AppColors.primaryGold.withValues(alpha: 0.2)
                  : Colors.grey.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: count > 0 ? AppColors.primaryGold : Colors.grey,
              ),
            ),
            child: Row(
              children: [
                Text(
                  '$count / 5',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.remove, size: 14),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEntrySourceChip(EntrySource src) {
    Color c;
    switch (src) {
      case EntrySource.onTime:
        c = Colors.green;
        break;
      case EntrySource.lateInGrace:
      case EntrySource.late:
        c = Colors.orange;
        break;
      case EntrySource.outOfBounds:
        c = Colors.redAccent;
        break;
      case EntrySource.retainedPrevious:
      case EntrySource.inherited:
        c = Colors.blue;
        break;
      case EntrySource.explicitZero:
        c = Colors.teal;
        break;
      case EntrySource.coordinatorOverride:
        c = Colors.purple;
        break;
      case EntrySource.missing:
      case EntrySource.noData:
        c = Colors.grey;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        src.label,
        style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildEntrySyncStatusChip(EntrySyncStatus status) {
    Color c;
    IconData icon;
    switch (status) {
      case EntrySyncStatus.synced:
        c = Colors.teal;
        icon = Icons.cloud_done;
        break;
      case EntrySyncStatus.authoritativeApproved:
        c = Colors.green;
        icon = Icons.verified;
        break;
      case EntrySyncStatus.pendingSync:
        c = Colors.amber;
        icon = Icons.cloud_upload;
        break;
      case EntrySyncStatus.rejectedIntervalClosed:
      case EntrySyncStatus.conflictStale:
        c = Colors.red;
        icon = Icons.warning_amber;
        break;
      case EntrySyncStatus.localOnly:
        c = Colors.blueGrey;
        icon = Icons.phone_android;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: c),
          const SizedBox(width: 3),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 10,
              color: c,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendBadge(EntrySource src, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(src.label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }

  String _formatTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class _ArmyTrendChartPainter extends CustomPainter {
  final List<({String label, int army})> points;

  _ArmyTrendChartPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final gridPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.2)
      ..strokeWidth = 1;

    for (int i = 0; i <= 3; i++) {
      final y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    int maxVal = 1;
    for (final p in points) {
      if (p.army > maxVal) maxVal = p.army;
    }

    final linePaint = Paint()
      ..color = AppColors.lightPrimary
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = AppColors.lightPrimaryActive
      ..style = PaintingStyle.fill;

    final path = Path();
    final stepX = points.length > 1 ? size.width / (points.length - 1) : 0.0;

    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1 ? size.width / 2 : i * stepX;
      final normalized = (points[i].army / maxVal).clamp(0.0, 1.0);
      final y = size.height - (normalized * (size.height - 16)) - 8;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 4, dotPaint);
    }

    if (points.length > 1) {
      canvas.drawPath(path, linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ArmyTrendChartPainter oldDelegate) =>
      oldDelegate.points != points;
}
