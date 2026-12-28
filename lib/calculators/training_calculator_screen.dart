import 'package:flutter/material.dart';

import 'models/calculation_record.dart';
import 'models/calculator_display_settings.dart';
import 'models/troop_training_rate.dart';
import 'screens/calculation_records_screen.dart';
import 'screens/saved_rates_manager_screen.dart';
import 'services/calculation_record_repository.dart';
import '../core/services/supabase_auth_service.dart';
import '../core/widgets/keyboard_accessory_bar.dart';
import '../kingdom/services/active_kingdom_service.dart';
import '../profile/services/player_profile_repository.dart';
import '../theme.dart';
import 'services/calculator_cloud_operations_service.dart';
import 'calculator_discount_helper.dart';
import 'training_calculator_engine.dart';
import 'widgets/multi_rate_pool_sheet.dart';
import 'widgets/multi_troop_distribution_card.dart';

/// واجهة حاسبة التدريب المتكاملة (الدفعة UI-02):
/// - نمط مزدوج: [حساب الساعات المتاحة | حساب الهدف المطلوب (عكسي)].
/// - ترتيب الرتب العسكرية الأربع العليا (مذهب، مدرع، خارق 12، خارق 11) مع زر "عرض المزيد".
/// - استدعاء وتخزين معدلات التدريب بدقة دون فرض قسمة قسرية على 1000.
/// - زر مستقل لإعادة تعيين المدخلات دون حذف سجلات المستخدم.
/// - إدخال قوة قتالية مرن وتناسبي: "قوة عدد معين من الجيش = كم قوة قتال؟".
/// - بطاقة نتائج توضح زمن الدورة وسعتها ("زمن الدورة — X جندي").
/// - تصميم مدمج لمدخلات الموارد بعمودين متوازيين ومضاعفات مستقلة وموحدة.
/// - إعدادات متقدمة للخطوط ووحدات العرض وتنسيق لغوي عربي سليم.
class TrainingCalculatorScreen extends StatefulWidget {
  final PlayerProfileRepository? profileRepository;

  const TrainingCalculatorScreen({super.key, this.profileRepository});

  @override
  State<TrainingCalculatorScreen> createState() =>
      _TrainingCalculatorScreenState();
}

class _TrainingCalculatorScreenState extends State<TrainingCalculatorScreen> {
  final _recordRepository = LocalCalculationRecordRepository();
  final _ratesRepository = TrainingRatesRepository();
  final _settingsRepository = CalculatorSettingsRepository();
  late final PlayerProfileRepository _profileRepository;

  bool _isSavingRecord = false;
  String? _pendingOperation;
  bool _isCommittingAtomic = false;
  CalculatorDisplaySettings _displaySettings =
      const CalculatorDisplaySettings();

  // نمط الحساب المزدوج: false = حساب الساعات المتاحة، true = حساب الهدف المطلوب
  bool _isReverseMode = false;
  final _targetSoldiersController = TextEditingController();

  // أنواع الجيش والرتب
  String _selectedTroopKind = 'infantry';
  String _selectedArmyTier = 'gilded';
  bool _showAllTiers = false; // خيار "عرض المزيد" للكشف عن الرتب 1-10
  List<SavedTrainingRate> _savedRatesList = [];
  String? _selectedSavedRateId;

  // نسبة التخفيض المختارة
  double _selectedDiscount = 0.0;
  final List<double> _availableDiscounts = [
    0.0,
    10.0,
    20.0,
    25.0,
    30.0,
    35.0,
    40.0,
  ];

  // المتحكمات النصية للمدخلات
  final _hoursController = TextEditingController();

  // دورة التدريب (أيام، ساعات، دقائق، ثواني)
  final _daysController = TextEditingController();
  final _cycleHoursController = TextEditingController();
  final _cycleMinutesController = TextEditingController();
  final _cycleSecondsController = TextEditingController();

  final _unitsController = TextEditingController();

  // إعدادات قوة القتال: قوة عدد معين من الجيش = كم قوة قتال؟
  // الخيارات: 'match_units', '1', '100', '1000', 'custom'
  String _powerSoldierOption = 'match_units';
  final _customPowerSoldiersController = TextEditingController();
  final _powerValueController = TextEditingController(); // 45 * 2500

  // المتحكمات النصية للموارد السبعة
  final _wheatController = TextEditingController();
  final _woodController = TextEditingController();
  final _ironController = TextEditingController();
  final _silverController = TextEditingController();
  final _crystalController = TextEditingController(text: '');
  final _meteorController = TextEditingController(text: '');
  final _antidoteController = TextEditingController(text: '');

  // مضاعف كل مورد مستقل
  int _wheatMultiplier = 1000;
  int _woodMultiplier = 1000;
  int _ironMultiplier = 1000;
  int _silverMultiplier = 1000;
  int _crystalMultiplier = 1;
  int _meteorMultiplier = 1;
  int _antidoteMultiplier = 1;

