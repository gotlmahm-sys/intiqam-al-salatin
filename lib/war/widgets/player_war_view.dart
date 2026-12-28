import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/demo_mode_config.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../services/war_allocation_and_temporal_service.dart';
import '../war_stats_engine.dart';
import 'live_enemy_radar_sheet.dart';
import 'super_ability_timer_widget.dart';
import 'war_actions_panel.dart';
import 'war_march_countdown_widget.dart';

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
  final bool isPreviewMode;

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
    this.isPreviewMode = false,
  });

  @override
  State<PlayerWarView> createState() => _PlayerWarViewState();
}

class _PlayerWarViewState extends State<PlayerWarView> {
  // وحدات تحكم الإدخال للفترة الحالية
  final _healedCtrl = TextEditingController();
  final _addedCtrl = TextEditingController();
  final _speedupsCtrl = TextEditingController();
  final _coinsCtrl = TextEditingController();
  final _resourcesCtrl = TextEditingController();
  final Map<String, TextEditingController> _customTextCtrls = {};
  final Map<String, dynamic> _customValues = {};

  bool _isInitializedForInterval = false;
  int? _lastLoadedIntervalNumber;
  bool _isSaving = false;
  String _selectedQuickSection = 'all';

  Future<void> _openSuperAndTraitsDialog(WarEntity war, String playerId) async {
    final pid = playerId.isNotEmpty ? playerId : 'local_player';
    final storageKey = StorageScopeResolver().buildKingdomKey(
      'war_super_traits_${war.id}_${pid}_v1',
      kingdomNumber: war.kingdomNumber ?? ActiveKingdomService.instance.activeKingdomNumber,
    );
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    final decoded = raw != null && raw.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};

    DateTime? activatedAtUtc = decoded['activated_at_utc'] != null
        ? DateTime.tryParse(decoded['activated_at_utc'].toString())?.toUtc()
        : null;
    final traitsMap = <TraitCategory, int>{
      TraitCategory.infantry:
          (decoded['infantry'] as num?)?.toInt() ?? SuperAbilityEntry.dailyPerCategoryLimit,
      TraitCategory.archers:
          (decoded['archers'] as num?)?.toInt() ?? SuperAbilityEntry.dailyPerCategoryLimit,
      TraitCategory.cavalry:
          (decoded['cavalry'] as num?)?.toInt() ?? SuperAbilityEntry.dailyPerCategoryLimit,
    };
    var selectedTrait = TraitCategory.infantry;
    final remainingCtrl = TextEditingController(
      text: '${traitsMap[selectedTrait] ?? 5}',
    );
    final minsAgoCtrl = TextEditingController();

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          String remainingSuperStr() {
            if (activatedAtUtc == null) return 'غير مفعل';
            final endUtc = activatedAtUtc!.add(
              const Duration(seconds: SuperAbilityEntry.superDurationSeconds),
            );
            final diff = endUtc.difference(DateTime.now().toUtc());
            if (diff.isNegative || diff.inSeconds <= 0) return 'منتهي';
            final m = diff.inMinutes;
            final s = diff.inSeconds % 60;
            return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
          }

