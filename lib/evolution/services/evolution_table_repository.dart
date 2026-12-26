import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/evolution_table_models.dart';
import 'seed_titan_table_data.dart';
import 'supabase_evolution_table_repository.dart';

/// واجهة مستودع جداول وأقسام التطوير وإصداراتها المنشورة الثابتة
abstract class EvolutionTableRepository {
  Future<List<EvolutionCategory>> getCategories({bool includeInactive = false});
  Future<void> saveCategory(EvolutionCategory category);
  Future<void> deleteCategory(String categoryId, {bool permanent = false});

  Future<List<EvolutionTable>> getAllTables();
  Future<List<EvolutionTable>> getPublishedTables({
    String? categoryId,
    String? query,
    int? kingdomNumber,
    String? playerId,
  });
  Future<EvolutionTable?> getTableById(String tableId);
  Future<void> saveTable(EvolutionTable table);
  Future<void> updateTableStatus(String tableId, EvolutionTableStatus status);
  Future<void> deleteTable(String tableId, {bool permanent = false});

  // إدارة الإصدارات المنشورة الثابتة والأرشفة
  Future<EvolutionTableVersion> publishTableVersion(
    String tableId, {
    String? changelog,
  });
  Future<List<EvolutionTableVersion>> getTableVersions(String tableId);
  Future<EvolutionTableVersion?> getPublishedVersionSnapshot(
    String tableId, {
    int? versionNumber,
  });
  Future<void> archiveTable(String tableId);
}

/// التنفيذ المحلي لمستودع جداول التطوير مع حراسة صلاحيات المالك وفصل المسودات عن الإصدارات المنشورة
class LocalEvolutionTableRepository implements EvolutionTableRepository {
  static const String _categoriesKey = 'evolution_categories_v1';
  static const String _tablesKey = 'evolution_tables_v1';
  static const String _versionsKey = 'evolution_table_versions_v1';

  final SupabaseAuthService _authService;

  LocalEvolutionTableRepository({SupabaseAuthService? authService})
    : _authService = authService ?? SupabaseAuthService.instance;

  /// حراسة صلاحيات المالك في طبقة البيانات (Authoritative Session Check - Default Deny)
  Future<void> _assertOwnerRole() async {
    if (!_authService.isAuthenticated) {
      throw const UnauthorizedOperationException(
        message: 'عملية محظورة: يجب تسجيل الدخول بصلاحية مالك النظام (Owner) لإدارة جداول التطوير.',
        operation: 'manage_evolution_tables',
        role: AppRole.player,
      );
    }
    final role = await _authService.getEffectiveRole();
    if (role != AppRole.owner) {
      throw UnauthorizedOperationException(
        message: 'عملية محظورة: لا تملك صلاحية مالك النظام (Owner) لإنشاء أو تعديل أو نشر جداول التطوير.',
        operation: 'manage_evolution_tables',
        role: role,
      );
    }
  }

  /// تهيئة البيانات الافتراضية الأولية إن لم تكن موجودة
  Future<void> _ensureInitialSeed(SharedPreferences prefs) async {
    final existingCatStr = prefs.getString(_categoriesKey);
    if (existingCatStr == null || existingCatStr.trim().isEmpty) {
      final initialCats = SeedTitanTableData.defaultCategories;
      await prefs.setString(
        _categoriesKey,
        jsonEncode(initialCats.map((c) => c.toMap()).toList()),
      );
    } else {
      try {
        final decoded = jsonDecode(existingCatStr) as List<dynamic>;
        final existingCats = decoded
            .map((m) => EvolutionCategory.fromMap(m as Map<String, dynamic>))
            .toList();
        bool changed = false;
        for (final defCat in SeedTitanTableData.defaultCategories) {
          if (!existingCats.any((c) => c.id == defCat.id)) {
            existingCats.add(defCat);
            changed = true;
          }
        }
        if (changed) {
          await prefs.setString(
            _categoriesKey,
            jsonEncode(existingCats.map((c) => c.toMap()).toList()),
          );
        }
      } catch (_) {}
    }

    final existingTableStr = prefs.getString(_tablesKey);
    if (existingTableStr == null || existingTableStr.trim().isEmpty) {
      final initialTables = SeedTitanTableData.defaultTables;
      await prefs.setString(
        _tablesKey,
        jsonEncode(initialTables.map((t) => t.toMap()).toList()),
      );
    } else {
      try {
        final decoded = jsonDecode(existingTableStr) as List<dynamic>;
        final existingTables = decoded
            .map((m) => EvolutionTable.fromMap(m as Map<String, dynamic>))
            .toList();
        bool changed = false;
        for (final defTable in SeedTitanTableData.defaultTables) {
          if (!existingTables.any((t) => t.id == defTable.id)) {
            existingTables.add(defTable);
            changed = true;
          }
        }
        if (changed) {
          await prefs.setString(
            _tablesKey,
            jsonEncode(existingTables.map((t) => t.toMap()).toList()),
          );
        }
      } catch (_) {}
    }
  }

