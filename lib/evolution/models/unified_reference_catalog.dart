import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import 'hero_catalog_models.dart';

enum ReferenceDomainType { weapon, superSkillCard, powerSource, custom }

/// مسارات تطوير الأسلحة المعتمدة (8.6)
enum WeaponUpgradePath {
  assembly('assembly', 'التجميع'),
  strengthening('strengthening', 'التقوية'),
  refining('refining', 'التنقية'),
  sacrifice('sacrifice', 'التضحية');

  final String key;
  final String labelArabic;
  const WeaponUpgradePath(this.key, this.labelArabic);
}

/// عنصر في كتالوج المعلومات المرجعية الموحد (الأسلحة، بطاقات المهارة الخارقة، مصادر القوة)
class UnifiedReferenceItem {
  final String itemId;
  final ReferenceDomainType domainType;
  String get domainLabel => switch (domainType) {
    ReferenceDomainType.weapon => 'الأسلحة',
    ReferenceDomainType.superSkillCard => 'بطاقات المهارة الخارقة',
    ReferenceDomainType.powerSource => 'مصادر القوة',
    ReferenceDomainType.custom => categoryLabel ?? 'أخرى',
  };
  final String nameArabic;
  final HeroRank? rank; // للبطاقات: SSS, SS, S, A, B فقط
  final String? categoryLabel;
  final String? imageUrl;
  final int? maxLevel;
  final int? maxStars;
  final List<WeaponUpgradePath> weaponPaths;
  final Map<String, dynamic> metadata;
  final HeroPublishStatus status;
  final int versionNumber;
  final DateTime updatedAtUtc;

