/// فئات صناديق الموارد المعتمدة في اللعبة (بالأرقام الدقيقة)
class ResourceBoxTier {
  final int size; // قيمة الصندوق (1000, 5000, 10000, ...)
  final String label;

  const ResourceBoxTier({required this.size, required this.label});
}

const List<ResourceBoxTier> kResourceBoxTiers = [
  ResourceBoxTier(size: 1000, label: '1 ألف'),
  ResourceBoxTier(size: 5000, label: '5 آلاف'),
  ResourceBoxTier(size: 10000, label: '10 آلاف'),
  ResourceBoxTier(size: 50000, label: '50 ألف'),
  ResourceBoxTier(size: 100000, label: '100 ألف'),
  ResourceBoxTier(size: 150000, label: '150 ألف'),
  ResourceBoxTier(size: 500000, label: '500 ألف'),
  ResourceBoxTier(size: 1500000, label: '1.5 مليون'),
  ResourceBoxTier(size: 5000000, label: '5 مليون'),
  ResourceBoxTier(size: 15000000, label: '15 مليون'),
  ResourceBoxTier(size: 50000000, label: '50 مليون'),
  ResourceBoxTier(size: 100000000, label: '100 مليون'),
  ResourceBoxTier(size: 300000000, label: '300 مليون'),
];

const List<ResourceBoxTier> kFourCoreBoxTiers = [
  ResourceBoxTier(size: 150000, label: '150 ألف'),
  ResourceBoxTier(size: 500000, label: '500 ألف'),
  ResourceBoxTier(size: 1500000, label: '1.5 مليون'),
  ResourceBoxTier(size: 5000000, label: '5 ملايين'),
];

/// معاملات تحويل الصناديق إلى مكافئ القمح المعتمدة
/// القمح = 1x، الخشب = 1x، الحديد = 6x، الفضة = 24x، الفضة = 4 حديد
class ResourceConversionRates {
  static const double wheatToWheat = 1.0;
  static const double woodToWheat = 1.0;
  static const double ironToWheat = 6.0;
  static const double silverToWheat = 24.0;
  static const double silverToIron = 4.0;

  static double getFactor(String resourceKey) {
    switch (resourceKey) {
      case 'wheat':
        return wheatToWheat;
      case 'wood':
        return woodToWheat;
      case 'iron':
        return ironToWheat;
      case 'silver':
        return silverToWheat;
      default:
        return 0.0; // البلور والنيزك والترياق ليس لها صناديق تحويل معتمدة في كود اللعبة
    }
  }
}

/// مخزون صناديق الموارد المستقل لكل نوع مع فصل الآمن عن غير الآمن ونسب التوزيع 100%
class DetailedResourceBoxes {
  // نوع المورد (wheat, wood, iron, silver) -> حجم الصندوق (size) -> عدد الصناديق
  final Map<String, Map<int, int>> safeBoxes;
  final Map<String, Map<int, int>> unsafeBoxes;
  final Map<String, double> allocationPercentages;

  const DetailedResourceBoxes({
    Map<String, Map<int, int>>? boxesByType,
    Map<String, Map<int, int>>? safeBoxes,
    Map<String, Map<int, int>>? unsafeBoxes,
    this.allocationPercentages = const {},
  })  : safeBoxes = safeBoxes ?? boxesByType ?? const {},
        unsafeBoxes = unsafeBoxes ?? const {};

  /// توافق عكسي مع القارئ القديم: يجمع الآمن + غير الآمن لكل مورد وفئة
  Map<String, Map<int, int>> get boxesByType {
    final merged = <String, Map<int, int>>{};
    for (final entry in safeBoxes.entries) {
      merged[entry.key] = Map<int, int>.from(entry.value);
    }
    for (final entry in unsafeBoxes.entries) {
      final target = merged.putIfAbsent(entry.key, () => {});
      entry.value.forEach((size, count) {
        target[size] = (target[size] ?? 0) + count;
      });
    }
    return merged;
  }

