import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';
import '../healing_calculator_engine.dart';
import '../services/calculator_cloud_operations_service.dart';
import '../models/calculation_record.dart';
import '../models/calculation_template.dart';
import '../models/calculator_display_settings.dart';
import '../services/calculation_record_repository.dart';
import 'calculation_records_screen.dart';
import 'saved_rates_manager_screen.dart';
import '../calculator_discount_helper.dart';
import '../widgets/multi_rate_pool_sheet.dart';
import '../widgets/multi_troop_distribution_card.dart';

/// شاشة حاسبة العلاج والمورد الحاكم (Bottleneck Analysis Screen)
/// تدعم:
/// 1. إدخال عدد المصابين المطلوب علاجهم.
/// 2. خيار تفعيل وضع "حرب المجد" (Glory War Mode) مع عملات المجد.
/// 3. إدخال تكلفة علاج الجندي الواحد (قمح، خشب، حديد، فضة، ثواني التسريع، عملات المجد).
/// 4. إدخال رصيد المخزون المتاح (قمح، خشب، حديد، فضة، ثواني التسريع، عملات المجد).
/// 5. تحليل فوري دقيق: أقصى عدد يمكن علاجه، المورد الحاكم (Bottleneck)، الموارد المستهلكة، والنقص (Deficit).
/// 6. التحقق من المدخلات والحالات الحدية (منع القيم السالبة وتجاهل المدخلات غير الصالحة).
/// 7. حفظ النتائج واسترجاعها من سجل الحسابات المحلي (CalculationRecordsScreen).
class HealingCalculatorScreen extends StatefulWidget {
  final PlayerProfileRepository? profileRepository;

  const HealingCalculatorScreen({super.key, this.profileRepository});

  @override
  State<HealingCalculatorScreen> createState() =>
      _HealingCalculatorScreenState();
}

class _HealingCalculatorScreenState extends State<HealingCalculatorScreen> {
  final _recordRepo = LocalCalculationRecordRepository();
  late final PlayerProfileRepository _profileRepo;

  // Wounded count
  final _woundedController = TextEditingController();

  // War type & Glory war options
  static const Map<String, String> _warTypes = {
    'legendary': 'الأسطوري',
    'cloud': 'السحاب',
    'pyramid': 'الهرم',
    'desert': 'الصحراء الغامضة',
    'glory': 'حرب المجد',
  };
  String _selectedWarType = 'legendary';
  bool _isGloryWar = false;
  bool _gloryUseCoinsInsteadOfSpeedups = true;

  // Cost per soldier controllers
  final _costWheatController = TextEditingController();
  final _costWoodController = TextEditingController();
  final _costIronController = TextEditingController();
  final _costSilverController = TextEditingController();
  final _costSecondsController = TextEditingController();
  final _costCoinsController = TextEditingController();

  // Stock available controllers
  final _stockWheatController = TextEditingController();
  final _stockWoodController = TextEditingController();
  final _stockIronController = TextEditingController();
  final _stockSilverController = TextEditingController();
  final _stockSpeedupSecondsController = TextEditingController();
  final _stockCoinsController = TextEditingController();

  HealingCalculationResult? _result;
  List<ResourceBoxSuggestion> _boxSuggestions = const [];
  bool _isSavingRecord = false;
  String? _pendingOperation;
  bool _isCommittingAtomic = false;

  @override
  void initState() {
    super.initState();
    _profileRepo = widget.profileRepository ?? LocalPlayerProfileRepository();
    _recalculate();
  }

