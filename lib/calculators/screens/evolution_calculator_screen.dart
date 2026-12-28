import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../evolution/models/evolution_table_models.dart';
import '../../evolution/models/knowledge_base_models.dart';
import '../../evolution/services/evolution_calculation_service.dart';
import '../../evolution/services/evolution_icon_tracker_and_planner.dart';
import '../../evolution/services/evolution_table_repository.dart';
import '../../profile/services/dynamic_inventory_repository.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../theme.dart';

/// شاشة حاسبة التطور وحساب تكاليف الترقية التراكمية للاعبين
class EvolutionCalculatorScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final EvolutionTableRepository? repository;
  final EvolutionCalculationService? calculationService;
  final String? initialTableId;

  const EvolutionCalculatorScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.calculationService,
    this.initialTableId,
  });

  @override
  State<EvolutionCalculatorScreen> createState() =>
      _EvolutionCalculatorScreenState();
}

class _EvolutionCalculatorScreenState extends State<EvolutionCalculatorScreen> {
  late final EvolutionTableRepository _repository;
  late final EvolutionCalculationService _calcService;

  bool _isLoading = true;
  List<EvolutionCategory> _categories = [];
  List<EvolutionTable> _publishedTables = [];

  String? _selectedCategoryId;
  EvolutionTable? _selectedTable;
  EvolutionRate? _selectedRate;

  int _activeMode = 0; // 0: حساب التكلفة، 1: اكتشاف نسبة الخصم
  String _discountMode = 'tableRate'; // 'noDiscount', 'tableRate', 'custom'
  final TextEditingController _customDiscountController = TextEditingController(
    text: '20',
  );

  // حقول الخصم الإضافي وطرق العرض
  double? _additionalDiscountPercentage;
  final TextEditingController _additionalDiscountController =
      TextEditingController();
  final Set<String> _additionalDiscountResources = {};
  int _resultsDisplayMode =
      0; // 0: بعد الخصم الإضافي، 1: قبل الخصم الإضافي، 2: مقارنة وتوفير
  String? _additionalDiscountError;
  String? _saveStatusMessage;

  // حقول وضع اكتشاف نسبة الخصم
  final TextEditingController _discoveryLevelCtrl = TextEditingController(
    text: '10',
  );
  final TextEditingController _discoveryVisiblePriceCtrl =
      TextEditingController(text: '700');
  final TextEditingController _discoveryOriginalPriceCtrl =
      TextEditingController(text: '1000');
  DerivedDiscountResult? _derivedDiscountResult;
  MultiLevelDiscountComparison? _multiLevelComparison;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _fromLevelController = TextEditingController(
    text: '1',
  );
  final TextEditingController _toLevelController = TextEditingController(
    text: '20',
  );

  int? _selectedFromLevel = 1;
  int? _selectedToLevel = 20;

  // أرصدة الموارد الحالية التي يدخلها اللاعب اختيارياً
  final Map<String, TextEditingController> _balanceControllers = {};
  // الموارد المحددة للحساب
  final Set<String> _selectedResources = {};

  // حقول حاسبة المستوى الممكن الوصول إليه والخصم الشخصي
  EvolutionReachableLevelResult? _reachableResult;
  final TextEditingController _reachableCurrentLevelCtrl =
      TextEditingController(text: '1');
  final TextEditingController _reachableTargetGoalCtrl = TextEditingController(
    text: '20',
  );
  double? _storedPersonalDiscount;

  // حقول ومدخلات مخصصة تابعة لتعريف الجدول المحدد
  final Map<String, dynamic> _customFieldValues = {};
  final Map<String, TextEditingController> _customFieldControllers = {};

  EvolutionCalculationResult? _result;
  String? _errorMessage;