          return AlertDialog(
            title: const Text(
              'السوبر والخاصيات أثناء الحرب',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'الوقت المتبقي للسوبر (المدة المعتمدة 60 دقيقة): ${remainingSuperStr()}',
                    style: AppTheme.numericStyle(ctx, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minsAgoCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'مضى منذ التفعيل (دقيقة)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          final ago = int.tryParse(minsAgoCtrl.text.trim()) ?? 0;
                          setDlg(() {
                            activatedAtUtc = DateTime.now()
                                .toUtc()
                                .subtract(Duration(minutes: ago));
                          });
                        },
                        child: const Text('تفعيل/ضبط', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  DropdownButtonFormField<TraitCategory>(
                    key: const Key('war_super_trait_select'),
                    initialValue: selectedTrait,
                    decoration: const InputDecoration(
                      labelText: 'اسم الخاصية',
                      isDense: true,
                    ),
                    items: TraitCategory.values
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setDlg(() {
                        selectedTrait = v;
                        remainingCtrl.text = '${traitsMap[v] ?? 5}';
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('war_super_trait_remaining_field'),
                          controller: remainingCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'العدد المتبقي (0–5)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          final val = (int.tryParse(remainingCtrl.text.trim()) ?? 0)
                              .clamp(0, SuperAbilityEntry.dailyPerCategoryLimit);
                          setDlg(() => traitsMap[selectedTrait] = val);
                        },
                        child: const Text('تحديث', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: TraitCategory.values
                        .map(
                          (c) => Chip(
                            label: Text(
                              '${c.label}: ${traitsMap[c] ?? 0} / 5',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                key: const Key('war_super_traits_save_btn'),
                onPressed: () async {
                  final curVal = (int.tryParse(remainingCtrl.text.trim()) ?? 0)
                      .clamp(0, SuperAbilityEntry.dailyPerCategoryLimit);
                  traitsMap[selectedTrait] = curVal;
                  await prefs.setString(
                    storageKey,
                    jsonEncode({
                      if (activatedAtUtc != null)
                        'activated_at_utc': activatedAtUtc!.toIso8601String(),
                      'infantry': traitsMap[TraitCategory.infantry],
                      'archers': traitsMap[TraitCategory.archers],
                      'cavalry': traitsMap[TraitCategory.cavalry],
                    }),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _healedCtrl.dispose();
    _addedCtrl.dispose();
    _speedupsCtrl.dispose();
    _coinsCtrl.dispose();
    _resourcesCtrl.dispose();
    for (final ctrl in _customTextCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  /// تحديد حالة الحرب الحالية بدقة للاعب
  String _determineWarStatusLabel(WarEntity war, WarInterval? currentInterval) {
    final now = DateTime.now();
    if (now.isBefore(war.startTime)) {
      return 'لم تبدأ بعد';
    }
    if (war.status == WarStatus.archived) {
      return 'مؤرشفة (للقراءة فقط)';
    }
    if (war.isSettled ||
        war.status == WarStatus.finished ||
        (war.endTime != null && now.isAfter(war.endTime!))) {
      return 'انتهت الحرب';
    }
    return war.acceptsUpdatesAt(now) ? 'الإدخال مفتوح' : 'الإدخال مغلق';
  }

  Color _determineStatusColor(String status) {
    if (status.contains('مفتوح')) return AppColors.statusSuccess;
    if (status.contains('السماح')) return AppColors.statusWarning;
    if (status.contains('تجهيز')) return AppColors.lightPrimary;
    if (status.contains('انتهت')) return AppColors.lightTextSecondary;
    return AppColors.statusWarning;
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
      _healedCtrl.text = explicit.armyHealed > 0
          ? explicit.armyHealed.toString()
          : '';
      _addedCtrl.text = explicit.armyAdded > 0
          ? explicit.armyAdded.toString()
          : '';
      _speedupsCtrl.text = explicit.speedupsUsed > 0
          ? explicit.speedupsUsed.toString()
          : '';
      _coinsCtrl.text = explicit.coinsUsed > 0
          ? explicit.coinsUsed.toString()
          : '';
      _resourcesCtrl.text = explicit.resourcesUsed > 0
          ? explicit.resourcesUsed.toString()
          : '';
    } else {
      _healedCtrl.text = '';
      _addedCtrl.text = '';
      _speedupsCtrl.text = '';
      _coinsCtrl.text = '';
      _resourcesCtrl.text = '';
    }

    final war = widget.selectedWar;
    if (war != null && war.entryFieldDefinitions.isNotEmpty) {
      for (final field in war.entryFieldDefinitions) {
        final savedVal =
            explicit?.customFieldValues[field.id] ?? field.defaultValue;
        if (field.dataType == FieldDataType.boolean) {
          _customValues[field.id] = savedVal == true || savedVal == 'true';
        } else if (field.dataType == FieldDataType.dropdown) {
          _customValues[field.id] = savedVal?.toString();
        } else {
          final ctrl = _customTextCtrls.putIfAbsent(
            field.id,
            () => TextEditingController(),
          );
          ctrl.text = savedVal?.toString() ?? '';
        }
      }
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
    final visibleWars = widget.wars.where((w) => w.isVisibleToPlayers).toList();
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
      body: visibleWars.isEmpty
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
              itemCount: visibleWars.length,
              itemBuilder: (ctx, i) {
                final war = visibleWars[i];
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
                              backgroundColor: AppColors.lightPrimary,
                              foregroundColor: Colors.white,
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
    final interval =
        _findCurrentInterval() ??
        WarInterval(
          id: war.id,
          warId: war.id,
          intervalNumber: 1,
          openTime: war.startTime,
          closeTime: war.endTime ?? war.startTime,
          graceCloseTime: war.endTime ?? war.startTime,
        );
    _populateControllers(participant, interval);

    final statusLabel = _determineWarStatusLabel(war, interval);
    final statusColor = _determineStatusColor(statusLabel);

    final now = DateTime.now();
    final isClosed = !war.acceptsUpdatesAt(now);
    const isGracePeriod = false;

    final reqFields = war.requiredFields.isNotEmpty
        ? war.requiredFields
        : WarCategoryRules.getConfig(war.category).requiredFields;
    final optFields = war.optionalFields;

    bool isFieldRequired(String key) => reqFields.contains(key);
    bool shouldShowField(String key) =>
        reqFields.contains(key) || optFields.contains(key);

    final isTablesRevealed = war.areTablesRevealedAt(DateTime.now().toUtc());
    final hasTroopsFeature =
        war.featureKeys.contains('player_troops') ||
        war.warType == WarType.armyLossOnly ||
        reqFields.any((f) => f.startsWith('army'));
    final hasResourcesFeature =
        (war.featureKeys.contains('player_resources') ||
            war.warType == WarType.speedupsAndResources ||
            reqFields.contains('resources')) &&
        war.warType != WarType.speedupsOnly &&
        war.warType != WarType.coinsOnly &&
        war.warType != WarType.armyLossOnly;
    final hasSpeedupsFeature =
        (war.featureKeys.contains('player_speedups') ||
            war.warType == WarType.speedupsOnly ||
            war.warType == WarType.speedupsAndCoins ||
            war.warType == WarType.speedupsAndResources ||
            reqFields.contains('speedups')) &&
        war.warType != WarType.coinsOnly &&
        war.warType != WarType.armyLossOnly;
    final hasCoinsFeature =
        war.warType == WarType.coinsOnly ||
        war.warType == WarType.speedupsAndCoins ||
        reqFields.contains('coins');

    final activeRole = ActiveKingdomService.instance.activeRole ??
        SupabaseAuthService.instance.currentSession.primaryRole;
    final canViewEnemyMarch =
        activeRole == AppRole.coordinator ||
        activeRole == AppRole.kingdomOwner ||
        (activeRole == AppRole.assistantCoordinator &&
            war.marchAllowedRoles.contains('assistant')) ||
        (activeRole == AppRole.player &&
            war.marchAllowedRoles.contains('player'));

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
      body: !isTablesRevealed
          ? Center(
              child: Card(
                key: const Key('war_tables_hidden_before_reveal_card'),
                margin: const EdgeInsets.all(20),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_outlined,
                        size: 40,
                        color: AppColors.primaryBronze,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'جداول الحرب مخفية حاليًا حتى ميعاد الظهور المحدد',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (war.tablesRevealAtUtc != null)
                        Text(
                          'ميعاد الظهور: ${WarStatsEngine.formatDateShort(war.tablesRevealAtUtc!.toLocal())}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 1. شريط حالة الحرب والعد التنازلي (GMT)
                _buildTimingBanner(
                  war,
                  interval,
                  statusLabel,
                  statusColor,
                  isClosed,
                  isGracePeriod,
                ),
                const SizedBox(height: 10),

                // 2. أيقونات التفاعل السريع حسب ميزات الحرب + أيقونة الخصم عند التفويض فقط
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (hasTroopsFeature)
                      ActionChip(
                        key: const Key('player_war_icon_army'),
                        avatar: Icon(
                          Icons.military_tech_outlined,
                          size: 16,
                          color: _selectedQuickSection == 'army'
                              ? AppColors.primaryBronze
                              : null,
                        ),
                        label: const Text(
                          'الجيش',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () => setState(() {
                          _selectedQuickSection =
                              _selectedQuickSection == 'army' ? 'all' : 'army';
                        }),
                      ),
                    if (hasResourcesFeature)
                      ActionChip(
                        key: const Key('player_war_icon_resources'),
                        avatar: Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: _selectedQuickSection == 'resources'
                              ? AppColors.primaryBronze
                              : null,
                        ),
                        label: const Text(
                          'الموارد',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () => setState(() {
                          _selectedQuickSection =
                              _selectedQuickSection == 'resources'
                              ? 'all'
                              : 'resources';
                        }),
                      ),
                    if (hasSpeedupsFeature)
                      ActionChip(
                        key: const Key('player_war_icon_speedups'),
                        avatar: const Icon(Icons.bolt_outlined, size: 16),
                        label: const Text(
                          'التسريعات',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () => setState(() {
                          _selectedQuickSection =
                              _selectedQuickSection == 'speedups'
                              ? 'all'
                              : 'speedups';
                        }),
                      ),
                    ActionChip(
                      key: const Key('player_war_icon_super_traits'),
                      avatar: const Icon(Icons.flash_on_outlined, size: 16),
                      label: const Text(
                        'السوبر والخاصيات',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _openSuperAndTraitsDialog(
                        war,
                        participant?.playerId ??
                            SupabaseAuthService.instance.currentSession.userId,
                      ),
                    ),
                    if (canViewEnemyMarch)
                      ActionChip(
                        key: const Key('player_war_icon_opponent'),
                        avatar: const Icon(
                          Icons.radar,
                          size: 16,
                          color: AppColors.statusDanger,
                        ),
                        label: const Text(
                          'مسيرة الخصم',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () {
                          final session =
                              SupabaseAuthService.instance.currentSession;
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => LiveEnemyRadarSheet(
                              war: war,
                              kingdomNumber: war.kingdomNumber ?? 1205,
                              opponents: const [],
                              actorUserId: session.userId.isEmpty
                                  ? 'local_player'
                                  : session.userId,
                              actorName: session.displayName ?? 'لاعب',
                            ),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                if (widget.isPreviewMode) ...[
                  Container(
                    key: const Key('player_war_preview_banner'),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.statusWarning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.statusWarning),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.visibility_outlined,
                          color: AppColors.statusWarning,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'وضع معاينة المنسق (Preview) — الحفظ معطل في المعاينة.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (participant != null &&
                    DemoModeConfig.isEnabled &&
                    !widget.isPreviewMode)
                  WarActionsPanel(
                    key: ValueKey(war.id),
                    war: war,
                    participants: [participant],
                    role: AppRole.player,
                  ),
                if (participant == null) ...[
                  _buildNonParticipantNoticeBanner(),
                  const SizedBox(height: 10),
                ],

                // 3. إدخال الفترة السريع (ديناميكي حسب تعريف الحرب)
                _buildCurrentIntervalInputCard(
                  war: war,
                  participant: participant,
                  interval: interval,
                  isClosed: isClosed,
                  isGracePeriod: isGracePeriod,
                  shouldShowField: (key) {
                    if (!shouldShowField(key)) return false;
                    if (key == 'resources' && !hasResourcesFeature) {
                      return false;
                    }
                    if ((key == 'army_healed' || key == 'army_added') &&
                        !hasTroopsFeature) {
                      return false;
                    }
                    if (key == 'speedups' && !hasSpeedupsFeature) {
                      return false;
                    }
                    if (key == 'coins' && !hasCoinsFeature) {
                      return false;
                    }
                    if (_selectedQuickSection == 'army') {
                      return key.contains('army') ||
                          key.contains('troop') ||
                          key == 'lost' ||
                          key == 'healed' ||
                          key == 'added';
                    }
                    if (_selectedQuickSection == 'resources') {
                      return key.contains('resource');
                    }
                    if (_selectedQuickSection == 'speedups') {
                      return key.contains('speedup') || key.contains('coin');
                    }
                    return true;
                  },
                  isFieldRequired: isFieldRequired,
                ),
                const SizedBox(height: 12),

                // 4. مسيرات اللاعب النشطة
                WarMarchCountdownWidget(
                  warId: war.id,
                  kingdomNumber: war.kingdomNumber ?? 1205,
                  currentUserId:
                      SupabaseAuthService.instance.currentSession.userId.isEmpty
                      ? 'local_player'
                      : SupabaseAuthService.instance.currentSession.userId,
                  currentUserName:
                      SupabaseAuthService.instance.currentSession.displayName ??
                      'لاعب',
                  isManager: false,
                  allowCreate: !isClosed && !widget.isPreviewMode,
                ),
                const SizedBox(height: 12),

                // 5. سجل إدخالات اللاعب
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
    if (war.endTime != null) {
      final now = DateTime.now();
      if (!isClosed) {
        final target = war.endTime!;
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

  // --- عناصر فرعية للشاشة ---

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
            latestEntry.reviewStatus == EntryReviewStatus.approved ||
            latestEntry.syncStatus == EntrySyncStatus.authoritativeApproved);
    // القرار النهائي (3C): إلغاء قفل فترات الإدخال المقيدة — اللاعب يحدث في أي وقت طالما الحرب مفتوحة
    final isFormLocked = isClosed;
    final needsAttention =
        latestEntry != null &&
        (latestEntry.reviewStatus == EntryReviewStatus.rejected ||
            latestEntry.reviewStatus == EntryReviewStatus.needsCorrection);
    final feedbackReason =
        latestEntry?.rejectionReason ?? latestEntry?.overrideReason;

    return Card(
      key: const Key('player_current_interval_card'),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isFormLocked
              ? (isApproved ? Colors.greenAccent : Colors.grey)
              : (needsAttention
                    ? Colors.deepOrangeAccent
                    : AppColors.primaryGold.withValues(alpha: 0.6)),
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
                  isFormLocked ? Icons.lock : Icons.edit_note,
                  color: isFormLocked ? Colors.grey : AppColors.primaryGold,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تحديث بيانات الحرب',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (latestEntry != null)
                  _buildApprovalChip(
                    isApproved,
                    latestEntry.syncStatus,
                    reviewStatus: latestEntry.reviewStatus,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (isApproved)
              Container(
                key: const Key('player_entry_approved_lock_banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.greenAccent.withValues(alpha: 0.5),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified, color: Colors.greenAccent, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'اعتُمد التحديث السابق. يُحفظ كل تحديث جديد بسجل مستقل.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.greenAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (needsAttention)
              Container(
                key: const Key('player_entry_feedback_banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.deepOrangeAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.deepOrangeAccent),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.report_problem_outlined,
                      color: Colors.deepOrangeAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${latestEntry.reviewStatus.label}: ${feedbackReason != null && feedbackReason.trim().isNotEmpty ? feedbackReason : 'يرجى مراجعة الأرقام وإعادة الإرسال.'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.deepOrangeAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (isClosed)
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
                        'الحرب غير مفتوحة للتحديث.',
                        style: TextStyle(fontSize: 12, color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 20),

            // حقول الجيش (إذا كانت مطلوبة في هذه الحرب)
            if (shouldShowField('army_healed') ||
                shouldShowField('army_added')) ...[
              const Text(
                'بيانات الجيش والاستهلاك:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.lightPrimary,
                ),
              ),
              const SizedBox(height: 8),
              if (shouldShowField('army_healed'))
                _buildFieldRow(
                  label: 'الجيش المعالج',
                  controller: _healedCtrl,
                  baselineVal: '0',
                  lastSentVal: latestEntry != null
                      ? WarStatsEngine.formatLargeNumber(latestEntry.armyHealed)
                      : 'لا يوجد',
                  isRequired: isFieldRequired('army_healed'),
                  enabled: !isFormLocked,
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
                  enabled: !isFormLocked,
                ),
              const SizedBox(height: 12),
            ],

            // حقول التسريعات والعملات
            if (shouldShowField('speedups') || shouldShowField('coins')) ...[
              Text(
                shouldShowField('speedups') && shouldShowField('coins')
                    ? 'التسريعات والعملات:'
                    : (shouldShowField('speedups')
                          ? 'التسريعات:'
                          : 'العملات:'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.lightTextPrimary,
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
                  enabled: !isFormLocked,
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
                  enabled: !isFormLocked,
                ),
              const SizedBox(height: 12),
            ],

            // حقول الموارد
            if (shouldShowField('resources')) ...[
              const Text(
                'الموارد المستهلكة:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.lightTextPrimary,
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
                enabled: !isFormLocked,
              ),
              const SizedBox(height: 12),
            ],

            if (war.entryFieldDefinitions
                .where((f) => f.isVisible)
                .isNotEmpty) ...[
              const Text(
                '🧩 حقول الحرب المخصصة:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.statusWarning,
                ),
              ),
              const SizedBox(height: 8),
              ...(() {
                final visibleFields =
                    war.entryFieldDefinitions.where((f) => f.isVisible).toList()
                      ..sort(
                        (a, b) => a.displayOrder.compareTo(b.displayOrder),
                      );
                return visibleFields.map(
                  (field) => _buildDynamicFieldInput(
                    field,
                    enabled: !isFormLocked && !widget.isPreviewMode,
                  ),
                );
              })(),
              const SizedBox(height: 12),
            ],

            // أزرار الحفظ والتصفير
            if (!isFormLocked)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    key: const Key('player_clear_fields_btn'),
                    onPressed: () {
                      setState(() {
                        _healedCtrl.text = '';
                        _addedCtrl.text = '';
                        _speedupsCtrl.text = '';
                        _coinsCtrl.text = '';
                        _resourcesCtrl.text = '';
                      });
                    },
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text('مسح الحقول'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('player_war_allocation_btn'),
                    onPressed: widget.isPreviewMode
                        ? null
                        : () => _showAllocationDialog(war, participant),
                    icon: const Icon(Icons.tune, size: 14),
                    label: const Text('تخصيص المشاركة'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('player_confirm_no_change_btn'),
                    onPressed: (_isSaving || widget.isPreviewMode)
                        ? null
                        : () async {
                            final entry =
                                await WarAllocationAndConfirmationService
                                    .instance
                                    .recordNoChangeConfirmation(
                                      warId: war.id,
                                      playerId: participant.playerId,
                                    );
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'تم تسجيل تأكيد عدم تغير البيانات (${entry.confirmedAtUtc.toIso8601String()})',
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.check_circle_outline, size: 14),
                    label: const Text('تأكيد عدم تغير البيانات'),
                  ),
                  ElevatedButton.icon(
                    key: const Key('player_save_entry_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.lightPrimary,
                      foregroundColor: Colors.white,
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
                    onPressed: (_isSaving || widget.isPreviewMode)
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
                    color: isRequired ? AppColors.statusWarning : null,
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
    if (_isSaving) return;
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

    final existingForInterval = widget.entries
        .where(
          (e) =>
              e.intervalId == interval.id && e.playerId == participant.playerId,
        )
        .toList();
    if (!war.acceptsUpdatesAt(DateTime.now()) || widget.isPreviewMode) return;

    // التحقق من القيم السالبة
    final healed = int.tryParse(_healedCtrl.text.trim()) ?? 0;
    final added = int.tryParse(_addedCtrl.text.trim()) ?? 0;
    final speedups = double.tryParse(_speedupsCtrl.text.trim()) ?? 0.0;
    final coins = double.tryParse(_coinsCtrl.text.trim()) ?? 0.0;
    final res = double.tryParse(_resourcesCtrl.text.trim()) ?? 0.0;

    if (healed < 0 || added < 0 || speedups < 0 || coins < 0 || res < 0) {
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
      final nextRevision = existingForInterval.length + 1;
      final source = isGracePeriod ? EntrySource.late : EntrySource.onTime;
      final newEntry = WarEntry(
        id: 'entry_${nowUtc.millisecondsSinceEpoch}',
        warId: war.id,
        intervalId: interval.id,
        playerId: participant.playerId,
        intervalNumber: interval.intervalNumber,
        recordedAt: nowUtc,
        entrySource: source,
        armyHealed: healed,
        armyAdded: added,
        speedupsUsed: speedups,
        coinsUsed: coins,
        resourcesUsed: res,
        kingdomId: war.kingdomId,
        kingdomNumber: war.kingdomNumber,
        revisionVersion: nextRevision,
        idempotencyKey:
            'idem_${war.id}_${interval.id}_${participant.playerId}_r$nextRevision',
        reviewStatus: EntryReviewStatus.submitted,
        isApproved: false,
        syncStatus: EntrySyncStatus.synced,
        customFieldValues: {
          ..._collectDynamicFieldValues(war),
          'shared_balances': await WarAllocationAndConfirmationService.instance
              .sharedBalances(war.id, participant.playerId, war.kingdomNumber),
        },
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
                Icon(Icons.history, color: AppColors.statusWarning, size: 20),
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
                            reviewStatus: active.reviewStatus,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'فقد: ${WarStatsEngine.formatLargeNumber(active.armyLost)} | علاج: ${WarStatsEngine.formatLargeNumber(active.armyHealed)} | تسريع: ${active.speedupsUsed.toStringAsFixed(0)}س',
                        style: const TextStyle(fontSize: 12),
                      ),
                      if ((active.rejectionReason ?? active.overrideReason) !=
                              null &&
                          (active.rejectionReason ?? active.overrideReason)!
                              .trim()
                              .isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'ملاحظة المنسق: ${active.rejectionReason ?? active.overrideReason}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.deepOrangeAccent,
                          ),
                        ),
                      ],
                      if (revisions.length > 1) ...[
                        const SizedBox(height: 4),
                        Text(
                          '⚡ عدد التعديلات المحفوظة لهذه الفترة: ${revisions.length} تعديل (سجل التدقيق محفوظ في السحابة)',
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.statusWarning,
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

  Widget _buildApprovalChip(
    bool isApproved,
    EntrySyncStatus syncStatus, {
    EntryReviewStatus? reviewStatus,
  }) {
    final String label;
    final Color color;
    final IconData icon;

    if (isApproved ||
        reviewStatus == EntryReviewStatus.approved ||
        syncStatus == EntrySyncStatus.authoritativeApproved) {
      label = 'معتمد نهائياً';
      color = Colors.greenAccent;
      icon = Icons.verified;
    } else if (reviewStatus == EntryReviewStatus.needsCorrection) {
      label = 'يحتاج تصحيح وإعادة إرسال';
      color = Colors.deepOrangeAccent;
      icon = Icons.edit_notifications_outlined;
    } else if (reviewStatus == EntryReviewStatus.rejected) {
      label = 'مرفوض من المنسق';
      color = Colors.redAccent;
      icon = Icons.cancel_outlined;
    } else {
      switch (syncStatus) {
        case EntrySyncStatus.synced:
          label = 'متزامن (بانتظار الاعتماد)';
          color = Colors.lightBlueAccent;
          icon = Icons.cloud_done;
          break;
        case EntrySyncStatus.pendingSync:
          label = 'محفوظ محلياً (جارٍ الرفع)';
          color = AppColors.statusWarning;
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

  Widget _buildInfoMini(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 1),
        Text(
          value,
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF111827),
            fontWeight: FontWeight.w400,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicFieldInput(
    TableFieldDefinition field, {
    required bool enabled,
  }) {
    if (field.dataType == FieldDataType.boolean) {
      final current = _customValues[field.id] == true;
      return SwitchListTile(
        key: Key('war_dynamic_field_${field.id}'),
        contentPadding: EdgeInsets.zero,
        title: Text('${field.label}${field.isRequired ? ' *' : ''}'),
        subtitle: field.helpText != null ? Text(field.helpText!) : null,
        value: current,
        onChanged: enabled
            ? (val) => setState(() => _customValues[field.id] = val)
            : null,
      );
    }
    if (field.dataType == FieldDataType.dropdown &&
        (field.dropdownOptions ?? []).isNotEmpty) {
      final options = field.dropdownOptions!;
      final current = options.contains(_customValues[field.id]?.toString())
          ? _customValues[field.id]?.toString()
          : options.first;
      _customValues[field.id] = current;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          key: Key('war_dynamic_field_${field.id}'),
          initialValue: current,
          decoration: InputDecoration(
            labelText: '${field.label}${field.isRequired ? ' *' : ''}',
            helperText: field.helpText,
            border: const OutlineInputBorder(),
          ),
          items: options
              .map((opt) => DropdownMenuItem(value: opt, child: Text(opt)))
              .toList(),
          onChanged: enabled
              ? (val) => setState(() => _customValues[field.id] = val)
              : null,
        ),
      );
    }

    final ctrl = _customTextCtrls.putIfAbsent(
      field.id,
      () => TextEditingController(text: field.defaultValue?.toString() ?? ''),
    );
    final isNumeric =
        field.dataType == FieldDataType.integer ||
        field.dataType == FieldDataType.decimal ||
        field.dataType == FieldDataType.percentage ||
        field.dataType == FieldDataType.durationMinutes;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: Key('war_dynamic_field_${field.id}'),
        controller: ctrl,
        enabled: enabled,
        keyboardType: isNumeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: '${field.label}${field.isRequired ? ' *' : ''}',
          helperText: field.helpText,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Map<String, dynamic> _collectDynamicFieldValues(WarEntity war) {
    final result = <String, dynamic>{};
    for (final field in war.entryFieldDefinitions) {
      if (!field.isVisible) continue;
      if (field.dataType == FieldDataType.boolean) {
        result[field.id] = _customValues[field.id] == true;
      } else if (field.dataType == FieldDataType.dropdown) {
        result[field.id] = _customValues[field.id]?.toString() ?? '';
      } else {
        final raw = _customTextCtrls[field.id]?.text.trim() ?? '';
        if (field.dataType == FieldDataType.integer ||
            field.dataType == FieldDataType.durationMinutes) {
          result[field.id] = int.tryParse(raw) ?? raw;
        } else if (field.dataType == FieldDataType.decimal ||
            field.dataType == FieldDataType.percentage) {
          result[field.id] = double.tryParse(raw) ?? raw;
        } else {
          result[field.id] = raw;
        }
      }
    }
    return result;
  }

  Future<void> _showAllocationDialog(
    WarEntity war,
    WarParticipant participant,
  ) async {
    final existing = await WarAllocationAndConfirmationService.instance
        .getPlayerAllocations(war.id, participant.playerId);
    final svc = WarAllocationAndConfirmationService.instance;
    bool allowed() =>
        mounted &&
        !widget.isPreviewMode &&
        war.acceptsUpdatesAt(DateTime.now()) &&
        SupabaseAuthService.instance.currentSession.userId ==
            participant.playerId;
    if (!allowed()) return;
    final fields = (await svc.getWarFieldConfigs(war.id))
        .where((f) => f.includeInWar && f.allocatable);
    final balances = await svc.balances(
      participant.playerId,
      war.kingdomNumber,
    );
    if (!mounted || !allowed()) return;
    final field = await showModalBottomSheet<WarFieldConfig>(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('اختر الرصيد المشارك'),
            subtitle: Text(
              'أكمل الرصيد في بياناتي أولاً. يُرسل الجزء المشارك فقط عند حفظ التحديث.',
            ),
          ),
          for (final f in fields)
            ListTile(
              title: Text(f.labelArabic),
              subtitle: Text(balances[f.fieldKey]?.toString() ?? 'غير مكتمل'),
              enabled: balances.containsKey(f.fieldKey),
              onTap: () => Navigator.pop(ctx, f),
            ),
        ],
      ),
    );
    if (!mounted || field == null || !allowed()) return;
    final total = balances[field.fieldKey]!;
    final previous = existing
        .where((a) => a.fieldKey == field.fieldKey)
        .firstOrNull;
    var percent = false;
    final keptCtrl = TextEditingController(
      text: previous != null && !previous.participateFull
          ? previous.keptOutsideAmount.toString()
          : '',
    );
    var participateFull = previous?.participateFull ?? true;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            final kept = participateFull
                ? 0.0
                : (double.tryParse(keptCtrl.text.trim()) ?? double.nan) *
                      (percent ? total / 100 : 1);
            final participating = (total - kept).clamp(0.0, double.infinity);
            final isValid =
                kept.isFinite &&
                kept >= 0 &&
                kept <= total &&
                (field.unitMode != 'count' || kept % 1 == 0) &&
                (!percent ||
                    participateFull ||
                    (double.tryParse(keptCtrl.text) ?? 101) <= 100);

            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('تخصيص المشاركة في الحرب'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'الكمية المشاركة = الكمية الكلية - الكمية المحتفظ بها خارج الحرب. لا يطلع المنسق على إجمالي مخزونك الخاص.',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      Text('${field.labelArabic} • $total'),
                      if (!participateFull)
                        SwitchListTile(
                          title: const Text('احتياطي بنسبة مئوية'),
                          value: percent,
                          onChanged: (v) => setDlgState(() {
                            percent = v;
                            keptCtrl.clear();
                          }),
                        ),
                      const SizedBox(height: 10),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: true,
                            label: Text('المشاركة بالكامل'),
                          ),
                          ButtonSegment(
                            value: false,
                            label: Text('الاحتفاظ بجزء'),
                          ),
                        ],
                        selected: {participateFull},
                        onSelectionChanged: (s) {
                          setDlgState(() {
                            participateFull = s.first;
                            errorMsg = null;
                          });
                        },
                      ),
                      if (!participateFull) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: keptCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'الجزء المحتفظ به خارج الحرب',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDlgState(() {}),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'النتيجة المشاركة المصرح بها: ${participating.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: isValid
                              ? AppColors.lightPrimary
                              : AppColors.statusDanger,
                        ),
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          errorMsg!,
                          style: const TextStyle(
                            color: AppColors.statusDanger,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      if (!allowed()) return;
                      if (!isValid) {
                        setDlgState(() {
                          errorMsg = 'الجزء المحتفظ به لا يمكن أن يتجاوز إجمالي المتاح.';
                        });
                        return;
                      }
                      await WarAllocationAndConfirmationService.instance
                          .savePlayerAllocation(
                            WarFieldAllocation(
                              warId: war.id,
                              playerId: participant.playerId,
                              fieldKey: field.fieldKey,
                              totalAvailable: total,
                              participateFull: participateFull,
                              keptOutsideAmount: kept,
                              updatedAtUtc: DateTime.now().toUtc(),
                            ),
                          );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم حفظ تخصيص المشاركة بنجاح.'),
                        ),
                      );
                    },
                    child: const Text('حفظ التخصيص'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    keptCtrl.dispose();
  }
}
