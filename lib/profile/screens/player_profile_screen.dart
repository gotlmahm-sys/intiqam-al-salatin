import 'package:flutter/material.dart';

import '../../calculators/components/multiplier_input_field.dart';
import '../../calculators/models/calculator_display_settings.dart';
import '../../calculators/screens/speedup_converter_screen.dart';
import '../../calculators/training_calculator_screen.dart';
import '../../coordinator/services/data_request_repository.dart';
import '../../core/services/cloud_data_sync_service.dart';
import '../../core/services/data_ownership_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../core/widgets/platform_top_header.dart';
import '../../theme.dart';
import '../models/player_castle_template.dart';
import '../models/player_profile.dart';
import '../models/speedup_consumption_record.dart';
import '../services/player_coordinator_sharing_service.dart';
import '../services/player_profile_repository.dart';
import 'backup_restore_screen.dart';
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
  final PlayerCoordinatorSharingService? sharingService;
  final DataRequestRepository? requestRepository;
  final VoidCallback? onGlobalHome;
  final VoidCallback? onSectionHome;

  const PlayerProfileScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.syncService,
    this.sharingService,
    this.requestRepository,
    this.onGlobalHome,
    this.onSectionHome,
  });

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  late final PlayerProfileRepository _repository;
  late final CloudDataSyncService _syncService;
  late final PlayerCoordinatorSharingService _sharingService;
  late final DataRequestRepository _requestRepo;
  List<CoordinatorDataRequest> _coordinatorRequests = [];
  Map<String, PlayerDataResponse> _playerResponsesByRequestId = {};
  bool _isLoadingRequests = false;
  DateTime? _lastArmySharedAt;
  DateTime? _lastResourcesSharedAt;
  DateTime? _lastSpeedupsSharedAt;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSyncing = false;
  PlayerProfile? _profile;
  CoordinatorLevelBounds _levelBounds = const CoordinatorLevelBounds();

  // مفتاح خصوصية القلعة والمخزون (REQ-42)
  bool _isPrivacyEnabled = true;

  // إظهار/إخفاء الرتب الإضافية (10 إلى 1)
  bool _showExtraTiers = false;

  // سجل استهلاك التسريعات لآخر 90 يوماً (REQ-17)
  List<SpeedupConsumptionRecord> _speedupRecords = [];
  double _totalSpeedupHoursConsumed = 0.0;
  bool _isLoadingSpeedupRecords = false;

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

  // تتبع وقت انتهاء درع الحماية (بتوقيت UTC)
  DateTime? _peaceShieldExpiresAt;

  // Controllers for Tactical Extra Fields
  final _oldTitanLevelController = TextEditingController();
  final _newTitanLevelController = TextEditingController();
  final _oldTitanAttackController = TextEditingController();
  final _oldTitanDefenseController = TextEditingController();
  final _newTitanAttackController = TextEditingController();
  final _newTitanDefenseController = TextEditingController();
  final _newTitanHpController = TextEditingController();
  final _glandLevelController = TextEditingController();
  final _starLevelController = TextEditingController();
  final _eagleLevelController = TextEditingController();
  final _eagleRankController = TextEditingController();
  final _cardsGoldController = TextEditingController();
  final _cardsRedController = TextEditingController();
  final _cardsPurpleController = TextEditingController();
  final _cardsActivationRateController = TextEditingController();
  final _princeSealsLevelController = TextEditingController();
  final _militarySealsLevelController = TextEditingController();
  final _sealsPrinceCountController = TextEditingController();
  final _sealsMilitaryCountController = TextEditingController();
  final _sealsGloryCountController = TextEditingController();
  final _heroesCountController = TextEditingController();
  final _maxHeroLevelController = TextEditingController();
  final _heroesGoldRankController = TextEditingController();
  final _heroesPurpleRankController = TextEditingController();
  final _heroesBlueRankController = TextEditingController();
  final _redMarchController = TextEditingController();
  final _blueMarchController = TextEditingController();
  final _superEnergyController = TextEditingController();

  // الخصائص التكتيكية المعتمدة (مشاة، رماة، فرسان)
  final _infantryAtkController = TextEditingController();
  final _infantryDefController = TextEditingController();
  final _infantryHpController = TextEditingController();
  final _archersAtkController = TextEditingController();
  final _archersDefController = TextEditingController();
  final _archersHpController = TextEditingController();
  final _cavalryAtkController = TextEditingController();
  final _cavalryDefController = TextEditingController();
  final _cavalryHpController = TextEditingController();

  // العلاج ومصابي المستشفى
  final _hospitalWoundedController = TextEditingController();
  final _hospitalCapacityController = TextEditingController();
  final _healingSpeedController = TextEditingController();

  // التدريب والتجنيد
  final _trainingCapacityController = TextEditingController();
  final _unitsInTrainingController = TextEditingController();
  final _trainingSpeedController = TextEditingController();

  // القوالب التكتيكية
  List<PlayerCastleTemplate> _castleTemplates = [];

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
    _sharingService =
        widget.sharingService ?? PlayerCoordinatorSharingService();
    _requestRepo = widget.requestRepository ?? LocalDataRequestRepository();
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
    _oldTitanAttackController.dispose();
    _oldTitanDefenseController.dispose();
    _newTitanAttackController.dispose();
    _newTitanDefenseController.dispose();
    _newTitanHpController.dispose();
    _cardsActivationRateController.dispose();
    _princeSealsLevelController.dispose();
    _militarySealsLevelController.dispose();
    _sealsPrinceCountController.dispose();
    _sealsMilitaryCountController.dispose();
    _sealsGloryCountController.dispose();
    _heroesCountController.dispose();
    _maxHeroLevelController.dispose();
    _heroesGoldRankController.dispose();
    _heroesPurpleRankController.dispose();
    _heroesBlueRankController.dispose();
    _infantryAtkController.dispose();
    _infantryDefController.dispose();
    _infantryHpController.dispose();
    _archersAtkController.dispose();
    _archersDefController.dispose();
    _archersHpController.dispose();
    _cavalryAtkController.dispose();
    _cavalryDefController.dispose();
    _cavalryHpController.dispose();
    _hospitalWoundedController.dispose();
    _hospitalCapacityController.dispose();
    _healingSpeedController.dispose();
    _trainingCapacityController.dispose();
    _unitsInTrainingController.dispose();
    _trainingSpeedController.dispose();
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
    await _loadSpeedupConsumptionRecords();
    await _loadCoordinatorRequests(p.playerUid, p.kingdomNumber);
    DateTime? lastArmy;
    DateTime? lastRes;
    DateTime? lastSpd;
    if (p.playerUid.isNotEmpty) {
      lastArmy = await _sharingService.getLastSharedTimestamp(
        'army',
        p.playerUid,
        kingdomNumber: p.kingdomNumber,
      );
      lastRes = await _sharingService.getLastSharedTimestamp(
        'resources',
        p.playerUid,
        kingdomNumber: p.kingdomNumber,
      );
      lastSpd = await _sharingService.getLastSharedTimestamp(
        'speedups',
        p.playerUid,
        kingdomNumber: p.kingdomNumber,
      );
    }
    if (mounted) {
      setState(() {
        _profile = p;
        _levelBounds = bounds;
        _isPrivacyEnabled = p.isPrivacyEnabled;
        _lastArmySharedAt = lastArmy;
        _lastResourcesSharedAt = lastRes;
        _lastSpeedupsSharedAt = lastSpd;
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
        _peaceShieldExpiresAt = p.peaceShieldExpiresAt;

        _oldTitanAttackController.text = p.oldTitanAttackPct > 0
            ? p.oldTitanAttackPct.toString()
            : '';
        _oldTitanDefenseController.text = p.oldTitanDefensePct > 0
            ? p.oldTitanDefensePct.toString()
            : '';
        _newTitanAttackController.text = p.newTitanAttackPct > 0
            ? p.newTitanAttackPct.toString()
            : '';
        _newTitanDefenseController.text = p.newTitanDefensePct > 0
            ? p.newTitanDefensePct.toString()
            : '';
        _newTitanHpController.text = p.newTitanHpPct > 0
            ? p.newTitanHpPct.toString()
            : '';

        final goldCards = p.cardsCount['ذهبية'] ?? 0;
        final redCards = p.cardsCount['حمراء'] ?? 0;
        final purpleCards = p.cardsCount['أرجوانية'] ?? 0;
        _cardsGoldController.text = goldCards > 0 ? goldCards.toString() : '';
        _cardsRedController.text = redCards > 0 ? redCards.toString() : '';
        _cardsPurpleController.text = purpleCards > 0
            ? purpleCards.toString()
            : '';
        _cardsActivationRateController.text = p.cardsActivationRate > 0
            ? p.cardsActivationRate.toString()
            : '';

        _princeSealsLevelController.text = p.princeSealsLevel > 0
            ? p.princeSealsLevel.toString()
            : '';
        _militarySealsLevelController.text = p.militarySealsLevel > 0
            ? p.militarySealsLevel.toString()
            : '';
        final princeSeals = p.sealsCount['أختام الأمير'] ?? 0;
        final militarySeals = p.sealsCount['أختام الجيش'] ?? 0;
        final glorySeals = p.sealsCount['أختام المجد'] ?? 0;
        _sealsPrinceCountController.text = princeSeals > 0
            ? princeSeals.toString()
            : '';
        _sealsMilitaryCountController.text = militarySeals > 0
            ? militarySeals.toString()
            : '';
        _sealsGloryCountController.text = glorySeals > 0
            ? glorySeals.toString()
            : '';

        _heroesCountController.text = p.heroesCount > 0
            ? p.heroesCount.toString()
            : '';
        _maxHeroLevelController.text = p.maxHeroLevel > 0
            ? p.maxHeroLevel.toString()
            : '';
        final goldHeroes = p.heroesCountByRank['ذهبي'] ?? 0;
        final purpleHeroes = p.heroesCountByRank['أرجواني'] ?? 0;
        final blueHeroes = p.heroesCountByRank['أزرق'] ?? 0;
        _heroesGoldRankController.text = goldHeroes > 0
            ? goldHeroes.toString()
            : '';
        _heroesPurpleRankController.text = purpleHeroes > 0
            ? purpleHeroes.toString()
            : '';
        _heroesBlueRankController.text = blueHeroes > 0
            ? blueHeroes.toString()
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

        _infantryAtkController.text = p.infantryAttributeAttack > 0
            ? p.infantryAttributeAttack.toString()
            : '';
        _infantryDefController.text = p.infantryAttributeDefense > 0
            ? p.infantryAttributeDefense.toString()
            : '';
        _infantryHpController.text = p.infantryAttributeHp > 0
            ? p.infantryAttributeHp.toString()
            : '';
        _archersAtkController.text = p.archersAttributeAttack > 0
            ? p.archersAttributeAttack.toString()
            : '';
        _archersDefController.text = p.archersAttributeDefense > 0
            ? p.archersAttributeDefense.toString()
            : '';
        _archersHpController.text = p.archersAttributeHp > 0
            ? p.archersAttributeHp.toString()
            : '';
        _cavalryAtkController.text = p.cavalryAttributeAttack > 0
            ? p.cavalryAttributeAttack.toString()
            : '';
        _cavalryDefController.text = p.cavalryAttributeDefense > 0
            ? p.cavalryAttributeDefense.toString()
            : '';
        _cavalryHpController.text = p.cavalryAttributeHp > 0
            ? p.cavalryAttributeHp.toString()
            : '';

        _hospitalWoundedController.text = p.hospitalWounded > 0
            ? p.hospitalWounded.toString()
            : '';
        _hospitalCapacityController.text = p.hospitalCapacity > 0
            ? p.hospitalCapacity.toString()
            : '';
        _healingSpeedController.text = p.healingSpeedPct > 0
            ? p.healingSpeedPct.toString()
            : '';

        _trainingCapacityController.text = p.trainingCapacity > 0
            ? p.trainingCapacity.toString()
            : '';
        _unitsInTrainingController.text = p.unitsInTraining > 0
            ? p.unitsInTraining.toString()
            : '';
        _trainingSpeedController.text = p.trainingSpeedPct > 0
            ? p.trainingSpeedPct.toString()
            : '';

        _isLoading = false;
      });
      _loadTemplates();
    }
  }

  Future<void> _loadTemplates() async {
    try {
      final tpls = await PlayerCastleTemplate.getUserTemplates();
      if (mounted) {
        setState(() => _castleTemplates = tpls);
      }
    } catch (_) {}
  }

  Future<void> _loadSpeedupConsumptionRecords() async {
    if (mounted) setState(() => _isLoadingSpeedupRecords = true);
    try {
      final records = await _repository.getSpeedupConsumptionRecords();
      final totalHours = await _repository.getTotalSpeedupHoursConsumed();
      if (mounted) {
        setState(() {
          _speedupRecords = records;
          _totalSpeedupHoursConsumed = totalHours;
        });
      }
    } catch (_) {
      // التعامل الآمن مع الاستثناءات دون تعطيل الواجهة
    } finally {
      if (mounted) setState(() => _isLoadingSpeedupRecords = false);
    }
  }

  Future<void> _loadCoordinatorRequests([
    String? explicitPlayerUid,
    int? explicitKd,
  ]) async {
    if (!mounted) return;
    setState(() => _isLoadingRequests = true);
    try {
      final session = SupabaseAuthService.instance.currentSession;
      final cleanUid =
          (explicitPlayerUid != null && explicitPlayerUid.trim().isNotEmpty)
          ? explicitPlayerUid.trim()
          : _playerUidController.text.trim();
      final playerUid = cleanUid.isNotEmpty
          ? cleanUid
          : (session.isAuthenticated ? session.userId : 'player_local_default');
      final kd =
          explicitKd ??
          _parsePositiveInt(
            _kingdomNumberController.text,
            ActiveKingdomService.instance.activeKingdomNumber ?? 1205,
          );
      final allReqs = await _requestRepo.getKingdomRequests(kingdomNumber: kd);
      final targeted = allReqs.where((r) => r.isTargeting(playerUid)).toList();
      final responses = await _requestRepo.getPlayerResponses(
        playerUid,
        kingdomNumber: kd,
      );
      final map = {for (final res in responses) res.requestId: res};
      if (mounted) {
        setState(() {
          _coordinatorRequests = targeted;
          _playerResponsesByRequestId = map;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingRequests = false);
    }
  }

  void _showAddSpeedupConsumptionDialog() {
    String selectedType = 'universal';
    String selectedTier = 'h1';
    final quantityCtrl = TextEditingController(text: '1');
    final battleTitleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? validationError;

    final typeLabels = {
      'universal': 'تسريع حر',
      'training': 'تسريع تدريب',
      'healing': 'تسريع علاج',
      'building': 'تسريع مباني ومعهد',
      'boxes2h': 'صناديق 2س',
    };

    final tierLabels = {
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

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.speed, color: AppColors.primaryBronze),
                SizedBox(width: 8),
                Text('تسجيل استهلاك تسريع (REQ-17)'),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'تسجيل كمية التسريعات المستهلكة في معركة أو حدث وربطها بملف اللاعب:',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    key: const Key('speedup_record_type_dropdown'),
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'نوع التسريع',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: typeLabels.entries.map((e) {
                      return DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() {
                          selectedType = val;
                          if (val == 'boxes2h') {
                            selectedTier = 'boxes2h';
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const Key('speedup_record_tier_dropdown'),
                    initialValue: selectedTier,
                    decoration: const InputDecoration(
                      labelText: 'فئة الوقت',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: tierLabels.entries.map((e) {
                      return DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedTier = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('speedup_record_quantity_input'),
                    controller: quantityCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'الكمية المستهلكة (عدد القطع)',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      errorText: validationError,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('speedup_record_battle_title_input'),
                    controller: battleTitleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'عنوان المعركة أو المناسبة (اختياري)',
                      hintText: 'مثال: معركة قصر الخلافة أو حرب المجد',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('speedup_record_notes_input'),
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات إضافية (اختياري)',
                      border: OutlineInputBorder(),
                      isDense: true,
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
              ElevatedButton.icon(
                key: const Key('speedup_record_submit_btn'),
                onPressed: () async {
                  final rawQty = int.tryParse(quantityCtrl.text.trim());
                  if (rawQty == null || rawQty <= 0) {
                    setDialogState(() {
                      validationError =
                          'الكمية يجب أن تكون عدداً صحيحاً أكبر من صفر';
                    });
                    return;
                  }

                  try {
                    final record = SpeedupConsumptionRecord(
                      id: 'spd_cons_${DateTime.now().millisecondsSinceEpoch}',
                      userId:
                          SupabaseAuthService.instance.currentSession.userId,
                      kingdomNumber:
                          ActiveKingdomService.instance.activeKingdomNumber,
                      speedupType: selectedType,
                      tierKey: selectedTier,
                      quantity: rawQty,
                      battleTitle: battleTitleCtrl.text.trim(),
                      notes: notesCtrl.text.trim().isNotEmpty
                          ? notesCtrl.text.trim()
                          : null,
                      timestamp: DateTime.now().toUtc(),
                    );

                    await _repository.addSpeedupConsumptionRecord(record);
                    await _loadSpeedupConsumptionRecords();

                    if (!mounted || !ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تسجيل استهلاك التسريع بنجاح.'),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  } catch (e) {
                    setDialogState(() {
                      validationError = e.toString();
                    });
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: const Color(0xFF1A1408),
                ),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('تسجيل الاستهلاك'),
              ),
            ],
          ),
        ),
      ),
    );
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

  double _parsePositiveDouble(String text, [double fallback = 0.0]) {
    final val = double.tryParse(text.trim());
    if (val == null || val < 0) return fallback;
    return val;
  }

  int _parsePositiveInt(String text, [int fallback = 0]) {
    final val = int.tryParse(text.trim());
    if (val == null || val < 0) return fallback;
    return val;
  }

  String _formatSharedTime(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year;
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$y/$m/$d $h:$min';
  }

  ResourceBalance _getResFromControllers(String key) {
    return ResourceBalance(
      direct: _parsePositiveDouble(_resControllers[key]!['direct']!.text),
      bag: _parsePositiveDouble(_resControllers[key]!['bag']!.text),
      boxes: _parsePositiveDouble(_resControllers[key]!['boxes']!.text),
    );
  }

  Future<void> _saveProfileSection(String successMessage) async {
    if (_profile == null) return;

    if (_activeSection == 0) {
      final cleanCastleName = _castleNameController.text.trim();
      if (cleanCastleName.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى إدخال اسم القلعة لحفظ البيانات الأساسية.'),
            backgroundColor: AppColors.statusWarning,
          ),
        );
        return;
      }

      final castleLvlStr = _castleLevelController.text.trim();
      if (castleLvlStr.isNotEmpty) {
        final parsed = int.tryParse(castleLvlStr);
        if (parsed == null ||
            parsed < 1 ||
            parsed > _levelBounds.maxCastleLevel) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'مستوى القلعة يجب أن يكون رقماً صحيحاً بين 1 و ${_levelBounds.maxCastleLevel}.',
              ),
              backgroundColor: AppColors.statusWarning,
            ),
          );
          return;
        }
      }

      final princeLvlStr = _princeLevelController.text.trim();
      if (princeLvlStr.isNotEmpty) {
        final parsed = int.tryParse(princeLvlStr);
        if (parsed == null ||
            parsed < 1 ||
            parsed > _levelBounds.maxPrinceLevel) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'مستوى الأمير يجب أن يكون رقماً صحيحاً بين 1 و ${_levelBounds.maxPrinceLevel}.',
              ),
              backgroundColor: AppColors.statusWarning,
            ),
          );
          return;
        }
      }

      final gloryLvlStr = _gloryLevelController.text.trim();
      if (gloryLvlStr.isNotEmpty) {
        final parsed = int.tryParse(gloryLvlStr);
        if (parsed == null ||
            parsed < 0 ||
            parsed > _levelBounds.maxGloryLevel) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'مستوى المجد يجب أن يكون رقماً بين 0 و ${_levelBounds.maxGloryLevel}.',
              ),
              backgroundColor: AppColors.statusWarning,
            ),
          );
          return;
        }
      }

      final powerStr = _combatPowerController.text.trim();
      if (powerStr.isNotEmpty) {
        final parsed = double.tryParse(powerStr);
        if (parsed == null || parsed < 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'القوة القتالية يجب أن تكون رقماً موجباً غير سالب.',
              ),
              backgroundColor: AppColors.statusWarning,
            ),
          );
          return;
        }
      }
    }

    // التحقق من عدم وجود قيم سالبة في الأقسام التكتيكية دون تحويلها بصمت إلى أصفار
    bool hasNegativeOrInvalid = false;
    String invalidDetail = '';

    if (_activeSection == 1) {
      for (final kind in _troopKinds) {
        for (final t in [..._primaryTiers, ..._extraTiers]) {
          final tVal = _troopTierControllers[kind]![t]?.text.trim() ?? '';
          if (tVal.isNotEmpty) {
            final p = int.tryParse(tVal);
            if (p == null || p < 0) {
              hasNegativeOrInvalid = true;
              invalidDetail = '$kind $t';
              break;
            }
          }
        }
        if (hasNegativeOrInvalid) break;
      }
    } else if (_activeSection == 2) {
      for (final key in _resControllers.keys) {
        for (final sub in ['direct', 'bag', 'boxes']) {
          final rVal = _resControllers[key]![sub]?.text.trim() ?? '';
          if (rVal.isNotEmpty) {
            final p = double.tryParse(rVal);
            if (p == null || p < 0) {
              hasNegativeOrInvalid = true;
              invalidDetail = '$key ($sub)';
              break;
            }
          }
        }
        if (hasNegativeOrInvalid) break;
      }
    } else if (_activeSection == 3) {
      for (final key in _spdControllers.keys) {
        final sVal = _spdControllers[key]?.text.trim() ?? '';
        if (sVal.isNotEmpty) {
          final p = int.tryParse(sVal);
          if (p == null || p < 0) {
            hasNegativeOrInvalid = true;
            invalidDetail = key;
            break;
          }
        }
      }
    }

    if (hasNegativeOrInvalid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم اكتشاف قيمة سالبة أو غير صحيحة ($invalidDetail). يرجى تصحيحها قبل الحفظ.',
          ),
          backgroundColor: AppColors.statusWarning,
        ),
      );
      return;
    }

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
        m1: _parsePositiveInt(_spdControllers['m1']!.text),
        m5: _parsePositiveInt(_spdControllers['m5']!.text),
        m15: _parsePositiveInt(_spdControllers['m15']!.text),
        m30: _parsePositiveInt(_spdControllers['m30']!.text),
        h1: _parsePositiveInt(_spdControllers['h1']!.text),
        h2: _parsePositiveInt(_spdControllers['h2']!.text),
        h8: _parsePositiveInt(_spdControllers['h8']!.text),
        h12: _parsePositiveInt(_spdControllers['h12']!.text),
        h24: _parsePositiveInt(_spdControllers['h24']!.text),
        boxes2h: _parsePositiveInt(_spdControllers['boxes2h']!.text),
      );

      Map<String, int> getKindTierMap(String kind) {
        final map = <String, int>{};
        final allTiers = [..._primaryTiers, ..._extraTiers];
        for (final t in allTiers) {
          final val = _parsePositiveInt(_troopTierControllers[kind]![t]!.text);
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

      int cleanCastleLevel = _parsePositiveInt(
        _castleLevelController.text,
        _profile!.castleLevel > 0 ? _profile!.castleLevel : 1,
      );
      if (cleanCastleLevel < 1) cleanCastleLevel = 1;
      if (cleanCastleLevel > _levelBounds.maxCastleLevel) {
        cleanCastleLevel = _levelBounds.maxCastleLevel;
      }

      int cleanPrinceLevel = _parsePositiveInt(
        _princeLevelController.text,
        _profile!.princeLevel > 0 ? _profile!.princeLevel : 1,
      );
      if (cleanPrinceLevel < 1) cleanPrinceLevel = 1;
      if (cleanPrinceLevel > _levelBounds.maxPrinceLevel) {
        cleanPrinceLevel = _levelBounds.maxPrinceLevel;
      }

      int cleanGloryLevel = _parsePositiveInt(
        _gloryLevelController.text,
        _profile!.gloryLevel,
      );
      if (cleanGloryLevel < 0) cleanGloryLevel = 0;
      if (cleanGloryLevel > _levelBounds.maxGloryLevel) {
        cleanGloryLevel = _levelBounds.maxGloryLevel;
      }

      final updatedProfile = _profile!.copyWith(
        playerUid: _playerUidController.text.trim(),
        playerName: _playerNameController.text.trim(),
        castleName: _castleNameController.text.trim(),
        kingdomNumber: _parsePositiveInt(
          _kingdomNumberController.text,
          _profile!.kingdomNumber,
        ),
        kingdomName: _kingdomNameController.text.trim(),
        coordinatorName: _coordinatorNameController.text.trim(),
        allianceTag: _allianceTagController.text.trim(),
        castleLevel: cleanCastleLevel,
        princeLevel: cleanPrinceLevel,
        gloryLevel: cleanGloryLevel,
        combatPower: _parsePositiveDouble(
          _combatPowerController.text,
          _profile!.combatPower,
        ),
        oldTitanLevel: _parsePositiveInt(
          _oldTitanLevelController.text,
          _profile!.oldTitanLevel,
        ),
        newTitanLevel: _parsePositiveInt(
          _newTitanLevelController.text,
          _profile!.newTitanLevel,
        ),
        glandLevel: _parsePositiveInt(
          _glandLevelController.text,
          _profile!.glandLevel,
        ),
        starLevel: _parsePositiveInt(
          _starLevelController.text,
          _profile!.starLevel,
        ),
        eagleLevel: _parsePositiveInt(
          _eagleLevelController.text,
          _profile!.eagleLevel,
        ),
        eagleRank: _parsePositiveInt(
          _eagleRankController.text,
          _profile!.eagleRank,
        ),
        cardsCount: {
          'ذهبية': _parsePositiveInt(_cardsGoldController.text),
          'حمراء': _parsePositiveInt(_cardsRedController.text),
          'أرجوانية': _parsePositiveInt(_cardsPurpleController.text),
        },
        cardsActivationRate: _parsePositiveDouble(
          _cardsActivationRateController.text,
          _profile!.cardsActivationRate,
        ),
        princeSealsLevel: _parsePositiveInt(
          _princeSealsLevelController.text,
          _profile!.princeSealsLevel,
        ),
        militarySealsLevel: _parsePositiveInt(
          _militarySealsLevelController.text,
          _profile!.militarySealsLevel,
        ),
        sealsCount: {
          'أختام الأمير': _parsePositiveInt(_sealsPrinceCountController.text),
          'أختام الجيش': _parsePositiveInt(_sealsMilitaryCountController.text),
          'أختام المجد': _parsePositiveInt(_sealsGloryCountController.text),
        },
        heroesCount: _parsePositiveInt(
          _heroesCountController.text,
          _profile!.heroesCount,
        ),
        maxHeroLevel: _parsePositiveInt(
          _maxHeroLevelController.text,
          _profile!.maxHeroLevel,
        ),
        heroesCountByRank: {
          'ذهبي': _parsePositiveInt(_heroesGoldRankController.text),
          'أرجواني': _parsePositiveInt(_heroesPurpleRankController.text),
          'أزرق': _parsePositiveInt(_heroesBlueRankController.text),
        },
        oldTitanAttackPct: _parsePositiveDouble(
          _oldTitanAttackController.text,
          _profile!.oldTitanAttackPct,
        ),
        oldTitanDefensePct: _parsePositiveDouble(
          _oldTitanDefenseController.text,
          _profile!.oldTitanDefensePct,
        ),
        newTitanAttackPct: _parsePositiveDouble(
          _newTitanAttackController.text,
          _profile!.newTitanAttackPct,
        ),
        newTitanDefensePct: _parsePositiveDouble(
          _newTitanDefenseController.text,
          _profile!.newTitanDefensePct,
        ),
        newTitanHpPct: _parsePositiveDouble(
          _newTitanHpController.text,
          _profile!.newTitanHpPct,
        ),
        peaceShieldExpiresAt: _peaceShieldExpiresAt,
        clearPeaceShield: _peaceShieldExpiresAt == null,
        redMarchSpeed: _parsePositiveDouble(
          _redMarchController.text,
          _profile!.redMarchSpeed,
        ),
        blueMarchSpeed: _parsePositiveDouble(
          _blueMarchController.text,
          _profile!.blueMarchSpeed,
        ),
        superEnergy: _parsePositiveDouble(
          _superEnergyController.text,
          _profile!.superEnergy,
        ),
        infantryAttributeAttack: _parsePositiveDouble(
          _infantryAtkController.text,
          _profile!.infantryAttributeAttack,
        ),
        infantryAttributeDefense: _parsePositiveDouble(
          _infantryDefController.text,
          _profile!.infantryAttributeDefense,
        ),
        infantryAttributeHp: _parsePositiveDouble(
          _infantryHpController.text,
          _profile!.infantryAttributeHp,
        ),
        archersAttributeAttack: _parsePositiveDouble(
          _archersAtkController.text,
          _profile!.archersAttributeAttack,
        ),
        archersAttributeDefense: _parsePositiveDouble(
          _archersDefController.text,
          _profile!.archersAttributeDefense,
        ),
        archersAttributeHp: _parsePositiveDouble(
          _archersHpController.text,
          _profile!.archersAttributeHp,
        ),
        cavalryAttributeAttack: _parsePositiveDouble(
          _cavalryAtkController.text,
          _profile!.cavalryAttributeAttack,
        ),
        cavalryAttributeDefense: _parsePositiveDouble(
          _cavalryDefController.text,
          _profile!.cavalryAttributeDefense,
        ),
        cavalryAttributeHp: _parsePositiveDouble(
          _cavalryHpController.text,
          _profile!.cavalryAttributeHp,
        ),
        hospitalWounded: _parsePositiveInt(
          _hospitalWoundedController.text,
          _profile!.hospitalWounded,
        ),
        hospitalCapacity: _parsePositiveInt(
          _hospitalCapacityController.text,
          _profile!.hospitalCapacity,
        ),
        healingSpeedPct: _parsePositiveDouble(
          _healingSpeedController.text,
          _profile!.healingSpeedPct,
        ),
        trainingCapacity: _parsePositiveInt(
          _trainingCapacityController.text,
          _profile!.trainingCapacity,
        ),
        unitsInTraining: _parsePositiveInt(
          _unitsInTrainingController.text,
          _profile!.unitsInTraining,
        ),
        trainingSpeedPct: _parsePositiveDouble(
          _trainingSpeedController.text,
          _profile!.trainingSpeedPct,
        ),
        isPrivacyEnabled: _isPrivacyEnabled,
        resources: updatedResources,
        speedups: updatedSpeedups,
        troops: updatedTroops,
        updatedAt: DateTime.now(),
        isInitialized: true,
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

  Future<void> _showShareArmyDialog() async {
    if (_profile == null) return;
    final allTiers = [..._primaryTiers, ..._extraTiers];
    var totalTroops = 0;
    final summary = <String, int>{};
    for (final k in _troopKinds) {
      var kSum = 0;
      for (final t in allTiers) {
        kSum += int.tryParse(_troopTierControllers[k]![t]!.text.trim()) ?? 0;
      }
      summary[k] = kSum;
      totalTroops += kSum;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.shield_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('مراجعة ومشاركة لقطة الجيش مع المنسق'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سيتم إرسال لقطة الجيش الحالية فقط كاستجابة تشغيلية لمنسق المملكة. '
                  'لن يتم رفع أرصدة الموارد أو التسريعات أو بياناتك الشخصية الأخرى، '
                  'ولا يتطلب ذلك تفعيل المزامنة السحابية الشخصية.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBronze.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.primaryBronze.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'إجمالي الجيش المشترك:',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '$totalTroops جندي',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBronze,
                            ),
                          ),
                        ],
                      ),
                      const Divider(),
                      ...summary.entries.map(
                        (e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [Text(e.key), Text('${e.value}')],
                          ),
                        ),
                      ),
                    ],
                  ),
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
              key: const Key('confirm_share_army_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: const Color(0xFF1A1408),
              ),
              child: const Text('تأكيد إرسال لقطة الجيش'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      setState(() => _isSaving = true);
      try {
        final res = await _sharingService.shareArmyWithCoordinator(
          profile: _profile!,
          kingdomNumber: _profile!.kingdomNumber,
        );
        if (mounted) {
          if (res.success) {
            setState(() {
              _lastArmySharedAt = DateTime.now();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('تمت مشاركة لقطة الجيش مع المنسق بنجاح.'),
                backgroundColor: AppColors.statusSuccess,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(res.message),
                backgroundColor: AppColors.statusDanger,
              ),
            );
          }
        }
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _showShareResourcesDialog() async {
    if (_profile == null) return;
    final resLabels = {
      'wheat': 'القمح',
      'wood': 'الخشب',
      'iron': 'الحديد',
      'silver': 'الفضة',
      'crystal': 'البلور',
      'meteor': 'النيزك',
      'antidote': 'الترياق',
    };

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.inventory_2_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('مراجعة ومشاركة لقطة الموارد'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سيتم إرسال لقطة أرصدة الموارد السبعة إلى منسق المملكة لأغراض التخطيط والدعم. '
                  'لن يتم كشف جيشك أو تسريعاتك الخاصة ضمن هذا الإرسال.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                ...resLabels.entries.map((e) {
                  final b = _getResFromControllers(e.key);
                  final total = b.direct + b.bag;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(e.value),
                        Text(
                          '${total.toStringAsFixed(0)} (مباشر: ${b.direct.toStringAsFixed(0)})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_share_resources_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: const Color(0xFF1A1408),
              ),
              child: const Text('تأكيد إرسال لقطة الموارد'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      setState(() => _isSaving = true);
      try {
        final res = await _sharingService.shareResourcesWithCoordinator(
          profile: _profile!,
          kingdomNumber: _profile!.kingdomNumber,
        );
        if (mounted) {
          if (res.success) {
            setState(() {
              _lastResourcesSharedAt = DateTime.now();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('تمت مشاركة لقطة الموارد مع المنسق بنجاح.'),
                backgroundColor: AppColors.statusSuccess,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(res.message),
                backgroundColor: AppColors.statusDanger,
              ),
            );
          }
        }
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _showShareSpeedupsDialog() async {
    if (_profile == null) return;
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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.speed_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('مراجعة ومشاركة لقطة التسريعات'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'سيتم إرسال لقطة أرصدة التسريعات إلى منسق المملكة لإعداد خطط التجهيز والتدريب. '
                'لا يتم كشف الجيش أو الموارد غير المصرح بها.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('إجمالي ساعات التسريع:'),
                  Text(
                    '${totalHours.toStringAsFixed(1)} ساعة',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryBronze,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              key: const Key('confirm_share_speedups_btn'),
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBronze,
                foregroundColor: const Color(0xFF1A1408),
              ),
              child: const Text('تأكيد إرسال لقطة التسريعات'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      setState(() => _isSaving = true);
      try {
        final res = await _sharingService.shareSpeedupsWithCoordinator(
          profile: _profile!,
          kingdomNumber: _profile!.kingdomNumber,
        );
        if (mounted) {
          if (res.success) {
            setState(() {
              _lastSpeedupsSharedAt = DateTime.now();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('تمت مشاركة لقطة التسريعات مع المنسق بنجاح.'),
                backgroundColor: AppColors.statusSuccess,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(res.message),
                backgroundColor: AppColors.statusDanger,
              ),
            );
          }
        }
      } finally {
        if (mounted) setState(() => _isSaving = false);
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
      final res = await SupabaseAuthService.instance.redeemInvitationCode(
        rawCode,
      );

      if (!mounted) return;

      if (!res.success) {
        // يبقى الارتباط الحالي سليماً تماماً دون تغيير
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.errorMessage ?? 'فشل التحقق من رمز الربط أو انتهت صلاحيته',
            ),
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
          content: Text(
            'تم تغيير المنسق المرتبط بنجاح إلى: $newCoordinatorName',
          ),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    } finally {
      if (mounted) setState(() => _isChangingCoordinator = false);
    }
  }

  Future<void> _syncWithCloud() async {
    if (_profile == null || !_profile!.isInitialized) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى حفظ بيانات القلعة أولاً قبل المزامنة السحابية.'),
          backgroundColor: AppColors.statusWarning,
        ),
      );
      return;
    }

    if (!SupabaseAuthService.instance.isAuthenticated ||
        !_syncService.isCloudAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم الحفظ محلياً (وضع العمل دون اتصال).'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
      return;
    }

    final isSyncEnabled = await _syncService.isCloudSyncEnabled();
    if (!isSyncEnabled) {
      if (!mounted) return;
      final shouldEnable = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('المزامنة السحابية للبيانات الشخصية'),
            content: const Text(
              'التخزين المحلي هو الافتراضي لبياناتك الشخصية منعاً للرفع غير المرغوب به.\n\n'
              'هل ترغب في تفعيل المزامنة السحابية لربط بيانات قلعتك بحسابك واسترجاعها على أجهزتك الأخرى؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('إبقاء التخزين محلياً فقط'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                ),
                child: const Text('تفعيل المزامنة السحابية'),
              ),
            ],
          ),
        ),
      );

      if (shouldEnable == true) {
        await _syncService.setCloudSyncEnabled(true);
      } else {
        return;
      }
    }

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
            backgroundColor: success
                ? AppColors.statusSuccess
                : AppColors.statusWarning,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _showDataOwnershipDialog() async {
    final authSession = SupabaseAuthService.instance.currentSession;
    final currentUserId =
        authSession.isAuthenticated ? authSession.userId : null;

    var isGlobalSyncEnabled = await _syncService.isCloudSyncEnabled(
      userId: currentUserId,
    );
    var categoryPrefs = await DataOwnershipService.instance
        .getCategoryPreferences(userId: currentUserId);
    var lastSyncTime = await DataOwnershipService.instance
        .getLastSuccessfulSyncTime(userId: currentUserId);
    var activeShares = await DataOwnershipService.instance.getActiveShares(
      userId: currentUserId,
    );

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final theme = Theme.of(ctx);
            final isDark = theme.brightness == Brightness.dark;
            final bg = isDark ? const Color(0xFF1E2128) : Colors.white;
            final textMuted = isDark ? Colors.white60 : Colors.black54;

            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: bg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                title: Row(
                  children: [
                    const Icon(Icons.security, color: AppColors.primaryBronze),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'ملكية البيانات والمزامنة السحابية والمشاركة',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 580,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // بطاقة شرح المستويات الثلاثة
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.08,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.primaryBronze.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'مستويات ملكية البيانات الثلاثة:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryBronze,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _buildTierExplainer(
                                title: '1. محلي فقط (Local Only):',
                                desc:
                                    'تُحفظ البيانات على جهازك فقط، لا تُرفع لأي خادم، لا يصل إليها أي منسق أو مالك، وتزول عند حذف التطبيق أو فقد الجهاز.',
                                icon: Icons.phone_android,
                                color: Colors.orange,
                              ),
                              const SizedBox(height: 6),
                              _buildTierExplainer(
                                title:
                                    '2. محلي + مزامنة سحابية خاصة (Local + Cloud Sync):',
                                desc:
                                    'تتزامن بين أجهزتك عند تسجيل الدخول بالحساب نفسه، ولا تمنح أي دور حق الاطلاع عليها إطلاقاً.',
                                icon: Icons.cloud_sync,
                                color: Colors.blue,
                              ),
                              const SizedBox(height: 6),
                              _buildTierExplainer(
                                title:
                                    '3. مشاركة خلفية معتمدة (Backend Shared):',
                                desc:
                                    'بيانات محددة ترسلها بموافقتك المؤقتة للمنسق للمساعدة في التخطيط، وتستطيع إلغاءها فوراً وسحب الصلاحية.',
                                icon: Icons.share,
                                color: AppColors.statusSuccess,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // القسم 1: مفتاح المزامنة السحابية الرئيسي
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF282C35)
                                : const Color(0xFFF8F9FA),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    isGlobalSyncEnabled
                                        ? Icons.cloud_done
                                        : Icons.cloud_off,
                                    color: isGlobalSyncEnabled
                                        ? Colors.blue
                                        : textMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'المزامنة السحابية الشخصية لحسابك',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          isGlobalSyncEnabled
                                              ? 'مفعلة: يتم تشفير ونقل البيانات المحددة أدناه بين أجهزتك فقط.'
                                              : 'متوقفة: جميع بياناتك الشخصية محلية تماماً على هذا الجهاز.',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    key: const Key('cloud_sync_master_switch'),
                                    value: isGlobalSyncEnabled,
                                    activeThumbColor: Colors.blue,
                                    onChanged: (val) async {
                                      if (!val) {
                                        final choice = await showDialog<String>(
                                          context: ctx,
                                          builder: (promptCtx) => Directionality(
                                            textDirection: TextDirection.rtl,
                                            child: AlertDialog(
                                              title: const Text(
                                                'خيارات إيقاف المزامنة السحابية',
                                              ),
                                              content: const Text(
                                                'هل ترغب في إيقاف المزامنة مع الاحتفاظ بالنسخة السحابية السابقة على الخادم لاستعادتها لاحقاً، أم حذف النسخة السحابية نهائياً؟\n\n'
                                                'ملاحظة: في كلا الخيارين، بياناتك المحلية على هذا الجهاز ستظل محفوظة بالكامل ولن تُحذف.',
                                              ),
                                              actions: [
                                                TextButton(
                                                  key: const Key(
                                                    'keep_cloud_copy_btn',
                                                  ),
                                                  onPressed: () => Navigator.of(
                                                    promptCtx,
                                                  ).pop('keep'),
                                                  child: const Text(
                                                    'الاحتفاظ بالنسخة السحابية السابقة',
                                                  ),
                                                ),
                                                ElevatedButton(
                                                  key: const Key(
                                                    'delete_cloud_copy_btn',
                                                  ),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.statusDanger,
                                                    foregroundColor:
                                                        Colors.white,
                                                  ),
                                                  onPressed: () => Navigator.of(
                                                    promptCtx,
                                                  ).pop('delete'),
                                                  child: const Text(
                                                    'حذف النسخة السحابية نهائياً',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );

                                        if (choice == null) return;

                                        await _syncService.setCloudSyncEnabled(
                                          false,
                                          userId: currentUserId,
                                        );
                                        if (choice == 'delete') {
                                          await _syncService.deleteCloudProfile(
                                            targetUserId: currentUserId,
                                            targetKingdomNumber:
                                                _profile?.kingdomNumber,
                                          );
                                        }
                                        setDialogState(() {
                                          isGlobalSyncEnabled = false;
                                        });
                                        if (mounted) setState(() {});
                                      } else {
                                        await _syncService.setCloudSyncEnabled(
                                          true,
                                          userId: currentUserId,
                                        );
                                        setDialogState(() {
                                          isGlobalSyncEnabled = true;
                                        });
                                        if (mounted) setState(() {});
                                      }
                                    },
                                  ),
                                ],
                              ),

                              if (isGlobalSyncEnabled) ...[
                                const Divider(height: 20),
                                const Text(
                                  'تخصيص الفئات المشمولة بالمزامنة (الفئات غير المحددة تظل محلياً فقط):',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _buildCategoryCheckbox(
                                  key: const Key('sync_cat_castle'),
                                  title: 'بيانات القلعة والمستويات الأساسية',
                                  subtitle:
                                      'المباني، الأمير، المجد، النسر، والمارد',
                                  value: categoryPrefs.syncCastleStats,
                                  onChanged: (v) async {
                                    final updated = categoryPrefs.copyWith(
                                      syncCastleStats: v ?? false,
                                    );
                                    await DataOwnershipService.instance
                                        .saveCategoryPreferences(
                                          updated,
                                          userId: currentUserId,
                                        );
                                    setDialogState(
                                      () => categoryPrefs = updated,
                                    );
                                  },
                                ),
                                _buildCategoryCheckbox(
                                  key: const Key('sync_cat_army'),
                                  title: 'تشكيلات ومخزون الجيش',
                                  subtitle:
                                      'تعداد الرتب والمشاة والفرسان والرماة والعربات',
                                  value: categoryPrefs.syncArmy,
                                  onChanged: (v) async {
                                    final updated = categoryPrefs.copyWith(
                                      syncArmy: v ?? false,
                                    );
                                    await DataOwnershipService.instance
                                        .saveCategoryPreferences(
                                          updated,
                                          userId: currentUserId,
                                        );
                                    setDialogState(
                                      () => categoryPrefs = updated,
                                    );
                                  },
                                ),
                                _buildCategoryCheckbox(
                                  key: const Key('sync_cat_resources'),
                                  title: 'مخزون الموارد والصناديق التكتيكية',
                                  subtitle:
                                      'القمح، الخشب، الحديد، الفضة والمخزون الآمن',
                                  value: categoryPrefs.syncResources,
                                  onChanged: (v) async {
                                    final updated = categoryPrefs.copyWith(
                                      syncResources: v ?? false,
                                    );
                                    await DataOwnershipService.instance
                                        .saveCategoryPreferences(
                                          updated,
                                          userId: currentUserId,
                                        );
                                    setDialogState(
                                      () => categoryPrefs = updated,
                                    );
                                  },
                                ),
                                _buildCategoryCheckbox(
                                  key: const Key('sync_cat_speedups'),
                                  title: 'مخزون واستحقاقات التسريعات',
                                  subtitle:
                                      'تسريعات البناء والتدريب والبحث والعلاج والساعات الإجمالية',
                                  value: categoryPrefs.syncSpeedups,
                                  onChanged: (v) async {
                                    final updated = categoryPrefs.copyWith(
                                      syncSpeedups: v ?? false,
                                    );
                                    await DataOwnershipService.instance
                                        .saveCategoryPreferences(
                                          updated,
                                          userId: currentUserId,
                                        );
                                    setDialogState(
                                      () => categoryPrefs = updated,
                                    );
                                  },
                                ),
                                _buildCategoryCheckbox(
                                  key: const Key('sync_cat_templates'),
                                  title: 'قوالب الحاسبات والتفضيلات الشخصية',
                                  subtitle:
                                      'القوالب التكتيكية المحفوظة وإعدادات الوحدات',
                                  value: categoryPrefs.syncTemplates,
                                  onChanged: (v) async {
                                    final updated = categoryPrefs.copyWith(
                                      syncTemplates: v ?? false,
                                    );
                                    await DataOwnershipService.instance
                                        .saveCategoryPreferences(
                                          updated,
                                          userId: currentUserId,
                                        );
                                    setDialogState(
                                      () => categoryPrefs = updated,
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // القسم 2: آخر وقت مزامنة وزر المزامنة الفورية
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                lastSyncTime != null
                                    ? 'آخر مزامنة ناجحة: ${_formatSharedTime(lastSyncTime!)}'
                                    : 'حالة المزامنة: لم تتم مزامنة سحابية سابقة لهذا الحساب',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                              ),
                            ),
                            ElevatedButton.icon(
                              key: const Key('sync_now_btn'),
                              onPressed: () async {
                                await _syncWithCloud();
                                final updatedTime = await DataOwnershipService
                                    .instance
                                    .getLastSuccessfulSyncTime(
                                      userId: currentUserId,
                                    );
                                setDialogState(
                                  () => lastSyncTime = updatedTime,
                                );
                                if (mounted) setState(() {});
                              },
                              icon: const Icon(Icons.sync, size: 16),
                              label: const Text('مزامنة الآن'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBronze,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // القسم 3: المشاركات التكتيكية النشطة وإلغاؤها الفوري
                        const Text(
                          'المشاركات التكتيكية النشطة (Backend Shared):',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'البيانات المصرح بها للمنسق أو المملكة، مع حق الإلغاء الفوري لسحب الصلاحية:',
                          style: TextStyle(fontSize: 11, color: textMuted),
                        ),
                        const SizedBox(height: 8),

                        if (activeShares.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF282C35)
                                  : const Color(0xFFF8F9FA),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Center(
                              child: Text(
                                'لا توجد مشاركات تكتيكية نشطة حالياً. بياناتك غير مشتركة مع أي شخص.',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                          )
                        else
                          ...activeShares.map((share) {
                            String label;
                            switch (share.dataType) {
                              case 'army':
                                label = 'لقطة تشكيلة الجيش';
                                break;
                              case 'resources':
                                label = 'لقطة مخزون الموارد';
                                break;
                              case 'speedups':
                                label = 'لقطة مخزون التسريعات';
                                break;
                              default:
                                label = 'لقطة بيانات ${share.dataType}';
                            }

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF282C35)
                                    : const Color(0xFFF8F9FA),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white12
                                      : Colors.black12,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.share,
                                    size: 18,
                                    color: AppColors.primaryBronze,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          label,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'المستفيد: منسق المملكة (#${share.kingdomNumber}) • تاريخ: ${_formatSharedTime(share.sharedAt)}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton.icon(
                                    key: Key('revoke_share_${share.dataType}'),
                                    onPressed: () async {
                                      await _sharingService.revokeShare(
                                        dataType: share.dataType,
                                        playerUid: _profile!.playerUid,
                                        kingdomNumber: share.kingdomNumber,
                                        userId: currentUserId,
                                      );
                                      final updated =
                                          await DataOwnershipService.instance
                                              .getActiveShares(
                                                userId: currentUserId,
                                              );
                                      setDialogState(
                                        () => activeShares = updated,
                                      );
                                      if (mounted) {
                                        setState(() {});
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'تم إلغاء مشاركة $label فورياً.',
                                            ),
                                            backgroundColor:
                                                AppColors.statusSuccess,
                                          ),
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.cancel_outlined,
                                      size: 16,
                                      color: AppColors.statusDanger,
                                    ),
                                    label: const Text(
                                      'إلغاء فوري',
                                      style: TextStyle(
                                        color: AppColors.statusDanger,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTierExplainer({
    required String title,
    required String desc,
    required IconData icon,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white70
                    : Colors.black87,
                height: 1.3,
              ),
              children: [
                TextSpan(
                  text: '$title ',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: desc),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryCheckbox({
    required Key key,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return CheckboxListTile(
      key: key,
      value: value,
      onChanged: onChanged,
      title: Text(
        title,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 10, color: Colors.grey),
      ),
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: AppColors.primaryBronze,
    );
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
      } else if (_activeSection == 4) {
        _oldTitanLevelController.clear();
        _newTitanLevelController.clear();
        _oldTitanAttackController.clear();
        _oldTitanDefenseController.clear();
        _newTitanAttackController.clear();
        _newTitanDefenseController.clear();
        _newTitanHpController.clear();
        _glandLevelController.clear();
        _starLevelController.clear();
        _eagleLevelController.clear();
        _eagleRankController.clear();
        _princeSealsLevelController.clear();
        _militarySealsLevelController.clear();
        _sealsPrinceCountController.clear();
        _sealsMilitaryCountController.clear();
        _sealsGloryCountController.clear();
        _heroesCountController.clear();
        _maxHeroLevelController.clear();
        _heroesGoldRankController.clear();
        _heroesPurpleRankController.clear();
        _heroesBlueRankController.clear();
        _cardsGoldController.clear();
        _cardsRedController.clear();
        _cardsPurpleController.clear();
        _cardsActivationRateController.clear();
        _redMarchController.clear();
        _blueMarchController.clear();
        _superEnergyController.clear();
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
                  title: const Text('قلعة هجومية متقدمة (المستوى 40)'),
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
    if (session.isAuthenticated &&
        session.accountStatus != AccountStatus.active) {
      return Scaffold(
        key: const Key('player_profile_access_denied_scaffold'),
        appBar: AppBar(title: const Text('غير مصرح بالوصول')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_outline,
                  size: 64,
                  color: AppColors.statusDanger,
                ),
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
      appBar: PlatformTopHeader(
        title: 'بيانات القلعة والجيش والمخزون',
        onBackStep: _activeSection != 0
            ? () => setState(() => _activeSection = 0)
            : (Navigator.canPop(context) ? () => Navigator.of(context).pop() : null),
        onSectionHome: _activeSection != 0
            ? () {
                setState(() => _activeSection = 0);
                widget.onSectionHome?.call();
              }
            : widget.onSectionHome,
        onGlobalHome: widget.onGlobalHome,
        onToggleTheme: widget.onToggleTheme,
        isDarkMode: widget.isDarkMode,
        showKingdomSelector: true,
        showLogout: true,
        logoutButtonKey: const Key('profile_top_logout_btn'),
        extraActions: [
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
            key: const Key('backup_restore_nav_btn'),
            tooltip: 'النسخ الاحتياطي المشفر والاستعادة',
            icon: const Icon(Icons.settings_backup_restore),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'مسح إدخالات القسم الحالي',
            icon: const Icon(Icons.cleaning_services_outlined),
            onPressed: _confirmClearInputs,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                      if (_profile != null && !_profile!.isInitialized)
                        _buildInitialSetupBanner(cardBg, borderColor, isDark),
                      _buildHeaderCard(cardBg, borderColor, textMuted, theme),
                      const SizedBox(height: 12),
                      if (_coordinatorRequests.any(
                            (r) =>
                                !_playerResponsesByRequestId.containsKey(
                                  r.id,
                                ) &&
                                r.status == DataRequestStatus.active,
                          ) &&
                          _activeSection != 8)
                        _buildPendingRequestsBanner(
                          cardBg,
                          borderColor,
                          isDark,
                        ),
                      _buildSectionSelector(cardBg, borderColor, textMuted),
                      const SizedBox(height: 12),
                      if (_activeSection == 0) ...[
                        _buildHubOverviewCard(cardBg, borderColor, textMuted),
                        const SizedBox(height: 14),
                      ],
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
                      if (_activeSection == 5)
                        _buildHealingSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      if (_activeSection == 6)
                        _buildTrainingSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      if (_activeSection == 7)
                        _buildTemplatesSection(
                          cardBg,
                          borderColor,
                          textMuted,
                        ),
                      if (_activeSection == 8)
                        _buildCoordinatorRequestsSection(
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
            ),
    );
  }

  Widget _buildInitialSetupBanner(
    Color cardBg,
    Color borderColor,
    bool isDark,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryBronze.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            color: AppColors.primaryBronze,
            size: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'حساب جديد — إعداد أولي للقلعة',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'لم يتم حفظ بيانات لهذا الحساب بعد. يرجى إدخال اسم اللاعب ومعرف القلعة وحفظ البيانات.',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? const Color(0xFFD1D5DB)
                        : const Color(0xFF4B5563),
                  ),
                ),
              ],
            ),
          ),
        ],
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
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primaryBronze,
                    width: 1.5,
                  ),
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
                          p.castleName.isNotEmpty
                              ? p.castleName
                              : (p.isInitialized
                                    ? 'قلعة دون اسم'
                                    : 'إعداد القلعة الأولي'),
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
                      p.isInitialized
                          ? 'اللاعب: ${p.playerName} • م#${p.kingdomNumber} • قلعة ${p.castleLevel} • أمير ${p.princeLevel} • مجد ${p.gloryLevel}'
                          : 'حساب جديد: بانتظار إدخال بيانات القلعة وحفظها',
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
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              // شارة حالة الحفظ المحلي
              Container(
                key: const Key('local_save_status_badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: p.isInitialized
                      ? AppColors.statusSuccess.withValues(alpha: 0.15)
                      : Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: p.isInitialized
                        ? AppColors.statusSuccess.withValues(alpha: 0.5)
                        : Colors.orange.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      p.isInitialized
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      size: 12,
                      color: p.isInitialized
                          ? AppColors.statusSuccess
                          : Colors.orange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      p.isInitialized
                          ? 'محفوظ محلياً'
                          : 'إعداد أولي بانتظار الحفظ',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: p.isInitialized
                            ? AppColors.statusSuccess
                            : Colors.orange,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // شارة المزامنة السحابية
              FutureBuilder<bool>(
                future: _syncService.isCloudSyncEnabled(),
                builder: (context, snapshot) {
                  final isEnabled = snapshot.data ?? false;
                  return Container(
                    key: const Key('cloud_sync_status_badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: isEnabled
                          ? Colors.blue.withValues(alpha: 0.15)
                          : textMuted.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: isEnabled
                            ? Colors.blue.withValues(alpha: 0.5)
                            : textMuted.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isEnabled
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_off_outlined,
                          size: 12,
                          color: isEnabled ? Colors.blue : textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isEnabled
                              ? 'المزامنة السحابية: مفعلة'
                              : 'المزامنة: متوقفة (محلي فقط)',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isEnabled ? Colors.blue : textMuted,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              // زر إدارة ملكية البيانات والمزامنة
              InkWell(
                key: const Key('data_ownership_settings_btn'),
                onTap: _showDataOwnershipDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBronze.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: AppColors.primaryBronze.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 12,
                        color: AppColors.primaryBronze,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'ملكية البيانات والمزامنة',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryBronze,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHubOverviewCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    if (_profile == null) return const SizedBox.shrink();
    final p = _profile!;

    // حساب الأقسام المكتملة
    int completedCount = 0;
    final isCastleDone = p.castleName.isNotEmpty && p.castleLevel > 0;
    if (isCastleDone) completedCount++;

    final isArmyDone = p.troops.totalTroops > 0;
    if (isArmyDone) completedCount++;

    final isAttributesDone = p.infantryAttributeAttack > 0 ||
        p.archersAttributeAttack > 0 ||
        p.cavalryAttributeAttack > 0 ||
        p.oldTitanAttackPct > 0;
    if (isAttributesDone) completedCount++;

    final isResourcesDone = p.resources.wheat.total > 0 ||
        p.resources.wood.total > 0 ||
        p.resources.iron.total > 0 ||
        p.resources.silver.total > 0;
    if (isResourcesDone) completedCount++;

    final isSpeedupsDone = p.speedups.totalMinutes > 0 ||
        p.speedups.boxes2h > 0 ||
        _speedupRecords.isNotEmpty;
    if (isSpeedupsDone) completedCount++;

    final isHealingDone = p.hospitalCapacity > 0 || p.hospitalWounded > 0;
    if (isHealingDone) completedCount++;

    final isTrainingDone = p.trainingCapacity > 0 || p.unitsInTraining > 0;
    if (isTrainingDone) completedCount++;

    final isShieldDone = p.isPeaceShieldActive;
    if (isShieldDone) completedCount++;

    final progressPct = (completedCount / 8.0).clamp(0.0, 1.0);

    return Container(
      key: const Key('player_hub_overview_card'),
      padding: const EdgeInsets.all(14),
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
            runSpacing: 6,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.dashboard_customize_outlined,
                    color: AppColors.primaryBronze,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'لوحة بيانات اللاعب ومؤشرات الاكتمال',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$completedCount من 8 أقسام مكتملة (${(progressPct * 100).toInt()}%)',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressPct,
              minHeight: 6,
              backgroundColor: borderColor.withValues(alpha: 0.5),
              valueColor: AlwaysStoppedAnimation<Color>(
                progressPct >= 0.75
                    ? AppColors.statusSuccess
                    : (progressPct >= 0.4
                        ? Colors.orange
                        : AppColors.primaryBronze),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'انقر على أي قسم للانتقال المباشر وتحديث بياناته مع الحفاظ على مدخلاتك:',
            style: TextStyle(fontSize: 11, color: textMuted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildHubChip(0, 'بيانات القلعة', isCastleDone, Icons.castle_outlined),
              _buildHubChip(1, 'مخزون الموارد', isResourcesDone, Icons.inventory_2_outlined),
              _buildHubChip(2, 'رصيد التسريعات', isSpeedupsDone, Icons.speed_outlined),
              _buildHubChip(3, 'تشكيلات الجيش', isArmyDone, Icons.groups_outlined),
              _buildHubChip(4, 'الخصائص التكتيكية', isAttributesDone, Icons.flash_on_outlined),
              _buildHubChip(5, 'بيانات العلاج', isHealingDone, Icons.local_hospital_outlined),
              _buildHubChip(6, 'خطط التدريب', isTrainingDone, Icons.fitness_center_outlined),
              _buildHubChip(7, 'قوالب القلعة', _castleTemplates.isNotEmpty, Icons.auto_awesome_outlined),
              _buildHubChip(8, 'المشاركة والطلبات', true, Icons.share_outlined),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHubChip(int index, String title, bool isCompleted, IconData icon) {
    final isSelected = _activeSection == index;
    return InkWell(
      key: Key('profile_hub_chip_$index'),
      onTap: () => setState(() => _activeSection = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryBronze.withValues(alpha: 0.2)
              : (isCompleted
                  ? AppColors.statusSuccess.withValues(alpha: 0.08)
                  : Colors.grey.withValues(alpha: 0.08)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryBronze
                : (isCompleted
                    ? AppColors.statusSuccess.withValues(alpha: 0.4)
                    : Colors.grey.withValues(alpha: 0.3)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? AppColors.primaryBronze
                  : (isCompleted ? AppColors.statusSuccess : Colors.grey),
            ),
            const SizedBox(width: 5),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.primaryBronze : null,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              isCompleted ? Icons.check : Icons.circle_outlined,
              size: 10,
              color: isCompleted ? AppColors.statusSuccess : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionSelector(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final pendingCount = _coordinatorRequests
        .where(
          (r) =>
              !_playerResponsesByRequestId.containsKey(r.id) &&
              r.status == DataRequestStatus.active,
        )
        .length;
    final sections = [
      'القلعة',
      'الموارد',
      'التسريعات',
      'الجيش',
      'الكيانات التكتيكية',
      'العلاج',
      'التدريب',
      'القوالب',
      pendingCount > 0 ? 'طلبات المنسق ($pendingCount)' : 'طلبات المنسق',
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
                  key: const Key('profile_kno_input'),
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
                    labelText: 'وسم التحالف (رمز الحلف)',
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
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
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
                      onPressed: _isChangingCoordinator
                          ? null
                          : _submitCoordinatorChange,
                      icon: _isChangingCoordinator
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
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
                  key: const Key('profile_castle_level_input'),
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
          _buildPeaceShieldCard(cardBg, borderColor, textMuted),
          const SizedBox(height: 12),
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
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  _isPrivacyEnabled
                      ? 'الخصوصية مفعلة: تُحجب بيانات القلعة والمخزون عن منسق المملكة حمايةً لسرية مواردك (RLS Enforcement).'
                      : 'الخصوصية معطلة: يُسمح لمنسق المملكة بالاطلاع على تشكيلة القلعة ومخزونها للتخطيط الحربي.',
                  style: TextStyle(fontSize: 11, color: textMuted, height: 1.3),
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

  Widget _buildPeaceShieldCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    final now = DateTime.now().toUtc();
    final isActive =
        _peaceShieldExpiresAt != null && _peaceShieldExpiresAt!.isAfter(now);
    final remaining = isActive
        ? _peaceShieldExpiresAt!.difference(now)
        : Duration.zero;

    String formatRemaining(Duration dur) {
      final days = dur.inDays;
      final hours = dur.inHours % 24;
      final minutes = dur.inMinutes % 60;
      if (days > 0) return '$days يوم و $hours ساعة و $minutes دقيقة';
      if (hours > 0) return '$hours ساعة و $minutes دقيقة';
      return '$minutes دقيقة';
    }

    String formatDateTime(DateTime dt) {
      final local = dt.toLocal();
      final y = local.year;
      final m = local.month.toString().padLeft(2, '0');
      final d = local.day.toString().padLeft(2, '0');
      final h = local.hour.toString().padLeft(2, '0');
      final min = local.minute.toString().padLeft(2, '0');
      return '$y/$m/$d $h:$min';
    }

    return Container(
      key: const Key('peace_shield_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isActive
            ? AppColors.statusSuccess.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive
              ? AppColors.statusSuccess.withValues(alpha: 0.6)
              : borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isActive ? Icons.shield : Icons.shield_outlined,
                color: isActive ? AppColors.statusSuccess : textMuted,
                size: 24,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'درع الحماية والسلام (Peace Shield)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.statusSuccess.withValues(alpha: 0.2)
                      : Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isActive ? AppColors.statusSuccess : Colors.red,
                  ),
                ),
                child: Text(
                  isActive ? '🛡️ درع نشط' : '⚠️ درع غير مفعل',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isActive ? AppColors.statusSuccess : Colors.red,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isActive
                ? 'الحالة: متبقي ${formatRemaining(remaining)} (ينتهي في ${formatDateTime(_peaceShieldExpiresAt!)})'
                : 'الدرع غير مفعل أو منتهي. حصنك معرض للهجمات والاستطلاع.',
            style: TextStyle(
              fontSize: 12,
              color: isActive ? Colors.white : textMuted,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'تمديد أو تفعيل درع الحماية السريع:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('peace_shield_plus_8h'),
                icon: const Icon(Icons.add_alarm, size: 16),
                label: const Text('+8 ساعات'),
                onPressed: () {
                  setState(() {
                    final base = isActive
                        ? _peaceShieldExpiresAt!
                        : DateTime.now().toUtc();
                    _peaceShieldExpiresAt = base.add(const Duration(hours: 8));
                  });
                },
              ),
              OutlinedButton.icon(
                key: const Key('peace_shield_plus_24h'),
                icon: const Icon(Icons.add_alarm, size: 16),
                label: const Text('+24 ساعة'),
                onPressed: () {
                  setState(() {
                    final base = isActive
                        ? _peaceShieldExpiresAt!
                        : DateTime.now().toUtc();
                    _peaceShieldExpiresAt = base.add(const Duration(hours: 24));
                  });
                },
              ),
              OutlinedButton.icon(
                key: const Key('peace_shield_plus_3d'),
                icon: const Icon(Icons.add_alarm, size: 16),
                label: const Text('+3 أيام'),
                onPressed: () {
                  setState(() {
                    final base = isActive
                        ? _peaceShieldExpiresAt!
                        : DateTime.now().toUtc();
                    _peaceShieldExpiresAt = base.add(const Duration(days: 3));
                  });
                },
              ),
              OutlinedButton.icon(
                key: const Key('peace_shield_custom_picker'),
                icon: const Icon(Icons.calendar_month, size: 16),
                label: const Text('تاريخ مخصص'),
                onPressed: () async {
                  final initial =
                      _peaceShieldExpiresAt?.toLocal() ?? DateTime.now();
                  final pickedDate = await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: DateTime.now().subtract(const Duration(days: 1)),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (pickedDate != null && mounted) {
                    final pickedTime = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(initial),
                    );
                    if (pickedTime != null && mounted) {
                      setState(() {
                        final local = DateTime(
                          pickedDate.year,
                          pickedDate.month,
                          pickedDate.day,
                          pickedTime.hour,
                          pickedTime.minute,
                        );
                        _peaceShieldExpiresAt = local.toUtc();
                      });
                    }
                  }
                },
              ),
              if (isActive)
                TextButton.icon(
                  key: const Key('peace_shield_clear_btn'),
                  icon: const Icon(
                    Icons.cancel_outlined,
                    size: 16,
                    color: Colors.red,
                  ),
                  label: const Text(
                    'إلغاء الدرع',
                    style: TextStyle(color: Colors.red),
                  ),
                  onPressed: () {
                    setState(() {
                      _peaceShieldExpiresAt = null;
                    });
                  },
                ),
            ],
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
          const Row(
            children: [
              Icon(Icons.military_tech, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text(
                'الكيانات والتعزيزات التكتيكية المتقدمة',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 0. الخصائص التكتيكية الأساسية للتشكيلات (خاصية مشاة، خاصية رماة، خاصية فرسان)
          const Row(
            children: [
              Icon(Icons.flash_on, color: AppColors.primaryBronze, size: 18),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الخصائص التكتيكية الأساسية (مشاة، رماة، فرسان)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBronze,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'أدخل نسب الخصائص القتالية لكل نوع وحدة بدقة لحسابات المعركة والدعم:',
            style: TextStyle(fontSize: 11.5, color: textMuted),
          ),
          const SizedBox(height: 12),
          _buildAttributeUnitGroup(
            'خاصية مشاة',
            'infantry',
            Colors.blue,
            _infantryAtkController,
            _infantryDefController,
            _infantryHpController,
          ),
          const SizedBox(height: 10),
          _buildAttributeUnitGroup(
            'خاصية رماة',
            'archers',
            Colors.green,
            _archersAtkController,
            _archersDefController,
            _archersHpController,
          ),
          const SizedBox(height: 10),
          _buildAttributeUnitGroup(
            'خاصية فرسان',
            'cavalry',
            Colors.amber.shade700,
            _cavalryAtkController,
            _cavalryDefController,
            _cavalryHpController,
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 12),

          // 1. خصائص ومستويات المارد التكتيكية (قديم وجديد)
          const Text(
            'المارد القديم والجديد (الخصائص والمستويات):',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('old_titan_level_input'),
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
                  key: const Key('old_titan_attack_input'),
                  controller: _oldTitanAttackController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'هجوم المارد القديم (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('old_titan_defense_input'),
                  controller: _oldTitanDefenseController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'دفاع المارد القديم (%)',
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
                  key: const Key('new_titan_level_input'),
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
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('new_titan_attack_input'),
                  controller: _newTitanAttackController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'هجوم المارد الجديد (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('new_titan_defense_input'),
                  controller: _newTitanDefenseController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'دفاع المارد الجديد (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('new_titan_hp_input'),
                  controller: _newTitanHpController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'صحة الجديد (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // 2. الكيانات المساندة (الغدة، النجومية، النسر)
          const Text(
            'الكيانات المساندة (الغدة، النجومية، النسر):',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('gland_level_input'),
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
                  key: const Key('star_level_input'),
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
                  key: const Key('eagle_level_input'),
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
                  key: const Key('eagle_rank_input'),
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
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // 3. منظومة الأختام (Seals)
          const Text(
            'منظومة الأختام والمستويات العسكرية:',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('prince_seals_level_input'),
                  controller: _princeSealsLevelController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'مستوى أختام الأمير',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('military_seals_level_input'),
                  controller: _militarySealsLevelController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'مستوى الأختام العسكرية',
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
                  key: const Key('seals_prince_count_input'),
                  controller: _sealsPrinceCountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أختام الأمير (رصيد)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('seals_military_count_input'),
                  controller: _sealsMilitaryCountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أختام الجيش (رصيد)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('seals_glory_count_input'),
                  controller: _sealsGloryCountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أختام المجد (رصيد)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // 4. منظومة الأبطال (Heroes)
          const Text(
            'منظومة الأبطال ورتبهم:',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('heroes_count_input'),
                  controller: _heroesCountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'إجمالي عدد الأبطال',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('max_hero_level_input'),
                  controller: _maxHeroLevelController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أعلى مستوى بطل',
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
                  key: const Key('heroes_gold_rank_input'),
                  controller: _heroesGoldRankController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أبطال ذهبيون',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('heroes_purple_rank_input'),
                  controller: _heroesPurpleRankController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أبطال أرجوانيون',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('heroes_blue_rank_input'),
                  controller: _heroesBlueRankController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'أبطال زرق',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // 5. منظومة البطاقات ونسبة التفعيل (Cards)
          const Text(
            'منظومة البطاقات ونسبة التفعيل:',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('cards_gold_input'),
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
                  key: const Key('cards_red_input'),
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
                  key: const Key('cards_purple_input'),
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
          const SizedBox(height: 10),
          TextFormField(
            key: const Key('cards_activation_rate_input'),
            controller: _cardsActivationRateController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'نسبة تفعيل البطاقات (%)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // 6. سرعة المسيرات والطاقة الخارقة
          const Text(
            'سرعة المسيرات والطاقة الخارقة:',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('red_march_input'),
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
                  key: const Key('blue_march_input'),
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
            key: const Key('save_tactical_entities_btn'),
          ),
        ],
      ),
    );
  }

  Widget _buildAttributeUnitGroup(
    String labelArabic,
    String unitKey,
    Color color,
    TextEditingController atkCtrl,
    TextEditingController defCtrl,
    TextEditingController hpCtrl,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                labelArabic,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: Key('${unitKey}_attr_attack_input'),
                  controller: atkCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'هجوم (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: Key('${unitKey}_attr_defense_input'),
                  controller: defCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'دفاع (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: Key('${unitKey}_attr_hp_input'),
                  controller: hpCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'صحة (%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHealingSection(Color cardBg, Color borderColor, Color textMuted) {
    final wounded = int.tryParse(_hospitalWoundedController.text.trim()) ?? 0;
    final capacity = int.tryParse(_hospitalCapacityController.text.trim()) ?? 0;
    final loadRatio = capacity > 0 ? (wounded / capacity).clamp(0.0, 1.0) : 0.0;
    final isOverloaded = capacity > 0 && wounded > capacity;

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
          const Row(
            children: [
              Icon(Icons.local_hospital_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text(
                'العلاج ومصابي المستشفى (Hospital & Healing)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'متابعة أعداد الجرحى بالمستشفى وسعة الاستيعاب لمنع موت القوات عند الهجمات المعاكسة:',
            style: TextStyle(fontSize: 11.5, color: textMuted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('hospital_wounded_input'),
                  controller: _hospitalWoundedController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'عدد الجرحى الحاليين',
                    hintText: 'مثال: 15000',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('hospital_capacity_input'),
                  controller: _hospitalCapacityController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سعة استيعاب المستشفى',
                    hintText: 'مثال: 200000',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const Key('healing_speed_pct_input'),
            controller: _healingSpeedController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'سرعة العلاج الإضافية (%)',
              hintText: 'مثال: 125.5',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          // مؤشر امتلاء المستشفى
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isOverloaded
                  ? AppColors.statusDanger.withValues(alpha: 0.1)
                  : (loadRatio > 0.8
                      ? Colors.orange.withValues(alpha: 0.1)
                      : AppColors.statusSuccess.withValues(alpha: 0.08)),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isOverloaded
                    ? AppColors.statusDanger
                    : (loadRatio > 0.8 ? Colors.orange : AppColors.statusSuccess),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isOverloaded
                          ? '⚠️ تحذير: المستشفى ممتلئ وتوجد خسائر مؤكدة!'
                          : 'نسبة إشغال المستشفى: ${(loadRatio * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isOverloaded
                            ? AppColors.statusDanger
                            : (loadRatio > 0.8 ? Colors.orange : AppColors.statusSuccess),
                      ),
                    ),
                    Text(
                      '$wounded / $capacity',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: loadRatio,
                    minHeight: 6,
                    backgroundColor: Colors.grey.withValues(alpha: 0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isOverloaded
                          ? AppColors.statusDanger
                          : (loadRatio > 0.8 ? Colors.orange : AppColors.statusSuccess),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ بيانات العلاج والمستشفى',
            () => _saveProfileSection('تم حفظ بيانات العلاج والمستشفى بنجاح.'),
            key: const Key('save_healing_btn'),
          ),
        ],
      ),
    );
  }

  Widget _buildTrainingSection(Color cardBg, Color borderColor, Color textMuted) {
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
          const Row(
            children: [
              Icon(Icons.fitness_center_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text(
                'التدريب والتجنيد (Training & Recruitment)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'تحديد سعة الدفعة التدريبية وسرعة التدريب لمزامنة حسابات استهلاك التسريعات والموارد:',
            style: TextStyle(fontSize: 11.5, color: textMuted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('training_capacity_input'),
                  controller: _trainingCapacityController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'سعة التدريب في الدفعة',
                    hintText: 'مثال: 12000',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('units_in_training_input'),
                  controller: _unitsInTrainingController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'القوات قيد التدريب حالياً',
                    hintText: 'مثال: 8500',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const Key('training_speed_pct_input'),
            controller: _trainingSpeedController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'سرعة التدريب (%)',
              hintText: 'مثال: 145.0',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const Key('open_training_calculator_btn'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TrainingCalculatorScreen(
                    profileRepository: _repository,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.calculate_outlined, size: 18),
            label: const Text('فتح حاسبة التدريب التكتيكية المتخصصة'),
          ),
          const SizedBox(height: 16),
          _buildSaveButton(
            'حفظ بيانات التدريب والتجنيد',
            () => _saveProfileSection('تم حفظ بيانات التدريب والتجنيد بنجاح.'),
            key: const Key('save_training_btn'),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplatesSection(Color cardBg, Color borderColor, Color textMuted) {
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
          Row(
            children: [
              const Icon(Icons.auto_awesome_outlined, color: AppColors.primaryBronze),
              const SizedBox(width: 8),
              const Text(
                'القوالب التكتيكية المحفوظة (Templates)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              ElevatedButton.icon(
                key: const Key('save_current_as_template_btn'),
                onPressed: _showSaveTemplateDialog,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('حفظ كقالب جديد'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: const Color(0xFF1A1408),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'يمكنك تطبيق أي قالب جاهز أو مخصص لملء جميع الحقول والتشكيلات بضغطة واحدة:',
            style: TextStyle(fontSize: 11.5, color: textMuted),
          ),
          const SizedBox(height: 14),
          if (_castleTemplates.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
          else
            ..._castleTemplates.map((tpl) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: tpl.isBuiltin
                        ? AppColors.primaryBronze.withValues(alpha: 0.4)
                        : borderColor,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      tpl.isBuiltin ? Icons.shield_outlined : Icons.bookmark_border,
                      color: tpl.isBuiltin ? AppColors.primaryBronze : AppColors.secondaryNavy,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                tpl.name,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              if (tpl.isBuiltin) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryBronze.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'جاهز في النظام',
                                    style: TextStyle(fontSize: 9.5, color: AppColors.primaryBronze, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (tpl.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(tpl.description, style: TextStyle(fontSize: 11, color: textMuted)),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            'قلعة ${tpl.castleLevel} • أمير ${tpl.princeLevel} • مجد ${tpl.gloryLevel}',
                            style: TextStyle(fontSize: 10.5, color: textMuted),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      key: Key('apply_template_${tpl.id}_btn'),
                      onPressed: () => _applyCastleTemplate(tpl),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBronze.withValues(alpha: 0.18),
                        foregroundColor: AppColors.primaryBronze,
                        elevation: 0,
                      ),
                      child: const Text('تطبيق'),
                    ),
                    if (!tpl.isBuiltin) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        key: Key('delete_template_${tpl.id}_btn'),
                        icon: const Icon(Icons.delete_outline, color: AppColors.statusDanger, size: 18),
                        onPressed: () => _confirmDeleteTemplate(tpl),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  void _showSaveTemplateDialog() {
    final nameCtrl = TextEditingController(
      text: _castleNameController.text.isNotEmpty
          ? 'قالب ${_castleNameController.text}'
          : 'قالب قلعة مخصص',
    );
    final descCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.save_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text('حفظ الإعدادات الحالية كقالب'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('new_template_name_input'),
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم القالب',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const Key('new_template_desc_input'),
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'وصف مختصر (اختياري)',
                  border: OutlineInputBorder(),
                  isDense: true,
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
              key: const Key('confirm_save_template_btn'),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final session = SupabaseAuthService.instance.currentSession;
                final tpl = PlayerCastleTemplate(
                  id: 'tpl_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                  description: descCtrl.text.trim(),
                  userId: session.userId,
                  createdAt: DateTime.now(),
                  castleLevel: _parsePositiveInt(_castleLevelController.text, 30),
                  princeLevel: _parsePositiveInt(_princeLevelController.text, 45),
                  gloryLevel: _parsePositiveInt(_gloryLevelController.text, 1),
                  combatPower: _parsePositiveDouble(_combatPowerController.text, 0.0),
                  infantryAttributeAttack: _parsePositiveDouble(_infantryAtkController.text, 0.0),
                  infantryAttributeDefense: _parsePositiveDouble(_infantryDefController.text, 0.0),
                  infantryAttributeHp: _parsePositiveDouble(_infantryHpController.text, 0.0),
                  archersAttributeAttack: _parsePositiveDouble(_archersAtkController.text, 0.0),
                  archersAttributeDefense: _parsePositiveDouble(_archersDefController.text, 0.0),
                  archersAttributeHp: _parsePositiveDouble(_archersHpController.text, 0.0),
                  cavalryAttributeAttack: _parsePositiveDouble(_cavalryAtkController.text, 0.0),
                  cavalryAttributeDefense: _parsePositiveDouble(_cavalryDefController.text, 0.0),
                  cavalryAttributeHp: _parsePositiveDouble(_cavalryHpController.text, 0.0),
                  hospitalWounded: _parsePositiveInt(_hospitalWoundedController.text, 0),
                  hospitalCapacity: _parsePositiveInt(_hospitalCapacityController.text, 0),
                  trainingCapacity: _parsePositiveInt(_trainingCapacityController.text, 0),
                );
                await PlayerCastleTemplate.saveUserTemplate(tpl, userId: session.userId);
                await _loadTemplates();
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم حفظ القالب بنجاح.')),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBronze),
              child: const Text('حفظ القالب'),
            ),
          ],
        ),
      ),
    );
  }

  void _applyCastleTemplate(PlayerCastleTemplate tpl) {
    setState(() {
      _castleLevelController.text = tpl.castleLevel.toString();
      _princeLevelController.text = tpl.princeLevel.toString();
      _gloryLevelController.text = tpl.gloryLevel.toString();
      _combatPowerController.text = tpl.combatPower.toStringAsFixed(0);

      if (tpl.infantryAttributeAttack > 0) {
        _infantryAtkController.text = tpl.infantryAttributeAttack.toString();
        _infantryDefController.text = tpl.infantryAttributeDefense.toString();
        _infantryHpController.text = tpl.infantryAttributeHp.toString();
      }
      if (tpl.archersAttributeAttack > 0) {
        _archersAtkController.text = tpl.archersAttributeAttack.toString();
        _archersDefController.text = tpl.archersAttributeDefense.toString();
        _archersHpController.text = tpl.archersAttributeHp.toString();
      }
      if (tpl.cavalryAttributeAttack > 0) {
        _cavalryAtkController.text = tpl.cavalryAttributeAttack.toString();
        _cavalryDefController.text = tpl.cavalryAttributeDefense.toString();
        _cavalryHpController.text = tpl.cavalryAttributeHp.toString();
      }
      if (tpl.hospitalCapacity > 0) {
        _hospitalCapacityController.text = tpl.hospitalCapacity.toString();
      }
      if (tpl.trainingCapacity > 0) {
        _trainingCapacityController.text = tpl.trainingCapacity.toString();
      }
      // Apply primary tiers
      for (final k in _troopKinds) {
        final tMap = k == 'مشاة'
            ? tpl.infantryTiers
            : (k == 'رماة'
                ? tpl.archersTiers
                : (k == 'فرسان' ? tpl.cavalryTiers : tpl.chariotsTiers));
        for (final entry in tMap.entries) {
          if (_troopTierControllers[k]?[entry.key] != null) {
            _troopTierControllers[k]![entry.key]!.text = entry.value.toString();
          }
        }
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم تطبيق القالب "${tpl.name}" على حقول القلعة بنجاح.')),
    );
  }

  void _confirmDeleteTemplate(PlayerCastleTemplate tpl) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف القالب'),
          content: Text('هل أنت متأكد من حذف القالب "${tpl.name}"؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.statusDanger),
              onPressed: () async {
                final session = SupabaseAuthService.instance.currentSession;
                await PlayerCastleTemplate.deleteUserTemplate(tpl.id, userId: session.userId);
                await _loadTemplates();
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم حذف القالب بنجاح.')),
                  );
                }
              },
              child: const Text('تأكيد الحذف'),
            ),
          ],
        ),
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
                      builder: (_) =>
                          ResourceBoxesScreen(repository: _repository),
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
            key: const Key('save_resources_btn'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('share_resources_snapshot_btn'),
            icon: const Icon(Icons.share_outlined, size: 16),
            label: const Text('مشاركة لقطة الموارد مع المنسق'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryBronze,
              side: const BorderSide(color: AppColors.primaryBronze),
              minimumSize: const Size.fromHeight(40),
            ),
            onPressed: _profile == null ? null : _showShareResourcesDialog,
          ),
          if (_lastResourcesSharedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'آخر مشاركة للموارد مع المنسق: ${_formatSharedTime(_lastResourcesSharedAt!)}',
              style: TextStyle(fontSize: 10, color: textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResourceRow(String label, String resKey, Color textMuted) {
    final direct =
        double.tryParse(_resControllers[resKey]!['direct']!.text.trim()) ?? 0.0;
    final bag =
        double.tryParse(_resControllers[resKey]!['bag']!.text.trim()) ?? 0.0;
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
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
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
                  key: Key('spd_input_${e.key}'),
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
            key: const Key('save_speedups_btn'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('share_speedups_snapshot_btn'),
            icon: const Icon(Icons.share_outlined, size: 16),
            label: const Text('مشاركة لقطة التسريعات مع المنسق'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryBronze,
              side: const BorderSide(color: AppColors.primaryBronze),
              minimumSize: const Size.fromHeight(40),
            ),
            onPressed: _profile == null ? null : _showShareSpeedupsDialog,
          ),
          if (_lastSpeedupsSharedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'آخر مشاركة للتسريعات مع المنسق: ${_formatSharedTime(_lastSpeedupsSharedAt!)}',
              style: TextStyle(fontSize: 10, color: textMuted),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          _buildSpeedupConsumptionHistorySection(
            cardBg,
            borderColor,
            textMuted,
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedupConsumptionHistorySection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      color: AppColors.primaryBronze,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'سجل استهلاك التسريعات لآخر 90 يومًا (REQ-17)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                key: const Key('add_speedup_consumption_btn'),
                onPressed: _showAddSpeedupConsumptionDialog,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('تسجيل استهلاك'),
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
            'سجل استهلاك التسريعات لآخر 90 يوماً مرتبط بعنوان المعركة، مع العزل التام للحساب وسقوط السجلات الأقدم من 90 يوماً تلقائياً دون المساس بسجلات التدقيق.',
            style: TextStyle(fontSize: 11, color: textMuted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBronze.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.primaryBronze.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'إجمالي الاستهلاك (آخر 90 يومًا)',
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_totalSpeedupHoursConsumed.toStringAsFixed(1)} ساعة',
                        key: const Key('speedup_consumption_90d_total_badge'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryBronze,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor
                        .withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(context).dividerColor
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'عدد العمليات المسجلة',
                        style: TextStyle(fontSize: 11, color: textMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_speedupRecords.length} عملية',
                        key: const Key('speedup_consumption_count_badge'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).textTheme.bodyLarge?.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isLoadingSpeedupRecords)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_speedupRecords.isEmpty)
            Container(
              key: const Key('speedup_consumption_empty_state'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.history_toggle_off,
                    size: 36,
                    color: textMuted.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'لا توجد سجلات استهلاك للتسريعات خلال آخر 90 يومًا لهذا الحساب والمملكة.',
                    style: TextStyle(color: textMuted, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              key: const Key('speedup_consumption_records_list'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _speedupRecords.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, idx) {
                final r = _speedupRecords[idx];
                final localTime = r.timestamp.toLocal();
                final formattedDate =
                    '${localTime.year}-${localTime.month.toString().padLeft(2, '0')}-${localTime.day.toString().padLeft(2, '0')} ${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';

                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(context).dividerColor
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryBronze.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${r.speedupTypeLabel} (${r.tierLabel})',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryBronze,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${r.quantity} قطعة (${r.totalHours.toStringAsFixed(1)} ساعة)',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formattedDate,
                            style: TextStyle(fontSize: 11, color: textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.shield_outlined,
                            size: 14,
                            color: AppColors.primaryBronze,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            r.battleTitle.isNotEmpty
                                ? 'عنوان المعركة: ${r.battleTitle}'
                                : 'عنوان المعركة: — (استهلاك عام)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: r.battleTitle.isNotEmpty
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: r.battleTitle.isNotEmpty
                                  ? Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.color
                                  : textMuted,
                            ),
                          ),
                          if (r.notes != null && r.notes!.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'ملاحظات: ${r.notes}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              },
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
            key: const Key('save_troops_btn'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('share_army_snapshot_btn'),
            icon: const Icon(Icons.share_outlined, size: 16),
            label: const Text('مشاركة لقطة الجيش مع المنسق'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryBronze,
              side: const BorderSide(color: AppColors.primaryBronze),
              minimumSize: const Size.fromHeight(40),
            ),
            onPressed: _profile == null ? null : _showShareArmyDialog,
          ),
          if (_lastArmySharedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'آخر مشاركة للجيش مع المنسق: ${_formatSharedTime(_lastArmySharedAt!)}',
              style: TextStyle(fontSize: 10, color: textMuted),
              textAlign: TextAlign.center,
            ),
          ],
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

  Widget _buildPendingRequestsBanner(
    Color cardBg,
    Color borderColor,
    bool isDark,
  ) {
    final pendingCount = _coordinatorRequests
        .where(
          (r) =>
              !_playerResponsesByRequestId.containsKey(r.id) &&
              r.status == DataRequestStatus.active,
        )
        .length;
    return Container(
      key: const Key('player_pending_requests_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.mark_email_unread_outlined,
            color: Colors.orange,
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'لديك $pendingCount طلب إدخال بيانات من المنسق بانتظار استجابتك',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'يرجى فتح الطلب، مراجعة وتعديل بياناتك، ثم تأكيد الإرسال لتحديث خطط المملكة.',
                  style: TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
          ElevatedButton(
            key: const Key('open_requests_tab_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => setState(() => _activeSection = 8),
            child: const Text(
              'عرض الطلبات',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoordinatorRequestsSection(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Column(
      key: const Key('coordinator_requests_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildActiveSharesCard(cardBg, borderColor, textMuted),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.assignment_outlined, color: AppColors.primaryBronze),
                SizedBox(width: 8),
                Text(
                  'طلبات البيانات الموجهة من المنسق',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            IconButton(
              tooltip: 'تحديث الطلبات',
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: _loadCoordinatorRequests,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primaryBronze.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.primaryBronze.withValues(alpha: 0.3),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.security, size: 18, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'خصوصية البيانات: عند استجابتك لطلب، يتم إرسال الشريحة المطلوبة فقط (تشكيلات الجيش، أو التسريعات، أو الموارد والمصابين) دون كشف أو رفع ملفك الشخصي بالكامل، ولا يلزم تفعيل المزامنة الشخصية.',
                  style: TextStyle(fontSize: 11, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_isLoadingRequests)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24.0),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_coordinatorRequests.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined, size: 48, color: textMuted),
                  const SizedBox(height: 8),
                  const Text(
                    'لا توجد طلبات بيانات موجهة إليك حالياً',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'عندما يصدر المنسق طلباً جديداً، سيظهر هنا مباشرة.',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ],
              ),
            ),
          )
        else
          ListView.separated(
            key: const Key('coordinator_requests_list'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _coordinatorRequests.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) {
              final req = _coordinatorRequests[idx];
              final hasResponded = _playerResponsesByRequestId.containsKey(
                req.id,
              );
              final resp = _playerResponsesByRequestId[req.id];

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hasResponded
                        ? AppColors.statusSuccess.withValues(alpha: 0.5)
                        : (req.isExpired
                              ? Colors.red.withValues(alpha: 0.5)
                              : AppColors.primaryBronze.withValues(alpha: 0.5)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBronze.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            req.type.labelArabic,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBronze,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: hasResponded
                                ? AppColors.statusSuccess.withValues(
                                    alpha: 0.15,
                                  )
                                : (req.isExpired
                                      ? Colors.red.withValues(alpha: 0.15)
                                      : Colors.orange.withValues(alpha: 0.15)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            hasResponded
                                ? (resp!.isLate
                                      ? 'تمت الاستجابة (متأخر)'
                                      : 'تمت الاستجابة')
                                : (req.isExpired
                                      ? 'متأخر - منتهي الموعد'
                                      : 'بانتظار الاستجابة'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: hasResponded
                                  ? AppColors.statusSuccess
                                  : (req.isExpired
                                        ? Colors.red
                                        : Colors.orange),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      req.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (req.instructions.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'تعليمات المنسق: ${req.instructions}',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.person_outline, size: 14, color: textMuted),
                        const SizedBox(width: 4),
                        Text(
                          'منشئ الطلب: ${req.coordinatorName}',
                          style: TextStyle(fontSize: 11, color: textMuted),
                        ),
                        const SizedBox(width: 14),
                        if (req.deadline != null) ...[
                          Icon(
                            Icons.timer_outlined,
                            size: 14,
                            color: textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'الموعد النهائي: ${_formatSharedTime(req.deadline!)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: req.isExpired ? Colors.red : textMuted,
                              fontWeight: req.isExpired
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const Divider(height: 18),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (hasResponded)
                          Text(
                            'أُرسلت الاستجابة في: ${_formatSharedTime(resp!.submittedAt)}',
                            style: TextStyle(fontSize: 11, color: textMuted),
                          )
                        else
                          Text(
                            'الحالة: لم ترسل بياناتك بعد',
                            style: TextStyle(fontSize: 11, color: textMuted),
                          ),
                        if (hasResponded)
                          OutlinedButton.icon(
                            key: Key('view_response_details_btn_${req.id}'),
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 16,
                            ),
                            label: const Text('معاينة الاستجابة المرسلة'),
                            onPressed: () => _showResponseDetailsDialog(resp!),
                          )
                        else
                          ElevatedButton.icon(
                            key: Key('respond_request_btn_${req.id}'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryBronze,
                              foregroundColor: const Color(0xFF1A1408),
                            ),
                            icon: const Icon(Icons.send_rounded, size: 16),
                            label: const Text('مراجعة وإرسال الاستجابة'),
                            onPressed: () => _showRespondToRequestDialog(req),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  void _showResponseDetailsDialog(PlayerDataResponse res) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.check_circle_outline,
                color: AppColors.statusSuccess,
              ),
              const SizedBox(width: 8),
              Text('تفاصيل الاستجابة: ${res.type.labelArabic}'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('تاريخ الإرسال: ${_formatSharedTime(res.submittedAt)}'),
                if (res.isLate)
                  const Text(
                    'الحالة: أُرسلت بعد الموعد النهائي (متأخر)',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                const Divider(height: 16),
                if (res.troopsData != null) ...[
                  const Text(
                    'تشكيلات القوات المرسلة:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  ..._troopKinds.map((k) {
                    final map = k == 'مشاة'
                        ? res.troopsData!.infantryByTier
                        : k == 'رماة'
                        ? res.troopsData!.archersByTier
                        : k == 'فرسان'
                        ? res.troopsData!.cavalryByTier
                        : res.troopsData!.chariotsByTier;
                    final total = map.values.fold(0, (sum, v) => sum + v);
                    return Text(
                      '• $k: ${total > 0 ? total.toString() : "0"} جندي',
                    );
                  }),
                ],
                if (res.speedupsData != null) ...[
                  const Text(
                    'رصيد التسريعات المرسل:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text('• ساعات (8 ساعات): ${res.speedupsData!.h8}'),
                  Text('• ساعات (24 ساعة): ${res.speedupsData!.h24}'),
                  Text('• صناديق ساعتين: ${res.speedupsData!.boxes2h}'),
                ],
                if (res.resourcesData != null) ...[
                  const Text(
                    'الموارد ومصابي المستشفى:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• القمح: ${res.resourcesData!.wheat.direct.toStringAsFixed(0)}',
                  ),
                  Text(
                    '• الخشب: ${res.resourcesData!.wood.direct.toStringAsFixed(0)}',
                  ),
                  Text(
                    '• الحديد: ${res.resourcesData!.iron.direct.toStringAsFixed(0)}',
                  ),
                  Text(
                    '• الفضة: ${res.resourcesData!.silver.direct.toStringAsFixed(0)}',
                  ),
                  if (res.hospitalWounded != null)
                    Text(
                      '• مصابي المستشفى: ${res.hospitalWounded} جندي',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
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

  void _showRespondToRequestDialog(CoordinatorDataRequest req) {
    // تجهيز حقول الإدخال والمعاينة المسبقة بحسب نوع الطلب
    final woundedCtrl = TextEditingController(text: '0');
    final armyControllers = <String, Map<String, TextEditingController>>{};
    final resControllers = <String, TextEditingController>{};
    final spdControllers = <String, TextEditingController>{};

    if (req.type == DataRequestType.armyFormations) {
      for (final k in _troopKinds) {
        armyControllers[k] = {};
        for (final t in _primaryTiers) {
          final curr = _troopTierControllers[k]?[t]?.text.trim() ?? '';
          armyControllers[k]![t] = TextEditingController(
            text: curr.isNotEmpty ? curr : '0',
          );
        }
      }
    } else if (req.type == DataRequestType.resourcesAndHospital) {
      for (final r in ['wheat', 'wood', 'iron', 'silver']) {
        final curr = _resControllers[r]?['direct']?.text.trim() ?? '';
        resControllers[r] = TextEditingController(
          text: curr.isNotEmpty ? curr : '0',
        );
      }
    } else if (req.type == DataRequestType.speedupsBalance) {
      for (final s in ['h1', 'h2', 'h8', 'h12', 'h24', 'boxes2h']) {
        final curr = _spdControllers[s]?.text.trim() ?? '';
        spdControllers[s] = TextEditingController(
          text: curr.isNotEmpty ? curr : '0',
        );
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: Row(
                children: [
                  const Icon(
                    Icons.send_rounded,
                    color: AppColors.primaryBronze,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text('استجابة: ${req.title}')),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBronze.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'نوع الطلب: ${req.type.labelArabic}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            if (req.instructions.isNotEmpty)
                              Text(
                                'التعليمات: ${req.instructions}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            if (req.deadline != null)
                              Text(
                                'الموعد النهائي: ${_formatSharedTime(req.deadline!)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: req.isExpired ? Colors.red : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'راجع وعدّل بياناتك التي سيتم إرسالها للمنسق:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (req.type == DataRequestType.armyFormations) ...[
                        ..._troopKinds.map((k) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  k,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryBronze,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: _primaryTiers.map((t) {
                                    return Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2.0,
                                        ),
                                        child: TextFormField(
                                          controller: armyControllers[k]![t],
                                          keyboardType: TextInputType.number,
                                          decoration: InputDecoration(
                                            labelText: t,
                                            border: const OutlineInputBorder(),
                                            isDense: true,
                                            contentPadding:
                                                const EdgeInsets.all(8),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                      if (req.type == DataRequestType.resourcesAndHospital) ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: resControllers['wheat'],
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'القمح المباشر',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                controller: resControllers['wood'],
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'الخشب المباشر',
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
                              child: TextFormField(
                                controller: resControllers['iron'],
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'الحديد المباشر',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                controller: resControllers['silver'],
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'الفضة المباشرة',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('request_hospital_wounded_input'),
                          controller: woundedCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'عدد مصابي المستشفى حالياً (جندي)',
                            hintText: 'مثال: 15000',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(
                              Icons.local_hospital_outlined,
                              color: Colors.red,
                            ),
                            isDense: true,
                          ),
                        ),
                      ],
                      if (req.type == DataRequestType.speedupsBalance) ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: spdControllers['h8'],
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'تسريعات 8 ساعات',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                controller: spdControllers['h24'],
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'تسريعات 24 ساعة',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: spdControllers['boxes2h'],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'صناديق ساعتين',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Text(
                          'تأكيد الخصوصية: سيتم إرسال الأرقام أعلاه فقط إلى جدول المنسق المجمع للمملكة. لن يتم رفع بيانات غير مطلوبة.',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton.icon(
                  key: const Key('confirm_submit_response_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBronze,
                    foregroundColor: const Color(0xFF1A1408),
                  ),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('تأكيد وإرسال الاستجابة'),
                  onPressed: () async {
                    // التحقق من القيم السالبة
                    bool hasNegative = false;
                    if (req.type == DataRequestType.armyFormations) {
                      for (final k in armyControllers.keys) {
                        for (final t in armyControllers[k]!.keys) {
                          final v = int.tryParse(
                            armyControllers[k]![t]!.text.trim(),
                          );
                          if (v == null || v < 0) hasNegative = true;
                        }
                      }
                    } else if (req.type ==
                        DataRequestType.resourcesAndHospital) {
                      for (final r in resControllers.keys) {
                        final v = double.tryParse(
                          resControllers[r]!.text.trim(),
                        );
                        if (v == null || v < 0) hasNegative = true;
                      }
                      final w = int.tryParse(woundedCtrl.text.trim());
                      if (w == null || w < 0) hasNegative = true;
                    } else if (req.type == DataRequestType.speedupsBalance) {
                      for (final s in spdControllers.keys) {
                        final v = int.tryParse(spdControllers[s]!.text.trim());
                        if (v == null || v < 0) hasNegative = true;
                      }
                    }

                    if (hasNegative) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'تم اكتشاف قيمة سالبة أو غير صحيحة. يرجى تصحيحها قبل الإرسال.',
                          ),
                          backgroundColor: AppColors.statusWarning,
                        ),
                      );
                      return;
                    }

                    Navigator.of(ctx).pop();

                    CastleTroopInventory? troopsData;
                    CastleResourceInventory? resourcesData;
                    CastleSpeedupInventory? speedupsData;
                    int? hospitalWounded;

                    if (req.type == DataRequestType.armyFormations) {
                      Map<String, int> getKindMap(String k) {
                        final map = <String, int>{};
                        for (final t in _primaryTiers) {
                          final count =
                              int.tryParse(
                                armyControllers[k]![t]!.text.trim(),
                              ) ??
                              0;
                          if (count > 0) map[t] = count;
                        }
                        return map;
                      }

                      troopsData = CastleTroopInventory(
                        infantryByTier: getKindMap('مشاة'),
                        archersByTier: getKindMap('رماة'),
                        cavalryByTier: getKindMap('فرسان'),
                        chariotsByTier: getKindMap('عربات'),
                      );
                    } else if (req.type ==
                        DataRequestType.resourcesAndHospital) {
                      resourcesData = CastleResourceInventory(
                        wheat: ResourceBalance(
                          direct:
                              double.tryParse(
                                resControllers['wheat']!.text.trim(),
                              ) ??
                              0,
                        ),
                        wood: ResourceBalance(
                          direct:
                              double.tryParse(
                                resControllers['wood']!.text.trim(),
                              ) ??
                              0,
                        ),
                        iron: ResourceBalance(
                          direct:
                              double.tryParse(
                                resControllers['iron']!.text.trim(),
                              ) ??
                              0,
                        ),
                        silver: ResourceBalance(
                          direct:
                              double.tryParse(
                                resControllers['silver']!.text.trim(),
                              ) ??
                              0,
                        ),
                      );
                      hospitalWounded =
                          int.tryParse(woundedCtrl.text.trim()) ?? 0;
                    } else if (req.type == DataRequestType.speedupsBalance) {
                      speedupsData = CastleSpeedupInventory(
                        h1:
                            int.tryParse(
                              spdControllers['h1']?.text.trim() ?? '0',
                            ) ??
                            0,
                        h2:
                            int.tryParse(
                              spdControllers['h2']?.text.trim() ?? '0',
                            ) ??
                            0,
                        h8:
                            int.tryParse(
                              spdControllers['h8']?.text.trim() ?? '0',
                            ) ??
                            0,
                        h12:
                            int.tryParse(
                              spdControllers['h12']?.text.trim() ?? '0',
                            ) ??
                            0,
                        h24:
                            int.tryParse(
                              spdControllers['h24']?.text.trim() ?? '0',
                            ) ??
                            0,
                        boxes2h:
                            int.tryParse(
                              spdControllers['boxes2h']?.text.trim() ?? '0',
                            ) ??
                            0,
                      );
                    }

                    final playerUid =
                        _playerUidController.text.trim().isNotEmpty
                        ? _playerUidController.text.trim()
                        : SupabaseAuthService.instance.currentSession.userId;

                    final response = PlayerDataResponse(
                      id: 'resp_${DateTime.now().millisecondsSinceEpoch}',
                      requestId: req.id,
                      playerUid: playerUid,
                      playerName: _playerNameController.text.trim().isNotEmpty
                          ? _playerNameController.text.trim()
                          : 'لاعب القلعة',
                      castleName: _castleNameController.text.trim().isNotEmpty
                          ? _castleNameController.text.trim()
                          : 'القلعة الرئيسية',
                      kingdomNumber: req.kingdomNumber,
                      type: req.type,
                      submittedAt: DateTime.now().toUtc(),
                      isLate: req.isExpired,
                      troopsData: troopsData,
                      resourcesData: resourcesData,
                      speedupsData: speedupsData,
                      hospitalWounded: hospitalWounded,
                      combatPower: _parsePositiveDouble(
                        _combatPowerController.text,
                        0.0,
                      ),
                    );

                    final success = await _requestRepo.submitResponse(response);
                    await _loadCoordinatorRequests();

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          success
                              ? 'تم إرسال الاستجابة للمنسق بنجاح.'
                              : 'تعذر إرسال الاستجابة.',
                        ),
                        backgroundColor: success
                            ? AppColors.statusSuccess
                            : AppColors.statusDanger,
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

  Widget _buildActiveSharesCard(
    Color cardBg,
    Color borderColor,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.share_outlined, color: AppColors.primaryBronze),
              SizedBox(width: 8),
              Text(
                'المشاركات النشطة وسحب المشاركة مع المنسق',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'يمكنك في أي وقت سحب مشاركة أي فئة مع المنسق. سحب المشاركة يمنع المنسق من رؤية التحديثات المستقبلية دون حذف بياناتك الشخصية المحلية أو السحابية.',
            style: TextStyle(fontSize: 11, color: textMuted, height: 1.4),
          ),
          const SizedBox(height: 12),
          _buildShareCategoryTile(
            categoryTitle: 'تشكيلات الجيش والقوات',
            dataType: 'army',
            lastSharedAt: _lastArmySharedAt,
            revokeKey: const Key('revoke_army_share_btn'),
            textMuted: textMuted,
          ),
          const Divider(height: 16),
          _buildShareCategoryTile(
            categoryTitle: 'الموارد ومصابي المستشفى',
            dataType: 'resources',
            lastSharedAt: _lastResourcesSharedAt,
            revokeKey: const Key('revoke_resources_share_btn'),
            textMuted: textMuted,
          ),
          const Divider(height: 16),
          _buildShareCategoryTile(
            categoryTitle: 'أرصدة التسريعات',
            dataType: 'speedups',
            lastSharedAt: _lastSpeedupsSharedAt,
            revokeKey: const Key('revoke_speedups_share_btn'),
            textMuted: textMuted,
          ),
        ],
      ),
    );
  }

  Widget _buildShareCategoryTile({
    required String categoryTitle,
    required String dataType,
    required DateTime? lastSharedAt,
    required Key revokeKey,
    required Color textMuted,
  }) {
    final isShared = lastSharedAt != null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isShared
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    size: 16,
                    color: isShared ? AppColors.statusSuccess : textMuted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    categoryTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                isShared
                    ? 'الحالة: مشاركة نشطة (آخر مشاركة: ${_formatSharedTime(lastSharedAt)})'
                    : 'الحالة: غير مشارك حالياً مع المنسق',
                style: TextStyle(
                  fontSize: 11,
                  color: isShared ? AppColors.statusSuccess : textMuted,
                ),
              ),
            ],
          ),
        ),
        if (isShared)
          OutlinedButton.icon(
            key: revokeKey,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.statusDanger,
              side: const BorderSide(color: AppColors.statusDanger),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.link_off_rounded, size: 14),
            label: const Text('سحب المشاركة', style: TextStyle(fontSize: 11)),
            onPressed: () => _revokeShare(dataType, categoryTitle),
          ),
      ],
    );
  }

  Future<void> _revokeShare(String dataType, String categoryTitle) async {
    final uid = _playerUidController.text.trim().isNotEmpty
        ? _playerUidController.text.trim()
        : SupabaseAuthService.instance.currentSession.userId;
    final kNo = int.tryParse(_kingdomNumberController.text) ?? 1205;

    final success = await _sharingService.revokeShare(
      dataType: dataType,
      playerUid: uid,
      kingdomNumber: kNo,
    );

    if (mounted) {
      if (success) {
        setState(() {
          if (dataType == 'army') _lastArmySharedAt = null;
          if (dataType == 'resources') _lastResourcesSharedAt = null;
          if (dataType == 'speedups') _lastSpeedupsSharedAt = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم سحب مشاركة $categoryTitle مع المنسق بنجاح.'),
            backgroundColor: AppColors.statusSuccess,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر سحب مشاركة $categoryTitle.'),
            backgroundColor: AppColors.statusDanger,
          ),
        );
      }
    }
  }
}
