import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/errors/database_diagnostic_error.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import 'knowledge_cache_service.dart';
import 'knowledge_repository.dart';

// ============================================================================
// خدمة Supabase السحابية لمكتبة الصور والمعلومات (Cloud + Local Fallback)
//
// المبدأ الأساسي: Offline-First مع السحابة كمصدر رئيسي عند الاتصال
//
// الاستراتيجية:
// 1. عند الاتصال: يُعطي الأولوية لـ Supabase DB + Storage
// 2. عند انقطاع الاتصال: يتراجع إلى SharedPreferences كـ Cache محلي
// 3. عند الرفع: يُخزن الصورة في Supabase Storage ويُسجّل مسارها في DB
// 4. عند الاسترجاع: يبني رابط موقت (Signed URL) للصور من Storage
//
// الصلاحيات (مطبّقة على الخادم عبر RLS):
// - المالك: CRUD كامل على منشوراته ومسوداته
// - اللاعب: SELECT للمنشورات المنشورة فقط
// - مسودات مالك لا تظهر لمالك آخر
// ============================================================================

/// نتيجة رفع صورة إلى Supabase Storage
@immutable
class ImageUploadResult {
  final bool isSuccess;
  final String? storagePath;
  final String? signedUrl;
  final String? errorMessage;
  final DatabaseDiagnosticError? diagnosticError;

  const ImageUploadResult._({
    required this.isSuccess,
    this.storagePath,
    this.signedUrl,
    this.errorMessage,
    this.diagnosticError,
  });

  factory ImageUploadResult.success({
    required String storagePath,
    String? signedUrl,
  }) => ImageUploadResult._(
    isSuccess: true,
    storagePath: storagePath,
    signedUrl: signedUrl,
  );

  factory ImageUploadResult.failure(
    String error, {
    DatabaseDiagnosticError? diagnosticError,
  }) => ImageUploadResult._(
    isSuccess: false,
    errorMessage: error,
    diagnosticError: diagnosticError,
  );
}

/// نتيجة الحفظ السحابي (منشور + صورة)
@immutable
class CloudSaveResult {
  final bool isSuccess;
  final String? errorMessage;
  final bool imageSaved;
  final bool postSaved;
  final bool usedLocalFallback;

  const CloudSaveResult({
    required this.isSuccess,
    this.errorMessage,
    this.imageSaved = false,
    this.postSaved = false,
    this.usedLocalFallback = false,
  });
}

/// مستودع مكتبة الصور والمعلومات مع الدعم السحابي الكامل
///
/// يستخدم هذا المستودع استراتيجية Hybrid:
/// - Supabase كمصدر رئيسي عند توفر الاتصال والمفاتيح
/// - SharedPreferences كـ Cache محلي واحتياط
class SupabaseKnowledgeRepository implements KnowledgeBaseRepository {
  static const String _bucketName = 'knowledge-images';
  static const String _localCategoriesKey = 'knowledge_categories_v1';
  static const String _localPostsKey = 'knowledge_posts_v1';
  static const int _signedUrlExpirySeconds = 3600; // ساعة واحدة

  final SupabaseAuthService _authService;
  final KnowledgeCacheService _cacheService;
  final SupabaseClient? _client;

  SupabaseKnowledgeRepository({
    SupabaseAuthService? authService,
    KnowledgeCacheService? cacheService,
    SupabaseClient? client,
  }) : _authService = authService ?? SupabaseAuthService.instance,
       _cacheService = cacheService ?? KnowledgeCacheService(),
       _client = client ?? SupabaseService.client;

  /// هل الاتصال السحابي متاح؟
  bool get _isCloudAvailable =>
      _client != null &&
      SupabaseConfig.isConfigured &&
      _authService.isAuthenticated;

  /// واجهة برمجية عامة لمعرفة توفر السحابة
  bool get isCloudAvailable => _isCloudAvailable;

  // ============================================================================
  // حراسة الصلاحيات
  // ============================================================================

  Future<void> _assertOwnerRole(AppRole? overrideRole) async {
    final role = overrideRole ?? await _authService.getEffectiveRole();
    if (role != AppRole.owner) {
      throw UnauthorizedOperationException(
        message:
            'عملية محظورة: لا تملك صلاحية مالك النظام لإدارة مكتبة المعلومات.',
        operation: 'manage_knowledge_library',
        role: role,
      );
    }
  }

  /// معرف المستخدم الحالي
  String get _currentUserId => _authService.currentSession.userId;