  static double _sumMap(Map<String, Map<int, int>> src, String resourceKey) {
    final map = src[resourceKey];
    if (map == null || map.isEmpty) return 0.0;
    var sum = 0.0;
    map.forEach((size, count) {
      if (count > 0) sum += size * count;
    });
    return sum;
  }

  double safeTotalFor(String resourceKey) => _sumMap(safeBoxes, resourceKey);
  double unsafeTotalFor(String resourceKey) => _sumMap(unsafeBoxes, resourceKey);

  /// حساب إجمالي القيمة الفعلية للمورد من صناديقه (آمن + غير آمن)
  double totalValueFor(String resourceKey) =>
      safeTotalFor(resourceKey) + unsafeTotalFor(resourceKey);

  double get safeWheatEquivalent {
    var total = 0.0;
    for (final res in ['wheat', 'wood', 'iron', 'silver']) {
      total += safeTotalFor(res) * ResourceConversionRates.getFactor(res);
    }
    return total;
  }

  double get unsafeWheatEquivalent {
    var total = 0.0;
    for (final res in ['wheat', 'wood', 'iron', 'silver']) {
      total += unsafeTotalFor(res) * ResourceConversionRates.getFactor(res);
    }
    return total;
  }

  /// حساب إجمالي مكافئ القمح لجميع الصناديق (آمن + غير آمن)
  double get totalWheatEquivalent =>
      safeWheatEquivalent + unsafeWheatEquivalent;

  double get allocationSum =>
      (allocationPercentages['wheat'] ?? 0.0) +
      (allocationPercentages['wood'] ?? 0.0) +
      (allocationPercentages['iron'] ?? 0.0) +
      (allocationPercentages['silver'] ?? 0.0);

  bool get isAllocationValid => (allocationSum - 100.0).abs() < 0.01;

  /// الناتج الموزع لمورد معين بناءً على نسبته المئوية من إجمالي مكافئ القمح
  double allocatedAmountFor(String resourceKey) {
    final factor = ResourceConversionRates.getFactor(resourceKey);
    if (factor <= 0) return 0.0;
    final pct = allocationPercentages[resourceKey] ?? 0.0;
    return (totalWheatEquivalent * (pct / 100.0)) / factor;
  }

  static Map<String, dynamic> _encodeBoxesMap(Map<String, Map<int, int>> src) {
    final result = <String, dynamic>{};
    src.forEach((resKey, tierMap) {
      result[resKey] = tierMap.map((k, v) => MapEntry(k.toString(), v));
    });
    return result;
  }

  static Map<String, Map<int, int>> _decodeBoxesMap(dynamic raw) {
    final parsed = <String, Map<int, int>>{};
    if (raw is! Map) return parsed;
    raw.forEach((resKey, subMap) {
      if (subMap is Map) {
        final tiers = <int, int>{};
        subMap.forEach((k, v) {
          final size = int.tryParse(k.toString());
          final count = (v as num?)?.toInt() ?? 0;
          if (size != null) tiers[size] = count;
        });
        parsed[resKey.toString()] = tiers;
      }
    });
    return parsed;
  }

  Map<String, dynamic> toMap() => {
    ..._encodeBoxesMap(boxesByType),
    'safe_boxes': _encodeBoxesMap(safeBoxes),
    'unsafe_boxes': _encodeBoxesMap(unsafeBoxes),
    'allocation_percentages': allocationPercentages,
  };

  factory DetailedResourceBoxes.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DetailedResourceBoxes();
    final hasSplit =
        map.containsKey('safe_boxes') || map.containsKey('unsafe_boxes');
    final safe = hasSplit
        ? _decodeBoxesMap(map['safe_boxes'])
        : _decodeBoxesMap(map);
    final unsafe = hasSplit
        ? _decodeBoxesMap(map['unsafe_boxes'])
        : const <String, Map<int, int>>{};

