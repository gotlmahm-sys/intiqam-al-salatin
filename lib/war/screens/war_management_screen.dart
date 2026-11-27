import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../models/war_schedule_model.dart';
import '../services/offline_first_war_repository.dart';
import '../services/war_repository.dart';
import '../widgets/war_sync_badge.dart';
import '../war_stats_engine.dart';
import 'rally_timer_screen.dart';
import '../../calculators/training_calculator_screen.dart';
import '../../calculators/screens/healing_calculator_screen.dart';
import '../../calculators/screens/march_speedup_screen.dart';
import '../../calculators/screens/speedup_converter_screen.dart';
import '../../calculators/screens/calculation_records_screen.dart';
import '../widgets/opponent_tactical_alerts_card.dart';
import '../widgets/player_war_view.dart';

/// شاشة إدارة الحروب والإحصائيات التكتيكية المتكاملة
/// توفر واجهة شاملة للمنسق واللاعب:
/// 1. دورة حياة الحرب والقوالب
/// 2. المشاركون وربط الميزانيات المحجوزة
/// 3. الجداول الزمنية وحالات الإدخال (في الموعد، متأخر، موروث، تعديل منسق)
/// 4. ممالك الخصوم والمسيرات العسكرية
/// 5. محرك الإحصائيات وتحليل عنق الزجاجة (Bottleneck)
/// 6. المزامنة السحابية ورفع مرفقات المعارك (REQ-44, REQ-47)
class WarManagementScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final AppRole? overrideRole;
  final Set<AssistantPermission>? overrideAssistantPermissions;
  final WarRepository? repository;
  final CloudDataSyncService? syncService;
  final VoidCallback? onGlobalHome;
  final VoidCallback? onSectionHome;

  const WarManagementScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.overrideRole,
    this.overrideAssistantPermissions,
    this.repository,
    this.syncService,
    this.onGlobalHome,
    this.onSectionHome,
  });

  @override
  State<WarManagementScreen> createState() => _WarManagementScreenState();
}