  /// التحقق من مطابقة المعرف لصيغة UUID القياسية
  static bool isValidUuid(String? id) {
    if (id == null || id.isEmpty) return false;
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(id.trim());
  }

  /// معرف المستخدم الموثق بـ Supabase Auth الحقيقي كـ UUID
  String? get _authenticatedSupabaseUserId {
    final clientUser = _client?.auth.currentUser;
    if (clientUser != null && isValidUuid(clientUser.id)) {
      return clientUser.id;
    }
    if (isValidUuid(_currentUserId)) {
      return _currentUserId;
    }
    return null;
  }

  // ============================================================================
  // رفع الصورة إلى Supabase Storage
  // ============================================================================

  /// يرفع صورة إلى Supabase Storage ويُعيد المسار ورابط المعاينة
  Future<ImageUploadResult> uploadImage({
    required Uint8List bytes,
    required String fileName,
    required String postId,
    required String extension,
  }) async {
    final authUserId = _authenticatedSupabaseUserId;
    if (authUserId == null) {
      return ImageUploadResult.failure(
        'تعذر رفع الصورة سحابياً: لا توجد جلسة موثقة لمالك النظام بمعرّف UUID صالح في Supabase. الجلسة الحالية (${_currentUserId.isNotEmpty ? _currentUserId : "غير مسجل"}) محددة كحساب محلي أو تجريبي.',
      );
    }

    if (!_isCloudAvailable) {
      return ImageUploadResult.failure(
        'الاتصال السحابي غير متاح حالياً، تحقق من المفاتيح والاتصال.',
      );
    }

    // المسار: authUserId/postId.ext — يضمن عزل كل مالك في مجلده وفق سياسة Storage RLS
    final storagePath = '$authUserId/$postId.$extension';
    final mimeType = _mimeTypeFromExtension(extension);

    try {
      await _client!.storage
          .from(_bucketName)
          .uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              upsert: true, // السماح بالاستبدال عند تحديث الصورة
            ),
          );

      // إنشاء رابط موقت للمعاينة
      final signedUrl = await _client.storage
          .from(_bucketName)
          .createSignedUrl(storagePath, _signedUrlExpirySeconds);

