import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/widgets/keyboard_accessory_bar.dart';
import '../../core/widgets/unified_arabic_number.dart';
import '../../theme.dart';
import '../models/troop_training_rate.dart';
import '../services/calculator_cloud_operations_service.dart';
import '../training_calculator_engine.dart';

/// شاشة إدارة معدلات التدريب والعلاج المحفوظة (مستقلة عن الحاسبات — C3)
class SavedRatesManagerScreen extends StatefulWidget {
  final int initialTabIndex; // 0 = تدريب، 1 = علاج

  const SavedRatesManagerScreen({super.key, this.initialTabIndex = 0});

  @override
  State<SavedRatesManagerScreen> createState() =>
      _SavedRatesManagerScreenState();
}

class _SavedRatesManagerScreenState extends State<SavedRatesManagerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  late final TrainingRatesRepository _trainingRepo;
  final HealingRatesRepository _healingRepo = HealingRatesRepository();

  List<SavedTrainingRate> _trainingRates = [];
  List<SavedHealingRate> _healingRates = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    final uid = SupabaseAuthService.instance.currentSession.userId;
    _trainingRepo = TrainingRatesRepository(
      scopedUserId: uid.isNotEmpty ? uid : 'local_player',
    );
    _loadAll();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final tr = await _trainingRepo.getSavedRates();
    final hr = await _healingRepo.getSavedRates();
    if (!mounted) return;
    setState(() {
      _trainingRates = tr;
      _healingRates = hr;
      _loading = false;
    });
  }

  Future<void> _showTrainingRateDialog([SavedTrainingRate? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final refTimeCtrl = TextEditingController(
      text: existing != null ? '${existing.referenceSoldiers}' : '',
    );
    final refResCtrl = TextEditingController(
      text: existing != null ? '${existing.referenceSoldiers}' : '',
    );
    final refPowCtrl = TextEditingController(
      text: existing != null ? '${existing.referenceSoldiers}' : '',
    );
    final totalExistingSecs = existing?.cycleTime.totalSeconds ?? 0;
    final daysCtrl = TextEditingController(
      text: existing != null && totalExistingSecs >= 86400
          ? '${totalExistingSecs ~/ 86400}'
          : '',
    );
    final hoursCtrl = TextEditingController(
      text: existing != null && (totalExistingSecs % 86400) >= 3600
          ? '${(totalExistingSecs % 86400) ~/ 3600}'
          : '',
    );
    final minsCtrl = TextEditingController(
      text: existing != null && (totalExistingSecs % 3600) >= 60
          ? '${(totalExistingSecs % 3600) ~/ 60}'
          : '',
    );
    final secsCtrl = TextEditingController(
      text: existing != null && (totalExistingSecs % 60) > 0
          ? '${totalExistingSecs % 60}'
          : '',
    );
    double? wheatVal = existing != null && existing.resourceCosts.wheat > 0
        ? existing.resourceCosts.wheat
        : null;
    double? woodVal = existing != null && existing.resourceCosts.wood > 0
        ? existing.resourceCosts.wood
        : null;
    double? ironVal = existing != null && existing.resourceCosts.iron > 0
        ? existing.resourceCosts.iron
        : null;
    double? silverVal = existing != null && existing.resourceCosts.silver > 0
        ? existing.resourceCosts.silver
        : null;
    final powerCtrl = TextEditingController(
      text: existing != null && existing.powerPerSoldier > 0
          ? '${existing.powerPerSoldier * existing.referenceSoldiers}'
          : '',
    );
    var troopType = existing?.troopType ?? 'infantry';
    var armyTier = existing?.armyTier ?? 'super12';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            existing == null ? 'إضافة معدل تدريب' : 'تعديل معدل تدريب',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('rate_mgr_tr_name'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المعدل',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: troopType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'نوع الجندي',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'infantry',
                            child: Text('مشاة'),
                          ),
                          DropdownMenuItem(
                            value: 'archers',
                            child: Text('رماة'),
                          ),
                          DropdownMenuItem(
                            value: 'cavalry',
                            child: Text('فرسان'),
                          ),
                          DropdownMenuItem(
                            value: 'chariots',
                            child: Text('عربات'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setDlg(() => troopType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: armyTier,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'الرتبة',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'super12',
                            child: Text('خارق 12'),
                          ),
                          DropdownMenuItem(
                            value: 'super11',
                            child: Text('خارق 11'),
                          ),
                          DropdownMenuItem(
                            value: 'tier10',
                            child: Text('عادي 10'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setDlg(() => armyTier = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('rate_mgr_tr_ref_time'),
                  controller: refTimeCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'مرجع الزمن (عدد القوات)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('rate_mgr_tr_days'),
                        controller: daysCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'يوم',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        key: const Key('rate_mgr_tr_hours'),
                        controller: hoursCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ساعة',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        key: const Key('rate_mgr_tr_mins'),
                        controller: minsCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'دقيقة',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        key: const Key('rate_mgr_tr_sec'),
                        controller: secsCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ثانية',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('rate_mgr_tr_ref_res'),
                        controller: refResCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'مرجع الموارد (جندي)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        key: const Key('rate_mgr_tr_ref_pow'),
                        controller: refPowCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'مرجع القوة (جندي)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                UnifiedQuantityField(
                  key: const Key('rate_mgr_tr_wheat'),
                  label: 'القمح',
                  value: wheatVal,
                  onChanged: (v) => setDlg(() => wheatVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  key: const Key('rate_mgr_tr_wood'),
                  label: 'الخشب',
                  value: woodVal,
                  onChanged: (v) => setDlg(() => woodVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  key: const Key('rate_mgr_tr_iron'),
                  label: 'الحديد',
                  value: ironVal,
                  onChanged: (v) => setDlg(() => ironVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  key: const Key('rate_mgr_tr_silver'),
                  label: 'الفضة',
                  value: silverVal,
                  onChanged: (v) => setDlg(() => silverVal = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: powerCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'القوة المكتسبة للمرجع',
                    border: OutlineInputBorder(),
                    isDense: true,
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
            FilledButton(
              key: const Key('rate_mgr_tr_save'),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final refTime =
                    (DecimalInputParser.parse(refTimeCtrl.text)?.round() ?? 1)
                        .clamp(1, 1000000000);
                final refRes =
                    (DecimalInputParser.parse(refResCtrl.text)?.round() ??
                            refTime)
                        .clamp(1, 1000000000);
                final refPow =
                    (DecimalInputParser.parse(refPowCtrl.text)?.round() ??
                            refTime)
                        .clamp(1, 1000000000);
                final d =
                    DecimalInputParser.parse(daysCtrl.text)?.round() ?? 0;
                final h =
                    DecimalInputParser.parse(hoursCtrl.text)?.round() ?? 0;
                final m =
                    DecimalInputParser.parse(minsCtrl.text)?.round() ?? 0;
                final s =
                    DecimalInputParser.parse(secsCtrl.text)?.round() ?? 0;
                final totalSec =
                    (d * 86400 + h * 3600 + m * 60 + s).clamp(0, 99999999);
                final perResScale = refTime / refRes;
                final totalPower = DecimalInputParser.parse(powerCtrl.text) ?? 0;
                final rate = SavedTrainingRate(
                  id:
                      existing?.id ??
                      CalculatorCloudOperationsService.generateUuidV4(),
                  name: name,
                  troopType: troopType,
                  armyTier: armyTier,
                  referenceSoldiers: refTime,
                  cycleTime: TrainingCycleTime(seconds: totalSec),
                  powerPerSoldier: totalPower / refPow,
                  resourceCosts: TrainingResourceCosts(
                    wheat: (wheatVal ?? 0) * perResScale,
                    wood: (woodVal ?? 0) * perResScale,
                    iron: (ironVal ?? 0) * perResScale,
                    silver: (silverVal ?? 0) * perResScale,
                  ),
                );
                await _trainingRepo.saveRate(rate);
                if (ctx.mounted) Navigator.pop(ctx);
                await _loadAll();
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showHealingRateDialog([SavedHealingRate? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final refCtrl = TextEditingController(
      text: existing != null ? '${existing.referenceSoldiers}' : '',
    );
    final totalExistingSecs = (existing?.speedupSeconds ?? 0).round();
    final daysCtrl = TextEditingController(
      text: existing != null && totalExistingSecs >= 86400
          ? '${totalExistingSecs ~/ 86400}'
          : '',
    );
    final hoursCtrl = TextEditingController(
      text: existing != null && (totalExistingSecs % 86400) >= 3600
          ? '${(totalExistingSecs % 86400) ~/ 3600}'
          : '',
    );
    final minsCtrl = TextEditingController(
      text: existing != null && (totalExistingSecs % 3600) >= 60
          ? '${(totalExistingSecs % 3600) ~/ 60}'
          : '',
    );
    final secsCtrl = TextEditingController(
      text: existing != null && (totalExistingSecs % 60) > 0
          ? '${totalExistingSecs % 60}'
          : '',
    );
    double? wheatVal = existing != null && existing.wheat > 0
        ? existing.wheat
        : null;
    double? woodVal = existing != null && existing.wood > 0
        ? existing.wood
        : null;
    double? ironVal = existing != null && existing.iron > 0
        ? existing.iron
        : null;
    double? silverVal = existing != null && existing.silver > 0
        ? existing.silver
        : null;
    double? coinsVal = existing != null && existing.gloryCoins > 0
        ? existing.gloryCoins
        : null;
    var warType = existing?.warType ?? 'legendary';
    var troopType = existing?.troopType ?? 'infantry';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'إضافة معدل علاج' : 'تعديل معدل علاج'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('rate_mgr_hl_name'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم معدل العلاج',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: const Key('rate_mgr_hl_war'),
                        initialValue: warType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'نوع الحرب',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'legendary',
                            child: Text('حرب عادية / مملكة'),
                          ),
                          DropdownMenuItem(
                            value: 'glory',
                            child: Text('حرب المجد'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setDlg(() => warType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: troopType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'نوع الجندي',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'infantry',
                            child: Text('مشاة'),
                          ),
                          DropdownMenuItem(
                            value: 'archers',
                            child: Text('رماة'),
                          ),
                          DropdownMenuItem(
                            value: 'cavalry',
                            child: Text('فرسان'),
                          ),
                          DropdownMenuItem(
                            value: 'chariots',
                            child: Text('عربات'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setDlg(() => troopType = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('rate_mgr_hl_ref'),
                  controller: refCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'عدد القوات المرجعي',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: daysCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'يوم',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        controller: hoursCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ساعة',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        controller: minsCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'دقيقة',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        controller: secsCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'ثانية',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                UnifiedQuantityField(
                  label: 'القمح',
                  value: wheatVal,
                  onChanged: (v) => setDlg(() => wheatVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  label: 'الخشب',
                  value: woodVal,
                  onChanged: (v) => setDlg(() => woodVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  label: 'الحديد',
                  value: ironVal,
                  onChanged: (v) => setDlg(() => ironVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  label: 'الفضة',
                  value: silverVal,
                  onChanged: (v) => setDlg(() => silverVal = v),
                ),
                const SizedBox(height: 6),
                UnifiedQuantityField(
                  label: 'أحجار مجد العلاج',
                  value: coinsVal,
                  onChanged: (v) => setDlg(() => coinsVal = v),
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
              key: const Key('rate_mgr_hl_save'),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final d =
                    DecimalInputParser.parse(daysCtrl.text)?.round() ?? 0;
                final h =
                    DecimalInputParser.parse(hoursCtrl.text)?.round() ?? 0;
                final m =
                    DecimalInputParser.parse(minsCtrl.text)?.round() ?? 0;
                final s =
                    DecimalInputParser.parse(secsCtrl.text)?.round() ?? 0;
                final totalSec =
                    (d * 86400 + h * 3600 + m * 60 + s).toDouble();
                final rate = SavedHealingRate(
                  id:
                      existing?.id ??
                      CalculatorCloudOperationsService.generateUuidV4(),
                  name: name,
                  warType: warType,
                  troopType: troopType,
                  referenceSoldiers:
                      (DecimalInputParser.parse(refCtrl.text)?.round() ?? 1)
                          .clamp(1, 1000000000),
                  wheat: wheatVal ?? 0,
                  wood: woodVal ?? 0,
                  iron: ironVal ?? 0,
                  silver: silverVal ?? 0,
                  speedupSeconds: totalSec,
                  gloryCoins: coinsVal ?? 0,
                );
                await _healingRepo.saveRate(rate);
                if (ctx.mounted) Navigator.pop(ctx);
                await _loadAll();
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة المعدلات المحفوظة'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(text: 'معدلات التدريب'),
            Tab(text: 'معدلات العلاج'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('rate_mgr_add_btn'),
        onPressed: () => _tabCtrl.index == 0
            ? _showTrainingRateDialog()
            : _showHealingRateDialog(),
        icon: const Icon(Icons.add),
        label: const Text('إضافة معدل'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildTrainingList(),
                _buildHealingList(),
              ],
            ),
    );
  }

  Widget _buildTrainingList() {
    if (_trainingRates.isEmpty) {
      return const Center(
        child: Text('لا توجد معدلات تدريب محفوظة بعد. اضغط + لإضافة معدل.'),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _trainingRates.length,
      itemBuilder: (_, i) {
        final r = _trainingRates[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(
              r.name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: Text(
              '${r.troopType} • ${r.armyTier} • مرجع: ${r.referenceSoldiers} جندي • ${r.cycleTime.totalSeconds} ثانية',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'نسخ المعدل',
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  onPressed: () async {
                    final copy = SavedTrainingRate(
                      id: CalculatorCloudOperationsService.generateUuidV4(),
                      name: '${r.name} (نسخة)',
                      troopType: r.troopType,
                      armyTier: r.armyTier,
                      referenceSoldiers: r.referenceSoldiers,
                      cycleTime: r.cycleTime,
                      powerPerSoldier: r.powerPerSoldier,
                      resourceCosts: r.resourceCosts,
                    );
                    await _trainingRepo.saveRate(copy);
                    await _loadAll();
                  },
                ),
                IconButton(
                  tooltip: 'تعديل',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _showTrainingRateDialog(r),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.statusDanger,
                  ),
                  onPressed: () async {
                    await _trainingRepo.deleteRate(r.id);
                    await _loadAll();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHealingList() {
    if (_healingRates.isEmpty) {
      return const Center(
        child: Text('لا توجد معدلات علاج محفوظة بعد. اضغط + لإضافة معدل.'),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _healingRates.length,
      itemBuilder: (_, i) {
        final r = _healingRates[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(
              r.name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: Text(
              'حرب: ${r.warType} • مرجع: ${r.referenceSoldiers} • زمن: ${r.speedupSeconds.toStringAsFixed(0)}ث • إصدار ${r.version}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'نسخ المعدل',
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  onPressed: () async {
                    final copy = SavedHealingRate(
                      id: CalculatorCloudOperationsService.generateUuidV4(),
                      name: '${r.name} (نسخة)',
                      warType: r.warType,
                      troopType: r.troopType,
                      referenceSoldiers: r.referenceSoldiers,
                      wheat: r.wheat,
                      wood: r.wood,
                      iron: r.iron,
                      silver: r.silver,
                      speedupSeconds: r.speedupSeconds,
                      gloryCoins: r.gloryCoins,
                    );
                    await _healingRepo.saveRate(copy);
                    await _loadAll();
                  },
                ),
                IconButton(
                  tooltip: 'تعديل',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _showHealingRateDialog(r),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.statusDanger,
                  ),
                  onPressed: () async {
                    await _healingRepo.deleteRate(r.id);
                    await _loadAll();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