  const UnifiedReferenceItem({
    required this.itemId,
    required this.domainType,
    required this.nameArabic,
    this.rank,
    this.categoryLabel,
    this.imageUrl,
    this.maxLevel,
    this.maxStars,
    this.weaponPaths = const [],
    this.metadata = const {},
    this.status = HeroPublishStatus.draft,
    this.versionNumber = 1,
    required this.updatedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'item_id': itemId,
    'domain_type': domainType.name,
    'name_arabic': nameArabic,
    'rank': rank?.label,
    'category_label': categoryLabel,
    'image_url': imageUrl,
    'max_level': maxLevel,
    'max_stars': maxStars,
    'weapon_paths': weaponPaths.map((p) => p.key).toList(),
    'metadata': metadata,
    'status': status.name,
    'version_number': versionNumber,
    'updated_at_utc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory UnifiedReferenceItem.fromMap(Map<String, dynamic> map) =>
      UnifiedReferenceItem(
        itemId: map['item_id']?.toString() ?? '',
        domainType: ReferenceDomainType.values.firstWhere(
          (e) => e.name == map['domain_type'],
          orElse: () => ReferenceDomainType.weapon,
        ),
        nameArabic: map['name_arabic']?.toString() ?? '',
        rank: map['rank'] != null
            ? HeroRank.fromLabel(map['rank'].toString())
            : null,
        categoryLabel: map['category_label']?.toString(),
        imageUrl: map['image_url']?.toString(),
        maxLevel: (map['max_level'] as num?)?.toInt(),
        maxStars: (map['max_stars'] as num?)?.toInt(),
        weaponPaths: (map['weapon_paths'] as List? ?? const [])
            .map(
              (k) => WeaponUpgradePath.values.firstWhere(
                (p) => p.key == k.toString(),
                orElse: () => WeaponUpgradePath.assembly,
              ),
            )
            .toList(),
        metadata: Map<String, dynamic>.from(
          map['metadata'] as Map? ?? const {},
        ),
        status: HeroPublishStatus.values.firstWhere(
          (e) => e.name == map['status'],
          orElse: () => HeroPublishStatus.draft,
        ),
        versionNumber: (map['version_number'] as num?)?.toInt() ?? 1,
        updatedAtUtc:
            DateTime.tryParse(map['updated_at_utc']?.toString() ?? '')
                ?.toUtc() ??
            DateTime.now().toUtc(),
      );
}

/// ملكية اللاعب المستقلة (Null != False، ولا تكرر رصيد الحقيبة)
class PlayerReferenceOwnership {
  final String itemId;
  final bool? isOwned; // null = مجهول، false = غير مملوك مؤكد، true = مملوك
  final int? currentLevel;
  final int? currentStars;
  final DateTime updatedAtUtc;

  const PlayerReferenceOwnership({
    required this.itemId,
    this.isOwned,
    this.currentLevel,
    this.currentStars,
    required this.updatedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'item_id': itemId,
    'is_owned': isOwned,
    'current_level': currentLevel,
    'current_stars': currentStars,
    'updated_at_utc': updatedAtUtc.toUtc().toIso8601String(),
  };

  factory PlayerReferenceOwnership.fromMap(Map<String, dynamic> map) =>
      PlayerReferenceOwnership(
        itemId: map['item_id']?.toString() ?? '',
        isOwned: map['is_owned'] as bool?,
        currentLevel: (map['current_level'] as num?)?.toInt(),
        currentStars: (map['current_stars'] as num?)?.toInt(),
        updatedAtUtc:
            DateTime.tryParse(map['updated_at_utc']?.toString() ?? '')
                ?.toUtc() ??
            DateTime.now().toUtc(),
      );
}

/// حساب مصادر قوة القتال الاختيارية مع استقلالية الإجمالي (D-3B-05)
class CombatPowerBreakdownResult {
  final double totalCombatPower;
  final Map<String, double?> enteredSources;
  final double knownSourcesSum;
  final double unclassifiedDifference;

  const CombatPowerBreakdownResult({
    required this.totalCombatPower,
    required this.enteredSources,
    required this.knownSourcesSum,
    required this.unclassifiedDifference,
  });

  static CombatPowerBreakdownResult compute({
    required double totalCombatPower,
    required Map<String, double?> enteredSources,
  }) {
    var sum = 0.0;
    enteredSources.forEach((_, v) {
      if (v != null) sum += v;
    });
    return CombatPowerBreakdownResult(
      totalCombatPower: totalCombatPower,
      enteredSources: enteredSources,
      knownSourcesSum: sum,
      unclassifiedDifference: totalCombatPower - sum,
    );
  }
}

/// مستودع الكتالوج المرجعي الموحد (الأسلحة + بطاقات المهارة الخارقة + مصادر القوة)
class UnifiedReferenceCatalogRepository {
  UnifiedReferenceCatalogRepository._();
  static final UnifiedReferenceCatalogRepository instance =
      UnifiedReferenceCatalogRepository._();

  static const String _catalogKey = 'intiqam_unified_ref_catalog_v1';

  Future<List<UnifiedReferenceItem>> getItems({
    ReferenceDomainType? domainType,
    bool publishedOnly = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_catalogKey);
    if (raw == null || raw.isEmpty) return [];
    final all = (jsonDecode(raw) as List)
        .map(
          (e) =>
              UnifiedReferenceItem.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();

    return all.where((item) {
      if (domainType != null && item.domainType != domainType) return false;
      if (publishedOnly && item.status != HeroPublishStatus.published) {
        return false;
      }
      return true;
    }).toList();
  }

  /// التحقق مما إذا كان هناك محتوى منشور صالح لفتح التبويب للاعب تلقائياً (D-3B-06)
  Future<bool> hasPublishedContent(ReferenceDomainType domainType) async {
    final items = await getItems(domainType: domainType, publishedOnly: true);
    return items.isNotEmpty;
  }

  Future<void> saveItem(UnifiedReferenceItem item) async {
    final all = await getItems(publishedOnly: false);
    final idx = all.indexWhere((i) => i.itemId == item.itemId);
    if (idx >= 0) {
      final prefs = await SharedPreferences.getInstance();
      final archiveKey = '_ref_versions_${item.itemId}';
      await prefs.setStringList(archiveKey, [
        ...prefs.getStringList(archiveKey) ?? [],
        jsonEncode(all[idx].toMap()),
      ]);
      all[idx] = item;
    } else {
      all.add(item);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _catalogKey,
      jsonEncode(all.map((e) => e.toMap()).toList()),
    );
  }

  Future<Map<String, PlayerReferenceOwnership>> getPlayerOwnerships() async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      'player_ref_ownership_v1',
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map(
      (k, v) => MapEntry(
        k,
        PlayerReferenceOwnership.fromMap(Map<String, dynamic>.from(v as Map)),
      ),
    );
  }

  Future<void> savePlayerOwnership(PlayerReferenceOwnership ownership) async {
    final current = await getPlayerOwnerships();
    current[ownership.itemId] = ownership;
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey(
      'player_ref_ownership_v1',
    );
    await prefs.setString(
      key,
      jsonEncode(current.map((k, v) => MapEntry(k, v.toMap()))),
    );
  }
}
