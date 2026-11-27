import 'package:flutter/foundation.dart';

import '../../core/utils/input_utils.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/evolution_table_models.dart';
import '../models/knowledge_base_models.dart';

/// نوع التطابق في محرك البحث الموحد
enum SearchMatchType {
  exact, // تطابق دقيق
  partial, // تطابق جزئي
  synonym, // تطابق عبر المرادفات
  fuzzy, // تطابق تقريبي / اقتراح أقرب نتيجة
}

extension SearchMatchTypeExt on SearchMatchType {
  String get labelArabic {
    switch (this) {
      case SearchMatchType.exact:
        return 'تطابق تام';
      case SearchMatchType.partial:
        return 'تطابق جزئي';
      case SearchMatchType.synonym:
        return 'تطابق مرادفات';
      case SearchMatchType.fuzzy:
        return 'تطابق تقريبي';
    }
  }
}

/// موقع النتيجة المطابقة داخل بنية البيانات
enum SearchMatchLocation {
  tableName, // اسم الجدول
  publisher, // اسم الناشر
  source, // مصدر البيانات
  keyword, // الكلمات المفتاحية
  synonym, // المرادفات
  resource, // اسم المورد / العمود
  rowLabel, // اسم أو مسمى الصف
  cellValue, // داخل خلية محددة
  postContent, // محتوى المنشور أو البطاقات
}

/// تفاصيل الخلية المطابقة عند العثور على النتيجة داخل الجدول
@immutable
class MatchedCellDetail {
  final int level;
  final String? rowLabel;
  final String column;
  final dynamic value;
  final int rowIndex;

  const MatchedCellDetail({
    required this.level,
    this.rowLabel,
    required this.column,
    required this.value,
    required this.rowIndex,
  });

  String get displayDescription =>
      'مستوى $level${rowLabel != null && rowLabel!.isNotEmpty ? " ($rowLabel)" : ""} | عمود: $column | القيمة: $value';
}

/// نتيجة البحث الموحد
@immutable
class UnifiedSearchResult {
  final String id;
  final String title;
  final String publisherName;
  final String? sourceUrl;
  final String categoryId;
  final KnowledgeContentType contentType;
  final SearchMatchType matchType;
  final SearchMatchLocation matchLocation;
  final String matchedText;
  final MatchedCellDetail? matchedCell;
  final EvolutionTable? table;
  final KnowledgePost? post;
  final bool isDraft;
  final double score;

  const UnifiedSearchResult({
    required this.id,
    required this.title,
    required this.publisherName,
    this.sourceUrl,
    required this.categoryId,
    required this.contentType,
    required this.matchType,
    required this.matchLocation,
    required this.matchedText,
    this.matchedCell,
    this.table,
    this.post,
    this.isDraft = false,
    this.score = 1.0,
  });
}

/// محرك البحث الموحد لجداول المعرفة والحاسبات
class UnifiedKnowledgeSearchService {
  /// قائمة المرادفات الشائعة لتطوير المارد والحاسبات في اللعبة
  static const Map<String, List<String>> defaultSynonyms = {
    'مارد': ['تيتان', 'المارد', 'التيتان', 'الوحش', 'عملاق', 'titan'],
    'لهب': ['شعلة', 'اللهب', 'نار', 'flame', 'نيران'],
    'رماد': ['الرماد', 'ash', 'رماد احمر', 'رماد اسود'],
    'ذهب': ['الذهب', 'gold', 'نقود', 'عملات'],
    'حديد': ['الحديد', 'صلب', 'الصلب', 'iron', 'steel'],
    'خشب': ['الخشب', 'wood', 'أخشاب'],
    'طعام': ['الطعام', 'قمح', 'food', 'محاصيل'],
    'تخفيض': ['خصم', 'تنزيل', 'وفر', 'discount', 'نسبة'],
    'ترقية': ['تطوير', 'ترقية', 'تحديث', 'upgrade', 'مستوى', 'ليفل'],
  };

  /// حساب مسافة ليفنشتاين للكشف عن التطابق التقريبي
  static int levenshteinDistance(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    List<int> v0 = List<int>.filled(t.length + 1, 0);
    List<int> v1 = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i < v0.length; i++) {
      v0[i] = i;
    }

