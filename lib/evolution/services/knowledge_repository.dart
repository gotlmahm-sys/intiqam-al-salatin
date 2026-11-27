import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import 'knowledge_cache_service.dart';
import 'seed_titan_table_data.dart';
import 'seed_titan_300_table_data.dart';

/// واجهة مستودع مكتبة الصور والمعلومات
abstract class KnowledgeBaseRepository {
  Future<List<EvolutionCategory>> getCategories({
    bool includeInactive = false,
    String? publisherName,
  });
  Future<EvolutionCategory> findOrCreateCategory(
    String rawName, {
    String? publisherName,
    AppRole? callerRole,
  });
  Future<void> saveCategory(EvolutionCategory category, {AppRole? callerRole});
  Future<void> deleteCategory(
    String categoryId, {
    AppRole? callerRole,
    bool permanent = false,
  });

  Future<List<KnowledgePost>> getPosts({
    String? categoryId,
    String? publisherName,
    String? personName,
    String? query,
    KnowledgeContentType? contentType,
    AppRole? callerRole,
    String? currentUserId,
    int? userKingdomNumber,
  });
  Future<KnowledgePost?> getPostById(String postId);
  Future<void> savePost(KnowledgePost post, {AppRole? callerRole});
  Future<void> updatePostStatus(
    String postId,
    EvolutionTableStatus status, {
    AppRole? callerRole,
  });
  Future<void> transferPost({
    required String postId,
    required String targetCategoryId,
    AppRole? callerRole,
  });
  Future<void> deletePost(
    String postId, {
    AppRole? callerRole,
    bool permanent = false,
  });
}

/// اسم مرادف للمستودع المحلي للمعلومات
typedef LocalKnowledgeRepository = LocalKnowledgeBaseRepository;

/// التنفيذ المحلي لمستودع مكتبة الصور والمعلومات مع حراسة صلاحيات المالك
class LocalKnowledgeBaseRepository implements KnowledgeBaseRepository {
  static const String _categoriesKey = 'knowledge_categories_v1';
  static const String _postsKey = 'knowledge_posts_v1';

  final SupabaseAuthService _authService;
  final KnowledgeCacheService _cacheService;

  LocalKnowledgeBaseRepository({
    SupabaseAuthService? authService,
    KnowledgeCacheService? cacheService,
  }) : _authService = authService ?? SupabaseAuthService.instance,
       _cacheService = cacheService ?? KnowledgeCacheService();

  /// حراسة صلاحيات المالك في طبقة البيانات [AI_RULES: §3 & REQ-48]
  Future<void> _assertOwnerRole(AppRole? overrideRole) async {
    final role = overrideRole ?? await _authService.getEffectiveRole();
    if (role != AppRole.owner) {
      throw UnauthorizedOperationException(
        message: 'عملية محظورة: لا تملك صلاحية مالك النظام (Owner) لإنشاء أو تعديل أو اعتماد مكتبة الصور والمعلومات.',
        operation: 'manage_knowledge_library',
        role: role,
      );
    }
  }

