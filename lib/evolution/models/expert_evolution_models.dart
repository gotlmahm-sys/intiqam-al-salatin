/// نماذج جداول الخبراء والمشاهير، وربط المخزون بتكاليف التطوير، ونظام البارك والنسب.
/// - لا تتضمن أي أسماء خبراء أو تكاليف افتراضية غير معتمدة؛ تُضاف وتُنشر عبر إدارة المحتوى.
class ExpertEvolutionTableRef {
  final String tableId;
  final String title;
  final String category; // titan | heroes | castle | bark
  final int tableVersion;
  final bool isAuthoredByExpert; // من إعداد الخبير أم منسوب إليه
  final String? authorName; // اسم صاحب الجدول أو الخبير
  final String? sourceLabel; // مصدر الجدول
  final String? description;
  final DateTime? createdAtUtc;
  final DateTime? updatedAtUtc;

  const ExpertEvolutionTableRef({
    required this.tableId,
    required this.title,
    required this.category,
    required this.tableVersion,
    this.isAuthoredByExpert = true,
    this.authorName,
    this.sourceLabel,
    this.description,
    this.createdAtUtc,
    this.updatedAtUtc,
  });
}

/// شرط ربط اختياري صريح بين مادة في جدول التطوير وحقل في بيانات اللاعب
/// - يمنع الربط التلقائي بناءً على تشابه الأسماء فقط.
/// - لا يعدّل ملف اللاعب تلقائياً؛ يُستخدم للقراءة الاختيارية الموثقة فقط.
class EvolutionPlayerBindingSpec {
  final String materialKey;
  final String playerCategoryKey;
  final String playerFieldKey;
  final bool isEnabled;
  final bool requireExplicitMapping;

  const EvolutionPlayerBindingSpec({
    required this.materialKey,
    required this.playerCategoryKey,
    required this.playerFieldKey,
    this.isEnabled = false,
    this.requireExplicitMapping = true,
  });

  bool get isValidExplicitBinding =>
      isEnabled &&
      requireExplicitMapping &&
      materialKey.trim().isNotEmpty &&
      playerCategoryKey.trim().isNotEmpty &&
      playerFieldKey.trim().isNotEmpty;
}

class ExpertProfile {
  final String id;
  final String name;
  final String pageBio;
  final List<ExpertEvolutionTableRef> publishedTables;

  const ExpertProfile({
    required this.id,
    required this.name,
    this.pageBio = '',
    this.publishedTables = const [],
  });
}

/// متطلب مادة تطوير عند مستوى معين أو في كل مستوى
class DevelopmentLevelCostSpec {
  final int level;
  final Map<String, int> requiredMaterials; // مثل: ember_of_flame, blue_ash, flame_essence

  const DevelopmentLevelCostSpec({
    required this.level,
    required this.requiredMaterials,
  });
}

/// نتيجة حساب المستوى الممكن الوصول إليه من المخزون (مع حفظ رقم إصدار الجدول ومصدر القيم)
class EvolutionInventoryReachabilityResult {
  final int tableVersion;
  final String valueSource; // manual_input | player_inventory_bound
  final int startLevel;
  final int reachableLevel;
  final int targetLevel;
  final Map<String, int> consumedMaterials;
  final Map<String, int> remainingMaterials;
  final Map<String, int> missingForNextLevel;

  const EvolutionInventoryReachabilityResult({
    required this.tableVersion,
    this.valueSource = 'manual_input',
    required this.startLevel,
    required this.reachableLevel,
    required this.targetLevel,
    required this.consumedMaterials,
    required this.remainingMaterials,
    required this.missingForNextLevel,
  });
}

/// محرك حساب الوصول في جداول التطوير (المارد القديم/الجديد/البارك) بناءً على جدول منشور وإصداره
class EvolutionInventoryReachabilityEngine {
  static EvolutionInventoryReachabilityResult calculateReachable({
    required int tableVersion,
    String valueSource = 'manual_input',
    required int currentLevel,
    required int targetLevel,
    required List<DevelopmentLevelCostSpec> publishedLevelSpecs,
    required Map<String, int> playerInventory,
    double discountPercent = 0.0,
  }) {
    final safeDiscount = discountPercent.clamp(0.0, 99.0);
    final factor = (100.0 - safeDiscount) / 100.0;
    final remaining = Map<String, int>.from(playerInventory);
    final consumed = <String, int>{};
    final missing = <String, int>{};

    var reached = currentLevel;
    final sortedSpecs = List<DevelopmentLevelCostSpec>.from(publishedLevelSpecs)
      ..sort((a, b) => a.level.compareTo(b.level));

    for (final spec in sortedSpecs) {
      if (spec.level <= currentLevel || spec.level > targetLevel) continue;
      if (spec.level != reached + 1) break;

      var canAfford = true;
      final needed = <String, int>{};
      for (final entry in spec.requiredMaterials.entries) {
        final cost = (entry.value * factor).floor();
        needed[entry.key] = cost;
        final avail = remaining[entry.key] ?? 0;
        if (avail < cost) {
          canAfford = false;
          missing[entry.key] = cost - avail;
        }
      }
      if (!canAfford) break;

      for (final entry in needed.entries) {
        remaining[entry.key] = (remaining[entry.key] ?? 0) - entry.value;
        consumed[entry.key] = (consumed[entry.key] ?? 0) + entry.value;
      }
      reached = spec.level;
    }

    return EvolutionInventoryReachabilityResult(
      tableVersion: tableVersion,
      valueSource: valueSource,
      startLevel: currentLevel,
      reachableLevel: reached,
      targetLevel: targetLevel,
      consumedMaterials: consumed,
      remainingMaterials: remaining,
      missingForNextLevel: missing,
    );
  }
}
