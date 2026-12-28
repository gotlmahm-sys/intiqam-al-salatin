import 'dart:convert';

/// حدود المستويات القابلة للتعديل ديناميكياً بواسطة المنسق والمالك
class CoordinatorLevelBounds {
  final int maxCastleLevel; // الحد الأقصى لمستوى القلعة (1–30)
  final int maxPrestigeLevel; // الحد الأقصى للهيبة (1–10)
  final int maxPrinceLevel; // الحد الأقصى لمستوى الأمير (1–110)
  final int maxGloryLevel; // الحد الأقصى لمستوى المجد (1–70)
  final int maxEagleLevel; // الحد الأقصى لمستوى النسر (افتراضي مؤقت 30)
  final int maxOldTitanLevel; // مستوى المارد القديم (بحد أقصى معتمد 350)
  final int maxNewTitanLevel; // مستوى المارد الجديد (بحد أقصى معتمد 450)
  final int maxGlandLevel; // مستوى الغدة (بحد أقصى معتمد 45)
  final int maxStarLevel; // مستوى النجومية (بحد أقصى معتمد 8)

  const CoordinatorLevelBounds({
    this.maxCastleLevel = 30,
    this.maxPrestigeLevel = 10,
    this.maxPrinceLevel = 110,
    this.maxGloryLevel = 70,
    this.maxEagleLevel = 30,
    this.maxOldTitanLevel = 350,
    this.maxNewTitanLevel = 450,
    this.maxGlandLevel = 45,
    this.maxStarLevel = 8,
  });

  CoordinatorLevelBounds copyWith({
    int? maxCastleLevel,
    int? maxPrestigeLevel,
    int? maxPrinceLevel,
    int? maxGloryLevel,
    int? maxEagleLevel,
    int? maxOldTitanLevel,
    int? maxNewTitanLevel,
    int? maxGlandLevel,
    int? maxStarLevel,
  }) {
    return CoordinatorLevelBounds(
      maxCastleLevel: maxCastleLevel ?? this.maxCastleLevel,
      maxPrestigeLevel: maxPrestigeLevel ?? this.maxPrestigeLevel,
      maxPrinceLevel: maxPrinceLevel ?? this.maxPrinceLevel,
      maxGloryLevel: maxGloryLevel ?? this.maxGloryLevel,
      maxEagleLevel: maxEagleLevel ?? this.maxEagleLevel,
      maxOldTitanLevel: maxOldTitanLevel ?? this.maxOldTitanLevel,
      maxNewTitanLevel: maxNewTitanLevel ?? this.maxNewTitanLevel,
      maxGlandLevel: maxGlandLevel ?? this.maxGlandLevel,
      maxStarLevel: maxStarLevel ?? this.maxStarLevel,
    );
  }

  Map<String, dynamic> toMap() => {
    'max_castle_level': maxCastleLevel,
    'max_prestige_level': maxPrestigeLevel,
    'max_prince_level': maxPrinceLevel,
    'max_glory_level': maxGloryLevel,
    'max_eagle_level': maxEagleLevel,
    'max_old_titan_level': maxOldTitanLevel,
    'max_new_titan_level': maxNewTitanLevel,
    'max_gland_level': maxGlandLevel,
    'max_star_level': maxStarLevel,
  };

  factory CoordinatorLevelBounds.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CoordinatorLevelBounds();
    return CoordinatorLevelBounds(
      maxCastleLevel: (map['max_castle_level'] as num?)?.toInt() ?? 30,
      maxPrestigeLevel: (map['max_prestige_level'] as num?)?.toInt() ?? 10,
      maxPrinceLevel: (map['max_prince_level'] as num?)?.toInt() ?? 110,
      maxGloryLevel: (map['max_glory_level'] as num?)?.toInt() ?? 70,
      maxEagleLevel: (map['max_eagle_level'] as num?)?.toInt() ?? 30,
      maxOldTitanLevel: (map['max_old_titan_level'] as num?)?.toInt() ?? 350,
      maxNewTitanLevel: (map['max_new_titan_level'] as num?)?.toInt() ?? 450,
      maxGlandLevel: (map['max_gland_level'] as num?)?.toInt() ?? 45,
      maxStarLevel: (map['max_star_level'] as num?)?.toInt() ?? 8,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory CoordinatorLevelBounds.fromJson(String source) =>
      CoordinatorLevelBounds.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );
}

/// تفصيل رصيد مورد محدد (المباشر في الشريط العلوي + الحقيبة + الصناديق)
class ResourceBalance {
  final double direct; // الرصيد المباشر في الشريط العلوي
  final double bag; // في الحقيبة
  final double boxes; // رصيد الصناديق (نظام مستقل)
  final bool directSet; // تمييز الصفر الصريح عن القيمة غير المدخلة
  final bool bagSet;
  final bool boxesSet;

  const ResourceBalance({
    this.direct = 0.0,
    this.bag = 0.0,
    this.boxes = 0.0,
    this.directSet = false,
    this.bagSet = false,
    this.boxesSet = false,
  });

  /// إجمالي الموارد المتاحة فعلياً للاستخدام (الشريط العلوي + الحقيبة) دون خلط الصناديق
  double get availableTotal => direct + bag;

