import 'package:flutter/material.dart';

import '../../calculators/models/calculator_display_settings.dart';
import '../../coordinator/models/coordinator_army_models.dart';
import '../../coordinator/services/data_request_repository.dart';
import '../../core/services/data_ownership_service.dart';
import '../../theme.dart';
import '../services/player_coordinator_sharing_service.dart';

/// واجهة استعراض بيانات اللاعب المخصصة للمنسق (CoordinatorPlayerDetailSheet)
/// مصممة خصيصاً لدور المنسق:
/// 1. لا تنقل شاشة اللاعب الكاملة للمنسق ولا تتيح له تعديل مدخلات اللاعب الشخصية.
/// 2. تعرض فقط الأقسام المشتركة فعلياً (جيش، موارد، تسريعات) مع مؤشر الحداثة.
/// 3. تعرض تنبيهاً واضحاً للأقسام غير المشتركة («بيانات غير مشتركة من قِبل اللاعب»).
/// 4. تتيح للمنسق طلب تحديث البيانات التكتيكية دون انتهاك الخصوصية.
class CoordinatorPlayerDetailSheet extends StatefulWidget {
  final CoordinatorArmyRecord record;
  final PlayerCoordinatorSharingService? sharingService;
  final DataRequestRepository? requestRepository;
  final VoidCallback? onRequestUpdate;

  const CoordinatorPlayerDetailSheet({
    super.key,
    required this.record,
    this.sharingService,
    this.requestRepository,
    this.onRequestUpdate,
  });

  static Future<void> show(
    BuildContext context, {
    required CoordinatorArmyRecord record,
    PlayerCoordinatorSharingService? sharingService,
    DataRequestRepository? requestRepository,
    VoidCallback? onRequestUpdate,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CoordinatorPlayerDetailSheet(
        record: record,
        sharingService: sharingService,
        requestRepository: requestRepository,
        onRequestUpdate: onRequestUpdate,
      ),
    );
  }

  @override
  State<CoordinatorPlayerDetailSheet> createState() =>
      _CoordinatorPlayerDetailSheetState();
}