    final rawPct = map['allocation_percentages'];
    final pctMap = <String, double>{
      'wheat': 25.0,
      'wood': 25.0,
      'iron': 25.0,
      'silver': 25.0,
    };
    if (rawPct is Map) {
      for (final k in ['wheat', 'wood', 'iron', 'silver']) {
        if (rawPct[k] is num) pctMap[k] = (rawPct[k] as num).toDouble();
      }
    }
    return DetailedResourceBoxes(
      safeBoxes: safe,
      unsafeBoxes: unsafe,
      allocationPercentages: pctMap,
    );
  }
}

/// فئات تسريع الوقت المعتمدة بالدقائق (9 فئات رئيسية بالإضافة لصناديق 2س)
class SpeedupTimeTier {
  final String key;
  final String label;
  final int minutes;

  const SpeedupTimeTier({
    required this.key,
    required this.label,
    required this.minutes,
  });
}

const List<SpeedupTimeTier> kSpeedupTimeTiers = [
  SpeedupTimeTier(key: 'm1', label: '1 دقيقة', minutes: 1),
  SpeedupTimeTier(key: 'm5', label: '5 دقائق', minutes: 5),
  SpeedupTimeTier(key: 'm15', label: '15 دقيقة', minutes: 15),
  SpeedupTimeTier(key: 'm30', label: '30 دقيقة', minutes: 30),
  SpeedupTimeTier(key: 'h1', label: '1 ساعة', minutes: 60),
  SpeedupTimeTier(key: 'h2', label: '2 ساعة', minutes: 120),
  SpeedupTimeTier(key: 'h8', label: '8 ساعات', minutes: 480),
  SpeedupTimeTier(key: 'h12', label: '12 ساعة', minutes: 720),
  SpeedupTimeTier(key: 'h24', label: '24 ساعة', minutes: 1440),
];

/// فئة تسريع علاج إضافية خاصة (سحاب، أسطوري، هرم، صحراء غامضة، أطلال...)
/// مستقلة بمعرّف ثابت ولا تدخل في إجمالي العلاج العادي افتراضياً.
class CustomHealingSpeedupCategory {
  final String id;
  final String name;
  final int minutesPerUnit;
  final int multiplier;
  final int count;

  const CustomHealingSpeedupCategory({
    required this.id,
    required this.name,
    required this.minutesPerUnit,
    this.multiplier = 1,
    this.count = 0,
  });

  double get totalMinutes => (minutesPerUnit * count).toDouble();
  double get totalHours => totalMinutes / 60.0;

  CustomHealingSpeedupCategory copyWith({
    String? id,
    String? name,
    int? minutesPerUnit,
    int? multiplier,
    int? count,
  }) {
    return CustomHealingSpeedupCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      minutesPerUnit: minutesPerUnit ?? this.minutesPerUnit,
      multiplier: multiplier ?? this.multiplier,
      count: count ?? this.count,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'minutes_per_unit': minutesPerUnit,
        'multiplier': multiplier,
        'count': count,
      };