  /// الإجمالي القديم متوافقاً
  double get total => direct + bag + boxes;

  ResourceBalance copyWith({
    double? direct,
    double? bag,
    double? boxes,
    bool? directSet,
    bool? bagSet,
    bool? boxesSet,
  }) =>
      ResourceBalance(
        direct: direct ?? this.direct,
        bag: bag ?? this.bag,
        boxes: boxes ?? this.boxes,
        directSet: directSet ?? this.directSet,
        bagSet: bagSet ?? this.bagSet,
        boxesSet: boxesSet ?? this.boxesSet,
      );

  Map<String, dynamic> toMap() => {
    'direct': direct,
    'bag': bag,
    'boxes': boxes,
    'direct_set': directSet,
    'bag_set': bagSet,
    'boxes_set': boxesSet,
  };

  factory ResourceBalance.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const ResourceBalance();
    final d = (map['direct'] as num?)?.toDouble() ?? 0.0;
    final b = (map['bag'] as num?)?.toDouble() ?? 0.0;
    final bx = (map['boxes'] as num?)?.toDouble() ?? 0.0;
    return ResourceBalance(
      direct: d,
      bag: b,
      boxes: bx,
      directSet: (map['direct_set'] as bool?) ?? (d > 0),
      bagSet: (map['bag_set'] as bool?) ?? (b > 0),
      boxesSet: (map['boxes_set'] as bool?) ?? (bx > 0),
    );
  }
}

/// مخزون الموارد السبعة المعتمدة لمشروع «انتقام السلاطين»
class CastleResourceInventory {
  final ResourceBalance wheat;
  final ResourceBalance wood;
  final ResourceBalance iron;
  final ResourceBalance silver;
  final ResourceBalance crystal;
  final ResourceBalance meteor;
  final ResourceBalance antidote;

  const CastleResourceInventory({
    this.wheat = const ResourceBalance(),
    this.wood = const ResourceBalance(),
    this.iron = const ResourceBalance(),
    this.silver = const ResourceBalance(),
    this.crystal = const ResourceBalance(),
    this.meteor = const ResourceBalance(),
    this.antidote = const ResourceBalance(),
  });

  Map<String, dynamic> toMap() => {
    'wheat': wheat.toMap(),
    'wood': wood.toMap(),
    'iron': iron.toMap(),
    'silver': silver.toMap(),
    'crystal': crystal.toMap(),
    'meteor': meteor.toMap(),
    'antidote': antidote.toMap(),
  };

  factory CastleResourceInventory.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CastleResourceInventory();
    return CastleResourceInventory(
      wheat: ResourceBalance.fromMap(map['wheat'] as Map<String, dynamic>?),
      wood: ResourceBalance.fromMap(map['wood'] as Map<String, dynamic>?),
      iron: ResourceBalance.fromMap(map['iron'] as Map<String, dynamic>?),
      silver: ResourceBalance.fromMap(map['silver'] as Map<String, dynamic>?),
      crystal: ResourceBalance.fromMap(map['crystal'] as Map<String, dynamic>?),
      meteor: ResourceBalance.fromMap(map['meteor'] as Map<String, dynamic>?),
      antidote: ResourceBalance.fromMap(
        map['antidote'] as Map<String, dynamic>?,
      ),
    );
  }
}

/// مخزون فئات تسريع اللعبة العشر المعتمدة وصناديق الساعتين
class CastleSpeedupInventory {
  final int m1; // 1 دقيقة
  final int m5; // 5 دقائق
  final int m15; // 15 دقيقة
  final int m30; // 30 دقيقة
  final int h1; // 1 ساعة (60د)
  final int h2; // 2 ساعة (120د)
  final int h8; // 8 ساعات (480د)
  final int h12; // 12 ساعة (720د)
  final int h24; // 24 ساعة (1440د)
  final int boxes2h; // صناديق تسريع (2 ساعة لكل صندوق)

  const CastleSpeedupInventory({
    this.m1 = 0,
    this.m5 = 0,
    this.m15 = 0,
    this.m30 = 0,
    this.h1 = 0,
    this.h2 = 0,
    this.h8 = 0,
    this.h12 = 0,
    this.h24 = 0,
    this.boxes2h = 0,
  });

  int get totalMinutes {
    return (m1 * 1) +
        (m5 * 5) +
        (m15 * 15) +
        (m30 * 30) +
        (h1 * 60) +
        (h2 * 120) +
        (h8 * 480) +
        (h12 * 720) +
        (h24 * 1440) +
        (boxes2h * 120);
  }

  double get totalHours => totalMinutes / 60.0;

  Map<String, dynamic> toMap() => {
    'm1': m1,
    'm5': m5,
    'm15': m15,
    'm30': m30,
    'h1': h1,
    'h2': h2,
    'h8': h8,
    'h12': h12,
    'h24': h24,
    'boxes2h': boxes2h,
  };