  /// تطبيع النصوص والكلمات العربية لتسهيل البحث
  String _normalizeArabic(String text) {
    var s = text.toLowerCase().trim();
    // إزالة التشكيل
    s = s.replaceAll(RegExp(r'[\u064B-\u0652]'), '');
    // تطبيع الألف والهمزات
    s = s.replaceAll(RegExp(r'[إأآا]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll('ى', 'ي');
    // إزالة "لـ" والزوائد الشائعة
    s = s.replaceAll('لـ', '').replaceAll('ل ', '');
    // تطبيع مصطلحات المستويات (ليفل / ليفيل)
    s = s.replaceAll('ليفيل', 'ليفل');
    return s;
  }

  static final DateTime _seedDate = DateTime.utc(2026, 1, 1);

  /// بذر البيانات الافتراضية الأولية
  Future<void> _ensureInitialSeed(SharedPreferences prefs) async {
    // 1. بذر الأقسام
    final catStr = prefs.getString(_categoriesKey);
    if (catStr == null || catStr.trim().isEmpty) {
      final initialCats = [
        EvolutionCategory(
          id: 'cat_titan_cards',
          name: 'بطاقات المارد',
          description: 'مجموعة بطاقات وخصائص وتأثيرات المارد التكتيكية المستخرجة من الصور المعتمدة.',
          publisherName: 'الناشر الرسمي',
          keywords: const ['بطاقات', 'مارد', 'خصائص', 'تأثير خاص'],
          createdAt: _seedDate,
          updatedAt: _seedDate,
        ),
        EvolutionCategory(
          id: 'cat_war_tactics',
          name: 'خصائص الحرب',
          description: 'قواعد وتكتيكات واستراتيجيات المعارك.',
          publisherName: 'الناشر الرسمي',
          keywords: const ['حرب', 'تكتيك', 'استراتيجية'],
          createdAt: _seedDate,
          updatedAt: _seedDate,
        ),
        EvolutionCategory(
          id: 'cat_reference_images',
          name: 'صور مرجعية وشعارات',
          description: 'مكتبة الصور المرجعية دون جداول حسابية.',
          publisherName: 'الناشر الرسمي',
          keywords: const ['صور', 'شعار', 'مرجع'],
          createdAt: _seedDate,
          updatedAt: _seedDate,
        ),
        ...SeedTitanTableData.defaultCategories,
      ];
      await prefs.setString(
        _categoriesKey,
        jsonEncode(initialCats.map((c) => c.toMap()).toList()),
      );
    }

    // 2. بذر المنشورات
    final postStr = prefs.getString(_postsKey);
    if (postStr == null || postStr.trim().isEmpty) {
      final initialPosts = [
        // منشور بطاقات المارد المستخرجة
        KnowledgePost(
          id: 'post_titan_cards_1',
          title: 'بطاقات المارد',
          description: 'الجدول الشامل لبطاقات المارد وترتيبها وخصائصها وتأثيراتها الخاصة.',
          publisherName: 'الناشر الرسمي',
          categoryId: 'cat_titan_cards',
          contentType: KnowledgeContentType.cardProperties,
          status: EvolutionTableStatus.published,
          keywords: const [
            'بطاقات المارد',
            'قمع الحرب',
            'درع الصمود',
            'صاعقة الفرسان',
            'المارد',
          ],
          cards: const [
            EvolutionCardRecord(
              id: 'card_1',
              cardOrder: 1,
              cardName: 'قمع الحرب',
              fullAttributes: '179.4',
              specialEffect: 'احتمال 100% لنزع سلاح 10% من الجنود',
              rawExtractedText:
                  '1 | قمع الحرب | 179.4 | احتمال 100% لنزع سلاح 10% من الجنود',
              keywords: ['قمع الحرب', 'نزع سلاح'],
              isConfirmed: true,
            ),
            EvolutionCardRecord(
              id: 'card_2',
              cardOrder: 2,
              cardName: 'درع الصمود',
              fullAttributes: '155.0',
              specialEffect: 'تقليل ضرر المشاة المتلقى بنسبة 15%',
              rawExtractedText:
                  '2 | درع الصمود | 155.0 | تقليل ضرر المشاة المتلقى بنسبة 15%',
              keywords: ['درع الصمود', 'مشاة', 'دفاع'],
              isConfirmed: true,
            ),
            EvolutionCardRecord(
              id: 'card_3',
              cardOrder: 3,
              cardName: 'صاعقة الفرسان',
              fullAttributes: '190.2',
              specialEffect: 'زيادة سرعة هجوم الفرسان بنسبة 25%',
              rawExtractedText: '3 | صاعقة الفرسان | 190.2 | زيادة سرعة هجوم الفرسان بنسبة 25%',
              keywords: ['صاعقة الفرسان', 'فرسان', 'سرعة'],
              isConfirmed: true,
            ),
          ],
          qaItems: const [
            KnowledgeQAItem(
              id: 'qa_titan_1',
              question: 'ما اسم البطاقة رقم 1؟',
              answer: 'قمع الحرب',
              category: 'بطاقات المارد',
              isConfirmed: true,
            ),
            KnowledgeQAItem(
              id: 'qa_titan_2',
              question: 'ما الخصائص الكاملة للبطاقة؟',
              answer: '179.4',
              category: 'بطاقات المارد',
              isConfirmed: true,
            ),
            KnowledgeQAItem(
              id: 'qa_titan_3',
              question: 'ما التأثير الخاص للبطاقة؟',
              answer: 'احتمال 100% لنزع سلاح 10% من الجنود',
              category: 'بطاقات المارد',
              isConfirmed: true,
            ),
            KnowledgeQAItem(
              id: 'qa_titan_4',
              question: 'ما تأثير بطاقة «قمع الحرب»؟',
              answer: 'احتمال 100% لنزع سلاح 10% من الجنود',
              category: 'بطاقات المارد',
              isConfirmed: true,
            ),
            KnowledgeQAItem(
              id: 'qa_titan_5',
              question: 'ما ترتيب هذه البطاقة؟',
              answer: 'الترتيب رقم 1',
              category: 'بطاقات المارد',
              isConfirmed: true,
            ),
          ],
          rawOcrText: 'ترتيب البطاقة: 1 | اسم البطاقة: قمع الحرب | الخصائص الكاملة: 179.4 | التأثير الخاص: احتمال 100% لنزع سلاح 10% من الجنود',
          createdAt: _seedDate,
          updatedAt: _seedDate,
          ownerUserId: 'owner-admin',
        ),

        // منشور صورة مرجعية فقط
        KnowledgePost(
          id: 'post_reference_image_only',
          title: 'صورة مرجعية لشعار المملكة',
          description: 'صورة توضيحية لرمز الراية وشعار المملكة المعتمد.',
          publisherName: 'الناشر الرسمي',
          categoryId: 'cat_reference_images',
          contentType: KnowledgeContentType.imageOnly,
          status: EvolutionTableStatus.published,
          keywords: ['شعار', 'راية', 'صورة'],
          createdAt: _seedDate,
          updatedAt: _seedDate,
          ownerUserId: 'owner-admin',
        ),

        // منشور جدول المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300
        KnowledgePost(
          id: 'post_titan_discount_1_300',
          title: 'المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300',
          description: 'جدول المارد الجديد بالتخفيض من ليفيل 1 إلى ليفيل 300 المعتمد بقسم عيوش مع فصل تكلفة لهب عن المورد المفصلي.',
          publisherName: 'الناشر الرسمي',
          categoryId: 'cat_ayoosh',
          contentType: KnowledgeContentType.evolutionTable,
          status: EvolutionTableStatus.draft,
          keywords: SeedTitan300TableData.tableKeywords,
          workingTable: SeedTitan300TableData.createTitanDiscount1To300Table(
            status: EvolutionTableStatus.draft,
          ),
          createdAt: _seedDate,
          updatedAt: _seedDate,
          ownerUserId: 'owner-admin',
        ),
      ];

      await prefs.setString(
        _postsKey,
        jsonEncode(initialPosts.map((p) => p.toMap()).toList()),
      );
    }
  }

  @override
  Future<List<EvolutionCategory>> getCategories({
    bool includeInactive = false,
    String? publisherName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final str = prefs.getString(_categoriesKey);
    if (str == null || str.trim().isEmpty) return [];

    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      var list = decoded
          .map((m) => EvolutionCategory.fromMap(m as Map<String, dynamic>))
          .toList();

      if (!includeInactive) {
        list = list.where((c) => c.isActive).toList();
      }

      if (publisherName != null && publisherName.trim().isNotEmpty) {
        final normPub = _normalizeArabic(publisherName);
        list = list
            .where((c) => _normalizeArabic(c.publisherName).contains(normPub))
            .toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<EvolutionCategory> findOrCreateCategory(
    String rawName, {
    String? publisherName,
    AppRole? callerRole,
  }) async {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('اسم الصنف لا يمكن أن يكون فارغاً');
    }
    final norm = _normalizeArabic(trimmed);
    final all = await getCategories(includeInactive: true);
    for (final c in all) {
      if (_normalizeArabic(c.name) == norm) {
        return c; // إعادة استخدام الصنف الموجود وتجنب التكرار
      }
    }

    final now = DateTime.now().toUtc();
    final newCat = EvolutionCategory(
      id: 'cat_${now.millisecondsSinceEpoch}',
      name: trimmed,
      publisherName: (publisherName != null && publisherName.trim().isNotEmpty)
          ? publisherName.trim()
          : 'الناشر الرسمي',
      createdAt: now,
      updatedAt: now,
    );
    await saveCategory(newCat, callerRole: callerRole);
    return newCat;
  }

  @override
  Future<void> saveCategory(
    EvolutionCategory category, {
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

    final prefs = await SharedPreferences.getInstance();
    final categories = await getCategories(includeInactive: true);
    final index = categories.indexWhere((c) => c.id == category.id);

    if (index >= 0) {
      categories[index] = category.copyWith(updatedAt: DateTime.now().toUtc());
    } else {
      categories.insert(0, category);
    }

    await prefs.setString(
      _categoriesKey,
      jsonEncode(categories.map((c) => c.toMap()).toList()),
    );
  }

  @override
  Future<void> deleteCategory(
    String categoryId, {
    AppRole? callerRole,
    bool permanent = false,
  }) async {
    await _assertOwnerRole(callerRole);

    final prefs = await SharedPreferences.getInstance();
    final categories = await getCategories(includeInactive: true);
    categories.removeWhere((c) => c.id == categoryId);

    await prefs.setString(
      _categoriesKey,
      jsonEncode(categories.map((c) => c.toMap()).toList()),
    );
  }

  @override
  Future<List<KnowledgePost>> getPosts({
    String? categoryId,
    String? publisherName,
    String? personName,
    String? query,
    KnowledgeContentType? contentType,
    AppRole? callerRole,
    String? currentUserId,
    int? userKingdomNumber,
  }) async {
    final effectiveRole = callerRole ?? await _authService.getEffectiveRole();
    final isOwner = effectiveRole == AppRole.owner;

    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final str = prefs.getString(_postsKey);
    if (str == null || str.trim().isEmpty) return [];

    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      var list = decoded
          .map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>))
          .toList();

      final effectiveUserId =
          (currentUserId != null && currentUserId.isNotEmpty)
          ? currentUserId
          : _authService.currentSession.userId;

      // حظر المسودات والمخفي للاعبين، وعزل محتوى الممالك الخاصة عن اللاعبين غير المصرح لهم
      if (!isOwner) {
        list = list
            .where(
              (p) =>
                  p.isPublished &&
                  p.canViewForKingdom(userKingdomNumber, isOwner: false),
            )
            .toList();
      } else if (effectiveUserId.isNotEmpty) {
        // المالك يرى المنشورات المنشورة + مسوداته الخاصة فقط
        list = list
            .where((p) => p.isPublished || p.ownerUserId == effectiveUserId)
            .toList();
      }

      if (categoryId != null && categoryId.isNotEmpty) {
        list = list.where((p) => p.categoryId == categoryId).toList();
      }

      if (contentType != null) {
        list = list.where((p) => p.contentType == contentType).toList();
      }

      if (publisherName != null && publisherName.trim().isNotEmpty) {
        final normPub = _normalizeArabic(publisherName);
        list = list
            .where((p) => _normalizeArabic(p.publisherName).contains(normPub))
            .toList();
      }

      if (personName != null && personName.trim().isNotEmpty) {
        final normPerson = _normalizeArabic(personName);
        list = list
            .where(
              (p) =>
                  _normalizeArabic(p.associatedPersonName ?? '')
                      .contains(normPerson),
            )
            .toList();
      }

      if (query != null && query.trim().isNotEmpty) {
        final normQuery = _normalizeArabic(query);
        list = list.where((p) {
          final titleNorm = _normalizeArabic(p.title);
          final descNorm = _normalizeArabic(p.description);
          final pubNorm = _normalizeArabic(p.publisherName);
          final personNorm = _normalizeArabic(p.associatedPersonName ?? '');
          final ocrNorm = _normalizeArabic(p.rawOcrText);

          final matchesBasic =
              titleNorm.contains(normQuery) ||
              descNorm.contains(normQuery) ||
              pubNorm.contains(normQuery) ||
              personNorm.contains(normQuery) ||
              ocrNorm.contains(normQuery) ||
              p.keywords.any((k) => _normalizeArabic(k).contains(normQuery));

          if (matchesBasic) return true;

          // مطابقة محتويات البطاقات
          final matchesCards = p.cards.any((c) {
            return _normalizeArabic(c.cardName).contains(normQuery) ||
                _normalizeArabic(c.fullAttributes).contains(normQuery) ||
                _normalizeArabic(c.specialEffect).contains(normQuery) ||
                c.keywords.any((k) => _normalizeArabic(k).contains(normQuery));
          });
          if (matchesCards) return true;

          // مطابقة جداول التطوير الحسابية المرتبطة
          if (p.workingTable != null) {
            final t = p.workingTable!;
            final tableMatch =
                _normalizeArabic(t.tableName).contains(normQuery) ||
                _normalizeArabic(t.evolutionType).contains(normQuery) ||
                (t.description != null &&
                    _normalizeArabic(t.description!).contains(normQuery)) ||
                t.keywords.any(
                  (k) => _normalizeArabic(k).contains(normQuery),
                ) ||
                t.resources.any((r) => _normalizeArabic(r).contains(normQuery));
            if (tableMatch) return true;
          }

          // مطابقة الأسئلة والأجوبة
          final matchesQA = p.qaItems.any((q) {
            return _normalizeArabic(q.question).contains(normQuery) ||
                _normalizeArabic(q.answer).contains(normQuery);
          });
          return matchesQA;
        }).toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<KnowledgePost?> getPostById(String postId) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final str = prefs.getString(_postsKey);
    if (str == null || str.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      return decoded
          .map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>))
          .firstWhere((p) => p.id == postId, orElse: () => throw Exception());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> savePost(KnowledgePost post, {AppRole? callerRole}) async {
    await _assertOwnerRole(callerRole);

    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final currentUserId = _authService.currentSession.userId;
    final effectiveOwnerId = post.ownerUserId.isNotEmpty
        ? post.ownerUserId
        : (currentUserId.isNotEmpty ? currentUserId : 'local_owner');

    final updatedPost = post.copyWith(
      ownerUserId: effectiveOwnerId,
      updatedAt: DateTime.now().toUtc(),
      version: post.version + 1,
    );

    final str = prefs.getString(_postsKey);
    final List<KnowledgePost> allPosts = [];
    if (str != null && str.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(str) as List<dynamic>;
        allPosts.addAll(
          decoded.map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>)),
        );
      } catch (_) {}
    }

    final index = allPosts.indexWhere((p) => p.id == updatedPost.id);
    if (index >= 0) {
      allPosts[index] = updatedPost;
    } else {
      allPosts.insert(0, updatedPost);
    }

    await prefs.setString(
      _postsKey,
      jsonEncode(allPosts.map((p) => p.toMap()).toList()),
    );

    _cacheService.invalidateItem(post.id);
    _cacheService.clearAll();
  }

  @override
  Future<void> updatePostStatus(
    String postId,
    EvolutionTableStatus status, {
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

    final post = await getPostById(postId);
    if (post == null) return;

    final updated = post.copyWith(status: status);
    await savePost(updated, callerRole: callerRole);
  }

  @override
  Future<void> transferPost({
    required String postId,
    required String targetCategoryId,
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

    final post = await getPostById(postId);
    if (post == null) return;

    // نقل العنصر إلى المجموعة الجديدة عبر تحديث categoryId دون إنشاء نسخ مكررة
    final updated = post.copyWith(categoryId: targetCategoryId);
    await savePost(updated, callerRole: callerRole);
  }

  @override
  Future<void> deletePost(
    String postId, {
    AppRole? callerRole,
    bool permanent = false,
  }) async {
    await _assertOwnerRole(callerRole);

    if (permanent) {
      final prefs = await SharedPreferences.getInstance();
      await _ensureInitialSeed(prefs);
      final str = prefs.getString(_postsKey);
      if (str != null && str.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(str) as List<dynamic>;
          final allPosts = decoded
              .map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>))
              .toList();
          allPosts.removeWhere((p) => p.id == postId);
          await prefs.setString(
            _postsKey,
            jsonEncode(allPosts.map((p) => p.toMap()).toList()),
          );
        } catch (_) {}
      }
      _cacheService.invalidateItem(postId);
      _cacheService.clearAll();
    } else {
      // إخفاء دون حذف للحفاظ على البيانات التاريخية
      await updatePostStatus(
        postId,
        EvolutionTableStatus.hidden,
        callerRole: callerRole,
      );
    }
  }
}