class _WarManagementScreenState extends State<WarManagementScreen>
    with SingleTickerProviderStateMixin {
  late final WarRepository _repository;
  late final CloudDataSyncService _syncService;
  late TabController _tabController;

  List<WarEntity> _wars = [];
  WarEntity? _selectedWar;
  List<WarSnapshot> _snapshots = [];
  List<WarTemplate> _templates = [];
  List<WarParticipant> _participants = [];
  List<WarInterval> _intervals = [];
  List<WarEntry> _entries = [];
  List<WarOpponentKingdom> _opponents = [];
  List<CoordinatorAuditLog> _auditLogs = [];
  List<WarAttachment> _attachments = [];
  List<KingdomWarSchedule> _schedules = [];
  List<WarBuildingObjective> _objectives = [];
  List<PlayerObjectiveAssignment> _assignments = [];

  AppRole _currentRole = AppRole.player;
  Set<AssistantPermission> _assistantPermissions = {};
  bool _showAdvancedCoordinatorViewForPlayer = false;
  String _warFilterStatus = 'all';

  bool get _canCreateWar => RBACAuthorityManager.canCreateWar(_currentRole);
  bool get _canFreezeWar => RBACAuthorityManager.canFreezeWar(_currentRole);
  bool get _canManageOpponents => RBACAuthorityManager.canManageOpponents(
    role: _currentRole,
    assistantPermissions: _assistantPermissions,
  );
  bool get _canManageParticipants => RBACAuthorityManager.canManageParticipants(
    role: _currentRole,
    assistantPermissions: _assistantPermissions,
  );
  bool get _canReviewAndApprove => RBACAuthorityManager.canReviewAndApprove(
    role: _currentRole,
    assistantPermissions: _assistantPermissions,
  );

  bool _isLoading = true;
  bool _isSyncing = false;
  bool _createdRepositoryLocally = false;
  Timer? _countdownTimer;
  VoidCallback? _kingdomListener;

  @override
  void initState() {
    super.initState();
    if (widget.repository == null) {
      _repository = OfflineFirstWarRepository();
      _createdRepositoryLocally = true;
    } else {
      _repository = widget.repository!;
    }
    _syncService =
        widget.syncService ?? CloudDataSyncService(warRepo: _repository);
    _tabController = TabController(length: 6, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _initUserRole();
    _loadAllData();
    _startMarchTicker();

    _kingdomListener = () {
      if (mounted) {
        _initUserRole();
        _loadAllData();
      }
    };
    ActiveKingdomService.instance.addListener(_kingdomListener!);
  }

  Future<void> _initUserRole() async {
    if (widget.overrideRole != null) {
      if (mounted) {
        setState(() {
          _currentRole = widget.overrideRole!;
          _assistantPermissions = widget.overrideAssistantPermissions ?? {};
        });
      }
      return;
    }
    final kingdomService = ActiveKingdomService.instance;
    final role = kingdomService.hasActiveKingdom
        ? (kingdomService.activeRole ?? AppRole.player)
        : await SupabaseAuthService.instance.getEffectiveRole();

    final session = SupabaseAuthService.instance.currentSession;
    final perms = <AssistantPermission>{};
    if (kingdomService.hasActiveKingdom) {
      perms.addAll(kingdomService.activePermissions);
    } else {
      for (final r in session.rawRoles) {
        final p = AssistantPermissionExtension.fromKey(r);
        if (p != null) perms.add(p);
      }
    }
    if (mounted) {
      setState(() {
        _currentRole = role;
        _assistantPermissions = perms;
      });
    }
  }

  @override
  void dispose() {
    if (_kingdomListener != null) {
      ActiveKingdomService.instance.removeListener(_kingdomListener!);
      _kingdomListener = null;
    }
    _tabController.dispose();
    _countdownTimer?.cancel();
    if (_createdRepositoryLocally && _repository is OfflineFirstWarRepository) {
      _repository.dispose();
    }
    super.dispose();
  }

  void _startMarchTicker() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          _opponents.any((o) => o.marchStatus == MarchStatus.marching)) {
        setState(() {}); // refresh countdown
      }
    });
  }

  int? get _effectiveKingdomNumber =>
      ActiveKingdomService.instance.activeKingdomNumber;

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final kNum = _effectiveKingdomNumber;
    final wars = await _repository.getWars(kingdomNumber: kNum);
    final templates = await _repository.getTemplates();
    final schedules = await _repository.getWarSchedules();

    WarEntity? current = _selectedWar;
    if (current != null) {
      current = wars.firstWhere(
        (w) => w.id == current!.id,
        orElse: () => wars.isNotEmpty ? wars.first : current!,
      );
    } else if (wars.isNotEmpty) {
      current = wars.first;
    }

    if (mounted) {
      setState(() {
        _wars = wars;
        _templates = templates;
        _schedules = schedules;
        _selectedWar = current;
      });
      if (current != null) {
        await _loadWarDetails(current.id);
      } else {
        setState(() {
          _snapshots = [];
          _participants = [];
          _intervals = [];
          _entries = [];
          _opponents = [];
          _auditLogs = [];
          _attachments = [];
          _objectives = [];
          _assignments = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadWarDetails(String warId) async {
    final kNum = _effectiveKingdomNumber;
    final snaps = await _repository.getSnapshots(warId, kingdomNumber: kNum);
    final parts = await _repository.getParticipants(warId, kingdomNumber: kNum);
    final intervals = await _repository.getIntervals(
      warId,
      kingdomNumber: kNum,
    );
    final entries = await _repository.getEntries(warId, kingdomNumber: kNum);
    final opps = await _repository.getOpponents(warId, kingdomNumber: kNum);
    final logs = _currentRole == AppRole.player
        ? <CoordinatorAuditLog>[]
        : await _repository.getAuditLogs(warId, kingdomNumber: kNum);
    final atts = await _repository.getAttachments(warId, kingdomNumber: kNum);
    final objs = await _repository.getObjectives(warId, kingdomNumber: kNum);
    final assigns = await _repository.getObjectiveAssignments(
      warId,
      kingdomNumber: kNum,
    );

    // حماية الخصوصية: إخفاء مسودات اللاعبين الآخرين غير المعتمدة عن اللاعب العادي
    final filteredEntries = _currentRole == AppRole.player
        ? entries.where((e) {
            final myUid = SupabaseAuthService.instance.currentSession.userId;
            if (e.playerId == myUid) return true;
            return e.isApproved ||
                e.syncStatus == EntrySyncStatus.authoritativeApproved;
          }).toList()
        : entries;

    if (mounted) {
      setState(() {
        _snapshots = snaps;
        _participants = parts;
        _intervals = intervals;
        _entries = filteredEntries;
        _opponents = opps;
        _auditLogs = logs;
        _attachments = atts;
        _objectives = objs;
        _assignments = assigns;
        _isLoading = false;
      });
    }
  }

  // ------------------------- Cloud Sync & Attachment Actions (REQ-44, REQ-47) -------------------------

  Future<void> _syncWarsWithCloud() async {
    setState(() => _isSyncing = true);
    try {
      if (_repository is OfflineFirstWarRepository) {
        final res = await _repository.syncAll();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                res.success
                    ? (res.pushedWarsCount > 0 || res.pulledWarsCount > 0
                          ? 'تمت مزامنة المعارك بنجاح (${res.pushedWarsCount} رفع، ${res.pulledWarsCount} جلب).'
                          : res.message)
                    : res.message,
              ),
              backgroundColor: res.success
                  ? AppColors.statusSuccess
                  : Colors.redAccent,
            ),
          );
        }
      } else {
        final count = await _syncService.syncWars();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _syncService.isCloudAvailable
                    ? 'تمت مزامنة $count معركة بنجاح مع السحابة.'
                    : 'تم حفظ $count معركة محلياً (وضع عدم الاتصال).',
              ),
              backgroundColor: AppColors.statusSuccess,
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        await _loadAllData();
        setState(() => _isSyncing = false);
      }
    }
  }

  void _showUploadAttachmentDialog() {
    if (_selectedWar == null) return;
    final fileNameController = TextEditingController(
      text: 'report_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    final sizeKbController = TextEditingController(text: '250');
    String selectedMime = 'image/png';
    bool isUploading = false;
    String? uploadError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.attachment, color: AppColors.primaryGold),
                SizedBox(width: 8),
                Text('رفع تقرير / مرفق المعركة'),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'الحد الأقصى المسموح به للمرفق هو 5 ميجابايت (REQ-47 / REQ-43).',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('attachment_filename_input'),
                    controller: fileNameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم الملف والمرفق',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedMime,
                    decoration: const InputDecoration(
                      labelText: 'نوع المرفق',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'image/png',
                        child: Text('صورة PNG (لقطة شاشة)'),
                      ),
                      DropdownMenuItem(
                        value: 'image/jpeg',
                        child: Text('صورة JPEG'),
                      ),
                      DropdownMenuItem(
                        value: 'application/pdf',
                        child: Text('مستند تقرير PDF'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedMime = val);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('attachment_size_kb_input'),
                    controller: sizeKbController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'حجم الملف التقديري (كيلوبايت KB)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (uploadError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      uploadError!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (isUploading) ...[
                    const SizedBox(height: 12),
                    const Center(child: CircularProgressIndicator()),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton.icon(
                key: const Key('confirm_upload_attachment_btn'),
                icon: const Icon(Icons.cloud_upload),
                label: const Text('تأكيد ورفع'),
                onPressed: isUploading
                    ? null
                    : () async {
                        final sizeKb =
                            int.tryParse(sizeKbController.text.trim()) ?? 100;
                        final sizeBytes = sizeKb * 1024;
                        // الفحص الصارم لحد 5 ميجابايت
                        const maxAllowed = 5 * 1024 * 1024;
                        if (sizeBytes > maxAllowed) {
                          setDialogState(() {
                            uploadError = 'حجم الملف يتجاوز الحد الأقصى المسموح به (5 ميجابايت).';
                          });
                          return;
                        }

                        setDialogState(() {
                          isUploading = true;
                          uploadError = null;
                        });

                        final fileName =
                            fileNameController.text.trim().isNotEmpty
                            ? fileNameController.text.trim()
                            : 'attachment_${DateTime.now().millisecondsSinceEpoch}.png';

                        final dummyBytes = Uint8List(sizeBytes);
                        final messenger = ScaffoldMessenger.of(this.context);

                        try {
                          final publicUrl = await _syncService
                              .uploadWarAttachment(
                                warId: _selectedWar!.id,
                                fileName: fileName,
                                fileBytes: dummyBytes,
                                mimeType: selectedMime,
                              );

                          final attachment = WarAttachment(
                            id: 'att_${DateTime.now().millisecondsSinceEpoch}',
                            warId: _selectedWar!.id,
                            fileName: fileName,
                            fileUrl: publicUrl ?? 'local://$fileName',
                            fileSizeBytes: sizeBytes,
                            mimeType: selectedMime,
                            uploadedAt: DateTime.now(),
                            uploadedBy: 'coordinator_admin',
                          );

                          await _repository.saveAttachment(attachment);

                          if (ctx.mounted) Navigator.pop(ctx);
                          if (!mounted) return;
                          await _loadWarDetails(_selectedWar!.id);
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('تم رفع وحفظ مرفق المعركة بنجاح.'),
                              backgroundColor: AppColors.statusSuccess,
                            ),
                          );
                        } catch (e) {
                          setDialogState(() {
                            isUploading = false;
                            uploadError = 'فشل الرفع: $e';
                          });
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------- Helper Test Actions -------------------------

  void _switchToCoordinatorTestMode() {
    setState(() {
      _currentRole = AppRole.coordinator;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم تفعيل دور «منسق المملكة» بنجاح للاختبار والتجربة.'),
        backgroundColor: Colors.teal,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _switchToPlayerTestMode() {
    setState(() {
      _currentRole = AppRole.player;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تمت العودة إلى دور «لاعب».'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  /// تهيئة معركة تجريبية معزولة لاختبار الإدخال والاستهلاك والاعتماد والخصم دون مساس بالبيانات الحقيقية
  Future<void> _setupDemoWar() async {
    setState(() => _isLoading = true);
    final demoId = 'war_demo_${DateTime.now().millisecondsSinceEpoch}';
    final demoWar = WarEntity(
      id: demoId,
      title: 'معركة تجريبية معزولة (اختبار النظام)',
      warType: WarType.speedupsAndResources,
      status: WarStatus.active,
      opponentKingdomNumber: 999,
      startTime: DateTime.now().subtract(const Duration(hours: 2)),
      durationHours: 4,
      updateCount: 4,
      graceMinutes: 15,
      entryMode: EntryMode.afterInterval,
      coordinatorInstructions: 'معركة تجريبية معزولة لاختبار إدخال الفترات ودورة استهلاك الموارد واعتمادها بأمان.',
    );

    // 1. حفظ الحرب
    await _repository.saveWar(demoWar, callerRole: AppRole.coordinator);
    await _repository.generateDefaultIntervals(demoWar);

    // 2. إضافة مشاركين تجريبيين
    final p1 = WarParticipant(
      id: 'part_${demoId}_1',
      warId: demoId,
      playerId: 'player_test_alpha',
      playerName: 'فارس المملكة (اختبار)',
      baselineArmy: 2000000,
      participationBudgetPct: 60.0,
      lockedBaselineSpeedups: 800.0,
      lockedBaselineCoins: 300.0,
      lockedBaselineResources: 50.0,
      isExternal: false,
    );
    final p2 = WarParticipant(
      id: 'part_${demoId}_2',
      warId: demoId,
      playerId: 'player_test_beta',
      playerName: 'صقر الصحراء (تعزيز خارجي)',
      baselineArmy: 1200000,
      participationBudgetPct: 40.0,
      lockedBaselineSpeedups: 400.0,
      lockedBaselineCoins: 150.0,
      lockedBaselineResources: 30.0,
      isExternal: true,
    );
    await _repository.saveParticipant(p1);
    await _repository.saveParticipant(p2);

    // 3. جلب الفترات المولدة وإضافة إدخالات تجريبية
    final intervals = await _repository.getIntervals(demoId);
    if (intervals.isNotEmpty) {
      final firstInterval = intervals.first;
      final e1 = WarEntry(
        id: 'entry_${demoId}_1',
        warId: demoId,
        intervalId: firstInterval.id,
        playerId: p1.playerId,
        intervalNumber: firstInterval.intervalNumber,
        recordedAt: DateTime.now(),
        entrySource: EntrySource.onTime,
        armyLost: 45000,
        armyHealed: 30000,
        armyAdded: 0,
        speedupsUsed: 60.0,
        coinsUsed: 25.0,
        resourcesUsed: 12.0,
      );
      final e2 = WarEntry(
        id: 'entry_${demoId}_2',
        warId: demoId,
        intervalId: firstInterval.id,
        playerId: p2.playerId,
        intervalNumber: firstInterval.intervalNumber,
        recordedAt: DateTime.now(),
        entrySource: EntrySource.onTime,
        armyLost: 20000,
        armyHealed: 15000,
        armyAdded: 0,
        speedupsUsed: 30.0,
        coinsUsed: 10.0,
        resourcesUsed: 6.0,
      );
      await _repository.saveEntry(e1);
      await _repository.saveEntry(e2);
    }

    // 4. خصم افتراضي
    final opp = WarOpponentKingdom(
      id: 'opp_$demoId',
      warId: demoId,
      kingdomNumber: 999,
      leaderName: 'التحالف المعادي التجريبي',
      allianceTag: 'TEST',
    );
    await _repository.saveOpponent(opp);

    // التبديل تلقائياً لدور المنسق
    _currentRole = AppRole.coordinator;
    _selectedWar = demoWar;
    await _loadAllData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تمت تهيئة المعركة التجريبية المعزولة بنجاح مع المشاركين والفترات. يمكنك الآن تجربة الإدخال أو المعاينة أو الاعتماد الفوري.',
          ),
          backgroundColor: AppColors.statusSuccess,
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  /// حذف معركة الاختبار وتنظيف جميع بياناتها
  Future<void> _deleteDemoWar(String warId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف معركة الاختبار'),
          content: const Text(
            'هل أنت متأكد من رغبتك في حذف معركة الاختبار وتنظيف بياناتها بالكامل؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              child: const Text('حذف وتنظيف'),
            ),
          ],
        ),
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);
    await _repository.deleteWar(warId, kingdomNumber: _effectiveKingdomNumber);
    if (_selectedWar?.id == warId) {
      _selectedWar = null;
    }
    await _loadAllData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تنظيف وحذف معركة الاختبار بنجاح.')),
      );
    }
  }

  /// إضافة مشاركين تجريبيين للاختبار السريع في الحرب الحالية
  Future<void> _addTestParticipants() async {
    if (_selectedWar == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final p1 = WarParticipant(
      id: 'part_quick_${now}_1',
      warId: _selectedWar!.id,
      playerId: 'test_player_quick_1',
      playerName: 'فارس القلعة (اختبار)',
      baselineArmy: 1800000,
      participationBudgetPct: 50.0,
      lockedBaselineSpeedups: 600.0,
      lockedBaselineCoins: 200.0,
      lockedBaselineResources: 40.0,
      isExternal: false,
    );
    final p2 = WarParticipant(
      id: 'part_quick_${now}_2',
      warId: _selectedWar!.id,
      playerId: 'test_player_quick_2',
      playerName: 'صقر الصحراء (تعزيز)',
      baselineArmy: 1000000,
      participationBudgetPct: 50.0,
      lockedBaselineSpeedups: 300.0,
      lockedBaselineCoins: 100.0,
      lockedBaselineResources: 20.0,
      isExternal: true,
    );

    if (!_participants.any((p) => p.playerId == p1.playerId)) {
      await _repository.saveParticipant(p1);
    }
    if (!_participants.any((p) => p.playerId == p2.playerId)) {
      await _repository.saveParticipant(p2);
    }

    if (mounted) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت إضافة مشاركين تجريبيين بنجاح.')),
      );
    }
  }

  // ------------------------- Dialogs & Actions -------------------------

  void _showCreateWarDialog() {
    if (!_canCreateWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('هذه العملية مخصصة لمنسقي المملكة وصاحب المملكة فقط.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final titleController = TextEditingController(text: 'معركة المملكة');
    final kingdomController = TextEditingController(text: '750');
    final durationController = TextEditingController(text: '4');
    final updatesController = TextEditingController(text: '4');
    final graceController = TextEditingController(text: '10');
    final instructionsController = TextEditingController(
      text: 'يرجى الالتزام بمواعيد إدخال الجيش',
    );

    var selectedType = WarType.speedupsOnly;
    var selectedCategory = WarCategory.kingdomWar;
    var selectedEntryMode = EntryMode.afterInterval;
    var selectedFrequency = WarSubmissionFrequency.perInterval;
    var currentReqFields = Set<String>.from(
      WarCategoryRules.getConfig(selectedCategory).requiredFields,
    );
    var currentOptFields = <String>{
      'army_added',
      'coins',
      'resources',
    }.difference(currentReqFields);
    WarTemplate? selectedTemplate;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('إنشاء معركة جديدة'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_templates.isNotEmpty) ...[
                        DropdownButtonFormField<WarTemplate>(
                          decoration: const InputDecoration(
                            labelText: 'استيراد من قالب منسق (اختياري)',
                            border: OutlineInputBorder(),
                          ),
                          initialValue: selectedTemplate,
                          items: _templates.map((t) {
                            return DropdownMenuItem(
                              value: t,
                              child: Text('${t.name} (${t.warType.label})'),
                            );
                          }).toList(),
                          onChanged: (tpl) {
                            if (tpl != null) {
                              setDialogState(() {
                                selectedTemplate = tpl;
                                selectedType = tpl.warType;
                                durationController.text = tpl.durationHours
                                    .toString();
                                updatesController.text = tpl.updateCount
                                    .toString();
                                graceController.text = tpl.graceMinutes
                                    .toString();
                                selectedEntryMode = tpl.entryMode;
                                instructionsController.text =
                                    tpl.playerInstructions;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        key: const Key('new_war_title_input'),
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'عنوان الحرب',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WarCategory>(
                        key: const Key('new_war_category_dropdown'),
                        initialValue: selectedCategory,
                        decoration: const InputDecoration(
                          labelText: 'نوع وتصنيف الحرب',
                          border: OutlineInputBorder(),
                        ),
                        items: WarCategory.values.map((cat) {
                          return DropdownMenuItem(
                            value: cat,
                            child: Text(cat.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() {
                              selectedCategory = val;
                              currentReqFields = Set<String>.from(
                                WarCategoryRules.getConfig(val).requiredFields,
                              );
                              currentOptFields = {
                                'army_lost',
                                'army_healed',
                                'army_added',
                                'speedups',
                                'coins',
                                'resources',
                              }.difference(currentReqFields);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color:
                              WarCategoryRules.isRuleConfirmed(selectedCategory)
                              ? Colors.teal.withValues(alpha: 0.15)
                              : Colors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color:
                                WarCategoryRules.isRuleConfirmed(
                                  selectedCategory,
                                )
                                ? Colors.teal
                                : Colors.amber,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              WarCategoryRules.isRuleConfirmed(selectedCategory)
                                  ? Icons.verified
                                  : Icons.help_outline,
                              size: 16,
                              color:
                                  WarCategoryRules.isRuleConfirmed(
                                    selectedCategory,
                                  )
                                  ? Colors.tealAccent
                                  : Colors.amber,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    WarCategoryRules.isRuleConfirmed(
                                          selectedCategory,
                                        )
                                        ? 'قاعدة معتمدة ومؤكدة'
                                        : 'قاعدة تحتاج إلى تحديد إضافي',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color:
                                          WarCategoryRules.isRuleConfirmed(
                                            selectedCategory,
                                          )
                                          ? Colors.tealAccent
                                          : Colors.amber,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    selectedCategory.description,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WarType>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(
                          labelText: 'مصدر العلاج والموارد الحاكمة',
                          border: OutlineInputBorder(),
                        ),
                        items: WarType.values.map((t) {
                          return DropdownMenuItem(
                            value: t,
                            child: Text(t.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null)
                            setDialogState(() => selectedType = val);
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: durationController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'المدة (ساعات)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: updatesController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'عدد الإدخالات',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: graceController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'السماح (دقائق)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        key: const Key('new_war_kingdom_input'),
                        controller: kingdomController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'رقم مملكة الخصم الأولية',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WarSubmissionFrequency>(
                        key: const Key('new_war_submission_frequency_dropdown'),
                        initialValue: selectedFrequency,
                        decoration: const InputDecoration(
                          labelText: 'توقيت وتكرار طلب بيانات اللاعبين',
                          border: OutlineInputBorder(),
                        ),
                        items: WarSubmissionFrequency.values.map((f) {
                          return DropdownMenuItem(
                            value: f,
                            child: Text(f.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null)
                            setDialogState(() => selectedFrequency = val);
                        },
                      ),
                      const SizedBox(height: 10),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'الحقول الإلزامية المطلوبة من اللاعبين:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children:
                            [
                              ('army_lost', 'الجيش المفقود'),
                              ('army_healed', 'الجيش المعالج'),
                              ('army_added', 'الجيش المضاف'),
                              ('speedups', 'التسريعات'),
                              ('coins', 'العملات'),
                              ('resources', 'الموارد'),
                            ].map((fld) {
                              final isReq = currentReqFields.contains(fld.$1);
                              return FilterChip(
                                label: Text(fld.$2),
                                selected: isReq,
                                selectedColor: Colors.amber.withValues(
                                  alpha: 0.3,
                                ),
                                onSelected: (selected) {
                                  setDialogState(() {
                                    if (selected) {
                                      currentReqFields.add(fld.$1);
                                      currentOptFields.remove(fld.$1);
                                    } else {
                                      currentReqFields.remove(fld.$1);
                                      currentOptFields.add(fld.$1);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: instructionsController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'تعليمات المنسق للمشاركين',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('pre_creation_summary_card'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.teal.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.teal),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.analytics_outlined,
                                  color: Colors.tealAccent,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'ملخص تخطيط الحرب التلقائي قبل الإنشاء:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: Colors.tealAccent,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '• وقت البداية: ${WarStatsEngine.formatDateShort(DateTime.now())}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• وقت النهاية المحسوب: بعد ${durationController.text} ساعات (${WarStatsEngine.formatDateShort(DateTime.now().add(Duration(hours: int.tryParse(durationController.text.trim()) ?? 4)))})',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• الفترات الإحصائية: ${updatesController.text} فترات (مدة كل فترة ${((int.tryParse(durationController.text.trim()) ?? 4) * 60 / (int.tryParse(updatesController.text.trim()) ?? 4)).toStringAsFixed(0)} دقيقة)',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• فترة السماح الإضافية: ${graceController.text} دقيقة بعد نهاية كل فترة',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• الحقول الإلزامية: ${currentReqFields.map((k) => WarCategoryRules.fieldLabel(k)).join(', ')}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.amberAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton.icon(
                    key: const Key('war_create_clear_fields_btn'),
                    onPressed: () {
                      setDialogState(() {
                        durationController.text = '0';
                        updatesController.text = '0';
                        graceController.text = '0';
                        kingdomController.text = '0';
                      });
                    },
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text(
                      'تصفير الأرقام',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    key: const Key('confirm_create_war_btn'),
                    onPressed: () async {
                      final activeKd = ActiveKingdomService.instance;
                      final currentUid =
                          SupabaseAuthService.instance.currentSession.userId;
                      final newWar = WarEntity(
                        id: 'war_${DateTime.now().millisecondsSinceEpoch}',
                        title: titleController.text.trim().isEmpty
                            ? 'معركة المملكة'
                            : titleController.text.trim(),
                        warType: selectedType,
                        category: selectedCategory,
                        status: WarStatus.active,
                        kingdomNumber: activeKd.activeKingdomNumber,
                        kingdomId: activeKd.activeKingdomId,
                        coordinatorId: currentUid.isNotEmpty
                            ? currentUid
                            : 'coordinator_admin',
                        opponentKingdomNumber:
                            int.tryParse(kingdomController.text.trim()) ?? 750,
                        startTime: DateTime.now(),
                        durationHours:
                            int.tryParse(durationController.text.trim()) ?? 4,
                        updateCount:
                            int.tryParse(updatesController.text.trim()) ?? 4,
                        graceMinutes:
                            int.tryParse(graceController.text.trim()) ?? 10,
                        entryMode: selectedEntryMode,
                        coordinatorInstructions: instructionsController.text
                            .trim(),
                        templateId: selectedTemplate?.id,
                        requiredFields: currentReqFields.toList(),
                        optionalFields: currentOptFields.toList(),
                        submissionFrequency: selectedFrequency,
                      );

                      try {
                        await _repository.saveWar(
                          newWar,
                          callerRole: _currentRole,
                          kingdomNumber: _effectiveKingdomNumber,
                          requireOnlineConfirmation: true,
                        );
                      } on OnlineFirstSyncException catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تنبيه: لا يوجد اتصال بالخادم؛ تم حفظ المعركة كمسودة محلية فقط.',
                              ),
                              backgroundColor: Colors.orange,
                            ),
                          );
                        }
                      }
                      await _repository.generateDefaultIntervals(newWar);

                      // تهيئة أهداف ومعالم افتراضية بحسب تصنيف الحرب
                      final nowMs = DateTime.now().millisecondsSinceEpoch;
                      if (selectedCategory == WarCategory.palaceWar ||
                          selectedCategory == WarCategory.kingdomWar) {
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_palace_atk_$nowMs',
                            warId: newWar.id,
                            name: 'هجوم القصر الملكي',
                            type: ObjectiveType.palace,
                            role: ObjectiveRole.attack,
                            status: ObjectiveStatus.active,
                            instructions: 'التركيز على تفريغ تعزيزات الخصم وكسر التحصينات',
                            createdAt: DateTime.now(),
                          ),
                        );
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_palace_def_$nowMs',
                            warId: newWar.id,
                            name: 'دفاع القصر وتثبيت الحامية',
                            type: ObjectiveType.palace,
                            role: ObjectiveRole.defense,
                            status: ObjectiveStatus.active,
                            instructions: 'إرسال المشاة والدفاع وتثبيت الحصون',
                            createdAt: DateTime.now(),
                          ),
                        );
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_light_e_$nowMs',
                            warId: newWar.id,
                            name: 'منارة القصر الشرقية',
                            type: ObjectiveType.lighthouse,
                            role: ObjectiveRole.rally,
                            status: ObjectiveStatus.contested,
                            instructions:
                                'السيطرة على المنارة لتقليل ضرر قذاف العدو',
                            createdAt: DateTime.now(),
                          ),
                        );
                      } else if (selectedCategory == WarCategory.pyramidWar) {
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_pyramid_$nowMs',
                            warId: newWar.id,
                            name: 'هرم القوة العظمى',
                            type: ObjectiveType.pyramidTarget,
                            role: ObjectiveRole.attack,
                            status: ObjectiveStatus.active,
                            instructions: 'السيطرة على قلب الهرم وجمع النقاط',
                            createdAt: DateTime.now(),
                          ),
                        );
                      } else if (selectedCategory == WarCategory.relicsWar) {
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_relic_$nowMs',
                            warId: newWar.id,
                            name: 'الآثار القديمة المقدسة',
                            type: ObjectiveType.relicTarget,
                            role: ObjectiveRole.rally,
                            status: ObjectiveStatus.active,
                            instructions: 'حشد القوات لاحتلال الآثار',
                            createdAt: DateTime.now(),
                          ),
                        );
                      }

                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        _selectedWar = newWar;
                        await _loadAllData();
                      }
                    },
                    child: const Text('إنشاء وتوليد الفترات'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddParticipantDialog() {
    if (_selectedWar == null) return;
    if (!_canManageParticipants) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('غير مصرح لك بإضافة أو تعديل مشاركي الحرب.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final nameController = TextEditingController();
    final aliasController = TextEditingController();
    final uidController = TextEditingController();
    final armyController = TextEditingController(text: '1500000');
    final speedupController = TextEditingController(text: '1200');
    final coinsController = TextEditingController(text: '500');
    final resController = TextEditingController(text: '80');
    final budgetPctController = TextEditingController(text: '50');
    var isExternal = false;

    showDialog(
      context: context,
      builder: (ctx) {
        String? errorMessage;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('إضافة مشارك وتثبيت لقطة الميزانية'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'بيانات المشارك ورصيد الميزانية',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('participant_clear_fields_btn'),
                            onPressed: () {
                              setDialogState(() {
                                armyController.text = '0';
                                budgetPctController.text = '0';
                                speedupController.text = '0';
                                coinsController.text = '0';
                                resController.text = '0';
                                aliasController.clear();
                                errorMessage = null;
                              });
                            },
                            icon: const Icon(Icons.refresh, size: 14),
                            label: const Text(
                              'تصفير الأرقام',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (errorMessage != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.redAccent),
                          ),
                          child: Text(
                            errorMessage!,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      TextFormField(
                        key: const Key('participant_name_input'),
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم اللاعب / القلعة (الاسم الحقيقي)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('participant_custom_alias_input'),
                        controller: aliasController,
                        decoration: const InputDecoration(
                          labelText: 'الاسم التكتيكي المخصص (اسم مستعار للحرب - اختياري)',
                          hintText: 'يظهر للعامة والخصوم لحماية هوية اللاعب التكتيكية',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('participant_uid_input'),
                        controller: uidController,
                        decoration: const InputDecoration(
                          labelText: 'معرف اللاعب (UID)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: armyController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'خط الأساس الأولي للجيش',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: budgetPctController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'نسبة مشاركة اللاعب (%)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: speedupController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'ساعات التسريع',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: coinsController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'العملات',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: resController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الموارد الأولية (مليون)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        title: const Text('لاعب خارجي (تعزيز حليف)'),
                        subtitle: const Text(
                          'فصل بياناته عن إحصائية المملكة الأساسية',
                        ),
                        value: isExternal,
                        onChanged: (val) =>
                            setDialogState(() => isExternal = val),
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
                    key: const Key('confirm_add_participant_btn'),
                    onPressed: () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty) {
                        setDialogState(
                          () =>
                              errorMessage = 'يرجى إدخال اسم اللاعب أو القلعة.',
                        );
                        return;
                      }

                      final rawUid = uidController.text.trim();
                      final targetUid = rawUid.isEmpty
                          ? 'uid_${DateTime.now().millisecondsSinceEpoch}'
                          : rawUid;

                      // 1. التحقق من عدم التكرار بالمعرف
                      if (_participants.any(
                        (p) =>
                            p.playerId.toLowerCase() == targetUid.toLowerCase(),
                      )) {
                        setDialogState(() {
                          errorMessage =
                              'اللاعب ذو المعرف ($targetUid) مضاف بالفعل إلى هذه المعركة!\nلا يمكن تكرار إضافة نفس اللاعب منعاً لمضاعفة احتساب الجيش والاستهلاك.';
                        });
                        return;
                      }

                      // 2. التحقق من عدم التكرار بالاسم
                      if (_participants.any(
                        (p) => p.playerName.toLowerCase() == name.toLowerCase(),
                      )) {
                        setDialogState(() {
                          errorMessage =
                              'يوجد لاعب مسجل بنفس الاسم ($name) في هذه المعركة!';
                        });
                        return;
                      }

                      final army =
                          int.tryParse(armyController.text.trim()) ?? 0;
                      final budget =
                          double.tryParse(budgetPctController.text.trim()) ??
                          0.0;
                      final spd =
                          double.tryParse(speedupController.text.trim()) ?? 0.0;
                      final coins =
                          double.tryParse(coinsController.text.trim()) ?? 0.0;
                      final res =
                          double.tryParse(resController.text.trim()) ?? 0.0;

                      if (army < 0 ||
                          budget < 0 ||
                          spd < 0 ||
                          coins < 0 ||
                          res < 0) {
                        setDialogState(
                          () => errorMessage = 'لا يُسمح بإدخال قيم سالبة في لقطة الجيش أو الميزانية.',
                        );
                        return;
                      }

                      final alias = aliasController.text.trim();
                      final part = WarParticipant(
                        id: 'part_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        playerId: targetUid,
                        playerName: name,
                        baselineArmy: army,
                        participationBudgetPct: budget,
                        lockedBaselineSpeedups: spd,
                        lockedBaselineCoins: coins,
                        lockedBaselineResources: res,
                        isExternal: isExternal,
                        customAlias: alias.isNotEmpty ? alias : null,
                      );

                      await _repository.saveParticipant(part);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        await _loadWarDetails(_selectedWar!.id);
                      }
                    },
                    child: const Text('تأكيد وحفظ اللقطة'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddEntryDialog(WarInterval interval, WarParticipant participant) {
    final currentUserId = SupabaseAuthService.instance.currentSession.userId;
    final isSelf =
        currentUserId.isNotEmpty &&
        (participant.playerId == currentUserId ||
            participant.playerName ==
                SupabaseAuthService.instance.currentSession.displayName);
    final canInput =
        isSelf ||
        RBACAuthorityManager.canInputOnBehalf(
          role: _currentRole,
          assistantPermissions: _assistantPermissions,
        );

    if (!canInput && _currentRole == AppRole.player) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكنك تسجيل بيانات نيابة عن لاعب آخر دون صلاحية تفويض صريحة.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final lostController = TextEditingController(text: '50000');
    final healedController = TextEditingController(text: '20000');
    final addedController = TextEditingController(text: '0');
    final speedupsController = TextEditingController(text: '30');
    final coinsController = TextEditingController(text: '0');
    final resController = TextEditingController(text: '5');
    var isCoordinatorOverride = false;
    final reasonController = TextEditingController();

    // التحقق هل نحن في الموعد أم متأخر
    final now = DateTime.now();
    var defaultSource = EntrySource.onTime;
    if (now.isAfter(interval.graceCloseTime)) {
      defaultSource = EntrySource.late;
    }
    final war = _selectedWar;
    final reqFields =
        war?.requiredFields ?? ['army_lost', 'army_healed', 'speedups'];
    final optFields =
        war?.optionalFields ?? ['army_added', 'coins', 'resources'];
    final isCoordinator =
        _currentRole == AppRole.coordinator ||
        _currentRole == AppRole.kingdomOwner ||
        _currentRole == AppRole.owner;

    bool showField(String key) {
      if (isCoordinator) return true;
      return reqFields.contains(key) || optFields.contains(key);
    }

    bool isFieldRequired(String key) => reqFields.contains(key);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: Text(
                  'إدخال فترة #${interval.intervalNumber} - ${participant.playerName}',
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: defaultSource == EntrySource.onTime
                              ? Colors.green.withValues(alpha: 0.1)
                              : Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              defaultSource == EntrySource.onTime
                                  ? Icons.check_circle_outline
                                  : Icons.alarm,
                              color: defaultSource == EntrySource.onTime
                                  ? Colors.green
                                  : Colors.orange,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'الحالة الزمنية: ${defaultSource.label}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: defaultSource == EntrySource.onTime
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (showField('army_lost')) ...[
                        TextFormField(
                          controller: lostController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الجيش المفقود (الخسائر)${isFieldRequired('army_lost') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('army_healed')) ...[
                        TextFormField(
                          controller: healedController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الجيش المعالج${isFieldRequired('army_healed') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('army_added')) ...[
                        TextFormField(
                          controller: addedController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الجيش المضاف (تدريب/تعزيز)${isFieldRequired('army_added') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('speedups') || showField('coins')) ...[
                        Row(
                          children: [
                            if (showField('speedups'))
                              Expanded(
                                child: TextFormField(
                                  controller: speedupsController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText:
                                        'التسريعات (ساعة)${isFieldRequired('speedups') ? ' * (إلزامي)' : ' (اختياري)'}',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            if (showField('speedups') && showField('coins'))
                              const SizedBox(width: 8),
                            if (showField('coins'))
                              Expanded(
                                child: TextFormField(
                                  controller: coinsController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText:
                                        'العملات${isFieldRequired('coins') ? ' * (إلزامي)' : ' (اختياري)'}',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('resources')) ...[
                        TextFormField(
                          controller: resController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الموارد المستهلكة (مليون)${isFieldRequired('resources') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      SwitchListTile(
                        title: const Text('تعديل بديل بواسطة المنسق'),
                        value: isCoordinatorOverride,
                        onChanged: (val) =>
                            setDialogState(() => isCoordinatorOverride = val),
                      ),
                      if (isCoordinatorOverride) ...[
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: reasonController,
                          decoration: const InputDecoration(
                            labelText: 'سبب التعديل والتوثيق',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton.icon(
                    key: const Key('entry_clear_fields_btn'),
                    onPressed: () {
                      setDialogState(() {
                        lostController.text = '0';
                        healedController.text = '0';
                        addedController.text = '0';
                        speedupsController.text = '0';
                        coinsController.text = '0';
                        resController.text = '0';
                      });
                    },
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text(
                      'تصفير الأرقام',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      if (isFieldRequired('army_lost') &&
                          lostController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل الجيش المفقود إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('army_healed') &&
                          healedController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل الجيش المعالج إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('speedups') &&
                          speedupsController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل التسريعات إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('coins') &&
                          coinsController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل العملات إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('resources') &&
                          resController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل الموارد إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }

                      final source = isCoordinatorOverride
                          ? EntrySource.coordinatorOverride
                          : defaultSource;

                      final isApprover =
                          _canReviewAndApprove || isCoordinatorOverride;
                      final currentUid =
                          SupabaseAuthService.instance.currentSession.userId;
                      final entry = WarEntry(
                        id: 'entry_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        intervalId: interval.id,
                        playerId: participant.playerId,
                        intervalNumber: interval.intervalNumber,
                        recordedAt: DateTime.now(),
                        entrySource: source,
                        armyLost: int.tryParse(lostController.text.trim()) ?? 0,
                        armyHealed:
                            int.tryParse(healedController.text.trim()) ?? 0,
                        armyAdded:
                            int.tryParse(addedController.text.trim()) ?? 0,
                        speedupsUsed:
                            double.tryParse(speedupsController.text.trim()) ??
                            0.0,
                        coinsUsed:
                            double.tryParse(coinsController.text.trim()) ?? 0.0,
                        resourcesUsed:
                            double.tryParse(resController.text.trim()) ?? 0.0,
                        overrideReason: isCoordinatorOverride
                            ? reasonController.text.trim()
                            : null,
                        coordinatorId: isCoordinatorOverride
                            ? _selectedWar!.coordinatorId
                            : null,
                        isApproved: isApprover,
                        approvedBy: isApprover ? currentUid : null,
                        approvedAt: isApprover ? DateTime.now().toUtc() : null,
                        syncStatus: isApprover
                            ? EntrySyncStatus.authoritativeApproved
                            : EntrySyncStatus.synced,
                      );

                      await _repository.saveEntry(entry);

                      // تسجيل لقطة تدقيق إذا كان تعديل منسق
                      if (isCoordinatorOverride) {
                        final audit = CoordinatorAuditLog(
                          id: 'log_${DateTime.now().millisecondsSinceEpoch}',
                          warId: _selectedWar!.id,
                          coordinatorId: _selectedWar!.coordinatorId,
                          action:
                              'إدخال بديل للفترة #${interval.intervalNumber}',
                          targetPlayerId: participant.playerId,
                          fieldChanged: 'army_lost / healed / speedups',
                          oldValue: 'لا يوجد أو سابق',
                          newValue:
                              'فقد ${entry.armyLost} | علاج ${entry.armyHealed}',
                          reason: reasonController.text.trim().isEmpty
                              ? 'إدخال نيابة عن اللاعب'
                              : reasonController.text.trim(),
                          timestamp: DateTime.now(),
                        );
                        await _repository.logCoordinatorAction(audit);
                      }

                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        await _loadWarDetails(_selectedWar!.id);
                      }
                    },
                    child: const Text('حفظ الإدخال'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddOpponentDialog() {
    if (_selectedWar == null) return;
    if (!_canManageOpponents) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('غير مصرح لك بإضافة أو تعديل ممالك الخصوم.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final kdController = TextEditingController(text: '751');
    final leaderController = TextEditingController(text: 'قائد الحلف المعادي');
    final tagController = TextEditingController(text: 'WAR');
    var infantry = 5;
    var archers = 5;
    var cavalry = 5;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('إضافة مملكة خصم'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: kdController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'رقم المملكة (#)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: leaderController,
                        decoration: const InputDecoration(
                          labelText: 'اسم قائد الخصم أو القلعة',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: tagController,
                        decoration: const InputDecoration(
                          labelText: 'رمز الحلف أو التحالف',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'الخاصيات الأولية (0 إلى 5، إجمالي أقصى 15):',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              const Text('مشاة'),
                              DropdownButton<int>(
                                value: infantry,
                                items: [0, 1, 2, 3, 4, 5]
                                    .map(
                                      (i) => DropdownMenuItem(
                                        value: i,
                                        child: Text('$i'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDialogState(() => infantry = v ?? 5),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('رماة'),
                              DropdownButton<int>(
                                value: archers,
                                items: [0, 1, 2, 3, 4, 5]
                                    .map(
                                      (i) => DropdownMenuItem(
                                        value: i,
                                        child: Text('$i'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDialogState(() => archers = v ?? 5),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('فرسان'),
                              DropdownButton<int>(
                                value: cavalry,
                                items: [0, 1, 2, 3, 4, 5]
                                    .map(
                                      (i) => DropdownMenuItem(
                                        value: i,
                                        child: Text('$i'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDialogState(() => cavalry = v ?? 5),
                              ),
                            ],
                          ),
                        ],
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
                      final opp = WarOpponentKingdom(
                        id: 'opp_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        kingdomNumber:
                            int.tryParse(kdController.text.trim()) ?? 751,
                        leaderName: leaderController.text.trim(),
                        allianceTag: tagController.text.trim(),
                        initialTraits: OpponentTraits(
                          infantry: infantry,
                          archers: archers,
                          cavalry: cavalry,
                        ),
                        currentTraits: OpponentTraits(
                          infantry: infantry,
                          archers: archers,
                          cavalry: cavalry,
                        ),
                      );

                      await _repository.saveOpponent(opp);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        await _loadWarDetails(_selectedWar!.id);
                      }
                    },
                    child: const Text('حفظ الخصم'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showWarScheduleDialog() async {
    final kingdomId =
        ActiveKingdomService.instance.activeKingdomId ?? 'kd_default';
    var schedules = _schedules.isNotEmpty
        ? _schedules
        : await _repository.getWarSchedules(kingdomId: kingdomId);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1A2035),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.calendar_month,
                      color: Colors.lightBlueAccent,
                      size: 22,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'جدول مواعيد حروب المملكة',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
                if (_canCreateWar)
                  ElevatedButton.icon(
                    key: const Key('add_war_schedule_btn'),
                    onPressed: () => _showAddScheduleDialog(ctx, () async {
                      final updated = await _repository.getWarSchedules(
                        kingdomId: kingdomId,
                      );
                      if (mounted) setState(() => _schedules = updated);
                      setDialogState(() => schedules = updated);
                    }),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('إضافة موعد'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                  ),
              ],
            ),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: Colors.blueAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Colors.lightBlueAccent,
                          size: 18,
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'المواعيد تُحفظ بتوقيت GMT عالمياً وتُحوّل تلقائياً لتوقيت جهازك لمنع تداخل الأحداث.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: schedules.isEmpty
                        ? const Center(
                            child: Text(
                              'لا توجد مواعيد حروب دورية مجدولة حالياً.\nاضغط على "إضافة موعد" لجدولة معركة جديدة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 14,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: schedules.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final s = schedules[i];
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F1520),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: s.isActive
                                        ? Colors.amber.withValues(alpha: 0.4)
                                        : Colors.white12,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.amber
                                                      .withValues(alpha: 0.2),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  s.dayNameArabic,
                                                  style: const TextStyle(
                                                    color: Colors.amber,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  s.title,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.blue.withValues(
                                              alpha: 0.2,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            s.recurrence.label,
                                            style: const TextStyle(
                                              color: Colors.lightBlueAccent,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                        if (_canCreateWar)
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              color: Colors.redAccent,
                                              size: 18,
                                            ),
                                            tooltip: 'حذف الموعد',
                                            onPressed: () async {
                                              await _repository
                                                  .deleteWarSchedule(s.id);
                                              final updated = await _repository
                                                  .getWarSchedules(
                                                    kingdomId: kingdomId,
                                                  );
                                              if (mounted)
                                                setState(
                                                  () => _schedules = updated,
                                                );
                                              setDialogState(
                                                () => schedules = updated,
                                              );
                                            },
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.schedule,
                                          color: Colors.white54,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${s.formattedUtcTime} | ${s.formattedLocalTime}',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          'المدة: ${s.durationHours} س',
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'نوع الحرب: ${s.warType.label}',
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إغلاق',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddScheduleDialog(
    BuildContext parentContext,
    VoidCallback onSaved,
  ) {
    final titleController = TextEditingController(
      text: 'معركة السبت الأسبوعية',
    );
    final kingdomId =
        ActiveKingdomService.instance.activeKingdomId ?? 'kd_default';
    WarType selectedType = WarType.speedupsOnly;
    WarRecurrence selectedRecurrence = WarRecurrence.weekly;
    int selectedDay = 6; // السبت
    int startHourUtc = 18; // 18:00 GMT
    int startMinuteUtc = 0;
    int durationHours = 2;
    String? errorMessage;

    showDialog(
      context: parentContext,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1A2035),
            title: const Text(
              'إضافة موعد حرب مجدول',
              style: TextStyle(color: Colors.white),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (errorMessage != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Text(
                        errorMessage!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  TextField(
                    key: const Key('schedule_title_input'),
                    controller: titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'عنوان الموعد',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: selectedDay,
                    decoration: const InputDecoration(
                      labelText: 'اليوم الأسبوعي',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: const [
                      DropdownMenuItem(value: 6, child: Text('السبت')),
                      DropdownMenuItem(value: 5, child: Text('الجمعة')),
                      DropdownMenuItem(value: 4, child: Text('الخميس')),
                      DropdownMenuItem(value: 3, child: Text('الأربعاء')),
                      DropdownMenuItem(value: 2, child: Text('الثلاثاء')),
                      DropdownMenuItem(value: 1, child: Text('الإثنين')),
                      DropdownMenuItem(value: 7, child: Text('الأحد')),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedDay = v ?? 6),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<WarRecurrence>(
                    initialValue: selectedRecurrence,
                    decoration: const InputDecoration(
                      labelText: 'التكرار',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: WarRecurrence.values
                        .map(
                          (r) =>
                              DropdownMenuItem(value: r, child: Text(r.label)),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(
                      () => selectedRecurrence = v ?? WarRecurrence.weekly,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<WarType>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'نوع الحرب',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: WarType.values
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.label)),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(
                      () => selectedType = v ?? WarType.speedupsOnly,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: startHourUtc,
                          decoration: const InputDecoration(
                            labelText: 'ساعة البدء (GMT)',
                            labelStyle: TextStyle(color: Colors.white54),
                            filled: true,
                            fillColor: Color(0xFF0A0E1A),
                            border: OutlineInputBorder(),
                          ),
                          dropdownColor: const Color(0xFF1A2035),
                          style: const TextStyle(color: Colors.white),
                          items: List.generate(
                            24,
                            (h) => DropdownMenuItem(
                              value: h,
                              child: Text('$h:00 GMT'),
                            ),
                          ),
                          onChanged: (v) =>
                              setDialogState(() => startHourUtc = v ?? 18),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: durationHours,
                          decoration: const InputDecoration(
                            labelText: 'المدة (ساعات)',
                            labelStyle: TextStyle(color: Colors.white54),
                            filled: true,
                            fillColor: Color(0xFF0A0E1A),
                            border: OutlineInputBorder(),
                          ),
                          dropdownColor: const Color(0xFF1A2035),
                          style: const TextStyle(color: Colors.white),
                          items: [1, 2, 3, 4, 6, 8, 12, 24]
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text('$d ساعات'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setDialogState(() => durationHours = v ?? 2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.white54),
                ),
              ),
              ElevatedButton(
                key: const Key('confirm_add_schedule_btn'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
                onPressed: () async {
                  final title = titleController.text.trim();
                  if (title.isEmpty) {
                    setDialogState(
                      () => errorMessage = 'يرجى إدخال عنوان للموعد المجدول.',
                    );
                    return;
                  }

                  final newSchedule = KingdomWarSchedule(
                    id: 'sched_${DateTime.now().millisecondsSinceEpoch}',
                    kingdomId: kingdomId,
                    title: title,
                    warType: selectedType,
                    recurrence: selectedRecurrence,
                    dayOfWeek: selectedDay,
                    startHourUtc: startHourUtc,
                    startMinuteUtc: startMinuteUtc,
                    durationHours: durationHours,
                    createdAt: DateTime.now().toUtc(),
                    updatedAt: DateTime.now().toUtc(),
                  );

                  // فحص التداخل ومنع التصادم (Clash Detection)
                  final existing = await _repository.getWarSchedules(
                    kingdomId: kingdomId,
                  );
                  final clash = existing.cast<KingdomWarSchedule?>().firstWhere(
                    (s) => s != null && s.hasClashWith(newSchedule),
                    orElse: () => null,
                  );

                  if (clash != null) {
                    setDialogState(() {
                      errorMessage =
                          'تعارض في المواعيد! يوجد تداخل زمني مع الموعد "${clash.title}" في نفس اليوم (${clash.dayNameArabic} ${clash.formattedUtcTime} لمدة ${clash.durationHours} س).';
                    });
                    return;
                  }

                  await _repository.saveWarSchedule(newSchedule);
                  onSaved();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text(
                  'حفظ الموعد',
                  style: TextStyle(color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _triggerEnemyMarch(WarOpponentKingdom opp) async {
    final durationSec = 300; // مسيرة 5 دقائق
    final now = DateTime.now();
    final arrival = now.add(Duration(seconds: durationSec));

    final updated = WarOpponentKingdom(
      id: opp.id,
      warId: opp.warId,
      kingdomNumber: opp.kingdomNumber,
      leaderName: opp.leaderName,
      allianceTag: opp.allianceTag,
      initialTraits: opp.initialTraits,
      currentTraits: opp.currentTraits,
      marchStatus: MarchStatus.marching,
      marchDurationSeconds: durationSec,
      marchStartTime: now,
      marchArrivalTime: arrival,
      coordinatorNotes: opp.coordinatorNotes,
    );

    await _repository.saveOpponent(updated);
    await _loadWarDetails(_selectedWar!.id);
  }

  void _stopEnemyMarch(WarOpponentKingdom opp, MarchStatus finalStatus) async {
    final updated = WarOpponentKingdom(
      id: opp.id,
      warId: opp.warId,
      kingdomNumber: opp.kingdomNumber,
      leaderName: opp.leaderName,
      allianceTag: opp.allianceTag,
      initialTraits: opp.initialTraits,
      currentTraits: opp.currentTraits,
      marchStatus: finalStatus,
      marchDurationSeconds: null,
      marchStartTime: null,
      marchArrivalTime: null,
      coordinatorNotes: opp.coordinatorNotes,
    );

    await _repository.saveOpponent(updated);
    await _loadWarDetails(_selectedWar!.id);
  }

  void _consumeOpponentTrait(WarOpponentKingdom opp, String troopType) async {
    var cur = opp.currentTraits;
    if (troopType == 'infantry' && cur.infantry > 0) {
      cur = cur.copyWith(infantry: cur.infantry - 1);
    } else if (troopType == 'archers' && cur.archers > 0) {
      cur = cur.copyWith(archers: cur.archers - 1);
    } else if (troopType == 'cavalry' && cur.cavalry > 0) {
      cur = cur.copyWith(cavalry: cur.cavalry - 1);
    }

    final updated = WarOpponentKingdom(
      id: opp.id,
      warId: opp.warId,
      kingdomNumber: opp.kingdomNumber,
      leaderName: opp.leaderName,
      allianceTag: opp.allianceTag,
      initialTraits: opp.initialTraits,
      currentTraits: cur,
      marchStatus: opp.marchStatus,
      marchDurationSeconds: opp.marchDurationSeconds,
      marchStartTime: opp.marchStartTime,
      marchArrivalTime: opp.marchArrivalTime,
      coordinatorNotes: opp.coordinatorNotes,
    );

    await _repository.saveOpponent(updated);
    await _loadWarDetails(_selectedWar!.id);
  }

  void _saveCurrentAsTemplate() async {
    if (_selectedWar == null) return;
    if (!_canFreezeWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حفظ القوالب التكتيكية مخصص لمنسقي المملكة فقط.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final nameController = TextEditingController(
      text: 'قالب ${_selectedWar!.title}',
    );

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حفظ إعدادات الحرب الحالية كقالب'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'اسم القالب',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final tpl = WarTemplate(
                  id: 'tpl_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameController.text.trim().isEmpty
                      ? 'قالب عام'
                      : nameController.text.trim(),
                  warType: _selectedWar!.warType,
                  durationHours: _selectedWar!.durationHours,
                  updateCount: _selectedWar!.updateCount,
                  graceMinutes: _selectedWar!.graceMinutes,
                  entryMode: _selectedWar!.entryMode,
                  playerInstructions: _selectedWar!.coordinatorInstructions,
                  createdAt: DateTime.now(),
                );

                await _repository.saveTemplate(tpl);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
                if (!mounted) return;
                await _loadAllData();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ القالب بنجاح')),
                );
              },
              child: const Text('حفظ القالب'),
            ),
          ],
        ),
      ),
    );
  }

  void _updateWarStatus(WarStatus newStatus) async {
    if (_selectedWar == null) return;
    if (!_canFreezeWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'غير مصرح لك بتجميد المعركة أو تغيير حالتها. هذه العملية مخصصة لمنسقي المملكة فقط.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // منع الحركات العشوائية لدورة الحياة
    final updated = _selectedWar!.copyWith(status: newStatus);
    await _repository.saveWar(
      updated,
      callerRole: _currentRole,
      kingdomNumber: _effectiveKingdomNumber,
    );
    setState(() => _selectedWar = updated);
    await _loadAllData();
  }

  // ------------------------- حوارات مراجعة واعتماد استهلاك الحرب -------------------------

  void _showWarSettlementDialog(WarEntity war) async {
    showDialog(
      context: context,
      builder: (ctx) {
        bool isSettling = false;
        String? errorMessage;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Row(
                  children: [
                    Icon(
                      Icons.assignment_turned_in,
                      color: AppColors.primaryGold,
                    ),
                    SizedBox(width: 8),
                    Text('مراجعة استهلاك الحرب واعتماد الخصم'),
                  ],
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child: FutureBuilder<WarSettlementPreview>(
                    future: _repository.previewWarSettlement(
                      war.id,
                      kingdomNumber: _effectiveKingdomNumber,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'خطأ في جلب بيانات المعاينة: ${snapshot.error}',
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        );
                      }

                      final preview = snapshot.data!;
                      return SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'الحرب: ${preview.warTitle} (${preview.warType.label})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'إجمالي التسريعات المستهلكة: ${preview.totalSpeedupHours.toStringAsFixed(1)} ساعة | إجمالي الموارد: ${preview.totalResourcesMillions.toStringAsFixed(1)} مليون',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: Colors.teal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'تفاصيل الاستهلاك وأرصدة المشاركين:',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            if (preview.participantDetails.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text(
                                  'لا يوجد مشاركون أو استهلاك مسجل في هذه الحرب.',
                                ),
                              )
                            else
                              ...preview.participantDetails.map((detail) {
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  color: detail.hasShortage
                                      ? Colors.red.withValues(alpha: 0.08)
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              detail.playerName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            if (detail.hasShortage)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.redAccent,
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: const Text(
                                                  'عجز رصيد',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'التسريعات: مستهلك ${detail.speedupHoursConsumed.toStringAsFixed(1)}س | قبل الخصم: ${detail.preSpeedupHours.toStringAsFixed(1)}س | بعد الخصم: ${detail.postSpeedupHours.toStringAsFixed(1)}س',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        Text(
                                          'الموارد: مستهلك ${detail.resourcesConsumedMillions.toStringAsFixed(1)}M | قبل الخصم: ${(detail.preResourcesDirect / 1000000.0).toStringAsFixed(1)}M | بعد الخصم: ${(detail.postResourcesDirect / 1000000.0).toStringAsFixed(1)}M',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        if (detail.shortageDetails != null) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            detail.shortageDetails!,
                                            style: const TextStyle(
                                              color: Colors.redAccent,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.amber.withValues(alpha: 0.3),
                                ),
                              ),
                              child: const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'قواعد الأمان والاعتماد:',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: Colors.amber,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    '• لا يتغير المخزون الأساسي بمجرد عرض هذا الملخص.\n• يتم الخصم الفعلي مرة واحدة فقط وغير قابلة للتكرار.\n• لن يتم المساس بأعداد الجيش الأساسية في القلعة نهائياً.',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            if (preview.settlementWarning != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                preview.settlementWarning!,
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            if (errorMessage != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                errorMessage!,
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            if (isSettling) ...[
                              const SizedBox(height: 12),
                              const Center(child: CircularProgressIndicator()),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton.icon(
                    key: const Key('confirm_war_settlement_btn'),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('اعتماد النتائج وخصم الاستهلاك'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: isSettling
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final confirm = await showDialog<bool>(
                              context: ctx,
                              builder: (c) => Directionality(
                                textDirection: TextDirection.rtl,
                                child: AlertDialog(
                                  title: const Text('تأكيد الاعتماد والخصم'),
                                  content: const Text(
                                    'هل أنت متأكد من اعتماد نتائج الحرب وخصم الاستهلاك من المخزون الأساسي؟ لا يمكن التراجع عن هذه العملية أو تكرارها.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, false),
                                      child: const Text('تراجع'),
                                    ),
                                    ElevatedButton(
                                      key: const Key(
                                        'confirm_settlement_final_btn',
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primaryGold,
                                        foregroundColor: Colors.black,
                                      ),
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('تأكيد الخصم'),
                                    ),
                                  ],
                                ),
                              ),
                            );

                            if (confirm != true) return;

                            setDialogState(() {
                              isSettling = true;
                              errorMessage = null;
                            });

                            final currentUserId = SupabaseAuthService
                                .instance
                                .currentSession
                                .userId;
                            final settlerName = currentUserId.isNotEmpty
                                ? currentUserId
                                : 'coordinator_admin';

                            try {
                              await _repository.settleWarConsumption(
                                war.id,
                                settledBy: settlerName,
                                callerRole: _currentRole,
                                callerPermissions: _assistantPermissions,
                                kingdomNumber: _effectiveKingdomNumber,
                              );

                              if (ctx.mounted) Navigator.pop(ctx);
                              if (!mounted) return;
                              await _loadAllData();
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'تم اعتماد نتائج الحرب وخصم الاستهلاك الفعلي بنجاح لمرة واحدة.',
                                  ),
                                  backgroundColor: AppColors.statusSuccess,
                                ),
                              );
                            } catch (e) {
                              setDialogState(() {
                                isSettling = false;
                                errorMessage = 'فشل الاعتماد: $e';
                              });
                            }
                          },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showSettlementReceiptDialog(String warId) async {
    final receipt = await _repository.getWarSettlement(
      warId,
      kingdomNumber: _effectiveKingdomNumber,
    );
    if (!mounted) return;
    if (receipt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لم يتم العثور على إيصال الاعتماد لهذه الحرب.'),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.verified, color: Colors.green),
              SizedBox(width: 8),
              Text('إيصال اعتماد استهلاك الحرب'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'معرف الاعتماد الحتمي: ${receipt.id}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                Text(
                  'تاريخ الاعتماد: ${receipt.settledAt.toLocal().toString().substring(0, 16)}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  'المعتمد: ${receipt.settledBy}',
                  style: const TextStyle(fontSize: 12),
                ),
                const Divider(),
                Text(
                  'إجمالي التسريعات المخصومة: ${receipt.totalSpeedupHours.toStringAsFixed(1)} ساعة',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
                Text(
                  'إجمالي الموارد المخصومة: ${receipt.totalResourcesMillions.toStringAsFixed(1)} مليون',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'تفاصيل المشاركين بعد الخصم:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ...receipt.participantDetails.map(
                  (d) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                      size: 18,
                    ),
                    title: Text(
                      d.playerName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'تسريع: ${d.speedupHoursConsumed.toStringAsFixed(1)}س (المتبقي: ${d.postSpeedupHours.toStringAsFixed(1)}س) • موارد: ${d.resourcesConsumedMillions.toStringAsFixed(1)}M',
                    ),
                  ),
                ),
              ],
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

  // ------------------------- Build Views -------------------------

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: PlatformTopHeader(
          title: 'نظام الحروب والإحصائيات المتكامل',
          onBackStep: _selectedWar != null
              ? () => setState(() => _selectedWar = null)
              : (Navigator.canPop(context) ? () => Navigator.of(context).pop() : null),
          onSectionHome: (_selectedWar != null || _tabController.index != 0)
              ? () {
                  setState(() => _selectedWar = null);
                  _tabController.animateTo(0);
                  widget.onSectionHome?.call();
                }
              : widget.onSectionHome,
          onGlobalHome: widget.onGlobalHome,
          onToggleTheme: widget.onToggleTheme,
          isDarkMode: widget.isDarkMode,
          showKingdomSelector: true,
          showLogout: true,
          logoutButtonKey: const Key('war_top_logout_btn'),
          extraActions: [
            IconButton(
              key: const Key('open_war_calculators_btn'),
              tooltip: 'الحاسبات التكتيكية للحرب',
              icon: const Icon(
                Icons.calculate_outlined,
                color: Colors.greenAccent,
              ),
              onPressed: _showTacticalCalculatorsModal,
            ),
            IconButton(
              key: const Key('war_cloud_sync_button'),
              tooltip: 'مزامنة المعارك مع السحابة',
              icon: _isSyncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined),
              onPressed: _isSyncing ? null : _syncWarsWithCloud,
            ),
            IconButton(
              key: const Key('open_rally_timer_screen_btn'),
              tooltip: 'عداد الحشود التنازلي التكتيكي',
              icon: const Icon(Icons.timer_outlined, color: Colors.amber),
              onPressed: () {
                final warId = _selectedWar?.id ?? 'default_war';
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => RallyTimerScreen(
                      warId: warId,
                      canEdit: _canManageOpponents,
                    ),
                  ),
                );
              },
            ),
            IconButton(
              key: const Key('open_war_schedule_btn'),
              tooltip: 'جدول مواعيد حروب المملكة',
              icon: const Icon(
                Icons.calendar_month_outlined,
                color: Colors.lightBlueAccent,
              ),
              onPressed: _showWarScheduleDialog,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadAllData,
            ),
          ],
          bottom:
              (_currentRole == AppRole.player &&
                  !_showAdvancedCoordinatorViewForPlayer &&
                  _wars.isNotEmpty)
              ? null
              : TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabs: const [
                    Tab(
                      icon: Icon(Icons.dashboard),
                      text: 'نظرة عامة ودورة الحياة',
                    ),
                    Tab(icon: Icon(Icons.people), text: 'المشاركون والميزانية'),
                    Tab(
                      icon: Icon(Icons.table_chart),
                      text: 'الجداول الزمنية والإدخال',
                    ),
                    Tab(icon: Icon(Icons.castle), text: 'المباني وأهداف القصر'),
                    Tab(
                      icon: Icon(Icons.shield),
                      text: 'ممالك الخصوم والمسيرة',
                    ),
                    Tab(
                      icon: Icon(Icons.analytics),
                      text: 'التحليل وعنق الزجاجة',
                    ),
                  ],
                ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  _buildWarSelectorHeader(),
                  if (_selectedWar != null &&
                      _selectedWar!.id.startsWith('war_demo_'))
                    _buildDemoWarBanner(),
                  Expanded(
                    child:
                        (_currentRole == AppRole.player &&
                            !_showAdvancedCoordinatorViewForPlayer &&
                            _wars.isNotEmpty)
                        ? PlayerWarView(
                            wars: _wars,
                            selectedWar: _selectedWar,
                            intervals: _intervals,
                            participants: _participants,
                            entries: _entries,
                            onSelectWar: (war) {
                              setState(() => _selectedWar = war);
                              _loadWarDetails(war.id);
                            },
                            onSaveEntry: (entry) async {
                              await _repository.saveEntry(entry);
                              if (_selectedWar != null) {
                                await _loadWarDetails(_selectedWar!.id);
                              }
                            },
                            onRefresh: () async {
                              await _loadAllData();
                            },
                            onBackToWarsList: () {
                              setState(() => _selectedWar = null);
                            },
                            isDarkMode: widget.isDarkMode,
                          )
                        : TabBarView(
                            controller: _tabController,
                            children: [
                              _buildOverviewTab(),
                              _buildParticipantsTab(),
                              _buildEntriesGridTab(),
                              _buildObjectivesTab(),
                              _buildOpponentsTab(),
                              _buildAnalyticsTab(),
                            ],
                          ),
                  ),
                ],
              ),
        floatingActionButton: _buildFloatingActionButton(),
      ),
    );
  }

  Widget? _buildFloatingActionButton() {
    if (_tabController.index == 0 && _canCreateWar) {
      return FloatingActionButton.extended(
        key: const Key('create_war_fab'),
        onPressed: _showCreateWarDialog,
        icon: const Icon(Icons.add),
        label: const Text('معركة جديدة'),
      );
    } else if (_tabController.index == 1 &&
        _canManageParticipants &&
        _selectedWar != null) {
      return FloatingActionButton(
        key: const Key('add_participant_fab'),
        onPressed: _showAddParticipantDialog,
        tooltip: 'إضافة مشارك',
        child: const Icon(Icons.person_add),
      );
    } else if (_tabController.index == 3 &&
        _canManageOpponents &&
        _selectedWar != null) {
      return FloatingActionButton.extended(
        key: const Key('add_objective_fab'),
        onPressed: _showAddObjectiveDialog,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('إضافة مبنى / هدف'),
      );
    }
    return null;
  }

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
          OutlinedButton.icon(
            key: const Key('delete_demo_war_btn'),
            onPressed: () => _deleteDemoWar(_selectedWar!.id),
            icon: const Icon(
              Icons.delete_outline,
              size: 14,
              color: Colors.redAccent,
            ),
            label: const Text(
              'تنظيف وحذف المعركة',
              style: TextStyle(fontSize: 11, color: Colors.redAccent),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              side: const BorderSide(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarSelectorHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: widget.isDarkMode ? Colors.grey[900] : Colors.grey[100],
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 820;

          final actionItems = <Widget>[
            _buildSyncBadgeWidget(),
            if (_canCreateWar)
              IconButton(
                key: const Key('create_war_header_btn'),
                icon: const Icon(Icons.add_circle, color: AppColors.primaryGold),
                tooltip: 'إنشاء حرب جديدة',
                onPressed: _showCreateWarDialog,
              ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: _canCreateWar
                    ? Colors.teal.withValues(alpha: 0.15)
                    : Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _canCreateWar ? Colors.teal : Colors.amber,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _canCreateWar ? Icons.admin_panel_settings : Icons.person,
                    size: 13,
                    color: _canCreateWar ? Colors.teal : Colors.amber[800],
                  ),
                  const SizedBox(width: 3),
                  Text(
                    _currentRole.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: _canCreateWar ? Colors.teal : Colors.amber[900],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: _currentRole == AppRole.player
                  ? const Key('header_switch_to_coordinator_btn')
                  : const Key('header_switch_to_player_btn'),
              icon: const Icon(Icons.swap_horiz, size: 18),
              tooltip: _currentRole == AppRole.player
                  ? 'التبديل لدور منسق المملكة (للتجربة)'
                  : 'العودة لدور لاعب',
              onPressed: () {
                if (_currentRole == AppRole.player) {
                  _switchToCoordinatorTestMode();
                } else {
                  _switchToPlayerTestMode();
                }
              },
            ),
            if (_currentRole == AppRole.player && _wars.isNotEmpty)
              IconButton(
                key: const Key('toggle_player_view_mode_btn'),
                icon: Icon(
                  _showAdvancedCoordinatorViewForPlayer
                      ? Icons.view_compact
                      : Icons.table_view,
                  size: 18,
                  color: Colors.amber,
                ),
                tooltip: _showAdvancedCoordinatorViewForPlayer
                    ? 'العودة لواجهة اللاعب المبسطة'
                    : 'معاينة اللوحة المتقدمة',
                onPressed: () {
                  setState(() {
                    _showAdvancedCoordinatorViewForPlayer =
                        !_showAdvancedCoordinatorViewForPlayer;
                  });
                },
              ),
          ];

          final dropdown = _wars.isEmpty
              ? const Text('لا توجد حروب مسجلة - أنشئ حربك الأولى')
              : DropdownButton<WarEntity>(
                  value: _selectedWar,
                  isExpanded: true,
                  underline: const SizedBox(),
                  items: _wars.map((w) {
                    return DropdownMenuItem(
                      value: w,
                      child: Text(
                        '${w.title} [${w.status.label}] (${w.warType.label})',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: w.status == WarStatus.active
                              ? Colors.green
                              : w.status == WarStatus.finished
                              ? Colors.grey
                              : null,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (war) {
                    if (war != null) {
                      setState(() => _selectedWar = war);
                      _loadWarDetails(war.id);
                    }
                  },
                );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.flag, color: AppColors.primaryGold),
                    const SizedBox(width: 8),
                    Expanded(child: dropdown),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actionItems,
                ),
              ],
            );
          }

          return Row(
            children: [
              const Icon(Icons.flag, color: AppColors.primaryGold),
              const SizedBox(width: 8),
              const Text(
                'الحرب النشطة: ',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 8),
              Expanded(child: dropdown),
              const SizedBox(width: 8),
              ...actionItems,
            ],
          );
        },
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

  void _showAddSnapshotDialog() {
    if (_selectedWar == null) return;
    if (!_canReviewAndApprove) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تسجيل اللقطات واعتمادها مخصص لمنسق الحرب والمساعدين المفوضين.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final baselineController = TextEditingController(text: '1000000');
    final lostController = TextEditingController(text: '200000');
    final healedController = TextEditingController(text: '50000');
    final addedController = TextEditingController(text: '10000');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تسجيل لقطة زمنية للجيش'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: baselineController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'خط الأساس'),
                ),
                TextField(
                  controller: lostController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الخسائر'),
                ),
                TextField(
                  controller: healedController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'المعالج'),
                ),
                TextField(
                  controller: addedController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'المضاف'),
                ),
              ],
            ),
            actions: [
              TextButton.icon(
                key: const Key('snapshot_clear_fields_btn'),
                onPressed: () {
                  setDialogState(() {
                    baselineController.text = '0';
                    lostController.text = '0';
                    healedController.text = '0';
                    addedController.text = '0';
                  });
                },
                icon: const Icon(Icons.refresh, size: 14),
                label: const Text(
                  'تصفير الأرقام',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                key: const Key('confirm_add_snapshot_btn'),
                onPressed: () async {
                  final snap = WarSnapshot(
                    id: 'snap_${DateTime.now().millisecondsSinceEpoch}',
                    warId: _selectedWar!.id,
                    playerId: 'player_main',
                    baselineArmy:
                        int.tryParse(baselineController.text) ?? 1000000,
                    armyLost: int.tryParse(lostController.text) ?? 200000,
                    armyHealed: int.tryParse(healedController.text) ?? 50000,
                    armyAdded: int.tryParse(addedController.text) ?? 10000,
                    recordedAt: DateTime.now(),
                    isVerified: true,
                  );
                  await _repository.saveSnapshot(snap);
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                  if (mounted) {
                    await _loadWarDetails(_selectedWar!.id);
                  }
                },
                child: const Text('حفظ اللقطة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _determineWarPhaseLabel(WarEntity war) {
    if (war.isSettled) {
      return 'مغلقة ومسواة';
    }
    if (war.status == WarStatus.finished || war.status == WarStatus.archived) {
      return 'المراجعة والاعتماد';
    }
    final now = DateTime.now();
    if (now.isBefore(war.startTime)) {
      return 'مرحلة التجهيز (قبل الانطلاق)';
    }
    if (_selectedWar?.id == war.id && _intervals.isNotEmpty) {
      for (final itv in _intervals) {
        if (now.isAfter(itv.openTime) && now.isBefore(itv.closeTime)) {
          return 'نافذة الإدخال مفتوحة - الفترة #${itv.intervalNumber}';
        }
        if (now.isAfter(itv.closeTime) && now.isBefore(itv.graceCloseTime)) {
          return 'فترة السماح - الفترة #${itv.intervalNumber}';
        }
      }
    }
    if (war.endTime != null && now.isAfter(war.endTime!)) {
      return 'المراجعة والاعتماد';
    }
    return war.status == WarStatus.active ? 'المعركة جارية' : 'مرحلة التجهيز';
  }

  Color _determinePhaseColor(String phase) {
    if (phase.contains('مفتوحة') || phase.contains('جارية'))
      return Colors.greenAccent;
    if (phase.contains('السماح')) return Colors.orangeAccent;
    if (phase.contains('التجهيز')) return Colors.lightBlueAccent;
    if (phase.contains('المراجعة')) return Colors.amberAccent;
    if (phase.contains('مغلقة')) return Colors.grey;
    return Colors.tealAccent;
  }

  Widget _buildCoordinatorWarSwitcher() {
    final activeWars = _wars
        .where((w) => w.status == WarStatus.active)
        .toList();
    final upcomingWars = _wars
        .where(
          (w) =>
              w.status == WarStatus.upcoming ||
              (w.startTime.isAfter(DateTime.now()) &&
                  w.status != WarStatus.finished &&
                  w.status != WarStatus.archived),
        )
        .toList();
    final finishedWars = _wars
        .where(
          (w) =>
              w.status == WarStatus.finished || w.status == WarStatus.archived,
        )
        .toList();

    List<WarEntity> displayedWars;
    if (_warFilterStatus == 'active') {
      displayedWars = activeWars;
    } else if (_warFilterStatus == 'upcoming') {
      displayedWars = upcomingWars;
    } else if (_warFilterStatus == 'finished') {
      displayedWars = finishedWars;
    } else {
      displayedWars = _wars;
    }

    final kdNum = ActiveKingdomService.instance.activeKingdomNumber;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // شريط العنوان وزر إنشاء حرب
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.shield,
                            color: AppColors.primaryGold,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            kdNum != null
                                ? 'إدارة حروب المملكة #$kdNum'
                                : 'إدارة حروب المملكة',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'إجمالي الحروب المسجلة: ${_wars.length} (نشطة: ${activeWars.length} • قادمة: ${upcomingWars.length} • منتهية: ${finishedWars.length})',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_canCreateWar)
                  ElevatedButton.icon(
                    key: const Key('coordinator_create_war_overview_btn'),
                    onPressed: _showCreateWarDialog,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text(
                      'إنشاء حرب جديدة',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 8),
            // أزرار تصفية الحروب: الكل / النشطة / القادمة / المنتهية
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('جميع الحروب (${_wars.length})'),
                    selected: _warFilterStatus == 'all',
                    onSelected: (selected) {
                      if (selected) setState(() => _warFilterStatus = 'all');
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('الحروب النشطة (${activeWars.length})'),
                    selected: _warFilterStatus == 'active',
                    selectedColor: Colors.green.withValues(alpha: 0.2),
                    onSelected: (selected) {
                      if (selected) setState(() => _warFilterStatus = 'active');
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('القادمة (${upcomingWars.length})'),
                    selected: _warFilterStatus == 'upcoming',
                    selectedColor: Colors.blue.withValues(alpha: 0.2),
                    onSelected: (selected) {
                      if (selected)
                        setState(() => _warFilterStatus = 'upcoming');
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('المنتهية (${finishedWars.length})'),
                    selected: _warFilterStatus == 'finished',
                    selectedColor: Colors.grey.withValues(alpha: 0.2),
                    onSelected: (selected) {
                      if (selected)
                        setState(() => _warFilterStatus = 'finished');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (displayedWars.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Text(
                    'لا توجد معارك مسجلة ضمن هذا التصنيف.',
                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                  ),
                ),
              )
            else if (displayedWars.length == 1)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: AppColors.primaryGold,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      displayedWars.first.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildStatusChip(displayedWars.first.status),
                    const SizedBox(width: 8),
                    Text(
                      '• الخصم: #${displayedWars.first.opponentKingdomNumber}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.orangeAccent,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...displayedWars.map((war) {
                final isSelected = _selectedWar?.id == war.id;
                final phase = _determineWarPhaseLabel(war);
                final phaseColor = _determinePhaseColor(phase);

                return Container(
                  key: Key('coordinator_war_card_${war.id}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryGold.withValues(alpha: 0.08)
                        : (widget.isDarkMode
                              ? Colors.grey[850]
                              : Colors.grey[50]),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primaryGold
                          : Colors.grey.withValues(alpha: 0.3),
                      width: isSelected ? 1.8 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.check_circle
                                : Icons.flag_outlined,
                            color: isSelected
                                ? AppColors.primaryGold
                                : Colors.grey,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              war.title,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: isSelected
                                    ? AppColors.primaryGold
                                    : null,
                              ),
                            ),
                          ),
                          _buildStatusChip(war.status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: phaseColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: phaseColor.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.timelapse,
                                  size: 12,
                                  color: phaseColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  phase,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: phaseColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${war.category.label} • ${war.warType.label}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            '• البداية: ${WarStatsEngine.formatDateShort(war.startTime)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          Text(
                            '• المدة: ${war.durationHours} س (${war.updateCount} فترات)',
                            style: const TextStyle(fontSize: 11),
                          ),
                          Text(
                            '• الخصم: #${war.opponentKingdomNumber}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.orangeAccent,
                            ),
                          ),
                          if (isSelected) ...[
                            Text(
                              '• المشاركون: ${_participants.length}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.tealAccent,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '• الإدخالات: ${_entries.length}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.lightBlueAccent,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (isSelected)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.teal.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.done_all,
                                    size: 14,
                                    color: Colors.tealAccent,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'المعركة المعروضة تفاصيلها أدناه',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.tealAccent,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            OutlinedButton.icon(
                              key: Key('select_war_btn_${war.id}'),
                              onPressed: () {
                                setState(() => _selectedWar = war);
                                _loadWarDetails(war.id);
                              },
                              icon: const Icon(Icons.visibility, size: 14),
                              label: const Text(
                                'عرض ومتابعة المعركة',
                                style: TextStyle(fontSize: 11),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                              ),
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

  // 1. Overview & Lifecycle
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
                      ] else ...[
                        ElevatedButton.icon(
                          key: const Key('switch_to_coordinator_test_btn'),
                          onPressed: _switchToCoordinatorTestMode,
                          icon: const Icon(Icons.admin_panel_settings),
                          label: const Text(
                            'التبديل إلى دور منسق المملكة (للتجربة والاختبار)',
                          ),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 42),
                            backgroundColor: AppColors.primaryBronze,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      OutlinedButton.icon(
                        key: const Key('setup_demo_war_btn'),
                        onPressed: _setupDemoWar,
                        icon: const Icon(Icons.science_outlined),
                        label: const Text(
                          'تهيئة معركة تجريبية معزولة (للاختبار الفوري)',
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 42),
                        ),
                      ),
                      if (_canCreateWar) ...[
                        const SizedBox(height: 6),
                        TextButton.icon(
                          key: const Key('switch_to_player_test_btn'),
                          onPressed: _switchToPlayerTestMode,
                          icon: const Icon(Icons.person_outline, size: 16),
                          label: const Text(
                            'العودة إلى دور لاعب',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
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
    final lastSnapshot = _snapshots.isNotEmpty ? _snapshots.last : null;
    final lastArmyStats = lastSnapshot != null
        ? WarStatsEngine.computeArmyStats(
            baselineArmy: lastSnapshot.baselineArmy,
            armyLost: lastSnapshot.armyLost,
            armyHealed: lastSnapshot.armyHealed,
            armyAdded: lastSnapshot.armyAdded,
          )
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCoordinatorWarSwitcher(),
          // بطاقة اللقطات التكتيكية المباشرة
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_snapshots.length} لقطة',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Row(
                        children: [
                          ElevatedButton.icon(
                            key: const Key('upload_attachment_btn'),
                            icon: const Icon(Icons.attachment),
                            label: const Text('رفع مرفق'),
                            onPressed: _showUploadAttachmentDialog,
                          ),
                          const SizedBox(width: 8),
                          if (_canReviewAndApprove) ...[
                            ElevatedButton.icon(
                              key: const Key('add_snapshot_btn'),
                              icon: const Icon(Icons.camera_alt),
                              label: const Text('تسجيل لقطة'),
                              onPressed: _showAddSnapshotDialog,
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (_canFreezeWar)
                            ElevatedButton.icon(
                              key: const Key('freeze_war_btn'),
                              icon: const Icon(Icons.stop),
                              label: const Text('تجميد'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    war.status == WarStatus.finished
                                    ? Colors.redAccent
                                    : null,
                              ),
                              onPressed: () =>
                                  _updateWarStatus(WarStatus.finished),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (lastArmyStats != null) ...[
                    const Divider(height: 20),
                    const Text(
                      'إحصائيات الجيش الصافي (اللقطة الأخيرة)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            const Text(
                              'الصافي الحالي',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${lastArmyStats.currentArmy}',
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.teal,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            const Text(
                              'الخسائر',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${lastArmyStats.totalLost}',
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.redAccent,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            const Text(
                              'المعالج',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${lastArmyStats.totalHealed}',
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.green,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          war.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _buildStatusChip(war.status),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'نوع الحرب: ${war.warType.label}',
                    style: const TextStyle(
                      color: AppColors.primaryGold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(height: 12),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _buildInfoItem('المدة', '${war.durationHours} ساعات'),
                      _buildInfoItem(
                        'عدد الإدخالات',
                        '${war.updateCount} مرات',
                      ),
                      _buildInfoItem(
                        'نافذة السماح',
                        '${war.graceMinutes} دقيقة',
                      ),
                      _buildInfoItem(
                        'مملكة الخصم الأساسية',
                        '#${war.opponentKingdomNumber}',
                      ),
                      _buildInfoItem(
                        'نمط الإدخال',
                        war.entryMode == EntryMode.duringInterval
                            ? 'أثناء الفترة'
                            : 'بعد الفترة',
                      ),
                    ],
                  ),
                  if (war.coordinatorInstructions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline, color: Colors.amber),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تعليمات المنسق: ${war.coordinatorInstructions}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // أدوات دورة حياة الحرب
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إدارة دورة حياة المعركة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      ElevatedButton.icon(
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('تنشيط الحرب (نشطة)'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: war.status == WarStatus.active
                              ? Colors.green
                              : null,
                        ),
                        onPressed: () => _updateWarStatus(WarStatus.active),
                      ),
                      ElevatedButton.icon(
                        key: const Key('manual_freeze_war_btn'),
                        icon: const Icon(Icons.stop),
                        label: const Text('إنهاء وتجميد (مكتملة)'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: war.status == WarStatus.finished
                              ? Colors.redAccent
                              : null,
                        ),
                        onPressed: () => _updateWarStatus(WarStatus.finished),
                      ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.archive),
                        label: const Text('أرشفة الحرب (مؤرشفة)'),
                        onPressed: () => _updateWarStatus(WarStatus.archived),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.save_as),
                        label: const Text('حفظ الإعدادات كقالب جديد'),
                        onPressed: _saveCurrentAsTemplate,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'القوالب المحفوظة: ${_templates.length}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // بطاقة اعتماد وخصم استهلاك الموارد والتسريعات (War Settlement Lifecycle)
          Card(
            key: const Key('war_settlement_card'),
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              war.isSettled
                                  ? Icons.verified
                                  : Icons.inventory_2,
                              color: war.isSettled
                                  ? Colors.green
                                  : AppColors.primaryGold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                war.isSettled
                                    ? 'اعتماد نتائج الحرب والاستهلاك (معتمد)'
                                    : 'اعتماد نتائج الحرب والاستهلاك (بانتظار الاعتماد)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (war.isSettled)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.green),
                          ),
                          child: const Text(
                            'تم الخصم والاعتماد',
                            style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.orange),
                          ),
                          child: const Text(
                            'غير مخصوم بعد',
                            style: TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    war.isSettled
                        ? 'تم اعتماد نتائج هذه المعركة وتطبيق الخصم الفعلي للموارد والتسريعات على المخزون الأساسي لمرة واحدة في ${war.settledAt != null ? war.settledAt!.toLocal().toString().substring(0, 16) : ""} بواسطة ${war.settledBy ?? "المنسق"}.'
                        : 'تبقى الموارد والتسريعات المستهلكة مسجلة في الحرب دون خصمها من مخزون اللاعب الأساسي حتى يقوم المستخدم المخول بمراجعتها واعتمادها.',
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  if (war.isSettled)
                    ElevatedButton.icon(
                      key: const Key('view_settlement_receipt_btn'),
                      icon: const Icon(Icons.receipt_long),
                      label: const Text('عرض إيصال وتفاصيل الاعتماد'),
                      onPressed: () => _showSettlementReceiptDialog(war.id),
                    )
                  else
                    ElevatedButton.icon(
                      key: const Key('open_war_settlement_review_btn'),
                      icon: const Icon(Icons.assignment_turned_in),
                      label: const Text('مراجعة واعتماد استهلاك الحرب'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGold,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () => _showWarSettlementDialog(war),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // بطاقة مرفقات وتقارير المعركة السحابية (REQ-47)
          Card(
            key: const Key('war_attachments_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.attach_file,
                            color: AppColors.primaryGold,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'مرفقات وتقارير المعركة (${_attachments.length})',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        key: const Key('add_war_attachment_header_btn'),
                        icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                        label: const Text('رفع تقرير جديد'),
                        onPressed: _showUploadAttachmentDialog,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_attachments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'لا توجد مرفقات مسجلة لهذه المعركة حتى الآن. يمكنك رفع لقطات شاشة أو تقارير بصيغة PNG أو JPG أو PDF (حد أقصى 5MB).',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    )
                  else
                    ..._attachments.map(
                      (att) => ListTile(
                        dense: true,
                        leading: Icon(
                          att.mimeType.contains('pdf')
                              ? Icons.picture_as_pdf
                              : Icons.image,
                          color: AppColors.primaryGold,
                        ),
                        title: Text(
                          att.fileName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'الحجم: ${(att.fileSizeBytes / 1024).toStringAsFixed(1)} KB • التاريخ: ${att.uploadedAt.toLocal().toString().substring(0, 16)}',
                        ),
                        trailing: const Icon(
                          Icons.check_circle,
                          color: Colors.green,
                          size: 18,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Participants Tab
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
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('add_test_participants_btn'),
                onPressed: _addTestParticipants,
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('إضافة مشاركين تجريبيين للاختبار السريع'),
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
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${(_canManageParticipants || _currentRole == AppRole.owner || _currentRole == AppRole.kingdomOwner) ? "UID: ${p.playerId} | " : ""}خط الأساس للجيش: ${p.baselineArmy}',
                ),
                Text(
                  'الميزانية المحجوزة (${p.participationBudgetPct}%): '
                  '${p.budgetedSpeedups.toStringAsFixed(1)} س تسريع | '
                  '${p.budgetedCoins.toStringAsFixed(0)} عملات | '
                  '${p.budgetedResources.toStringAsFixed(1)}M موارد',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.teal,
                  ),
                ),
              ],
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
                Text(
                  'لوحة متابعة الحرب — الفترة #$activeNumber (${activeIntv != null ? _formatTime(activeIntv.openTime) : ''} إلى ${activeIntv != null ? _formatTime(activeIntv.closeTime) : ''})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
        const SizedBox(height: 12),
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
                  ..._participants.map((p) {
                    final playerEntries =
                        _entries
                            .where(
                              (e) =>
                                  e.intervalId == interval.id &&
                                  e.playerId == p.playerId,
                            )
                            .toList()
                          ..sort(
                            (a, b) => b.recordedAt.compareTo(a.recordedAt),
                          );

                    // تفضيل السجل المعتمد رسمياً أولاً، أو أحدث إدخال مسجل للاعب
                    final explicitEntry = playerEntries
                        .cast<WarEntry?>()
                        .firstWhere(
                          (e) =>
                              e != null &&
                              (e.isApproved ||
                                  e.syncStatus ==
                                      EntrySyncStatus.authoritativeApproved),
                          orElse: () => playerEntries.isNotEmpty
                              ? playerEntries.first
                              : null,
                        );

                    // البحث عن آخر إدخال صالح سابق للاعب
                    final priorEntries =
                        _entries
                            .where(
                              (e) =>
                                  e.playerId == p.playerId &&
                                  e.intervalNumber < interval.intervalNumber,
                            )
                            .toList()
                          ..sort((a, b) {
                            final cmp = b.intervalNumber.compareTo(
                              a.intervalNumber,
                            );
                            if (cmp != 0) return cmp;
                            return b.recordedAt.compareTo(a.recordedAt);
                          });
                    final previousValid = priorEntries.isNotEmpty
                        ? priorEntries.first
                        : null;

                    final resolved = WarStatsEngine.resolveEntryCarryForward(
                      warId: _selectedWar!.id,
                      intervalId: interval.id,
                      intervalNumber: interval.intervalNumber,
                      playerId: p.playerId,
                      currentEntry: explicitEntry,
                      previousValidEntry: previousValid,
                    );

                    final hasData = resolved.entrySource != EntrySource.noData;

                    return Container(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Colors.grey.withValues(alpha: 0.2),
                          ),
                        ),
                      ),
                      child: ListTile(
                        title: Row(
                          children: [
                            Text(
                              (_canManageParticipants ||
                                      _currentRole == AppRole.owner ||
                                      _currentRole == AppRole.kingdomOwner)
                                  ? p.authorizedDisplayName
                                  : p.tacticalDisplayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildEntrySourceChip(resolved.entrySource),
                            if (explicitEntry != null) ...[
                              const SizedBox(width: 6),
                              _buildEntrySyncStatusChip(
                                explicitEntry.syncStatus,
                              ),
                            ],
                          ],
                        ),
                        subtitle: hasData
                            ? Text(
                                'فقد: ${resolved.armyLost} | علاج: ${resolved.armyHealed} | مضاف: ${resolved.armyAdded} | تسريع: ${resolved.speedupsUsed}س'
                                '${resolved.entrySource == EntrySource.inherited ? ' [موروثة من فترة #${previousValid?.intervalNumber ?? ''}]' : ''}',
                              )
                            : const Text(
                                'لا توجد بيانات مسجلة لهذا اللاعب حتى الآن',
                              ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (explicitEntry != null) ...[
                              if (explicitEntry.isApproved ||
                                  explicitEntry.syncStatus ==
                                      EntrySyncStatus.authoritativeApproved)
                                const Tooltip(
                                  message: 'معتمد رسمياً من المنسق',
                                  child: Icon(
                                    Icons.verified,
                                    size: 20,
                                    color: Colors.greenAccent,
                                  ),
                                )
                              else if (_canReviewAndApprove)
                                IconButton(
                                  key: Key('approve_entry_${explicitEntry.id}'),
                                  icon: const Icon(
                                    Icons.check_circle_outline,
                                    color: Colors.greenAccent,
                                  ),
                                  tooltip: 'مراجعة واعتماد السجل رسمياً',
                                  onPressed: () async {
                                    await _repository.approveEntry(
                                      explicitEntry.id,
                                      coordinatorId: SupabaseAuthService
                                          .instance
                                          .currentSession
                                          .userId,
                                      warId: _selectedWar!.id,
                                      callerRole: _currentRole,
                                      callerPermissions: _assistantPermissions,
                                      kingdomNumber: _effectiveKingdomNumber,
                                    );
                                    await _loadWarDetails(_selectedWar!.id);
                                    if (mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'تم اعتماد إدخال ${p.playerName} رسمياً.',
                                          ),
                                          backgroundColor: Colors.green,
                                        ),
                                      );
                                    }
                                  },
                                ),
                              IconButton(
                                key: Key('reject_entry_${explicitEntry.id}'),
                                icon: const Icon(
                                  Icons.cancel_outlined,
                                  color: Colors.redAccent,
                                ),
                                tooltip: 'رفض الإدخال مع تسجيل السبب',
                                onPressed: () =>
                                    _showRejectEntryDialog(explicitEntry, p),
                              ),
                            ],
                            if (playerEntries.length > 1)
                              IconButton(
                                icon: const Icon(
                                  Icons.history,
                                  color: Colors.amberAccent,
                                ),
                                tooltip:
                                    'سجل التعديلات (${playerEntries.length} إدخالات)',
                                onPressed: () => _showEntryHistoryDialog(
                                  interval,
                                  p,
                                  playerEntries,
                                ),
                              ),
                            IconButton(
                              icon: Icon(
                                explicitEntry != null
                                    ? Icons.edit
                                    : Icons.add_circle,
                                color: AppColors.primaryGold,
                              ),
                              tooltip: explicitEntry != null
                                  ? 'تعديل الإدخال'
                                  : 'إدخال بيانات',
                              onPressed: () => _showAddEntryDialog(interval, p),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        }),
      ],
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
          backgroundColor: const Color(0xFF161F33),
          title: Row(
            children: [
              const Icon(Icons.history, color: AppColors.primaryGold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'سجل تعديلات ${participant.tacticalDisplayName} (فترة #${interval.intervalNumber})',
                  style: const TextStyle(fontSize: 16, color: Colors.white),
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
          backgroundColor: const Color(0xFF161F33),
          title: Row(
            children: [
              const Icon(Icons.cancel_outlined, color: Colors.redAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'رفض إدخال الفترة #${entry.intervalNumber} - ${participant.playerName}',
                  style: const TextStyle(fontSize: 16, color: Colors.white),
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

  // ------------------------- Tactical Calculators & Objectives System -------------------------

  void _showTacticalCalculatorsModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161F33),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.calculate, color: AppColors.primaryGold, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'الحاسبات التكتيكية الميدانية (حسابات محلية معزولة)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'حاسبات شخصية تعمل محلياً دون مساس بالبيانات السحابية المعتمدة للحرب إلا بحفظ صريح.',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              const Divider(color: Colors.white24, height: 20),
              ListTile(
                leading: const Icon(
                  Icons.military_tech,
                  color: AppColors.primaryGold,
                ),
                title: const Text(
                  'حاسبة تدريب الجيش والهدف العكسي',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'حساب القوات والموارد والتسريعات المطلوبة أو حساب أقصى تدريب متاح',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_left, color: Colors.white38),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const TrainingCalculatorScreen(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.healing, color: Colors.tealAccent),
                title: const Text(
                  'حاسبة العلاج والمورد الحرج (عنق الزجاجة)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'تحليل قدرة العلاج القصوى، موارد النقص، ودعم وضع حرب المجد',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_left, color: Colors.white38),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const HealingCalculatorScreen(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.speed, color: Colors.orangeAccent),
                title: const Text(
                  'حاسبة تسريعات المسيرة والوصول التكتيكي',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'إحداثيات الهجوم، مسافات المسيرة، وخصم الثواني والنسب المئوية',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_left, color: Colors.white38),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          MarchSpeedupScreen(isDarkMode: widget.isDarkMode),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.hourglass_top,
                  color: Colors.lightBlueAccent,
                ),
                title: const Text(
                  'محول وموزع التسريعات التكتيكي',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'تخصيص تسريعات التدريب والعلاج والحر دون خصم المخزون الفعلي',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_left, color: Colors.white38),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SpeedupConverterScreen(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.history, color: Colors.purpleAccent),
                title: const Text(
                  'سجلات الحسابات والمسودات التكتيكية',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'استعراض السجلات المحفوظة محلياً',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_left, color: Colors.white38),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CalculationRecordsScreen(
                        calculatorTitle: 'سجلات الحرب التكتيكية',
                        calculatorType: 'war_tactical',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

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

  Future<void> _seedDefaultObjectivesForCurrentWar() async {
    if (_selectedWar == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cat = _selectedWar!.category;

    if (cat == WarCategory.palaceWar || cat == WarCategory.kingdomWar) {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_palace_atk_$nowMs',
          warId: _selectedWar!.id,
          name: 'هجوم القصر الملكي',
          type: ObjectiveType.palace,
          role: ObjectiveRole.attack,
          status: ObjectiveStatus.active,
          instructions: 'تنسيق ضربات الخصم وكسر تحصينات القصر',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_palace_def_$nowMs',
          warId: _selectedWar!.id,
          name: 'دفاع القصر وتثبيت الحامية',
          type: ObjectiveType.palace,
          role: ObjectiveRole.defense,
          status: ObjectiveStatus.active,
          instructions: 'تثبيت المشاة والدفاع وتناوب الحاميات',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_light_e_$nowMs',
          warId: _selectedWar!.id,
          name: 'منارة القصر الشرقية',
          type: ObjectiveType.lighthouse,
          role: ObjectiveRole.rally,
          status: ObjectiveStatus.contested,
          instructions: 'السيطرة على المنارة لتقليل ضرر قذاف العدو',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_throne_$nowMs',
          warId: _selectedWar!.id,
          name: 'عرش السلاطين المركزي',
          type: ObjectiveType.throne,
          role: ObjectiveRole.support,
          status: ObjectiveStatus.active,
          instructions: 'حماية وتأمين العرش للسيطرة النهائية',
          createdAt: DateTime.now(),
        ),
      );
    } else if (cat == WarCategory.pyramidWar) {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_pyramid_$nowMs',
          warId: _selectedWar!.id,
          name: 'هرم القوة العظمى',
          type: ObjectiveType.pyramidTarget,
          role: ObjectiveRole.attack,
          status: ObjectiveStatus.active,
          instructions: 'السيطرة على قلب الهرم وجمع النقاط',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_pyramid_g_$nowMs',
          warId: _selectedWar!.id,
          name: 'حامية بوابة الهرم',
          type: ObjectiveType.pyramidTarget,
          role: ObjectiveRole.defense,
          status: ObjectiveStatus.active,
          instructions: 'صد مسيرات الخصوم ومنع اختراق البوابة',
          createdAt: DateTime.now(),
        ),
      );
    } else if (cat == WarCategory.relicsWar) {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_relic_$nowMs',
          warId: _selectedWar!.id,
          name: 'الآثار القديمة المقدسة',
          type: ObjectiveType.relicTarget,
          role: ObjectiveRole.rally,
          status: ObjectiveStatus.active,
          instructions: 'حشد القوات لاحتلال الآثار',
          createdAt: DateTime.now(),
        ),
      );
    } else {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_obj1_$nowMs',
          warId: _selectedWar!.id,
          name: 'الهدف الاستراتيجي الأول (هجوم)',
          type: ObjectiveType.custom,
          role: ObjectiveRole.attack,
          status: ObjectiveStatus.active,
          instructions: 'حشد القوات لضرب نقاط الخصم',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_obj2_$nowMs',
          warId: _selectedWar!.id,
          name: 'الموقع الدفاعي الثاني (حماية)',
          type: ObjectiveType.custom,
          role: ObjectiveRole.defense,
          status: ObjectiveStatus.active,
          instructions: 'تأمين وتعزيز التحصينات',
          createdAt: DateTime.now(),
        ),
      );
    }

    if (mounted && _selectedWar != null) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت تهيئة أهداف المعالم والقصر الافتراضية بنجاح.'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  void _showAssignPlayerDialog(WarBuildingObjective objective) {
    if (_participants.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يرجى إضافة مشاركين في تبويب المشاركين أولاً قبل التكليف.',
          ),
        ),
      );
      return;
    }
    String selectedPlayerId = _participants.first.playerId;
    ObjectiveRole selectedRole = objective.role;
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تكليف لاعب في: ${objective.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedPlayerId,
                    decoration: const InputDecoration(
                      labelText: 'اختيار اللاعب',
                      border: OutlineInputBorder(),
                    ),
                    items: _participants
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.playerId,
                            child: Text(p.playerName),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedPlayerId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'المهمة / الدور الميداني',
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
                  TextFormField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات وتكليفات تكتيكية',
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
                  final p = _participants.firstWhere(
                    (item) => item.playerId == selectedPlayerId,
                    orElse: () => WarParticipant(
                      id: '',
                      warId: objective.warId,
                      playerId: selectedPlayerId,
                      playerName: selectedPlayerId,
                      baselineArmy: 0,
                    ),
                  );
                  final assignment = PlayerObjectiveAssignment(
                    id: 'assign_${objective.id}_${selectedPlayerId}_$nowMs',
                    warId: objective.warId,
                    objectiveId: objective.id,
                    playerId: selectedPlayerId,
                    playerName: p.playerName,
                    assignedRole: selectedRole,
                    assignedBy:
                        _selectedWar?.coordinatorId ?? _currentRole.name,
                    assignedAt: DateTime.now(),
                    playerGroup: notesController.text.trim().isEmpty
                        ? null
                        : notesController.text.trim(),
                  );
                  await _repository.assignPlayerToObjective(assignment);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تكليف اللاعب بنجاح.'),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  }
                },
                child: const Text('حفظ التكليف'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReassignPlayerDialog(PlayerObjectiveAssignment assignment) {
    if (_objectives.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب أن يتوفر أكثر من هدف لإعادة التعيين والنقل.'),
        ),
      );
      return;
    }
    final otherObjectives = _objectives
        .where((o) => o.id != assignment.objectiveId)
        .toList();
    WarBuildingObjective selectedTarget = otherObjectives.first;
    ObjectiveRole selectedRole = assignment.assignedRole;
    final reasonController = TextEditingController(
      text: 'نقل تكتيكي لموازنة الدفاع والهجوم',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('إعادة تعيين / نقل اللاعب لهدف آخر'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'اللاعب: ${assignment.playerId}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<WarBuildingObjective>(
                    initialValue: selectedTarget,
                    decoration: const InputDecoration(
                      labelText: 'المبنى / الهدف الجديد',
                      border: OutlineInputBorder(),
                    ),
                    items: otherObjectives
                        .map(
                          (o) =>
                              DropdownMenuItem(value: o, child: Text(o.name)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() {
                          selectedTarget = v;
                          selectedRole = v.role;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'الدور في الهدف الجديد',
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
                  TextFormField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'سبب إعادة التعيين (إلزامي للتدقيق)',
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
                  final reason = reasonController.text.trim();
                  if (reason.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'سبب إعادة التعيين إلزامي لتوثيق حركة اللاعب في سجل التدقيق.',
                        ),
                      ),
                    );
                    return;
                  }
                  final actor =
                      _selectedWar?.coordinatorId ?? _currentRole.name;
                  await _repository.reassignPlayerObjective(
                    assignmentId: assignment.id,
                    newObjectiveId: selectedTarget.id,
                    newRole: selectedRole,
                    reassignedBy: actor,
                    reason: reason,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'تمت إعادة تعيين اللاعب وتوثيق الحركة في سجل التدقيق بنجاح.',
                        ),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  }
                },
                child: const Text('تأكيد النقل'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _unassignPlayer(PlayerObjectiveAssignment assignment) async {
    final actor = _selectedWar?.coordinatorId ?? _currentRole.name;
    final closed = assignment.closeAssignment(
      at: DateTime.now().toUtc(),
      reason: 'إنهاء التكليف يدوياً بواسطة المنسق ($actor)',
    );
    await _repository.assignPlayerToObjective(closed);
    if (mounted && _selectedWar != null) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إنهاء تكليف اللاعب بنجاح وتوثيقه في السجل.'),
        ),
      );
    }
  }

  void _showUpdateObjectiveStatusDialog(WarBuildingObjective objective) {
    ObjectiveStatus status = objective.status;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تحديث حالة ${objective.name}'),
            content: DropdownButtonFormField<ObjectiveStatus>(
              initialValue: status,
              decoration: const InputDecoration(
                labelText: 'الحالة الميدانية',
                border: OutlineInputBorder(),
              ),
              items: ObjectiveStatus.values
                  .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setDialogState(() => status = v);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final updated = objective.copyWith(status: status);
                  await _repository.saveObjective(updated);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                  }
                },
                child: const Text('تحديث'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteObjective(WarBuildingObjective obj) async {
    await _repository.deleteObjective(obj.id);
    if (mounted && _selectedWar != null) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حذف الهدف بنجاح.')));
    }
  }

  // 4. Objectives & Palace Buildings Tab
  Widget _buildObjectivesTab() {
    if (_selectedWar == null) {
      return const Center(
        child: Text(
          'يرجى اختيار أو إنشاء معركة لإدارة المباني والأهداف التكتيكية.',
          style: TextStyle(color: Colors.white60),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _canManageOpponents
          ? FloatingActionButton.extended(
              key: const Key('add_objective_inner_fab'),
              icon: const Icon(Icons.add_location_alt),
              label: const Text('إضافة هدف'),
              onPressed: _showAddObjectiveDialog,
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // Header Banner with Category & Role Guidance
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF161F33),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.primaryGold.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.castle,
                      color: AppColors.primaryGold,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'أهداف ومعالم ${_selectedWar!.category.label}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color:
                            WarCategoryRules.isRuleConfirmed(
                              _selectedWar!.category,
                            )
                            ? Colors.teal.withValues(alpha: 0.25)
                            : Colors.amber.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              WarCategoryRules.isRuleConfirmed(
                                _selectedWar!.category,
                              )
                              ? Colors.teal
                              : Colors.amber,
                        ),
                      ),
                      child: Text(
                        WarCategoryRules.isRuleConfirmed(_selectedWar!.category)
                            ? 'قواعد معتمدة'
                            : 'تحتاج تحديد',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color:
                              WarCategoryRules.isRuleConfirmed(
                                _selectedWar!.category,
                              )
                              ? Colors.tealAccent
                              : Colors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _selectedWar!.category.description,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 8),
                const Text(
                  'توزيع أدوار القصر والمعالم: هجوم، دفاع، حشود، تعزيز، وإسناد، مع تعيين المنسقين وتوثيق حركة التكليفات في سجل التدقيق دون طمس السجل التاريخي.',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (_objectives.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.castle_outlined,
                    size: 48,
                    color: Colors.white38,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'لم يتم تعيين مبانٍ أو أهداف تكتيكية لهذه المعركة بعد',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'يمكنك توليد الأهداف الافتراضية المناسبة لنوع الحرب بضغطة واحدة، أو إضافة أهداف مخصصة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                  const SizedBox(height: 14),
                  if (_canManageOpponents)
                    ElevatedButton.icon(
                      key: const Key('seed_default_objectives_btn'),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('تهيئة أهداف ومعالم الحرب تلقائياً'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGold,
                        foregroundColor: Colors.black87,
                      ),
                      onPressed: _seedDefaultObjectivesForCurrentWar,
                    ),
                ],
              ),
            ),
          ] else ...[
            ..._objectives.map((obj) => _buildObjectiveCard(obj)),
          ],
        ],
      ),
    );
  }

  Widget _buildObjectiveCard(WarBuildingObjective obj) {
    final activeAssignments = _assignments
        .where((a) => a.objectiveId == obj.id && a.isActive)
        .toList();

    Color roleColor;
    IconData roleIcon;
    switch (obj.role) {
      case ObjectiveRole.attack:
        roleColor = Colors.redAccent;
        roleIcon = Icons.gavel;
        break;
      case ObjectiveRole.defense:
        roleColor = Colors.blueAccent;
        roleIcon = Icons.shield;
        break;
      case ObjectiveRole.rally:
        roleColor = Colors.orangeAccent;
        roleIcon = Icons.group_work;
        break;
      case ObjectiveRole.reinforce:
        roleColor = Colors.greenAccent;
        roleIcon = Icons.security;
        break;
      case ObjectiveRole.support:
        roleColor = Colors.purpleAccent;
        roleIcon = Icons.healing;
        break;
    }

    Color statusColor;
    switch (obj.status) {
      case ObjectiveStatus.idle:
        statusColor = Colors.blueGrey;
        break;
      case ObjectiveStatus.active:
        statusColor = Colors.teal;
        break;
      case ObjectiveStatus.contested:
        statusColor = Colors.orange;
        break;
      case ObjectiveStatus.secured:
        statusColor = Colors.green;
        break;
      case ObjectiveStatus.lost:
        statusColor = Colors.red;
        break;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: roleColor.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: roleColor.withValues(alpha: 0.2),
                  child: Icon(roleIcon, color: roleColor, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        obj.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: roleColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: roleColor, width: 0.8),
                            ),
                            child: Text(
                              obj.role.label,
                              style: TextStyle(
                                color: roleColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: statusColor,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              obj.status.label,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (obj.targetKingdomNumber != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              'المملكة #${obj.targetKingdomNumber}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (_canManageOpponents) ...[
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (action) {
                      if (action == 'status') {
                        _showUpdateObjectiveStatusDialog(obj);
                      } else if (action == 'delete') {
                        _deleteObjective(obj);
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'status',
                        child: Row(
                          children: [
                            Icon(Icons.flag, size: 16),
                            SizedBox(width: 8),
                            Text('تحديث الحالة الميدانية'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete,
                              color: Colors.redAccent,
                              size: 16,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'حذف الهدف',
                              style: TextStyle(color: Colors.redAccent),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            if (obj.instructions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'تعليمات الهدف: ${obj.instructions}',
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
              ),
            ],
            const Divider(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'اللاعبون المكلفون (${activeAssignments.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                if (_canManageParticipants)
                  TextButton.icon(
                    onPressed: () => _showAssignPlayerDialog(obj),
                    icon: const Icon(Icons.person_add, size: 14),
                    label: const Text(
                      'تكليف لاعب',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
            if (activeAssignments.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'لا يوجد لاعبون مكلفون بهذا الهدف حالياً.',
                  style: TextStyle(fontSize: 11, color: Colors.white38),
                ),
              )
            else
              ...activeAssignments.map((a) {
                final participant = _participants.firstWhere(
                  (p) => p.playerId == a.playerId,
                  orElse: () => WarParticipant(
                    id: '',
                    warId: a.warId,
                    playerId: a.playerId,
                    playerName: a.playerName,
                    baselineArmy: 0,
                  ),
                );
                return Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person, size: 16, color: Colors.white60),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${participant.playerName} (${a.assignedRole.label})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (a.playerGroup != null)
                        Text(
                          '${a.playerGroup} ',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white54,
                          ),
                        ),
                      if (_canManageParticipants) ...[
                        IconButton(
                          icon: const Icon(
                            Icons.swap_horiz,
                            size: 16,
                            color: Colors.amber,
                          ),
                          tooltip:
                              'إعادة تعيين / نقل لمبنى آخر (مع توثيق السبب)',
                          onPressed: () => _showReassignPlayerDialog(a),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            size: 16,
                            color: Colors.redAccent,
                          ),
                          tooltip: 'إنهاء التكليف',
                          onPressed: () => _unassignPlayer(a),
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

  // 5. Opponents Tab
  Widget _buildOpponentsTab() {
    return Scaffold(
      body: _opponents.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(12),
              children: [
                OpponentTacticalAlertsCard(
                  warId: _selectedWar?.id ?? 'default_war',
                  opponents: _opponents,
                  canManage: _canManageOpponents,
                ),
                const SizedBox(height: 20),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 64,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 12),
                      const Text('لا توجد ممالك خصوم مسجلة لهذه الحرب'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _showAddOpponentDialog,
                        child: const Text('إضافة مملكة خصم جديدة'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('empty_open_rally_timer_btn'),
                        icon: const Icon(Icons.timer, color: Colors.amber),
                        label: const Text('فتح عداد الحشود التنازلي التكتيكي'),
                        onPressed: () {
                          final warId = _selectedWar?.id ?? 'default_war';
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RallyTimerScreen(
                                warId: warId,
                                canEdit: _canManageOpponents,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _opponents.length + 2,
              itemBuilder: (ctx, i) {
                if (i == 0) {
                  return OpponentTacticalAlertsCard(
                    warId: _selectedWar?.id ?? 'default_war',
                    opponents: _opponents,
                    canManage: _canManageOpponents,
                  );
                }
                if (i == 1) {
                  return Card(
                    key: const Key('rally_countdown_banner_card'),
                    color: Colors.amber.withValues(alpha: 0.12),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: const Icon(
                        Icons.timer,
                        color: Colors.amber,
                        size: 28,
                      ),
                      title: const Text(
                        'عداد الحشود التنازلي التكتيكي المباشر',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: const Text(
                        'متابعة تنازلية بدقة الثواني لحشود الخصوم مع +/- وتنبيهات الألوان',
                      ),
                      trailing: ElevatedButton(
                        key: const Key('open_rally_timer_action_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () {
                          final warId = _selectedWar?.id ?? 'default_war';
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RallyTimerScreen(
                                warId: warId,
                                canEdit: _canManageOpponents,
                              ),
                            ),
                          );
                        },
                        child: const Text('فتح العداد'),
                      ),
                    ),
                  );
                }
                final opp = _opponents[i - 2];
                final isMarching = opp.marchStatus == MarchStatus.marching;
                var countdownText = '00:00';
                if (isMarching && opp.marchArrivalTime != null) {
                  final diff = opp.marchArrivalTime!
                      .difference(DateTime.now())
                      .inSeconds;
                  countdownText = WarStatsEngine.formatSecondsToCountdown(diff);
                }

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'مملكة #${opp.kingdomNumber} - ${opp.leaderName} [${opp.allianceTag ?? ''}]',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            Chip(
                              label: Text(opp.marchStatus.label),
                              backgroundColor: isMarching
                                  ? Colors.red.withValues(alpha: 0.2)
                                  : Colors.grey.withValues(alpha: 0.2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // خاصيات الخصم الثلاث
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildTraitButton(
                              opp,
                              'مشاة',
                              opp.currentTraits.infantry,
                              () => _consumeOpponentTrait(opp, 'infantry'),
                            ),
                            _buildTraitButton(
                              opp,
                              'رماة',
                              opp.currentTraits.archers,
                              () => _consumeOpponentTrait(opp, 'archers'),
                            ),
                            _buildTraitButton(
                              opp,
                              'فرسان',
                              opp.currentTraits.cavalry,
                              () => _consumeOpponentTrait(opp, 'cavalry'),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        // تتبع مسيرة الخصم
                        Row(
                          children: [
                            const Icon(
                              Icons.directions_run,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(width: 8),
                            if (isMarching) ...[
                              Text(
                                'متحركة الآن! متبقي: $countdownText',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.redAccent,
                                ),
                              ),
                              const Spacer(),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.teal,
                                ),
                                onPressed: () =>
                                    _stopEnemyMarch(opp, MarchStatus.arrived),
                                child: const Text('وصلت الهدف'),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () =>
                                    _stopEnemyMarch(opp, MarchStatus.recalled),
                                child: const Text('عادت'),
                              ),
                            ] else ...[
                              const Text('لا توجد مسيرة نشطة حالياً'),
                              const Spacer(),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.timer),
                                label: const Text('إطلاق مسيرة (5 د)'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.redAccent,
                                ),
                                onPressed: () => _triggerEnemyMarch(opp),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: _canManageOpponents
          ? FloatingActionButton(
              key: const Key('add_opponent_fab'),
              onPressed: _showAddOpponentDialog,
              tooltip: 'إضافة خصم',
              child: const Icon(Icons.add_moderator),
            )
          : null,
    );
  }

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

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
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
      ],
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
