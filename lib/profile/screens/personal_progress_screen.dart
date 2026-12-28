import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/app_state_view.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../core/widgets/unified_data_table.dart';
import '../../theme.dart';
import '../services/personal_progress_engine.dart';
import '../services/player_data_audit_service.dart';

/// شاشة سجل التغييرات والتطور الشخصي للاعب (تفصل التطور العام عن الحرب)
class PersonalProgressScreen extends StatefulWidget {
  final String? initialFieldKey;
  final VoidCallback? onToggleTheme;
  final bool isDarkMode;

  const PersonalProgressScreen({
    super.key,
    this.initialFieldKey,
    this.onToggleTheme,
    this.isDarkMode = false,
  });

  @override
  State<PersonalProgressScreen> createState() => _PersonalProgressScreenState();
}

class _PersonalProgressScreenState extends State<PersonalProgressScreen> {
  String _selectedField = 'combat_power';
  PersonalProgressRange _range = PersonalProgressRange.last30Days;
  late DateTime _customFrom;
  late DateTime _customTo;
  List<PlayerDataChangeAuditEntry> _auditEntries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialFieldKey != null &&
        PersonalProgressEngine.trackableFeaturesArabic
            .containsKey(widget.initialFieldKey)) {
      _selectedField = widget.initialFieldKey!;
    }
    final now = DateTime.now().toUtc();
    _customTo = now;
    _customFrom = now.subtract(const Duration(days: 30));
    _loadAudit();
  }

  Future<void> _loadAudit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final role = SupabaseAuthService.instance.currentSession.primaryRole;
      final entries = await PlayerDataAuditService().getChanges(
        callerRole: role,
      );
      if (mounted) {
        setState(() {
          _auditEntries = entries;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  (DateTime, DateTime) _effectiveWindow() {
    final now = DateTime.now().toUtc();
    switch (_range) {
      case PersonalProgressRange.last7Days:
        return (now.subtract(const Duration(days: 7)), now);
      case PersonalProgressRange.last30Days:
        return (now.subtract(const Duration(days: 30)), now);
      case PersonalProgressRange.custom:
        return (_customFrom, _customTo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final window = _effectiveWindow();
    final summary = PersonalProgressEngine.compute(
      fieldKey: _selectedField,
      allAuditEntries: _auditEntries,
      fromUtc: window.$1,
      toUtc: window.$2,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل التغييرات والتطور الشخصي'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: _loadAudit,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: _loading
              ? const AppStateView(
                  state: AppViewState.loading,
                  title: 'جاري تحميل سجل التطور...',
                )
              : _error != null
              ? AppStateView(
                  state: AppViewState.error,
                  title: 'تعذر عرض السجل',
                  message: _error,
                )
              : ListView(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: const Key('progress_feature_dd'),
                            initialValue: _selectedField,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'الميزة',
                              isDense: true,
                            ),
                            items: PersonalProgressEngine
                                .trackableFeaturesArabic
                                .entries
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e.key,
                                    child: Text(
                                      e.value,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _selectedField = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<PersonalProgressRange>(
                            key: const Key('progress_range_dd'),
                            initialValue: _range,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'الفترة',
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: PersonalProgressRange.last7Days,
                                child: Text('آخر 7 أيام', style: TextStyle(fontSize: 12)),
                              ),
                              DropdownMenuItem(
                                value: PersonalProgressRange.last30Days,
                                child: Text('آخر 30 يوماً', style: TextStyle(fontSize: 12)),
                              ),
                              DropdownMenuItem(
                                value: PersonalProgressRange.custom,
                                child: Text('فترة مخصصة', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                            onChanged: (v) async {
                              if (v == null) return;
                              if (v == PersonalProgressRange.custom) {
                                final picked = await showDateRangePicker(
                                  context: context,
                                  firstDate: DateTime(2025),
                                  lastDate: DateTime.now().add(const Duration(days: 1)),
                                );
                                if (picked != null && mounted) {
                                  setState(() {
                                    _range = v;
                                    _customFrom = picked.start.toUtc();
                                    _customTo = picked.end.add(const Duration(days: 1)).toUtc();
                                  });
                                }
                              } else {
                                setState(() => _range = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Card(
                      key: const Key('progress_summary_card'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 16,
                              runSpacing: 10,
                              children: [
                                _statItem(
                                  context,
                                  label: 'القيمة الأولية',
                                  child: summary.hasKnownInitialValue
                                      ? UnifiedQuantityDisplay(value: summary.initialKnownValue)
                                      : const Text('غير متوفرة', style: TextStyle(fontSize: 12)),
                                ),
                                _statItem(
                                  context,
                                  label: 'القيمة الحالية',
                                  child: UnifiedQuantityDisplay(value: summary.currentValue),
                                ),
                                _statItem(
                                  context,
                                  label: 'إجمالي الزيادات',
                                  child: UnifiedQuantityDisplay(value: summary.totalObservedIncreases),
                                ),
                                _statItem(
                                  context,
                                  label: 'إجمالي الانخفاضات',
                                  child: UnifiedQuantityDisplay(value: summary.totalObservedDecreases),
                                ),
                                _statItem(
                                  context,
                                  label: 'صافي التغير',
                                  child: summary.netChange != null
                                      ? UnifiedQuantityDisplay(value: summary.netChange)
                                      : const Text('—', style: TextStyle(fontSize: 13)),
                                ),
                                _statItem(
                                  context,
                                  label: 'التغير النسبي (%)',
                                  child: (summary.netChange != null &&
                                          summary.initialKnownValue != null &&
                                          summary.initialKnownValue! != 0)
                                      ? Text(
                                          '${((summary.netChange! / summary.initialKnownValue!) * 100).toStringAsFixed(1)}%',
                                          textDirection: TextDirection.ltr,
                                          style: AppTheme.numericStyle(context, fontSize: 14),
                                        )
                                      : const Text('—', style: TextStyle(fontSize: 13)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'ملاحظة: هذه تغيرات مرصودة بين نقاط الحفظ المعتمدة وليست سجلاً لكل عمليات اللعبة.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    UnifiedDataTable<PlayerDataChangeAuditEntry>(
                      key: const Key('progress_audit_table'),
                      items: summary.entriesChronological.reversed.toList(),
                      pinFirstColumn: true,
                      emptyMessage: 'لا توجد تغييرات مسجلة لهذه الميزة في الفترة المحددة.',
                      columns: [
                        UnifiedTableColumn(
                          id: 'date',
                          label: 'التاريخ (GMT)',
                          width: 115,
                          cellBuilder: (_, e) {
                            final d = e.editedAtUtc.toUtc();
                            return Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            );
                          },
                        ),
                        UnifiedTableColumn(
                          id: 'prev',
                          label: 'السابق',
                          width: 95,
                          isNumeric: true,
                          cellBuilder: (_, e) => UnifiedQuantityDisplay(
                            value: double.tryParse(e.previousValue ?? ''),
                            numberFontSize: 12.5,
                          ),
                        ),
                        UnifiedTableColumn(
                          id: 'next',
                          label: 'الجديد',
                          width: 95,
                          isNumeric: true,
                          cellBuilder: (_, e) => UnifiedQuantityDisplay(
                            value: double.tryParse(e.newValue ?? ''),
                            numberFontSize: 12.5,
                          ),
                        ),
                        UnifiedTableColumn(
                          id: 'source',
                          label: 'المصدر',
                          width: 100,
                          cellBuilder: (_, e) => Text(
                            e.changeSource,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _statItem(
    BuildContext context, {
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 2),
        child,
      ],
    );
  }
}
