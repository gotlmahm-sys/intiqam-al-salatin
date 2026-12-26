import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/internal_smart_search_service.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../models/hero_catalog_models.dart';

/// مستودع مكتبة الأبطال المرجعية وملكية اللاعب المنفصلة
class HeroCatalogRepository {
  HeroCatalogRepository._();
  static final HeroCatalogRepository instance = HeroCatalogRepository._();

  static const String _catalogKey = 'intiqam_global_hero_catalog_v1';

  /// المثال الجزئي الوحيد المؤكد من صاحب المشروع (لا تُخترع ألوان أو مراحل أخرى)
  static final List<HeroCatalogEntry> _confirmedSeed = [
    HeroCatalogEntry(
      heroId: 'hero_al_ghadanfar',
      nameArabic: 'الغضنفر',
      category: HeroTroopCategory.infantry,
      rank: null, // غير محددة في المثال الجزئي -> تبقى فارغة دون اختراع
      status: HeroPublishStatus.published,
      isPartialData: true,
      generalInfo: 'بطل مشاة — بيانات جزئية مؤكدة بانتظار استكمال بقية المراحل.',
      stages: const [
        HeroStageDefinition(
          stageNumber: 1,
          stageTitleArabic: 'المرحلة الأولى',
          attributes: [
            HeroStageAttribute(
              id: 'ghadanfar_s1_recruit',
              attributeName: 'سرعة تجنيد المشاة',
              displayOrder: 1,
              values: [
                HeroStageValueItem(valueText: '2', unit: '%'),
                HeroStageValueItem(valueText: '4', unit: '%'),
                HeroStageValueItem(valueText: '8', unit: '%'),
                HeroStageValueItem(valueText: '14', unit: '%'),
                HeroStageValueItem(
                  valueText: '24',
                  unit: '%',
                  colorHex: '#EA580C', // برتقالي مؤكد
                ),
              ],
            ),
          ],
        ),
        HeroStageDefinition(stageNumber: 2, stageTitleArabic: 'المرحلة الثانية'),
        HeroStageDefinition(stageNumber: 3, stageTitleArabic: 'المرحلة الثالثة'),
        HeroStageDefinition(stageNumber: 4, stageTitleArabic: 'المرحلة الرابعة'),
      ],
      updatedAtUtc: DateTime.utc(2026, 12, 26),
    ),
  ];

  Future<List<HeroCatalogEntry>> getCatalog({
    bool publishedOnly = true,
    String? searchQuery,
    HeroTroopCategory? categoryFilter,
    HeroRank? rankFilter,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_catalogKey);
    List<HeroCatalogEntry> all;
    if (raw == null || raw.isEmpty) {
      all = List<HeroCatalogEntry>.from(_confirmedSeed);
    } else {
      all = (jsonDecode(raw) as List)
          .map((e) => HeroCatalogEntry.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }

    var filtered = all.where((h) {
      if (publishedOnly && h.status != HeroPublishStatus.published) {
        return false;
      }
      if (categoryFilter != null && h.category != categoryFilter) {
        return false;
      }
      if (rankFilter != null && h.rank != rankFilter) {
        return false;
      }
      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = InternalSmartSearchService.normalizeArabic(searchQuery);
        final name = InternalSmartSearchService.normalizeArabic(h.nameArabic);
        if (!name.contains(q)) return false;
      }
      return true;
    }).toList();

    // ترتيب ثابت: المشاة -> الرماة -> الفرسان -> أخرى، ثم الرتبة تنازلياً ثم الاسم
    filtered.sort((a, b) {
      final catCmp = a.category.sortOrder.compareTo(b.category.sortOrder);
      if (catCmp != 0) return catCmp;
      final ra = a.rank?.weight ?? 0;
      final rb = b.rank?.weight ?? 0;
      if (ra != rb) return rb.compareTo(ra);
      return a.nameArabic.compareTo(b.nameArabic);
    });

    return filtered;
  }

  /// حفظ أو تحديث بطل (لـ Owner فقط — مع الحفاظ على معرف ثابت وعدم التكرار)
  Future<void> saveHero(HeroCatalogEntry entry) async {
    final all = await getCatalog(publishedOnly: false);
    final idx = all.indexWhere((h) => h.heroId == entry.heroId);
    if (idx >= 0) {
      all[idx] = entry;
    } else {
      all.add(entry);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _catalogKey,
      jsonEncode(all.map((e) => e.toMap()).toList()),
    );
  }

  /// قراءة ملكية اللاعب لأبطاله (منفصلة عن المكتبة المرجعية ومعزولة بالمستخدم)
  Future<Map<String, PlayerHeroOwnership>> getPlayerOwnerships() async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey('player_hero_ownership_v1');
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map(
      (k, v) => MapEntry(
        k,
        PlayerHeroOwnership.fromMap(Map<String, dynamic>.from(v as Map)),
      ),
    );
  }

  Future<void> savePlayerOwnership(PlayerHeroOwnership ownership) async {
    final current = await getPlayerOwnerships();
    current[ownership.heroId] = ownership;
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildKingdomKey('player_hero_ownership_v1');
    await prefs.setString(
      key,
      jsonEncode(current.map((k, v) => MapEntry(k, v.toMap()))),
    );
  }
}