      return ImageUploadResult.success(
        storagePath: storagePath,
        signedUrl: signedUrl,
      );
    } on StorageException catch (e) {
      final diag = DatabaseDiagnosticError.fromException(
        exception: e,
        operation: 'رفع الصورة إلى التخزين السحابي (uploadBinary)',
        targetEntity: 'storage.objects/$_bucketName',
      );
      debugPrint(
        '[SupabaseKnowledgeRepository] uploadImage StorageException: $diag',
      );
      return ImageUploadResult.failure(
        diag.userFriendlyArabicMessage,
        diagnosticError: diag,
      );
    } catch (e) {
      final diag = DatabaseDiagnosticError.fromException(
        exception: e,
        operation: 'رفع الصورة إلى التخزين السحابي (uploadBinary)',
        targetEntity: 'storage.objects/$_bucketName',
      );
      debugPrint('[SupabaseKnowledgeRepository] uploadImage Exception: $diag');
      return ImageUploadResult.failure(
        diag.userFriendlyArabicMessage,
        diagnosticError: diag,
      );
    }
  }

  /// حذف صورة من Supabase Storage
  Future<void> deleteImage(String storagePath) async {
    if (!_isCloudAvailable) return;
    try {
      await _client!.storage.from(_bucketName).remove([storagePath]);
    } catch (_) {
      // نتجاهل أخطاء الحذف لتجنب تعطل دورة العمل
    }
  }

  /// جلب رابط موقت لصورة محفوظة في Storage
  Future<String?> getSignedUrl(String storagePath) async {
    if (!_isCloudAvailable || storagePath.isEmpty) return null;
    try {
      return await _client!.storage
          .from(_bucketName)
          .createSignedUrl(storagePath, _signedUrlExpirySeconds);
    } catch (_) {
      return null;
    }
  }

  static String _mimeTypeFromExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  // ============================================================================
  // الأقسام (Categories)
  // ============================================================================

  @override
  Future<List<EvolutionCategory>> getCategories({
    bool includeInactive = false,
    String? publisherName,
  }) async {
    // محاولة السحابة أولاً
    if (_isCloudAvailable) {
      try {
        var query = _client!.from('knowledge_categories').select();
        if (!includeInactive) {
          query = query.eq('is_active', true);
        }
        if (publisherName != null && publisherName.isNotEmpty) {
          query = query.ilike('publisher_name', '%$publisherName%');
        }

        final response = await query
            .order('name', ascending: true)
            .timeout(const Duration(seconds: 10));

        final categories = (response as List)
            .map((row) => _categoryFromCloudRow(row as Map<String, dynamic>))
            .toList();

        // حفظ في الكاش المحلي
        await _cacheCategoriesToLocal(categories);
        return categories;
      } catch (e) {
        debugPrint(
          '[SupabaseKnowledgeRepository] getCategories cloud error: $e',
        );
        // التراجع للكاش المحلي
      }
    }

    return _getCategoriesFromLocal(
      includeInactive: includeInactive,
      publisherName: publisherName,
    );
  }

  Future<List<EvolutionCategory>> _getCategoriesFromLocal({
    bool includeInactive = false,
    String? publisherName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_localCategoriesKey);
    if (str == null || str.isEmpty) return [];
    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      var list = decoded
          .map((m) => EvolutionCategory.fromMap(m as Map<String, dynamic>))
          .toList();
      if (!includeInactive) {
        list = list.where((c) => c.isActive).toList();
      }
      if (publisherName != null && publisherName.isNotEmpty) {
        list = list
            .where((c) => c.publisherName.contains(publisherName))
            .toList();
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> _cacheCategoriesToLocal(
    List<EvolutionCategory> categories,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _localCategoriesKey,
        jsonEncode(categories.map((c) => c.toMap()).toList()),
      );
    } catch (_) {}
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

    final norm = trimmed.toLowerCase();
    final all = await getCategories(includeInactive: true);
    for (final c in all) {
      if (c.name.toLowerCase() == norm) return c;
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

    if (_isCloudAvailable) {
      try {
        await _client!.from('knowledge_categories').upsert({
          'id': category.id,
          'name': category.name,
          'description': category.description,
          'publisher_name': category.publisherName,
          'keywords': category.keywords,
          'is_active': category.isActive,
          'created_by': _currentUserId.isEmpty ? null : _currentUserId,
          'created_at': category.createdAt.toIso8601String(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
        await getCategories(includeInactive: true); // يحدث الكاش
        return;
      } catch (e) {
        debugPrint(
          '[SupabaseKnowledgeRepository] saveCategory cloud error: $e',
        );
      }
    }

    // Fallback محلي
    await _saveCategoryToLocal(category);
  }

  Future<void> _saveCategoryToLocal(EvolutionCategory category) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await _getCategoriesFromLocal(includeInactive: true);
    final idx = all.indexWhere((c) => c.id == category.id);
    final updated = category.copyWith(updatedAt: DateTime.now().toUtc());
    if (idx >= 0) {
      all[idx] = updated;
    } else {
      all.insert(0, updated);
    }
    await prefs.setString(
      _localCategoriesKey,
      jsonEncode(all.map((c) => c.toMap()).toList()),
    );
  }

  @override
  Future<void> deleteCategory(
    String categoryId, {
    AppRole? callerRole,
    bool permanent = false,
  }) async {
    await _assertOwnerRole(callerRole);

    if (_isCloudAvailable) {
      try {
        if (permanent) {
          await _client!
              .from('knowledge_categories')
              .delete()
              .eq('id', categoryId);
        } else {
          await _client!
              .from('knowledge_categories')
              .update({'is_active': false})
              .eq('id', categoryId);
        }
      } catch (e) {
        debugPrint(
          '[SupabaseKnowledgeRepository] deleteCategory cloud error: $e',
        );
      }
    }

    final prefs = await SharedPreferences.getInstance();
    final all = await _getCategoriesFromLocal(includeInactive: true);
    all.removeWhere((c) => c.id == categoryId);
    await prefs.setString(
      _localCategoriesKey,
      jsonEncode(all.map((c) => c.toMap()).toList()),
    );
  }

  // ============================================================================
  // المنشورات (Posts)
  // ============================================================================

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
    final effectiveUserId = (currentUserId != null && currentUserId.isNotEmpty)
        ? currentUserId
        : _currentUserId;

    if (_isCloudAvailable) {
      try {
        // RLS يطبّق الفلترة تلقائياً بحسب الدور من الخادم
        var supaQuery = _client!.from('knowledge_posts').select();

        if (categoryId != null && categoryId.isNotEmpty) {
          supaQuery = supaQuery.eq('category_id', categoryId);
        }
        if (contentType != null) {
          supaQuery = supaQuery.eq('content_type', contentType.name);
        }
        if (publisherName != null && publisherName.isNotEmpty) {
          supaQuery = supaQuery.ilike('publisher_name', '%$publisherName%');
        }
        if (personName != null && personName.isNotEmpty) {
          supaQuery = supaQuery.ilike(
            'associated_person_name',
            '%$personName%',
          );
        }
        if (query != null && query.isNotEmpty) {
          supaQuery = supaQuery.or(
            'title.ilike.%$query%,description.ilike.%$query%,raw_ocr_text.ilike.%$query%',
          );
        }

        final response = await supaQuery
            .order('updated_at', ascending: false)
            .timeout(const Duration(seconds: 15));

        final posts = await Future.wait(
          (response as List).map(
            (row) => _postFromCloudRow(
              row as Map<String, dynamic>,
              isOwner,
              effectiveUserId,
            ),
          ),
        );

        final filtered = posts.where((p) {
          if (isOwner) {
            return p.isPublished || p.ownerUserId == effectiveUserId;
          }
          // للاعبين: المنشور فقط ومسموح بمملكته
          return p.isPublished &&
              p.canViewForKingdom(userKingdomNumber, isOwner: false);
        }).toList();

        // حفظ في الكاش المحلي
        await _cachePostsToLocal(filtered);
        return filtered;
      } catch (e) {
        debugPrint('[SupabaseKnowledgeRepository] getPosts cloud error: $e');
      }
    }

    return _getPostsFromLocal(
      categoryId: categoryId,
      publisherName: publisherName,
      personName: personName,
      query: query,
      contentType: contentType,
      isOwner: isOwner,
      effectiveUserId: effectiveUserId,
      userKingdomNumber: userKingdomNumber,
    );
  }

  Future<List<KnowledgePost>> _getPostsFromLocal({
    String? categoryId,
    String? publisherName,
    String? personName,
    String? query,
    KnowledgeContentType? contentType,
    required bool isOwner,
    required String effectiveUserId,
    int? userKingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_localPostsKey);
    if (str == null || str.isEmpty) return [];
    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      var list = decoded
          .map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>))
          .toList();

      // فلترة الصلاحيات
      if (!isOwner) {
        list = list
            .where(
              (p) =>
                  p.isPublished &&
                  p.canViewForKingdom(userKingdomNumber, isOwner: false),
            )
            .toList();
      } else {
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
      if (publisherName != null && publisherName.isNotEmpty) {
        list = list
            .where(
              (p) => p.publisherName.toLowerCase().contains(
                publisherName.toLowerCase(),
              ),
            )
            .toList();
      }
      if (personName != null && personName.isNotEmpty) {
        list = list
            .where(
              (p) => (p.associatedPersonName ?? '').toLowerCase().contains(
                personName.toLowerCase(),
              ),
            )
            .toList();
      }
      if (query != null && query.isNotEmpty) {
        final q = query.toLowerCase();
        list = list
            .where(
              (p) =>
                  p.title.toLowerCase().contains(q) ||
                  p.description.toLowerCase().contains(q) ||
                  p.rawOcrText.toLowerCase().contains(q) ||
                  p.keywords.any((k) => k.toLowerCase().contains(q)) ||
                  p.cards.any(
                    (c) =>
                        c.cardName.toLowerCase().contains(q) ||
                        c.fullAttributes.toLowerCase().contains(q) ||
                        c.specialEffect.toLowerCase().contains(q),
                  ) ||
                  p.qaItems.any(
                    (qa) =>
                        qa.question.toLowerCase().contains(q) ||
                        qa.answer.toLowerCase().contains(q),
                  ),
            )
            .toList();
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> _cachePostsToLocal(List<KnowledgePost> posts) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // اقرأ الكاش الحالي وادمج — لا تمسح المسودات المحلية غير المزامنة بعد
      final str = prefs.getString(_localPostsKey);
      final List<KnowledgePost> existing = [];
      if (str != null && str.isNotEmpty) {
        try {
          final decoded = jsonDecode(str) as List<dynamic>;
          existing.addAll(
            decoded.map(
              (m) => KnowledgePost.fromMap(m as Map<String, dynamic>),
            ),
          );
        } catch (_) {}
      }

      // اندمج: الأحدث يفوز
      final merged = Map<String, KnowledgePost>.fromEntries(
        existing.map((p) => MapEntry(p.id, p)),
      );
      for (final p in posts) {
        final existing_ = merged[p.id];
        if (existing_ == null || p.version >= existing_.version) {
          merged[p.id] = p;
        }
      }

      await prefs.setString(
        _localPostsKey,
        jsonEncode(merged.values.map((p) => p.toMap()).toList()),
      );
    } catch (_) {}
  }

  @override
  Future<KnowledgePost?> getPostById(String postId) async {
    if (_isCloudAvailable) {
      try {
        final response = await _client!
            .from('knowledge_posts')
            .select()
            .eq('id', postId)
            .maybeSingle()
            .timeout(const Duration(seconds: 10));

        if (response != null) {
          final isOwner =
              await _authService.getEffectiveRole() == AppRole.owner;
          return await _postFromCloudRow(response, isOwner, _currentUserId);
        }
      } catch (e) {
        debugPrint('[SupabaseKnowledgeRepository] getPostById cloud error: $e');
      }
    }

    // Fallback محلي
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_localPostsKey);
    if (str == null || str.isEmpty) return null;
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
  Future<void> savePost(
    KnowledgePost post, {
    AppRole? callerRole,
    bool requireCloudAuth = false,
  }) async {
    await _assertOwnerRole(callerRole);

    final authUserId = _authenticatedSupabaseUserId;
    final isPublishing =
        post.status == EvolutionTableStatus.published ||
        post.status == EvolutionTableStatus.hidden;

    // 1. الحفظ المحلي الموثوق دائماً كمسودة أو سجل محلي لضمان عدم ضياع عمل وتعديلات المستخدم
    final localOwnerId =
        authUserId ??
        (post.ownerUserId.isNotEmpty
            ? post.ownerUserId
            : (_currentUserId.isNotEmpty ? _currentUserId : 'local_owner'));
    final localPost = post.copyWith(
      ownerUserId: localOwnerId,
      updatedAt: DateTime.now().toUtc(),
      version: post.version + 1,
    );
    await _savePostToLocal(localPost);
    _cacheService.invalidateItem(post.id);
    _cacheService.clearAll();

    // 2. إذا كانت العملية طلباً للنشر السحابي
    if (isPublishing && (_client != null || requireCloudAuth)) {
      if (!_isCloudAvailable || authUserId == null) {
        throw UnauthorizedOperationException(
          message:
              'تعذر النشر السحابي: لا توجد جلسة موثقة لمالك النظام بمعرّف UUID صالح في Supabase. '
              'الجلسة الحالية (${_currentUserId.isNotEmpty ? _currentUserId : "غير مسجل"}) محددة كحساب محلي أو تجريبي. '
              'تم حفظ التعديلات كمسودة محلية بأمان على هذا الجهاز. '
              'يجب تسجيل الدخول الفعلي بحساب المالك السحابي للنشر في السحابة.',
          operation: 'cloud_publish_knowledge_post',
          role: callerRole ?? await _authService.getEffectiveRole(),
        );
      }

      final updatedPost = post.copyWith(
        ownerUserId: authUserId,
        updatedAt: DateTime.now().toUtc(),
        version: post.version + 1,
      );

      try {
        final cloudRow = _postToCloudRow(updatedPost);
        await _client!
            .from('knowledge_posts')
            .upsert(cloudRow)
            .timeout(const Duration(seconds: 15));

        _cacheService.invalidateItem(post.id);
        _cacheService.clearAll();

        // تحديث الكاش المحلي بعد تأكيد نجاح السحابة
        await _savePostToLocal(updatedPost);
      } catch (e) {
        debugPrint('[SupabaseKnowledgeRepository] savePost cloud error: $e');
        final diag = DatabaseDiagnosticError.fromException(
          exception: e,
          operation: 'حفظ المنشور في جدول knowledge_posts (upsert)',
          targetEntity: 'public.knowledge_posts',
        );
        debugPrint('[SupabaseKnowledgeRepository] Diagnostic Error: $diag');
        throw diag;
      }
    } else {
      // حفظ المسودة (Draft): إذا كان الاتصال السحابي متاحاً ومعرف المالك صالح، نقوم بمزامنة المسودة سحابياً أيضاً
      if (_isCloudAvailable && authUserId != null) {
        try {
          final cloudRow = _postToCloudRow(
            localPost.copyWith(ownerUserId: authUserId),
          );
          await _client!
              .from('knowledge_posts')
              .upsert(cloudRow)
              .timeout(const Duration(seconds: 10));
        } catch (e) {
          debugPrint('[SupabaseKnowledgeRepository] draft cloud sync note: $e');
          // لا نوقف الحفظ لأن المسودة محفوظة محلياً بالفعل
        }
      }
    }
  }

  Future<void> _savePostToLocal(KnowledgePost post) async {
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_localPostsKey);
    final List<KnowledgePost> allPosts = [];
    if (str != null && str.isNotEmpty) {
      try {
        final decoded = jsonDecode(str) as List<dynamic>;
        allPosts.addAll(
          decoded.map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>)),
        );
      } catch (_) {}
    }
    final idx = allPosts.indexWhere((p) => p.id == post.id);
    if (idx >= 0) {
      allPosts[idx] = post;
    } else {
      allPosts.insert(0, post);
    }
    await prefs.setString(
      _localPostsKey,
      jsonEncode(allPosts.map((p) => p.toMap()).toList()),
    );
  }

  @override
  Future<void> updatePostStatus(
    String postId,
    EvolutionTableStatus status, {
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

    if (_isCloudAvailable) {
      try {
        await _client!
            .from('knowledge_posts')
            .update({
              'status': status.name,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', postId)
            .timeout(const Duration(seconds: 10));
        _cacheService.invalidateItem(postId);
        // تحديث الكاش المحلي
        final post = await getPostById(postId);
        if (post != null) await _savePostToLocal(post.copyWith(status: status));
        return;
      } catch (e) {
        debugPrint(
          '[SupabaseKnowledgeRepository] updatePostStatus cloud error: $e',
        );
      }
    }

    final post = await getPostById(postId);
    if (post == null) return;
    await _savePostToLocal(post.copyWith(status: status));
  }

  @override
  Future<void> transferPost({
    required String postId,
    required String targetCategoryId,
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

    if (_isCloudAvailable) {
      try {
        await _client!
            .from('knowledge_posts')
            .update({
              'category_id': targetCategoryId,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', postId);
        _cacheService.invalidateItem(postId);
        final post = await getPostById(postId);
        if (post != null) {
          await _savePostToLocal(post.copyWith(categoryId: targetCategoryId));
        }
        return;
      } catch (e) {
        debugPrint(
          '[SupabaseKnowledgeRepository] transferPost cloud error: $e',
        );
      }
    }

    final post = await getPostById(postId);
    if (post == null) return;
    await _savePostToLocal(post.copyWith(categoryId: targetCategoryId));
  }

  @override
  Future<void> deletePost(
    String postId, {
    AppRole? callerRole,
    bool permanent = false,
  }) async {
    await _assertOwnerRole(callerRole);

    if (permanent) {
      if (_isCloudAvailable) {
        try {
          final post = await getPostById(postId);
          if (post?.imageFingerprint != null &&
              post!.imageFingerprint!.startsWith('storage:')) {
            final storagePath = post.imageFingerprint!.substring(8);
            await deleteImage(storagePath);
          }
          await _client!.from('knowledge_posts').delete().eq('id', postId);
        } catch (e) {
          debugPrint(
            '[SupabaseKnowledgeRepository] deletePost cloud error: $e',
          );
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(_localPostsKey);
      if (str != null && str.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(str) as List<dynamic>;
          final all = decoded
              .map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>))
              .toList();
          all.removeWhere((p) => p.id == postId);
          await prefs.setString(
            _localPostsKey,
            jsonEncode(all.map((p) => p.toMap()).toList()),
          );
        } catch (_) {}
      }
      _cacheService.invalidateItem(postId);
      _cacheService.clearAll();
    } else {
      // حذف ناعم: تغيير الحالة إلى 'hidden' للحفاظ على السجل التاريخي
      await updatePostStatus(
        postId,
        EvolutionTableStatus.hidden,
        callerRole: callerRole,
      );
    }
  }

  // ============================================================================
  // دالة ترحيل البيانات المحلية إلى Supabase (Migration from Local to Cloud)
  // ============================================================================

  /// يرفع البيانات المحلية الموجودة إلى Supabase دون فقدان أو تكرار
  /// يعيد قائمة بأخطاء المنشورات التي فشل رفعها
  Future<List<String>> migrateLocalDataToCloud({AppRole? callerRole}) async {
    await _assertOwnerRole(callerRole);

    if (!_isCloudAvailable) {
      return ['الاتصال السحابي غير متاح، تعذر الترحيل.'];
    }

    final errors = <String>[];
    final prefs = await SharedPreferences.getInstance();

    // 1. ترحيل الأقسام
    final catStr = prefs.getString(_localCategoriesKey);
    if (catStr != null && catStr.isNotEmpty) {
      try {
        final decoded = jsonDecode(catStr) as List<dynamic>;
        final cats = decoded
            .map((m) => EvolutionCategory.fromMap(m as Map<String, dynamic>))
            .toList();
        for (final cat in cats) {
          try {
            await _client!.from('knowledge_categories').upsert({
              'id': cat.id,
              'name': cat.name,
              'description': cat.description,
              'publisher_name': cat.publisherName,
              'keywords': cat.keywords,
              'is_active': cat.isActive,
              'created_at': cat.createdAt.toIso8601String(),
              'updated_at': cat.updatedAt.toIso8601String(),
            });
          } catch (e) {
            errors.add('فشل ترحيل القسم "${cat.name}": $e');
          }
        }
      } catch (_) {}
    }

    // 2. ترحيل المنشورات (بدون الصور — الصور Base64 تُحفظ في cloudRow بدون storage_path)
    final postStr = prefs.getString(_localPostsKey);
    if (postStr != null && postStr.isNotEmpty) {
      final authUserId = _authenticatedSupabaseUserId;
      if (authUserId == null) {
        errors.add(
          'تعذر ترحيل المنشورات سحابياً: لا توجد جلسة موثقة لمالك النظام بمعرّف UUID صالح في Supabase.',
        );
        return errors;
      }
      try {
        final decoded = jsonDecode(postStr) as List<dynamic>;
        final posts = decoded
            .map((m) => KnowledgePost.fromMap(m as Map<String, dynamic>))
            .toList();
        for (final post in posts) {
          // تخطّى البذور الافتراضية
          if (post.id == 'post_titan_cards_1' ||
              post.id == 'post_reference_image_only') {
            continue;
          }
          try {
            final cloudRow = _postToCloudRow(
              post.copyWith(ownerUserId: authUserId),
            );
            await _client!.from('knowledge_posts').upsert(cloudRow);
          } catch (e) {
            errors.add('فشل ترحيل المنشور "${post.title}": $e');
          }
        }
      } catch (_) {}
    }

    return errors;
  }

  // ============================================================================
  // تحويل بين نموذج Flutter وصف Supabase
  // ============================================================================

  Map<String, dynamic> _postToCloudRow(KnowledgePost post) => {
    'id': post.id,
    'title': post.title,
    'description': post.description,
    'publisher_name': post.publisherName,
    'category_id': post.categoryId.isEmpty
        ? 'cat_reference_images'
        : post.categoryId,
    'content_type': post.contentType.name,
    // لا نحفظ Base64 في DB — فقط المسار في Storage
    'image_storage_path':
        post.imageFingerprint != null &&
            post.imageFingerprint!.startsWith('storage:')
        ? post.imageFingerprint!.replaceFirst('storage:', '')
        : null,
    'image_file_name': post.imageFileName,
    'image_fingerprint': post.imageFingerprint,
    'keywords': post.keywords,
    'status': post.status.name,
    'raw_ocr_text': post.rawOcrText,
    'cards': post.cards.map((c) => c.toMap()).toList(),
    'qa_items': post.qaItems.map((q) => q.toMap()).toList(),
    'structured_text': post.structuredText,
    'table_id': post.tableId,
    'associated_person_name': post.associatedPersonName,
    'display_options': () {
      final opts = Map<String, dynamic>.from(post.displayOptions);
      if (post.targetKingdoms.isNotEmpty) {
        opts['targetKingdoms'] = post.targetKingdoms;
        opts['scope'] = 'selectedKingdoms';
      }
      return opts;
    }(),
    'original_discount_percentage': post.originalDiscountPercentage,
    'version': post.version,
    'owner_user_id': post.ownerUserId,
    'created_at': post.createdAt.toIso8601String(),
    'updated_at': post.updatedAt.toIso8601String(),
  };

  Future<KnowledgePost> _postFromCloudRow(
    Map<String, dynamic> row,
    bool isOwner,
    String effectiveUserId,
  ) async {
    // إذا كان للمنشور مسار صورة في Storage، نجلب رابطاً موقتاً للمعاينة
    String? imageUrl;
    final storagePath = row['image_storage_path']?.toString();
    if (storagePath != null && storagePath.isNotEmpty && _client != null) {
      try {
        imageUrl = await _client.storage
            .from(_bucketName)
            .createSignedUrl(storagePath, _signedUrlExpirySeconds);
      } catch (e) {
        debugPrint(
          '[SupabaseKnowledgeRepository] createSignedUrl error for $storagePath: $e',
        );
      }
    }

    final statusStr = row['status']?.toString() ?? 'draft';
    final status = EvolutionTableStatus.values.firstWhere(
      (s) => s.name == statusStr,
      orElse: () => EvolutionTableStatus.draft,
    );

    final contentTypeStr = row['content_type']?.toString() ?? 'cardProperties';
    final contentType = KnowledgeContentType.values.firstWhere(
      (c) => c.name == contentTypeStr,
      orElse: () => KnowledgeContentType.cardProperties,
    );

    final List<EvolutionCardRecord> cards = [];
    final cardsData = row['cards'];
    if (cardsData is List) {
      for (final c in cardsData) {
        if (c is Map<String, dynamic>) {
          cards.add(EvolutionCardRecord.fromMap(c));
        }
      }
    }

    final List<KnowledgeQAItem> qaItems = [];
    final qaData = row['qa_items'];
    if (qaData is List) {
      for (final q in qaData) {
        if (q is Map<String, dynamic>) {
          qaItems.add(KnowledgeQAItem.fromMap(q));
        }
      }
    }

    final displayOptionsData = row['display_options'];
    Map<String, bool> displayOptions = const {
      'showImage': true,
      'showAttributes': true,
      'showSpecialEffect': true,
      'showOrder': true,
      'showQA': true,
    };
    final List<int> targetKingdoms = [];
    if (displayOptionsData is Map) {
      displayOptions = displayOptionsData.map(
        (k, v) => MapEntry(k.toString(), v == true),
      );
      final rawKingdoms = displayOptionsData['targetKingdoms'];
      if (rawKingdoms is List) {
        for (final k in rawKingdoms) {
          final parsed = int.tryParse(k.toString());
          if (parsed != null && !targetKingdoms.contains(parsed)) {
            targetKingdoms.add(parsed);
          }
        }
      }
    }

    return KnowledgePost(
      id: row['id']?.toString() ?? '',
      title: row['title']?.toString() ?? '',
      description: row['description']?.toString() ?? '',
      publisherName: row['publisher_name']?.toString() ?? 'الناشر الرسمي',
      categoryId: row['category_id']?.toString() ?? '',
      contentType: contentType,
      imageUrl: imageUrl,
      referenceImageBase64: null,
      imageFileName: row['image_file_name']?.toString(),
      imageFingerprint: storagePath != null && storagePath.isNotEmpty
          ? 'storage:$storagePath'
          : row['image_fingerprint']?.toString(),
      keywords:
          (row['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      status: status,
      rawOcrText: row['raw_ocr_text']?.toString() ?? '',
      cards: cards,
      qaItems: qaItems,
      structuredText: row['structured_text']?.toString(),
      tableId: row['table_id']?.toString(),
      associatedPersonName: row['associated_person_name']?.toString(),
      displayOptions: displayOptions,
      targetKingdoms: targetKingdoms,
      originalDiscountPercentage: (row['original_discount_percentage'] as num?)
          ?.toDouble(),
      version: (row['version'] as num?)?.toInt() ?? 1,
      ownerUserId: row['owner_user_id']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(row['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  EvolutionCategory _categoryFromCloudRow(Map<String, dynamic> row) {
    return EvolutionCategory(
      id: row['id']?.toString() ?? '',
      name: row['name']?.toString() ?? '',
      description: row['description']?.toString() ?? '',
      publisherName: row['publisher_name']?.toString() ?? 'الناشر الرسمي',
      keywords:
          (row['keywords'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isActive: row['is_active'] == true,
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(row['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// المصنع الذي يختار المستودع المناسب (سحابي أو محلي)
class KnowledgeRepositoryFactory {
  static KnowledgeBaseRepository create({
    SupabaseAuthService? authService,
    KnowledgeCacheService? cacheService,
    SupabaseClient? client,
    bool forceLocal = false,
  }) {
    if (forceLocal || !SupabaseConfig.isConfigured) {
      return LocalKnowledgeBaseRepository(
        authService: authService,
        cacheService: cacheService,
      );
    }
    return SupabaseKnowledgeRepository(
      authService: authService,
      cacheService: cacheService,
      client: client,
    );
  }
}