class _CoordinatorPlayerDetailSheetState
    extends State<CoordinatorPlayerDetailSheet> {
  late final PlayerCoordinatorSharingService _sharingService;
  late final DataRequestRepository _requestRepo;
  bool _isLoading = true;
  List<DataShareRecord> _activeShares = [];

  @override
  void initState() {
    super.initState();
    _sharingService =
        widget.sharingService ?? PlayerCoordinatorSharingService();
    _requestRepo = widget.requestRepository ?? LocalDataRequestRepository();
    _loadShares();
  }

  Future<void> _loadShares() async {
    setState(() => _isLoading = true);
    final shares = await DataOwnershipService.instance.getActiveShares(
      userId: widget.record.playerUid,
    );
    if (mounted) {
      setState(() {
        _activeShares = shares;
        _isLoading = false;
      });
    }
  }

  bool _isShared(String dataType) {
    // إذا كان السجل مسجلاً في جدول الجيش، يعتبر الجيش مشتركاً ما لم تُلغَ المشاركة
    if (dataType == 'army') {
      if (_activeShares.any((s) => s.dataType == 'army' && s.isRevoked)) {
        return false;
      }
      return _activeShares.any((s) => s.dataType == 'army' && s.isActive) ||
          widget.record.troops.totalTroops > 0;
    }
    return _activeShares.any(
      (s) => s.dataType == dataType && s.isActive,
    );
  }

  String _formatStaleness(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) {
      return 'قبل ${diff.inMinutes} دقيقة';
    } else if (diff.inHours < 24) {
      return 'قبل ${diff.inHours} ساعة';
    } else {
      return 'قبل ${diff.inDays} يوم';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    final r = widget.record;
    final armyShared = _isShared('army');
    final resourcesShared = _isShared('resources');
    final speedupsShared = _isShared('speedups');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        key: const Key('coordinator_player_detail_sheet'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            // Handle bar
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header info
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBronze.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primaryBronze),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              r.castleName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (r.allianceTag.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.secondaryNavy.withValues(
                                    alpha: 0.2,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '[${r.allianceTag}]',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.secondaryNavy,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          'معرّف اللاعب: ${r.playerUid.isNotEmpty ? r.playerUid : "—"} • م#${r.kingdomNumber}',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Body
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Notice banner: Coordinator Read-Only Access
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryNavy.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.secondaryNavy.withValues(alpha: 0.4),
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.visibility_outlined,
                                color: AppColors.secondaryNavy,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'واجهة استعراض تكتيكي للمنسق: يمكنك الاطلاع فقط على الأقسام المصرح بها من قِبل اللاعب، ولا يمكن تعديل بياناته الشخصية.',
                                  style: TextStyle(fontSize: 11.5, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Section 1: Army
                        _buildSectionCard(
                          title: 'تشكيلات الجيش والوحدات',
                          icon: Icons.groups_outlined,
                          isShared: armyShared,
                          lastSharedAt: r.recordedAt,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'إجمالي الجيش: ${CalculatorSettingsRepository.formatNumberWithUnit(r.troops.totalTroops.toDouble(), NumberDisplayUnit.exact)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: AppColors.primaryBronze,
                                    ),
                                  ),
                                  Text(
                                    'القوة: ${CalculatorSettingsRepository.formatNumberWithUnit(r.combatPower, NumberDisplayUnit.compactMillions)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                children: [
                                  _buildBadge(
                                    'مشاة: ${r.troops.totalInfantry}',
                                    const Color(0xFF3B82F6),
                                  ),
                                  _buildBadge(
                                    'رماة: ${r.troops.totalArchers}',
                                    const Color(0xFF10B981),
                                  ),
                                  _buildBadge(
                                    'فرسان: ${r.troops.totalCavalry}',
                                    const Color(0xFFF59E0B),
                                  ),
                                  _buildBadge(
                                    'عربات: ${r.troops.totalChariots}',
                                    const Color(0xFF8B5CF6),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Section 2: Resources
                        _buildSectionCard(
                          title: 'الموارد والأرصدة',
                          icon: Icons.inventory_2_outlined,
                          isShared: resourcesShared,
                          child: const Text(
                            'أرصدة الموارد السبعة متاحة في لقطة المشاركة الأخيرة.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Section 3: Speedups
                        _buildSectionCard(
                          title: 'التسريعات ومخزون الساعات',
                          icon: Icons.speed_outlined,
                          isShared: speedupsShared,
                          child: const Text(
                            'مخزون التسريعات متاح في لقطة المشاركة الأخيرة.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Section 4: Castle Personal Info (Always Private to Player)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkSurfaceSubtle
                                : AppColors.lightSurfaceSubtle,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: borderColor.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.lock_outline,
                                color: Colors.grey,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'بيانات القلعة الشخصية والتطويرات محمية',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'المارد، الأختام، الأبطال، البطاقات، والقوالب هي بيانات خاصة باللاعب فقط ولا يمكن للمنسق الاطلاع عليها دون مشاركة صريحة.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),

            // Bottom Actions
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      key: const Key('coordinator_request_update_btn'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onRequestUpdate?.call();
                      },
                      icon: const Icon(Icons.send_outlined, size: 18),
                      label: const Text('طلب تحديث بيانات تكتيكية'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBronze,
                        foregroundColor: const Color(0xFF1A1408),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required bool isShared,
    DateTime? lastSharedAt,
    Widget? child,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurfaceSubtle : AppColors.lightSurfaceSubtle;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isShared
              ? borderColor
              : AppColors.statusWarning.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isShared ? AppColors.primaryBronze : Colors.grey,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isShared
                      ? AppColors.statusSuccess.withValues(alpha: 0.15)
                      : AppColors.statusWarning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isShared ? 'مشترك مع المنسق' : 'غير مشترك',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: isShared
                        ? AppColors.statusSuccess
                        : AppColors.statusWarning,
                  ),
                ),
              ),
            ],
          ),
          if (lastSharedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'حداثة البيانات: ${_formatStaleness(lastSharedAt)}',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
          const SizedBox(height: 10),
          if (isShared && child != null)
            child
          else
            Text(
              'هذا القسم لم يشاركه اللاعب معك. البيانات غير متاحة بسبب عدم وجود مشاركة وليس بسبب خطأ في النظام.',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
