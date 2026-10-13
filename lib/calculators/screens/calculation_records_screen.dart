import 'package:flutter/material.dart';

import '../../theme.dart';
import '../models/calculation_record.dart';
import '../models/troop_training_rate.dart';
import '../services/calculation_record_repository.dart';

/// شاشة استعراض سجلات الحسابات السابقة للحاسبة
class CalculationRecordsScreen extends StatefulWidget {
  final String calculatorType;
  final String calculatorTitle;

  const CalculationRecordsScreen({
    super.key,
    required this.calculatorType,
    required this.calculatorTitle,
  });

  @override
  State<CalculationRecordsScreen> createState() =>
      _CalculationRecordsScreenState();
}

class _CalculationRecordsScreenState extends State<CalculationRecordsScreen> {
  final _repository = LocalCalculationRecordRepository();
  List<CalculationRecord> _records = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    final list = await _repository.getRecords(
      calculatorType: widget.calculatorType,
    );
    if (mounted) {
      setState(() {
        _records = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteRecord(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حذف السجل'),
        content: const Text(
          'هل أنت متأكد من رغبتك في حذف هذا السجل من السجلات المحفوظة محلياً؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.statusDanger,
            ),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _repository.deleteRecord(id, calculatorType: widget.calculatorType);
      await _loadRecords();
    }
  }

  Future<void> _clearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد مسح السجلات'),
        content: const Text(
          'هل أنت متأكد من رغبتك في حذف جميع السجلات المحفوظة محلياً؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.statusDanger,
            ),
            child: const Text('مسح الكل'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _repository.clearAll(calculatorType: widget.calculatorType);
      await _loadRecords();
    }
  }

  void _showRecordDetails(CalculationRecord record) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    final soldiers = record.outputs['soldiers'] ?? 0;
    final power = record.outputs['combat_power'] ?? 0;
    final hours = record.inputs['training_hours'] ?? 0;
    final troopKind = getTroopKindLabel(
      record.inputs['troop_type']?.toString() ?? '',
    );
    final armyTier = getArmyTierLabel(
      record.inputs['army_tier']?.toString() ?? '',
    );
    final resources = record.outputs['required_resources'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final isHealing = record.calculatorType == 'healing_calculator';

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              top: 18,
              left: 20,
              right: 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isHealing
                            ? 'تفاصيل سجل العلاج'
                            : 'تفاصيل السجل التكتيكي',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const Divider(),
                  _buildDetailRow(
                    'تاريخ الحساب:',
                    _formatDate(record.calculatedAt),
                    textMuted,
                  ),
                  if (isHealing) ...[
                    _buildDetailRow(
                      'المصابون المطلوب علاجهم:',
                      '${_formatNumber((record.inputs['requested_wounded'] as num?)?.toInt() ?? 0)} جندي',
                      textMuted,
                    ),
                    _buildDetailRow(
                      'أقصى جنود يمكن علاجهم:',
                      '${_formatNumber((record.outputs['max_healable'] as num?)?.toInt() ?? 0)} جندي',
                      textMuted,
                      isBold: true,
                      highlightColor: AppColors.primaryBronze,
                    ),
                    _buildDetailRow(
                      'المصابون المتبقون (العجز):',
                      '${_formatNumber((record.outputs['remaining_wounded'] as num?)?.toInt() ?? 0)} جندي',
                      textMuted,
                    ),
                    _buildDetailRow(
                      'المورد الحاكم:',
                      '${record.outputs['bottleneck_label'] ?? 'غير محدد'}',
                      textMuted,
                      highlightColor: AppColors.statusWarning,
                    ),
                    if (record.inputs['is_glory_war'] == true)
                      _buildDetailRow(
                        'وضع المعركة:',
                        'حرب المجد (Glory War)',
                        textMuted,
                      ),
                  ] else ...[
                    _buildDetailRow(
                      'نوع ورتبة الجيش:',
                      '$troopKind - $armyTier',
                      textMuted,
                    ),
                    _buildDetailRow('ساعات التسريع:', '$hours ساعة', textMuted),
                    _buildDetailRow(
                      'الجنود المتوقع تدريبهم:',
                      _formatNumber(
                        soldiers is int
                            ? soldiers
                            : int.tryParse('$soldiers') ?? 0,
                      ),
                      textMuted,
                      isBold: true,
                    ),
                    _buildDetailRow(
                      'القوة القتالية المكتسبة:',
                      '+${_formatNumber(power is int ? power : int.tryParse('$power') ?? 0)}',
                      textMuted,
                      highlightColor: AppColors.primaryBronze,
                    ),
                    if (record.outputs['seconds_per_soldier'] != null)
                      _buildDetailRow(
                        'زمن تدريب الجندي الواحد:',
                        '${(record.outputs['seconds_per_soldier'] as num).toStringAsFixed(3)} ثانية',
                        textMuted,
                      ),
                    if (record.outputs['cycle_seconds'] != null)
                      _buildDetailRow(
                        'مدة دورة التدريب:',
                        '${record.outputs['cycle_seconds']} ثانية',
                        textMuted,
                      ),
                  ],
                  if (resources is Map && resources.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'الموارد المطلوبة المحسوبة:',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: resources.entries.map((e) {
                        return Chip(
                          label: Text(
                            '${_getResourceLabel(e.key.toString())}: ${_formatNumber((e.value as num?)?.toInt() ?? 0)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          backgroundColor: AppColors.secondaryNavy.withValues(
                            alpha: 0.12,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _getResourceLabel(String key) {
    switch (key) {
      case 'wheat':
        return 'قمح';
      case 'wood':
        return 'خشب';
      case 'iron':
        return 'حديد';
      case 'silver':
        return 'فضة';
      case 'crystal':
        return 'بلور';
      case 'meteor':
        return 'نيزك';
      case 'antidote':
        return 'ترياق';
      default:
        return key;
    }
  }

  Widget _buildDetailRow(
    String label,
    String value,
    Color textMuted, {
    bool isBold = false,
    Color? highlightColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: textMuted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: highlightColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context)
            ? const BackButton()
            : null,
        title: Text('سجل ${widget.calculatorTitle}'),
        actions: [
          if (_records.isNotEmpty)
            IconButton(
              tooltip: 'مسح السجل بالكامل',
              icon: const Icon(Icons.delete_sweep_outlined, size: 20),
              onPressed: _clearAll,
            ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _records.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history_outlined,
                        size: 54,
                        color: textMuted.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'لا توجد سجلات محفوظة حتى الآن',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'عند إجراء أي حساب، اضغط على زر «حفظ النتيجة في السجل» لحفظها محلياً واستعراضها في أي وقت دون إنترنت.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 850),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        horizontalMargin: 12,
                        columnSpacing: 16,
                        headingRowColor: WidgetStateProperty.all(
                          isDark
                              ? AppColors.darkSurfaceSubtle
                              : AppColors.lightSurfaceSubtle,
                        ),
                        columns: widget.calculatorType == 'healing_calculator'
                            ? const [
                                DataColumn(
                                  label: Text(
                                    'الإجراءات',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'الوقت والتاريخ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'المصابون',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'المعالج فعلياً',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'المورد الحاكم',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'الحالة',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ]
                            : const [
                                DataColumn(
                                  label: Text(
                                    'الإجراءات',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'الوقت والتاريخ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'نوع ورتبة الجيش',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'ساعات التدريب',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'الجنود المتوقعون',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'القوة المكتسبة',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                        rows: _records.map((record) {
                          if (widget.calculatorType == 'healing_calculator') {
                            final requested =
                                (record.inputs['requested_wounded'] as num?)
                                    ?.toInt() ??
                                0;
                            final maxHealable =
                                (record.outputs['max_healable'] as num?)
                                    ?.toInt() ??
                                0;
                            final bottleneck =
                                record.outputs['bottleneck_label']
                                    ?.toString() ??
                                'لا يوجد';
                            final isFully =
                                record.outputs['is_fully_healable'] == true;

                            return DataRow(
                              onSelectChanged: (_) =>
                                  _showRecordDetails(record),
                              cells: [
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _buildSyncBadge(record.syncStatus),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.info_outline,
                                          size: 18,
                                        ),
                                        tooltip: 'عرض التفاصيل',
                                        padding: const EdgeInsets.all(6),
                                        constraints: const BoxConstraints(
                                          minWidth: 32,
                                          minHeight: 32,
                                        ),
                                        onPressed: () =>
                                            _showRecordDetails(record),
                                      ),
                                      IconButton(
                                        key: Key('delete_record_${record.id}'),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 18,
                                        ),
                                        color: AppColors.statusDanger
                                            .withValues(alpha: 0.8),
                                        tooltip: 'حذف السجل',
                                        padding: const EdgeInsets.all(6),
                                        constraints: const BoxConstraints(
                                          minWidth: 32,
                                          minHeight: 32,
                                        ),
                                        onPressed: () =>
                                            _deleteRecord(record.id),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    _formatDate(record.calculatedAt),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    _formatNumber(requested),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    _formatNumber(maxHealable),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryBronze,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    bottleneck,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    isFully ? 'مكتمل' : 'عجز',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isFully
                                          ? AppColors.statusSuccess
                                          : AppColors.statusWarning,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }

                          final soldiers = record.outputs['soldiers'] ?? 0;
                          final power = record.outputs['combat_power'] ?? 0;
                          final hours = record.inputs['training_hours'] ?? 0;
                          final troopKind = getTroopKindLabel(
                            record.inputs['troop_type']?.toString() ?? '',
                          );
                          final armyTier = getArmyTierLabel(
                            record.inputs['army_tier']?.toString() ?? '',
                          );

                          return DataRow(
                            onSelectChanged: (_) => _showRecordDetails(record),
                            cells: [
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildSyncBadge(record.syncStatus),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.info_outline,
                                        size: 18,
                                      ),
                                      tooltip: 'عرض التفاصيل',
                                      padding: const EdgeInsets.all(6),
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      onPressed: () =>
                                          _showRecordDetails(record),
                                    ),
                                    IconButton(
                                      key: Key('delete_record_${record.id}'),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                      ),
                                      color: AppColors.statusDanger.withValues(
                                        alpha: 0.8,
                                      ),
                                      tooltip: 'حذف السجل',
                                      padding: const EdgeInsets.all(6),
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      onPressed: () => _deleteRecord(record.id),
                                    ),
                                  ],
                                ),
                              ),
                              DataCell(
                                Text(
                                  _formatDate(record.calculatedAt),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '$troopKind - $armyTier',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '$hours س',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                Text(
                                  _formatNumber(
                                    soldiers is int
                                        ? soldiers
                                        : int.tryParse('$soldiers') ?? 0,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '+${_formatNumber(power is int ? power : int.tryParse('$power') ?? 0)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryBronze,
                                  ),
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSyncBadge(SyncStatus status) {
    Color bg;
    Color fg;
    String text;

    switch (status) {
      case SyncStatus.localOnly:
        bg = AppColors.secondaryNavy.withValues(alpha: 0.15);
        fg = AppColors.secondaryNavy;
        text = 'محلي';
        break;
      case SyncStatus.pendingSync:
        bg = AppColors.statusWarning.withValues(alpha: 0.15);
        fg = AppColors.statusWarning;
        text = 'بانتظار المزامنة';
        break;
      case SyncStatus.synced:
        bg = AppColors.statusSuccess.withValues(alpha: 0.15);
        fg = AppColors.statusSuccess;
        text = 'محفوظ سحابياً';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final y = dt.year;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y/$m/$d $hh:$mm';
  }

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }
}
