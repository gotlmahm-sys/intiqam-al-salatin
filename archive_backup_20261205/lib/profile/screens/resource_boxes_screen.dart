import 'package:flutter/material.dart';

import '../../core/widgets/workflow_back_button.dart';
import '../../theme.dart';
import '../models/resource_boxes_and_speedups.dart';
import '../services/player_profile_repository.dart';

/// شاشة وجدول صناديق الموارد المستقل المعتمد
/// تعرض جميع فئات الصناديق الـ 13 المستخرجة من المشروع القديم (1K إلى 300M)
/// لكل مورد من الموارد الأربعة التي تدعم الصناديق (قمح، خشب، حديد، فضة).
/// تدعم:
/// 1. اسم وفئة الصندوق وقيمته الدقيقة.
/// 2. خانة إدخال عدد الصناديق (فارغة افتراضياً).
/// 3. إجمالي قيمة الصناديق للفئة (العدد × القيمة).
/// 4. إجمالي قيمة الصناديق الكلية ومكافئ القمح المعتمد (حديد ×6، فضة ×24).
/// 5. زر مسح الإدخالات مع تأكيد.
/// 6. لا تضيف الصناديق للمخزون الفعلي المباشر تلقائياً.
class ResourceBoxesScreen extends StatefulWidget {
  final PlayerProfileRepository? repository;

  const ResourceBoxesScreen({super.key, this.repository});

  @override
  State<ResourceBoxesScreen> createState() => _ResourceBoxesScreenState();
}

