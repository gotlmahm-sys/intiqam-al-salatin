import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';

import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../kingdom/widgets/kingdom_selector_widget.dart';
import '../../rbac/models/rbac_models.dart';
import '../../theme.dart';
import '../models/war_models.dart';
import '../services/war_repository.dart';
import '../war_stats_engine.dart';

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

  const WarManagementScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.overrideRole,
    this.overrideAssistantPermissions,
    this.repository,
    this.syncService,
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

  AppRole _currentRole = AppRole.player;
  Set<AssistantPermission> _assistantPermissions = {};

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
  Timer? _countdownTimer;
  VoidCallback? _kingdomListener;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? LocalWarRepository();
    _syncService = widget.syncService ?? CloudDataSyncService();
    _tabController = TabController(length: 5, vsync: this);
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
    super.dispose();
  }

  void _startMarchTicker() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _opponents.any((o) => o.marchStatus == MarchStatus.marching)) {
        setState(() {}); // refresh countdown
      }
    });
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final wars = await _repository.getWars();
    final templates = await _repository.getTemplates();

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
        _selectedWar = current;
      });
      if (current != null) {
        await _loadWarDetails(current.id);
      } else {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadWarDetails(String warId) async {
    final snaps = await _repository.getSnapshots(warId);
    final parts = await _repository.getParticipants(warId);
    final intervals = await _repository.getIntervals(warId);
    final entries = await _repository.getEntries(warId);
    final opps = await _repository.getOpponents(warId);
    final logs = await _repository.getAuditLogs(warId);
    final atts = await _repository.getAttachments(warId);

    if (mounted) {
      setState(() {
        _snapshots = snaps;
        _participants = parts;
        _intervals = intervals;
        _entries = entries;
        _opponents = opps;
        _auditLogs = logs;
        _attachments = atts;
        _isLoading = false;
      });
    }
  }

  // ------------------------- Cloud Sync & Attachment Actions (REQ-44, REQ-47) -------------------------

  Future<void> _syncWarsWithCloud() async {
    setState(() => _isSyncing = true);
    try {
      final count = await _syncService.syncWars();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_syncService.isCloudAvailable
                ? 'تمت مزامنة $count معركة بنجاح مع السحابة.'
                : 'تم حفظ $count معركة محلياً (وضع عدم الاتصال).'),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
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
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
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
                        final sizeKb = int.tryParse(sizeKbController.text.trim()) ?? 100;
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

                        final fileName = fileNameController.text.trim().isNotEmpty
                            ? fileNameController.text.trim()
                            : 'attachment_${DateTime.now().millisecondsSinceEpoch}.png';

                        final dummyBytes = Uint8List(sizeBytes);
                        final messenger = ScaffoldMessenger.of(this.context);

                        try {
                          final publicUrl = await _syncService.uploadWarAttachment(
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

  // ------------------------- Dialogs & Actions -------------------------

  void _showCreateWarDialog() {
    if (!_canCreateWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'هذه العملية مخصصة لمنسقي المملكة وصاحب المملكة فقط.',
          ),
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
    final instructionsController = TextEditingController(text: 'يرجى الالتزام بمواعيد إدخال الجيش');

    var selectedType = WarType.speedupsOnly;
    var selectedEntryMode = EntryMode.afterInterval;
    WarTemplate? selectedTemplate;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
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
                                durationController.text = tpl.durationHours.toString();
                                updatesController.text = tpl.updateCount.toString();
                                graceController.text = tpl.graceMinutes.toString();
                                selectedEntryMode = tpl.entryMode;
                                instructionsController.text = tpl.playerInstructions;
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
                      DropdownButtonFormField<WarType>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(
                          labelText: 'نوع الحرب ومصدر العلاج',
                          border: OutlineInputBorder(),
                        ),
                        items: WarType.values.map((t) {
                          return DropdownMenuItem(
                            value: t,
                            child: Text(t.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setDialogState(() => selectedType = val);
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
                      TextFormField(
                        controller: instructionsController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'تعليمات المنسق للمشاركين',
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
                    key: const Key('confirm_create_war_btn'),
                    onPressed: () async {
                      final newWar = WarEntity(
                        id: 'war_${DateTime.now().millisecondsSinceEpoch}',
                        title: titleController.text.trim().isEmpty
                            ? 'معركة المملكة'
                            : titleController.text.trim(),
                        warType: selectedType,
                        status: WarStatus.active,
                        opponentKingdomNumber:
                            int.tryParse(kingdomController.text.trim()) ?? 750,
                        startTime: DateTime.now(),
                        durationHours: int.tryParse(durationController.text.trim()) ?? 4,
                        updateCount: int.tryParse(updatesController.text.trim()) ?? 4,
                        graceMinutes: int.tryParse(graceController.text.trim()) ?? 10,
                        entryMode: selectedEntryMode,
                        coordinatorInstructions: instructionsController.text.trim(),
                        templateId: selectedTemplate?.id,
                      );

                      await _repository.saveWar(newWar, callerRole: _currentRole);
                      await _repository.generateDefaultIntervals(newWar);

                      // إضافة خصم افتراضي أولي للمملكة المدخلة
                      final initialOpponent = WarOpponentKingdom(
                        id: 'opp_${DateTime.now().millisecondsSinceEpoch}',
                        warId: newWar.id,
                        kingdomNumber: newWar.opponentKingdomNumber,
                        leaderName: 'قلعة الخصم الرئيسية',
                        allianceTag: 'RIV',
                      );
                      await _repository.saveOpponent(initialOpponent);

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
                      TextFormField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم اللاعب / القلعة',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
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
                        subtitle: const Text('فصل بياناته عن إحصائية المملكة الأساسية'),
                        value: isExternal,
                        onChanged: (val) => setDialogState(() => isExternal = val),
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
                      if (nameController.text.trim().isEmpty) return;

                      final part = WarParticipant(
                        id: 'part_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        playerId: uidController.text.trim().isEmpty
                            ? 'uid_${DateTime.now().millisecondsSinceEpoch}'
                            : uidController.text.trim(),
                        playerName: nameController.text.trim(),
                        baselineArmy: int.tryParse(armyController.text.trim()) ?? 1500000,
                        participationBudgetPct:
                            double.tryParse(budgetPctController.text.trim()) ?? 50.0,
                        lockedBaselineSpeedups:
                            double.tryParse(speedupController.text.trim()) ?? 1200.0,
                        lockedBaselineCoins:
                            double.tryParse(coinsController.text.trim()) ?? 500.0,
                        lockedBaselineResources:
                            double.tryParse(resController.text.trim()) ?? 80.0,
                        isExternal: isExternal,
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
    final isSelf = currentUserId.isNotEmpty &&
        (participant.playerId == currentUserId ||
            participant.playerName ==
                SupabaseAuthService.instance.currentSession.displayName);
    final canInput = isSelf ||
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

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: Text('إدخال فترة #${interval.intervalNumber} - ${participant.playerName}'),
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
                      TextFormField(
                        controller: lostController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الجيش المفقود (Lost)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: healedController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الجيش المعالج (Healed)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: addedController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الجيش المضاف تدريب/تعزيز (Added)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: speedupsController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'التسريعات (ساعة)',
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
                          labelText: 'الموارد المستهلكة (مليون)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        title: const Text('تعديل بديل بواسطة المنسق'),
                        value: isCoordinatorOverride,
                        onChanged: (val) => setDialogState(() => isCoordinatorOverride = val),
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
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      final source = isCoordinatorOverride
                          ? EntrySource.coordinatorOverride
                          : defaultSource;

                      final entry = WarEntry(
                        id: 'entry_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        intervalId: interval.id,
                        playerId: participant.playerId,
                        intervalNumber: interval.intervalNumber,
                        recordedAt: DateTime.now(),
                        entrySource: source,
                        armyLost: int.tryParse(lostController.text.trim()) ?? 0,
                        armyHealed: int.tryParse(healedController.text.trim()) ?? 0,
                        armyAdded: int.tryParse(addedController.text.trim()) ?? 0,
                        speedupsUsed: double.tryParse(speedupsController.text.trim()) ?? 0.0,
                        coinsUsed: double.tryParse(coinsController.text.trim()) ?? 0.0,
                        resourcesUsed: double.tryParse(resController.text.trim()) ?? 0.0,
                        overrideReason: isCoordinatorOverride ? reasonController.text.trim() : null,
                        coordinatorId: isCoordinatorOverride ? _selectedWar!.coordinatorId : null,
                      );

                      await _repository.saveEntry(entry);

                      // تسجيل لقطة تدقيق إذا كان تعديل منسق
                      if (isCoordinatorOverride) {
                        final audit = CoordinatorAuditLog(
                          id: 'log_${DateTime.now().millisecondsSinceEpoch}',
                          warId: _selectedWar!.id,
                          coordinatorId: _selectedWar!.coordinatorId,
                          action: 'إدخال بديل للفترة #${interval.intervalNumber}',
                          targetPlayerId: participant.playerId,
                          fieldChanged: 'army_lost / healed / speedups',
                          oldValue: 'لا يوجد أو سابق',
                          newValue: 'فقد ${entry.armyLost} | علاج ${entry.armyHealed}',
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
                          labelText: 'رمز الحلف (Tag)',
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
                                items: [0, 1, 2, 3, 4, 5].map((i) => DropdownMenuItem(value: i, child: Text('$i'))).toList(),
                                onChanged: (v) => setDialogState(() => infantry = v ?? 5),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('رماة'),
                              DropdownButton<int>(
                                value: archers,
                                items: [0, 1, 2, 3, 4, 5].map((i) => DropdownMenuItem(value: i, child: Text('$i'))).toList(),
                                onChanged: (v) => setDialogState(() => archers = v ?? 5),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('فرسان'),
                              DropdownButton<int>(
                                value: cavalry,
                                items: [0, 1, 2, 3, 4, 5].map((i) => DropdownMenuItem(value: i, child: Text('$i'))).toList(),
                                onChanged: (v) => setDialogState(() => cavalry = v ?? 5),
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
                        kingdomNumber: int.tryParse(kdController.text.trim()) ?? 751,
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
    final nameController = TextEditingController(text: 'قالب ${_selectedWar!.title}');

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
    await _repository.saveWar(updated, callerRole: _currentRole);
    setState(() => _selectedWar = updated);
    await _loadAllData();
  }

  // ------------------------- Build Views -------------------------

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('نظام الحروب والإحصائيات المتكامل'),
          leading: Navigator.canPop(context)
              ? IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                )
              : null,
          actions: [
            const KingdomSelectorWidget(),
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
              icon: Icon(widget.isDarkMode ? Icons.light_mode : Icons.dark_mode),
              onPressed: widget.onToggleTheme,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadAllData,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabs: const [
              Tab(icon: Icon(Icons.dashboard), text: 'نظرة عامة ودورة الحياة'),
              Tab(icon: Icon(Icons.people), text: 'المشاركون والميزانية'),
              Tab(icon: Icon(Icons.table_chart), text: 'الجداول الزمنية والإدخال'),
              Tab(icon: Icon(Icons.shield), text: 'ممالك الخصوم والمسيرة'),
              Tab(icon: Icon(Icons.analytics), text: 'التحليل وعنق الزجاجة'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  _buildWarSelectorHeader(),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildOverviewTab(),
                        _buildParticipantsTab(),
                        _buildEntriesGridTab(),
                        _buildOpponentsTab(),
                        _buildAnalyticsTab(),
                      ],
                    ),
                  ),
                ],
              ),
        floatingActionButton: (_tabController.index == 0 && _canCreateWar)
            ? FloatingActionButton.extended(
                key: const Key('create_war_fab'),
                onPressed: _showCreateWarDialog,
                icon: const Icon(Icons.add),
                label: const Text('معركة جديدة'),
              )
            : null,
      ),
    );
  }

  Widget _buildWarSelectorHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: widget.isDarkMode ? Colors.grey[900] : Colors.grey[100],
      child: Row(
        children: [
          const Icon(Icons.flag, color: AppColors.primaryGold),
          const SizedBox(width: 8),
          const Text('الحرب النشطة: ', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          Expanded(
            child: _wars.isEmpty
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
                  ),
          ),
          if (_canCreateWar)
            IconButton(
              key: const Key('create_war_header_btn'),
              icon: const Icon(Icons.add_circle, color: AppColors.primaryGold),
              tooltip: 'إنشاء حرب جديدة',
              onPressed: _showCreateWarDialog,
            ),
        ],
      ),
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
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل لقطة زمنية للجيش'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: baselineController,
                decoration: const InputDecoration(labelText: 'خط الأساس'),
              ),
              TextField(
                controller: lostController,
                decoration: const InputDecoration(labelText: 'الخسائر'),
              ),
              TextField(
                controller: healedController,
                decoration: const InputDecoration(labelText: 'المعالج'),
              ),
              TextField(
                controller: addedController,
                decoration: const InputDecoration(labelText: 'المضاف'),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              key: const Key('confirm_add_snapshot_btn'),
              onPressed: () async {
                final snap = WarSnapshot(
                  id: 'snap_${DateTime.now().millisecondsSinceEpoch}',
                  warId: _selectedWar!.id,
                  playerId: 'player_main',
                  baselineArmy: int.tryParse(baselineController.text) ?? 1000000,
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
    );
  }

  // 1. Overview & Lifecycle
  Widget _buildOverviewTab() {
    if (_selectedWar == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.security, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('لا توجد حروب مسجلة حالياً'),
            const SizedBox(height: 16),
            if (_canCreateWar)
              ElevatedButton(
                key: const Key('create_first_war_btn'),
                onPressed: _showCreateWarDialog,
                child: const Text('إنشاء معركة جديدة الآن'),
              )
            else
              const Padding(
                padding: EdgeInsets.all(8.0),
                child: Text(
                  'بانتظار قيام منسق المملكة بإنشاء وتفعيل المعركة.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
          ],
        ),
      );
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
                              backgroundColor: war.status == WarStatus.finished ? Colors.redAccent : null,
                            ),
                            onPressed: () => _updateWarStatus(WarStatus.finished),
                          ),
                      ],
                    ),
                  ],
                ),
                if (lastArmyStats != null) ...[
                  const Divider(height: 20),
                  const Text(
                    'إحصائيات الجيش الصافي (اللقطة الأخيرة)',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          const Text('الصافي الحالي', style: TextStyle(fontWeight: FontWeight.bold)),
                          Text('${lastArmyStats.currentArmy}', style: const TextStyle(fontSize: 16, color: Colors.teal, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Column(
                        children: [
                          const Text('الخسائر', style: TextStyle(fontWeight: FontWeight.bold)),
                          Text('${lastArmyStats.totalLost}', style: const TextStyle(fontSize: 16, color: Colors.redAccent, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Column(
                        children: [
                          const Text('المعالج', style: TextStyle(fontWeight: FontWeight.bold)),
                          Text('${lastArmyStats.totalHealed}', style: const TextStyle(fontSize: 16, color: Colors.green, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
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
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                    ),
                    _buildStatusChip(war.status),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'نوع الحرب: ${war.warType.label}',
                  style: const TextStyle(color: AppColors.primaryGold, fontWeight: FontWeight.bold),
                ),
                const Divider(height: 24),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _buildInfoItem('المدة', '${war.durationHours} ساعات'),
                    _buildInfoItem('عدد الإدخالات', '${war.updateCount} مرات'),
                    _buildInfoItem('نافذة السماح', '${war.graceMinutes} دقيقة'),
                    _buildInfoItem('مملكة الخصم الأساسية', '#${war.opponentKingdomNumber}'),
                    _buildInfoItem('نمط الإدخال', war.entryMode == EntryMode.duringInterval ? 'أثناء الفترة' : 'بعد الفترة'),
                  ],
                ),
                if (war.coordinatorInstructions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline, color: Colors.amber),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تعليمات المنسق: ${war.coordinatorInstructions}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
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
                const Text('إدارة دورة حياة المعركة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('تنشيط الحرب (Active)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: war.status == WarStatus.active ? Colors.green : null,
                      ),
                      onPressed: () => _updateWarStatus(WarStatus.active),
                    ),
                    ElevatedButton.icon(
                      key: const Key('freeze_war_btn'),
                      icon: const Icon(Icons.stop),
                      label: const Text('إنهاء وتجميد (Finished)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: war.status == WarStatus.finished ? Colors.redAccent : null,
                      ),
                      onPressed: () => _updateWarStatus(WarStatus.finished),
                    ),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.archive),
                      label: const Text('أرشفة (Archived)'),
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
                        const Icon(Icons.attach_file, color: AppColors.primaryGold),
                        const SizedBox(width: 8),
                        Text(
                          'مرفقات وتقارير المعركة (${_attachments.length})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
                      title: Text(att.fileName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        'الحجم: ${(att.fileSizeBytes / 1024).toStringAsFixed(1)} KB • التاريخ: ${att.uploadedAt.toLocal().toString().substring(0, 16)}',
                      ),
                      trailing: const Icon(Icons.check_circle, color: Colors.green, size: 18),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // 2. Participants Tab
  Widget _buildParticipantsTab() {
    return Scaffold(
      body: _participants.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.person_off, size: 64, color: Colors.grey),
                  const SizedBox(height: 12),
                  const Text('لا يوجد مشاركون مسجلون في هذه الحرب حتى الآن'),
                  const SizedBox(height: 12),
                  if (_canManageParticipants)
                    ElevatedButton(
                      key: const Key('add_first_participant_btn'),
                      onPressed: _showAddParticipantDialog,
                      child: const Text('إضافة مشارك وتثبيت لقطة الميزانية'),
                    ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _participants.length,
              itemBuilder: (ctx, i) {
                final p = _participants[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: p.isExternal ? Colors.orange : AppColors.primaryGold,
                      child: Text(
                        p.playerName.isNotEmpty ? p.playerName[0] : 'P',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Row(
                      children: [
                        Text(p.playerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(width: 8),
                        if (p.isExternal)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.orange.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('حليف خارجي', style: TextStyle(fontSize: 10, color: Colors.orange)),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('UID: ${p.playerId} | خط الأساس للجيش: ${p.baselineArmy}'),
                        Text(
                          'الميزانية المحجوزة (${p.participationBudgetPct}%): '
                          '${p.budgetedSpeedups.toStringAsFixed(1)} س تسريع | '
                          '${p.budgetedCoins.toStringAsFixed(0)} عملات | '
                          '${p.budgetedResources.toStringAsFixed(1)}M موارد',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.teal),
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_left),
                  ),
                );
              },
            ),
      floatingActionButton: _canManageParticipants
          ? FloatingActionButton(
              key: const Key('add_participant_fab'),
              onPressed: _showAddParticipantDialog,
              tooltip: 'إضافة مشارك',
              child: const Icon(Icons.person_add),
            )
          : null,
    );
  }

  // 3. Entries Grid Tab
  Widget _buildEntriesGridTab() {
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
                _buildLegendBadge(EntrySource.coordinatorOverride, Colors.purple),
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
              subtitle: Text('نافذة السماح حتى: ${_formatTime(interval.graceCloseTime)}'),
              children: [
                if (_participants.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('يرجى إضافة مشاركين أولاً لتسجيل إدخالات هذه الفترة'),
                  )
                else
                  ..._participants.map((p) {
                    final explicitEntry = _entries.cast<WarEntry?>().firstWhere(
                      (e) => e != null && e.intervalId == interval.id && e.playerId == p.playerId,
                      orElse: () => null,
                    );

                    // البحث عن آخر إدخال صالح سابق للاعب
                    final priorEntries = _entries
                        .where((e) => e.playerId == p.playerId && e.intervalNumber < interval.intervalNumber)
                        .toList()
                      ..sort((a, b) => b.intervalNumber.compareTo(a.intervalNumber));
                    final previousValid = priorEntries.isNotEmpty ? priorEntries.first : null;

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
                        border: Border(bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.2))),
                      ),
                      child: ListTile(
                        title: Row(
                          children: [
                            Text(p.playerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            _buildEntrySourceChip(resolved.entrySource),
                          ],
                        ),
                        subtitle: hasData
                            ? Text(
                                'فقد: ${resolved.armyLost} | علاج: ${resolved.armyHealed} | مضاف: ${resolved.armyAdded} | تسريع: ${resolved.speedupsUsed}س'
                                '${resolved.entrySource == EntrySource.inherited ? ' [موروثة من فترة #${previousValid?.intervalNumber ?? ''}]' : ''}',
                              )
                            : const Text('لا توجد بيانات مسجلة لهذا اللاعب حتى الآن'),
                        trailing: IconButton(
                          icon: Icon(explicitEntry != null ? Icons.edit : Icons.add_circle, color: AppColors.primaryGold),
                          tooltip: explicitEntry != null ? 'تعديل الإدخال' : 'إدخال بيانات',
                          onPressed: () => _showAddEntryDialog(interval, p),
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

  // 4. Opponents Tab
  Widget _buildOpponentsTab() {
    return Scaffold(
      body: _opponents.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.shield_outlined, size: 64, color: Colors.grey),
                  const SizedBox(height: 12),
                  const Text('لا توجد ممالك خصوم مسجلة لهذه الحرب'),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _showAddOpponentDialog,
                    child: const Text('إضافة مملكة خصم جديدة'),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _opponents.length,
              itemBuilder: (ctx, i) {
                final opp = _opponents[i];
                final isMarching = opp.marchStatus == MarchStatus.marching;
                var countdownText = '00:00';
                if (isMarching && opp.marchArrivalTime != null) {
                  final diff = opp.marchArrivalTime!.difference(DateTime.now()).inSeconds;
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
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ),
                            Chip(
                              label: Text(opp.marchStatus.label),
                              backgroundColor: isMarching ? Colors.red.withValues(alpha: 0.2) : Colors.grey.withValues(alpha: 0.2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // خاصيات الخصم الثلاث
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildTraitButton(opp, 'مشاة', opp.currentTraits.infantry, () => _consumeOpponentTrait(opp, 'infantry')),
                            _buildTraitButton(opp, 'رماة', opp.currentTraits.archers, () => _consumeOpponentTrait(opp, 'archers')),
                            _buildTraitButton(opp, 'فرسان', opp.currentTraits.cavalry, () => _consumeOpponentTrait(opp, 'cavalry')),
                          ],
                        ),
                        const Divider(height: 20),
                        // تتبع مسيرة الخصم
                        Row(
                          children: [
                            const Icon(Icons.directions_run, color: Colors.redAccent),
                            const SizedBox(width: 8),
                            if (isMarching) ...[
                              Text('متحركة الآن! متبقي: $countdownText', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                              const Spacer(),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                                onPressed: () => _stopEnemyMarch(opp, MarchStatus.arrived),
                                child: const Text('وصلت الهدف'),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () => _stopEnemyMarch(opp, MarchStatus.recalled),
                                child: const Text('عادت'),
                              ),
                            ] else ...[
                              const Text('لا توجد مسيرة نشطة حالياً'),
                              const Spacer(),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.timer),
                                label: const Text('إطلاق مسيرة (5 د)'),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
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

    for (final e in _entries) {
      totalLost += e.armyLost;
      totalHealed += e.armyHealed;
      totalAdded += e.armyAdded;
      totalSpeedupsUsed += e.speedupsUsed;
      totalCoinsUsed += e.coinsUsed;
      totalResourcesUsed += e.resourcesUsed;
    }

    final totalBaseline = _participants.fold<int>(0, (sum, p) => sum + p.baselineArmy);
    final armyStats = WarStatsEngine.computeArmyStats(
      baselineArmy: totalBaseline,
      armyLost: totalLost,
      armyHealed: totalHealed,
      armyAdded: totalAdded,
    );

    // حساب قدرة العلاج التراكمية المشتركة (Bottleneck Engine)
    final totalSpeedupStock = _participants.fold<double>(0.0, (s, p) => s + p.budgetedSpeedups);
    final totalCoinsStock = _participants.fold<double>(0.0, (s, p) => s + p.budgetedCoins);
    final totalResStock = _participants.fold<double>(0.0, (s, p) => s + p.budgetedResources);

    final healCapacity = WarStatsEngine.computeHealCapacity(
      warType: _selectedWar!.warType,
      speedupHoursAvailable: totalSpeedupStock,
      coinsAvailable: totalCoinsStock,
      resourcesMillionsAvailable: {'wheat': totalResStock / 2, 'wood': totalResStock / 2},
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
                const Text('إحصائيات الجيش المركزي (معادلة المشروع المعتمدة)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                const Text('Current Army = max(0, Baseline - Lost + Healed + Added)', style: TextStyle(fontFamily: 'monospace', color: Colors.blueGrey)),
                const Divider(height: 20),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    _buildStatPill('خط الأساس الكلي', '$totalBaseline', Colors.blue),
                    _buildStatPill('إجمالي الخسائر', '$totalLost', Colors.red),
                    _buildStatPill('إجمالي المعالج', '$totalHealed', Colors.green),
                    _buildStatPill('إجمالي المضاف', '$totalAdded', Colors.orange),
                    _buildStatPill('التسريعات المستهلكة', '${totalSpeedupsUsed.toStringAsFixed(1)} س', Colors.indigo),
                    _buildStatPill('العملات المستهلكة', totalCoinsUsed.toStringAsFixed(0), Colors.amber),
                    _buildStatPill('الموارد المستهلكة', '${totalResourcesUsed.toStringAsFixed(1)}M', Colors.brown),
                    _buildStatPill('الجيش الصافي الحالي', '${armyStats.currentArmy}', AppColors.primaryGold),
                    _buildStatPill('نسبة الفقد', '${armyStats.lossPct.toStringAsFixed(1)}%', Colors.redAccent),
                    _buildStatPill('المتبقي', '${armyStats.remainingPct.toStringAsFixed(1)}%', Colors.teal),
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
                const Text('محرك قدرة العلاج وتحديد المورد الحرج (Bottleneck)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 10),
                if (!healCapacity.applicable)
                  const Text('هذا النمط من الحروب يعتمد على تناقص الجيش فقط ولا يتطلب علاجاً.')
                else ...[
                  ...healCapacity.factors.map((f) {
                    final isLimiting = healCapacity.limitingFactor?.key == f.key;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isLimiting ? Colors.red.withValues(alpha: 0.08) : Colors.grey.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isLimiting ? Colors.redAccent : Colors.grey.withValues(alpha: 0.2),
                          width: isLimiting ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isLimiting ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                            color: isLimiting ? Colors.redAccent : Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${f.label} (المتاح: ${f.available.toStringAsFixed(1)} ${f.unit})',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Text('القدرة على علاج: ${f.units} جندي'),
                              ],
                            ),
                          ),
                          if (isLimiting)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.redAccent,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('العامل المحدد (سينفد أولاً)', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Text(
                    'القدرة المشتركة الحقيقية على العلاج: ${healCapacity.healableUnits} جندي',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal, fontSize: 15),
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
                  const Text('سجل تدقيق وتعديلات المنسق (Audit Log)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  ..._auditLogs.map((log) {
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_edu, color: Colors.purple),
                      title: Text('${log.action} - ${log.targetPlayerId}'),
                      subtitle: Text('السبب: ${log.reason} | القيمة: ${log.newValue}'),
                      trailing: Text(
                        _formatTime(log.timestamp),
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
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
      label: Text(status.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      backgroundColor: color,
    );
  }

  Widget _buildInfoItem(String title, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(val, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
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
          Text(title, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.bold)),
          Text(val, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildTraitButton(WarOpponentKingdom opp, String label, int count, VoidCallback onConsume) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        InkWell(
          onTap: count > 0 ? onConsume : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: count > 0 ? AppColors.primaryGold.withValues(alpha: 0.2) : Colors.grey.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: count > 0 ? AppColors.primaryGold : Colors.grey),
            ),
            child: Row(
              children: [
                Text('$count / 5', style: const TextStyle(fontWeight: FontWeight.bold)),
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
      case EntrySource.late:
        c = Colors.orange;
        break;
      case EntrySource.inherited:
        c = Colors.blue;
        break;
      case EntrySource.coordinatorOverride:
        c = Colors.purple;
        break;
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
      child: Text(src.label, style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildLegendBadge(EntrySource src, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(src.label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }

  String _formatTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