    for (int i = 0; i < s.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        int cost = (s[i] == t[j]) ? 0 : 1;
        v1[j + 1] = [
          v1[j] + 1,
          v0[j + 1] + 1,
          v0[j] + cost,
        ].reduce((a, b) => a < b ? a : b);
      }
      for (int j = 0; j < v0.length; j++) {
        v0[j] = v1[j];
      }
    }
    return v1[t.length];
  }

  /// تنفيذ البحث الشامل مع حراسة الصلاحيات
  static List<UnifiedSearchResult> search({
    required String rawQuery,
    required List<EvolutionTable> tables,
    List<KnowledgePost> posts = const [],
    AppRole callerRole = AppRole.player,
    int? activeKingdom,
  }) {
    final query = InputUtils.normalizeArabicSearchQuery(rawQuery.trim());
    if (query.isEmpty) return const [];

    final isOwner = callerRole == AppRole.owner;
    final results = <UnifiedSearchResult>[];

    // إيجاد مرادفات كلمة البحث
    final querySynonyms = <String>{};
    defaultSynonyms.forEach((k, syns) {
      final normK = InputUtils.normalizeArabicSearchQuery(k);
      if (normK == query ||
          syns.any((s) => InputUtils.normalizeArabicSearchQuery(s) == query)) {
        querySynonyms.add(normK);
        for (final s in syns) {
          querySynonyms.add(InputUtils.normalizeArabicSearchQuery(s));
        }
      }
    });

    // 1. البحث في جداول التطوير
    for (final table in tables) {
      // حظر المسودات لغير المالك
      if (!isOwner && !table.isPublished) continue;

      final normTableName = InputUtils.normalizeArabicSearchQuery(
        table.tableName,
      );
      final normPub = InputUtils.normalizeArabicSearchQuery(
        table.publisherName,
      );
      final normSource = InputUtils.normalizeArabicSearchQuery(
        table.sourceUrl ?? '',
      );

      // تطابق تام أو جزئي في اسم الجدول
      if (normTableName == query) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType: SearchMatchType.exact,
            matchLocation: SearchMatchLocation.tableName,
            matchedText: table.tableName,
            table: table,
            isDraft: !table.isPublished,
            score: 1.0,
          ),
        );
        continue;
      } else if (normTableName.contains(query)) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType: SearchMatchType.partial,
            matchLocation: SearchMatchLocation.tableName,
            matchedText: table.tableName,
            table: table,
            isDraft: !table.isPublished,
            score: 0.9,
          ),
        );
        continue;
      }

      // البحث في اسم الناشر
      if (normPub.contains(query)) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType: normPub == query
                ? SearchMatchType.exact
                : SearchMatchType.partial,
            matchLocation: SearchMatchLocation.publisher,
            matchedText: table.publisherName,
            table: table,
            isDraft: !table.isPublished,
            score: 0.85,
          ),
        );
        continue;
      }

      // البحث في مصدر البيانات
      if (normSource.isNotEmpty && normSource.contains(query)) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType: SearchMatchType.partial,
            matchLocation: SearchMatchLocation.source,
            matchedText: table.sourceUrl!,
            table: table,
            isDraft: !table.isPublished,
            score: 0.8,
          ),
        );
        continue;
      }

      // البحث في الكلمات المفتاحية
      final matchedKw = table.keywords.firstWhere(
        (k) => InputUtils.normalizeArabicSearchQuery(k).contains(query),
        orElse: () => '',
      );
      if (matchedKw.isNotEmpty) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType: InputUtils.normalizeArabicSearchQuery(matchedKw) == query
                ? SearchMatchType.exact
                : SearchMatchType.partial,
            matchLocation: SearchMatchLocation.keyword,
            matchedText: matchedKw,
            table: table,
            isDraft: !table.isPublished,
            score: 0.8,
          ),
        );
        continue;
      }

      // البحث في المرادفات المعرفة بالجدول أو بالنظام
      final allTableSynonyms = [...table.synonyms, ...querySynonyms];
      final matchedSyn = allTableSynonyms.firstWhere(
        (s) =>
            InputUtils.normalizeArabicSearchQuery(s).contains(query) ||
            normTableName.contains(InputUtils.normalizeArabicSearchQuery(s)),
        orElse: () => '',
      );
      if (matchedSyn.isNotEmpty) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType: SearchMatchType.synonym,
            matchLocation: SearchMatchLocation.synonym,
            matchedText: matchedSyn,
            table: table,
            isDraft: !table.isPublished,
            score: 0.75,
          ),
        );
        continue;
      }

      // البحث في أسماء الموارد / الأعمدة
      final matchedResource = table.resources.firstWhere(
        (r) => InputUtils.normalizeArabicSearchQuery(r).contains(query),
        orElse: () => '',
      );
      if (matchedResource.isNotEmpty) {
        results.add(
          UnifiedSearchResult(
            id: table.id,
            title: table.tableName,
            publisherName: table.publisherName,
            sourceUrl: table.sourceUrl,
            categoryId: table.categoryId,
            contentType: KnowledgeContentType.evolutionTable,
            matchType:
                InputUtils.normalizeArabicSearchQuery(matchedResource) == query
                ? SearchMatchType.exact
                : SearchMatchType.partial,
            matchLocation: SearchMatchLocation.resource,
            matchedText: matchedResource,
            table: table,
            isDraft: !table.isPublished,
            score: 0.7,
          ),
        );
        continue;
      }

      // البحث المباشر داخل الخلايا والصفوف
      bool cellMatched = false;
      for (int rIdx = 0; rIdx < table.rows.length; rIdx++) {
        final row = table.rows[rIdx];

        // مسمى الصف
        final rowLabelNorm = InputUtils.normalizeArabicSearchQuery(
          row.rowLabel ?? '',
        );
        if (rowLabelNorm.isNotEmpty && rowLabelNorm.contains(query)) {
          results.add(
            UnifiedSearchResult(
              id: table.id,
              title: table.tableName,
              publisherName: table.publisherName,
              sourceUrl: table.sourceUrl,
              categoryId: table.categoryId,
              contentType: KnowledgeContentType.evolutionTable,
              matchType: SearchMatchType.partial,
              matchLocation: SearchMatchLocation.rowLabel,
              matchedText: row.rowLabel!,
              matchedCell: MatchedCellDetail(
                level: row.level,
                rowLabel: row.rowLabel,
                column: 'مسمى الصف',
                value: row.rowLabel,
                rowIndex: rIdx,
              ),
              table: table,
              isDraft: !table.isPublished,
              score: 0.7,
            ),
          );
          cellMatched = true;
          break;
        }

        // فحص خلايا الموارد في الصف
        final allRowColumns = table.resources
            .toSet()
            .union(row.costs.keys.toSet())
            .union(row.textValues.keys.toSet());
        for (final res in allRowColumns) {
          final costVal = row.costs[res];
          final textVal = row.textValues[res];

          if (textVal != null && textVal.isNotEmpty) {
            final normTxt = InputUtils.normalizeArabicSearchQuery(textVal);
            if (normTxt.contains(query)) {
              results.add(
                UnifiedSearchResult(
                  id: table.id,
                  title: table.tableName,
                  publisherName: table.publisherName,
                  sourceUrl: table.sourceUrl,
                  categoryId: table.categoryId,
                  contentType: KnowledgeContentType.evolutionTable,
                  matchType: normTxt == query
                      ? SearchMatchType.exact
                      : SearchMatchType.partial,
                  matchLocation: SearchMatchLocation.cellValue,
                  matchedText: textVal,
                  matchedCell: MatchedCellDetail(
                    level: row.level,
                    rowLabel: row.rowLabel,
                    column: res,
                    value: textVal,
                    rowIndex: rIdx,
                  ),
                  table: table,
                  isDraft: !table.isPublished,
                  score: 0.65,
                ),
              );
              cellMatched = true;
              break;
            }
          }

          if (costVal != null && costVal.toString() == query) {
            results.add(
              UnifiedSearchResult(
                id: table.id,
                title: table.tableName,
                publisherName: table.publisherName,
                sourceUrl: table.sourceUrl,
                categoryId: table.categoryId,
                contentType: KnowledgeContentType.evolutionTable,
                matchType: SearchMatchType.exact,
                matchLocation: SearchMatchLocation.cellValue,
                matchedText: costVal.toString(),
                matchedCell: MatchedCellDetail(
                  level: row.level,
                  rowLabel: row.rowLabel,
                  column: res,
                  value: costVal,
                  rowIndex: rIdx,
                ),
                table: table,
                isDraft: !table.isPublished,
                score: 0.65,
              ),
            );
            cellMatched = true;
            break;
          }
        }
        if (cellMatched) break;
      }
      if (cellMatched) continue;

      // البحث التقريبي (Fuzzy Search)
      if (query.length >= 4) {
        final dist = levenshteinDistance(normTableName, query);
        if (dist <= 2) {
          results.add(
            UnifiedSearchResult(
              id: table.id,
              title: table.tableName,
              publisherName: table.publisherName,
              sourceUrl: table.sourceUrl,
              categoryId: table.categoryId,
              contentType: KnowledgeContentType.evolutionTable,
              matchType: SearchMatchType.fuzzy,
              matchLocation: SearchMatchLocation.tableName,
              matchedText: table.tableName,
              table: table,
              isDraft: !table.isPublished,
              score: 0.5,
            ),
          );
        }
      }
    }

    // 2. البحث في منشورات المعرفة المقترنة
    for (final post in posts) {
      if (!isOwner && !post.isPublished) continue;
      if (!isOwner &&
          activeKingdom != null &&
          !post.canViewForKingdom(activeKingdom, isOwner: false)) {
        continue;
      }

      // تجنب تكرار ما تم إضافته بالفعل من الجداول
      if (results.any((r) => r.id == post.tableId || r.id == post.id)) continue;

      final normTitle = InputUtils.normalizeArabicSearchQuery(post.title);
      final normDesc = InputUtils.normalizeArabicSearchQuery(post.description);
      final normPub = InputUtils.normalizeArabicSearchQuery(post.publisherName);

      if (normTitle.contains(query) ||
          normDesc.contains(query) ||
          normPub.contains(query)) {
        results.add(
          UnifiedSearchResult(
            id: post.id,
            title: post.title,
            publisherName: post.publisherName,
            categoryId: post.categoryId,
            contentType: post.contentType,
            matchType: normTitle == query
                ? SearchMatchType.exact
                : SearchMatchType.partial,
            matchLocation: normTitle.contains(query)
                ? SearchMatchLocation.tableName
                : SearchMatchLocation.postContent,
            matchedText: post.title,
            post: post,
            isDraft: !post.isPublished,
            score: 0.7,
          ),
        );
      }
    }

    // فرز النتائج تنازلياً حسب درجة الملاءمة
    results.sort((a, b) => b.score.compareTo(a.score));
    return results;
  }
}
