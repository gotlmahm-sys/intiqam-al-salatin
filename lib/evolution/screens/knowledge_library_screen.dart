import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/services/supabase_auth_service.dart';
import '../../core/utils/input_utils.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../theme.dart';
import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';
import '../services/knowledge_cache_service.dart';
import '../services/knowledge_repository.dart';
import '../widgets/reference_image_viewer_dialog.dart';

/// واجهة مكتبة المعلومات والخصائص والبطاقات للاعب (Knowledge & Card Library)
class KnowledgeLibraryScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final KnowledgeBaseRepository? repository;
  final KnowledgeRateLimiter? rateLimiter;

  const KnowledgeLibraryScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.repository,
    this.rateLimiter,
  });

  @override
  State<KnowledgeLibraryScreen> createState() => _KnowledgeLibraryScreenState();
}

class _KnowledgeLibraryScreenState extends State<KnowledgeLibraryScreen> {
  late final KnowledgeBaseRepository _repo;
  late final KnowledgeRateLimiter _rateLimiter;
  late final KnowledgeCacheService _cacheService;

  bool _isLoading = true;
  List<EvolutionCategory> _categories = [];
  List<KnowledgePost> _posts = [];
  List<KnowledgePost> _filteredPosts = [];

  String? _selectedCategoryId;
  String? _selectedPublisher;
  final TextEditingController _searchController = TextEditingController();

  // المنشور المختار حالياً
  KnowledgePost? _selectedPost;

  // السؤال المختار من القائمة المنسدلة
  String? _selectedQuestionKey;

  // البطاقة المحددة
  EvolutionCardRecord? _selectedCard;