  factory CastleSpeedupInventory.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CastleSpeedupInventory();
    return CastleSpeedupInventory(
      m1: (map['m1'] as num?)?.toInt() ?? 0,
      m5: (map['m5'] as num?)?.toInt() ?? 0,
      m15: (map['m15'] as num?)?.toInt() ?? 0,
      m30: (map['m30'] as num?)?.toInt() ?? 0,
      h1: (map['h1'] as num?)?.toInt() ?? 0,
      h2: (map['h2'] as num?)?.toInt() ?? 0,
      h8: (map['h8'] as num?)?.toInt() ?? 0,
      h12: (map['h12'] as num?)?.toInt() ?? 0,
      h24: (map['h24'] as num?)?.toInt() ?? 0,
      boxes2h: (map['boxes2h'] as num?)?.toInt() ?? 0,
    );
  }
}

/// إحصائيات جيش القلعة حسب النوع والرتبة
class CastleTroopInventory {
  final Map<String, int> infantryByTier;
  final Map<String, int> archersByTier;
  final Map<String, int> cavalryByTier;
  final Map<String, int> chariotsByTier;

  const CastleTroopInventory({
    this.infantryByTier = const {},
    this.archersByTier = const {},
    this.cavalryByTier = const {},
    this.chariotsByTier = const {},
  });

  int get totalInfantry =>
      infantryByTier.values.fold(0, (sum, val) => sum + val);
  int get totalArchers => archersByTier.values.fold(0, (sum, val) => sum + val);
  int get totalCavalry => cavalryByTier.values.fold(0, (sum, val) => sum + val);
  int get totalChariots =>
      chariotsByTier.values.fold(0, (sum, val) => sum + val);

  int get totalTroops =>
      totalInfantry + totalArchers + totalCavalry + totalChariots;

  Map<String, dynamic> toMap() => {
    'infantry': infantryByTier,
    'archers': archersByTier,
    'cavalry': cavalryByTier,
    'chariots': chariotsByTier,
  };

  factory CastleTroopInventory.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CastleTroopInventory();
    Map<String, int> parseTierMap(dynamic m) {
      if (m is Map) {
        return m.map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
      }
      return const {};
    }

    return CastleTroopInventory(
      infantryByTier: parseTierMap(map['infantry']),
      archersByTier: parseTierMap(map['archers']),
      cavalryByTier: parseTierMap(map['cavalry']),
      chariotsByTier: parseTierMap(map['chariots']),
    );
  }
}

/// الكيان الشامل لملف اللاعب ومخزون القلعة مع الحقول التكتيكية الموسعة
class PlayerProfile {
  final String id;
  final String internalPlayerId; // المعرف الداخلي الثابت المنفصل عن UID والاسم
  final String playerUid; // معرّف اللاعب (UID) فريد
  final String playerName; // اسم اللاعب
  final String castleName; // اسم القلعة
  final String castleLine; // خط القلعة: archers | infantry | dual
  final Map<String, dynamic> customFields; // حقول قلعة قابلة للتوسع مستقبلاً
  final int kingdomNumber; // رقم المملكة (1 إلى 1000)
  final String kingdomName; // اسم المملكة
  final String coordinatorName; // قائد المملكة / المنسق المرتبط
  final String allianceTag; // وسم التحالف (مثل [VIP])
  final int castleLevel; // مستوى القلعة (1–30)
  final int? prestigeLevel; // مستوى الهيبة (1–10)
  final int princeLevel; // مستوى الأمير (1–110)
  final int gloryLevel; // مستوى المجد (1–70)
  final int oldMonsterLevel; // مستوى الوحش القديم (1–350)
  final int newMonsterLevel; // مستوى الوحش الجديد (1–450)
  final double combatPower; // القوة القتالية
  final int oldTitanLevel; // مستوى المارد القديم
  final int newTitanLevel; // مستوى المارد الجديد
  final int glandLevel; // مستوى الغدة
  final int starLevel; // مستوى النجومية
  final int eagleLevel; // مستوى النسر
  final int eagleRank; // رتبة النسر
  final Map<String, int> cardsCount; // البطاقات وأعدادها حسب الفئة
  final double cardsActivationRate; // نسبة تفعيل البطاقات (%)
  final double redMarchSpeed; // تسريعات المسيرة الحمراء (%)
  final double blueMarchSpeed; // تسريعات المسيرة الزرقاء (%)
  final double superEnergy; // الطاقة الخارقة

  // الأختام
  final int princeSealsLevel; // مستوى أختام الأمير
  final int militarySealsLevel; // مستوى الأختام العسكرية
  final Map<String, int> sealsCount; // مخزون الأختام حسب الفئة

  // الأبطال
  final int heroesCount; // عدد الأبطال المتاحين
  final int maxHeroLevel; // أعلى مستوى بطل
  final Map<String, int> heroesCountByRank; // أعداد الأبطال حسب الرتبة

  // خصائص المارد التكتيكية (قديم وجديد)
  final double oldTitanAttackPct; // نسبة هجوم المارد القديم (%)
  final double oldTitanDefensePct; // نسبة دفاع المارد القديم (%)
  final double newTitanAttackPct; // نسبة هجوم المارد الجديد (%)
  final double newTitanDefensePct; // نسبة دفاع المارد الجديد (%)
  final double newTitanHpPct; // نسبة صحة المارد الجديد (%)

