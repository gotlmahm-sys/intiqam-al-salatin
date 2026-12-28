import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../evolution/services/hero_catalog_repository.dart';
import '../../evolution/models/unified_reference_catalog.dart';

import '../../evolution/services/evolution_table_repository.dart';
import '../../evolution/services/owner_dynamic_tables_service.dart';
import '../../profile/services/dynamic_inventory_repository.dart';
import '../../rbac/models/rbac_models.dart';

enum SmartSearchDestinationType {
  navigationTab,
  profileSection,
  calculator,
  evolutionTable,
  utilityScreen,
  rolePortal,
}

/// عنصر بحث داخلي قابل للتوسيع يربط الاستعلام بوجهة حقيقية داخل التطبيق
class SmartSearchItem {
  final String id;
  final String title;
  final String category;
  final List<String> keywords;
  final SmartSearchDestinationType destinationType;
  final int? tabIndex;
  final String? targetKey;
  final IconData icon;
  final Set<AppRole> allowedRoles;

  const SmartSearchItem({
    required this.id,
    required this.title,
    required this.category,
    required this.keywords,
    required this.destinationType,
    this.tabIndex,
    this.targetKey,
    this.icon = Icons.search,
    this.allowedRoles = const {},
  });

  String get displayPath => '$category > $title';
}

/// محرك البحث الذكي الداخلي (يعمل محلياً 100% مع تطبيع النص العربي وبحث تقريبي واحترام الصلاحيات)
class InternalSmartSearchService {
  InternalSmartSearchService._();

  static final InternalSmartSearchService instance =
      InternalSmartSearchService._();