class _ResourceBoxesScreenState extends State<ResourceBoxesScreen>
    with SingleTickerProviderStateMixin {
  late final PlayerProfileRepository _repo;
  late final TabController _tabController;

  final List<String> _resourceKeys = ['wheat', 'wood', 'iron', 'silver'];
  final Map<String, String> _resourceLabels = {
    'wheat': 'القمح',
    'wood': 'الخشب',
    'iron': 'الحديد',
    'silver': 'الفضة',
  };

  // resKey -> tierSize -> TextEditingController
  final Map<String, Map<int, TextEditingController>> _controllers = {};
  bool _isLoading = true;
  bool _isDirty = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalPlayerProfileRepository();
    _tabController = TabController(length: _resourceKeys.length, vsync: this);

    for (final res in _resourceKeys) {
      _controllers[res] = {};
      for (final tier in kResourceBoxTiers) {
        _controllers[res]![tier.size] = TextEditingController();
      }
    }

    _loadBoxes();
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final resMap in _controllers.values) {
      for (final ctrl in resMap.values) {
        ctrl.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _loadBoxes() async {
    final boxes = await _repo.getDetailedBoxes();
    if (!mounted) return;

    setState(() {
      for (final res in _resourceKeys) {
        final tierMap = boxes.boxesByType[res] ?? {};
        for (final tier in kResourceBoxTiers) {
          final count = tierMap[tier.size] ?? 0;
          _controllers[res]![tier.size]!.text = count > 0
              ? count.toString()
              : '';
        }
      }
      _isLoading = false;
    });
  }

  DetailedResourceBoxes _getCurrentBoxes() {
    final resMap = <String, Map<int, int>>{};
    for (final res in _resourceKeys) {
      final tierMap = <int, int>{};
      for (final tier in kResourceBoxTiers) {
        final text = _controllers[res]![tier.size]!.text.trim();
        final count = int.tryParse(text) ?? 0;
        if (count > 0) {
          tierMap[tier.size] = count;
        }
      }
      resMap[res] = tierMap;
    }
    return DetailedResourceBoxes(boxesByType: resMap);
  }

  Future<void> _saveBoxes() async {
    final boxes = _getCurrentBoxes();
    await _repo.saveDetailedBoxes(boxes);
    if (!mounted) return;
    setState(() => _isDirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ أعداد صناديق الموارد بنجاح.')),
    );
  }

  void _confirmClearCurrentTab() {
    final activeRes = _resourceKeys[_tabController.index];
    final activeLabel = _resourceLabels[activeRes]!;

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('مسح إدخالات صناديق $activeLabel'),
          content: Text(
            'هل أنت متأكد من تفريغ حقول أعداد صناديق $activeLabel؟\n'
            'لن يؤثر ذلك على المخزون الفعلي أو السجلات التاريخية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() {
                  for (final tier in kResourceBoxTiers) {
                    _controllers[activeRes]![tier.size]!.clear();
                  }
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('تم تفريغ حقول صناديق $activeLabel.')),
                );
              },
              child: const Text('تأكيد المسح'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatNumber(double val) {
    if (val >= 1000000000) {
      return '${(val / 1000000000).toStringAsFixed(2)}B';
    } else if (val >= 1000000) {
      return '${(val / 1000000).toStringAsFixed(2)}M';
    } else if (val >= 1000) {
      return '${(val / 1000).toStringAsFixed(1)}K';
    }
    return val.toStringAsFixed(0);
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

    final currentBoxes = _getCurrentBoxes();
    final totalWheatEq = currentBoxes.totalWheatEquivalent;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: WorkflowPopScope(
        hasUnsavedChanges: _isDirty,
        child: Scaffold(
          appBar: AppBar(
            leading: WorkflowBackButton(hasUnsavedChanges: _isDirty),
            title: const Text('جدول صناديق الموارد المستقل'),
            actions: [
              IconButton(
                tooltip: 'تفريغ إدخالات التبويب الحالي',
                icon: const Icon(Icons.refresh_outlined),
                onPressed: _confirmClearCurrentTab,
              ),
              IconButton(
                key: const Key('save_resource_boxes_btn'),
                tooltip: 'حفظ التعديلات',
                icon: const Icon(Icons.check),
                onPressed: _saveBoxes,
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              isScrollable: false,
              indicatorColor: AppColors.primaryBronze,
              labelColor: AppColors.primaryBronze,
              unselectedLabelColor: textMuted,
              tabs: _resourceKeys.map((k) {
                return Tab(text: _resourceLabels[k]);
              }).toList(),
            ),
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  child: Column(
                    children: [
                      // شريط الملخص الإجمالي ومكافئ القمح
                      Container(
                        margin: const EdgeInsets.all(12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'إجمالي مكافئ القمح المرجعي للصناديق:',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${_formatNumber(totalWheatEq)} قمح',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.primaryBronze,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'معاملات التحويل القديمة المعتمدة: قمح 1×، خشب 1×، حديد 6×، فضة 24×. الصناديق لا تُضاف تلقائياً للإجمالي الفعلي.',
                              style: TextStyle(fontSize: 11, color: textMuted),
                            ),
                            const Divider(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: _resourceKeys.map((rk) {
                                final val = currentBoxes.totalValueFor(rk);
                                return Column(
                                  children: [
                                    Text(
                                      _resourceLabels[rk]!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatNumber(val),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),

                      // جدول الفئات لكل مورد
                      Expanded(
                        child: TabBarView(
                          controller: _tabController,
                          children: _resourceKeys.map((resKey) {
                            return _buildBoxesTableForResource(
                              resKey,
                              cardBg,
                              borderColor,
                              textMuted,
                            );
                          }).toList(),
                        ),
                      ),

                      // زر حفظ ثابت في الأسفل
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border(top: BorderSide(color: borderColor)),
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _saveBoxes,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryBronze,
                              foregroundColor: const Color(0xFF1A1408),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(Icons.save_outlined),
                            label: const Text(
                              'حفظ أعداد الصناديق في ملف اللاعب',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildBoxesTableForResource(
    String resKey,
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return ListView(
      key: Key('resource_boxes_list_$resKey'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      children: [
        // رأس الجدول
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  'فئة الصندوق',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'قيمة الصندوق',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'العدد المدخل',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  'الإجمالي المحسوب',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.left,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),

        // صفوف الفئات الـ 13
        ...kResourceBoxTiers.map((tier) {
          final ctrl = _controllers[resKey]![tier.size]!;
          final count = int.tryParse(ctrl.text.trim()) ?? 0;
          final rowTotal = count * tier.size.toDouble();

          return Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                // 1. اسم وفئة الصندوق
                Expanded(
                  flex: 3,
                  child: Text(
                    tier.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

                // 2. قيمة الصندوق الواحد
                Expanded(
                  flex: 3,
                  child: Text(
                    _formatNumber(tier.size.toDouble()),
                    style: TextStyle(fontSize: 12, color: textMuted),
                    textAlign: TextAlign.center,
                  ),
                ),

                // 3. خانة إدخال عدد الصناديق (فارغة افتراضياً)
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 38,
                    child: TextFormField(
                      key: Key('box_${resKey}_${tier.size}'),
                      controller: ctrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: '',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        setState(() {
                          _isDirty = true;
                        });
                      },
                    ),
                  ),
                ),

                // 4. إجمالي قيمة الصناديق لهذه الفئة
                Expanded(
                  flex: 4,
                  child: Text(
                    rowTotal > 0 ? _formatNumber(rowTotal) : '-',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: rowTotal > 0 ? AppColors.primaryBronze : textMuted,
                    ),
                    textAlign: TextAlign.left,
                  ),
                ),
              ],
            ),
          );
        }),

        const SizedBox(height: 12),
      ],
    );
  }
}