  factory CustomHealingSpeedupCategory.fromMap(Map<String, dynamic> map) {
    return CustomHealingSpeedupCategory(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      minutesPerUnit: (map['minutes_per_unit'] as num?)?.toInt() ?? 60,
      multiplier: (map['multiplier'] as num?)?.toInt() ?? 1,
      count: (map['count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// تصنيف مخزون التسريعات المعتمد حسب النوع (حرة، تدريب، علاج، صناديق 2س)
class DetailedSpeedupStock {
  final Map<String, int> universal;
  final Map<String, int> training;
  final Map<String, int> healing;
  final int boxes2h;
  final int marchSpeedup25;
  final int marchSpeedup50;
  final int gloryCoins;
  final List<CustomHealingSpeedupCategory> customHealingCategories;

  const DetailedSpeedupStock({
    this.universal = const {},
    this.training = const {},
    this.healing = const {},
    this.boxes2h = 0,
    this.marchSpeedup25 = 0,
    this.marchSpeedup50 = 0,
    this.gloryCoins = 0,
    this.customHealingCategories = const [],
  });

  /// حساب الساعات لفئة معينة
  static double calculateHours(Map<String, int> pieces) {
    final tierMinutes = {
      'm1': 1,
      'm5': 5,
      'm15': 15,
      'm30': 30,
      'h1': 60,
      'h2': 120,
      'h8': 480,
      'h12': 720,
      'h24': 1440,
    };
    var totalMin = 0.0;
    pieces.forEach((k, v) {
      if (v > 0) {
        totalMin += v * (tierMinutes[k] ?? 0);
      }
    });
    return totalMin / 60.0;
  }

  double get universalHours => calculateHours(universal);
  double get trainingHours => calculateHours(training);
  /// إجمالي العلاج العادي فقط (لا يشمل الفئات الإضافية الخاصة افتراضياً)
  double get healingHours => calculateHours(healing);
  double get boxHours => boxes2h * 2.0;

  /// إجمالي ساعات فئة علاج إضافية محددة بالمعرف أو بالاسم
  double customHealingCategoryHours(String idOrName) {
    var sum = 0.0;
    for (final cat in customHealingCategories) {
      if (cat.id == idOrName || cat.name.trim() == idOrName.trim()) {
        sum += cat.totalHours;
      }
    }
    return sum;
  }

  /// إجمالي العلاج العادي شامل الفئات الإضافية المختارة صراحة فقط
  double healingHoursIncluding(Iterable<String> selectedIdsOrNames) {
    final wanted = selectedIdsOrNames.map((e) => e.trim()).toSet();
    var sum = healingHours;
    for (final cat in customHealingCategories) {
      if (wanted.contains(cat.id) || wanted.contains(cat.name.trim())) {
        sum += cat.totalHours;
      }
    }
    return sum;
  }

  /// إجمالي ساعات التسريع المتاحة للتدريب (حرة + تدريب + صناديق)
  double get totalTrainingHoursAvailable =>
      universalHours + trainingHours + boxHours;

  /// إجمالي ساعات التسريع المتاحة للعلاج العادي (حرة + علاج + صناديق)
  double get totalHealingHoursAvailable =>
      universalHours + healingHours + boxHours;

  Map<String, dynamic> toMap() => {
    'universal': universal,
    'training': training,
    'healing': healing,
    'boxes2h': boxes2h,
    'march_speedup_25': marchSpeedup25,
    'march_speedup_50': marchSpeedup50,
    'glory_coins': gloryCoins,
    if (customHealingCategories.isNotEmpty)
      'custom_healing_categories':
          customHealingCategories.map((c) => c.toMap()).toList(),
  };

  factory DetailedSpeedupStock.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DetailedSpeedupStock();
    Map<String, int> parse(dynamic m) {
      if (m is Map) {
        return m.map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
      }
      return const {};
    }

    final rawCustom = map['custom_healing_categories'];
    final customList = <CustomHealingSpeedupCategory>[];
    if (rawCustom is List) {
      for (final item in rawCustom) {
        if (item is Map) {
          customList.add(
            CustomHealingSpeedupCategory.fromMap(
              Map<String, dynamic>.from(item),
            ),
          );
        }
      }
    }

    return DetailedSpeedupStock(
      universal: parse(map['universal']),
      training: parse(map['training']),
      healing: parse(map['healing']),
      boxes2h: (map['boxes2h'] as num?)?.toInt() ?? 0,
      marchSpeedup25: (map['march_speedup_25'] as num?)?.toInt() ?? 0,
      marchSpeedup50: (map['march_speedup_50'] as num?)?.toInt() ?? 0,
      gloryCoins: (map['glory_coins'] as num?)?.toInt() ?? 0,
      customHealingCategories: customList,
    );
  }
}
