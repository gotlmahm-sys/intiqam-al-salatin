import 'package:flutter/material.dart';

import '../../calculators/components/multiplier_input_field.dart';
import '../../calculators/models/calculator_display_settings.dart';
import '../../calculators/screens/speedup_converter_screen.dart';
import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../kingdom/widgets/kingdom_selector_widget.dart';
import '../../theme.dart';
import '../models/player_profile.dart';
import '../services/player_profile_repository.dart';
import 'resource_boxes_screen.dart';

/// شاشة ملف اللاعب ومخزون القلعة التكتيكي (الدفعة 1.1 المصححة):
/// - استكمال بيانات اللاعب والقلعة والمملكة والتحالف والقوة والمستويات والحقول التكتيكية الكاملة.
/// - واجهة عربية نقية وموحدة دون خلط بالإنجليزية ودون أيقونات بجوار أنواع الجيش.
/// - إدخال الأرقام بالمضاعفات المدمجة (MultiplierInputField) للحفاظ على العرض في الموبايل.
/// - زر لمسح إدخالات الصفحة الحالية مع تأكيد أمني دون مسح التاريخ المحفوظ.
/// - نافذة لاختيار القوالب الجاهزة وتطبيقها على الحقول.
/// - دعم الرتب الإضافية (10 إلى 1) بإمكانية الإظهار والإخفاء دون دمجها.
/// - ضبط حدود المستويات ديناميكياً بيد المنسق.
/// - ربط خدمة المزامنة السحابية (REQ-44).
class PlayerProfileScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final PlayerProfileRepository? repository;
  final CloudDataSyncService? syncService;

  const PlayerProfileScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.syncService,
  });

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  late final PlayerProfileRepository _repository;
  late final CloudDataSyncService _syncService;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSyncing = false;
  PlayerProfile? _profile;
  CoordinatorLevelBounds _levelBounds = const CoordinatorLevelBounds();

  // مفتاح خصوصية القلعة والمخزون (REQ-42)
  bool _isPrivacyEnabled = true;

  // إظهار/إخفاء الرتب الإضافية (10 إلى 1)
  bool _showExtraTiers = false;

  // Controllers for Castle General Info
  final _playerUidController = TextEditingController();
  final _playerNameController = TextEditingController();
  final _castleNameController = TextEditingController();
  final _kingdomNumberController = TextEditingController();
  final _kingdomNameController = TextEditingController();
  final _coordinatorNameController = TextEditingController();
  final _newCoordinatorCodeController = TextEditingController();
  bool _isChangingCoordinator = false;
  final _allianceTagController = TextEditingController();
  final _castleLevelController = TextEditingController();
  final _princeLevelController = TextEditingController();
  final _gloryLevelController = TextEditingController();
  final _combatPowerController = TextEditingController();

  // Controllers for Tactical Extra Fields
  final _oldTitanLevelController = TextEditingController();
  final _newTitanLevelController = TextEditingController();
  final _glandLevelController = TextEditingController();
  final _starLevelController = TextEditingController();
  final _eagleLevelController = TextEditingController();
  final _eagleRankController = TextEditingController();
  final _cardsGoldController = TextEditingController();
  final _cardsRedController = TextEditingController();
  final _cardsPurpleController = TextEditingController();
  final _redMarchController = TextEditingController();
  final _blueMarchController = TextEditingController();
  final _superEnergyController = TextEditingController();

  // Controllers for Resources (direct, bag, boxes) for 7 resources
  final _resControllers = <String, Map<String, TextEditingController>>{};

  // Controllers for Speedups (10 tiers)
  final _spdControllers = <String, TextEditingController>{};

  // Controllers for Troops: 4 kinds × all tiers (gold, armored, super12, super11, tier10..tier1)
  final _troopTierControllers = <String, Map<String, TextEditingController>>{};

  static const _troopKinds = ['مشاة', 'رماة', 'فرسان', 'عربات'];
  static const _primaryTiers = ['مذهب', 'مدرع', 'خارق 12', 'خارق 11'];
  static const _extraTiers = [
    'مستوى 10',
    'مستوى 9',
    'مستوى 8',
    'مستوى 7',
    'مستوى 6',
    'مستوى 5',
    'مستوى 4',
    'مستوى 3',
    'مستوى 2',
    'مستوى 1',
  ];

  // Selected tab: 0 = القلعة, 1 = الموارد, 2 = التسريعات, 3 = الجيش, 4 = التكتيك والكيانات
  int _activeSection = 0;

  VoidCallback? _kingdomListener;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? LocalPlayerProfileRepository();
    _syncService = widget.syncService ?? CloudDataSyncService();
    _initControllers();
    _kingdomListener = () {
      if (mounted) _loadProfile();
    };
    ActiveKingdomService.instance.addListener(_kingdomListener!);
    _loadProfile();
  }

  @override
  void dispose() {
    if (_kingdomListener != null) {
      ActiveKingdomService.instance.removeListener(_kingdomListener!);
      _kingdomListener = null;
    }
    _newCoordinatorCodeController.dispose();
    super.dispose();
  }

  void _initControllers() {
    for (final r in [
      'wheat',
      'wood',
      'iron',
      'silver',
      'crystal',
      'meteor',
      'antidote',
    ]) {
      _resControllers[r] = {
        'direct': TextEditingController(),
        'bag': TextEditingController(),
        'boxes': TextEditingController(),
      };
    }

    for (final s in [
      'm1',
      'm5',
      'm15',
      'm30',
      'h1',
      'h2',
      'h8',
      'h12',
      'h24',
      'boxes2h',
    ]) {
      _spdControllers[s] = TextEditingController();
    }

    final allTiers = [..._primaryTiers, ..._extraTiers];
    for (final k in _troopKinds) {
      _troopTierControllers[k] = {};
      for (final t in allTiers) {
        _troopTierControllers[k]![t] = TextEditingController();
      }
    }
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    final p = await _repository.getProfile();
    final bounds = await _repository.getLevelBounds();
    if (mounted) {
      setState(() {
        _profile = p;
        _levelBounds = bounds;
        _isPrivacyEnabled = p.isPrivacyEnabled;
        _playerUidController.text = p.playerUid;
        _playerNameController.text = p.playerName;
        _castleNameController.text = p.castleName;
        _kingdomNumberController.text = p.kingdomNumber > 0
            ? p.kingdomNumber.toString()
            : '';
        _kingdomNameController.text = p.kingdomName;
        _coordinatorNameController.text = p.coordinatorName;
        _allianceTagController.text = p.allianceTag;
        _castleLevelController.text = p.castleLevel > 0
            ? p.castleLevel.toString()
            : '';
        _princeLevelController.text = p.princeLevel > 0
            ? p.princeLevel.toString()
            : '';
        _gloryLevelController.text = p.gloryLevel > 0
            ? p.gloryLevel.toString()
            : '';
        _combatPowerController.text = p.combatPower > 0
            ? p.combatPower.toStringAsFixed(0)
            : '';

        _oldTitanLevelController.text = p.oldTitanLevel > 0
            ? p.oldTitanLevel.toString()
            : '';
        _newTitanLevelController.text = p.newTitanLevel > 0
            ? p.newTitanLevel.toString()
            : '';
        _glandLevelController.text = p.glandLevel > 0
            ? p.glandLevel.toString()
            : '';
        _starLevelController.text = p.starLevel > 0
            ? p.starLevel.toString()
            : '';
        _eagleLevelController.text = p.eagleLevel > 0
            ? p.eagleLevel.toString()
            : '';
        _eagleRankController.text = p.eagleRank > 0
            ? p.eagleRank.toString()
            : '';
        final goldCards = p.cardsCount['ذهبية'] ?? 0;
        final redCards = p.cardsCount['حمراء'] ?? 0;
        final purpleCards = p.cardsCount['أرجوانية'] ?? 0;
        _cardsGoldController.text = goldCards > 0 ? goldCards.toString() : '';
        _cardsRedController.text = redCards > 0 ? redCards.toString() : '';
        _cardsPurpleController.text = purpleCards > 0
            ? purpleCards.toString()
            : '';
        _redMarchController.text = p.redMarchSpeed > 0
            ? p.redMarchSpeed.toString()
            : '';
        _blueMarchController.text = p.blueMarchSpeed > 0
            ? p.blueMarchSpeed.toString()
            : '';
        _superEnergyController.text = p.superEnergy > 0
            ? p.superEnergy.toStringAsFixed(0)
            : '';

        _setResControllers('wheat', p.resources.wheat);
        _setResControllers('wood', p.resources.wood);
        _setResControllers('iron', p.resources.iron);
        _setResControllers('silver', p.resources.silver);
        _setResControllers('crystal', p.resources.crystal);
        _setResControllers('meteor', p.resources.meteor);
        _setResControllers('antidote', p.resources.antidote);

        final spd = p.speedups;
        _spdControllers['m1']!.text = spd.m1 > 0 ? spd.m1.toString() : '';
        _spdControllers['m5']!.text = spd.m5 > 0 ? spd.m5.toString() : '';
        _spdControllers['m15']!.text = spd.m15 > 0 ? spd.m15.toString() : '';
        _spdControllers['m30']!.text = spd.m30 > 0 ? spd.m30.toString() : '';
        _spdControllers['h1']!.text = spd.h1 > 0 ? spd.h1.toString() : '';
        _spdControllers['h2']!.text = spd.h2 > 0 ? spd.h2.toString() : '';
        _spdControllers['h8']!.text = spd.h8 > 0 ? spd.h8.toString() : '';
        _spdControllers['h12']!.text = spd.h12 > 0 ? spd.h12.toString() : '';
        _spdControllers['h24']!.text = spd.h24 > 0 ? spd.h24.toString() : '';
        _spdControllers['boxes2h']!.text = spd.boxes2h > 0
            ? spd.boxes2h.toString()
            : '';

        final tr = p.troops;
        final allTiers = [..._primaryTiers, ..._extraTiers];
        for (final k in _troopKinds) {
          final tierMap = k == 'مشاة'
              ? tr.infantryByTier
              : k == 'رماة'
              ? tr.archersByTier
              : k == 'فرسان'
              ? tr.cavalryByTier
              : tr.chariotsByTier;

          for (final t in allTiers) {
            final count = tierMap[t] ?? 0;
            _troopTierControllers[k]![t]!.text = count > 0
                ? count.toString()
                : '';
          }
        }

        _isLoading = false;
      });
    }
  }

  void _setResControllers(String key, ResourceBalance b) {
    _resControllers[key]!['direct']!.text = b.direct > 0
        ? b.direct.toStringAsFixed(0)
        : '';
    _resControllers[key]!['bag']!.text = b.bag > 0
        ? b.bag.toStringAsFixed(0)
        : '';
    _resControllers[key]!['boxes']!.text = b.boxes > 0
        ? b.boxes.toStringAsFixed(0)
        : '';
  }

  ResourceBalance _getResFromControllers(String key) {
    return ResourceBalance(
      direct:
          double.tryParse(_resControllers[key]!['direct']!.text.trim()) ?? 0.0,
      bag: double.tryParse(_resControllers[key]!['bag']!.text.trim()) ?? 0.0,
      boxes:
          double.tryParse(_resControllers[key]!['boxes']!.text.trim()) ?? 0.0,
    );
  }

  Future<void> _saveProfileSection(String successMessage) async {
    if (_profile == null) return;
    setState(() => _isSaving = true);

    try {
      final updatedResources = CastleResourceInventory(
        wheat: _getResFromControllers('wheat'),
        wood: _getResFromControllers('wood'),
        iron: _getResFromControllers('iron'),
        silver: _getResFromControllers('silver'),
        crystal: _getResFromControllers('crystal'),
        meteor: _getResFromControllers('meteor'),
        antidote: _getResFromControllers('antidote'),
      );

      final updatedSpeedups = CastleSpeedupInventory(
        m1: int.tryParse(_spdControllers['m1']!.text.trim()) ?? 0,
        m5: int.tryParse(_spdControllers['m5']!.text.trim()) ?? 0,
        m15: int.tryParse(_spdControllers['m15']!.text.trim()) ?? 0,
        m30: int.tryParse(_spdControllers['m30']!.text.trim()) ?? 0,
        h1: int.tryParse(_spdControllers['h1']!.text.trim()) ?? 0,
        h2: int.tryParse(_spdControllers['h2']!.text.trim()) ?? 0,
        h8: int.tryParse(_spdControllers['h8']!.text.trim()) ?? 0,
        h12: int.tryParse(_spdControllers['h12']!.text.trim()) ?? 0,
        h24: int.tryParse(_spdControllers['h24']!.text.trim()) ?? 0,
        boxes2h: int.tryParse(_spdControllers['boxes2h']!.text.trim()) ?? 0,
      );

      Map<String, int> getKindTierMap(String kind) {
        final map = <String, int>{};
        final allTiers = [..._primaryTiers, ..._extraTiers];
        for (final t in allTiers) {
          final val =
              int.tryParse(_troopTierControllers[kind]![t]!.text.trim()) ?? 0;
          if (val > 0) map[t] = val;
        }
        return map;
      }

      final updatedTroops = CastleTroopInventory(
        infantryByTier: getKindTierMap('مشاة'),
        archersByTier: getKindTierMap('رماة'),
        cavalryByTier: getKindTierMap('فرسان'),
        chariotsByTier: getKindTierMap('عربات'),
      );

      final updatedProfile = _profile!.copyWith(
        playerUid: _playerUidController.text.trim(),
        playerName: _playerNameController.text.trim(),
        castleName: _castleNameController.text.trim(),
        kingdomNumber:
            int.tryParse(_kingdomNumberController.text.trim()) ??
            _profile!.kingdomNumber,
        kingdomName: _kingdomNameController.text.trim(),
        coordinatorName: _coordinatorNameController.text.trim(),
        allianceTag: _allianceTagController.text.trim(),
        castleLevel:
            int.tryParse(_castleLevelController.text.trim()) ??
            _profile!.castleLevel,
        princeLevel:
            int.tryParse(_princeLevelController.text.trim()) ??
            _profile!.princeLevel,
        gloryLevel:
            int.tryParse(_gloryLevelController.text.trim()) ??
            _profile!.gloryLevel,
        combatPower:
            double.tryParse(_combatPowerController.text.trim()) ??
            _profile!.combatPower,
        oldTitanLevel:
            int.tryParse(_oldTitanLevelController.text.trim()) ??
            _profile!.oldTitanLevel,
        newTitanLevel:
            int.tryParse(_newTitanLevelController.text.trim()) ??
            _profile!.newTitanLevel,
        glandLevel:
            int.tryParse(_glandLevelController.text.trim()) ??
            _profile!.glandLevel,
        starLevel:
            int.tryParse(_starLevelController.text.trim()) ??
            _profile!.starLevel,
        eagleLevel:
            int.tryParse(_eagleLevelController.text.trim()) ??
            _profile!.eagleLevel,
        eagleRank:
            int.tryParse(_eagleRankController.text.trim()) ??
            _profile!.eagleRank,
        cardsCount: {
          'ذهبية': int.tryParse(_cardsGoldController.text.trim()) ?? 0,
          'حمراء': int.tryParse(_cardsRedController.text.trim()) ?? 0,
          'أرجوانية': int.tryParse(_cardsPurpleController.text.trim()) ?? 0,
        },
        redMarchSpeed:
            double.tryParse(_redMarchController.text.trim()) ??
            _profile!.redMarchSpeed,
        blueMarchSpeed:
            double.tryParse(_blueMarchController.text.trim()) ??
            _profile!.blueMarchSpeed,
        superEnergy:
            double.tryParse(_superEnergyController.text.trim()) ??
            _profile!.superEnergy,
        isPrivacyEnabled: _isPrivacyEnabled,
        resources: updatedResources,
        speedups: updatedSpeedups,
        troops: updatedTroops,
        updatedAt: DateTime.now(),
      );

      await _repository.saveProfile(updatedProfile);
      // مزامنة سحابية خلفية غير معطلة (REQ-44)
      _syncService.syncCurrentPlayerProfile();

      if (mounted) {
        setState(() {
          _profile = updatedProfile;
          _isSaving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ أثناء الحفظ: $e'),
            backgroundColor: AppColors.statusDanger,
          ),
        );
      }
    }
  }

  Future<void> _submitCoordinatorChange() async {
    final rawCode = _newCoordinatorCodeController.text.trim();
    if (rawCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال رمز الربط أولاً'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isChangingCoordinator = true);
    try {
      final res = await SupabaseAuthService.instance.redeemInvitationCode(rawCode);

      if (!mounted) return;

      if (!res.success) {
        // يبقى الارتباط الحالي سليماً تماماً دون تغيير
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.errorMessage ?? 'فشل التحقق من رمز الربط أو انتهت صلاحيته'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      // نجاح العملية: تحديث المنسق المرتبط مع حفظ كامل بيانات اللاعب والتاريخ
      final newCoordinatorName = res.coordinatorId ?? 'المنسق الجديد';
      setState(() {
        _coordinatorNameController.text = newCoordinatorName;
        _newCoordinatorCodeController.clear();
      });

      if (_profile != null) {
        final updatedProfile = _profile!.copyWith(
          coordinatorName: newCoordinatorName,
          updatedAt: DateTime.now(),
        );
        await _repository.saveProfile(updatedProfile);
        _syncService.syncCurrentPlayerProfile();
        if (mounted) {
          setState(() => _profile = updatedProfile);
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تغيير المنسق المرتبط بنجاح إلى: $newCoordinatorName'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    } finally {
      if (mounted) setState(() => _isChangingCoordinator = false);
    }
  }

  Future<void> _syncWithCloud() async {
    setState(() => _isSyncing = true);
    try {
      final success = await _syncService.syncCurrentPlayerProfile();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? (_syncService.isCloudAvailable
                      ? 'تمت مزامنة بيانات القلعة والمخزون سحابياً بنجاح.'
                      : 'تم الحفظ محلياً (وضع العمل دون اتصال).')
                  : 'تعذرت المزامنة السحابية، تم الحفظ محلياً.',
            ),
            backgroundColor:
                success ? AppColors.statusSuccess : AppColors.statusWarning,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  void _confirmClearInputs() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد مسح إدخالات القسم الحالي'),
          content: const Text(
            'هل أنت متأكد من رغبتك في تصفير حقول القسم المفتوح حالياً؟\nلن يتم مسح بياناتك المحفوظة مسبقاً إلا إذا ضغطت على زر الحفظ.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _clearCurrentSectionInputs();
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

  void _clearCurrentSectionInputs() {
    setState(() {
      if (_activeSection == 1) {
        for (final m in _resControllers.values) {
          m['direct']!.text = '0';
          m['bag']!.text = '0';
          m['boxes']!.text = '0';
        }
      } else if (_activeSection == 2) {
        for (final c in _spdControllers.values) {
          c.text = '0';
        }
      } else if (_activeSection == 3) {
        for (final m in _troopTierControllers.values) {
          for (final c in m.values) {
            c.text = '0';
          }
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تصفير مدخلات القسم الحالي بنجاح.')),
    );
  }

  void _showTemplatesDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('اختيار قالب جاهز للقلعة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.shield_outlined,
                    color: AppColors.primaryBronze,
                  ),
                  title: const Text('قلعة هجومية متقدمة (C40 - VIP)'),
                  subtitle: const Text(
                    'مستوى 40، أمير 60، مجد 5، جيش مذهب ومدرع وخارق 12',
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _applyTemplate(1);
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(
                    Icons.castle_outlined,
                    color: AppColors.secondaryNavy,
                  ),
                  title: const Text('قلعة دفاعية قياسية (C35 - دعم)'),
                  subtitle: const Text(
                    'مستوى 35، أمير 50، مجد 2، تشكيلات متوازنة',
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _applyTemplate(2);
                  },
                ),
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

  void _applyTemplate(int templateId) {
    setState(() {
      if (templateId == 1) {
        _castleLevelController.text = '40';
        _princeLevelController.text = '60';
        _gloryLevelController.text = '5';
        _combatPowerController.text = '120000000';
        for (final k in _troopKinds) {
          _troopTierControllers[k]!['مذهب']!.text = '300000';
          _troopTierControllers[k]!['مدرع']!.text = '400000';
          _troopTierControllers[k]!['خارق 12']!.text = '350000';
          _troopTierControllers[k]!['خارق 11']!.text = '200000';
        }
      } else {
        _castleLevelController.text = '35';
        _princeLevelController.text = '50';
        _gloryLevelController.text = '2';
        _combatPowerController.text = '65000000';
        for (final k in _troopKinds) {
          _troopTierControllers[k]!['مذهب']!.text = '100000';
          _troopTierControllers[k]!['مدرع']!.text = '200000';
          _troopTierControllers[k]!['خارق 12']!.text = '150000';
          _troopTierControllers[k]!['خارق 11']!.text = '100000';
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تطبيق القالب الجاهز على الحقول بنجاح.')),
    );
  }

  void _showCoordinatorBoundsDialog() {
    final castleCtrl = TextEditingController(
      text: '${_levelBounds.maxCastleLevel}',
    );
    final princeCtrl = TextEditingController(
      text: '${_levelBounds.maxPrinceLevel}',
    );
    final gloryCtrl = TextEditingController(
      text: '${_levelBounds.maxGloryLevel}',
    );
    final eagleCtrl = TextEditingController(
      text: '${_levelBounds.maxEagleLevel}',
    );
    final oldTitanCtrl = TextEditingController(
      text: '${_levelBounds.maxOldTitanLevel}',
    );
    final newTitanCtrl = TextEditingController(
      text: '${_levelBounds.maxNewTitanLevel}',
    );
    final glandCtrl = TextEditingController(
      text: '${_levelBounds.maxGlandLevel}',
    );
    final starCtrl = TextEditingController(
      text: '${_levelBounds.maxStarLevel}',
    );

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.tune, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('إعدادات حدود المستويات (المنسق والمالك)'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'الحدود المعتمدة: المارد القديم 350، المارد الجديد 450، الغدة 45، النجومية 8. الحدود الأخرى قابلة للتعديل بحسب تحديثات اللعبة.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: castleCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف مستوى القلعة',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: princeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف مستوى الأمير',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: gloryCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف مستوى المجد',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: eagleCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف مستوى النسر',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: oldTitanCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف المارد القديم (معتمد 350)',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: newTitanCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف المارد الجديد (معتمد 450)',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: glandCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف الغدة (معتمد 45)',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: starCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سقف النجومية (معتمد 8)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newBounds = _levelBounds.copyWith(
                  maxCastleLevel: int.tryParse(castleCtrl.text.trim()) ?? 40,
                  maxPrinceLevel: int.tryParse(princeCtrl.text.trim()) ?? 60,
                  maxGloryLevel: int.tryParse(gloryCtrl.text.trim()) ?? 5,
                  maxEagleLevel: int.tryParse(eagleCtrl.text.trim()) ?? 30,
                  maxOldTitanLevel:
                      int.tryParse(oldTitanCtrl.text.trim()) ?? 350,
                  maxNewTitanLevel:
                      int.tryParse(newTitanCtrl.text.trim()) ?? 450,
                  maxGlandLevel: int.tryParse(glandCtrl.text.trim()) ?? 45,
                  maxStarLevel: int.tryParse(starCtrl.text.trim()) ?? 8,
                );
                await _repository.saveLevelBounds(newBounds);
                if (mounted) {
                  setState(() => _levelBounds = newBounds);
                }
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم تحديث حدود المستويات بنجاح.'),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
              ),
              child: const Text('حفظ الحدود'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // قاعدة الرفض الافتراضي: حجب استعراض أو تعديل بيانات القلعة والمخزون للحسابات غير المعتمدة
    final session = SupabaseAuthService.instance.currentSession;
    if (session.isAuthenticated && session.accountStatus != AccountStatus.active) {
      return Scaffold(
        key: const Key('player_profile_access_denied_scaffold'),
        appBar: AppBar(
          title: const Text('غير مصرح بالوصول'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline, size: 64, color: AppColors.statusDanger),
                const SizedBox(height: 16),
                const Text(
                  'ملف القلعة محجوب',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'حسابك قيد الاعتماد. لا يمكنك استعراض أو تعديل بيانات القلعة والمخزون حتى اكتمال التفعيل الرسمي.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  key: const Key('player_profile_access_denied_back_btn'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('العودة'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        title: const Text('بيانات القلعة والجيش والمخزون'),
        actions: [
          const KingdomSelectorWidget(),
          IconButton(
            key: const Key('sync_player_profile_btn'),
            tooltip: 'مزامنة مع السحابة',
            icon: _isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_sync_outlined),
            onPressed: _isSyncing ? null : _syncWithCloud,
          ),
          IconButton(
            tooltip: 'اختيار قالب جاهز',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: _showTemplatesDialog,
          ),
          IconButton(
            tooltip: 'ضبط حدود المستويات (المنسق)',
            icon: const Icon(Icons.tune),
            onPressed: _showCoordinatorBoundsDialog,
          ),
          IconButton(
            tooltip: 'مسح إدخالات القسم الحالي',
            icon: const Icon(Icons.cleaning_services_outlined),
            onPressed: _confirmClearInputs,
          ),
          IconButton(
            tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 20,
            ),
            onPressed: widget.onToggleTheme,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    children: [
                      _buildHeaderCard(cardBg, borderColor, textMuted, theme),
                      const SizedBox(height: 12),
                      _buildSectionSelector(cardBg, borderColor, textMuted),
                      const SizedBox(height: 14),
                      if (_activeSection == 0)
                        _buildGeneralInfoSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      if (_activeSection == 1)
                        _buildResourcesEditSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      if (_activeSection == 2)
                        _buildSpeedupsEditSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      if (_activeSection == 3)
                        _buildTroopsEditSection(cardBg, borderColor, textMuted),
                      if (_activeSection == 4)
                        _buildTacticalEntitiesSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildHeaderCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
    ThemeData theme,
  ) {
    final p = _profile!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryBronze.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primaryBronze, width: 1.5),
            ),
            child: const Center(
              child: Icon(
                Icons.shield_outlined,
                color: AppColors.primaryBronze,
                size: 24,
              ),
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
                      p.castleName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (p.allianceTag.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.secondaryNavy.withValues(
                            alpha: 0.18,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '[${p.allianceTag}]',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.secondaryNavy,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'اللاعب: ${p.playerName} • م#${p.kingdomNumber} • قلعة ${p.castleLevel} • أمير ${p.princeLevel} • مجد ${p.gloryLevel}',
                  style: TextStyle(fontSize: 11, color: textMuted),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('القوة القتالية', style: TextStyle(fontSize: 10)),
              const SizedBox(height: 2),
              Text(
                CalculatorSettingsRepository.formatNumberWithUnit(
                  p.combatPower,
                  NumberDisplayUnit.compactMillions,
                ),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryBronze,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionSelector(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final sections = [
      'القلعة',
      'الموارد',
      'التسريعات',
      'الجيش',
      'الكيانات التكتيكية',
    ];
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(sections.length, (idx) {
            final isSelected = _activeSection == idx;
            return InkWell(
              key: Key('profile_tab_$idx'),
              onTap: () => setState(() => _activeSection = idx),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primaryBronze.withValues(alpha: 0.22)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  border: isSelected
                      ? Border.all(color: AppColors.primaryBronze)
                      : null,
                ),
                child: Text(
                  sections[idx],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? AppColors.primaryBronze : null,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildGeneralInfoSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'بيانات القلعة والمملكة والمنسق',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  key: const Key('profile_castle_name_input'),
                  controller: _castleNameController,
                  decoration: const InputDecoration(
                    labelText: 'اسم القلعة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextFormField(
                  key: const Key('profile_uid_input'),
                  controller: _playerUidController,
                  decoration: const InputDecoration(
                    labelText: 'معرف اللاعب الفريد (UID)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _playerNameController,
                  decoration: const InputDecoration(
                    labelText: 'اسم اللاعب',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('player_current_coordinator_display'),
                  controller: _coordinatorNameController,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'المنسق المرتبط (معتمد)',
                    prefixIcon: Icon(Icons.verified_user_outlined, size: 18),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _kingdomNumberController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رقم المملكة (1 إلى 1000)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _kingdomNameController,
                  decoration: const InputDecoration(
                    labelText: 'اسم المملكة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _allianceTagController,
                  decoration: const InputDecoration(
                    labelText: 'وسم التحالف (مثل VIP)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // بطاقة ارتباط المنسق وتغييره برمز الربط السريع
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryBronze.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.primaryBronze.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.link, size: 20, color: AppColors.primaryBronze),
                    SizedBox(width: 8),
                    Text(
                      'تغيير المنسق المرتبط (رمز الربط السريع)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'أدخل رمز الربط المكون من 6 أرقام والمقدم من المنسق الجديد أو صاحب المملكة لتأكيد النقل.',
                  style: TextStyle(color: textMuted, fontSize: 11),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('coordinator_link_code_input'),
                        controller: _newCoordinatorCodeController,
                        decoration: const InputDecoration(
                          hintText: 'رمز الربط (مثال: 123456)',
                          border: OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: Icon(Icons.qr_code_2, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      key: const Key('submit_coordinator_change_btn'),
                      onPressed: _isChangingCoordinator ? null : _submitCoordinatorChange,
                      icon: _isChangingCoordinator
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: const Text('تغيير المنسق'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBronze,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'المستويات الأساسية (الحدود القصوى: قلعة ${_levelBounds.maxCastleLevel}، أمير ${_levelBounds.maxPrinceLevel}، مجد ${_levelBounds.maxGloryLevel})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _castleLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'مستوى القلعة (1 - ${_levelBounds.maxCastleLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _princeLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'مستوى الأمير (1 - ${_levelBounds.maxPrinceLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _gloryLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'مستوى المجد (0 - ${_levelBounds.maxGloryLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MultiplierInputField(
            controller: _combatPowerController,
            label: 'القوة القتالية الإجمالية (بالمليون / المليار)',
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          _buildPrivacyCard(cardBg, borderColor, textMuted),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ بيانات القلعة والمملكة',
            () => _saveProfileSection('تم حفظ بيانات القلعة والمملكة بنجاح.'),
            key: const Key('profile_save_btn'),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyCard(Color cardBg, Color borderColor, Color textMuted) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _isPrivacyEnabled
            ? AppColors.primaryBronze.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _isPrivacyEnabled
              ? AppColors.primaryBronze.withValues(alpha: 0.5)
              : borderColor,
        ),
      ),
      child: Row(
        children: [
          Icon(
            _isPrivacyEnabled ? Icons.lock_outline : Icons.lock_open_outlined,
            color: _isPrivacyEnabled ? AppColors.primaryBronze : textMuted,
            size: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'خصوصية القلعة والمخزون (REQ-42)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isPrivacyEnabled
                      ? 'الخصوصية مفعلة: تُحجب بيانات القلعة والمخزون عن منسق المملكة حمايةً لسرية مواردك (RLS Enforcement).'
                      : 'الخصوصية معطلة: يُسمح لمنسق المملكة بالاطلاع على تشكيلة القلعة ومخزونها للتخطيط الحربي.',
                  style: TextStyle(
                    fontSize: 11,
                    color: textMuted,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('castle_privacy_switch'),
            value: _isPrivacyEnabled,
            activeThumbColor: AppColors.primaryBronze,
            onChanged: (val) {
              setState(() => _isPrivacyEnabled = val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTacticalEntitiesSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'الكيانات والتعزيزات التكتيكية المتقدمة',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _oldTitanLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'المارد القديم (سقف ${_levelBounds.maxOldTitanLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _newTitanLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'المارد الجديد (سقف ${_levelBounds.maxNewTitanLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _glandLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'مستوى الغدة (سقف ${_levelBounds.maxGlandLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _starLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'مستوى النجومية (سقف ${_levelBounds.maxStarLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _eagleLevelController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'مستوى النسر (سقف ${_levelBounds.maxEagleLevel})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _eagleRankController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رتبة النسر (1 - 10)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'أعداد البطاقات حسب الفئة:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _cardsGoldController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'البطاقات الذهبية',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _cardsRedController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'البطاقات الحمراء',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _cardsPurpleController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'البطاقات الأرجوانية',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _redMarchController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'تسريع المسيرة الحمراء (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _blueMarchController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'تسريع المسيرة الزرقاء (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MultiplierInputField(
            controller: _superEnergyController,
            label: 'الطاقة الخارقة المتاحة',
          ),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ الكيانات التكتيكية',
            () => _saveProfileSection('تم حفظ الكيانات التكتيكية بنجاح.'),
          ),
        ],
      ),
    );
  }

  Widget _buildResourcesEditSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final resLabels = {
      'wheat': 'القمح',
      'wood': 'الخشب',
      'iron': 'الحديد',
      'silver': 'الفضة',
      'crystal': 'البلور',
      'meteor': 'النيزك',
      'antidote': 'الترياق',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              const Text(
                'أرصدة الموارد السبعة (الشريط العلوي، الحقيبة، والمتاح الفعلي)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              ElevatedButton.icon(
                key: const Key('open_resource_boxes_screen_btn'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ResourceBoxesScreen(
                        repository: _repository,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.inventory_2_outlined, size: 16),
                label: const Text('جدول صناديق الموارد المستقل'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: const Color(0xFF1A1408),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'المتاح الفعلي = المباشر (الشريط العلوي) + الحقيبة. الصناديق لها جدول مستقل ولا تضاف تلقائياً للإجمالي الفعلي.',
            style: TextStyle(fontSize: 11, color: textMuted),
          ),
          const SizedBox(height: 12),
          ...resLabels.entries.map((e) {
            return _buildResourceRow(e.value, e.key, textMuted);
          }),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ مخزون الموارد',
            () => _saveProfileSection('تم حفظ مخزون الموارد بنجاح.'),
          ),
        ],
      ),
    );
  }

  Widget _buildResourceRow(String label, String resKey, Color textMuted) {
    final direct = double.tryParse(_resControllers[resKey]!['direct']!.text.trim()) ?? 0.0;
    final bag = double.tryParse(_resControllers[resKey]!['bag']!.text.trim()) ?? 0.0;
    final availableTotal = direct + bag;

    String formatVal(double val) {
      if (val >= 1000000000) return '${(val / 1000000000).toStringAsFixed(2)}B';
      if (val >= 1000000) return '${(val / 1000000).toStringAsFixed(2)}M';
      if (val >= 1000) return '${(val / 1000).toStringAsFixed(1)}K';
      return val.toStringAsFixed(0);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'المتاح الفعلي: ${formatVal(availableTotal)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: MultiplierInputField(
                  controller: _resControllers[resKey]!['direct']!,
                  label: 'المباشر (الشريط العلوي)',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MultiplierInputField(
                  controller: _resControllers[resKey]!['bag']!,
                  label: 'الحقيبة',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedupsEditSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final labels = {
      'm1': '1 دقيقة',
      'm5': '5 دقائق',
      'm15': '15 دقيقة',
      'm30': '30 دقيقة',
      'h1': '1 ساعة',
      'h2': '2 ساعة',
      'h8': '8 ساعات',
      'h12': '12 ساعة',
      'h24': '24 ساعة',
      'boxes2h': 'صناديق 2س',
    };

    // حساب إجمالي ساعات التسريع
    var totalMin = 0;
    final minMap = {
      'm1': 1,
      'm5': 5,
      'm15': 15,
      'm30': 30,
      'h1': 60,
      'h2': 120,
      'h8': 480,
      'h12': 720,
      'h24': 1440,
      'boxes2h': 120,
    };
    _spdControllers.forEach((k, ctrl) {
      final val = int.tryParse(ctrl.text.trim()) ?? 0;
      totalMin += val * (minMap[k] ?? 0);
    });
    final totalHours = totalMin / 60.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Text(
                'مخزون فئات التسريع المعتمدة (الحر، التدريب، العلاج، وصناديق 2س)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBronze.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'الإجمالي: ${totalHours.toStringAsFixed(1)} ساعة',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBronze,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    key: const Key('open_speedup_allocator_screen_btn'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SpeedupConverterScreen(
                            profileRepository: _repository,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.speed_outlined, size: 16),
                    label: const Text('موزع التسريعات'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBronze,
                      foregroundColor: const Color(0xFF1A1408),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'الفئات مقسمة بوضوح بين التسريع الحر، التدريب، العلاج، وصناديق 2س.',
            style: TextStyle(fontSize: 11, color: textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: labels.entries.map((e) {
              return SizedBox(
                width: 130,
                child: MultiplierInputField(
                  controller: _spdControllers[e.key]!,
                  label: e.value,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ مخزون التسريعات',
            () => _saveProfileSection('تم حفظ مخزون التسريعات بنجاح.'),
          ),
        ],
      ),
    );
  }

  Widget _buildTroopsEditSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    var grandTotal = 0;
    final allTiers = [..._primaryTiers, ..._extraTiers];
    for (final k in _troopKinds) {
      var kindSum = 0;
      for (final t in allTiers) {
        kindSum += int.tryParse(_troopTierControllers[k]![t]!.text.trim()) ?? 0;
      }
      grandTotal += kindSum;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Text(
                'جدول الجيش الفعلي للقلعة',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              Text(
                'إجمالي الجيش: $grandTotal جندي',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryBronze,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _showExtraTiers
                      ? 'الرتب الإضافية (10 إلى 1) معروضة'
                      : 'معروض الرتب الأساسية الـ 4 فقط',
                  style: TextStyle(fontSize: 11, color: textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showExtraTiers = !_showExtraTiers),
                icon: Icon(
                  _showExtraTiers ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                ),
                label: Text(
                  _showExtraTiers
                      ? 'طي الرتب الإضافية'
                      : 'عرض المزيد (الرتب 10-1)',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._troopKinds.map((k) => _buildTroopKindCard(k)),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ جدول الجيش الفعلي',
            () => _saveProfileSection('تم حفظ جدول الجيش الفعلي بنجاح.'),
          ),
        ],
      ),
    );
  }

  Widget _buildTroopKindCard(String kindName) {
    final visibleTiers = _showExtraTiers
        ? [..._primaryTiers, ..._extraTiers]
        : _primaryTiers;
    var kindTotal = 0;
    for (final t in [..._primaryTiers, ..._extraTiers]) {
      kindTotal +=
          int.tryParse(_troopTierControllers[kindName]![t]!.text.trim()) ?? 0;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                kindName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'المجموع: $kindTotal',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryBronze,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: visibleTiers.map((t) {
              return SizedBox(
                width: 105,
                child: MultiplierInputField(
                  controller: _troopTierControllers[kindName]![t]!,
                  label: t,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton(String label, VoidCallback onSave, {Key? key}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        key: key,
        onPressed: _isSaving ? null : onSave,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryBronze,
          foregroundColor: const Color(0xFF1A1408),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: _isSaving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}
