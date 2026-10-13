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

/// معاملات تحويل الصناديق إلى مكافئ القمح المعتمدة
/// القمح = 1x، الخشب = 1x، الحديد = 6x، الفضة = 24x
class ResourceConversionRates {
  static const double wheatToWheat = 1.0;
  static const double woodToWheat = 1.0;
  static const double ironToWheat = 6.0;
  static const double silverToWheat = 24.0;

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

/// مخزون صناديق الموارد المستقل لكل نوع
class DetailedResourceBoxes {
  // نوع المورد (wheat, wood, iron, silver) -> حجم الصندوق (size) -> عدد الصناديق
  final Map<String, Map<int, int>> boxesByType;

  const DetailedResourceBoxes({this.boxesByType = const {}});

  /// حساب إجمالي القيمة الفعلية للمورد من صناديقه
  double totalValueFor(String resourceKey) {
    final map = boxesByType[resourceKey];
    if (map == null || map.isEmpty) return 0.0;
    var sum = 0.0;
    map.forEach((size, count) {
      if (count > 0) sum += size * count;
    });
    return sum;
  }

  /// حساب إجمالي مكافئ القمح لجميع الصناديق
  double get totalWheatEquivalent {
    var total = 0.0;
    for (final res in ['wheat', 'wood', 'iron', 'silver']) {
      final val = totalValueFor(res);
      total += val * ResourceConversionRates.getFactor(res);
    }
    return total;
  }

  Map<String, dynamic> toMap() {
    final result = <String, dynamic>{};
    boxesByType.forEach((resKey, tierMap) {
      result[resKey] = tierMap.map((k, v) => MapEntry(k.toString(), v));
    });
    return result;
  }

  factory DetailedResourceBoxes.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DetailedResourceBoxes();
    final parsed = <String, Map<int, int>>{};
    map.forEach((resKey, subMap) {
      if (subMap is Map) {
        final tiers = <int, int>{};
        subMap.forEach((k, v) {
          final size = int.tryParse(k.toString());
          final count = (v as num?)?.toInt() ?? 0;
          if (size != null) {
            tiers[size] = count;
          }
        });
        parsed[resKey] = tiers;
      }
    });
    return DetailedResourceBoxes(boxesByType: parsed);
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

/// تصنيف مخزون التسريعات المعتمد حسب النوع (حرة، تدريب، علاج، صناديق 2س)
class DetailedSpeedupStock {
  final Map<String, int> universal;
  final Map<String, int> training;
  final Map<String, int> healing;
  final int boxes2h;

  const DetailedSpeedupStock({
    this.universal = const {},
    this.training = const {},
    this.healing = const {},
    this.boxes2h = 0,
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
  double get healingHours => calculateHours(healing);
  double get boxHours => boxes2h * 2.0;

  /// إجمالي ساعات التسريع المتاحة للتدريب (حرة + تدريب + صناديق)
  double get totalTrainingHoursAvailable =>
      universalHours + trainingHours + boxHours;

  /// إجمالي ساعات التسريع المتاحة للعلاج (حرة + علاج + صناديق)
  double get totalHealingHoursAvailable =>
      universalHours + healingHours + boxHours;

  Map<String, dynamic> toMap() => {
    'universal': universal,
    'training': training,
    'healing': healing,
    'boxes2h': boxes2h,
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

    return DetailedSpeedupStock(
      universal: parse(map['universal']),
      training: parse(map['training']),
      healing: parse(map['healing']),
      boxes2h: (map['boxes2h'] as num?)?.toInt() ?? 0,
    );
  }
}
