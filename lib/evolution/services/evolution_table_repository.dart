import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/evolution_table_models.dart';
import 'seed_titan_table_data.dart';

/// واجهة مستودع جداول وأقسام التطوير
abstract class EvolutionTableRepository {
  Future<List<EvolutionCategory>> getCategories({bool includeInactive = false});
  Future<void> saveCategory(EvolutionCategory category, {AppRole? callerRole});
  Future<void> deleteCategory(
    String categoryId, {
    AppRole? callerRole,
    bool permanent = false,
  });

  Future<List<EvolutionTable>> getAllTables({AppRole? callerRole});
  Future<List<EvolutionTable>> getPublishedTables({
    String? categoryId,
    String? query,
  });
  Future<EvolutionTable?> getTableById(String tableId);
  Future<void> saveTable(EvolutionTable table, {AppRole? callerRole});
  Future<void> updateTableStatus(
    String tableId,
    EvolutionTableStatus status, {
    AppRole? callerRole,
  });
  Future<void> deleteTable(
    String tableId, {
    AppRole? callerRole,
    bool permanent = false,
  });
}

/// التنفيذ المحلي لمستودع جداول التطوير مع حراسة صلاحيات المالك والتخزين الدائم
class LocalEvolutionTableRepository implements EvolutionTableRepository {
  static const String _categoriesKey = 'evolution_categories_v1';
  static const String _tablesKey = 'evolution_tables_v1';

  final SupabaseAuthService _authService;

  LocalEvolutionTableRepository({SupabaseAuthService? authService})
    : _authService = authService ?? SupabaseAuthService.instance;

  /// حراسة صلاحيات المالك في طبقة البيانات [AI_RULES: §3 & REQ-48]
  Future<void> _assertOwnerRole(AppRole? overrideRole) async {
    final role = overrideRole ?? await _authService.getEffectiveRole();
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
  Future<void> saveCategory(
    EvolutionCategory category, {
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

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
  Future<List<EvolutionTable>> getAllTables({AppRole? callerRole}) async {
    await _assertOwnerRole(callerRole);

    final prefs = await SharedPreferences.getInstance();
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

  @override
  Future<List<EvolutionTable>> getPublishedTables({
    String? categoryId,
    String? query,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final str = prefs.getString(_tablesKey);
    if (str == null || str.trim().isEmpty) return [];

    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      var list = decoded
          .map((m) => EvolutionTable.fromMap(m as Map<String, dynamic>))
          .where((t) => t.isPublished)
          .toList();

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
    } catch (e) {
      debugPrint('⚠️ [EvolutionTableRepo] خطأ في جلب الجداول المنشورة: $e');
      return [];
    }
  }

  @override
  Future<EvolutionTable?> getTableById(String tableId) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final str = prefs.getString(_tablesKey);
    if (str == null || str.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      final match = decoded
          .map((m) => EvolutionTable.fromMap(m as Map<String, dynamic>))
          .firstWhere((t) => t.id == tableId, orElse: () => throw Exception());
      return match;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveTable(EvolutionTable table, {AppRole? callerRole}) async {
    await _assertOwnerRole(callerRole);

    final prefs = await SharedPreferences.getInstance();
    await _ensureInitialSeed(prefs);

    final tables = await getAllTables(callerRole: callerRole);
    final index = tables.indexWhere((t) => t.id == table.id);

    if (index >= 0) {
      tables[index] = table.copyWith(updatedAt: DateTime.now().toUtc());
    } else {
      tables.insert(0, table);
    }

    await prefs.setString(
      _tablesKey,
      jsonEncode(tables.map((t) => t.toMap()).toList()),
    );
  }

  @override
  Future<void> updateTableStatus(
    String tableId,
    EvolutionTableStatus status, {
    AppRole? callerRole,
  }) async {
    await _assertOwnerRole(callerRole);

    final table = await getTableById(tableId);
    if (table == null) return;

    final updated = table.copyWith(status: status);
    await saveTable(updated, callerRole: callerRole);
  }

  @override
  Future<void> deleteTable(
    String tableId, {
    AppRole? callerRole,
    bool permanent = false,
  }) async {
    await _assertOwnerRole(callerRole);

    if (permanent) {
      final prefs = await SharedPreferences.getInstance();
      await _ensureInitialSeed(prefs);
      final tables = await getAllTables(callerRole: callerRole);
      tables.removeWhere((t) => t.id == tableId);
      await prefs.setString(
        _tablesKey,
        jsonEncode(tables.map((t) => t.toMap()).toList()),
      );
    } else {
      // إخفاء الجدول لحماية البيانات التاريخية
      await updateTableStatus(
        tableId,
        EvolutionTableStatus.hidden,
        callerRole: callerRole,
      );
    }
  }
}