  Future<void> _pullStockFromPlayerProfile() async {
    final profile = await _profileRepo.getProfile();
    if (!profile.isInitialized) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لا توجد أرصدة محفوظة في ملف القلعة بعد.'),
            backgroundColor: AppColors.statusWarning,
          ),
        );
      }
      return;
    }

    final stock = await _profileRepo.getDetailedSpeedupStock();
    int totalSpeedupSeconds = 0;
    for (final e in stock.healing.entries) {
      totalSpeedupSeconds += e.value * _speedupTierToSeconds(e.key);
    }
    for (final e in stock.universal.entries) {
      totalSpeedupSeconds += e.value * _speedupTierToSeconds(e.key);
    }
    totalSpeedupSeconds += stock.boxes2h * 7200;

    setState(() {
      _stockWheatController.text = profile.resources.wheat.availableTotal > 0
          ? profile.resources.wheat.availableTotal.toStringAsFixed(0)
          : '';
      _stockWoodController.text = profile.resources.wood.availableTotal > 0
          ? profile.resources.wood.availableTotal.toStringAsFixed(0)
          : '';
      _stockIronController.text = profile.resources.iron.availableTotal > 0
          ? profile.resources.iron.availableTotal.toStringAsFixed(0)
          : '';
      _stockSilverController.text = profile.resources.silver.availableTotal > 0
          ? profile.resources.silver.availableTotal.toStringAsFixed(0)
          : '';
      if (totalSpeedupSeconds > 0) {
        _stockSpeedupSecondsController.text = totalSpeedupSeconds.toString();
      }
      if (stock.gloryCoins > 0) {
        _stockCoinsController.text = stock.gloryCoins.toString();
      }
      _recalculate();
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم سحب أرصدة الموارد والتسريعات من القلعة بنجاح.'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  int _speedupTierToSeconds(String tier) {
    switch (tier) {
      case 'm1':
      case '1m':
        return 60;
      case 'm5':
      case '5m':
        return 300;
      case 'm15':
      case '15m':
        return 900;
      case 'm30':
      case '30m':
        return 1800;
      case 'h1':
      case '1h':
        return 3600;
      case 'h2':
      case '2h':
        return 7200;
      case 'h8':
      case '8h':
        return 28800;
      case 'h12':
      case '12h':
        return 43200;
      case 'h24':
      case '24h':
        return 86400;
      default:
        return 0;
    }
  }

  @override
  void dispose() {
    _woundedController.dispose();
    _costWheatController.dispose();
    _costWoodController.dispose();
    _costIronController.dispose();
    _costSilverController.dispose();
    _costSecondsController.dispose();
    _costCoinsController.dispose();
    _stockWheatController.dispose();
    _stockWoodController.dispose();
    _stockIronController.dispose();
    _stockSilverController.dispose();
    _stockSpeedupSecondsController.dispose();
    _stockCoinsController.dispose();
    super.dispose();
  }

  double _parseDouble(TextEditingController ctrl) {
    final text = ctrl.text.trim();
    if (text.isEmpty) return 0.0;
    final val = double.tryParse(text);
    return (val != null && val >= 0) ? val : 0.0;
  }

  int _parseInt(TextEditingController ctrl) {
    final text = ctrl.text.trim();
    if (text.isEmpty) return 0;
    final val = int.tryParse(text);
    return (val != null && val >= 0) ? val : 0;
  }

  void _recalculate() {
    _pendingOperation = null;
    final wounded = _parseInt(_woundedController);

    final cost = HealingCostPerSoldier(
      wheat: _parseDouble(_costWheatController),
      wood: _parseDouble(_costWoodController),
      iron: _parseDouble(_costIronController),
      silver: _parseDouble(_costSilverController),
      seconds: (_isGloryWar && _gloryUseCoinsInsteadOfSpeedups)
          ? 0.0
          : _parseDouble(_costSecondsController),
      gloryCoins: (_isGloryWar && !_gloryUseCoinsInsteadOfSpeedups)
          ? 0.0
          : _parseDouble(_costCoinsController),
    );

    final stock = AvailableHealingStock(
      wheat: _parseDouble(_stockWheatController),
      wood: _parseDouble(_stockWoodController),
      iron: _parseDouble(_stockIronController),
      silver: _parseDouble(_stockSilverController),
      speedupSeconds: _parseDouble(_stockSpeedupSecondsController),
      gloryCoins: _parseDouble(_stockCoinsController),
    );

    setState(() {
      _result = HealingCalculatorEngine.computeHealing(
        requestedWounded: wounded,
        costPerSoldier: cost,
        stock: stock,
        isGloryWar: _isGloryWar,
      );
    });
    _refreshBoxSuggestions();
  }

  Future<void> _refreshBoxSuggestions() async {
    final res = _result;
    if (res == null || res.isFullyHealable) {
      if (mounted && _boxSuggestions.isNotEmpty) {
        setState(() => _boxSuggestions = const []);
      }
      return;
    }
    final boxes = await _profileRepo.getDetailedBoxes();
    final deficits = <String, int>{
      for (final e in res.deficit.entries)
        if (e.value > 0) e.key: e.value.ceil(),
    };
    final suggestions = CalculatorCloudOperationsService.instance
        .suggestBoxOpeningForDeficit(deficits: deficits, boxes: boxes);
    if (mounted) {
      setState(() => _boxSuggestions = suggestions);
    }
  }

  Future<void> _loadCloudRatesForHealing() async {
    final uid = SupabaseAuthService.instance.currentSession.userId;
    final res = await CalculatorCloudOperationsService.instance
        .loadCloudPlayerRates(userId: uid);
    if (!mounted) return;
    if (!res.fromCloud || res.rates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'لا توجد معدلات علاج سحابية محفوظة.',
          ),
        ),
      );
      return;
    }
    final rate = res.rates.first;
    setState(() {
      _costWheatController.text = rate.healingWheat.toStringAsFixed(0);
      _costWoodController.text = rate.healingWood.toStringAsFixed(0);
      _costIronController.text = rate.healingIron.toStringAsFixed(0);
      _costSilverController.text = rate.healingSilver.toStringAsFixed(0);
      _costSecondsController.text = rate.healingTimeSec.toStringAsFixed(0);
    });
    _recalculate();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تحميل معدلات العلاج من السحابة بنجاح.')),
    );
  }

  Future<void> _commitHealingAtomic() async {
    final res = _result;
    if (res == null || res.maxHealableSoldiers <= 0) return;
    final uid = SupabaseAuthService.instance.currentSession.userId;
    final actorId = uid.isEmpty ? 'local_player' : uid;
    if (_isCommittingAtomic) return;

    final speedupSeconds = res.consumed['speedupSeconds'] ?? 0.0;
    final speedupMinutes = speedupSeconds / 60.0;
    final coinsRequired = (res.consumed['coins'] ?? 0.0).ceil();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('معاينة الخصم قبل الاعتماد'),
        content: Text(
          'سيتم خصم موارد العلاج وتسريعات (${speedupMinutes.ceil()} دقيقة${coinsRequired > 0 ? ' و$coinsRequired عملة مجد' : ''}) لعلاج ${res.maxHealableSoldiers} جندي.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد الاعتماد والخصم'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final profile = await _profileRepo.getProfile(userId: actorId);
    final idemKey = _pendingOperation ??=
        CalculatorCloudOperationsService.generateUuidV4();
    setState(() => _isCommittingAtomic = true);
    final reqMap = <String, int>{
      'wheat': (res.consumed['wheat'] ?? 0).ceil(),
      'wood': (res.consumed['wood'] ?? 0).ceil(),
      'iron': (res.consumed['iron'] ?? 0).ceil(),
      'silver': (res.consumed['silver'] ?? 0).ceil(),
    };
    final execRes = await CalculatorCloudOperationsService.instance
        .executeAtomicMultiRateCalculation(
          ownerUserId: actorId,
          kingdomId: ActiveKingdomService.instance.activeKingdomId,
          idempotencyKey: idemKey,
          operationType: 'healing',
          items: [
            AtomicMultiRateItem(
              rateId: 'manual_healing_rate',
              rateVersionUtc: DateTime.now().toUtc(),
              troopKind: 'infantry',
              troopSubtype: _selectedWarType,
              unitsCount: res.maxHealableSoldiers,
              requiredResources: reqMap,
              requiredSpeedupMinutes: speedupMinutes,
              requiredCoins: coinsRequired,
            ),
          ],
          speedupPools: const ['healing', 'universal'],
          inventoryRevision: profile.inventoryRevision,
          localProfileRepo: _profileRepo,
        );
    if (!mounted) return;
    setState(() => _isCommittingAtomic = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(execRes.message),
        backgroundColor: execRes.success
            ? AppColors.statusSuccess
            : AppColors.statusDanger,
      ),
    );
  }

  Future<void> _saveRecord() async {
    if (_result == null || _isSavingRecord) return;
    setState(() => _isSavingRecord = true);

    try {
      final record = CalculationRecord(
        id: 'heal_${DateTime.now().millisecondsSinceEpoch}',
        calculatorType: 'healing_calculator',
        engineVersion: 'v1.0.0',
        calculatedAt: DateTime.now(),
        syncStatus: SyncStatus.localOnly,
        inputs: {
          'requested_wounded': _result!.requestedWounded,
          'is_glory_war': _isGloryWar,
          'cost_per_soldier': {
            'wheat': _parseDouble(_costWheatController),
            'wood': _parseDouble(_costWoodController),
            'iron': _parseDouble(_costIronController),
            'silver': _parseDouble(_costSilverController),
            'seconds': _parseDouble(_costSecondsController),
            'glory_coins': _parseDouble(_costCoinsController),
          },
        },
        outputs: {
          'max_healable': _result!.maxHealableSoldiers,
          'remaining_wounded': _result!.remainingWounded,
          'bottleneck_key': _result!.bottleneckKey,
          'bottleneck_label': _result!.bottleneckLabel,
          'is_fully_healable': _result!.isFullyHealable,
          'consumed': _result!.consumed,
          'deficit': _result!.deficit,
        },
      );

      await _recordRepo.saveRecord(record);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ نتيجة العلاج في السجل المحلي بنجاح.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingRecord = false);
      }
    }
  }

  final _templatesRepo = CalculationTemplatesRepository();

  void _confirmClearInputs() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد مسح إدخالات الصفحة'),
          content: const Text(
            'هل أنت متأكد من رغبتك في تفريغ حقول الإدخال الحالية في حاسبة العلاج؟\nلن يتم مسح أي سجلات تاريخية أو بيانات مخزون محفوظة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() {
                  _woundedController.clear();
                  _costWheatController.clear();
                  _costWoodController.clear();
                  _costIronController.clear();
                  _costSilverController.clear();
                  _costSecondsController.clear();
                  _costCoinsController.clear();
                  _stockWheatController.clear();
                  _stockWoodController.clear();
                  _stockIronController.clear();
                  _stockSilverController.clear();
                  _stockSpeedupSecondsController.clear();
                  _stockCoinsController.clear();
                  _recalculate();
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم تفريغ حقول الصفحة بنجاح.')),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
              ),
              child: const Text('تأكيد المسح'),
            ),
          ],
        ),
      ),
    );
  }

  void _showTemplatesDialog() async {
    final templates = await _templatesRepo.getTemplates(
      filterType: CalculationTemplateType.healing,
    );
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.bookmark_border, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('قوالب معدلات العلاج'),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: templates.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'لا توجد قوالب علاج محفوظة حالياً. يمكنك حفظ المعدل الحالي كقالب مسمى.',
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: templates.length,
                    itemBuilder: (c, idx) {
                      final t = templates[idx];
                      return ListTile(
                        leading: const Icon(
                          Icons.healing_outlined,
                          color: AppColors.primaryBronze,
                        ),
                        title: Text(
                          t.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'قمح: ${t.healingCost.wheat} • خشب: ${t.healingCost.wood} • ثواني: ${t.healingCost.seconds}'
                          '${t.isGloryWar ? ' • وضع المجد' : ''}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _applyTemplate(t);
                        },
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: Colors.redAccent,
                          ),
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await _templatesRepo.deleteTemplate(t.id);
                            if (mounted) {
                              _showTemplatesDialog();
                            }
                          },
                        ),
                      );
                    },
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

  void _applyTemplate(SavedCalculationTemplate t) {
    setState(() {
      _costWheatController.text = t.healingCost.wheat > 0
          ? t.healingCost.wheat.toString()
          : '';
      _costWoodController.text = t.healingCost.wood > 0
          ? t.healingCost.wood.toString()
          : '';
      _costIronController.text = t.healingCost.iron > 0
          ? t.healingCost.iron.toString()
          : '';
      _costSilverController.text = t.healingCost.silver > 0
          ? t.healingCost.silver.toString()
          : '';
      _costSecondsController.text = t.healingCost.seconds > 0
          ? t.healingCost.seconds.toString()
          : '';
      _costCoinsController.text = t.healingCost.gloryCoins > 0
          ? t.healingCost.gloryCoins.toString()
          : '';
      _isGloryWar = t.isGloryWar;
      _selectedWarType =
          t.warType ?? (t.isGloryWar ? 'glory' : _selectedWarType);
      _recalculate();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم تطبيق قالب المعدل: "${t.name}" بنجاح.')),
    );
  }

  void _showSaveTemplateDialog() {
    final nameCtrl = TextEditingController(
      text: 'معدل علاج ${DateTime.now().hour}:${DateTime.now().minute}',
    );
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حفظ معدل العلاج الحالي كقالب'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'أدخل اسماً واضحاً للمعدل لاستدعائه لاحقاً دون إعادة إدخال القيم:',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم القالب (مثال: علاج عتاد الحرب)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;

                final template = SavedCalculationTemplate(
                  id: 'tpl_heal_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                  type: CalculationTemplateType.healing,
                  troopType: 'general',
                  armyTier: 'general',
                  healingCost: HealingCostPerSoldier(
                    wheat: _parseDouble(_costWheatController),
                    wood: _parseDouble(_costWoodController),
                    iron: _parseDouble(_costIronController),
                    silver: _parseDouble(_costSilverController),
                    seconds: _parseDouble(_costSecondsController),
                    gloryCoins: _parseDouble(_costCoinsController),
                  ),
                  isGloryWar: _isGloryWar,
                  warType: _selectedWarType,
                );

                await _templatesRepo.saveTemplate(template);
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('تم حفظ القالب "$name" بنجاح.')),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
              ),
              child: const Text('حفظ القالب'),
            ),
          ],
        ),
      ),
    );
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

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('حاسبة العلاج والمورد الحاكم'),
        actions: [
          IconButton(
            key: const Key('healing_multi_rate_pool_btn'),
            tooltip: 'توزيع مخزون العلاج على عدة معدلات',
            icon: const Icon(Icons.pie_chart_outline, size: 22),
            onPressed: () async {
              final templates = await _templatesRepo.getTemplates(
                filterType: CalculationTemplateType.healing,
              );
              if (!context.mounted) return;
              final coins = _isGloryWar && _gloryUseCoinsInsteadOfSpeedups;
              final rates = <MultiRateAllocationInput>[];
              for (final t in templates) {
                if (t.warType != _selectedWarType &&
                    !(t.warType == null && t.isGloryWar && _isGloryWar)) {
                  continue;
                }
                final c = t.healingCost;
                final costs = {
                  'wheat': c.wheat,
                  'wood': c.wood,
                  'iron': c.iron,
                  'silver': c.silver,
                  if (coins) 'coins': c.gloryCoins,
                };
                if ((coins && c.gloryCoins <= 0) ||
                    (!coins &&
                        c.seconds <= 0 &&
                        !costs.values.any((v) => v > 0))) {
                  continue;
                }
                rates.add(
                  MultiRateAllocationInput(
                    rateId: t.id,
                    label: t.name,
                    secondsPerTroop: coins ? 0 : c.seconds,
                    powerPerTroop: 0,
                    resourceCostPerTroop: costs,
                  ),
                );
              }
              if (rates.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('احفظ معدل علاج لهذا النوع من الحرب أولاً'),
                  ),
                );
                return;
              }
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => MultiRatePoolSheet(
                  title: 'توزيع مخزون العلاج المشترك',
                  defaultRates: rates,
                  initialResources: {
                    'wheat': _parseDouble(_stockWheatController),
                    'wood': _parseDouble(_stockWoodController),
                    'iron': _parseDouble(_stockIronController),
                    'silver': _parseDouble(_stockSilverController),
                    if (coins) 'coins': _parseDouble(_stockCoinsController),
                  },
                  initialSpeedupSeconds: coins
                      ? 0
                      : _parseDouble(_stockSpeedupSecondsController),
                ),
              );
            },
          ),
          IconButton(
            key: const Key('open_healing_rates_mgr_btn'),
            tooltip: 'إدارة معدلات العلاج',
            icon: const Icon(Icons.tune, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      const SavedRatesManagerScreen(initialTabIndex: 1),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'قوالب معدلات العلاج المحفوظة',
            icon: const Icon(Icons.bookmark_border_outlined, size: 22),
            onPressed: _showTemplatesDialog,
          ),
          IconButton(
            tooltip: 'حفظ المعدل الحالي كقالب',
            icon: const Icon(Icons.bookmark_add_outlined, size: 22),
            onPressed: _showSaveTemplateDialog,
          ),
          IconButton(
            key: const Key('healing_clear_inputs_btn'),
            tooltip: 'مسح إدخالات الصفحة',
            icon: const Icon(Icons.cleaning_services_outlined, size: 22),
            onPressed: _confirmClearInputs,
          ),
          IconButton(
            tooltip: 'استعراض السجلات المحفوظة',
            icon: const Icon(Icons.history_outlined, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const CalculationRecordsScreen(
                    calculatorType: 'healing_calculator',
                    calculatorTitle: 'حاسبة العلاج',
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              children: [
                // 1. عدد المصابين ووضع حرب المجد
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: _buildSectionHeader('1. بيانات الإصابة ونوع المعركة'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const Key('healing_clear_fields_btn'),
                      onPressed: _confirmClearInputs,
                      icon: const Icon(Icons.refresh, size: 15),
                      label: const Text(
                        'تصفير الحقول',
                        style: TextStyle(fontSize: 12),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('healing_wounded_input'),
                  controller: _woundedController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => _recalculate(),
                  decoration: const InputDecoration(
                    labelText: 'عدد المصابين المطلوب علاجهم',

                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.personal_injury_outlined),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _warTypes.entries.map((entry) {
                    return ChoiceChip(
                      key: Key('healing_war_type_${entry.key}'),
                      label: Text(
                        entry.value,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _selectedWarType == entry.key,
                      onSelected: (_) {
                        setState(() {
                          _selectedWarType = entry.key;
                          _isGloryWar = entry.key == 'glory';
                        });
                        _recalculate();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  key: const Key('glory_war_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'وضع حرب المجد (Glory War)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'يدعم الاختيار بين تسريعات العلاج أو عملات علاج المجد',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                  value: _isGloryWar,
                  onChanged: (val) {
                    setState(() {
                      _isGloryWar = val;
                      _selectedWarType = val
                          ? 'glory'
                          : (_selectedWarType == 'glory'
                                ? 'legendary'
                                : _selectedWarType);
                    });
                    _recalculate();
                  },
                ),
                if (_isGloryWar) ...[
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        key: const Key('glory_mode_coins_chip'),
                        label: const Text(
                          'عملات علاج المجد',
                          style: TextStyle(fontSize: 12),
                        ),
                        selected: _gloryUseCoinsInsteadOfSpeedups,
                        onSelected: (_) {
                          setState(
                            () => _gloryUseCoinsInsteadOfSpeedups = true,
                          );
                          _recalculate();
                        },
                      ),
                      ChoiceChip(
                        key: const Key('glory_mode_speedups_chip'),
                        label: const Text(
                          'تسريعات العلاج',
                          style: TextStyle(fontSize: 12),
                        ),
                        selected: !_gloryUseCoinsInsteadOfSpeedups,
                        onSelected: (_) {
                          setState(
                            () => _gloryUseCoinsInsteadOfSpeedups = false,
                          );
                          _recalculate();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],

                const SizedBox(height: 16),

                // 2. تكلفة علاج الجندي الواحد
                _buildSectionHeader('2. تكلفة علاج الجندي الواحد'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildSmallField('قمح/جندي', _costWheatController),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSmallField('خشب/جندي', _costWoodController),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSmallField('حديد/جندي', _costIronController),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildSmallField(
                        'فضة/جندي',
                        _costSilverController,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSmallField(
                        'ثواني تسريع/جندي',
                        _costSecondsController,
                      ),
                    ),
                    if (_isGloryWar) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildSmallField(
                          'عملات مجد/جندي',
                          _costCoinsController,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 20),

                // 3. رصيد المخزون المتاح
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _buildSectionHeader('3. الرصيد المتاح في المخزون والحقيبة'),
                    TextButton.icon(
                      key: const Key('healing_pull_cloud_rates_btn'),
                      onPressed: _loadCloudRatesForHealing,
                      icon: const Icon(Icons.cloud_download_outlined, size: 16),
                      label: const Text(
                        'معدلات السحابة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('healing_pull_from_castle_btn'),
                      onPressed: _pullStockFromPlayerProfile,
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text(
                        'سحب الأرصدة من القلعة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildSmallField(
                        'رصيد القمح',
                        _stockWheatController,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSmallField(
                        'رصيد الخشب',
                        _stockWoodController,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSmallField(
                        'رصيد الحديد',
                        _stockIronController,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildSmallField(
                        'رصيد الفضة',
                        _stockSilverController,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSmallField(
                        'ثواني التسريع المتاحة',
                        _stockSpeedupSecondsController,
                      ),
                    ),
                    if (_isGloryWar) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildSmallField(
                          'عملات المجد المتاحة',
                          _stockCoinsController,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 24),

                // 4. بطاقة النتائج والمورد الحاكم
                if (_result != null)
                  _buildResultCard(cardBg, borderColor, textMuted),

                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    );
  }

  Widget _buildSmallField(String label, TextEditingController controller) {
    return TextFormField(
      controller: controller,
      textDirection: TextDirection.ltr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => _recalculate(),
      style: const TextStyle(
        fontSize: 13,
        color: Color(0xFF111827),
        fontWeight: FontWeight.w400,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _buildResultCard(Color cardBg, Color borderColor, Color textMuted) {
    final r = _result!;
    final isFully = r.isFullyHealable;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFully ? AppColors.statusSuccess : AppColors.primaryBronze,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'نتائج تحليل العلاج وسقف المعالجة',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isFully
                        ? AppColors.statusSuccess
                        : AppColors.primaryBronze,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isFully
                      ? AppColors.statusSuccess.withValues(alpha: 0.15)
                      : AppColors.statusWarning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isFully ? 'الرصيد كافٍ بالكامل' : 'يوجد قيد حاكم',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isFully
                        ? AppColors.statusSuccess
                        : AppColors.statusWarning,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),

          // تفاصيل الجنود
          _buildResultRow(
            'إجمالي المطلوب علاجهم:',
            '${_formatNumber(r.requestedWounded)} جندي',
            textMuted,
          ),
          _buildResultRow(
            'أقصى عدد يمكن علاجه فعلياً:',
            '${_formatNumber(r.maxHealableSoldiers)} جندي',
            textMuted,
            isBold: true,
            highlightColor: isFully
                ? AppColors.statusSuccess
                : AppColors.primaryBronze,
          ),
          if (!isFully)
            _buildResultRow(
              'المصابون المتبقون (العجز):',
              '${_formatNumber(r.remainingWounded)} جندي',
              textMuted,
              highlightColor: AppColors.statusDanger,
            ),

          const SizedBox(height: 8),

          // المورد الحاكم
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isFully
                  ? AppColors.statusSuccess.withValues(alpha: 0.1)
                  : AppColors.statusDanger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  isFully
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_rounded,
                  size: 20,
                  color: isFully
                      ? AppColors.statusSuccess
                      : AppColors.statusDanger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isFully
                        ? 'جميع الموارد والتسريعات كافية لعلاج كامل الفوج.'
                        : 'المورد الحاكم (العائق الأول): ${r.bottleneckLabel}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isFully
                          ? AppColors.statusSuccess
                          : AppColors.statusDanger,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // استهلاك الموارد المتاح
          Text(
            'الموارد المستهلكة لعلاج ${_formatNumber(r.maxHealableSoldiers)} جندي:',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildBadge(
                'قمح: ${_formatNumber(r.consumed['wheat']?.toInt() ?? 0)}',
              ),
              _buildBadge(
                'خشب: ${_formatNumber(r.consumed['wood']?.toInt() ?? 0)}',
              ),
              _buildBadge(
                'حديد: ${_formatNumber(r.consumed['iron']?.toInt() ?? 0)}',
              ),
              _buildBadge(
                'فضة: ${_formatNumber(r.consumed['silver']?.toInt() ?? 0)}',
              ),
              _buildBadge(
                'تسريع: ${((r.consumed['speedupSeconds'] ?? 0) / 3600).toStringAsFixed(1)} ساعة',
              ),
              if (_isGloryWar)
                _buildBadge(
                  'عملات مجد: ${_formatNumber(r.consumed['coins']?.toInt() ?? 0)}',
                ),
            ],
          ),

          // إذا كان هناك عجز، اعرض النقص المطلوب
          if (!isFully) ...[
            const SizedBox(height: 14),
            Text(
              'الموارد الناقصة لاستكمال الباقين (${_formatNumber(r.remainingWounded)} جندي):',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.statusDanger,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if ((r.deficit['wheat'] ?? 0) > 0)
                  _buildBadge(
                    'نقص قمح: ${_formatNumber(r.deficit['wheat']!.toInt())}',
                    isDanger: true,
                  ),
                if ((r.deficit['wood'] ?? 0) > 0)
                  _buildBadge(
                    'نقص خشب: ${_formatNumber(r.deficit['wood']!.toInt())}',
                    isDanger: true,
                  ),
                if ((r.deficit['iron'] ?? 0) > 0)
                  _buildBadge(
                    'نقص حديد: ${_formatNumber(r.deficit['iron']!.toInt())}',
                    isDanger: true,
                  ),
                if ((r.deficit['silver'] ?? 0) > 0)
                  _buildBadge(
                    'نقص فضة: ${_formatNumber(r.deficit['silver']!.toInt())}',
                    isDanger: true,
                  ),
                if ((r.deficit['speedupSeconds'] ?? 0) > 0)
                  _buildBadge(
                    'نقص تسريع: ${((r.deficit['speedupSeconds']!) / 3600).toStringAsFixed(1)} ساعة',
                    isDanger: true,
                  ),
                if (_isGloryWar && (r.deficit['coins'] ?? 0) > 0)
                  _buildBadge(
                    'نقص عملات: ${_formatNumber(r.deficit['coins']!.toInt())}',
                    isDanger: true,
                  ),
              ],
            ),
          ],

          const SizedBox(height: 18),

          // زر حفظ السجل
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('save_healing_record_btn'),
              onPressed: _isSavingRecord ? null : _saveRecord,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: const Color(0xFF1A1408),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: _isSavingRecord
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF1A1408),
                      ),
                    )
                  : const Icon(Icons.bookmark_add_outlined, size: 19),
              label: Text(
                _isSavingRecord
                    ? 'جارٍ الحفظ...'
                    : 'حفظ نتيجة العلاج في السجل المحلي',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (_boxSuggestions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('healing_box_suggestions_card'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.primaryGold.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'اقتراح فك صناديق الحقيبة لتغطية العجز (دون خصم تلقائي):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  ..._boxSuggestions.map(
                    (s) => Text(
                      '• ${s.label} (×${s.factor}): عجز ${s.deficitAmount} ← مقترح فك ${s.suggestedUnsafeBoxes + s.suggestedSafeBoxes} (آمن: ${s.suggestedSafeBoxes} / غير آمن: ${s.suggestedUnsafeBoxes})',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
          MultiTroopDistributionCard(
            key: const Key('healing_multi_troop_card'),
            title: 'توزيع العلاج على أكثر من نوع جيش',
            unitLabel: 'مصاب',
            totalAvailable:
                (_result?.maxHealableSoldiers ?? _parseInt(_woundedController))
                    .toDouble(),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('commit_healing_atomic_btn'),
              onPressed: _isCommittingAtomic ? null : _commitHealingAtomic,
              icon: const Icon(Icons.verified_outlined, size: 18),
              label: Text(
                _isCommittingAtomic
                    ? 'جارٍ الاعتماد الذري...'
                    : 'اعتماد العلاج وخصم المخزون ذرياً',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultRow(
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
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 13, color: textMuted)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: highlightColor,
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(String text, {bool isDanger = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDanger
            ? AppColors.statusDanger.withValues(alpha: 0.12)
            : AppColors.secondaryNavy.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDanger
              ? AppColors.statusDanger.withValues(alpha: 0.3)
              : AppColors.secondaryNavy.withValues(alpha: 0.2),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDanger ? AppColors.statusDanger : null,
        ),
      ),
    );
  }

  String _formatNumber(int number) {
    return CalculatorSettingsRepository.formatNumberWithUnit(
      number.toDouble(),
      NumberDisplayUnit.exact,
    );
  }
}