  TrainingCalculationResult? _result;
  double? _reverseRequiredHours;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _profileRepository =
        widget.profileRepository ?? LocalPlayerProfileRepository();
    _loadInitialSettingsAndRates();
    _recalculate();
  }

  Future<void> _pullStockFromPlayerProfile() async {
    final profile = await _profileRepository.getProfile();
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

    final stock = await _profileRepository.getDetailedSpeedupStock();
    double totalTrainingHours = 0.0;
    for (final e in stock.training.entries) {
      totalTrainingHours += (e.value * _speedupTierToMinutes(e.key)) / 60.0;
    }
    for (final e in stock.universal.entries) {
      totalTrainingHours += (e.value * _speedupTierToMinutes(e.key)) / 60.0;
    }
    totalTrainingHours += stock.boxes2h * 2.0;

    setState(() {
      if (totalTrainingHours > 0) {
        _hoursController.text = totalTrainingHours.toStringAsFixed(1);
      }
      if (profile.resources.wheat.availableTotal > 0) {
        _wheatController.text =
            (profile.resources.wheat.availableTotal / _wheatMultiplier)
                .toStringAsFixed(0);
      }
      if (profile.resources.wood.availableTotal > 0) {
        _woodController.text =
            (profile.resources.wood.availableTotal / _woodMultiplier)
                .toStringAsFixed(0);
      }
      if (profile.resources.iron.availableTotal > 0) {
        _ironController.text =
            (profile.resources.iron.availableTotal / _ironMultiplier)
                .toStringAsFixed(0);
      }
      if (profile.resources.silver.availableTotal > 0) {
        _silverController.text =
            (profile.resources.silver.availableTotal / _silverMultiplier)
                .toStringAsFixed(0);
      }
      _recalculate();
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم سحب أرصدة التدريب والموارد من القلعة بنجاح.'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  int _speedupTierToMinutes(String tier) {
    switch (tier) {
      case '1m':
        return 1;
      case '5m':
        return 5;
      case '15m':
        return 15;
      case '30m':
        return 30;
      case '1h':
        return 60;
      case '2h':
        return 120;
      case '8h':
        return 480;
      case '12h':
        return 720;
      case '24h':
        return 1440;
      default:
        return 0;
    }
  }

  Future<void> _loadInitialSettingsAndRates() async {
    final settings = await _settingsRepository.getSettings();
    final rates = await _ratesRepository.getSavedRates();
    final lastRateId = await _ratesRepository.getLastSelectedRateId();
    if (mounted) {
      setState(() {
        _displaySettings = settings;
        _savedRatesList = rates;
      });
      if (lastRateId != null && rates.any((r) => r.id == lastRateId)) {
        final lastRate = rates.firstWhere((r) => r.id == lastRateId);
        _applySavedRate(lastRate);
      }
    }
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _daysController.dispose();
    _cycleHoursController.dispose();
    _cycleMinutesController.dispose();
    _cycleSecondsController.dispose();
    _unitsController.dispose();
    _targetSoldiersController.dispose();
    _customPowerSoldiersController.dispose();
    _powerValueController.dispose();

    _wheatController.dispose();
    _woodController.dispose();
    _ironController.dispose();
    _silverController.dispose();
    _crystalController.dispose();
    _meteorController.dispose();
    _antidoteController.dispose();
    super.dispose();
  }

  /// حساب القيمة الرقمية الإجمالية للمورد بعد تطبيق المضاعف المختار
  double _getEffectiveResourceValue(
    TextEditingController controller,
    int multiplier,
  ) {
    final raw = double.tryParse(controller.text.trim()) ?? 0.0;
    if (raw <= 0) return 0.0;
    return raw * multiplier;
  }

  /// حساب عدد الجنود المرجعي لقوة القتال التناسبية
  int _getEffectivePowerSoldierUnit() {
    switch (_powerSoldierOption) {
      case 'match_units':
        final u = int.tryParse(_unitsController.text.trim()) ?? 1;
        return u <= 0 ? 1 : u;
      case '1':
        return 1;
      case '100':
        return 100;
      case '1000':
        return 1000;
      case 'custom':
        final c = int.tryParse(_customPowerSoldiersController.text.trim()) ?? 1;
        return c <= 0 ? 1 : c;
      default:
        return 1;
    }
  }

  void _recalculate() {
    _pendingOperation = null;
    final days = int.tryParse(_daysController.text.trim()) ?? 0;
    final hours = int.tryParse(_cycleHoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_cycleMinutesController.text.trim()) ?? 0;
    final seconds = int.tryParse(_cycleSecondsController.text.trim()) ?? 0;
    final units = int.tryParse(_unitsController.text.trim());
    final powerValue =
        double.tryParse(_powerValueController.text.trim()) ?? 0.0;
    final powerSoldierUnit = _getEffectivePowerSoldierUnit();

    if (units == null || units <= 0) {
      setState(() {
        _errorMessage = 'يرجى إدخال سعة دورة تدريبية صالحة أكبر من الصفر.';
        _result = null;
        _reverseRequiredHours = null;
      });
      return;
    }

    if (days < 0 || hours < 0 || minutes < 0 || seconds < 0) {
      setState(() {
        _errorMessage = 'عناصر زمن الدورة يجب ألا تكون قيماً سالبة.';
        _result = null;
        _reverseRequiredHours = null;
      });
      return;
    }

    final cycleTime = TrainingCycleTime(
      days: days,
      hours: hours,
      minutes: minutes,
      seconds: seconds,
    );

    if (cycleTime.totalSeconds <= 0) {
      setState(() {
        _errorMessage =
            'مدة الدورة التدريبية بالثواني يجب أن تكون أكبر من الصفر.';
        _result = null;
        _reverseRequiredHours = null;
      });
      return;
    }

    // حساب التكاليف الفعلية بعد تطبيق مضاعف كل مورد بدقة مع قواعد خارق 11 و12
    final isSuper12 = _selectedArmyTier == 'super12';
    final isSuper11 = _selectedArmyTier == 'super11';
    final resourceCosts = TrainingResourceCosts(
      wheat: _getEffectiveResourceValue(_wheatController, _wheatMultiplier),
      wood: _getEffectiveResourceValue(_woodController, _woodMultiplier),
      iron: _getEffectiveResourceValue(_ironController, _ironMultiplier),
      silver: _getEffectiveResourceValue(_silverController, _silverMultiplier),
      crystal: isSuper11
          ? 0.0
          : _getEffectiveResourceValue(_crystalController, _crystalMultiplier),
      meteor: isSuper12
          ? 0.0
          : _getEffectiveResourceValue(_meteorController, _meteorMultiplier),
      antidote: isSuper12
          ? 0.0
          : _getEffectiveResourceValue(
              _antidoteController,
              _antidoteMultiplier,
            ),
    );

    if (_isReverseMode) {
      // نمط حساب الهدف المطلوب (عكسي)
      final targetSoldiers = int.tryParse(
        _targetSoldiersController.text.trim(),
      );
      if (targetSoldiers == null || targetSoldiers <= 0) {
        setState(() {
          _errorMessage = 'يرجى إدخال هدف جنود صالح أكبر من الصفر.';
          _result = null;
          _reverseRequiredHours = null;
        });
        return;
      }

      final requiredHours =
          TrainingCalculatorEngine.calculateRequiredHoursForSoldiers(
            targetSoldiers: targetSoldiers,
            trainingUnits: units,
            cycleHours: cycleTime.totalHours,
          );

      final result = TrainingCalculatorEngine.computeSimulation(
        totalTrainingHours: requiredHours,
        cycleTime: cycleTime,
        trainingUnits: units,
        powerSoldierUnit: powerSoldierUnit,
        powerValue: powerValue,
        resourceCosts: resourceCosts,
        discountPct: _selectedDiscount,
      );

      setState(() {
        _errorMessage = null;
        _reverseRequiredHours = requiredHours;
        _result = result;
      });
    } else {
      // نمط حساب الساعات المتاحة (المباشر الافتراضي)
      final trainingHours = double.tryParse(_hoursController.text.trim());
      if (trainingHours == null || trainingHours < 0) {
        setState(() {
          _errorMessage = 'يرجى إدخال ساعات تسريع تدريب صالحة (صفر أو أكثر).';
          _result = null;
          _reverseRequiredHours = null;
        });
        return;
      }

      final result = TrainingCalculatorEngine.computeSimulation(
        totalTrainingHours: trainingHours,
        cycleTime: cycleTime,
        trainingUnits: units,
        powerSoldierUnit: powerSoldierUnit,
        powerValue: powerValue,
        resourceCosts: resourceCosts,
        discountPct: _selectedDiscount,
      );

      setState(() {
        _errorMessage = null;
        _reverseRequiredHours = null;
        _result = result;
      });
    }
  }

  /// تطبيق معدل تدريب محفوظ مسبقاً بدقة واستعادة المضاعفات الصحيحة
  void _applySavedRate(SavedTrainingRate rate) {
    _ratesRepository.setLastSelectedRateId(rate.id);
    setState(() {
      _selectedSavedRateId = rate.id;
      _selectedTroopKind = rate.troopType;
      _selectedArmyTier = rate.armyTier;
      _unitsController.text = rate.referenceSoldiers.toString();
      _daysController.text = rate.cycleTime.days.toString();
      _cycleHoursController.text = rate.cycleTime.hours.toString();
      _cycleMinutesController.text = rate.cycleTime.minutes.toString();
      _cycleSecondsController.text = rate.cycleTime.seconds.toString();
      _powerValueController.text = rate.powerPerSoldier.toString();
      _powerSoldierOption = '1'; // القيمة المخزنة هي لكل جندي
      _selectedDiscount = rate.discountPct;

      // استعادة المضاعفات المحفوظة
      _wheatMultiplier = rate.resourceMultipliers['wheat'] ?? 1000;
      _woodMultiplier = rate.resourceMultipliers['wood'] ?? 1000;
      _ironMultiplier = rate.resourceMultipliers['iron'] ?? 1000;
      _silverMultiplier = rate.resourceMultipliers['silver'] ?? 1000;
      _crystalMultiplier = rate.resourceMultipliers['crystal'] ?? 1;
      _meteorMultiplier = rate.resourceMultipliers['meteor'] ?? 1;
      _antidoteMultiplier = rate.resourceMultipliers['antidote'] ?? 1;

      void formatField(TextEditingController c, double cost, int mult) {
        if (cost <= 0) {
          c.text = '';
        } else {
          final v = mult > 0 ? (cost / mult) : cost;
          c.text = v == v.roundToDouble()
              ? v.round().toString()
              : v.toStringAsFixed(2);
        }
      }

      formatField(_wheatController, rate.resourceCosts.wheat, _wheatMultiplier);
      formatField(_woodController, rate.resourceCosts.wood, _woodMultiplier);
      formatField(_ironController, rate.resourceCosts.iron, _ironMultiplier);
      formatField(
        _silverController,
        rate.resourceCosts.silver,
        _silverMultiplier,
      );
      formatField(
        _crystalController,
        rate.resourceCosts.crystal,
        _crystalMultiplier,
      );
      formatField(
        _meteorController,
        rate.resourceCosts.meteor,
        _meteorMultiplier,
      );
      formatField(
        _antidoteController,
        rate.resourceCosts.antidote,
        _antidoteMultiplier,
      );
    });
    _recalculate();
  }

  /// تحديث قيم المعدل المحفوظ المحدد حالياً بالأرقام المدخلة
  Future<void> _updateExistingRate() async {
    if (_selectedSavedRateId == null) return;
    final current = _savedRatesList.firstWhere(
      (r) => r.id == _selectedSavedRateId,
      orElse: () => _savedRatesList.first,
    );

    final powerPerSoldier =
        (_powerValueController.text.isNotEmpty &&
            _getEffectivePowerSoldierUnit() > 0)
        ? ((double.tryParse(_powerValueController.text.trim()) ?? 0.0) /
              _getEffectivePowerSoldierUnit())
        : 1.0;

    final updated = current.copyWith(
      troopType: _selectedTroopKind,
      armyTier: _selectedArmyTier,
      referenceSoldiers: int.tryParse(_unitsController.text.trim()) ?? 1000,
      cycleTime: TrainingCycleTime(
        days: int.tryParse(_daysController.text.trim()) ?? 0,
        hours: int.tryParse(_cycleHoursController.text.trim()) ?? 0,
        minutes: int.tryParse(_cycleMinutesController.text.trim()) ?? 0,
        seconds: int.tryParse(_cycleSecondsController.text.trim()) ?? 0,
      ),
      powerPerSoldier: powerPerSoldier,
      resourceCosts: TrainingResourceCosts(
        wheat: _getEffectiveResourceValue(_wheatController, _wheatMultiplier),
        wood: _getEffectiveResourceValue(_woodController, _woodMultiplier),
        iron: _getEffectiveResourceValue(_ironController, _ironMultiplier),
        silver: _getEffectiveResourceValue(
          _silverController,
          _silverMultiplier,
        ),
        crystal: _getEffectiveResourceValue(
          _crystalController,
          _crystalMultiplier,
        ),
        meteor: _getEffectiveResourceValue(
          _meteorController,
          _meteorMultiplier,
        ),
        antidote: _getEffectiveResourceValue(
          _antidoteController,
          _antidoteMultiplier,
        ),
      ),
      resourceMultipliers: {
        'wheat': _wheatMultiplier,
        'wood': _woodMultiplier,
        'iron': _ironMultiplier,
        'silver': _silverMultiplier,
        'crystal': _crystalMultiplier,
        'meteor': _meteorMultiplier,
        'antidote': _antidoteMultiplier,
      },
      discountPct: _selectedDiscount,
    );

    await _ratesRepository.updateRate(updated);
    final rates = await _ratesRepository.getSavedRates();
    if (mounted) {
      setState(() {
        _savedRatesList = rates;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحديث معدل "${current.name}" بنجاح.')),
      );
    }
  }

  /// حذف المعدل المحدد حالياً بعد تأكيد المستخدم
  Future<void> _deleteSelectedRate() async {
    if (_selectedSavedRateId == null) return;
    final rateToDelete = _savedRatesList.firstWhere(
      (r) => r.id == _selectedSavedRateId,
    );

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف معدل التدريب'),
          content: Text(
            'هل أنت متأكد من رغبتك في حذف معدل "${rateToDelete.name}"؟\nلن يمكن التراجع عن هذا الإجراء.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
              ),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      await _ratesRepository.deleteRate(rateToDelete.id);
      await _ratesRepository.setLastSelectedRateId('');
      final rates = await _ratesRepository.getSavedRates();
      if (mounted) {
        setState(() {
          _savedRatesList = rates;
          _selectedSavedRateId = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حذف معدل "${rateToDelete.name}".')),
        );
      }
    }
  }

  /// مسح إدخالات الصفحة وتفريغها بعد تأكيد المستخدم دون مساس بالسجلات أو المخزون
  void _confirmClearInputs() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد مسح إدخالات الصفحة'),
          content: const Text(
            'هل أنت متأكد من رغبتك في تفريغ حقول الإدخال الحالية في حاسبة التدريب؟\nلن يتم مسح أي سجلات تاريخية أو بيانات مخزون محفوظة.',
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
                  _hoursController.clear();
                  _daysController.clear();
                  _cycleHoursController.clear();
                  _cycleMinutesController.clear();
                  _cycleSecondsController.clear();
                  _unitsController.clear();
                  _powerSoldierOption = 'match_units';
                  _customPowerSoldiersController.clear();
                  _powerValueController.clear();

                  _wheatController.clear();
                  _woodController.clear();
                  _ironController.clear();
                  _silverController.clear();
                  _crystalController.clear();
                  _meteorController.clear();
                  _antidoteController.clear();

                  _selectedDiscount = 0.0;
                  _selectedSavedRateId = null;
                  _targetSoldiersController.clear();
                  _isReverseMode = false;
                  _result = null;
                  _reverseRequiredHours = null;
                  _errorMessage = null;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'تم تفريغ إدخالات الصفحة بنجاح (سجلاتك وقوالبك آمنة تماماً).',
                    ),
                    duration: Duration(seconds: 2),
                  ),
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

  /// تطبيق مضاعف موحد لجميع الموارد عند الرغبة
  void _applyUnifiedMultiplier(int mult) {
    setState(() {
      _wheatMultiplier = mult;
      _woodMultiplier = mult;
      _ironMultiplier = mult;
      _silverMultiplier = mult;
      _crystalMultiplier = mult;
      _meteorMultiplier = mult;
      _antidoteMultiplier = mult;
    });
    _recalculate();
  }

  /// فتح نافذة حفظ المعدل الحالي باسم مخصص
  Future<void> _showSaveRateDialog() async {
    final nameController = TextEditingController(
      text:
          '${_getTroopLabel(_selectedTroopKind)} - ${_getTierLabel(_selectedArmyTier)}',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حفظ معدل التدريب الحالي'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أدخل اسماً لهذا المعدل لحفظه محلياً واسترجاعه في أي وقت:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'اسم المعدل',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حفظ المعدل'),
          ),
        ],
      ),
    );

    if (confirmed == true && nameController.text.trim().isNotEmpty) {
      final powerPerSoldier =
          (_powerValueController.text.isNotEmpty &&
              _getEffectivePowerSoldierUnit() > 0)
          ? ((double.tryParse(_powerValueController.text.trim()) ?? 0.0) /
                _getEffectivePowerSoldierUnit())
          : 1.0;

      final rate = SavedTrainingRate(
        id: 'rate_${DateTime.now().millisecondsSinceEpoch}',
        name: nameController.text.trim(),
        troopType: _selectedTroopKind,
        armyTier: _selectedArmyTier,
        referenceSoldiers: int.tryParse(_unitsController.text.trim()) ?? 1000,
        cycleTime: TrainingCycleTime(
          days: int.tryParse(_daysController.text.trim()) ?? 0,
          hours: int.tryParse(_cycleHoursController.text.trim()) ?? 0,
          minutes: int.tryParse(_cycleMinutesController.text.trim()) ?? 0,
          seconds: int.tryParse(_cycleSecondsController.text.trim()) ?? 0,
        ),
        powerPerSoldier: powerPerSoldier,
        resourceCosts: TrainingResourceCosts(
          wheat: _getEffectiveResourceValue(_wheatController, _wheatMultiplier),
          wood: _getEffectiveResourceValue(_woodController, _woodMultiplier),
          iron: _getEffectiveResourceValue(_ironController, _ironMultiplier),
          silver: _getEffectiveResourceValue(
            _silverController,
            _silverMultiplier,
          ),
          crystal: _getEffectiveResourceValue(
            _crystalController,
            _crystalMultiplier,
          ),
          meteor: _getEffectiveResourceValue(
            _meteorController,
            _meteorMultiplier,
          ),
          antidote: _getEffectiveResourceValue(
            _antidoteController,
            _antidoteMultiplier,
          ),
        ),
        resourceMultipliers: {
          'wheat': _wheatMultiplier,
          'wood': _woodMultiplier,
          'iron': _ironMultiplier,
          'silver': _silverMultiplier,
          'crystal': _crystalMultiplier,
          'meteor': _meteorMultiplier,
          'antidote': _antidoteMultiplier,
        },
        discountPct: _selectedDiscount,
      );

      await _ratesRepository.saveRate(rate);
      final updated = await _ratesRepository.getSavedRates();
      if (mounted) {
        setState(() {
          _savedRatesList = updated;
          _selectedSavedRateId = rate.id;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ معدل التدريب بنجاح.')),
        );
      }
    }
  }

  /// فتح نافذة تخصيص إعدادات العرض المفضلة وتكبير الخط
  Future<void> _showDisplaySettingsDialog() async {
    var resUnit = _displaySettings.resourceUnit;
    var pwrUnit = _displaySettings.powerUnit;
    var trUnit = _displaySettings.troopUnit;
    var tUnit = _displaySettings.timeUnit;
    var unifiedMult = _displaySettings.unifiedResourceMultiplier;
    var scale = _displaySettings.textScaleFactor;

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إعدادات وحدات العرض وتكبير الخط'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تنسيق عرض الموارد:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                DropdownButton<NumberDisplayUnit>(
                  value: resUnit,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: NumberDisplayUnit.exact,
                      child: Text('الرقم الكامل (مثال: 500,000)'),
                    ),
                    DropdownMenuItem(
                      value: NumberDisplayUnit.compactThousands,
                      child: Text('بالآلاف (مثال: 500 ألف)'),
                    ),
                    DropdownMenuItem(
                      value: NumberDisplayUnit.compactMillions,
                      child: Text('بالملايين (مثال: 0.5 مليون)'),
                    ),
                  ],
                  onChanged: (val) => setDialogState(() => resUnit = val!),
                ),
                const SizedBox(height: 10),
                const Text(
                  'تنسيق عرض القوة القتالية:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                DropdownButton<NumberDisplayUnit>(
                  value: pwrUnit,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: NumberDisplayUnit.exact,
                      child: Text('الرقم الكامل (مثال: 250,000)'),
                    ),
                    DropdownMenuItem(
                      value: NumberDisplayUnit.compactThousands,
                      child: Text('بالآلاف (مثال: 250 ألف)'),
                    ),
                    DropdownMenuItem(
                      value: NumberDisplayUnit.compactMillions,
                      child: Text('بالملايين (مثال: 0.25 مليون)'),
                    ),
                  ],
                  onChanged: (val) => setDialogState(() => pwrUnit = val!),
                ),
                const SizedBox(height: 10),
                const Text(
                  'تنسيق عرض أعداد الجيش:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                DropdownButton<NumberDisplayUnit>(
                  value: trUnit,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: NumberDisplayUnit.exact,
                      child: Text('الرقم الكامل (مثال: 10,000)'),
                    ),
                    DropdownMenuItem(
                      value: NumberDisplayUnit.compactThousands,
                      child: Text('بالآلاف (مثال: 10 آلاف)'),
                    ),
                    DropdownMenuItem(
                      value: NumberDisplayUnit.compactMillions,
                      child: Text('بالملايين (مثال: 0.01 مليون)'),
                    ),
                  ],
                  onChanged: (val) => setDialogState(() => trUnit = val!),
                ),
                const SizedBox(height: 10),
                const Text(
                  'تنسيق عرض زمن الدورة:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                DropdownButton<TimeDisplayUnit>(
                  value: tUnit,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: TimeDisplayUnit.detailedComponents,
                      child: Text('مفصل (أيام، ساعات، دقائق)'),
                    ),
                    DropdownMenuItem(
                      value: TimeDisplayUnit.hoursOnly,
                      child: Text('بالساعات فقط'),
                    ),
                    DropdownMenuItem(
                      value: TimeDisplayUnit.secondsOnly,
                      child: Text('بالثواني فقط'),
                    ),
                  ],
                  onChanged: (val) => setDialogState(() => tUnit = val!),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'تمكين التعديل الموحد لمضاعفات الموارد',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: unifiedMult,
                  onChanged: (val) => setDialogState(() => unifiedMult = val),
                ),
                const Divider(),
                const Text(
                  'مقياس حجم الخط (Font Scale):',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                DropdownButton<double>(
                  value: scale,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 0.85, child: Text('صغير (85%)')),
                    DropdownMenuItem(value: 1.0, child: Text('افتراضي (100%)')),
                    DropdownMenuItem(value: 1.15, child: Text('كبير (115%)')),
                    DropdownMenuItem(
                      value: 1.30,
                      child: Text('كبير جداً (130%)'),
                    ),
                  ],
                  onChanged: (val) => setDialogState(() => scale = val!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حفظ الإعدادات'),
            ),
          ],
        ),
      ),
    );

    if (updated == true) {
      final newSettings = CalculatorDisplaySettings(
        resourceUnit: resUnit,
        powerUnit: pwrUnit,
        troopUnit: trUnit,
        timeUnit: tUnit,
        unifiedResourceMultiplier: unifiedMult,
        defaultResourceMultiplier: _displaySettings.defaultResourceMultiplier,
        textScaleFactor: scale,
      );
      await _settingsRepository.saveSettings(newSettings);
      setState(() => _displaySettings = newSettings);
    }
  }

  Future<void> _saveCurrentRecord() async {
    if (_result == null || _isSavingRecord) return;

    setState(() => _isSavingRecord = true);
    final trainingHours = _isReverseMode
        ? (_reverseRequiredHours ?? 0.0)
        : (double.tryParse(_hoursController.text.trim()) ?? 0.0);

    final record = CalculationRecord(
      id: 'train_${DateTime.now().millisecondsSinceEpoch}',
      calculatorType: 'training_calculator',
      engineVersion: 'v1.2.0',
      calculatedAt: DateTime.now(),
      syncStatus: SyncStatus.localOnly,
      inputs: {
        'troop_type': _selectedTroopKind,
        'army_tier': _selectedArmyTier,
        'mode': _isReverseMode ? 'reverse_target' : 'direct_hours',
        'target_soldiers': _isReverseMode
            ? int.tryParse(_targetSoldiersController.text.trim()) ?? 0
            : null,
        'training_hours': trainingHours,
        'days': int.tryParse(_daysController.text.trim()) ?? 0,
        'hours': int.tryParse(_cycleHoursController.text.trim()) ?? 0,
        'minutes': int.tryParse(_cycleMinutesController.text.trim()) ?? 0,
        'seconds': int.tryParse(_cycleSecondsController.text.trim()) ?? 0,
        'cycle_seconds_total': _result!.cycleSeconds,
        'units': int.tryParse(_unitsController.text.trim()) ?? 0,
        'power_soldier_option': _powerSoldierOption,
        'power_reference_units': _getEffectivePowerSoldierUnit(),
        'power_input_value':
            double.tryParse(_powerValueController.text.trim()) ?? 0.0,
        'discount_pct': _selectedDiscount,
        'resource_inputs_raw': {
          'wheat': double.tryParse(_wheatController.text.trim()) ?? 0.0,
          'wood': double.tryParse(_woodController.text.trim()) ?? 0.0,
          'iron': double.tryParse(_ironController.text.trim()) ?? 0.0,
          'silver': double.tryParse(_silverController.text.trim()) ?? 0.0,
          'crystal': double.tryParse(_crystalController.text.trim()) ?? 0.0,
          'meteor': double.tryParse(_meteorController.text.trim()) ?? 0.0,
          'antidote': double.tryParse(_antidoteController.text.trim()) ?? 0.0,
        },
        'resource_multipliers': {
          'wheat': _wheatMultiplier,
          'wood': _woodMultiplier,
          'iron': _ironMultiplier,
          'silver': _silverMultiplier,
          'crystal': _crystalMultiplier,
          'meteor': _meteorMultiplier,
          'antidote': _antidoteMultiplier,
        },
      },
      outputs: {
        'soldiers': _result!.equivalentSoldiers,
        'combat_power': _result!.combatPowerGained,
        'cycle_hours': _result!.cycleHours,
        'cycle_seconds': _result!.cycleSeconds,
        'seconds_per_soldier': _result!.secondsPerSoldier,
        'required_resources': _result!.requiredResources,
        'required_hours': _reverseRequiredHours,
      },
    );

    await _recordRepository.saveRecord(record);

    if (mounted) {
      setState(() => _isSavingRecord = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ نتيجة الحساب في السجل المحلي بنجاح.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  String _getTroopLabel(String key) => getTroopKindLabel(key);
  String _getTierLabel(String key) => getArmyTierLabel(key);

  /// قائمة الرتب المعروضة حالياً وفق خيار "عرض المزيد" (تستثني المدرع لأنه تحويل بالنيزك)
  List<ArmyTierDefinition> _getAvailableTiers() {
    if (_showAllTiers) {
      return kTrainableArmyTiers;
    }
    // عرض الرتب العليا القابلة للتدريب فقط
    final top4 = kTrainableArmyTiers.take(4).toList();
    if (!top4.any((t) => t.key == _selectedArmyTier)) {
      final current = kTrainableArmyTiers.firstWhere(
        (t) => t.key == _selectedArmyTier,
        orElse: () => kTrainableArmyTiers.first,
      );
      return [...top4, current];
    }
    return top4;
  }

  Future<void> _loadCloudRatesForTraining() async {
    final uid = SupabaseAuthService.instance.currentSession.userId;
    final res = await CalculatorCloudOperationsService.instance
        .loadCloudPlayerRates(userId: uid);
    if (!mounted) return;
    if (!res.fromCloud || res.rates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'لا توجد معدلات سحابية محفوظة في player_rates.',
          ),
        ),
      );
      return;
    }
    final match = res.rates.firstWhere(
      (r) =>
          r.troopKind == _selectedTroopKind &&
          r.troopSubtype == _selectedArmyTier,
      orElse: () => res.rates.first,
    );
    setState(() {
      if (match.trainingWheat > 0) {
        _wheatController.text = match.trainingWheat.toStringAsFixed(0);
      }
      if (match.trainingWood > 0) {
        _woodController.text = match.trainingWood.toStringAsFixed(0);
      }
      if (match.trainingIron > 0) {
        _ironController.text = match.trainingIron.toStringAsFixed(0);
      }
      if (match.trainingSilver > 0) {
        _silverController.text = match.trainingSilver.toStringAsFixed(0);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم تحميل معدلات التدريب من السحابة بنجاح.'),
      ),
    );
  }

  Future<void> _commitTrainingAtomic() async {
    if (_result == null || _result!.equivalentSoldiers <= 0) return;
    final uid = SupabaseAuthService.instance.currentSession.userId;
    final actorId = uid.isEmpty ? 'local_player' : uid;
    if (_isCommittingAtomic) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('معاينة الخصم قبل الاعتماد'),
        content: Text(
          'سيتم خصم موارد التدريب وتسريعات (${(_result!.totalTrainingHours * 60).ceil()} دقيقة) لتدريب ${_result!.equivalentSoldiers} جندي.',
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

    final profile = await _profileRepository.getProfile(userId: actorId);
    SavedTrainingRate? selectedRate;
    if (_selectedSavedRateId != null) {
      for (final r in _savedRatesList) {
        if (r.id == _selectedSavedRateId) {
          selectedRate = r;
          break;
        }
      }
    }

    final idemKey = _pendingOperation ??=
        CalculatorCloudOperationsService.generateUuidV4();
    setState(() => _isCommittingAtomic = true);
    final res = await CalculatorCloudOperationsService.instance
        .executeAtomicMultiRateCalculation(
          ownerUserId: actorId,
          kingdomId: ActiveKingdomService.instance.activeKingdomId,
          idempotencyKey: idemKey,
          operationType: 'training',
          items: [
            AtomicMultiRateItem(
              rateId: selectedRate?.id ?? 'manual_training_rate',
              rateVersionUtc: DateTime.now().toUtc(),
              troopKind: _selectedTroopKind,
              troopSubtype: _selectedArmyTier,
              unitsCount: _result!.equivalentSoldiers,
              requiredResources: _result!.requiredResources,
              requiredSpeedupMinutes: _result!.totalTrainingHours * 60,
            ),
          ],
          speedupPools: const ['training', 'universal'],
          inventoryRevision: profile.inventoryRevision,
          localProfileRepo: _profileRepository,
        );
    if (!mounted) return;
    setState(() => _isCommittingAtomic = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success
            ? AppColors.statusSuccess
            : AppColors.statusDanger,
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
        title: const Text('حاسبة ساعات التدريب'),
        actions: [
          IconButton(
            key: const Key('training_multi_rate_pool_btn'),
            tooltip: 'توزيع المخزون على عدة معدلات',
            icon: const Icon(Icons.pie_chart_outline, size: 21),
            onPressed: () async {
              final rates = [
                for (final r in _savedRatesList)
                  if (r.armyTier != 'armored' &&
                      r.referenceSoldiers > 0 &&
                      r.secondsPerSoldier > 0)
                    MultiRateAllocationInput(
                      rateId: r.id,
                      label: r.name,
                      secondsPerTroop: r.secondsPerSoldier,
                      powerPerTroop: r.powerPerSoldier,
                      resourceCostPerTroop: r.resourceCosts.toMap().map(
                        (k, v) => MapEntry(k, v / r.referenceSoldiers),
                      ),
                    ),
              ];
              if (rates.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('احفظ معدل تدريب صالحًا أولاً')),
                );
                return;
              }
              final profile = await _profileRepository.getProfile();
              final stock = await _profileRepository.getDetailedSpeedupStock();
              if (!context.mounted) return;
              if (!profile.isInitialized) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('أكمل المخزون في بياناتي أولاً'),
                  ),
                );
                return;
              }
              final r = profile.resources;
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => MultiRatePoolSheet(
                  title: 'توزيع مخزون التدريب المشترك',
                  defaultRates: rates,
                  initialResources: {
                    for (final e in {
                      'wheat': r.wheat,
                      'wood': r.wood,
                      'iron': r.iron,
                      'silver': r.silver,
                      'crystal': r.crystal,
                      'meteor': r.meteor,
                      'antidote': r.antidote,
                    }.entries)
                      if (e.value.directSet || e.value.bagSet)
                        e.key: e.value.availableTotal,
                  },
                  initialSpeedupSeconds:
                      (stock.universalHours + stock.trainingHours) * 3600,
                ),
              );
            },
          ),
          IconButton(
            key: const Key('training_clear_inputs_btn'),
            tooltip: 'مسح إدخالات الصفحة',
            icon: const Icon(Icons.refresh_outlined, size: 21),
            onPressed: _confirmClearInputs,
          ),
          IconButton(
            tooltip: 'تخصيص وحدات العرض',
            icon: const Icon(Icons.tune_outlined, size: 21),
            onPressed: _showDisplaySettingsDialog,
          ),
          IconButton(
            key: const Key('open_records_screen_btn'),
            tooltip: 'استعراض السجلات المحفوظة',
            icon: const Icon(Icons.history_outlined, size: 22),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const CalculationRecordsScreen(
                    calculatorType: 'training_calculator',
                    calculatorTitle: 'حاسبة التدريب',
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
                // محدد نمط الحساب: حساب الساعات المتاحة | حساب الهدف المطلوب
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          key: const Key('mode_direct_hours_tab'),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(9),
                          ),
                          onTap: () {
                            if (_isReverseMode) {
                              setState(() => _isReverseMode = false);
                              _recalculate();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: !_isReverseMode
                                  ? AppColors.primaryBronze.withValues(
                                      alpha: 0.22,
                                    )
                                  : Colors.transparent,
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(9),
                              ),
                              border: !_isReverseMode
                                  ? Border.all(color: AppColors.primaryBronze)
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                'حساب الساعات المتاحة',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: !_isReverseMode
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: !_isReverseMode
                                      ? AppColors.primaryBronze
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          key: const Key('mode_reverse_target_tab'),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(9),
                          ),
                          onTap: () {
                            if (!_isReverseMode) {
                              setState(() => _isReverseMode = true);
                              _recalculate();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _isReverseMode
                                  ? AppColors.primaryBronze.withValues(
                                      alpha: 0.22,
                                    )
                                  : Colors.transparent,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(9),
                              ),
                              border: _isReverseMode
                                  ? Border.all(color: AppColors.primaryBronze)
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                'حساب الهدف المطلوب',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _isReverseMode
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _isReverseMode
                                      ? AppColors.primaryBronze
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // قسم إدارة واختيار معدلات التدريب المحفوظة
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildSectionTitle('1. معدل التدريب والرتبة المستهدفة'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('training_clear_fields_btn'),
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
                        ElevatedButton.icon(
                          key: const Key('save_new_rate_btn'),
                          onPressed: _showSaveRateDialog,
                          icon: const Icon(
                            Icons.bookmark_add_outlined,
                            size: 15,
                          ),
                          label: const Text(
                            'حفظ كمعدل جديد',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('open_training_rates_mgr_btn'),
                          onPressed: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SavedRatesManagerScreen(
                                  initialTabIndex: 0,
                                ),
                              ),
                            );
                            if (!mounted) return;
                            await _loadInitialSettingsAndRates();
                          },
                          icon: const Icon(Icons.tune, size: 15),
                          label: const Text(
                            'إدارة المعدلات',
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
                  ],
                ),
                const SizedBox(height: 6),

                // بطاقة استعراض وإدارة المعدلات المحفوظة
                if (_savedRatesList.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          key: ValueKey('saved_rate_$_selectedSavedRateId'),
                          initialValue:
                              _savedRatesList.any(
                                (r) => r.id == _selectedSavedRateId,
                              )
                              ? _selectedSavedRateId
                              : null,
                          isDense: true,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText:
                                'اختر من معدلاتك المحفوظة (${_savedRatesList.length} معدل)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                          ),
                          items: _savedRatesList.map((r) {
                            return DropdownMenuItem(
                              value: r.id,
                              child: Text(
                                '${r.name} (${_getTroopLabel(r.troopType)} - ${_getTierLabel(r.armyTier)})',
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              final found = _savedRatesList.firstWhere(
                                (r) => r.id == val,
                              );
                              _applySavedRate(found);
                            }
                          },
                        ),
                        if (_selectedSavedRateId != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              ElevatedButton.icon(
                                key: const Key('update_selected_rate_btn'),
                                onPressed: _updateExistingRate,
                                icon: const Icon(Icons.save_outlined, size: 15),
                                label: const Text(
                                  'تحديث هذا المعدل',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryBronze,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                key: const Key('delete_selected_rate_btn'),
                                onPressed: _deleteSelectedRate,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 15,
                                  color: Colors.redAccent,
                                ),
                                label: const Text(
                                  'حذف',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.redAccent,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                key: const Key('deselect_rate_btn'),
                                onPressed: () {
                                  setState(() => _selectedSavedRateId = null);
                                  _ratesRepository.setLastSelectedRateId('');
                                },
                                child: const Text(
                                  'إلغاء التحديد',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGold.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.primaryGold.withValues(alpha: 0.25),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AppColors.primaryGold,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'لا توجد معدلات تدريب محفوظة بعد. أدخل بيانات الدورة والتكاليف أدناه ثم اضغط «حفظ كمعدل جديد» لاسترجاعها في أي وقت.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('troop_$_selectedTroopKind'),
                        initialValue: _selectedTroopKind,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: 'نوع الجندي',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: kTroopKinds
                            .map(
                              (t) => DropdownMenuItem(
                                value: t.key,
                                child: Text(t.label),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedTroopKind = val);
                            _recalculate();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('tier_$_selectedArmyTier'),
                        initialValue: _selectedArmyTier,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: 'رتبة الجيش',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: _getAvailableTiers()
                            .map(
                              (t) => DropdownMenuItem(
                                value: t.key,
                                child: Text(t.label),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedArmyTier = val);
                            _recalculate();
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('toggle_all_tiers_btn'),
                    onPressed: () {
                      setState(() => _showAllTiers = !_showAllTiers);
                    },
                    icon: Icon(
                      _showAllTiers ? Icons.unfold_less : Icons.unfold_more,
                      size: 16,
                    ),
                    label: Text(
                      _showAllTiers
                          ? 'إخفاء الرتب الإضافية'
                          : 'عرض المزيد من الرتب (رتبة 1 - 10)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // قسم الساعات أو الهدف بحسب النمط المختار
                if (!_isReverseMode) ...[
                  _buildSectionTitle('2. ساعات تسريع التدريب المتاحة'),
                  const SizedBox(height: 8),
                  _buildNumberField(
                    key: const Key('training_hours_input'),
                    controller: _hoursController,
                    label: 'إجمالي ساعات تسريع التدريب (ساعة)',
                    hint: 'مثال: 120',
                    icon: Icons.timer_outlined,
                    onChanged: (_) => _recalculate(),
                  ),
                ] else ...[
                  _buildSectionTitle('2. الهدف المطلوب تحقيقه (عدد الجنود)'),
                  const SizedBox(height: 8),
                  _buildNumberField(
                    controller: _targetSoldiersController,
                    label: 'إجمالي عدد الجنود المطلوب تدريبهم',
                    hint: 'مثال: 10000',
                    icon: Icons.flag_outlined,
                    onChanged: (_) => _recalculate(),
                  ),
                ],

                const SizedBox(height: 18),

                // قسم زمن دورة التدريب
                _buildSectionTitle(
                  '3. زمن دورة التدريب (أيام / ساعات / دقائق / ثواني)',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildNumberField(
                        controller: _daysController,
                        label: 'أيام',
                        hint: '0',
                        onChanged: (_) => _recalculate(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildNumberField(
                        controller: _cycleHoursController,
                        label: 'ساعات',
                        hint: '0',
                        onChanged: (_) => _recalculate(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildNumberField(
                        controller: _cycleMinutesController,
                        label: 'دقائق',
                        hint: '0',
                        onChanged: (_) => _recalculate(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildNumberField(
                        controller: _cycleSecondsController,
                        label: 'ثواني',
                        hint: '0',
                        key: const Key('cycle_seconds_input'),
                        onChanged: (_) => _recalculate(),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // قسم سعة دورة التدريب والقوة القتالية التناسبية
                _buildSectionTitle('4. سعة دورة التدريب والقوة القتالية'),
                const SizedBox(height: 8),
                _buildNumberField(
                  key: const Key('training_units_input'),
                  controller: _unitsController,
                  label: 'سعة دورة التدريب (عدد الجنود بالدورة)',
                  hint: 'مثال: 2500',
                  icon: Icons.groups_outlined,
                  onChanged: (_) => _recalculate(),
                ),
                const SizedBox(height: 12),

                // إدخال قوة القتال التناسبي
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'قوة عدد معين من الجيش تساوي كم قوة قتال؟',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: Text(
                              'نفس سعة الدورة (${_unitsController.text.trim().isEmpty ? "2500" : _unitsController.text.trim()})',
                            ),
                            selected: _powerSoldierOption == 'match_units',
                            onSelected: (val) {
                              if (val) {
                                setState(
                                  () => _powerSoldierOption = 'match_units',
                                );
                                _recalculate();
                              }
                            },
                          ),
                          ChoiceChip(
                            label: const Text('جندي واحد (1)'),
                            selected: _powerSoldierOption == '1',
                            onSelected: (val) {
                              if (val) {
                                setState(() => _powerSoldierOption = '1');
                                _recalculate();
                              }
                            },
                          ),
                          ChoiceChip(
                            label: const Text('100 جندي'),
                            selected: _powerSoldierOption == '100',
                            onSelected: (val) {
                              if (val) {
                                setState(() => _powerSoldierOption = '100');
                                _recalculate();
                              }
                            },
                          ),
                          ChoiceChip(
                            label: const Text('1,000 جندي'),
                            selected: _powerSoldierOption == '1000',
                            onSelected: (val) {
                              if (val) {
                                setState(() => _powerSoldierOption = '1000');
                                _recalculate();
                              }
                            },
                          ),
                          ChoiceChip(
                            label: const Text('مخصص'),
                            selected: _powerSoldierOption == 'custom',
                            onSelected: (val) {
                              if (val) {
                                setState(() => _powerSoldierOption = 'custom');
                                _recalculate();
                              }
                            },
                          ),
                        ],
                      ),
                      if (_powerSoldierOption == 'custom') ...[
                        const SizedBox(height: 8),
                        _buildNumberField(
                          controller: _customPowerSoldiersController,
                          label: 'العدد المخصص للجنود',
                          hint: 'مثال: 500',
                          onChanged: (_) => _recalculate(),
                        ),
                      ],
                      const SizedBox(height: 8),
                      _buildNumberField(
                        controller: _powerValueController,
                        label: 'إجمالي قوة القتال لهذا العدد',
                        hint: 'مثال: 112500',
                        icon: Icons.bolt_outlined,
                        onChanged: (_) => _recalculate(),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // قسم تكاليف الموارد للدورة الواحدة بتصميم مدمج في عمودين
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _buildSectionTitle('5. تكاليف الموارد للدورة (تصميم مدمج)'),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          key: const Key('training_pull_cloud_rates_btn'),
                          onPressed: _loadCloudRatesForTraining,
                          icon: const Icon(
                            Icons.cloud_download_outlined,
                            size: 15,
                          ),
                          label: const Text(
                            'معدلات السحابة',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton.icon(
                          key: const Key('training_pull_from_castle_btn'),
                          onPressed: _pullStockFromPlayerProfile,
                          icon: const Icon(Icons.download_rounded, size: 15),
                          label: const Text(
                            'سحب الأرصدة',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        if (_displaySettings.unifiedResourceMultiplier) ...[
                          const SizedBox(width: 6),
                          PopupMenuButton<int>(
                            tooltip: 'تطبيق مضاعف موحد',
                            onSelected: _applyUnifiedMultiplier,
                            itemBuilder: (ctx) => kResourceMultipliers.map((m) {
                              return PopupMenuItem(
                                value: m.multiplier,
                                child: Text(m.label),
                              );
                            }).toList(),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.tune,
                                  size: 15,
                                  color: AppColors.primaryBronze,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'مضاعف موحد',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.primaryBronze,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // صف 1: قمح وخشب
                Row(
                  children: [
                    Expanded(
                      child: _buildCompactResourceField(
                        label: 'قمح',
                        controller: _wheatController,
                        multiplier: _wheatMultiplier,
                        onMultiplierChanged: (m) {
                          setState(() => _wheatMultiplier = m);
                          _recalculate();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildCompactResourceField(
                        label: 'خشب',
                        controller: _woodController,
                        multiplier: _woodMultiplier,
                        onMultiplierChanged: (m) {
                          setState(() => _woodMultiplier = m);
                          _recalculate();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // صف 2: حديد وفضة
                Row(
                  children: [
                    Expanded(
                      child: _buildCompactResourceField(
                        label: 'حديد',
                        controller: _ironController,
                        multiplier: _ironMultiplier,
                        onMultiplierChanged: (m) {
                          setState(() => _ironMultiplier = m);
                          _recalculate();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildCompactResourceField(
                        label: 'فضة',
                        controller: _silverController,
                        multiplier: _silverMultiplier,
                        onMultiplierChanged: (m) {
                          setState(() => _silverMultiplier = m);
                          _recalculate();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // صف 3: نيزك وترياق (مخفي في خارق 12)
                if (_selectedArmyTier != 'super12') ...[
                  Row(
                    children: [
                      Expanded(
                        child: _buildCompactResourceField(
                          label: 'نيزك',
                          controller: _meteorController,
                          multiplier: _meteorMultiplier,
                          onMultiplierChanged: (m) {
                            setState(() => _meteorMultiplier = m);
                            _recalculate();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCompactResourceField(
                          label: 'ترياق',
                          controller: _antidoteController,
                          multiplier: _antidoteMultiplier,
                          onMultiplierChanged: (m) {
                            setState(() => _antidoteMultiplier = m);
                            _recalculate();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],

                // صف 4: بلور (مخفي في خارق 11)
                if (_selectedArmyTier != 'super11')
                  Row(
                    children: [
                      Expanded(
                        child: _buildCompactResourceField(
                          label: 'بلور',
                          controller: _crystalController,
                          multiplier: _crystalMultiplier,
                          onMultiplierChanged: (m) {
                            setState(() => _crystalMultiplier = m);
                            _recalculate();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Spacer(),
                    ],
                  ),

                const SizedBox(height: 18),

                // قسم نسب التخفيض المحددة
                _buildSectionTitle('6. نسبة تخفيض استهلاك الموارد'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _availableDiscounts.map((discount) {
                    final isSelected = _selectedDiscount == discount;
                    return ChoiceChip(
                      label: Text(
                        discount == 0.0
                            ? 'بدون تخفيض'
                            : '${discount.toStringAsFixed(0)}%',
                      ),
                      selected: isSelected,
                      selectedColor: AppColors.primaryBronze.withValues(
                        alpha: 0.25,
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          setState(() => _selectedDiscount = discount);
                          _recalculate();
                        }
                      },
                    );
                  }).toList(),
                ),

                const SizedBox(height: 20),

                // رسالة خطأ التحقق إن وجدت
                if (_errorMessage != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.statusDanger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.statusDanger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.statusDanger,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.statusDanger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // بطاقة النتائج المباشرة
                if (_result != null) ...[
                  _buildSectionTitle('المخرجات المتوقعة'),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // بطاقة إبراز الساعات المطلوبة في النمط العكسي
                        if (_isReverseMode &&
                            _reverseRequiredHours != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBronze.withValues(
                                alpha: 0.18,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.primaryBronze,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.alarm_on,
                                  color: AppColors.primaryBronze,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'إجمالي ساعات التسريع المطلوبة للهدف:',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_reverseRequiredHours!.toStringAsFixed(2)} ساعة (${(_reverseRequiredHours! / 24).toStringAsFixed(1)} يوم)',
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primaryBronze,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        _buildResultRow(
                          label:
                              'زمن الدورة — ${_formatSoldiersUnit(_result!.trainingUnits)} جندي:',
                          value: _formatCycleTimeDisplay(_result!),
                          textMuted: textMuted,
                        ),
                        const Divider(height: 14),
                        _buildResultRow(
                          label: 'زمن تدريب الجندي الواحد:',
                          value:
                              '${_result!.secondsPerSoldier.toStringAsFixed(3)} ثانية',
                          highlightColor: AppColors.primaryBronze,
                          textMuted: textMuted,
                        ),
                        const Divider(height: 14),
                        _buildResultRow(
                          label: _isReverseMode
                              ? 'الهدف المحقق من الجنود:'
                              : 'إجمالي الجنود المتوقع تدريبهم:',
                          value:
                              CalculatorSettingsRepository.formatNumberWithUnit(
                                _result!.equivalentSoldiers,
                                _displaySettings.troopUnit,
                              ),
                          isHighlight: true,
                          textMuted: textMuted,
                        ),
                        const Divider(height: 14),
                        _buildResultRow(
                          label: 'القوة القتالية المكتسبة:',
                          value:
                              '+${CalculatorSettingsRepository.formatNumberWithUnit(_result!.combatPowerGained, _displaySettings.powerUnit)}',
                          highlightColor: AppColors.primaryBronze,
                          textMuted: textMuted,
                        ),
                        const Divider(height: 14),
                        Text(
                          'الموارد المطلوبة للتدريب:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _buildResourceChip(
                              'قمح',
                              _result!.requiredResources['wheat'] ?? 0,
                            ),
                            _buildResourceChip(
                              'خشب',
                              _result!.requiredResources['wood'] ?? 0,
                            ),
                            _buildResourceChip(
                              'حديد',
                              _result!.requiredResources['iron'] ?? 0,
                            ),
                            _buildResourceChip(
                              'فضة',
                              _result!.requiredResources['silver'] ?? 0,
                            ),
                            if ((_result!.requiredResources['crystal'] ?? 0) >
                                0)
                              _buildResourceChip(
                                'بلور',
                                _result!.requiredResources['crystal']!,
                              ),
                            if ((_result!.requiredResources['meteor'] ?? 0) > 0)
                              _buildResourceChip(
                                'نيزك',
                                _result!.requiredResources['meteor']!,
                              ),
                            if ((_result!.requiredResources['antidote'] ?? 0) >
                                0)
                              _buildResourceChip(
                                'ترياق',
                                _result!.requiredResources['antidote']!,
                              ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            key: const Key('save_record_btn'),
                            onPressed: _isSavingRecord
                                ? null
                                : _saveCurrentRecord,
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
                                : const Icon(
                                    Icons.bookmark_add_outlined,
                                    size: 19,
                                  ),
                            label: Text(
                              _isSavingRecord
                                  ? 'جارٍ الحفظ...'
                                  : 'حفظ النتيجة في السجل المحلي',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: const Key('commit_training_atomic_btn'),
                            onPressed: _isCommittingAtomic
                                ? null
                                : _commitTrainingAtomic,
                            icon: const Icon(Icons.verified_outlined, size: 18),
                            label: Text(
                              _isCommittingAtomic
                                  ? 'جارٍ الاعتماد الذري...'
                                  : 'اعتماد التدريب وخصم المخزون ذرياً',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                MultiTroopDistributionCard(
                  key: const Key('training_multi_troop_card'),
                  title: 'توزيع ساعات التدريب على أكثر من نوع جيش',
                  unitLabel: 'ساعة',
                  totalAvailable:
                      double.tryParse(_hoursController.text.trim()) ?? 0.0,
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatSoldiersUnit(int count) {
    return CalculatorSettingsRepository.formatNumberWithUnit(
      count,
      _displaySettings.troopUnit,
    );
  }

  String _formatCycleTimeDisplay(TrainingCalculationResult res) {
    switch (_displaySettings.timeUnit) {
      case TimeDisplayUnit.secondsOnly:
        return '${res.cycleSeconds} ثانية';
      case TimeDisplayUnit.hoursOnly:
        return '${res.cycleHours.toStringAsFixed(2)} س';
      case TimeDisplayUnit.detailedComponents:
        return '${res.cycleHours.toStringAsFixed(2)} س (${res.cycleSeconds} ثانية)';
    }
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );
  }

  Widget _buildNumberField({
    required TextEditingController controller,
    required String label,
    required String hint,
    IconData? icon,
    Key? key,
    required ValueChanged<String> onChanged,
  }) {
    return TextFormField(
      key: key,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: onChanged,
      style: AppTheme.numericStyle(context, fontSize: 14),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon != null ? Icon(icon, size: 18) : null,
        isDense: true,
        filled: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Widget _buildCompactResourceField({
    required String label,
    required TextEditingController controller,
    required int multiplier,
    required ValueChanged<int> onMultiplierChanged,
  }) {
    final parsed = DecimalInputParser.parse(controller.text) ?? 0.0;
    final effectiveTotal = parsed * multiplier;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceSubtle
            : AppColors.lightSurfaceSubtle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              DropdownButton<int>(
                value: multiplier,
                underline: const SizedBox(),
                isDense: true,
                iconSize: 16,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
                items: kResourceMultipliers.map((m) {
                  return DropdownMenuItem<int>(
                    value: m.multiplier,
                    child: Text(m.label.split(' ').first),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) onMultiplierChanged(val);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [SingleDecimalTextInputFormatter()],
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: Color(0xFF111827),
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            onChanged: (_) => _recalculate(),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
            ),
          ),
          if (effectiveTotal > 0) ...[
            const SizedBox(height: 4),
            Text(
              '= ${CalculatorSettingsRepository.formatNumberWithUnit(effectiveTotal.round(), _displaySettings.resourceUnit)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultRow({
    required String label,
    required String value,
    bool isHighlight = false,
    Color? highlightColor,
    required Color textMuted,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(label, style: TextStyle(fontSize: 13, color: textMuted)),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: isHighlight ? 16 : 14,
            fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
            color: highlightColor,
          ),
        ),
      ],
    );
  }

  Widget _buildResourceChip(String label, int value) {
    final formatted = CalculatorSettingsRepository.formatNumberWithUnit(
      value,
      _displaySettings.resourceUnit,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.secondaryNavy.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label: $formatted',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
    );
  }
}