  // حالة تقييد المعدل (Rate Limit)
  String? _rateLimitError;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalKnowledgeBaseRepository();
    _rateLimiter = widget.rateLimiter ?? KnowledgeRateLimiter();
    _cacheService = KnowledgeCacheService();
    _loadData();
  }

  Timer? _debounceTimer;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final cats = await _repo.getCategories();
      final activeKingdom = ActiveKingdomService.instance.activeKingdomNumber;
      final cachedPosts = _cacheService.getCachedQueryResult(
        'all_published_posts_$activeKingdom',
        1,
      );
      final List<KnowledgePost> posts;
      if (cachedPosts != null) {
        posts = cachedPosts;
      } else {
        posts = await _repo.getPosts(userKingdomNumber: activeKingdom);
        _cacheService.cacheQueryResult(
          'all_published_posts_$activeKingdom',
          1,
          posts,
        );
      }

      setState(() {
        _categories = cats;
        _posts = posts;
        _filteredPosts = posts;
        if (posts.isNotEmpty && _selectedPost == null) {
          _selectedPost = posts.first;
          if (_selectedPost!.cards.isNotEmpty) {
            _selectedCard = _selectedPost!.cards.first;
          }
        }
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  /// التحقق من معدل الطلبات للاعب (50 طلب بالدقيقة)
  bool _checkRateLimit() {
    final session = SupabaseAuthService.instance.currentSession;
    final playerId = session.userId.isNotEmpty
        ? session.userId
        : 'guest_player';

    final status = _rateLimiter.checkAndRecord(playerId);
    if (!status.isAllowed) {
      setState(() {
        _rateLimitError = status.messageArabic;
      });
      return false;
    }

    if (_rateLimitError != null) {
      setState(() => _rateLimitError = null);
    }
    return true;
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    if (query.trim().isEmpty) {
      _performSearch('');
    } else {
      _debounceTimer = Timer(const Duration(milliseconds: 250), () {
        if (mounted) {
          _performSearch(query);
        }
      });
    }
  }

  void _performSearch(String query) {
    if (!_checkRateLimit()) return;

    final normQuery = InputUtils.normalizeArabicSearchQuery(query);
    final activeKingdom = ActiveKingdomService.instance.activeKingdomNumber;
    final isOwner = SupabaseAuthService.instance.currentSession.isOwner;

    setState(() {
      _filteredPosts = _posts.where((p) {
        // حظر المسودات والمحتوى المخفي للاعبين
        if (!isOwner && !p.isPublished) return false;
        // عزل الممالك للاعبين
        if (!isOwner && !p.canViewForKingdom(activeKingdom, isOwner: false))
          return false;

        if (_selectedCategoryId != null &&
            p.categoryId != _selectedCategoryId) {
          return false;
        }
        if (_selectedPublisher != null &&
            p.publisherName != _selectedPublisher) {
          return false;
        }
        if (normQuery.isEmpty) return true;

        final titleNorm = InputUtils.normalizeArabicSearchQuery(p.title);
        final descNorm = InputUtils.normalizeArabicSearchQuery(p.description);
        final pubNorm = InputUtils.normalizeArabicSearchQuery(p.publisherName);
        final personNorm = InputUtils.normalizeArabicSearchQuery(
          p.associatedPersonName ?? '',
        );
        final ocrNorm = InputUtils.normalizeArabicSearchQuery(p.rawOcrText);

        final matchesBasic =
            titleNorm.contains(normQuery) ||
            descNorm.contains(normQuery) ||
            pubNorm.contains(normQuery) ||
            personNorm.contains(normQuery) ||
            ocrNorm.contains(normQuery) ||
            p.keywords.any(
              (k) =>
                  InputUtils.normalizeArabicSearchQuery(k).contains(normQuery),
            );

        if (matchesBasic) return true;

        final categoryMatch = _categories.any(
          (c) =>
              c.id == p.categoryId &&
              InputUtils.normalizeArabicSearchQuery(c.name).contains(normQuery),
        );
        if (categoryMatch) return true;

        final inCards = p.cards.any(
          (c) =>
              InputUtils.normalizeArabicSearchQuery(c.cardName)
                  .contains(normQuery) ||
              InputUtils.normalizeArabicSearchQuery(c.specialEffect)
                  .contains(normQuery) ||
              InputUtils.normalizeArabicSearchQuery(c.fullAttributes)
                  .contains(normQuery) ||
              c.keywords.any(
                (k) =>
                    InputUtils.normalizeArabicSearchQuery(k)
                        .contains(normQuery),
              ),
        );
        if (inCards) return true;

        final inQA = p.qaItems.any(
          (qa) =>
              InputUtils.normalizeArabicSearchQuery(qa.question)
                  .contains(normQuery) ||
              InputUtils.normalizeArabicSearchQuery(qa.answer)
                  .contains(normQuery),
        );
        if (inQA) return true;

        if (p.structuredText != null &&
            InputUtils.normalizeArabicSearchQuery(p.structuredText!)
                .contains(normQuery)) {
          return true;
        }

        if (p.workingTable != null) {
          final t = p.workingTable!;
          final tableMatch =
              InputUtils.normalizeArabicSearchQuery(t.tableName)
                  .contains(normQuery) ||
              InputUtils.normalizeArabicSearchQuery(t.evolutionType)
                  .contains(normQuery) ||
              (t.description != null &&
                  InputUtils.normalizeArabicSearchQuery(t.description!)
                      .contains(normQuery)) ||
              InputUtils.normalizeArabicSearchQuery(t.publisherName)
                  .contains(normQuery) ||
              (t.sourceUrl != null &&
                  InputUtils.normalizeArabicSearchQuery(t.sourceUrl!)
                      .contains(normQuery)) ||
              t.synonyms.any(
                (s) =>
                    InputUtils.normalizeArabicSearchQuery(s)
                        .contains(normQuery),
              ) ||
              t.keywords.any(
                (k) =>
                    InputUtils.normalizeArabicSearchQuery(k)
                        .contains(normQuery),
              ) ||
              t.resources.any(
                (r) =>
                    InputUtils.normalizeArabicSearchQuery(r)
                        .contains(normQuery),
              ) ||
              t.rows.any((row) {
                final labelMatch =
                    row.rowLabel != null &&
                    InputUtils.normalizeArabicSearchQuery(row.rowLabel!)
                        .contains(normQuery);
                final levelMatch = row.level.toString() == normQuery;
                final textMatch = row.textValues.values.any(
                  (tv) =>
                      InputUtils.normalizeArabicSearchQuery(tv)
                          .contains(normQuery),
                );
                final costMatch = row.costs.values.any(
                  (c) => c.toString() == normQuery,
                );
                return labelMatch || levelMatch || textMatch || costMatch;
              });
          if (tableMatch) return true;
        }

        return false;
      }).toList();

      if (_filteredPosts.isNotEmpty) {
        _selectedPost = _filteredPosts.first;
        _selectedCard = _selectedPost!.cards.isNotEmpty
            ? _selectedPost!.cards.first
            : null;
      } else {
        _selectedPost = null;
        _selectedCard = null;
      }
    });
  }

  void _openImageViewer(KnowledgePost post) {
    ReferenceImageViewerDialog.show(
      context,
      title: post.title,
      imageFileName: post.imageFileName,
      imageBase64: post.referenceImageBase64,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textMuted = isDark
        ? const Color(0xFF909BB0)
        : const Color(0xFF64748B);

    return Scaffold(
      appBar: AppBar(
        title: const Text('مكتبة المعلومات والخصائص'),
        actions: [
          IconButton(
            tooltip: widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // شريط تنبيه تجاوز معدل الطلبات إن وجد
                  if (_rateLimitError != null) ...[
                    Container(
                      key: const Key('rate_limit_error_banner'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.speed, color: Colors.redAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _rateLimitError!,
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // شريط البحث الموحد
                  _buildSearchCard(cardBg, textMuted),
                  const SizedBox(height: 14),

                  // فلاتر المجموعات والناشرين
                  _buildFilterChips(cardBg),
                  const SizedBox(height: 16),

                  // نتائج البحث الموحدة
                  if (_filteredPosts.isNotEmpty) ...[
                    ..._filteredPosts.map((post) {
                      final isFirst = _filteredPosts.indexOf(post) == 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _buildPostDetailsCard(
                          post,
                          cardBg,
                          textMuted,
                          isFirstPost: isFirst,
                        ),
                      );
                    }),
                  ] else ...[
                    Container(
                      key: const Key('empty_search_results_container'),
                      padding: const EdgeInsets.all(28),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'لا توجد بيانات معتمدة لهذه المعلومة',
                        style: TextStyle(color: textMuted, fontSize: 15),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildSearchCard(Color cardBg, Color textMuted) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.3),
        ),
      ),
      child: TextField(
        key: const Key('knowledge_search_input'),
        controller: _searchController,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'ابحث بالاسم، المجموعة، الناشر، البطاقة، أو التأثير...',
          hintStyle: TextStyle(color: textMuted, fontSize: 13),
          prefixIcon: const Icon(Icons.search, color: AppColors.primaryBronze),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged('');
                  },
                )
              : null,
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildFilterChips(Color cardBg) {
    // استخراج قائمة الناشرين المتاحين
    final publishers = _posts.map((p) => p.publisherName).toSet().toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // فلتر المجموعات
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('كل المجموعات'),
                selected: _selectedCategoryId == null,
                onSelected: (_) {
                  setState(() {
                    _selectedCategoryId = null;
                    _onSearchChanged(_searchController.text);
                  });
                },
              ),
              const SizedBox(width: 8),
              ..._categories.map((c) {
                final isSel = _selectedCategoryId == c.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(c.name),
                    selected: isSel,
                    onSelected: (_) {
                      setState(() {
                        _selectedCategoryId = isSel ? null : c.id;
                        _onSearchChanged(_searchController.text);
                      });
                    },
                  ),
                );
              }),
            ],
          ),
        ),
        if (publishers.length > 1) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  'الناشر: ',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                ...publishers.map((pub) {
                  final isSel = _selectedPublisher == pub;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(pub),
                      selected: isSel,
                      onSelected: (_) {
                        setState(() {
                          _selectedPublisher = isSel ? null : pub;
                          _onSearchChanged(_searchController.text);
                        });
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPostDetailsCard(
    KnowledgePost post,
    Color cardBg,
    Color textMuted, {
    bool isFirstPost = false,
  }) {
    final hasImage =
        post.hasReferenceImage ||
        (post.referenceImageBase64 != null &&
            post.referenceImageBase64!.isNotEmpty) ||
        (post.imageFingerprint != null && post.imageFingerprint!.isNotEmpty);

    return Container(
      key: Key('knowledge_card_${post.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // رأس البطاقة
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 8,
            runSpacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    post.title,
                    key: isFirstPost
                        ? const Key('knowledge_post_title')
                        : Key('title_${post.id}'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryGold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBronze.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AppColors.primaryBronze.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      post.contentType.labelArabic,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.primaryGold,
                      ),
                    ),
                  ),
                ],
              ),
              if (hasImage) ...[
                ElevatedButton.icon(
                  key: isFirstPost
                      ? const Key('view_reference_image_btn')
                      : Key('view_img_${post.id}'),
                  icon: const Icon(Icons.image, size: 16),
                  label: const Text('الصورة المرجعية'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBronze,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => _openImageViewer(post),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'الناشر: ${post.publisherName}',
            key: isFirstPost
                ? const Key('knowledge_post_publisher')
                : Key('publisher_${post.id}'),
            style: TextStyle(fontSize: 12, color: textMuted),
          ),
          if (post.associatedPersonName != null &&
              post.associatedPersonName!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.person,
                  size: 14,
                  color: AppColors.primaryGold,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'الشخص المرتبط: ${post.associatedPersonName}',
                    key: isFirstPost
                        ? const Key('knowledge_post_person_badge')
                        : Key('person_${post.id}'),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.primaryGold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (post.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              post.description,
              style: TextStyle(fontSize: 12, color: textMuted),
            ),
          ],

          const Divider(height: 24),

          // محتوى المنشور واستجابة الشاشة (Side-by-Side على الشاشات العريضة، وStacked على شاشة الهاتف < 500px مع دعم RTL)
          LayoutBuilder(
            builder: (context, constraints) {
              final isMobile = constraints.maxWidth <= 500;

              if (hasImage &&
                  post.contentType != KnowledgeContentType.imageOnly) {
                if (isMobile) {
                  // عرض الهاتف: مكدس رأسياً لمنع أي تجاوز (Overflow)
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildThumbnailWidget(
                        post,
                        width: double.infinity,
                        height: 160,
                      ),
                      const SizedBox(height: 12),
                      _buildPostContentBody(post, textMuted),
                    ],
                  );
                } else {
                  // العرض العريض: الصورة والنص بجانب بعضهما مع احترام RTL
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildThumbnailWidget(post, width: 140, height: 140),
                      const SizedBox(width: 16),
                      Expanded(child: _buildPostContentBody(post, textMuted)),
                    ],
                  );
                }
              }

              if (post.contentType == KnowledgeContentType.imageOnly) {
                return _buildImageOnlySection(post);
              }

              return _buildPostContentBody(post, textMuted);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPostContentBody(KnowledgePost post, Color textMuted) {
    if (post.contentType == KnowledgeContentType.cardProperties &&
        post.cards.isNotEmpty) {
      return _buildCardsSection(post, textMuted);
    } else if (post.contentType == KnowledgeContentType.questionAnswer &&
        post.qaItems.isNotEmpty) {
      return _buildQASection(post, textMuted);
    } else if (post.contentType == KnowledgeContentType.evolutionTable) {
      return _buildEvolutionTableSummarySection(post, textMuted);
    } else if (post.structuredText != null && post.structuredText!.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          post.structuredText!,
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
      );
    } else if (post.description.isNotEmpty) {
      return Text(
        post.description,
        style: const TextStyle(fontSize: 13, height: 1.4),
      );
    } else {
      return const Text('لا توجد بيانات معتمدة لهذه المعلومة');
    }
  }

  Widget _buildEvolutionTableSummarySection(
    KnowledgePost post,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black12,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.table_chart_rounded,
                size: 16,
                color: AppColors.primaryGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'جدول رقمي: ${post.title}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppColors.primaryGold,
                  ),
                ),
              ),
            ],
          ),
          if (post.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              post.description,
              style: TextStyle(fontSize: 12, color: textMuted),
            ),
          ],
          if (post.cards.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildCardsSection(post, textMuted),
          ],
        ],
      ),
    );
  }

  Widget _buildThumbnailWidget(
    KnowledgePost post, {
    required double width,
    required double height,
  }) {
    final bytes = _safeDecodeBase64(post.referenceImageBase64);
    return InkWell(
      key: Key('post_image_thumb_${post.id}'),
      onTap: () => _openImageViewer(post),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppColors.primaryBronze.withValues(alpha: 0.5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (bytes != null)
              Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _buildPlaceholderThumb(post),
              )
            else
              _buildPlaceholderThumb(post),
            Positioned(
              bottom: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.zoom_in, size: 12, color: Colors.white),
                    SizedBox(width: 2),
                    Text(
                      'معاينة',
                      style: TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderThumb(KnowledgePost post) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.image_outlined,
            size: 28,
            color: AppColors.primaryBronze,
          ),
          const SizedBox(height: 4),
          Text(
            post.imageFileName ?? 'صورة مرجعية',
            style: const TextStyle(fontSize: 10, color: Colors.grey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Uint8List? _safeDecodeBase64(String? base64Str) {
    if (base64Str == null || base64Str.isEmpty) return null;
    try {
      return base64Decode(base64Str);
    } catch (_) {
      return null;
    }
  }

  /// قسم البطاقات والخصائص مع قائمة الأسئلة التفاعلية
  Widget _buildCardsSection(KnowledgePost post, Color textMuted) {
    // إنشاء قائمة الأسئلة الديناميكية
    final dynamicQuestions = <Map<String, String>>[
      {'key': 'all_info', 'label': 'عرض التفاصيل الكاملة للبطاقة المحددة'},
      {'key': 'what_name', 'label': 'ما اسم البطاقة؟'},
      {'key': 'what_attributes', 'label': 'ما الخصائص الكاملة للبطاقة؟'},
      {'key': 'what_effect', 'label': 'ما التأثير الخاص للبطاقة؟'},
      {'key': 'what_order', 'label': 'ما ترتيب هذه البطاقة؟'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // قائمة اختيار البطاقة
        const Text(
          'اختر البطاقة:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: post.cards.map((c) {
              final isSel = _selectedCard?.id == c.id;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: Key('card_chip_${c.id}'),
                  label: Text('${c.cardOrder}. ${c.cardName}'),
                  selected: isSel,
                  onSelected: (_) {
                    if (!_checkRateLimit()) return;
                    setState(() => _selectedCard = c);
                  },
                ),
              );
            }).toList(),
          ),
        ),

        const SizedBox(height: 16),

        // القائمة المنسدلة: «اختر ما تريد معرفته»
        const Text(
          'اختر ما تريد معرفته:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: const Key('dynamic_question_dropdown'),
          isExpanded: true,
          // ignore: deprecated_member_use
          value: _selectedQuestionKey ?? 'all_info',
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
          ),
          items: dynamicQuestions.map((q) {
            return DropdownMenuItem<String>(
              value: q['key'],
              child: Text(
                q['label']!,
                style: const TextStyle(fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (!_checkRateLimit()) return;
            setState(() => _selectedQuestionKey = val);
          },
        ),

        const SizedBox(height: 16),

        // إظهار النتيجة المنظمة وفق الاختيار
        if (_selectedCard != null) ...[
          _buildCardAnswerView(_selectedCard!, _selectedQuestionKey, textMuted),
        ] else ...[
          const Text('لا توجد بيانات معتمدة لهذه المعلومة'),
        ],
      ],
    );
  }

  Widget _buildCardAnswerView(
    EvolutionCardRecord card,
    String? questionKey,
    Color textMuted,
  ) {
    if (!card.isConfirmed) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.amber),
        ),
        child: const Text(
          'لا توجد بيانات معتمدة لهذه المعلومة (البيانات قيد مراجعة المالك).',
          style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
        ),
      );
    }

    if (questionKey == 'what_name') {
      return _buildAnswerTile('اسم البطاقة', card.cardName, Icons.badge);
    } else if (questionKey == 'what_attributes') {
      return _buildAnswerTile(
        'الخصائص الكاملة',
        card.fullAttributes,
        Icons.bar_chart,
      );
    } else if (questionKey == 'what_effect') {
      return _buildAnswerTile('التأثير الخاص', card.specialEffect, Icons.bolt);
    } else if (questionKey == 'what_order') {
      return _buildAnswerTile(
        'ترتيب البطاقة',
        'رقم ${card.cardOrder}',
        Icons.format_list_numbered,
      );
    }

    // العرض الكامل
    return Container(
      key: const Key('card_details_full_view'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryBronze.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.primaryBronze.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryBronze,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'ترتيب ${card.cardOrder}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  card.cardName,
                  key: const Key('card_name_display'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'الخصائص الكاملة: ',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Expanded(
                child: Text(
                  card.fullAttributes,
                  key: const Key('card_attributes_display'),
                  style: const TextStyle(
                    color: AppColors.primaryGold,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'التأثير الخاص:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text(
            card.specialEffect,
            key: const Key('card_effect_display'),
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildAnswerTile(String title, String answer, IconData icon) {
    return Container(
      key: const Key('single_answer_display_tile'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.statusSuccess.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.statusSuccess),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.statusSuccess, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 4),
                Text(
                  answer,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageOnlySection(KnowledgePost post) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'منشور صورة مرجعية:',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: () => _openImageViewer(post),
          child: Container(
            height: 160,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24),
            ),
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.zoom_in, size: 36, color: AppColors.primaryGold),
                  SizedBox(height: 8),
                  Text('اضغط لمعاينة وتكبير الصورة المرجعية بالكامل'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQASection(KnowledgePost post, Color textMuted) {
    return Column(
      children: post.qaItems.map((qa) {
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.black12,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'س: ${qa.question}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'ج: ${qa.answer}',
                style: const TextStyle(
                  color: AppColors.primaryGold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