  Future<List<EvolutionTable>> _readAllTablesUnchecked(
    SharedPreferences prefs,
  ) async {
    await _ensureInitialSeed(prefs);
    final str = prefs.getString(_tablesKey);
    if (str == null || str.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      return decoded
          .map((m) => EvolutionTable.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [EvolutionTableRepo] خطأ في فك الجداول: $e');
      return [];
    }
  }

  Future<List<EvolutionTableVersion>> _readAllVersions(
    SharedPreferences prefs,
  ) async {
    final str = prefs.getString(_versionsKey);
    if (str == null || str.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      return decoded
          .map((m) => EvolutionTableVersion.fromMap(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('⚠️ [EvolutionTableRepo] خطأ في فك إصدارات الجداول: $e');
      return [];
    }
  }

  Future<void> _writeAllVersions(
    SharedPreferences prefs,
    List<EvolutionTableVersion> versions,
  ) async {
    await prefs.setString(
      _versionsKey,
      jsonEncode(versions.map((v) => v.toMap()).toList()),
    );
  }

  @override
  Future<List<EvolutionCategory>> getCategories({
    bool includeInactive = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _ensureInitialSeed(prefs);

      final str = prefs.getString(_categoriesKey);
      if (str == null || str.trim().isEmpty) return [];

      final decoded = jsonDecode(str) as List<dynamic>;
      final list = decoded
          .map((m) => EvolutionCategory.fromMap(m as Map<String, dynamic>))
          .toList();

      if (includeInactive) return list;
      return list.where((c) => c.isActive).toList();
    } catch (e) {
      debugPrint('⚠️ [EvolutionTableRepo] خطأ في جلب الأقسام: $e');
      return [SeedTitanTableData.titanCategory];
    }
  }

  @override
  Future<void> saveCategory(EvolutionCategory category) async {
    await _assertOwnerRole();

    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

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
    bool permanent = false,
  }) async {
    await _assertOwnerRole();

    final prefs = await SharedPreferences.getInstance();
    final categories = await getCategories(includeInactive: true);
    categories.removeWhere((c) => c.id == categoryId);

    await prefs.setString(
      _categoriesKey,
      jsonEncode(categories.map((c) => c.toMap()).toList()),
    );
  }

  @override
  Future<List<EvolutionTable>> getAllTables() async {
    await _assertOwnerRole();
    final prefs = await SharedPreferences.getInstance();
    return _readAllTablesUnchecked(prefs);
  }

  @override
  Future<List<EvolutionTable>> getPublishedTables({
    String? categoryId,
    String? query,
    int? kingdomNumber,
    String? playerId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final workingTables = await _readAllTablesUnchecked(prefs);
    final allVersions = await _readAllVersions(prefs);

    final activeSnapshotsByTableId = <String, EvolutionTableVersion>{};
    for (final v in allVersions) {
      if (v.isActive) {
        final existing = activeSnapshotsByTableId[v.tableId];
        if (existing == null || v.versionNumber > existing.versionNumber) {
          activeSnapshotsByTableId[v.tableId] = v;
        }
      }
    }

    final effectiveKingdom =
        kingdomNumber ?? ActiveKingdomService.instance.activeKingdomNumber;
    final effectivePlayerId =
        playerId ??
        (_authService.isAuthenticated ? _authService.currentSession.userId : null);
    final isOwner =
        _authService.isAuthenticated &&
        _authService.currentSession.primaryRole == AppRole.owner;

    final result = <EvolutionTable>[];
    for (final table in workingTables) {
      if (table.status == EvolutionTableStatus.hidden ||
          table.status == EvolutionTableStatus.archived) {
        continue;
      }

      final activeSnap = activeSnapshotsByTableId[table.id];
      final candidate = activeSnap != null
          ? activeSnap.snapshot
          : (table.isPublished ? table : null);
      if (candidate == null) continue;

      if (!isOwner &&
          !candidate.isTargetedFor(
            kingdomNumber: effectiveKingdom,
            playerId: effectivePlayerId,
          )) {
        continue;
      }
      result.add(candidate);
    }

    var list = result;
    if (categoryId != null && categoryId.isNotEmpty) {
      list = list.where((t) => t.categoryId == categoryId).toList();
    }

    if (query != null && query.trim().isNotEmpty) {
      final rawQ = query.trim().toLowerCase();
      final q = rawQ
          .replaceAll('لـ', '')
          .replaceAll('ل ', '')
          .replaceAll('ليفيل', 'ليفل')
          .trim();
      list = list.where((t) {
        final nameNorm = t.tableName
            .toLowerCase()
            .replaceAll('لـ', '')
            .replaceAll('ل ', '')
            .replaceAll('ليفيل', 'ليفل')
            .trim();
        return nameNorm.contains(q) ||
            t.tableName.toLowerCase().contains(rawQ) ||
            t.evolutionType.toLowerCase().contains(rawQ) ||
            (t.description?.toLowerCase().contains(rawQ) ?? false) ||
            t.keywords.any(
              (k) => k.toLowerCase().replaceAll('ليفيل', 'ليفل').contains(q),
            ) ||
            t.rates.any((r) => r.name.toLowerCase().contains(rawQ)) ||
            t.resources.any((r) => r.toLowerCase().contains(rawQ));
      }).toList();
    }

    return list;
  }

  @override
  Future<EvolutionTable?> getTableById(String tableId) async {
    final prefs = await SharedPreferences.getInstance();
    final tables = await _readAllTablesUnchecked(prefs);
    for (final t in tables) {
      if (t.id == tableId) return t;
    }
    return null;
  }

  @override
  Future<void> saveTable(EvolutionTable table) async {
    await _assertOwnerRole();

    final prefs = await SharedPreferences.getInstance();
    final tables = await _readAllTablesUnchecked(prefs);
    final index = tables.indexWhere((t) => t.id == table.id);

    final now = DateTime.now().toUtc();
    if (index >= 0) {
      final existing = tables[index];
      // الحفاظ على رقم الإصدار المنشور ولقطته النشطة عند حفظ مسودة تعديل جديدة
      tables[index] = table.copyWith(
        publishedVersion: math.max(
          table.publishedVersion,
          existing.publishedVersion,
        ),
        activePublishedVersionId:
            table.activePublishedVersionId ?? existing.activePublishedVersionId,
        contentVersion: existing.contentVersion + 1,
        updatedAt: now,
      );
    } else {
      tables.insert(0, table.copyWith(updatedAt: now));
    }

    await prefs.setString(
      _tablesKey,
      jsonEncode(tables.map((t) => t.toMap()).toList()),
    );
  }

  @override
  Future<void> updateTableStatus(
    String tableId,
    EvolutionTableStatus status,
  ) async {
    await _assertOwnerRole();

    if (status == EvolutionTableStatus.published) {
      await publishTableVersion(tableId);
      return;
    }

    final table = await getTableById(tableId);
    if (table == null) return;

    final updated = table.copyWith(
      status: status,
      archivedAt: status == EvolutionTableStatus.archived
          ? DateTime.now().toUtc()
          : null,
    );
    await saveTable(updated);
  }

  @override
  Future<void> deleteTable(String tableId, {bool permanent = false}) async {
    await _assertOwnerRole();

    if (permanent) {
      final prefs = await SharedPreferences.getInstance();
      final tables = await _readAllTablesUnchecked(prefs);
      tables.removeWhere((t) => t.id == tableId);
      await prefs.setString(
        _tablesKey,
        jsonEncode(tables.map((t) => t.toMap()).toList()),
      );
    } else {
      await updateTableStatus(tableId, EvolutionTableStatus.hidden);
    }
  }

  @override
  Future<EvolutionTableVersion> publishTableVersion(
    String tableId, {
    String? changelog,
  }) async {
    await _assertOwnerRole();

    final table = await getTableById(tableId);
    if (table == null) {
      throw StateError('تعذر العثور على الجدول ($tableId) لنشره.');
    }

    final errors = table.validateDefinition();
    if (errors.isNotEmpty) {
      throw ArgumentError(errors.join(' | '));
    }

    final prefs = await SharedPreferences.getInstance();
    final allVersions = await _readAllVersions(prefs);
    final existingForTable = allVersions
        .where((v) => v.tableId == tableId)
        .toList();
    final maxExistingVer = existingForTable.fold<int>(
      0,
      (prev, v) => v.versionNumber > prev ? v.versionNumber : prev,
    );
    final nextVersion = math.max(table.publishedVersion, maxExistingVer) + 1;

    final now = DateTime.now().toUtc();
    final versionId = 'ver_${tableId}_v$nextVersion';
    final frozenTable = table.copyWith(
      status: EvolutionTableStatus.published,
      publishedVersion: nextVersion,
      activePublishedVersionId: versionId,
      contentVersion: math.max(table.contentVersion, nextVersion),
      updatedAt: now,
    );

    final updatedVersions = allVersions
        .map((v) => v.tableId == tableId ? v.copyWith(isActive: false) : v)
        .toList();

    final newVersion = EvolutionTableVersion(
      id: versionId,
      tableId: tableId,
      versionNumber: nextVersion,
      snapshot: frozenTable,
      changelog: changelog,
      isActive: true,
      publishedBy: _authService.currentSession.userId,
      publishedAt: now,
    );
    updatedVersions.insert(0, newVersion);
    await _writeAllVersions(prefs, updatedVersions);

    await saveTable(frozenTable);
    return newVersion;
  }

  @override
  Future<List<EvolutionTableVersion>> getTableVersions(String tableId) async {
    final prefs = await SharedPreferences.getInstance();
    final allVersions = await _readAllVersions(prefs);
    final filtered = allVersions.where((v) => v.tableId == tableId).toList()
      ..sort((a, b) => b.versionNumber.compareTo(a.versionNumber));
    return filtered;
  }

  @override
  Future<EvolutionTableVersion?> getPublishedVersionSnapshot(
    String tableId, {
    int? versionNumber,
  }) async {
    final versions = await getTableVersions(tableId);
    if (versions.isEmpty) return null;
    if (versionNumber != null) {
      for (final v in versions) {
        if (v.versionNumber == versionNumber) return v;
      }
      return null;
    }
    for (final v in versions) {
      if (v.isActive) return v;
    }
    return versions.first;
  }

  @override
  Future<void> archiveTable(String tableId) async {
    await updateTableStatus(tableId, EvolutionTableStatus.archived);
  }

  /// استبدال الكاش المحلي ببيانات السحابة عند الجلب (داخلي)
  Future<void> cacheRemoteData({
    List<EvolutionCategory>? categories,
    List<EvolutionTable>? tables,
    List<EvolutionTableVersion>? versions,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (categories != null && categories.isNotEmpty) {
      await prefs.setString(
        _categoriesKey,
        jsonEncode(categories.map((c) => c.toMap()).toList()),
      );
    }
    if (tables != null && tables.isNotEmpty) {
      await prefs.setString(
        _tablesKey,
        jsonEncode(tables.map((t) => t.toMap()).toList()),
      );
    }
    if (versions != null && versions.isNotEmpty) {
      await _writeAllVersions(prefs, versions);
    }
  }
}

/// مستودع هجين (Online-First + Local Cache) لجداول التطوير
/// يربط شاشات Owner وحاسبة اللاعب بجداول Supabase عندما يتوفر الاتصال، مع كاش محلي آمن
class OfflineFirstEvolutionTableRepository implements EvolutionTableRepository {
  final LocalEvolutionTableRepository local;
  final SupabaseEvolutionTableRepository remote;

  OfflineFirstEvolutionTableRepository({
    LocalEvolutionTableRepository? localRepo,
    SupabaseEvolutionTableRepository? remoteRepo,
  }) : local = localRepo ?? LocalEvolutionTableRepository(),
       remote = remoteRepo ?? SupabaseEvolutionTableRepository();

  bool get _isCloudReady => remote.isAvailable;

  @override
  Future<List<EvolutionCategory>> getCategories({
    bool includeInactive = false,
  }) async {
    if (_isCloudReady) {
      try {
        final cloudCats = await remote.fetchCategories(
          includeInactive: includeInactive,
        );
        if (cloudCats.isNotEmpty) {
          await local.cacheRemoteData(categories: cloudCats);
          return cloudCats;
        }
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstEvoRepo] تعذر جلب الأقسام سحابياً: $e');
      }
    }
    return local.getCategories(includeInactive: includeInactive);
  }

  @override
  Future<void> saveCategory(EvolutionCategory category) async {
    await local.saveCategory(category);
    if (_isCloudReady) {
      try {
        await remote.upsertCategory(category);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstEvoRepo] تعذر رفع القسم سحابياً: $e');
      }
    }
  }

  @override
  Future<void> deleteCategory(
    String categoryId, {
    bool permanent = false,
  }) async {
    await local.deleteCategory(categoryId, permanent: permanent);
    if (_isCloudReady) {
      try {
        await remote.deleteCategory(categoryId);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstEvoRepo] تعذر حذف القسم سحابياً: $e');
      }
    }
  }

  @override
  Future<List<EvolutionTable>> getAllTables() async {
    final localTables = await local.getAllTables();
    if (_isCloudReady) {
      try {
        final cloudTables = await remote.fetchAllTables();
        if (cloudTables.isNotEmpty) {
          await local.cacheRemoteData(tables: cloudTables);
          return cloudTables;
        }
      } catch (e) {
        debugPrint(
          '⚠️ [OfflineFirstEvoRepo] تعذر جلب كافة الجداول سحابياً: $e',
        );
      }
    }
    return localTables;
  }

  @override
  Future<List<EvolutionTable>> getPublishedTables({
    String? categoryId,
    String? query,
    int? kingdomNumber,
    String? playerId,
  }) async {
    if (_isCloudReady) {
      try {
        final cloudPublished = await remote.fetchPublishedTables();
        if (cloudPublished.isNotEmpty) {
          await local.cacheRemoteData(tables: cloudPublished);
        }
      } catch (e) {
        debugPrint(
          '⚠️ [OfflineFirstEvoRepo] تعذر جلب الجداول المنشورة سحابياً: $e',
        );
      }
    }
    return local.getPublishedTables(
      categoryId: categoryId,
      query: query,
      kingdomNumber: kingdomNumber,
      playerId: playerId,
    );
  }

  @override
  Future<EvolutionTable?> getTableById(String tableId) {
    return local.getTableById(tableId);
  }

  @override
  Future<void> saveTable(EvolutionTable table) async {
    await local.saveTable(table);
    final updated = await local.getTableById(table.id) ?? table;
    if (_isCloudReady) {
      try {
        await remote.upsertTable(updated);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstEvoRepo] تعذر رفع الجدول سحابياً: $e');
      }
    }
  }

