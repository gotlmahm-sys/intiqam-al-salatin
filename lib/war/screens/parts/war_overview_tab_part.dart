part of '../war_management_screen.dart';

extension _WarOverviewTabPart on _WarManagementScreenState {
  Widget _buildDemoWarBanner() {
    return Container(
      width: double.infinity,
      color: Colors.amber.withValues(alpha: 0.15),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, color: Colors.amber, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              '⚡ معركة تجريبية معزولة لاختبار دورة الاستهلاك والاعتماد والخصم دون مساس بالبيانات الحقيقية.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarSelectorHeader() {
    if (_wars.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          const Icon(
            Icons.shield_outlined,
            size: 18,
            color: AppColors.primaryBronze,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButton<String>(
              isExpanded: true,
              isDense: true,
              value: _selectedWar?.id ?? _wars.first.id,
              items: _wars
                  .map(
                    (w) => DropdownMenuItem(
                      value: w.id,
                      child: Text(
                        '${w.title} [${w.status.label}] (${w.warType.label})',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (id) {
                if (id == null) return;
                final picked = _wars.firstWhere((w) => w.id == id);
                _rebuild(() => _selectedWar = picked);
                _loadWarDetails(picked.id);
              },
            ),
          ),
          const SizedBox(width: 8),
          _buildSyncBadgeWidget(),
        ],
      ),
    );
  }

  String _determineCurrentPhase(WarEntity war) {
    if (war.status == WarStatus.archived ||
        war.lifecycleStage == WarLifecycleStage.archived) {
      return 'الأرشيف (للقراءة فقط)';
    }
    if (war.isSettled) return 'مغلقة (تمت التسوية)';
    if (war.status == WarStatus.finished) return 'مرحلة المراجعة';
    if (war.status == WarStatus.active) return 'المعركة جارية';
    return 'مرحلة التجهيز';
  }

  Color _determinePhaseColor(String phase) {
    if (phase.contains('الأرشيف') || phase.contains('مغلقة')) {
      return AppColors.lightTextSecondary;
    }
    if (phase.contains('مفتوحة') || phase.contains('جارية')) {
      return AppColors.statusSuccess;
    }
    if (phase.contains('السماح') || phase.contains('المراجعة')) {
      return AppColors.statusWarning;
    }
    if (phase.contains('التجهيز')) return AppColors.lightPrimary;
    return AppColors.lightPrimary;
  }

  Widget _buildStageGuidanceBanner(WarEntity war) {
    final phase = _determineCurrentPhase(war);
    final color = _determinePhaseColor(phase);
    return Container(
      key: const Key('war_stage_guidance_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: color.withValues(alpha: 0.12),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'المرحلة الحالية: ${war.lifecycleStage.label} • الخصم: #${war.opponentKingdomNumber} • $phase',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoordinatorWarSwitcher() {
    if (_wars.isEmpty) return const SizedBox.shrink();
    final activeCount = _wars.where((w) => w.status == WarStatus.active).length;
    final upcomingCount = _wars
        .where((w) => w.status == WarStatus.upcoming)
        .length;
    final finishedCount = _wars
        .where((w) => w.status == WarStatus.finished)
        .length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'جميع الحروب (${_wars.length})',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          Text(
            'الحروب النشطة ($activeCount)',
            style: const TextStyle(fontSize: 11, color: Colors.green),
          ),
          Text(
            'القادمة ($upcomingCount)',
            style: const TextStyle(fontSize: 11, color: Colors.blue),
          ),
          Text(
            'المنتهية ($finishedCount)',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          if (_selectedWar != null)
            Text(
              '• الخصم: #${_selectedWar!.opponentKingdomNumber}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          if (_canCreateWar)
            OutlinedButton.icon(
              key: const Key('coordinator_create_war_overview_btn'),
              onPressed: _showCreateWarDialog,
              icon: const Icon(Icons.add, size: 14),
              label: const Text('إنشاء حرب', style: TextStyle(fontSize: 11)),
            ),
        ],
      ),
    );
  }

  Widget _buildSyncBadgeWidget() {
    if (_repository is OfflineFirstWarRepository) {
      final offlineRepo = _repository;
      return ValueListenableBuilder<WarSyncStatusInfo>(
        valueListenable: offlineRepo.syncStatusNotifier,
        builder: (context, statusInfo, _) {
          return WarSyncBadge(
            statusInfo: statusInfo,
            onSyncTap: _isSyncing ? null : _syncWarsWithCloud,
          );
        },
      );
    }

    final fallbackStatus = WarSyncStatusInfo(
      phase: _isSyncing
          ? WarSyncPhase.syncing
          : (_syncService.isCloudAvailable
                ? WarSyncPhase.idle
                : WarSyncPhase.offline),
      isOnline: _syncService.isCloudAvailable,
      pendingCount: 0,
    );

    return WarSyncBadge(
      statusInfo: fallbackStatus,
      onSyncTap: _isSyncing ? null : _syncWarsWithCloud,
    );
  }

  Widget _buildOverviewTab() {
    if (_wars.isEmpty || _selectedWar == null) {
      if (_wars.isEmpty) {
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.security,
                        size: 48,
                        color: AppColors.primaryGold,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'لا توجد حروب مسجلة حالياً',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _canCreateWar
                              ? Colors.teal.withValues(alpha: 0.1)
                              : Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'دورك الحالي: ${_currentRole.label}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _canCreateWar
                                ? Colors.teal
                                : Colors.orange[800],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!_canCreateWar) ...[
                        const Text(
                          'بانتظار قيام منسق المملكة بإنشاء وتفعيل المعركة.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                        const SizedBox(height: 6),
                      ],
                      const Text(
                        'لا توجد حرب نشطة حاليًا',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _canCreateWar
                            ? 'بصفتك منسقاً للمملكة، يمكنك إنشاء حرب جديدة أو تهيئة معركة تجريبية معزولة لاختبار ربط اللاعبين ودورة الاعتماد بأمان.'
                            : 'إنشاء الحروب وإدارتها مقتصر على دور «منسق المملكة» أو «صاحب المملكة» لحماية عزل البيانات.\nيمكنك تفعيل دور المنسق بضغطة زر أدناه للاختبار والتجربة.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_canCreateWar) ...[
                        ElevatedButton.icon(
                          key: const Key('create_first_war_btn'),
                          onPressed: _showCreateWarDialog,
                          icon: const Icon(Icons.add),
                          label: const Text('إنشاء معركة جديدة الآن'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 42),
                            backgroundColor: AppColors.primaryGold,
                            foregroundColor: Colors.black,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        _selectedWar = _wars.first;
      }
    }

    final war = _selectedWar!;

    if (_settingsWarId != war.id) {
      _settingsWarId = war.id;
      _draftAllowedRoles = Set<String>.from(war.marchAllowedRoles);
      _draftDefaultMin = war.marchDefaultMinutes;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCoordinatorWarSwitcher(),
          if (war.status != WarStatus.archived)
            _buildCoordinatorThreeIconHub(war),
          if (DemoModeConfig.isEnabled && _canCreateWar) ...[
            WarActionsPanel(
              key: ValueKey(war.id),
              war: war,
              participants: _participants,
              role: _currentRole,
            ),
            if (war.status == WarStatus.active ||
                war.status == WarStatus.finished)
              OutlinedButton.icon(
                onPressed: () => _closeOrArchive(war),
                icon: const Icon(Icons.lock_outline, size: 16),
                label: Text(
                  war.status == WarStatus.active
                      ? 'إغلاق الحرب ومراجعة الجيش'
                      : 'أرشفة بعد تأكيد المشاركين',
                ),
              ),
          ],
          const SizedBox(height: 8),
          if (war.status == WarStatus.archived)
            const Text('الأرشيف • للقراءة فقط')
          else if (_activeHubSection == 'settings')
            _buildInlineSettingsPage(war)
          else if (_activeHubSection == 'kingdom')
            _buildInlineKingdomPage(war)
          else if (_activeHubSection == 'opponent')
            _buildInlineOpponentPage(war)
          else
            Card(
              key: const Key('war_compact_status_bar'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${war.title} • ${war.warType.label} • خصم #${war.opponentKingdomNumber}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildStatusChip(war.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _buildInfoItem('المدة', '${war.durationHours} س'),
                        _buildInfoItem('الإدخالات', '${war.updateCount}'),
                        _buildInfoItem('المشاركون', '${_participants.length}'),
                        _buildInfoItem('الخصوم', '${_opponents.length}'),
                      ],
                    ),
                    if (war.coordinatorInstructions.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'تعليمات المنسق: ${war.coordinatorInstructions}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCoordinatorThreeIconHub(WarEntity war) {
    Widget iconCard({
      required Key key,
      required IconData icon,
      required String title,
      required String subtitle,
      required Color color,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: color, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          iconCard(
            key: const Key('war_hub_settings_icon'),
            icon: Icons.tune_rounded,
            title: 'إعدادات الحرب',
            subtitle: 'الجداول والمسيرة',
            color: AppColors.primaryBronze,
            onTap: () => _rebuild(() {
              _activeHubSection = _activeHubSection == 'settings'
                  ? 'hub'
                  : 'settings';
            }),
          ),
          const SizedBox(width: 8),
          iconCard(
            key: const Key('war_hub_kingdom_icon'),
            icon: Icons.castle_outlined,
            title: 'مملكتي',
            subtitle: 'قوالب، مجموعات، شروط',
            color: AppColors.statusSuccess,
            onTap: () => _rebuild(() {
              _activeHubSection = _activeHubSection == 'kingdom'
                  ? 'hub'
                  : 'kingdom';
            }),
          ),
          const SizedBox(width: 8),
          iconCard(
            key: const Key('war_hub_opponent_icon'),
            icon: Icons.shield_outlined,
            title: 'الخصم',
            subtitle: 'جداول، مسيرة، سوبر',
            color: AppColors.statusDanger,
            onTap: () => _rebuild(() {
              _activeHubSection = _activeHubSection == 'opponent'
                  ? 'hub'
                  : 'opponent';
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineSettingsPage(WarEntity war) {
    return Card(
      key: const Key('war_inline_settings_page'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: AppColors.primaryBronze,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'إعدادات الحرب',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: () => _rebuild(() => _activeHubSection = 'hub'),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('إدارة المجموعات وتصميم الجداول'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DynamicTableDesignerScreen(
                      warId: war.id,
                      kingdomNumber: _effectiveKingdomNumber ?? 1205,
                      currentUserId:
                          SupabaseAuthService.instance.currentSession.userId,
                      currentUserName:
                          SupabaseAuthService
                              .instance
                              .currentSession
                              .displayName ??
                          'المنسق',
                      warFeatureKeys: war.featureKeys,
                      kingdomPlayers: _participants
                          .map((p) => (userId: p.playerId, name: p.playerName))
                          .toList(),
                      kingdomId: ActiveKingdomService.instance.activeKingdomId,
                      opponentKingdomNumber: war.opponentKingdomNumber,
                      isDarkMode: widget.isDarkMode,
                      onToggleTheme: widget.onToggleTheme,
                    ),
                  ),
                );
              },
            ),
            const Divider(),
            const Text(
              'المخوّلون بإدخال مسيرة الخصم:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in const [
                  ('coordinator', 'المنسق'),
                  ('assistant_coordinator', 'مساعد المنسق'),
                  ('assistant_kingdom', 'مساعد المملكة'),
                  ('player', 'اللاعب'),
                ])
                  FilterChip(
                    label: Text(r.$2, style: const TextStyle(fontSize: 11)),
                    selected: _draftAllowedRoles.contains(r.$1),
                    onSelected: (v) {
                      _rebuild(() {
                        if (v) {
                          _draftAllowedRoles.add(r.$1);
                        } else {
                          _draftAllowedRoles.remove(r.$1);
                        }
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'المدة الافتراضية للمسيرة (دقيقة):',
                  style: TextStyle(fontSize: 12),
                ),
                DropdownButton<int>(
                  value: _draftDefaultMin,
                  items: const [3, 5, 10, 15]
                      .map(
                        (m) => DropdownMenuItem(value: m, child: Text('$m د')),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _rebuild(() => _draftDefaultMin = v);
                  },
                ),
                FilledButton(
                  key: const Key('save_war_settings_btn'),
                  onPressed: () async {
                    await _repository.saveWar(
                      war.copyWith(
                        marchAllowedRoles: _draftAllowedRoles.toList(),
                        marchDefaultMinutes: _draftDefaultMin,
                      ),
                      kingdomNumber: _effectiveKingdomNumber ?? 1205,
                    );
                    await _loadAllData();
                  },
                  child: const Text('حفظ الإعدادات'),
                ),
              ],
            ),
            const Divider(),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (war.status != WarStatus.active)
                  OutlinedButton.icon(
                    onPressed: () => _updateWarStatus(WarStatus.active),
                    icon: const Icon(Icons.play_arrow, size: 16),
                    label: const Text(
                      'تنشيط الحرب',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                OutlinedButton.icon(
                  key: const Key('save_war_template_btn'),
                  onPressed: _saveCurrentAsTemplate,
                  icon: const Icon(Icons.save_as_outlined, size: 16),
                  label: const Text(
                    'حفظ كقالب',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineKingdomPage(WarEntity war) {
    return Card(
      key: const Key('war_inline_kingdom_page'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.castle_outlined,
                  size: 18,
                  color: AppColors.statusSuccess,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'مملكتي — الأدوات والجداول',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: () => _rebuild(() => _activeHubSection = 'hub'),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_canManageParticipants)
                  OutlinedButton.icon(
                    onPressed: _showAddParticipantDialog,
                    icon: const Icon(Icons.person_add_alt, size: 18),
                    label: const Text('إضافة مشارك'),
                  ),
                OutlinedButton.icon(
                  key: const Key('kingdom_sub_templates_btn'),
                  onPressed: _showCreateWarDialog,
                  icon: const Icon(Icons.bookmarks_outlined, size: 18),
                  label: const Text(
                    'إنشاء قوالب',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('kingdom_sub_groups_btn'),
                  onPressed: () => _tabController.animateTo(1),
                  icon: const Icon(Icons.groups_outlined, size: 18),
                  label: const Text(
                    'إنشاء مجموعات',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('kingdom_sub_conditions_btn'),
                  onPressed: () => _tabController.animateTo(5),
                  icon: const Icon(Icons.rule_outlined, size: 18),
                  label: const Text(
                    'إنشاء شروط إحصائيات',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('kingdom_sub_tables_btn'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DynamicTableDesignerScreen(
                          warId: war.id,
                          kingdomNumber: _effectiveKingdomNumber ?? 1205,
                          currentUserId: SupabaseAuthService
                              .instance
                              .currentSession
                              .userId,
                          currentUserName:
                              SupabaseAuthService
                                  .instance
                                  .currentSession
                                  .displayName ??
                              'المنسق',
                          initialTableType: DynamicTableType.kingdom,
                          warFeatureKeys: war.featureKeys,
                          kingdomPlayers: _participants
                              .map(
                                (p) => (userId: p.playerId, name: p.playerName),
                              )
                              .toList(),
                          kingdomId:
                              ActiveKingdomService.instance.activeKingdomId,
                          opponentKingdomNumber: war.opponentKingdomNumber,
                          isDarkMode: widget.isDarkMode,
                          onToggleTheme: widget.onToggleTheme,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.grid_on_outlined, size: 18),
                  label: const Text(
                    'جداول المملكة',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('kingdom_sub_entries_grid_btn'),
                  onPressed: () => _tabController.animateTo(2),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text(
                    'سجل الفترات والمراجعة',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineOpponentPage(WarEntity war) {
    return Card(
      key: const Key('war_inline_opponent_page'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 18,
                  color: AppColors.statusDanger,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'الخصم — الرادار المباشر والجداول',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: () => _rebuild(() => _activeHubSection = 'hub'),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('opp_sub_live_radar_btn'),
              onPressed: () => _openLiveEnemyRadarSheet(war),
              icon: const Icon(Icons.radar, size: 18),
              label: const Text('رادار الخصم المباشر (مسيرة • سوبر • خاصيات)'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_canManageOpponents)
                  OutlinedButton.icon(
                    onPressed: _showAddOpponentDialog,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('إضافة خصم'),
                  ),
                OutlinedButton.icon(
                  key: const Key('opp_sub_tables_btn'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DynamicTableDesignerScreen(
                          warId: war.id,
                          kingdomNumber: _effectiveKingdomNumber ?? 1205,
                          currentUserId: SupabaseAuthService
                              .instance
                              .currentSession
                              .userId,
                          currentUserName:
                              SupabaseAuthService
                                  .instance
                                  .currentSession
                                  .displayName ??
                              'المنسق',
                          initialTableType: DynamicTableType.opponent,
                          warFeatureKeys: war.featureKeys,
                          kingdomPlayers: _participants
                              .map(
                                (p) => (userId: p.playerId, name: p.playerName),
                              )
                              .toList(),
                          kingdomId:
                              ActiveKingdomService.instance.activeKingdomId,
                          opponentKingdomNumber: war.opponentKingdomNumber,
                          isDarkMode: widget.isDarkMode,
                          onToggleTheme: widget.onToggleTheme,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.table_rows_outlined, size: 18),
                  label: const Text(
                    'جداول الخصم',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('opp_sub_march_btn'),
                  onPressed: () => _openQuickOpponentMarchPicker(war),
                  icon: const Icon(Icons.directions_run_outlined, size: 18),
                  label: const Text(
                    'مسيرة الخصم (UTC)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('opp_sub_super_btn'),
                  onPressed: () => _tabController.animateTo(4),
                  icon: const Icon(Icons.flash_on_outlined, size: 18),
                  label: const Text(
                    'أيقونة السوبر',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('opp_sub_traits_btn'),
                  onPressed: () => _tabController.animateTo(4),
                  icon: const Icon(Icons.tune_outlined, size: 18),
                  label: const Text(
                    'أيقونة الخاصيات (0–5)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openLiveEnemyRadarSheet(WarEntity war) {
    if (!_canManageOpponents) return;
    final session = SupabaseAuthService.instance.currentSession;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => LiveEnemyRadarSheet(
        war: war,
        kingdomNumber: _effectiveKingdomNumber ?? 1205,
        opponents: _opponents,
        actorUserId: session.userId.isNotEmpty ? session.userId : 'coordinator',
        actorName: session.displayName ?? 'المنسق',
        onOpponentUpdated: (updated) async {
          await _repository.saveOpponent(updated);
          if (mounted) {
            await _loadWarDetails(war.id);
          }
        },
      ),
    );
  }

  void _openQuickOpponentMarchPicker(WarEntity war) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text(
            'مسيرة الخصم (UTC) — اختر الخصم',
            style: TextStyle(fontSize: 14),
          ),
          content: _opponents.isEmpty
              ? const Text('لا توجد أسماء خصوم مسجلة في القوالب بعد.')
              : SizedBox(
                  width: 340,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _opponents.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final opp = _opponents[i];
                      final name = opp.leaderName.trim().isNotEmpty
                          ? opp.leaderName
                          : 'مملكة #${opp.kingdomNumber}';
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.shield_outlined, size: 18),
                        title: Text(name),
                        subtitle: Text('مملكة #${opp.kingdomNumber}'),
                        trailing: FilledButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _triggerEnemyMarch(opp);
                          },
                          child: Text(
                            opp.marchStatus == MarchStatus.marching
                                ? 'قيد المتابعة'
                                : 'ابدأ',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      );
                    },
                  ),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  // 2. Participants Tab
}