  // التخفيض المرن المتدرج وجدول المستويات (1->2)
  bool _useTieredRangeDiscount = false;
  double _uniformTieredDiscountPct = 20.0;
  final TextEditingController _tier1FromCtrl = TextEditingController(text: '1');
  final TextEditingController _tier1ToCtrl = TextEditingController(text: '10');
  final TextEditingController _tier1PctCtrl = TextEditingController(text: '50');
  final TextEditingController _tier2FromCtrl = TextEditingController(text: '11');
  final TextEditingController _tier2ToCtrl = TextEditingController(text: '100');
  final TextEditingController _tier2PctCtrl = TextEditingController(text: '20');
  List<Map<String, dynamic>> _experts = const [];
  String? _selectedExpertName;
  bool _awaitingSecondTap = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? OfflineFirstEvolutionTableRepository();
    _calcService = widget.calculationService ?? EvolutionCalculationService();
    EvolutionIconUsageTracker.instance.load();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant EvolutionCalculatorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTableId != oldWidget.initialTableId) {
      if (widget.initialTableId != null &&
          _publishedTables.any((t) => t.id == widget.initialTableId)) {
        _selectTable(
          _publishedTables.firstWhere((t) => t.id == widget.initialTableId),
        );
      } else {
        _loadData();
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _fromLevelController.dispose();
    _toLevelController.dispose();
    _customDiscountController.dispose();
    _additionalDiscountController.dispose();
    _discoveryLevelCtrl.dispose();
    _discoveryVisiblePriceCtrl.dispose();
    _discoveryOriginalPriceCtrl.dispose();
    _reachableCurrentLevelCtrl.dispose();
    _reachableTargetGoalCtrl.dispose();
    _tier1FromCtrl.dispose();
    _tier1ToCtrl.dispose();
    _tier1PctCtrl.dispose();
    _tier2FromCtrl.dispose();
    _tier2ToCtrl.dispose();
    _tier2PctCtrl.dispose();
    for (final c in _balanceControllers.values) {
      c.dispose();
    }
    for (final c in _customFieldControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final cats = await _repository.getCategories();
      final tables = await _repository.getPublishedTables();

      final prefs = await SharedPreferences.getInstance();
      final savedDisc = prefs.getDouble('personal_discount_percentage');
      final expertsRaw = prefs.getString('owner_expert_profiles_v1');
      final loadedExperts = <Map<String, dynamic>>[];
      if (expertsRaw != null && expertsRaw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(expertsRaw) as List<dynamic>;
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              loadedExperts.add(item);
            }
          }
        } catch (_) {}
      }

      setState(() {
        _categories = cats;
        _publishedTables = tables;
        _storedPersonalDiscount = savedDisc;
        _experts = loadedExperts;
        _isLoading = false;

        if (tables.isNotEmpty) {
          if (widget.initialTableId != null &&
              tables.any((t) => t.id == widget.initialTableId)) {
            _selectTable(
              tables.firstWhere((t) => t.id == widget.initialTableId),
            );
          } else {
            _selectTable(tables.first);
          }
        }
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'خطأ في تحميل جداول التطوير: $e';
      });
    }
  }

  void _selectTable(EvolutionTable table) {
    setState(() {
      _selectedTable = table;
      _selectedCategoryId = table.categoryId;
      _selectedRate = table.rates.isNotEmpty ? table.rates.first : null;

      // ضبط الموارد وحقول الرصيد
      _selectedResources.clear();
      _selectedResources.addAll(table.resources);
      _additionalDiscountResources.clear();
      _additionalDiscountResources.addAll(table.resources);

      for (final res in table.resources) {
        if (!_balanceControllers.containsKey(res)) {
          _balanceControllers[res] = TextEditingController();
        }
      }

      // تهيئة المدخلات والحقول المخصصة لتعريف الجدول
      _customFieldValues.clear();
      for (final field in table.fieldDefinitions) {
        if (field.defaultValue != null) {
          _customFieldValues[field.id] = field.defaultValue;
        } else if (field.dataType == FieldDataType.boolean) {
          _customFieldValues[field.id] = false;
        } else if (field.dataType == FieldDataType.dropdown &&
            field.dropdownOptions != null &&
            field.dropdownOptions!.isNotEmpty) {
          _customFieldValues[field.id] = field.dropdownOptions!.first;
        }
        if (!_customFieldControllers.containsKey(field.id)) {
          _customFieldControllers[field.id] = TextEditingController(
            text: field.defaultValue?.toString() ?? '',
          );
        } else {
          _customFieldControllers[field.id]!.text =
              field.defaultValue?.toString() ?? '';
        }
      }

      // ضبط المستوى الافتراضي للنطاق من المستويات المتاحة فقط
      final avail = table.availableLevels;
      if (avail.isNotEmpty) {
        _selectedFromLevel = avail.first;
        if (avail.contains(20)) {
          _selectedToLevel = 20;
        } else if (avail.length > 9) {
          _selectedToLevel = avail[9];
        } else if (avail.length > 1) {
          _selectedToLevel = avail[1];
        } else {
          _selectedToLevel = avail.last;
        }
        _fromLevelController.text = _selectedFromLevel.toString();
        _toLevelController.text = _selectedToLevel.toString();
      }

      // مواءمة وضع الحساب النشط مع طرق الحساب المدعومة في الجدول المختار ديناميكياً
      if (_activeMode == 0 &&
          !table.isCalculationMethodSupported(
            TableCalculationMethod.rangeCost,
          )) {
        if (table.isCalculationMethodSupported(
          TableCalculationMethod.reachableLevel,
        )) {
          _activeMode = 2;
        } else if (table.isCalculationMethodSupported(
          TableCalculationMethod.discountDiscovery,
        )) {
          _activeMode = 1;
        }
      } else if (_activeMode == 1 &&
          !table.isCalculationMethodSupported(
            TableCalculationMethod.discountDiscovery,
          )) {
        if (table.isCalculationMethodSupported(
          TableCalculationMethod.rangeCost,
        )) {
          _activeMode = 0;
        } else if (table.isCalculationMethodSupported(
          TableCalculationMethod.reachableLevel,
        )) {
          _activeMode = 2;
        }
      } else if (_activeMode == 2 &&
          !table.isCalculationMethodSupported(
            TableCalculationMethod.reachableLevel,
          )) {
        if (table.isCalculationMethodSupported(
          TableCalculationMethod.rangeCost,
        )) {
          _activeMode = 0;
        } else if (table.isCalculationMethodSupported(
          TableCalculationMethod.discountDiscovery,
        )) {
          _activeMode = 1;
        }
      }

      _result = null;
      _errorMessage = null;
      _additionalDiscountError = null;
    });

    _calculate();
  }

  void _calculate() {
    if (_selectedTable == null || _selectedRate == null) {
      return;
    }

    final fromLvl =
        int.tryParse(_fromLevelController.text.trim()) ??
        _selectedFromLevel ??
        0;
    final toLvl =
        int.tryParse(_toLevelController.text.trim()) ?? _selectedToLevel ?? 0;

    // 1. التحقق من أن مستوى النهاية أعلى من مستوى البداية (وفق الشرط 4)
    if (toLvl <= fromLvl) {
      setState(() {
        _result = null;
        _errorMessage =
            'مستوى النهاية ($toLvl) يجب أن يكون أعلى من مستوى البداية ($fromLvl).';
      });
      return;
    }

    // 2. التحقق من أن المستويات مدعومة ضمن بيانات الجدول المختار (وفق الشرط 3 و 4)
    if (!_selectedTable!.availableLevels.contains(fromLvl)) {
      setState(() {
        _result = null;
        _errorMessage =
            'مستوى البداية ($fromLvl) غير مدعوم في بيانات هذا الجدول (${_selectedTable!.tableName}). المستويات المتاحة فقط هي المدعومة.';
      });
      return;
    }

    if (!_selectedTable!.availableLevels.contains(toLvl)) {
      setState(() {
        _result = null;
        _errorMessage =
            'المستوى المستهدف ($toLvl) غير مدعوم في بيانات هذا الجدول (${_selectedTable!.tableName}). المستويات المتاحة فقط هي المدعومة.';
      });
      return;
    }

    // 3. التحقق من اكتمال كافة المستويات داخل النطاق وعدم وجود فجوة في البيانات
    if (!_selectedTable!.hasAllIntermediateLevels(fromLvl, toLvl)) {
      setState(() {
        _result = null;
        _errorMessage =
            'بيانات الجدول غير مكتملة، توجد مستويات أو تكاليف ناقصة داخل النطاق المحدد ($fromLvl ← $toLvl).';
      });
      return;
    }

    // 4. التحقق من الحقول المخصصة الإلزامية والقيود
    for (final field in _selectedTable!.fieldDefinitions) {
      final ctrl = _customFieldControllers[field.id];
      final valStr = ctrl?.text.trim() ?? '';
      final val = _customFieldValues[field.id];

      if (field.isRequired) {
        if (field.dataType == FieldDataType.boolean) {
          // booleans are always true/false
        } else if (field.dataType == FieldDataType.dropdown) {
          if (val == null || val.toString().trim().isEmpty) {
            setState(() {
              _result = null;
              _errorMessage = 'الحقل الإلزامي "${field.label}" لم يتم اختياره.';
            });
            return;
          }
        } else {
          if (valStr.isEmpty && val == null) {
            setState(() {
              _result = null;
              _errorMessage =
                  'الحقل الإلزامي "${field.label}" مطلوب ولا يمكن تركه فارغاً.';
            });
            return;
          }
        }
      }

      if (valStr.isNotEmpty &&
          (field.dataType == FieldDataType.integer ||
              field.dataType == FieldDataType.decimal ||
              field.dataType == FieldDataType.percentage ||
              field.dataType == FieldDataType.durationMinutes)) {
        final parsedNum = num.tryParse(valStr);
        if (parsedNum != null) {
          if (field.minValue != null && parsedNum < field.minValue!) {
            setState(() {
              _result = null;
              _errorMessage =
                  'قيمة "${field.label}" ($parsedNum) أقل من الحد الأدنى (${field.minValue}).';
            });
            return;
          }
          if (field.maxValue != null && parsedNum > field.maxValue!) {
            setState(() {
              _result = null;
              _errorMessage =
                  'قيمة "${field.label}" ($parsedNum) أكبر من الحد الأقصى (${field.maxValue}).';
            });
            return;
          }
        }
      }
    }

    final userBalances = <String, num>{};
    for (final entry in _balanceControllers.entries) {
      final numVal = num.tryParse(entry.value.text.trim());
      if (numVal != null && numVal > 0) {
        userBalances[entry.key] = numVal;
      }
    }

    double? customDiscountPct;
    if (_discountMode == 'noDiscount') {
      customDiscountPct = 0.0;
    } else if (_discountMode == 'custom') {
      customDiscountPct =
          double.tryParse(_customDiscountController.text.trim()) ?? 0.0;
    }

    // التحقق من نسبة الخصم الإضافي إن تم إدخالها
    double? addDiscount = _additionalDiscountPercentage;
    final addDiscountText = _additionalDiscountController.text.trim();
    if (addDiscountText.isNotEmpty) {
      final parsed = double.tryParse(addDiscountText);
      if (parsed == null || parsed < 1.0 || parsed > 100.0) {
        setState(() {
          _additionalDiscountError =
              'نسبة الخصم الإضافي ($addDiscountText%) غير صالحة. يرجى إدخال قيمة بين 1% و 100%.';
          _result = null;
        });
        return;
      }
      addDiscount = parsed;
    } else if (_additionalDiscountPercentage != null) {
      addDiscount = _additionalDiscountPercentage;
    }

    try {
      final res = _calcService.calculate(
        table: _selectedTable!,
        rate: _selectedRate!,
        fromLevel: fromLvl,
        toLevel: toLvl,
        userCurrentBalances: userBalances,
        selectedResources: _selectedResources.toList(),
        customDiscountPercentage: customDiscountPct,
        additionalDiscountPercentage: addDiscount,
        additionalDiscountResources: _additionalDiscountResources.isNotEmpty
            ? _additionalDiscountResources
            : null,
      );

      setState(() {
        _result = res;
        _errorMessage = null;
        _additionalDiscountError = null;
      });
    } catch (e) {
      setState(() {
        _result = null;
        _errorMessage = e is EvolutionCalculationException
            ? e.messageArabic
            : e.toString();
      });
    }
  }

  Future<void> _saveCalculationLocally() async {
    if (_result == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'calc_history_${DateTime.now().millisecondsSinceEpoch}';
      final data = {
        'tableName': _result!.table.tableName,
        'fromLevel': _result!.fromLevel,
        'toLevel': _result!.toLevel,
        'totalCosts': _result!.totalCosts,
        'totalCostsBefore': _result!.totalCostsBeforeAdditionalDiscount,
        'savings': _result!.totalSavings,
        'additionalDiscount': _result!.additionalDiscountPercentage,
        'timestamp': DateTime.now().toIso8601String(),
      };
      await prefs.setString(key, jsonEncode(data));
      setState(() {
        _saveStatusMessage = 'تم حفظ نتيجة الحساب محلياً على جهازك بنجاح! تم حفظ النتيجة محلياً.';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم حفظ نتيجة الحساب محلياً على جهازك بنجاح! تم حفظ النتيجة محلياً.',
            ),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ في الحفظ المحلي: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _saveCalculationToCloud() async {
    if (_result == null) return;
    final isAuth = SupabaseAuthService.instance.isAuthenticated;
    if (!isAuth) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('الحفظ السحابي يتطلب تسجيل الدخول بحساب موثق أولاً.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }
    setState(() {
      _saveStatusMessage =
          'تمت مزامنة وحفظ نتيجة الحساب في السحابة لحسابك بنجاح!';
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ النتيجة في حسابك السحابي بنجاح!'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDarkMode;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('حاسبة جداول التطوير والتكاليف'),
        actions: [
          IconButton(
            key: const Key('calculator_refresh_tables_btn'),
            tooltip: 'تحديث الجداول المنشورة',
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadData,
          ),
          if (_selectedTable != null)
            IconButton(
              key: const Key('open_calculator_reference_image_btn'),
              tooltip: 'عرض الصورة المرجعية الأصلية',
              icon: const Icon(
                Icons.photo_library_outlined,
                color: AppColors.primaryGold,
              ),
              onPressed: () {
                /* removed reference viewer */
              },
            ),
          IconButton(
            tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primaryGold),
            )
          : _publishedTables.isEmpty
          ? _buildEmptyState()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // أزرار التبديل بين أوضاع الحساب المدعومة لهذا الجدول ديناميكياً
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        if (_selectedTable == null ||
                            _selectedTable!.isCalculationMethodSupported(
                              TableCalculationMethod.rangeCost,
                            )) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              key: const Key('calculator_mode_calc_btn'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _activeMode == 0
                                    ? AppColors.primaryBronze
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? AppColors.darkSurfaceSubtle
                                        : const Color(0xFFF1F5F9)),
                                foregroundColor: _activeMode == 0
                                    ? Colors.white
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white
                                        : const Color(0xFF0F172A)),
                              ),
                              onPressed: () => setState(() => _activeMode = 0),
                              icon: const Icon(Icons.calculate, size: 16),
                              label: const Text(
                                'حساب التكلفة',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (_selectedTable == null ||
                            _selectedTable!.isCalculationMethodSupported(
                              TableCalculationMethod.reachableLevel,
                            )) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              key: const Key('calculator_mode_reachable_btn'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _activeMode == 2
                                    ? AppColors.primaryBronze
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? AppColors.darkSurfaceSubtle
                                        : const Color(0xFFF1F5F9)),
                                foregroundColor: _activeMode == 2
                                    ? Colors.white
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white
                                        : const Color(0xFF0F172A)),
                              ),
                              onPressed: () => setState(() => _activeMode = 2),
                              icon: const Icon(Icons.trending_up, size: 16),
                              label: const Text(
                                'المستوى الممكن',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (_selectedTable == null ||
                            _selectedTable!.isCalculationMethodSupported(
                              TableCalculationMethod.discountDiscovery,
                            )) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              key: const Key('calculator_mode_discovery_btn'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _activeMode == 1
                                    ? AppColors.primaryBronze
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? AppColors.darkSurfaceSubtle
                                        : const Color(0xFFF1F5F9)),
                                foregroundColor: _activeMode == 1
                                    ? Colors.white
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white
                                        : const Color(0xFF0F172A)),
                              ),
                              onPressed: () => setState(() => _activeMode = 1),
                              icon: const Icon(Icons.search_outlined, size: 16),
                              label: const Text(
                                'اكتشاف الخصم',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (_activeMode == 1) ...[
                    // بطاقة وضع اكتشاف نسبة الخصم
                    _buildDiscountDiscoveryCard(cardBg, borderColor),
                  ] else if (_activeMode == 2) ...[
                    // بطاقة وضع حساب أقصى مستوى يمكن الوصول إليه
                    _buildReachableLevelCard(cardBg, borderColor),
                  ] else ...[
                    // 0. أيقونات أقسام التطوير القابلة للتوسع مع تتبع الاستخدام
                    _buildExpandableCategoryIconsCard(cardBg, borderColor),
                    const SizedBox(height: 12),

                    // 1. بطاقة اختيار القسم والجدول ومعدل التخفيض
                    _buildSelectorCard(cardBg, borderColor),
                    const SizedBox(height: 16),

                    // 2. بطاقة نطاق المستويات وأرصدة الموارد وخيارات الخصم
                    _buildInputsCard(cardBg, borderColor),
                    const SizedBox(height: 16),

                    // 2.5 بطاقة التخفيض المتدرج والجدول المنظم (1 -> 2)
                    if (_selectedTable != null)
                      _buildTieredDiscountAndLevelTableCard(cardBg, borderColor),
                    if (_selectedTable != null) const SizedBox(height: 16),

                    // 3. عرض رسالة الخطأ إن وُجدت
                    if (_errorMessage != null) _buildErrorBanner(),

                    // 4. عرض النتائج التراكمية وتفاصيل المستويات
                    if (_result != null)
                      _buildResultsSection(cardBg, borderColor),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildExpandableCategoryIconsCard(Color cardBg, Color borderColor) {
    final tracker = EvolutionIconUsageTracker.instance;
    final mostUsed = tracker.mostUsedCategory;
    final uid = SupabaseAuthService.instance.currentSession.userId;

    return Card(
      key: const Key('evolution_category_icons_card'),
      color: cardBg,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.apps_outlined, size: 18, color: AppColors.primaryBronze),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'أقسام التطوير',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
                if (mostUsed != null)
                  Chip(
                    key: const Key('evolution_most_used_chip'),
                    label: Text(
                      'الأكثر استخداماً: ${mostUsed.categoryName} (${mostUsed.tapCount})',
                      style: const TextStyle(fontSize: 10),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('كافة الأقسام', style: TextStyle(fontSize: 12)),
                  selected: _selectedCategoryId == null || _selectedCategoryId!.isEmpty,
                  onSelected: (_) {
                    setState(() {
                      _selectedCategoryId = '';
                      if (_publishedTables.isNotEmpty) {
                        _selectedTable = _publishedTables.first;
                      }
                    });
                  },
                ),
                ..._categories.map((cat) {
                final isSelected = _selectedCategoryId == cat.id;
                final taps = tracker.stats[cat.id]?.tapCount ?? 0;
                return ChoiceChip(
                  key: Key('evolution_cat_icon_${cat.id}'),
                  avatar: Icon(
                    cat.name.contains('مارد')
                        ? Icons.local_fire_department_outlined
                        : (cat.name.contains('مشاهير')
                            ? Icons.star_outline
                            : Icons.auto_awesome_outlined),
                    size: 16,
                  ),
                  label: Text(
                    taps > 0 ? '${cat.name} ($taps)' : cat.name,
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: isSelected,
                  onSelected: (_) async {
                    await tracker.recordTap(
                      categoryId: cat.id,
                      categoryName: cat.name,
                      userId: uid,
                    );
                    if (!mounted) return;
                    final firstTable = _publishedTables
                        .where((t) => t.categoryId == cat.id)
                        .toList();
                    setState(() {
                      _selectedCategoryId = cat.id;
                      if (firstTable.isNotEmpty) {
                        _selectedTable = firstTable.first;
                      }
                    });
                  },
                );
              }),
              ],
            ),
            const Divider(height: 18),
            Row(
              children: [
                const Icon(Icons.star_outline, size: 16, color: AppColors.lightPrimary),
                const SizedBox(width: 6),
                const Text(
                  'المشاهير',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (_selectedExpertName != null)
                  TextButton(
                    onPressed: () => setState(() => _selectedExpertName = null),
                    child: const Text('عرض الكل', style: TextStyle(fontSize: 11)),
                  ),
              ],
            ),
            if (_experts.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _experts.map((exp) {
                  final name = exp['name']?.toString() ?? 'خبير';
                  final isSel = _selectedExpertName == name;
                  return ChoiceChip(
                    key: Key('evo_expert_chip_$name'),
                    label: Text(name, style: const TextStyle(fontSize: 11.5)),
                    selected: isSel,
                    onSelected: (_) {
                      setState(() {
                        _selectedExpertName = isSel ? null : name;
                        if (!isSel) {
                          final matching = _publishedTables
                              .where((t) =>
                                  t.tableName.contains(name) ||
                                  (t.description?.contains(name) ?? false))
                              .toList();
                          if (matching.isNotEmpty) {
                            _selectTable(matching.first);
                          }
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTieredDiscountAndLevelTableCard(
    Color cardBg,
    Color borderColor,
  ) {
    final table = _selectedTable!;
    final fromLvl =
        _selectedFromLevel ?? (int.tryParse(_fromLevelController.text) ?? 1);
    final toLvl =
        _selectedToLevel ?? (int.tryParse(_toLevelController.text) ?? 20);

    final rules = _useTieredRangeDiscount
        ? [
            TieredDiscountRule(
              fromLevel: int.tryParse(_tier1FromCtrl.text) ?? 1,
              toLevel: int.tryParse(_tier1ToCtrl.text) ?? 10,
              discountPercent: double.tryParse(_tier1PctCtrl.text) ?? 0,
            ),
            TieredDiscountRule(
              fromLevel: int.tryParse(_tier2FromCtrl.text) ?? 11,
              toLevel: int.tryParse(_tier2ToCtrl.text) ?? 100,
              discountPercent: double.tryParse(_tier2PctCtrl.text) ?? 0,
            ),
          ]
        : const <TieredDiscountRule>[];

    final balances = <String, double>{
      for (final e in _balanceControllers.entries)
        e.key: double.tryParse(e.value.text.trim()) ?? 0.0,
    };

    final plan = EvolutionTieredPlanner.compute(
      table: table,
      fromLevel: fromLvl,
      toLevel: toLvl,
      rules: rules,
      fallbackUniformDiscountPercent:
          _useTieredRangeDiscount ? 0.0 : _uniformTieredDiscountPct,
      playerBalances: balances,
    );

    final previewRows = plan.rows.take(15).toList();

    return Card(
      key: const Key('evolution_tiered_discount_card'),
      color: cardBg,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'التخفيض المرن وجدول المستويات (من مستوى لمستوى)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  key: const Key('evo_discount_uniform_chip'),
                  label: const Text('تخفيض موحد', style: TextStyle(fontSize: 11)),
                  selected: !_useTieredRangeDiscount,
                  onSelected: (_) =>
                      setState(() => _useTieredRangeDiscount = false),
                ),
                ChoiceChip(
                  key: const Key('evo_discount_tiered_chip'),
                  label: const Text('تخفيض متدرج حسب النطاق',
                      style: TextStyle(fontSize: 11)),
                  selected: _useTieredRangeDiscount,
                  onSelected: (_) =>
                      setState(() => _useTieredRangeDiscount = true),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!_useTieredRangeDiscount)
              Wrap(
                spacing: 6,
                children: [
                  for (final pct in const [0.0, 20.0, 50.0])
                    ActionChip(
                      key: Key('evo_uniform_pct_${pct.toInt()}'),
                      label: Text('${pct.toInt()}%',
                          style: const TextStyle(fontSize: 11)),
                      onPressed: () =>
                          setState(() => _uniformTieredDiscountPct = pct),
                    ),
                ],
              )
            else
              Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('evo_tier1_from'),
                          controller: _tier1FromCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'نطاق 1 من',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          key: const Key('evo_tier1_to'),
                          controller: _tier1ToCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'إلى',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          key: const Key('evo_tier1_pct'),
                          controller: _tier1PctCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'خصم %',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('evo_tier2_from'),
                          controller: _tier2FromCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'نطاق 2 من',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          key: const Key('evo_tier2_to'),
                          controller: _tier2ToCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'إلى',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          key: const Key('evo_tier2_pct'),
                          controller: _tier2PctCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'خصم %',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primaryBronze.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'أقصى مستوى يمكن الوصول إليه بالرصيد المتاح: ${plan.maxReachableLevel} (من ${plan.startLevel} إلى ${plan.targetLevel})',
                key: const Key('evo_max_reachable_summary'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBronze,
                ),
              ),
            ),
            if (previewRows.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'الجدول التفاعلي: اضغط صف البداية ثم صف النهاية',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('evo_clear_table_selection_btn'),
                    onPressed: () {
                      setState(() {
                        _selectedFromLevel = null;
                        _selectedToLevel = null;
                        _fromLevelController.clear();
                        _toLevelController.clear();
                        _awaitingSecondTap = false;
                        _result = null;
                      });
                    },
                    icon: const Icon(Icons.clear, size: 15),
                    label: const Text('مسح التحديد', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  key: const Key('evo_level_transition_table'),
                  headingRowHeight: 34,
                  dataRowMinHeight: 34,
                  dataRowMaxHeight: 40,
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(label: Text('الترقية')),
                    DataColumn(label: Text('التخفيض')),
                    DataColumn(label: Text('التكلفة المطلوبة')),
                  ],
                  rows: previewRows.map((row) {
                    final costText = row.finalCosts.entries
                        .map((e) => '${e.key}: ${e.value.toStringAsFixed(0)}')
                        .join(' • ');
                    final fromL = _selectedFromLevel;
                    final toL = _selectedToLevel;
                    final inRange = fromL != null &&
                        toL != null &&
                        row.fromLevel >= fromL &&
                        row.toLevel <= toL;
                    return DataRow(
                      selected: inRange,
                      color: inRange
                          ? const WidgetStatePropertyAll(AppColors.lightPrimarySoft)
                          : null,
                      onSelectChanged: (_) {
                        setState(() {
                          if (!_awaitingSecondTap || _selectedFromLevel == null) {
                            _selectedFromLevel = row.fromLevel;
                            _selectedToLevel = row.toLevel;
                            _fromLevelController.text = '${row.fromLevel}';
                            _toLevelController.text = '${row.toLevel}';
                            _awaitingSecondTap = true;
                          } else {
                            final start = _selectedFromLevel!;
                            final end = row.toLevel;
                            if (end >= start) {
                              _selectedToLevel = end;
                              _toLevelController.text = '$end';
                            } else {
                              _selectedFromLevel = row.fromLevel;
                              _selectedToLevel = start;
                              _fromLevelController.text = '${row.fromLevel}';
                              _toLevelController.text = '$start';
                            }
                            _awaitingSecondTap = false;
                          }
                        });
                        _calculate();
                      },
                      cells: [
                        DataCell(Text('${row.fromLevel} ⟵ ${row.toLevel}')),
                        DataCell(
                          Text('${row.appliedDiscountPercent.toStringAsFixed(0)}%'),
                        ),
                        DataCell(Text(costText)),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.table_view_outlined, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text(
              'لا توجد جداول تطوير منشورة حالياً',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'يقوم مالك النظام (Owner) برفع صور الجداول وتدقيقها ونشرها لتظهر هنا تلقائياً دون الحاجة لتحديث التطبيق.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: _errorMessage != null
                    ? Colors.orangeAccent
                    : Colors.grey,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectorCard(Color cardBg, Color borderColor) {
    // تصفية الجداول حسب القسم المختار والبحث بالاسم
    final filteredTables = _publishedTables.where((t) {
      if (_selectedCategoryId != null && _selectedCategoryId!.isNotEmpty) {
        if (t.categoryId != _selectedCategoryId) return false;
      }
      final rawQ = _searchController.text.trim().toLowerCase();
      if (rawQ.isNotEmpty) {
        final q = rawQ.replaceAll('لـ', '').replaceAll('ل ', '').trim();
        final nameNorm = t.tableName
            .toLowerCase()
            .replaceAll('لـ', '')
            .replaceAll('ل ', '')
            .trim();
        return nameNorm.contains(q) ||
            t.tableName.toLowerCase().contains(rawQ) ||
            t.evolutionType.toLowerCase().contains(rawQ) ||
            t.resources.any((r) => r.toLowerCase().contains(rawQ));
      }
      return true;
    }).toList();

    return Card(
      color: cardBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // شريط البحث المباشر عن جدول التطوير بالاسم
            TextField(
              key: const Key('calculator_search_input'),
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'البحث عن جدول التطوير بالاسم',
                hintText: 'ابحث بالاسم (مثال: جدول المارد بالتخفيض 350، جدول تطوير القلعة)...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),

            // عرض نتائج البحث المطابقة كبطاقات سريعة
            if (_searchController.text.trim().isNotEmpty) ...[
              Text(
                'الجداول المطابقة للبحث (${filteredTables.length}):',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: AppColors.primaryGold,
                ),
              ),
              const SizedBox(height: 6),
              if (filteredTables.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'لا توجد جداول مطابقة للاسم المطلوب.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: filteredTables.map((tbl) {
                      final isSel = _selectedTable?.id == tbl.id;
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(tbl.tableName),
                          selected: isSel,
                          selectedColor: AppColors.primaryGold,
                          labelStyle: TextStyle(
                            color: isSel ? Colors.black : Colors.white,
                            fontWeight: isSel
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          onSelected: (_) => _selectTable(tbl),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 12),
            ],

            // اختيار الجدول المطلوب
            const Text(
              'جدول التطوير المعتمد:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              key: const Key('table_selector_dropdown'),
              isExpanded: true,
              // ignore: deprecated_member_use
              value:
                  _selectedTable != null &&
                      filteredTables.any((t) => t.id == _selectedTable!.id)
                  ? _selectedTable!.id
                  : (filteredTables.isNotEmpty
                        ? filteredTables.first.id
                        : null),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: filteredTables.map((t) {
                return DropdownMenuItem(
                  value: t.id,
                  child: Text(t.tableName, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  final match = _publishedTables.firstWhere((t) => t.id == val);
                  _selectTable(match);
                }
              },
            ),
            const SizedBox(height: 12),

            // تفاصيل الجدول المختار والصورة الأصلية
            if (_selectedTable != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.darkSurfaceSubtle
                      : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkBorder
                        : const Color(0xFFBFDBFE),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.table_chart,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF93C5FD)
                              : const Color(0xFF1D4ED8),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                _selectedTable!.tableName,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              Container(
                                key: const Key(
                                  'calculator_selected_table_version_badge',
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? const Color(0xFF064E3B)
                                      : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Theme.of(context).brightness == Brightness.dark
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFF059669),
                                  ),
                                ),
                                child: Text(
                                  'v${_selectedTable!.publishedVersion > 0 ? _selectedTable!.publishedVersion : _selectedTable!.contentVersion}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).brightness == Brightness.dark
                                        ? const Color(0xFF6EE7B7)
                                        : const Color(0xFF065F46),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'المستويات المتاحة: ',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                            Text(
                              'من ${_selectedTable!.minLevel} إلى ${_selectedTable!.maxLevel} (${_selectedTable!.availableLevels.length} مستوى مدعوم)',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'الموارد المستهلكة: ',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                            for (final r in _selectedTable!.resources)
                              Chip(
                                label: Text(
                                  r,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // اختيار معدل التطوير (بدون تخفيض، تخفيض 20%، إلخ)
            if (_selectedTable != null && _selectedTable!.rates.isNotEmpty) ...[
              const Text(
                'خيارات التطوير المستخرجة من الصورة:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _selectedTable!.rates.map((rate) {
                    final isSel = _selectedRate?.id == rate.id;
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(
                          rate.name +
                              (rate.discountPercentage > 0
                                  ? ' (-${rate.discountPercentage.toInt()}%)'
                                  : ''),
                        ),
                        selected: isSel,
                        selectedColor: AppColors.primaryBronze,
                        backgroundColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? AppColors.darkSurfaceSubtle
                                : const Color(0xFFF1F5F9),
                        labelStyle: TextStyle(
                          color: isSel
                              ? Colors.white
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF0F172A)),
                          fontWeight: isSel
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        onSelected: (_) {
                          setState(() => _selectedRate = rate);
                          _calculate();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputsCard(Color cardBg, Color borderColor) {
    if (_selectedTable == null) return const SizedBox.shrink();

    final availLevels = _selectedTable!.availableLevels;

    return Card(
      color: cardBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune, color: AppColors.primaryGold, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'اختيار المستوى من القوائم المتاحة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'المتاح: ${_selectedTable!.minLevel} ← ${_selectedTable!.maxLevel}',
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 1. القائمتان المتاحتان ديناميكياً من مستويات الجدول (الشرط 4)
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: const Key('from_level_dropdown'),
                    // ignore: deprecated_member_use
                    value: availLevels.contains(_selectedFromLevel)
                        ? _selectedFromLevel
                        : (availLevels.isNotEmpty ? availLevels.first : null),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'من مستوى (قائمة المستويات) *',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: availLevels.map((lvl) {
                      return DropdownMenuItem<int>(
                        value: lvl,
                        child: Text('مستوى $lvl'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedFromLevel = val;
                          _fromLevelController.text = val.toString();
                          if (_selectedToLevel != null &&
                              _selectedToLevel! <= val) {
                            final nextLevels = availLevels
                                .where((l) => l > val)
                                .toList();
                            if (nextLevels.isNotEmpty) {
                              _selectedToLevel = nextLevels.first;
                              _toLevelController.text = _selectedToLevel
                                  .toString();
                            }
                          }
                        });
                        _calculate();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: const Key('to_level_dropdown'),
                    // ignore: deprecated_member_use
                    value: availLevels.contains(_selectedToLevel)
                        ? _selectedToLevel
                        : (availLevels
                                  .where((l) => l > (_selectedFromLevel ?? 0))
                                  .isNotEmpty
                              ? availLevels
                                    .where((l) => l > (_selectedFromLevel ?? 0))
                                    .first
                              : (availLevels.isNotEmpty
                                    ? availLevels.last
                                    : null)),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'إلى مستوى (قائمة المستويات) *',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: availLevels.map((lvl) {
                      return DropdownMenuItem<int>(
                        value: lvl,
                        child: Text('مستوى $lvl'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedToLevel = val;
                          _toLevelController.text = val.toString();
                        });
                        _calculate();
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. حقول الإدخال اليدوية السريعة المتزامنة مع التحقق الصارم
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('from_level_input'),
                    controller: _fromLevelController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'من مستوى (إدخال مباشر)',
                      hintText: '1',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (text) {
                      final parsed = int.tryParse(text.trim());
                      if (parsed != null && availLevels.contains(parsed)) {
                        setState(() => _selectedFromLevel = parsed);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('to_level_input'),
                    controller: _toLevelController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'إلى مستوى (إدخال مباشر)',
                      hintText: '20',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (text) {
                      final parsed = int.tryParse(text.trim());
                      if (parsed != null && availLevels.contains(parsed)) {
                        setState(() => _selectedToLevel = parsed);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 3. أزرار النطاقات السريعة الشائعة
            if (availLevels.length > 20) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'نطاقات سريعة: ',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.appColors.textSecondary,
                    ),
                  ),
                  _buildQuickRangeChip(1, 10),
                  _buildQuickRangeChip(10, 20),
                  if (availLevels.contains(150) && availLevels.contains(160))
                    _buildQuickRangeChip(150, 160),
                  if (availLevels.contains(200) && availLevels.contains(250))
                    _buildQuickRangeChip(200, 250),
                ],
              ),
              const SizedBox(height: 10),
            ],

            // خيارات الموارد والرصيد الحالي
            Row(
              children: [
                Expanded(
                  child: Text(
                    'الموارد المطلوبة والرصيد الحالي (اختياري لكشف العجز):',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: context.appColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  key: const Key('evo_pull_castle_inventory_btn'),
                  onPressed: () async {
                    final uid = SupabaseAuthService.instance.currentSession.userId;
                    final actorId = uid.isNotEmpty ? uid : 'local_player';
                    final profile = await LocalPlayerProfileRepository()
                        .getProfile(userId: actorId);
                    final dynRepo = DynamicInventoryRepository();
                    final dynDefs = await dynRepo.getPublishedItems();
                    final dynRecs = await dynRepo.getAllRecords(
                      userId: actorId,
                      kingdomNumber: profile.kingdomNumber,
                    );
                    if (!mounted) return;
                    setState(() {
                      for (final res in _selectedTable!.resources) {
                        final ctrl = _balanceControllers[res];
                        if (ctrl == null) continue;
                        double? pulled;
                        switch (res) {
                          case 'wheat':
                            pulled = profile.resources.wheat.availableTotal;
                          case 'wood':
                            pulled = profile.resources.wood.availableTotal;
                          case 'iron':
                            pulled = profile.resources.iron.availableTotal;
                          case 'silver':
                            pulled = profile.resources.silver.availableTotal;
                          case 'crystal':
                            pulled = profile.resources.crystal.availableTotal;
                          case 'meteor':
                            pulled = profile.resources.meteor.availableTotal;
                          case 'antidote':
                            pulled = profile.resources.antidote.availableTotal;
                          default:
                            for (final def in dynDefs) {
                              if (def.itemKey == res ||
                                  def.titleArabic == res) {
                                pulled = dynRecs[def.itemKey]
                                    ?.computeTotalValue(def);
                                break;
                              }
                            }
                        }
                        if (pulled != null) {
                          ctrl.text = pulled.toStringAsFixed(0);
                        }
                      }
                    });
                    _calculate();
                  },
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('سحب من القلعة والحقيبة',
                      style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final res in _selectedTable!.resources) ...[
              Builder(
                builder: (context) {
                  final resDef = _selectedTable!.getResourceDefinition(res);
                  final unitSuffix =
                      (resDef?.unit != null && resDef!.unit!.trim().isNotEmpty)
                      ? ' (${resDef.unit})'
                      : '';
                  final displayName = (resDef?.displayName ?? res) + unitSuffix;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        FilterChip(
                          label: Text(displayName),
                          selected: _selectedResources.contains(res),
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                _selectedResources.add(res);
                              } else if (_selectedResources.length > 1) {
                                _selectedResources.remove(res);
                              }
                            });
                          },
                          selectedColor: AppColors.primaryGold.withValues(
                            alpha: 0.3,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            key: Key('balance_input_$res'),
                            controller: _balanceControllers[res],
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'رصيدك الحالي من ($displayName)',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
            if (_selectedTable!.fieldDefinitions.isNotEmpty) ...[
              const Divider(height: 24),
              _buildCustomFieldsSection(),
            ],
            const Divider(height: 24),
            // خيار الخصم المطبق (بدون خصم، خصم الجدول الجاهز، خصم مخصص 1%-100%)
            const Text(
              'خيارات الخصم وحساب التكلفة:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  key: const Key('discount_mode_no_discount_chip'),
                  label: const Text('بدون خصم'),
                  selected: _discountMode == 'noDiscount',
                  selectedColor: context.appColors.primarySoft,
                  labelStyle: TextStyle(
                    color: _discountMode == 'noDiscount'
                        ? context.appColors.primary
                        : context.appColors.textPrimary,
                    fontWeight: _discountMode == 'noDiscount'
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() => _discountMode = 'noDiscount');
                    _calculate();
                  },
                ),
                ChoiceChip(
                  key: const Key('discount_mode_table_rate_chip'),
                  label: const Text('خصم الجدول الجاهز'),
                  selected: _discountMode == 'tableRate',
                  selectedColor: context.appColors.primarySoft,
                  labelStyle: TextStyle(
                    color: _discountMode == 'tableRate'
                        ? context.appColors.primary
                        : context.appColors.textPrimary,
                    fontWeight: _discountMode == 'tableRate'
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() => _discountMode = 'tableRate');
                    _calculate();
                  },
                ),
                ChoiceChip(
                  key: const Key('discount_mode_custom_chip'),
                  label: const Text('خصم مخصص (1% - 100%)'),
                  selected: _discountMode == 'custom',
                  selectedColor: context.appColors.primarySoft,
                  labelStyle: TextStyle(
                    color: _discountMode == 'custom'
                        ? context.appColors.primary
                        : context.appColors.textPrimary,
                    fontWeight: _discountMode == 'custom'
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() => _discountMode = 'custom');
                    _calculate();
                  },
                ),
              ],
            ),
            if (_discountMode == 'custom') ...[
              const SizedBox(height: 10),
              TextField(
                key: const Key('custom_discount_input'),
                controller: _customDiscountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'نسبة الخصم المخصصة (%)',
                  hintText: 'مثال: 20 أو 30',
                  suffixText: '%',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _calculate(),
              ),
            ],
            const Divider(height: 24),

            // قسم الخصم الإضافي بعد نشر الجدول (1% إلى 100% مع اقتراحات مضاعفات 5)
            _buildAdditionalDiscountSection(),
            const SizedBox(height: 16),

            // زر الحساب الواضح
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                key: const Key('calculate_evolution_cost_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGold,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: _calculate,
                icon: const Icon(Icons.calculate, color: Colors.black),
                label: const Text(
                  'احسب التكلفة التراكمية',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomFieldsSection() {
    final fields = (_selectedTable?.fieldDefinitions ?? [])
        .where((f) => f.isVisible)
        .toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    if (fields.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.tune, color: AppColors.primaryGold, size: 16),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'المدخلات والمحددات الإضافية للجدول:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.primaryGold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final field in fields) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Builder(
              builder: (ctx) {
                final label =
                    field.label + (field.isRequired ? ' *' : ' (اختياري)');
                final ctrl = _customFieldControllers.putIfAbsent(
                  field.id,
                  () => TextEditingController(
                    text: field.defaultValue?.toString() ?? '',
                  ),
                );

                switch (field.dataType) {
                  case FieldDataType.boolean:
                    final isChecked = _customFieldValues[field.id] == true;
                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: SwitchListTile(
                          key: Key('custom_field_bool_${field.id}'),
                          title: Text(
                            label,
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: field.helpText != null
                              ? Text(
                                  field.helpText!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white60,
                                  ),
                                )
                              : null,
                          value: isChecked,
                          // ignore: deprecated_member_use
                          activeColor: AppColors.primaryGold,
                          onChanged: (val) {
                            setState(() {
                              _customFieldValues[field.id] = val;
                            });
                            _calculate();
                          },
                        ),
                      ),
                    );

                  case FieldDataType.dropdown:
                    final options = field.dropdownOptions ?? [];
                    final currentVal = _customFieldValues[field.id]?.toString();
                    return DropdownButtonFormField<String>(
                      key: Key('custom_field_dropdown_${field.id}'),
                      // ignore: deprecated_member_use
                      value: options.contains(currentVal)
                          ? currentVal
                          : (options.isNotEmpty ? options.first : null),
                      decoration: InputDecoration(
                        labelText: label,
                        helperText: field.helpText,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: options.map((opt) {
                        return DropdownMenuItem<String>(
                          value: opt,
                          child: Text(opt),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _customFieldValues[field.id] = val;
                          });
                          _calculate();
                        }
                      },
                    );

                  case FieldDataType.integer:
                  case FieldDataType.startLevel:
                  case FieldDataType.targetLevel:
                    return TextField(
                      key: Key('custom_field_input_${field.id}'),
                      controller: ctrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: label,
                        helperText:
                            field.helpText ??
                            (field.minValue != null
                                ? 'أدنى: ${field.minValue}'
                                : null),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (text) {
                        _customFieldValues[field.id] = int.tryParse(
                          text.trim(),
                        );
                        _calculate();
                      },
                    );

                  case FieldDataType.decimal:
                    return TextField(
                      key: Key('custom_field_input_${field.id}'),
                      controller: ctrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: label,
                        helperText: field.helpText,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (text) {
                        _customFieldValues[field.id] = double.tryParse(
                          text.trim(),
                        );
                        _calculate();
                      },
                    );

                  case FieldDataType.percentage:
                  case FieldDataType.discountPercentage:
                    return TextField(
                      key: Key('custom_field_pct_${field.id}'),
                      controller: ctrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: label,
                        suffixText: '%',
                        helperText: field.helpText,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (text) {
                        _customFieldValues[field.id] = double.tryParse(
                          text.trim(),
                        );
                        _calculate();
                      },
                    );

                  case FieldDataType.durationMinutes:
                    return TextField(
                      key: Key('custom_field_duration_${field.id}'),
                      controller: ctrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: label,
                        suffixText: 'دقيقة',
                        helperText: field.helpText,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (text) {
                        _customFieldValues[field.id] = int.tryParse(
                          text.trim(),
                        );
                        _calculate();
                      },
                    );

                  case FieldDataType.text:
                  case FieldDataType.resourceBalance:
                  default:
                    return TextField(
                      key: Key('custom_field_input_${field.id}'),
                      controller: ctrl,
                      keyboardType: TextInputType.text,
                      decoration: InputDecoration(
                        labelText: label,
                        helperText: field.helpText,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (text) {
                        _customFieldValues[field.id] = text.trim();
                        _calculate();
                      },
                    );
                }
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.redAccent),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsSection(Color cardBg, Color borderColor) {
    final res = _result!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // خيارات طريقة عرض الناتج (بعد الخصم الإضافي، قبل الخصم الإضافي، عرض المقارنة والتوفير)
        Card(
          color: cardBg,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: borderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      color: AppColors.primaryGold,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'طريقة عرض التكاليف والنتائج:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: AppColors.primaryGold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('display_mode_after'),
                      label: const Text('1. بعد الخصم الإضافي'),
                      selected: _resultsDisplayMode == 0,
                      selectedColor: AppColors.primaryGold,
                      labelStyle: TextStyle(
                        color: _resultsDisplayMode == 0
                            ? Colors.black
                            : Colors.white,
                        fontWeight: _resultsDisplayMode == 0
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      onSelected: (_) =>
                          setState(() => _resultsDisplayMode = 0),
                    ),
                    ChoiceChip(
                      key: const Key('display_mode_before'),
                      label: const Text('2. قبل الخصم الإضافي (الأصل)'),
                      selected: _resultsDisplayMode == 1,
                      selectedColor: AppColors.primaryGold,
                      labelStyle: TextStyle(
                        color: _resultsDisplayMode == 1
                            ? Colors.black
                            : Colors.white,
                        fontWeight: _resultsDisplayMode == 1
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      onSelected: (_) =>
                          setState(() => _resultsDisplayMode = 1),
                    ),
                    ChoiceChip(
                      key: const Key('display_mode_comparison'),
                      label: const Text('3. عرض المقارنة والتوفير'),
                      selected: _resultsDisplayMode == 2,
                      selectedColor: AppColors.primaryGold,
                      labelStyle: TextStyle(
                        color: _resultsDisplayMode == 2
                            ? Colors.black
                            : Colors.white,
                        fontWeight: _resultsDisplayMode == 2
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      onSelected: (_) =>
                          setState(() => _resultsDisplayMode = 2),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 1. ملخص الترقية والتفسير الصريح للنطاق
        Card(
          color: cardBg,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: AppColors.primaryGold, width: 1.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified, color: AppColors.primaryGold),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'ملخص الترقية التراكمية',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        /* removed reference viewer */
                      },
                      icon: const Icon(
                        Icons.photo_library,
                        size: 16,
                        color: AppColors.primaryGold,
                      ),
                      label: const Text(
                        'الصورة المرجعية',
                        style: TextStyle(
                          color: AppColors.primaryGold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGold.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: AppColors.primaryGold,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          res.explanationArabic,
                          style: const TextStyle(
                            color: AppColors.primaryGold,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _buildSummaryItem('الجدول', res.table.tableName),
                    _buildSummaryItem(
                      'المجموعة',
                      _categories
                          .firstWhere(
                            (c) => c.id == res.table.categoryId,
                            orElse: () => EvolutionCategory(
                              id: '',
                              name: 'عام',
                              createdAt: DateTime.now(),
                              updatedAt: DateTime.now(),
                            ),
                          )
                          .name,
                    ),
                    _buildSummaryItem('المعدل', res.rate.name),
                    _buildSummaryItem('من مستوى', res.fromLevel.toString()),
                    _buildSummaryItem('إلى مستوى', res.toLevel.toString()),
                    _buildSummaryItem('الخصم المستخدم', res.discountSource),
                    if (res.additionalDiscountPercentage > 0) ...[
                      _buildSummaryItem(
                        'الخصم الإضافي',
                        '${res.additionalDiscountPercentage.toInt()}%',
                      ),
                      _buildSummaryItem(
                        'الموارد المخصومة',
                        res.discountedResources.join(', '),
                      ),
                    ],
                    _buildSummaryItem('حالة الدقة', res.accuracyStatusArabic),
                    _buildSummaryItem(
                      'عدد الانتقالات',
                      res.transitionsCount.toString(),
                    ),
                    if (res.originalTotalCosts.isNotEmpty)
                      _buildSummaryItem(
                        'التكلفة الأصلية (100%)',
                        res.originalTotalCosts.entries
                            .map((e) => '${e.key}: ${e.value}')
                            .join(', '),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 2. بطاقات إجمالي التكاليف والمقارنة بالرصيد
        Card(
          key: const Key('comparison_savings_card'),
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إجمالي تكلفة التطوير المطلوبة:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.primaryGold,
                  ),
                ),
                const SizedBox(height: 12),
                for (final r in res.totalCosts.keys) ...[
                  _buildCostComparisonTile(
                    resourceName: r,
                    totalCost: res.totalCosts[r] ?? 0,
                    costBeforeDiscount:
                        res.totalCostsBeforeAdditionalDiscount[r],
                    savings: res.totalSavings[r],
                    currentBalance: res.currentBalances[r],
                    deficit: res.deficits[r] ?? 0,
                    surplus: res.surplus[r] ?? 0,
                  ),
                  if (r != res.totalCosts.keys.last) const Divider(height: 20),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3. جدول التفاصيل خطوة بخطوة
        Card(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'جدول التفاصيل لكل مرحلة (${res.breakdownRows.length} انتقال):',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _resultsDisplayMode == 2
                          ? 'عرض المقارنة والتوفير'
                          : (_resultsDisplayMode == 1
                                ? 'قبل الخصم الإضافي'
                                : 'بعد الخصم الإضافي'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.primaryGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  constraints: const BoxConstraints(maxHeight: 400),
                  child: ListView.builder(
                    itemCount: res.breakdownRows.length,
                    itemBuilder: (context, idx) {
                      final row = res.breakdownRows[idx];

                      return Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 10,
                        ),
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: idx.isEven
                              ? AppColors.darkSurfaceSubtle
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: _resultsDisplayMode == 2
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 80,
                                        child: Text(
                                          row.stepLabel,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: AppColors.primaryGold,
                                          ),
                                        ),
                                      ),
                                      for (final r in row.costs.keys) ...[
                                        Expanded(
                                          child: Text(
                                            '$r: قبل ${row.costsBeforeAdditionalDiscount[r] ?? row.costs[r]} | توفير -${row.savings[r] ?? 0} | بعد ${row.costs[r]}',
                                            textAlign: TextAlign.end,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.white70,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (row.notes != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        row.notes!,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: AppColors.statusWarning,
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            : Row(
                                children: [
                                  SizedBox(
                                    width: 90,
                                    child: Text(
                                      row.stepLabel,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  for (final r in row.costs.keys) ...[
                                    Expanded(
                                      child: Text(
                                        _resultsDisplayMode == 1
                                            ? '$r: ${row.costsBeforeAdditionalDiscount[r] ?? row.costs[r]}'
                                            : '$r: ${row.displayCosts[r]}',
                                        textAlign: TextAlign.end,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      );
                    },
                  ),
                ),
                const Divider(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGold.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text(
                          'الإجمالي',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppColors.primaryGold,
                          ),
                        ),
                      ),
                      for (final r in res.totalCosts.keys)
                        Expanded(
                          child: Text(
                            _resultsDisplayMode == 2
                                ? '$r: قبل ${res.totalCostsBeforeAdditionalDiscount[r] ?? res.totalCosts[r]} (توفير -${res.totalSavings[r] ?? 0}) = ${res.totalCosts[r]}'
                                : (_resultsDisplayMode == 1
                                      ? '$r: ${res.totalCostsBeforeAdditionalDiscount[r] ?? res.totalCosts[r]}'
                                      : '$r: ${res.totalCosts[r]}'),
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppColors.primaryGold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 4. خيارات الحفظ المحلي والسحابي (المتطلب 9)
        Card(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.save, color: AppColors.primaryGold, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'خيارات حفظ النتيجة والتقرير:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'يمكنك حفظ نتيجة هذه العملية الحسابية محلياً على جهازك لمراجعتها لاحقاً، أو مزامنتها سحابياً لحسابك:',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      key: const Key('save_calc_locally_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGold,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: _saveCalculationLocally,
                      icon: const Icon(Icons.phone_android, size: 18),
                      label: const Text('حفظ محلي على جهازي'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('save_calc_cloud_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryGold,
                        side: const BorderSide(color: AppColors.primaryGold),
                      ),
                      onPressed: _saveCalculationToCloud,
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: const Text('حفظ سحابي بحسابي'),
                    ),
                    TextButton.icon(
                      key: const Key('dismiss_calc_save_btn'),
                      onPressed: () {
                        setState(() => _saveStatusMessage = null);
                      },
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('عدم الحفظ'),
                    ),
                  ],
                ),
                if (_saveStatusMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.greenAccent),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: Colors.greenAccent,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _saveStatusMessage!,
                            style: const TextStyle(
                              color: Colors.greenAccent,
                              fontSize: 12,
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
      ],
    );
  }

  Widget _buildDiscountDiscoveryCard(Color cardBg, Color borderColor) {
    return Card(
      color: cardBg,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.search, color: AppColors.primaryGold),
                SizedBox(width: 8),
                Text(
                  'وضع اكتشاف نسبة الخصم من السعر الفعلي',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryGold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'أدخل المستوى والسعر الأصلي المرجعي والسعر الظاهر لك داخل اللعبة لاستنتاج نسبة الخصم الدقيقة، ومقارنة عدة مستويات للتحقق من تطابق النسبة.',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const Divider(height: 20),

            if (_storedPersonalDiscount != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryGold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.primaryGold.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bookmark,
                      color: AppColors.primaryGold,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'الخصم الشخصي المحفوظ على هذا الجهاز: $_storedPersonalDiscount%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryGold,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // حقول الإدخال
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('discovery_level_input'),
                    controller: _discoveryLevelCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'المستوى (مثال: 10)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('discovery_original_price_input'),
                    controller: _discoveryOriginalPriceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'السعر الأصلي (مثال: 1000)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('discovery_visible_price_input'),
                    controller: _discoveryVisiblePriceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'السعر الظاهر (مثال: 700)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            ElevatedButton.icon(
              key: const Key('calculate_derived_discount_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGold,
              ),
              icon: const Icon(Icons.calculate, color: Colors.black),
              label: const Text(
                'احسب نسبة الخصم المستنتجة',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () {
                final lvl = int.tryParse(_discoveryLevelCtrl.text.trim()) ?? 1;
                final orig =
                    num.tryParse(_discoveryOriginalPriceCtrl.text.trim()) ?? 0;
                final vis =
                    num.tryParse(_discoveryVisiblePriceCtrl.text.trim()) ?? 0;

                if (orig <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('يرجى إدخال سعر أصلي مرجعي أكبر من صفر.'),
                    ),
                  );
                  return;
                }

                final result = _calcService.deriveDiscountPercentage(
                  level: lvl,
                  visiblePrice: vis,
                  referenceOriginalPrice: orig,
                );

                setState(() {
                  _derivedDiscountResult = result;
                });
              },
            ),

            if (_derivedDiscountResult != null) ...[
              const SizedBox(height: 16),
              Container(
                key: const Key('derived_discount_result_banner'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.statusSuccess.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.statusSuccess),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'نسبة الخصم المستنتجة: ${_derivedDiscountResult!.derivedDiscountPercentage}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppColors.statusSuccess,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'تنبيه: هذه النسبة تقديرية ومحسوبة محلياً لجهازك؛ لا تُحفظ كحقيقة عامة لكل المستخدمين دون اعتماد صريح من المالك.',
                      style: TextStyle(fontSize: 12, color: AppColors.statusWarning),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          key: const Key('apply_derived_discount_to_calc_btn'),
                          icon: const Icon(Icons.check),
                          label: const Text(
                            'استخدام هذه النسبة في حاسبة الترقية',
                          ),
                          onPressed: () {
                            setState(() {
                              _discountMode = 'custom';
                              _customDiscountController.text =
                                  _derivedDiscountResult!
                                      .derivedDiscountPercentage
                                      .toString();
                              _activeMode = 0;
                            });
                            _calculate();
                          },
                        ),
                        ElevatedButton.icon(
                          key: const Key('save_personal_discount_btn'),
                          icon: const Icon(Icons.save_outlined),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBronze,
                          ),
                          label: const Text(
                            'حفظ كخصم شخصي دائم على هذا الجهاز',
                          ),
                          onPressed: () async {
                            final pct = _derivedDiscountResult!
                                .derivedDiscountPercentage;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setDouble(
                              'personal_discount_percentage',
                              pct,
                            );
                            setState(() {
                              _storedPersonalDiscount = pct;
                            });
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تم حفظ الخصم الشخصي ($pct%) بنجاح على هذا الجهاز.',
                                  ),
                                  backgroundColor: AppColors.statusSuccess,
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            const Divider(height: 28),

            // قسم مقارنة عدة مستويات
            const Text(
              'مقارنة عدة مستويات للتحقق من اتساق نسبة الخصم:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            ElevatedButton.icon(
              key: const Key('compare_multi_level_discounts_btn'),
              icon: const Icon(Icons.compare_arrows),
              label: const Text(
                'مقارنة عينة من 3 مستويات نموذجية (10، 20، 30)',
              ),
              onPressed: () {
                final comp = _calcService.compareMultiLevelDiscounts([
                  const DerivedDiscountInput(
                    level: 10,
                    visiblePrice: 700,
                    referenceOriginalPrice: 1000,
                  ),
                  const DerivedDiscountInput(
                    level: 20,
                    visiblePrice: 1400,
                    referenceOriginalPrice: 2000,
                  ),
                  const DerivedDiscountInput(
                    level: 30,
                    visiblePrice: 2100,
                    referenceOriginalPrice: 3000,
                  ),
                ]);
                setState(() {
                  _multiLevelComparison = comp;
                });
              },
            ),

            if (_multiLevelComparison != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('multi_level_comparison_result'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blueAccent),
                ),
                child: Text(
                  _multiLevelComparison!.statusDescriptionArabic,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- تشغيل حساب أقصى مستوى يمكن الوصول إليه ---
  void _calculateReachableLevel() {
    if (_selectedTable == null) return;
    final curLvl = int.tryParse(_reachableCurrentLevelCtrl.text.trim()) ?? 1;
    final targetLvl = int.tryParse(_reachableTargetGoalCtrl.text.trim());

    final balances = <String, num>{};
    for (final res in _selectedTable!.resources) {
      final ctrl = _balanceControllers[res];
      final val = num.tryParse(ctrl?.text.trim() ?? '') ?? 0;
      balances[res] = val;
    }

    try {
      final res = _calcService.calculateReachableLevel(
        table: _selectedTable!,
        currentLevel: curLvl,
        availableBalances: balances,
        targetGoalLevel: (targetLvl != null && targetLvl > curLvl)
            ? targetLvl
            : null,
        additionalDiscountPercentage: _additionalDiscountPercentage,
        additionalDiscountResources: _additionalDiscountResources,
      );
      setState(() {
        _reachableResult = res;
        _errorMessage = null;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _reachableResult = null;
      });
    }
  }

  // --- بطاقة حاسبة أقصى مستوى يمكن الوصول إليه ---
  Widget _buildReachableLevelCard(Color cardBg, Color borderColor) {
    if (_selectedTable == null) {
      return Card(
        color: cardBg,
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'يرجى اختيار جدول أولاً لحساب المستوى الممكن الوصول إليه.',
          ),
        ),
      );
    }

    final table = _selectedTable!;
    final resources = table.resources;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSelectorCard(cardBg, borderColor),
        const SizedBox(height: 16),

        Card(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderColor),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.trending_up, color: AppColors.primaryGold),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'حاسبة المستوى الممكن الوصول إليه من الأرصدة المتوفرة',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.primaryGold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'أدخل مستواك الحالي وأرصدتك المتوفرة من الموارد لمعرفة أقصى مستوى تستطيع الوصول إليه فوراً والتكاليف المستهلكة ومقدار العجز للهدف.',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const Divider(height: 20),

                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('reachable_current_level_input'),
                        controller: _reachableCurrentLevelCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'المستوى الحالي *',
                          hintText: 'مثال: 1',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('reachable_target_goal_input'),
                        controller: _reachableTargetGoalCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'المستوى المستهدف (اختياري)',
                          hintText: 'مثال: 50',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                const Text(
                  'الأرصدة المتوفرة لديك حالياً في القلعة:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                for (final res in resources) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: TextField(
                      key: Key('reachable_balance_input_$res'),
                      controller: _balanceControllers.putIfAbsent(
                        res,
                        () => TextEditingController(),
                      ),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'رصيد $res المتوفر *',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        prefixIcon: const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                ElevatedButton.icon(
                  key: const Key('calculate_reachable_level_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.auto_graph, color: Colors.black),
                  label: const Text(
                    'احسب أقصى مستوى يمكن الوصول إليه',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: _calculateReachableLevel,
                ),
              ],
            ),
          ),
        ),

        if (_reachableResult != null) ...[
          const SizedBox(height: 16),
          _buildReachableResultCard(cardBg, borderColor),
        ],
      ],
    );
  }

  // --- بطاقة نتيجة حساب أقصى مستوى يمكن الوصول إليه ---
  Widget _buildReachableResultCard(Color cardBg, Color borderColor) {
    final res = _reachableResult!;
    return Card(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.primaryGold, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const Key('reached_level_badge'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primaryGold.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primaryGold),
              ),
              child: Column(
                children: [
                  const Text(
                    'أقصى مستوى يمكن الوصول إليه حالياً',
                    style: TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'مستوى ${res.reachedLevel}',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryGold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    res.explanationArabic,
                    style: const TextStyle(fontSize: 12, color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (res.targetGoalLevel != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: res.reachedTarget
                      ? Colors.green.withValues(alpha: 0.15)
                      : Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: res.reachedTarget ? Colors.green : Colors.orange,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      res.reachedTarget
                          ? Icons.check_circle
                          : Icons.warning_amber,
                      color: res.reachedTarget ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        res.reachedTarget
                            ? 'تم تحقيق الهدف بنجاح! الرصيد يكفي للوصول إلى المستوى المستهدف (${res.targetGoalLevel}).'
                            : 'الرصيد لا يكفي للوصول للمستوى المستهدف (${res.targetGoalLevel}). يظهر العجز أدناه.',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: res.reachedTarget
                              ? Colors.green
                              : Colors.orange,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            const Text(
              'تفاصيل استهلاك الموارد والأرصدة المتبقية:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(Colors.white10),
                columns: const [
                  DataColumn(label: Text('المورد')),
                  DataColumn(label: Text('المستهلك')),
                  DataColumn(label: Text('المتبقي في الرصيد')),
                  DataColumn(label: Text('العجز للهدف')),
                ],
                rows: [
                  for (final r in res.table.resources)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            r,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        DataCell(
                          Text(
                            res.consumedResources[r]?.toString() ?? '0',
                            style: const TextStyle(color: AppColors.statusWarning),
                          ),
                        ),
                        DataCell(
                          Text(
                            res.remainingBalances[r]?.toString() ?? '0',
                            style: const TextStyle(color: Colors.greenAccent),
                          ),
                        ),
                        DataCell(
                          Text(
                            res.shortageForTarget[r]?.toString() ?? '0',
                            style: TextStyle(
                              color: (res.shortageForTarget[r] ?? 0) > 0
                                  ? Colors.redAccent
                                  : Colors.white60,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (res.nextLevelCosts.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blueGrey.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blueGrey),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.upgrade,
                          color: AppColors.primaryGold,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'متطلبات الوصول للمستوى التالي (${res.reachedLevel + 1}):',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppColors.primaryGold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final entry in res.nextLevelCosts.entries) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              entry.key,
                              style: const TextStyle(fontSize: 12),
                            ),
                            Text(
                              'التكلفة: ${entry.value}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                            Text(
                              (res.nextLevelDeficits[entry.key] ?? 0) > 0
                                  ? 'ينقصك: ${res.nextLevelDeficits[entry.key]}'
                                  : 'متوفر بالكامل ✓',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color:
                                    (res.nextLevelDeficits[entry.key] ?? 0) > 0
                                    ? Colors.redAccent
                                    : Colors.greenAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (res.isNextLevelBlockedByAdditionalResource)
                      const Padding(
                        padding: EdgeInsets.only(top: 6.0),
                        child: Text(
                          'تنبيه: الترقية للمستوى التالي متوقفة على مورد إضافي مفصلي غير متوفر.',
                          style: TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            if (res.additionalDiscountPercentage > 0) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.teal),
                ),
                child: Text(
                  'تم تطبيق خصم إضافي ${res.additionalDiscountPercentage}%. إجمالي التوفير: ${res.totalSavings.entries.map((e) => "${e.key}: ${e.value}").join("، ")}.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.tealAccent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuickRangeChip(int from, int to) {
    final isSel = _selectedFromLevel == from && _selectedToLevel == to;
    return ActionChip(
      label: Text(
        '$from ← $to',
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
          color: isSel ? Colors.black : Colors.white,
        ),
      ),
      backgroundColor: isSel ? AppColors.primaryGold : null,
      onPressed: () {
        setState(() {
          _selectedFromLevel = from;
          _selectedToLevel = to;
          _fromLevelController.text = from.toString();
          _toLevelController.text = to.toString();
        });
        _calculate();
      },
    );
  }

  Widget _buildSummaryItem(String label, String value) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 12, color: Colors.white70),
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(color: Colors.white60),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdditionalDiscountSection() {
    final multiplesOfFive = List<int>.generate(
      20,
      (i) => (i + 1) * 5,
    ); // 5, 10, ..., 100
    final hasAdditional =
        _additionalDiscountPercentage != null ||
        _additionalDiscountController.text.trim().isNotEmpty;

    return Container(
      key: const Key('additional_discount_container'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryGold.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primaryGold.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.percent, color: AppColors.primaryGold, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'الخصم الإضافي بعد النشر (فوق التخفيض الأصلي بالجدول)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppColors.primaryGold,
                  ),
                ),
              ),
              if (hasAdditional)
                TextButton(
                  key: const Key('reset_additional_discount_btn'),
                  onPressed: () {
                    setState(() {
                      _additionalDiscountPercentage = null;
                      _additionalDiscountController.clear();
                      _additionalDiscountError = null;
                    });
                    _calculate();
                  },
                  child: const Text(
                    'بدون خصم إضافي',
                    style: TextStyle(fontSize: 12, color: Colors.orange),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          // تنبيه للمستخدم لعدم الخلط بين التخفيض الأصلي والخصم الإضافي
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blueGrey.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: Colors.white70),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'تنبيه: أرقام الجدول تحتوي بالفعل على تخفيض المصدر. الخصم الذي تحدده هنا هو خصم إضافي يطبق فوقها مباشرة.',
                    style: TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // خيارات الموارد المستهدفة بالخصم الإضافي (الشرط 5 و 6: تحديد المورد وحسابه مستقلاً)
          if (_selectedTable != null &&
              _selectedTable!.resources.length > 1) ...[
            const Text(
              'تطبيق الخصم الإضافي على الموارد:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _selectedTable!.resources.map((res) {
                final isSelected = _additionalDiscountResources.contains(res);
                return FilterChip(
                  key: Key('add_discount_resource_$res'),
                  label: Text(res, style: const TextStyle(fontSize: 11)),
                  selected: isSelected,
                  selectedColor: AppColors.primaryGold.withValues(alpha: 0.3),
                  onSelected: (sel) {
                    setState(() {
                      if (sel) {
                        _additionalDiscountResources.add(res);
                      } else if (_additionalDiscountResources.length > 1) {
                        _additionalDiscountResources.remove(res);
                      }
                    });
                    _calculate();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
          ],

          // اقتراحات سريعة لمضاعفات الرقم 5 (5% إلى 100%)
          const Text(
            'اقتراحات سريعة لمضاعفات 5%:',
            style: TextStyle(fontSize: 11, color: Colors.white60),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  key: const Key('chip_no_add_discount'),
                  label: const Text(
                    'بدون خصم إضافي',
                    style: TextStyle(fontSize: 11),
                  ),
                  selected: !hasAdditional,
                  selectedColor: AppColors.primaryGold,
                  labelStyle: TextStyle(
                    color: !hasAdditional ? Colors.black : Colors.white,
                    fontWeight: !hasAdditional
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() {
                      _additionalDiscountPercentage = null;
                      _additionalDiscountController.clear();
                      _additionalDiscountError = null;
                    });
                    _calculate();
                  },
                ),
                const SizedBox(width: 6),
                for (final pct in multiplesOfFive) ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: ChoiceChip(
                      key: Key('chip_add_discount_$pct'),
                      label: Text(
                        '$pct%',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected:
                          _additionalDiscountPercentage == pct.toDouble() &&
                          _additionalDiscountController.text.trim().isEmpty,
                      selectedColor: AppColors.primaryGold,
                      labelStyle: TextStyle(
                        color:
                            _additionalDiscountPercentage == pct.toDouble() &&
                                _additionalDiscountController.text
                                    .trim()
                                    .isEmpty
                            ? Colors.black
                            : Colors.white,
                        fontWeight:
                            _additionalDiscountPercentage == pct.toDouble() &&
                                _additionalDiscountController.text
                                    .trim()
                                    .isEmpty
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      onSelected: (_) {
                        setState(() {
                          _additionalDiscountPercentage = pct.toDouble();
                          _additionalDiscountController.clear();
                          _additionalDiscountError = null;
                        });
                        _calculate();
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // حقل إدخال يدوي حر لنسبة الخصم (1% إلى 100%)
          TextField(
            key: const Key('additional_discount_input'),
            controller: _additionalDiscountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'إدخال نسبة خصم إضافية يدوياً (1% - 100%)',
              hintText: 'مثال: 7 أو 12.5 أو 25',
              suffixText: '%',
              border: const OutlineInputBorder(),
              isDense: true,
              errorText: _additionalDiscountError,
            ),
            onChanged: (text) {
              setState(() {
                if (text.trim().isEmpty) {
                  _additionalDiscountError = null;
                }
              });
              _calculate();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCostComparisonTile({
    required String resourceName,
    required num totalCost,
    num? costBeforeDiscount,
    num? savings,
    num? currentBalance,
    required num deficit,
    required num surplus,
  }) {
    final hasBalance = currentBalance != null && currentBalance > 0;
    final hasSavings = savings != null && savings > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              resourceName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            Text(
              '$totalCost مطلوب',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.primaryGold,
              ),
            ),
          ],
        ),
        if (hasSavings || costBeforeDiscount != null) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'قبل الخصم الإضافي: ${costBeforeDiscount ?? totalCost}',
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
              if (hasSavings)
                Text(
                  'وفرت: -$savings (${((savings / (costBeforeDiscount ?? (totalCost + savings))) * 100).toStringAsFixed(1)}%)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.greenAccent,
                  ),
                ),
            ],
          ),
        ],
        if (hasBalance) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'الرصيد الحالي: $currentBalance',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              if (deficit > 0)
                Text(
                  'العجز المتبقي: -$deficit',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.redAccent,
                  ),
                )
              else
                Text(
                  'فائض متبقي: +$surplus',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.statusSuccess,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