  static const List<SmartSearchItem> _coreItems = [
    // أقسام بيانات اللاعب
    SmartSearchItem(
      id: 'sec_castle',
      title: 'بيانات القلعة والهوية',
      category: 'بيانات اللاعب',
      keywords: [
        'قلعة',
        'اسم اللاعب',
        'uid',
        'مملكة',
        'تحالف',
        'هيبة',
        'مجد',
        'أمير',
        'قوة',
      ],
      destinationType: SmartSearchDestinationType.profileSection,
      tabIndex: 3,
      targetKey: 'castle',
      icon: Icons.castle_outlined,
    ),
    SmartSearchItem(
      id: 'sec_resources',
      title: 'الموارد والصناديق',
      category: 'بيانات اللاعب',
      keywords: [
        'موارد',
        'قمح',
        'خشب',
        'حديد',
        'فضة',
        'نيزك',
        'ترياق',
        'بلور',
        'صناديق',
        'حقيبة',
      ],
      destinationType: SmartSearchDestinationType.profileSection,
      tabIndex: 3,
      targetKey: 'resources',
      icon: Icons.inventory_2_outlined,
    ),
    SmartSearchItem(
      id: 'sec_speedups',
      title: 'التسريعات',
      category: 'بيانات اللاعب',
      keywords: [
        'تسريعات',
        'تسريع',
        'حرة',
        'تدريب',
        'علاج',
        'ساعتين',
        'صناديق ساعتين',
      ],
      destinationType: SmartSearchDestinationType.profileSection,
      tabIndex: 3,
      targetKey: 'speedups',
      icon: Icons.speed_outlined,
    ),
    SmartSearchItem(
      id: 'sec_army',
      title: 'الجيش والتدريع',
      category: 'بيانات اللاعب',
      keywords: [
        'جيش',
        'مشاة',
        'رماة',
        'فرسان',
        'عربات',
        'مدرع',
        'خارق',
        'مذهب',
        'تدريع',
      ],
      destinationType: SmartSearchDestinationType.profileSection,
      tabIndex: 3,
      targetKey: 'army',
      icon: Icons.shield_outlined,
    ),
    SmartSearchItem(
      id: 'sec_inventory',
      title: 'الحقيبة والعناصر الإضافية',
      category: 'بيانات اللاعب',
      keywords: [
        'حقيبة',
        'أبطال',
        'مارد',
        'حيوانات',
        'أسلحة',
        'أختام',
        'بطاقات',
        'عملات',
        'جوهر',
      ],
      destinationType: SmartSearchDestinationType.profileSection,
      tabIndex: 3,
      targetKey: 'inventory',
      icon: Icons.backpack_outlined,
    ),

    // الحاسبات والتطوير
    SmartSearchItem(
      id: 'rate_training',
      title: 'معدلات التدريب',
      category: 'المعدلات',
      keywords: [
        'معدلات التدريب',
        'معدل التدريب',
        'تدريب',
        'قوالب التدريب',
      ],
      destinationType: SmartSearchDestinationType.calculator,
      tabIndex: 1,
      targetKey: 'training_rates',
      icon: Icons.tune_outlined,
    ),
    SmartSearchItem(
      id: 'calc_training',
      title: 'حاسبة التدريب',
      category: 'الحاسبات',
      keywords: [
        'حاسبة التدريب',
        'تدريب',
        'جنود',
        'قوة مكتسبة',
      ],
      destinationType: SmartSearchDestinationType.calculator,
      tabIndex: 1,
      targetKey: 'training',
      icon: Icons.groups_outlined,
    ),
    SmartSearchItem(
      id: 'rate_healing',
      title: 'معدلات العلاج',
      category: 'المعدلات',
      keywords: [
        'معدلات العلاج',
        'معدل العلاج',
        'علاج',
        'قوالب العلاج',
      ],
      destinationType: SmartSearchDestinationType.calculator,
      tabIndex: 1,
      targetKey: 'healing_rates',
      icon: Icons.medical_information_outlined,
    ),
    SmartSearchItem(
      id: 'calc_healing',
      title: 'حاسبة العلاج',
      category: 'الحاسبات',
      keywords: [
        'حاسبة العلاج',
        'علاج',
        'مصابين',
        'عملات العلاج',
      ],
      destinationType: SmartSearchDestinationType.calculator,
      tabIndex: 1,
      targetKey: 'healing',
      icon: Icons.local_hospital_outlined,
    ),
    SmartSearchItem(
      id: 'calc_march',
      title: 'حاسبة تسريعات المسيرة',
      category: 'الحاسبات',
      keywords: ['مسيرة', 'تسريع مسيرة', '50%', '25%', 'حساب عكسي'],
      destinationType: SmartSearchDestinationType.calculator,
      tabIndex: 1,
      targetKey: 'march',
      icon: Icons.directions_run_outlined,
    ),
    SmartSearchItem(
      id: 'calc_evolution',
      title: 'تطوير المباني والقلعة',
      category: 'التطوير',
      keywords: [
        'تطوير',
        'مباني',
        'قلعة',
        'مارد',
        'تيتان',
        'مشاهير',
        'جداول التطوير',
      ],
      destinationType: SmartSearchDestinationType.calculator,
      tabIndex: 1,
      targetKey: 'evolution',
      icon: Icons.account_balance_outlined,
    ),
    SmartSearchItem(
      id: 'ref_weapons_cards',
      title: 'الأسلحة وبطاقات المهارة',
      category: 'معلومات التطوير',
      keywords: ['أسلحة', 'سلاح', 'بطاقات', 'تجميع', 'تقوية', 'تنقية', 'تضحية'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'ref_catalog',
      icon: Icons.style_outlined,
    ),
    SmartSearchItem(
      id: 'ref_hero_library',
      title: 'مكتبة الأبطال المرجعية',
      category: 'معلومات التطوير',
      keywords: [
        'أبطال',
        'بطل',
        'الغضنفر',
        'مكتبة الأبطال',
        'مشاة',
        'رماة',
        'فرسان',
        'SSS',
      ],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'heroes',
      icon: Icons.military_tech_outlined,
    ),

    // الحروب
    SmartSearchItem(
      id: 'tab_wars',
      title: 'الحروب والعمليات',
      category: 'الحروب',
      keywords: ['حرب', 'حروب', 'لقطة', 'فترة', 'خاصيات', 'سوبر', 'خصم'],
      destinationType: SmartSearchDestinationType.navigationTab,
      tabIndex: 0,
      icon: Icons.military_tech_outlined,
    ),

    // الإعدادات والأدوات
    SmartSearchItem(
      id: 'util_personal_progress',
      title: 'التطور الشخصي وسجل التغييرات',
      category: 'بيانات اللاعب',
      keywords: ['تطور شخصي', 'سجل التغييرات', 'تاريخ', 'زيادات', 'انخفاضات'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'personal_progress',
      icon: Icons.timeline,
    ),
    SmartSearchItem(
      id: 'util_leaderboard',
      title: 'الترتيب الموحد',
      category: 'الترتيب والإحصائيات',
      keywords: ['ترتيب', 'منافسة', 'توب', 'تصنيف', 'قوة', 'موارد'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'leaderboard',
      icon: Icons.leaderboard_outlined,
    ),
    SmartSearchItem(
      id: 'portal_kingdom_stats',
      title: 'جدول المملكة والإحصائيات',
      category: 'إدارة المملكة',
      keywords: ['جدول المملكة', 'إحصائيات', 'مجموعات', 'قوالب'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'kingdom_stats',
      icon: Icons.table_view_outlined,
      allowedRoles: {
        AppRole.coordinator,
        AppRole.kingdomOwner,
        AppRole.assistantCoordinator,
      },
    ),
    SmartSearchItem(
      id: 'util_permissions',
      title: 'مركز الصلاحيات ومشاركة البيانات',
      category: 'الإعدادات والأمان',
      keywords: ['صلاحيات', 'مشاركة', 'خصوصية', 'موافقات'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'permissions',
      icon: Icons.verified_user_outlined,
    ),
    SmartSearchItem(
      id: 'util_backup',
      title: 'النسخ الاحتياطي والاستعادة',
      category: 'الإعدادات والأمان',
      keywords: ['نسخ احتياطي', 'استعادة', 'تصدير', 'استيراد'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'backup',
      icon: Icons.backup_outlined,
    ),
    SmartSearchItem(
      id: 'util_notifications',
      title: 'مركز الإشعارات',
      category: 'الإشعارات',
      keywords: ['إشعارات', 'تنبيهات', 'طلبات'],
      destinationType: SmartSearchDestinationType.utilityScreen,
      targetKey: 'notifications',
      icon: Icons.notifications_none_outlined,
    ),
    SmartSearchItem(
      id: 'tab_settings',
      title: 'الإعدادات العامة',
      category: 'الإعدادات',
      keywords: ['إعدادات', 'وضع داكن', 'وضع فاتح', 'لغة', 'خروج'],
      destinationType: SmartSearchDestinationType.navigationTab,
      tabIndex: 4,
      icon: Icons.settings_outlined,
    ),

    // البوابات الإدارية (مقيدة بالصلاحيات)
    SmartSearchItem(
      id: 'portal_coordinator',
      title: 'مساحة عمل المنسق',
      category: 'الإدارة',
      keywords: ['منسق', 'جيوش المملكة', 'دروع', 'خصم', 'طلبات', 'جدول'],
      destinationType: SmartSearchDestinationType.rolePortal,
      targetKey: 'coordinator',
      icon: Icons.dashboard_outlined,
      allowedRoles: {AppRole.coordinator, AppRole.kingdomOwner},
    ),
    SmartSearchItem(
      id: 'portal_kingdom_owner',
      title: 'لوحة قائد المملكة',
      category: 'الإدارة',
      keywords: ['قائد المملكة', 'أعضاء', 'حدود', 'منسقين'],
      destinationType: SmartSearchDestinationType.rolePortal,
      targetKey: 'kingdom_owner',
      icon: Icons.castle_outlined,
      allowedRoles: {AppRole.kingdomOwner},
    ),
    SmartSearchItem(
      id: 'portal_assistant',
      title: 'مصفوفة مساعد المنسق',
      category: 'الإدارة',
      keywords: ['مساعد', 'مساعد المنسق', 'مصفوفة'],
      destinationType: SmartSearchDestinationType.rolePortal,
      targetKey: 'assistant',
      icon: Icons.fact_check_outlined,
      allowedRoles: {AppRole.assistantCoordinator},
    ),
    SmartSearchItem(
      id: 'portal_owner',
      title: 'لوحة قيادة مالك النظام',
      category: 'الإدارة',
      keywords: ['مالك', 'owner', 'تراخيص', 'تدقيق', 'جداول'],
      destinationType: SmartSearchDestinationType.rolePortal,
      targetKey: 'owner',
      icon: Icons.admin_panel_settings_outlined,
      allowedRoles: {AppRole.owner},
    ),
  ];

  /// تطبيع النص العربي لتسهيل البحث التقريبي
  static String normalizeArabic(String input) {
    var s = input.trim().toLowerCase();
    // إزالة التشكيل والتطويل
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
    // توحيد الألف والهمزات والتاء المربوطة والياء
    s = s
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    return s;
  }

  /// تحميل جداول التطوير المنشورة كعناصر بحث ديناميكية
  Future<List<SmartSearchItem>> loadDynamicEvolutionItems() async {
    try {
      final heroes = await HeroCatalogRepository.instance.getCatalog();
      final references = await UnifiedReferenceCatalogRepository.instance
          .getItems();
      final tables = await LocalEvolutionTableRepository().getPublishedTables();
      final invItems = await DynamicInventoryRepository().getPublishedItems();
      await OwnerDynamicTablesService.instance.ensureLoaded(forceReload: true);
      final ownerTables = OwnerDynamicTablesService.instance.publishedTables;
      return [
        for (final ot in ownerTables)
          SmartSearchItem(
            id: 'owner_pub_${ot.id}',
            title: ot.name,
            category: ot.category,
            keywords: [
              ot.name,
              ot.description,
              ot.tableType.labelArabic,
              ot.ownerOrExpertName,
              'جدول',
            ],
            destinationType: SmartSearchDestinationType.utilityScreen,
            targetKey: 'owner_pub_tbl',
            icon: Icons.table_view_outlined,
          ),
        for (final inv in invItems)
          SmartSearchItem(
            id: 'dyn_inv_${inv.itemKey}',
            title: inv.titleArabic,
            category: 'الحقيبة الديناميكية',
            keywords: [inv.titleArabic, inv.groupArabic, inv.unitArabic, 'حقيبة'],
            destinationType: SmartSearchDestinationType.profileSection,
            tabIndex: 3,
            targetKey: 'directory',
            icon: Icons.inventory_2_outlined,
          ),
        for (final h in heroes)
          SmartSearchItem(
            id: 'hero_${h.heroId}',
            title: h.nameArabic,
            category: 'الأبطال',
            keywords: [h.category.labelArabic],
            destinationType: SmartSearchDestinationType.utilityScreen,
            targetKey: 'hero_detail',
          ),
        for (final r in references)
          SmartSearchItem(
            id: 'ref_${r.itemId}',
            title: r.nameArabic,
            category: r.domainLabel,
            keywords: r.metadata.values.map((v) => v.toString()).toList(),
            destinationType: SmartSearchDestinationType.utilityScreen,
            targetKey: 'ref_detail',
          ),
        ...tables.map(
          (t) => SmartSearchItem(
            id: 'evo_tbl_${t.id}',
            title: t.tableName,
            category: 'جداول التطوير',
            keywords: [
              t.tableName,
              t.publisherName,
              t.evolutionType,
              ...t.keywords,
              ...t.synonyms,
              'تطوير',
              'جدول',
            ],
            destinationType: SmartSearchDestinationType.evolutionTable,
            tabIndex: 1,
            targetKey: t.id,
            icon: Icons.table_chart_outlined,
          ),
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  SmartSearchItem? resolvePublished(
    String id,
    AppRole role,
    List<SmartSearchItem> current,
  ) => [..._coreItems, ...current]
      .where(
        (i) =>
            i.id == id &&
            (i.allowedRoles.isEmpty || i.allowedRoles.contains(role)),
      )
      .firstOrNull;

  /// تنفيذ البحث التقريبي مع احترام الدور والصلاحيات
  List<SmartSearchItem> search(
    String rawQuery, {
    required AppRole role,
    List<SmartSearchItem> dynamicItems = const [],
    int limit = 12,
  }) {
    final q = normalizeArabic(rawQuery);
    if (q.isEmpty) return const [];

    final allItems = [..._coreItems, ...dynamicItems];
    final scored = <(SmartSearchItem, int)>[];

    for (final item in allItems) {
      if (item.allowedRoles.isNotEmpty && !item.allowedRoles.contains(role)) {
        continue;
      }
      final score = _scoreItem(item, q);
      if (score > 0) {
        scored.add((item, score));
      }
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(limit).map((e) => e.$1).toList();
  }

  int _scoreItem(SmartSearchItem item, String normalizedQuery) {
    final title = normalizeArabic(item.title);
    final category = normalizeArabic(item.category);

    if (title == normalizedQuery) return 100;
    if (title.startsWith(normalizedQuery)) return 85;
    if (title.contains(normalizedQuery)) return 70;
    if (category.contains(normalizedQuery)) return 45;

    for (final kw in item.keywords) {
      final nkw = normalizeArabic(kw);
      if (nkw == normalizedQuery) return 80;
      if (nkw.startsWith(normalizedQuery)) return 65;
      if (nkw.contains(normalizedQuery)) return 55;
    }

    // تطابق الكلمات المتعددة أو التقريبي (مع مراعاة واو العطف وال التعريف)
    final rawTokens = normalizedQuery
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList();
    if (rawTokens.length > 1) {
      final combined =
          '$title $category ${item.keywords.map(normalizeArabic).join(' ')}';
      var matchedCount = 0;
      for (final raw in rawTokens) {
        final stripped = raw.startsWith('و') && raw.length > 2
            ? raw.substring(1)
            : raw;
        if (combined.contains(raw) || combined.contains(stripped)) {
          matchedCount++;
        }
      }
      if (matchedCount == rawTokens.length) return 65;
      if (matchedCount > 0) return 35 + (matchedCount * 10);
    }

    if (normalizedQuery.length >= 3 && _isSubsequence(normalizedQuery, title)) {
      return 30;
    }

    return 0;
  }

  bool _isSubsequence(String needle, String haystack) {
    var i = 0;
    for (var j = 0; j < haystack.length && i < needle.length; j++) {
      if (needle[i] == haystack[j]) i++;
    }
    return i == needle.length;
  }

  // --- سجل البحث المعزول لكل حساب (Pre-Typing Search History) ---
  static const _historyKeyPrefix = 'smart_search_history_v1_';

  Future<List<Map<String, dynamic>>> _loadRawHistory(String accountId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_historyKeyPrefix$accountId');
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveRawHistory(
    String accountId,
    List<Map<String, dynamic>> entries,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_historyKeyPrefix$accountId',
      jsonEncode(entries.take(30).toList()),
    );
  }

  /// تسجيل استعلام أو وجهة مفتوحة معزولاً حسب الحساب
  Future<void> recordSearchInteraction({
    required String accountId,
    required String query,
    String? openedItemId,
  }) async {
    final q = query.trim();
    if (q.isEmpty && openedItemId == null) return;
    final list = await _loadRawHistory(accountId);
    final idx = list.indexWhere(
      (e) => e['query'] == q && e['openedItemId'] == openedItemId,
    );
    final nowIso = DateTime.now().toUtc().toIso8601String();
    if (idx >= 0) {
      final prev = list.removeAt(idx);
      list.insert(0, {
        ...prev,
        'count': ((prev['count'] as num?)?.toInt() ?? 1) + 1,
        'lastUsedAt': nowIso,
      });
    } else {
      list.insert(0, {
        'query': q,
        'openedItemId': openedItemId,
        'count': 1,
        'lastUsedAt': nowIso,
      });
    }
    await _saveRawHistory(accountId, list);
  }

  /// استرجاع أحدث الاستعلامات والأكثر تكراراً للحساب الحالي
  Future<List<Map<String, dynamic>>> getHistoryForAccount(
    String accountId, {
    int limit = 10,
  }) async {
    final list = await _loadRawHistory(accountId);
    return list.take(limit).toList();
  }

  Future<void> deleteHistoryEntry(String accountId, int index) async {
    final list = await _loadRawHistory(accountId);
    if (index >= 0 && index < list.length) {
      list.removeAt(index);
      await _saveRawHistory(accountId, list);
    }
  }

  Future<void> clearHistoryForAccount(String accountId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_historyKeyPrefix$accountId');
  }
}