  // الخصائص التكتيكية المعتمدة (مشاة، رماة، فرسان)
  final double infantryAttributeAttack; // خاصية مشاة - هجوم (%)
  final double infantryAttributeDefense; // خاصية مشاة - دفاع (%)
  final double infantryAttributeHp; // خاصية مشاة - صحة (%)
  final double archersAttributeAttack; // خاصية رماة - هجوم (%)
  final double archersAttributeDefense; // خاصية رماة - دفاع (%)
  final double archersAttributeHp; // خاصية رماة - صحة (%)
  final double cavalryAttributeAttack; // خاصية فرسان - هجوم (%)
  final double cavalryAttributeDefense; // خاصية فرسان - دفاع (%)
  final double cavalryAttributeHp; // خاصية فرسان - صحة (%)

  // العلاج ومصابي المستشفى
  final int hospitalWounded; // مصابو المستشفى الحاليين
  final int hospitalCapacity; // سعة الاستيعاب الكلية للمستشفى
  final double healingSpeedPct; // سرعة العلاج (%)

  // التدريب والتجنيد
  final int trainingCapacity; // سعة التدريب في الدفعة
  final int unitsInTraining; // القوات قيد التدريب حالياً
  final double trainingSpeedPct; // سرعة التدريب (%)

  // تتبع وقت انتهاء درع الحماية ومضاد التجسس
  final DateTime? peaceShieldExpiresAt; // وقت انتهاء درع الحماية بتوقيت UTC
  final DateTime? antiSpyExpiresAt; // وقت انتهاء مضاد التجسس بتوقيت UTC

  final bool isPrivacyEnabled; // مفتاح خصوصية القلعة والمخزون (REQ-42) لمنع تسريب البيانات للمنسق
  final bool isInitialized; // هل تم إعداد وتأكيد بيانات القلعة من المستخدم أم هو حساب جديد فارغ؟
  final DateTime updatedAt;
  final int gloryCoins;
  final int inventoryRevision;
  final CastleResourceInventory resources;
  final CastleSpeedupInventory speedups;
  final CastleTroopInventory troops;

  const PlayerProfile({
    required this.id,
    this.internalPlayerId = '',
    this.playerUid = '',
    this.playerName = 'أمير المملكة',
    this.castleName = 'قلعة جديدة',
    this.castleLine = '',
    this.customFields = const {},
    this.kingdomNumber = 1205,
    this.kingdomName = 'مملكة النصر',
    this.coordinatorName = 'منسق عام',
    this.allianceTag = '',
    this.castleLevel = 30,
    this.prestigeLevel,
    this.princeLevel = 45,
    this.gloryLevel = 1,
    this.oldMonsterLevel = 1,
    this.newMonsterLevel = 1,
    this.combatPower = 0.0,
    this.oldTitanLevel = 20,
    this.newTitanLevel = 15,
    this.glandLevel = 10,
    this.starLevel = 3,
    this.eagleLevel = 18,
    this.eagleRank = 4,
    this.cardsCount = const {},
    this.cardsActivationRate = 0.0,
    this.redMarchSpeed = 0.0,
    this.blueMarchSpeed = 0.0,
    this.superEnergy = 0.0,
    this.princeSealsLevel = 0,
    this.militarySealsLevel = 0,
    this.sealsCount = const {},
    this.heroesCount = 0,
    this.maxHeroLevel = 0,
    this.heroesCountByRank = const {},
    this.oldTitanAttackPct = 0.0,
    this.oldTitanDefensePct = 0.0,
    this.newTitanAttackPct = 0.0,
    this.newTitanDefensePct = 0.0,
    this.newTitanHpPct = 0.0,
    this.infantryAttributeAttack = 0.0,
    this.infantryAttributeDefense = 0.0,
    this.infantryAttributeHp = 0.0,
    this.archersAttributeAttack = 0.0,
    this.archersAttributeDefense = 0.0,
    this.archersAttributeHp = 0.0,
    this.cavalryAttributeAttack = 0.0,
    this.cavalryAttributeDefense = 0.0,
    this.cavalryAttributeHp = 0.0,
    this.hospitalWounded = 0,
    this.hospitalCapacity = 0,
    this.healingSpeedPct = 0.0,
    this.trainingCapacity = 0,
    this.unitsInTraining = 0,
    this.trainingSpeedPct = 0.0,
    this.peaceShieldExpiresAt,
    this.antiSpyExpiresAt,
    this.isPrivacyEnabled = true,
    this.isInitialized = true,
    required this.updatedAt,
    this.gloryCoins = 0,
    this.inventoryRevision = 0,
    this.resources = const CastleResourceInventory(),
    this.speedups = const CastleSpeedupInventory(),
    this.troops = const CastleTroopInventory(),
  });

