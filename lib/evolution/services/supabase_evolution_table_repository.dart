import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/supabase_service.dart';
import '../models/evolution_table_models.dart';

/// مستودع سحابي لجداول وأقسام التطوير وإصداراتها المنشورة عبر Supabase
/// يتعامل مع الجداول:
/// - public.evolution_categories
/// - public.evolution_tables
/// - public.evolution_table_versions
class SupabaseEvolutionTableRepository {
  final SupabaseClient? client;

  SupabaseEvolutionTableRepository({this.client});

  SupabaseClient? get _clientOrNull => client ?? SupabaseService.client;

  bool get isAvailable =>
      (client != null) ||
      (SupabaseService.isInitialized && SupabaseService.client != null);

  SupabaseClient get _client {
    final c = _clientOrNull;
    if (c == null) {
      throw StateError(
        'SupabaseClient غير مهيأ في SupabaseEvolutionTableRepository',
      );
    }
    return c;
  }

  Future<List<EvolutionCategory>> fetchCategories({
    bool includeInactive = false,
  }) async {
    final query = _client.from('evolution_categories').select();
    final response = includeInactive
        ? await query.order('created_at', ascending: false)
        : await query
              .eq('is_active', true)
              .order('created_at', ascending: false);
    final rows = response as List<dynamic>;
    return rows
        .map((r) => _mapRowToCategory(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> upsertCategory(EvolutionCategory category) async {
    await _client.from('evolution_categories').upsert({
      'id': category.id,
      'name': category.name,
      'description': category.description,
      'publisher_name': category.publisherName,
      'keywords': category.keywords,
      'is_active': category.isActive,
      'created_at': category.createdAt.toUtc().toIso8601String(),
      'updated_at': category.updatedAt.toUtc().toIso8601String(),
    });
  }

  Future<void> deleteCategory(String categoryId) async {
    await _client.from('evolution_categories').delete().eq('id', categoryId);
  }

  Future<List<EvolutionTable>> fetchAllTables() async {
    final response = await _client
        .from('evolution_tables')
        .select()
        .order('sort_order', ascending: true);
    final rows = response as List<dynamic>;
    return rows.map((r) => _mapRowToTable(r as Map<String, dynamic>)).toList();
  }

  Future<List<EvolutionTable>> fetchPublishedTables() async {
    final response = await _client
        .from('evolution_tables')
        .select()
        .eq('status', 'published')
        .order('sort_order', ascending: true);
    final rows = response as List<dynamic>;
    return rows.map((r) => _mapRowToTable(r as Map<String, dynamic>)).toList();
  }

  Future<void> upsertTable(EvolutionTable table) async {
    final payload = <String, dynamic>{
      'id': table.id,
      'category_id': table.categoryId,
      'table_name': table.tableName,
      'evolution_type': table.evolutionType,
      'publisher_name': table.publisherName,
      'source_url': table.sourceUrl,
      'description': table.description,
      'keywords': table.keywords,
      'synonyms': table.synonyms,
      'status': table.status.name,
      'level_meaning': table.levelMeaning.name,
      'sort_order': table.sortOrder,
      'schema_version': table.schemaVersion,
      'content_version': table.contentVersion,
      'published_version': table.publishedVersion,
      'active_published_version_id': table.activePublishedVersionId,
      if (table.archivedAt != null)
        'archived_at': table.archivedAt!.toUtc().toIso8601String(),
      'original_discount_percentage': table.originalDiscountPercentage,
      'resources': table.resources,
      'resource_definitions': table.resourceDefinitions
          .map((r) => r.toMap())
          .toList(),
      'field_definitions': table.fieldDefinitions
          .map((f) => f.toMap())
          .toList(),
      'supported_calculation_methods': table.supportedCalculationMethods
          .map((m) => m.name)
          .toList(),
      'rates': table.rates.map((r) => r.toMap()).toList(),
      'rows': table.rows.map((r) => r.toMap()).toList(),
      'explicit_zero_cost_levels': table.explicitZeroCostLevels,
      'target_kingdom_numbers': table.targetKingdomNumbers,
      'target_player_ids': table.targetPlayerIds,
      'image_file_name': table.imageFileName,
      if (table.ownerUserId.isNotEmpty) 'owner_user_id': table.ownerUserId,
      'created_at': table.createdAt.toUtc().toIso8601String(),
      'updated_at': table.updatedAt.toUtc().toIso8601String(),
    };

    await _client.from('evolution_tables').upsert(payload);
  }

  Future<void> deleteTable(String tableId) async {
    await _client.from('evolution_tables').delete().eq('id', tableId);
  }

  Future<List<EvolutionTableVersion>> fetchVersions(String tableId) async {
    try {
      final response = await _client
          .from('evolution_table_versions')
          .select()
          .eq('table_id', tableId)
          .order('version_number', ascending: false);
      final rows = response as List<dynamic>;
      return rows
          .map((r) => EvolutionTableVersion.fromMap(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [SupabaseEvoRepo] فشل جلب إصدارات الجدول ($tableId): $e');
      return [];
    }
  }

  Future<void> publishVersion(EvolutionTableVersion version) async {
    await _client
        .from('evolution_table_versions')
        .update({'is_active': false})
        .eq('table_id', version.tableId);

    await _client.from('evolution_table_versions').upsert({
      'id': version.id,
      'table_id': version.tableId,
      'version_number': version.versionNumber,
      'snapshot': version.snapshot.toMap(),
      'changelog': version.changelog,
      'is_active': version.isActive,
      if (version.publishedBy.isNotEmpty) 'published_by': version.publishedBy,
      'published_at': version.publishedAt.toUtc().toIso8601String(),
    });
  }

  EvolutionCategory _mapRowToCategory(Map<String, dynamic> row) {
    return EvolutionCategory.fromMap({
      'id': row['id'],
      'name': row['name'],
      'description': row['description'],
      'publisherName': row['publisher_name'],
      'keywords': row['keywords'],
      'isActive': row['is_active'],
      'createdAt': row['created_at'],
      'updatedAt': row['updated_at'],
    });
  }

  EvolutionTable _mapRowToTable(Map<String, dynamic> row) {
    return EvolutionTable.fromMap({
      'id': row['id'],
      'categoryId': row['category_id'],
      'tableName': row['table_name'],
      'evolutionType': row['evolution_type'],
      'publisherName': row['publisher_name'],
      'sourceUrl': row['source_url'],
      'description': row['description'],
      'keywords': row['keywords'],
      'synonyms': row['synonyms'],
      'imageFileName': row['image_file_name'],
      'status': row['status'],
      'levelMeaning': row['level_meaning'],
      'resources': row['resources'],
      'rates': row['rates'],
      'rows': row['rows'],
      'explicitZeroCostLevels': row['explicit_zero_cost_levels'],
      'originalDiscountPercentage': row['original_discount_percentage'],
      'resourceDefinitions': row['resource_definitions'],
      'fieldDefinitions': row['field_definitions'],
      'supportedCalculationMethods': row['supported_calculation_methods'],
      'sortOrder': row['sort_order'],
      'schemaVersion': row['schema_version'],
      'contentVersion': row['content_version'],
      'publishedVersion': row['published_version'],
      'activePublishedVersionId': row['active_published_version_id'],
      'archivedAt': row['archived_at'],
      'targetKingdomNumbers': row['target_kingdom_numbers'],
      'targetPlayerIds': row['target_player_ids'],
      'createdAt': row['created_at'],
      'updatedAt': row['updated_at'],
      'ownerUserId': row['owner_user_id'],
    });
  }
}
