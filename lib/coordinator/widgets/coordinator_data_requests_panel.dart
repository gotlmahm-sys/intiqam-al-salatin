import 'package:flutter/material.dart';

import '../../theme.dart';
import '../services/data_request_repository.dart';

/// لوحة إدارة ومتابعة طلبات البيانات للمنسق وصاحب المملكة (Coordinator Data Requests Panel)
class CoordinatorDataRequestsPanel extends StatefulWidget {
  final int kingdomNumber;
  final String coordinatorId;
  final String coordinatorName;
  final DataRequestRepository? repository;
  final List<String> kingdomPlayerUids;

  const CoordinatorDataRequestsPanel({
    super.key,
    required this.kingdomNumber,
    required this.coordinatorId,
    required this.coordinatorName,
    this.repository,
    this.kingdomPlayerUids = const [],
  });

  @override
  State<CoordinatorDataRequestsPanel> createState() =>
      _CoordinatorDataRequestsPanelState();
}

class _CoordinatorDataRequestsPanelState
    extends State<CoordinatorDataRequestsPanel> {
  late final DataRequestRepository _repo;
  List<CoordinatorDataRequest> _requests = [];
  CoordinatorDataRequest? _selectedRequest;
  RequestAggregatedSummary? _selectedSummary;
  bool _isLoading = true;
  bool _isLoadingDetails = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalDataRequestRepository();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() => _isLoading = true);
    final reqs = await _repo.getKingdomRequests(
      kingdomNumber: widget.kingdomNumber,
    );
    if (!mounted) return;
    setState(() {
      _requests = reqs;
      _isLoading = false;
    });

    if (reqs.isNotEmpty && _selectedRequest == null) {
      _selectRequest(reqs.first);
    }
  }

  Future<void> _selectRequest(CoordinatorDataRequest req) async {
    setState(() {
      _selectedRequest = req;
      _isLoadingDetails = true;
    });

    final summary = await _repo.getRequestSummary(
      req.id,
      kingdomNumber: widget.kingdomNumber,
      kingdomPlayerUids: widget.kingdomPlayerUids,
    );

    if (!mounted) return;
    setState(() {
      _selectedSummary = summary;
      _isLoadingDetails = false;
    });
  }

  void _showCreateRequestDialog() {
    DataRequestType selectedType = DataRequestType.armyFormations;
    final titleCtrl = TextEditingController(
      text: 'تحديث تشكيلات الجيش لجميع القلاع',
    );
    final instructionsCtrl = TextEditingController(
      text: 'يرجى مراجعة وتأكيد أعداد الجيش قبل معركة الغد.',
    );
    DateTime selectedDeadline = DateTime.now().add(const Duration(hours: 24));
    final targetsCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.add_task, color: AppColors.primaryBronze),
                  SizedBox(width: 8),
                  Text('إنشاء طلب بيانات ميداني جديد'),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'نوع البيانات المطلوبة:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<DataRequestType>(
                      key: const Key('request_type_dropdown'),
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: DataRequestType.values.map((t) {
                        return DropdownMenuItem(
                          value: t,
                          child: Text(t.labelArabic),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedType = val;
                            if (val == DataRequestType.armyFormations) {
                              titleCtrl.text =
                                  'تحديث تشكيلات الجيش لجميع القلاع';
                            } else if (val == DataRequestType.speedupsBalance) {
                              titleCtrl.text =
                                  'حصر رصيد التسريعات المتاحة للمملكة';
                            } else {
                              titleCtrl.text =
                                  'تحديث أرصدة الموارد ومصابي المستشفى';
                            }
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const Key('request_title_input'),
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'عنوان الطلب',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const Key('request_instructions_input'),
                      controller: instructionsCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'تعليمات وتوجيهات للاعبين',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const Key('request_targets_input'),
                      controller: targetsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'معرفات اللاعبين المستهدفين (UIDs)',
                        hintText:
                            'اتركه فارغاً لطلب البيانات من جميع لاعبي المملكة',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 18,
                          color: AppColors.primaryBronze,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'الموعد النهائي: ${selectedDeadline.year}/${selectedDeadline.month}/${selectedDeadline.day} ${selectedDeadline.hour}:${selectedDeadline.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton.icon(
                  key: const Key('submit_create_request_btn'),
                  icon: const Icon(Icons.send, size: 16),
                  label: const Text('إرسال الطلب للاعبين'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBronze,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final cleanTitle = titleCtrl.text.trim();
                    if (cleanTitle.isEmpty) return;

                    List<String> targets = [];
                    final rawTargets = targetsCtrl.text.trim();
                    if (rawTargets.isNotEmpty) {
                      targets = rawTargets
                          .split(RegExp(r'[,،\s]+'))
                          .where((s) => s.isNotEmpty)
                          .toList();
                    }

                    final req = CoordinatorDataRequest(
                      id: 'req_${DateTime.now().millisecondsSinceEpoch}',
                      kingdomNumber: widget.kingdomNumber,
                      coordinatorId: widget.coordinatorId,
                      coordinatorName: widget.coordinatorName,
                      type: selectedType,
                      title: cleanTitle,
                      instructions: instructionsCtrl.text.trim(),
                      targetPlayerUids: targets,
                      createdAt: DateTime.now(),
                      deadline: selectedDeadline,
                    );

                    await _repo.createRequest(req);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    await _loadRequests();
                    _selectRequest(req);

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'تم إنشاء وإرسال طلب البيانات للاعبين بنجاح.',
                        ),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Column(
      children: [
        // ترويسة اللوحة وزر إنشاء الطلب
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.assignment_outlined,
                    color: AppColors.primaryBronze,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'طلبات البيانات الميدانية (مملكة ${widget.kingdomNumber})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                key: const Key('create_data_request_btn'),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('طلب بيانات جديد'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                onPressed: _showCreateRequestDialog,
              ),
            ],
          ),
        ),

        // قائمة الطلبات الأفقية للاختيار
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(24.0),
            child: CircularProgressIndicator(),
          )
        else if (_requests.isEmpty)
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined, size: 40, color: textMuted),
                  const SizedBox(height: 8),
                  Text(
                    'لا توجد طلبات بيانات نشطة أو سابقة لهذه المملكة.',
                    style: TextStyle(color: textMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Container(
            height: 48,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _requests.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, idx) {
                final req = _requests[idx];
                final isSelected = req.id == _selectedRequest?.id;

                return ChoiceChip(
                  key: Key('select_request_chip_${req.id}'),
                  label: Text('${req.title} (${req.status.labelArabic})'),
                  selected: isSelected,
                  selectedColor: AppColors.primaryBronze.withValues(alpha: 0.2),
                  onSelected: (_) => _selectRequest(req),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // ملخص إحصائي وجدول الاستجابات للطلب المحدد
          if (_isLoadingDetails)
            const Padding(
              padding: EdgeInsets.all(24.0),
              child: CircularProgressIndicator(),
            )
          else if (_selectedSummary != null)
            _buildAggregatedSummaryView(
              _selectedSummary!,
              cardBg,
              borderColor,
              textMuted,
            ),
        ],
      ],
    );
  }

  Widget _buildAggregatedSummaryView(
    RequestAggregatedSummary summary,
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.request.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'النوع: ${summary.request.type.labelArabic} | منشئ الطلب: ${summary.request.coordinatorName}',
                      style: TextStyle(fontSize: 12, color: textMuted),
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
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'نسبة الاستجابة: ${summary.responsePercentage.toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // كروت المؤشرات الأربعة
          Row(
            children: [
              _buildKpiCard(
                'المستهدفون',
                summary.targetCount.toString(),
                Icons.people_outline,
                Colors.blue,
              ),
              const SizedBox(width: 8),
              _buildKpiCard(
                'استجابوا',
                summary.respondedCount.toString(),
                Icons.check_circle_outline,
                Colors.green,
                key: const Key('kpi_responded_count'),
              ),
              const SizedBox(width: 8),
              _buildKpiCard(
                'لم يستجيبوا',
                summary.pendingCount.toString(),
                Icons.pending_actions,
                Colors.orange,
                key: const Key('kpi_pending_count'),
              ),
              const SizedBox(width: 8),
              _buildKpiCard(
                'متأخرون',
                summary.lateCount.toString(),
                Icons.alarm,
                Colors.red,
                key: const Key('kpi_late_count'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // جدول استجابات اللاعبين
          const Text(
            'جدول الاستجابات المستلمة:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 8),

          if (summary.responses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Center(
                child: Text(
                  'بانتظار استجابات اللاعبين المستهدفين...',
                  style: TextStyle(color: textMuted, fontSize: 12),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 40,
                dataRowMaxHeight: 44,
                columns: const [
                  DataColumn(label: Text('القلعة / اللاعب')),
                  DataColumn(label: Text('المعرف (UID)')),
                  DataColumn(label: Text('وقت الإرسال')),
                  DataColumn(label: Text('الحالة الزمانية')),
                  DataColumn(label: Text('تفاصيل الاستجابة')),
                ],
                rows: summary.responses.map((resp) {
                  return DataRow(
                    cells: [
                      DataCell(Text('${resp.castleName} (${resp.playerName})')),
                      DataCell(Text(resp.playerUid)),
                      DataCell(
                        Text(
                          '${resp.submittedAt.hour}:${resp.submittedAt.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                      DataCell(
                        resp.isLate
                            ? const Text(
                                'متأخر ⚠️',
                                style: TextStyle(
                                  color: Colors.red,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              )
                            : const Text(
                                'في الموعد ✅',
                                style: TextStyle(
                                  color: Colors.green,
                                  fontSize: 11,
                                ),
                              ),
                      ),
                      DataCell(
                        TextButton(
                          key: Key('view_response_details_${resp.playerUid}'),
                          child: const Text('معاينة'),
                          onPressed: () => _showResponseDetailsDialog(resp),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKpiCard(
    String label,
    String value,
    IconData icon,
    Color color, {
    Key? key,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 4),
            Text(
              value,
              key: key,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 10)),
          ],
        ),
      ),
    );
  }

  void _showResponseDetailsDialog(PlayerDataResponse resp) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('تفاصيل استجابة قلعة: ${resp.castleName}'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('اللاعب: ${resp.playerName} (UID: ${resp.playerUid})'),
                Text('وقت الإرسال: ${resp.submittedAt.toLocal()}'),
                const Divider(),
                if (resp.type == DataRequestType.armyFormations &&
                    resp.troopsData != null) ...[
                  const Text(
                    'إجمالي الجيش المرسل:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text('${resp.troopsData!.totalTroops} جندي'),
                  Text(
                    'مشاة: ${resp.troopsData!.totalInfantry} | فرسان: ${resp.troopsData!.totalCavalry}',
                  ),
                  Text(
                    'رماة: ${resp.troopsData!.totalArchers} | عربات: ${resp.troopsData!.totalChariots}',
                  ),
                ] else if (resp.type == DataRequestType.speedupsBalance &&
                    resp.speedupsData != null) ...[
                  const Text(
                    'رصيد التسريعات المشترك:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'إجمالي الساعات: ${resp.speedupsData!.totalHours.toStringAsFixed(1)} ساعة',
                  ),
                ] else if (resp.type == DataRequestType.resourcesAndHospital &&
                    resp.resourcesData != null) ...[
                  const Text(
                    'أرصدة الموارد المشتركة:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'قمح مباشر: ${resp.resourcesData!.wheat.direct.toStringAsFixed(0)}',
                  ),
                  Text(
                    'خشب مباشر: ${resp.resourcesData!.wood.direct.toStringAsFixed(0)}',
                  ),
                  Text(
                    'حديد مباشر: ${resp.resourcesData!.iron.direct.toStringAsFixed(0)}',
                  ),
                  Text(
                    'فضة مباشر: ${resp.resourcesData!.silver.direct.toStringAsFixed(0)}',
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }
}