  /// إنشاء ملف لاعب جديد فارغ تماماً وخالٍ من أي بيانات افتراضية تجريبية (Clean Initial State)
  factory PlayerProfile.empty({String? id, int kingdomNumber = 1205}) {
    return PlayerProfile(
      id: id ?? 'profile_new_${DateTime.now().millisecondsSinceEpoch}',
      playerUid: '',
      playerName: '',
      castleName: '',
      castleLine: '',
      customFields: const {},
      kingdomNumber: kingdomNumber,
      kingdomName: 'مملكة #$kingdomNumber',
      coordinatorName: '',
      allianceTag: '',
      castleLevel: 0,
      princeLevel: 0,
      gloryLevel: 0,
      oldMonsterLevel: 0,
      newMonsterLevel: 0,
      combatPower: 0.0,
      oldTitanLevel: 0,
      newTitanLevel: 0,
      glandLevel: 0,
      starLevel: 0,
      eagleLevel: 0,
      eagleRank: 0,
      cardsCount: const {},
      cardsActivationRate: 0.0,
      redMarchSpeed: 0.0,
      blueMarchSpeed: 0.0,
      superEnergy: 0.0,
      princeSealsLevel: 0,
      militarySealsLevel: 0,
      sealsCount: const {},
      heroesCount: 0,
      maxHeroLevel: 0,
      heroesCountByRank: const {},
      oldTitanAttackPct: 0.0,
      oldTitanDefensePct: 0.0,
      newTitanAttackPct: 0.0,
      newTitanDefensePct: 0.0,
      newTitanHpPct: 0.0,
      infantryAttributeAttack: 0.0,
      infantryAttributeDefense: 0.0,
      infantryAttributeHp: 0.0,
      archersAttributeAttack: 0.0,
      archersAttributeDefense: 0.0,
      archersAttributeHp: 0.0,
      cavalryAttributeAttack: 0.0,
      cavalryAttributeDefense: 0.0,
      cavalryAttributeHp: 0.0,
      hospitalWounded: 0,
      hospitalCapacity: 0,
      healingSpeedPct: 0.0,
      trainingCapacity: 0,
      unitsInTraining: 0,
      trainingSpeedPct: 0.0,
      peaceShieldExpiresAt: null,
      antiSpyExpiresAt: null,
      isPrivacyEnabled: true,
      isInitialized: false,
      updatedAt: DateTime.now(),
      gloryCoins: 0,
      inventoryRevision: 0,
      resources: const CastleResourceInventory(),
      speedups: const CastleSpeedupInventory(),
      troops: const CastleTroopInventory(),
    );
  }

  /// هل درع الحماية مفعل حالياً؟
  bool get isPeaceShieldActive =>
      peaceShieldExpiresAt != null &&
      peaceShieldExpiresAt!.isAfter(DateTime.now().toUtc());

  /// الوقت المتبقي لانتهاء درع الحماية
  Duration get peaceShieldRemaining {
    if (!isPeaceShieldActive) return Duration.zero;
    return peaceShieldExpiresAt!.difference(DateTime.now().toUtc());
  }

  /// حالة درع الحماية كنص منسق
  String get formattedPeaceShieldStatus {
    if (!isPeaceShieldActive) return 'منتهي (القلعة مكشوفة)';
    final d = peaceShieldRemaining;
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    if (hours >= 24) {
      final days = hours ~/ 24;
      final remHours = hours % 24;
      return '$days يوم و $remHours س متبقية';
    }
    return '$hours س و $minutes د متبقية';
  }

  /// هل مضاد التجسس مفعل حالياً؟
  bool get isAntiSpyActive =>
      antiSpyExpiresAt != null &&
      antiSpyExpiresAt!.isAfter(DateTime.now().toUtc());

  /// الوقت المتبقي لانتهاء مضاد التجسس
  Duration get antiSpyRemaining {
    if (!isAntiSpyActive) return Duration.zero;
    return antiSpyExpiresAt!.difference(DateTime.now().toUtc());
  }

  /// حالة مضاد التجسس كنص منسق
  String get formattedAntiSpyStatus {
    if (!isAntiSpyActive) return 'منتهي';
    final d = antiSpyRemaining;
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    if (hours >= 24) {
      final days = hours ~/ 24;
      final remHours = hours % 24;
      return '$days يوم و $remHours س متبقية';
    }
    return '$hours س و $minutes د متبقية';
  }