  @override
  Future<void> updateTableStatus(
    String tableId,
    EvolutionTableStatus status,
  ) async {
    await local.updateTableStatus(tableId, status);
    final updated = await local.getTableById(tableId);
    if (_isCloudReady && updated != null) {
      try {
        await remote.upsertTable(updated);
      } catch (e) {
        debugPrint(
          '⚠️ [OfflineFirstEvoRepo] تعذر تحديث حالة الجدول سحابياً: $e',
        );
      }
    }
  }

  @override
  Future<void> deleteTable(String tableId, {bool permanent = false}) async {
    await local.deleteTable(tableId, permanent: permanent);
    if (_isCloudReady) {
      try {
        if (permanent) {
          await remote.deleteTable(tableId);
        } else {
          final updated = await local.getTableById(tableId);
          if (updated != null) await remote.upsertTable(updated);
        }
      } catch (e) {
        debugPrint(
          '⚠️ [OfflineFirstEvoRepo] تعذر حذف/إخفاء الجدول سحابياً: $e',
        );
      }
    }
  }

  @override
  Future<EvolutionTableVersion> publishTableVersion(
    String tableId, {
    String? changelog,
  }) async {
    final ver = await local.publishTableVersion(tableId, changelog: changelog);
    if (_isCloudReady) {
      try {
        await remote.upsertTable(ver.snapshot);
        await remote.publishVersion(ver);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstEvoRepo] تعذر نشر الإصدار سحابياً: $e');
      }
    }
    return ver;
  }

  @override
  Future<List<EvolutionTableVersion>> getTableVersions(String tableId) async {
    if (_isCloudReady) {
      try {
        final cloudVers = await remote.fetchVersions(tableId);
        if (cloudVers.isNotEmpty) return cloudVers;
      } catch (_) {}
    }
    return local.getTableVersions(tableId);
  }

  @override
  Future<EvolutionTableVersion?> getPublishedVersionSnapshot(
    String tableId, {
    int? versionNumber,
  }) async {
    if (_isCloudReady) {
      try {
        final cloudVers = await remote.fetchVersions(tableId);
        if (cloudVers.isNotEmpty) {
          if (versionNumber != null) {
            for (final v in cloudVers) {
              if (v.versionNumber == versionNumber) return v;
            }
          } else {
            return cloudVers.firstWhere(
              (v) => v.isActive,
              orElse: () => cloudVers.first,
            );
          }
        }
      } catch (_) {}
    }
    return local.getPublishedVersionSnapshot(
      tableId,
      versionNumber: versionNumber,
    );
  }

  @override
  Future<void> archiveTable(String tableId) {
    return updateTableStatus(tableId, EvolutionTableStatus.archived);
  }
}