  PlayerProfile copyWith({
    String? id,
    String? internalPlayerId,
    String? playerUid,
    String? playerName,
    String? castleName,
    String? castleLine,
    Map<String, dynamic>? customFields,
    int? kingdomNumber,
    String? kingdomName,
    String? coordinatorName,
    String? allianceTag,
    int? castleLevel,
    int? prestigeLevel,
    bool clearPrestigeLevel = false,
    int? princeLevel,
    int? gloryLevel,
    int? oldMonsterLevel,
    int? newMonsterLevel,
    double? combatPower,
    int? oldTitanLevel,
    int? newTitanLevel,
    int? glandLevel,
    int? starLevel,
    int? eagleLevel,
    int? eagleRank,
    Map<String, int>? cardsCount,
    double? cardsActivationRate,
    double? redMarchSpeed,
    double? blueMarchSpeed,
    double? superEnergy,
    int? princeSealsLevel,
    int? militarySealsLevel,
    Map<String, int>? sealsCount,
    int? heroesCount,
    int? maxHeroLevel,
    Map<String, int>? heroesCountByRank,
    double? oldTitanAttackPct,
    double? oldTitanDefensePct,
    double? newTitanAttackPct,
    double? newTitanDefensePct,
    double? newTitanHpPct,
    double? infantryAttributeAttack,
    double? infantryAttributeDefense,
    double? infantryAttributeHp,
    double? archersAttributeAttack,
    double? archersAttributeDefense,
    double? archersAttributeHp,
    double? cavalryAttributeAttack,
    double? cavalryAttributeDefense,
    double? cavalryAttributeHp,
    int? hospitalWounded,
    int? hospitalCapacity,
    double? healingSpeedPct,
    int? trainingCapacity,
    int? unitsInTraining,
    double? trainingSpeedPct,
    DateTime? peaceShieldExpiresAt,
    bool clearPeaceShield = false,
    DateTime? antiSpyExpiresAt,
    bool clearAntiSpy = false,
    bool? isPrivacyEnabled,
    bool? isInitialized,
    DateTime? updatedAt,
    int? gloryCoins,
    int? inventoryRevision,
    CastleResourceInventory? resources,
    CastleSpeedupInventory? speedups,
    CastleTroopInventory? troops,
  }) {
    return PlayerProfile(
      id: id ?? this.id,
      internalPlayerId: internalPlayerId ?? this.internalPlayerId,
      playerUid: playerUid ?? this.playerUid,
      playerName: playerName ?? this.playerName,
      castleName: castleName ?? this.castleName,
      castleLine: castleLine ?? this.castleLine,
      customFields: customFields ?? this.customFields,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      kingdomName: kingdomName ?? this.kingdomName,
      coordinatorName: coordinatorName ?? this.coordinatorName,
      allianceTag: allianceTag ?? this.allianceTag,
      castleLevel: castleLevel ?? this.castleLevel,
      prestigeLevel: clearPrestigeLevel
          ? null
          : (prestigeLevel ?? this.prestigeLevel),
      princeLevel: princeLevel ?? this.princeLevel,
      gloryLevel: gloryLevel ?? this.gloryLevel,
      oldMonsterLevel: oldMonsterLevel ?? this.oldMonsterLevel,
      newMonsterLevel: newMonsterLevel ?? this.newMonsterLevel,
      combatPower: combatPower ?? this.combatPower,
      oldTitanLevel: oldTitanLevel ?? this.oldTitanLevel,
      newTitanLevel: newTitanLevel ?? this.newTitanLevel,
      glandLevel: glandLevel ?? this.glandLevel,
      starLevel: starLevel ?? this.starLevel,
      eagleLevel: eagleLevel ?? this.eagleLevel,
      eagleRank: eagleRank ?? this.eagleRank,
      cardsCount: cardsCount ?? this.cardsCount,
      cardsActivationRate: cardsActivationRate ?? this.cardsActivationRate,
      redMarchSpeed: redMarchSpeed ?? this.redMarchSpeed,
      blueMarchSpeed: blueMarchSpeed ?? this.blueMarchSpeed,
      superEnergy: superEnergy ?? this.superEnergy,
      princeSealsLevel: princeSealsLevel ?? this.princeSealsLevel,
      militarySealsLevel: militarySealsLevel ?? this.militarySealsLevel,
      sealsCount: sealsCount ?? this.sealsCount,
      heroesCount: heroesCount ?? this.heroesCount,
      maxHeroLevel: maxHeroLevel ?? this.maxHeroLevel,
      heroesCountByRank: heroesCountByRank ?? this.heroesCountByRank,
      oldTitanAttackPct: oldTitanAttackPct ?? this.oldTitanAttackPct,
      oldTitanDefensePct: oldTitanDefensePct ?? this.oldTitanDefensePct,
      newTitanAttackPct: newTitanAttackPct ?? this.newTitanAttackPct,
      newTitanDefensePct: newTitanDefensePct ?? this.newTitanDefensePct,
      newTitanHpPct: newTitanHpPct ?? this.newTitanHpPct,
      infantryAttributeAttack:
          infantryAttributeAttack ?? this.infantryAttributeAttack,
      infantryAttributeDefense:
          infantryAttributeDefense ?? this.infantryAttributeDefense,
      infantryAttributeHp: infantryAttributeHp ?? this.infantryAttributeHp,
      archersAttributeAttack:
          archersAttributeAttack ?? this.archersAttributeAttack,
      archersAttributeDefense:
          archersAttributeDefense ?? this.archersAttributeDefense,
      archersAttributeHp: archersAttributeHp ?? this.archersAttributeHp,
      cavalryAttributeAttack:
          cavalryAttributeAttack ?? this.cavalryAttributeAttack,
      cavalryAttributeDefense:
          cavalryAttributeDefense ?? this.cavalryAttributeDefense,
      cavalryAttributeHp: cavalryAttributeHp ?? this.cavalryAttributeHp,
      hospitalWounded: hospitalWounded ?? this.hospitalWounded,
      hospitalCapacity: hospitalCapacity ?? this.hospitalCapacity,
      healingSpeedPct: healingSpeedPct ?? this.healingSpeedPct,
      trainingCapacity: trainingCapacity ?? this.trainingCapacity,
      unitsInTraining: unitsInTraining ?? this.unitsInTraining,
      trainingSpeedPct: trainingSpeedPct ?? this.trainingSpeedPct,
      peaceShieldExpiresAt: clearPeaceShield
          ? null
          : (peaceShieldExpiresAt ?? this.peaceShieldExpiresAt),
      antiSpyExpiresAt: clearAntiSpy
          ? null
          : (antiSpyExpiresAt ?? this.antiSpyExpiresAt),
      isPrivacyEnabled: isPrivacyEnabled ?? this.isPrivacyEnabled,
      isInitialized: isInitialized ?? this.isInitialized,
      updatedAt: updatedAt ?? this.updatedAt,
      gloryCoins: gloryCoins ?? this.gloryCoins,
      inventoryRevision: inventoryRevision ?? this.inventoryRevision,
      resources: resources ?? this.resources,
      speedups: speedups ?? this.speedups,
      troops: troops ?? this.troops,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'internal_player_id': internalPlayerId,
    'player_uid': playerUid,
    'player_name': playerName,
    'castle_name': castleName,
    'castle_line': castleLine,
    'custom_fields': customFields,
    'kingdom_number': kingdomNumber,
    'kingdom_name': kingdomName,
    'coordinator_name': coordinatorName,
    'alliance_tag': allianceTag,
    'castle_level': castleLevel,
    'prestige_level': prestigeLevel,
    'prince_level': princeLevel,
    'glory_level': gloryLevel,
    'old_monster_level': oldMonsterLevel,
    'new_monster_level': newMonsterLevel,
    'combat_power': combatPower,
    'old_titan_level': oldTitanLevel,
    'new_titan_level': newTitanLevel,
    'gland_level': glandLevel,
    'star_level': starLevel,
    'eagle_level': eagleLevel,
    'eagle_rank': eagleRank,
    'cards_count': cardsCount,
    'cards_activation_rate': cardsActivationRate,
    'red_march_speed': redMarchSpeed,
    'blue_march_speed': blueMarchSpeed,
    'super_energy': superEnergy,
    'prince_seals_level': princeSealsLevel,
    'military_seals_level': militarySealsLevel,
    'seals_count': sealsCount,
    'heroes_count': heroesCount,
    'max_hero_level': maxHeroLevel,
    'heroes_count_by_rank': heroesCountByRank,
    'old_titan_attack_pct': oldTitanAttackPct,
    'old_titan_defense_pct': oldTitanDefensePct,
    'new_titan_attack_pct': newTitanAttackPct,
    'new_titan_defense_pct': newTitanDefensePct,
    'new_titan_hp_pct': newTitanHpPct,
    'infantry_attribute_attack': infantryAttributeAttack,
    'infantry_attribute_defense': infantryAttributeDefense,
    'infantry_attribute_hp': infantryAttributeHp,
    'archers_attribute_attack': archersAttributeAttack,
    'archers_attribute_defense': archersAttributeDefense,
    'archers_attribute_hp': archersAttributeHp,
    'cavalry_attribute_attack': cavalryAttributeAttack,
    'cavalry_attribute_defense': cavalryAttributeDefense,
    'cavalry_attribute_hp': cavalryAttributeHp,
    'hospital_wounded': hospitalWounded,
    'hospital_capacity': hospitalCapacity,
    'healing_speed_pct': healingSpeedPct,
    'training_capacity': trainingCapacity,
    'units_in_training': unitsInTraining,
    'training_speed_pct': trainingSpeedPct,
    'peace_shield_expires_at': peaceShieldExpiresAt?.toIso8601String(),
    'anti_spy_expires_at': antiSpyExpiresAt?.toIso8601String(),
    'is_privacy_enabled': isPrivacyEnabled,
    'is_initialized': isInitialized,
    'updated_at': updatedAt.toIso8601String(),
    'glory_coins': gloryCoins,
    'inventory_revision': inventoryRevision,
    'resources': resources.toMap(),
    'speedups': speedups.toMap(),
    'troops': troops.toMap(),
  };

  factory PlayerProfile.fromMap(Map<String, dynamic> map) {
    Map<String, int> parseStringIntMap(dynamic m) {
      if (m is Map) {
        return m.map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
      }
      return const {};
    }

    return PlayerProfile(
      id: map['id']?.toString() ?? 'default_profile',
      internalPlayerId: map['internal_player_id']?.toString() ??
          (map['id']?.toString() ?? 'default_profile'),
      playerUid: map['player_uid']?.toString() ?? '',
      playerName: map['player_name']?.toString() ?? 'أمير المملكة',
      castleName: map['castle_name']?.toString() ?? 'قلعة جديدة',
      castleLine: map['castle_line']?.toString() ?? '',
      customFields: map['custom_fields'] is Map
          ? Map<String, dynamic>.from(map['custom_fields'] as Map)
          : const {},
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 1205,
      kingdomName: map['kingdom_name']?.toString() ?? 'مملكة النصر',
      coordinatorName: map['coordinator_name']?.toString() ?? 'منسق عام',
      allianceTag: map['alliance_tag']?.toString() ?? '',
      castleLevel: (map['castle_level'] as num?)?.toInt() ?? 30,
      prestigeLevel: (map['prestige_level'] as num?)?.toInt(),
      princeLevel: (map['prince_level'] as num?)?.toInt() ?? 45,
      gloryLevel: (map['glory_level'] as num?)?.toInt() ?? 1,
      oldMonsterLevel: (map['old_monster_level'] as num?)?.toInt() ?? 1,
      newMonsterLevel: (map['new_monster_level'] as num?)?.toInt() ?? 1,
      combatPower: (map['combat_power'] as num?)?.toDouble() ?? 0.0,
      oldTitanLevel: (map['old_titan_level'] as num?)?.toInt() ?? 20,
      newTitanLevel: (map['new_titan_level'] as num?)?.toInt() ?? 15,
      glandLevel: (map['gland_level'] as num?)?.toInt() ?? 10,
      starLevel: (map['star_level'] as num?)?.toInt() ?? 3,
      eagleLevel: (map['eagle_level'] as num?)?.toInt() ?? 18,
      eagleRank: (map['eagle_rank'] as num?)?.toInt() ?? 4,
      cardsCount: parseStringIntMap(map['cards_count']),
      cardsActivationRate:
          (map['cards_activation_rate'] as num?)?.toDouble() ?? 0.0,
      redMarchSpeed: (map['red_march_speed'] as num?)?.toDouble() ?? 0.0,
      blueMarchSpeed: (map['blue_march_speed'] as num?)?.toDouble() ?? 0.0,
      superEnergy: (map['super_energy'] as num?)?.toDouble() ?? 0.0,
      princeSealsLevel: (map['prince_seals_level'] as num?)?.toInt() ?? 0,
      militarySealsLevel: (map['military_seals_level'] as num?)?.toInt() ?? 0,
      sealsCount: parseStringIntMap(map['seals_count']),
      heroesCount: (map['heroes_count'] as num?)?.toInt() ?? 0,
      maxHeroLevel: (map['max_hero_level'] as num?)?.toInt() ?? 0,
      heroesCountByRank: parseStringIntMap(map['heroes_count_by_rank']),
      oldTitanAttackPct:
          (map['old_titan_attack_pct'] as num?)?.toDouble() ?? 0.0,
      oldTitanDefensePct:
          (map['old_titan_defense_pct'] as num?)?.toDouble() ?? 0.0,
      newTitanAttackPct:
          (map['new_titan_attack_pct'] as num?)?.toDouble() ?? 0.0,
      newTitanDefensePct:
          (map['new_titan_defense_pct'] as num?)?.toDouble() ?? 0.0,
      newTitanHpPct: (map['new_titan_hp_pct'] as num?)?.toDouble() ?? 0.0,
      infantryAttributeAttack:
          (map['infantry_attribute_attack'] as num?)?.toDouble() ?? 0.0,
      infantryAttributeDefense:
          (map['infantry_attribute_defense'] as num?)?.toDouble() ?? 0.0,
      infantryAttributeHp:
          (map['infantry_attribute_hp'] as num?)?.toDouble() ?? 0.0,
      archersAttributeAttack:
          (map['archers_attribute_attack'] as num?)?.toDouble() ?? 0.0,
      archersAttributeDefense:
          (map['archers_attribute_defense'] as num?)?.toDouble() ?? 0.0,
      archersAttributeHp:
          (map['archers_attribute_hp'] as num?)?.toDouble() ?? 0.0,
      cavalryAttributeAttack:
          (map['cavalry_attribute_attack'] as num?)?.toDouble() ?? 0.0,
      cavalryAttributeDefense:
          (map['cavalry_attribute_defense'] as num?)?.toDouble() ?? 0.0,
      cavalryAttributeHp:
          (map['cavalry_attribute_hp'] as num?)?.toDouble() ?? 0.0,
      hospitalWounded: (map['hospital_wounded'] as num?)?.toInt() ?? 0,
      hospitalCapacity: (map['hospital_capacity'] as num?)?.toInt() ?? 0,
      healingSpeedPct: (map['healing_speed_pct'] as num?)?.toDouble() ?? 0.0,
      trainingCapacity: (map['training_capacity'] as num?)?.toInt() ?? 0,
      unitsInTraining: (map['units_in_training'] as num?)?.toInt() ?? 0,
      trainingSpeedPct: (map['training_speed_pct'] as num?)?.toDouble() ?? 0.0,
      peaceShieldExpiresAt: map['peace_shield_expires_at'] != null
          ? DateTime.tryParse(map['peace_shield_expires_at'].toString())
                ?.toUtc()
          : null,
      antiSpyExpiresAt: map['anti_spy_expires_at'] != null
          ? DateTime.tryParse(map['anti_spy_expires_at'].toString())?.toUtc()
          : null,
      isPrivacyEnabled: (map['is_privacy_enabled'] as bool?) ?? true,
      isInitialized:
          (map['is_initialized'] as bool?) ??
          ((map['player_uid']?.toString().isNotEmpty ?? false) &&
              map['player_name'] != null &&
              map['player_name'] != 'سلطان المجد'),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      gloryCoins: (map['glory_coins'] as num?)?.toInt() ?? 0,
      inventoryRevision: (map['inventory_revision'] as num?)?.toInt() ?? 0,
      resources: CastleResourceInventory.fromMap(
        map['resources'] as Map<String, dynamic>?,
      ),
      speedups: CastleSpeedupInventory.fromMap(
        map['speedups'] as Map<String, dynamic>?,
      ),
      troops: CastleTroopInventory.fromMap(
        map['troops'] as Map<String, dynamic>?,
      ),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory PlayerProfile.fromJson(String source) =>
      PlayerProfile.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
