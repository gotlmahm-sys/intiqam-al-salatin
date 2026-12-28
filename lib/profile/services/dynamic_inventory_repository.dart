import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../models/dynamic_inventory_engine.dart';

/// مستودع الحقيبة الديناميكية الموحد (G4):
/// يحفظ التعريفات المنشورة وأرصدة اللاعب المعزولة حسب الحساب والمملكة.
class DynamicInventoryRepository {
  static const _defsStorageKey = 'dynamic_inventory_published_defs_v1';
  static const _recordsBaseKey = 'dynamic_inventory_records_v1';

  final StorageScopeResolver _scopeResolver;

  DynamicInventoryRepository({StorageScopeResolver? scopeResolver})
      : _scopeResolver = scopeResolver ?? StorageScopeResolver();

  Future<List<DynamicInventoryItemDef>> getPublishedItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_defsStorageKey);
    final custom = <DynamicInventoryItemDef>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        for (final item in list) {
          final m = Map<String, dynamic>.from(item as Map);
          final tiers = (m['tiers'] as List<dynamic>? ?? const [])
              .map(
                (t) => DynamicInventoryTierDef.fromMap(
                  Map<String, dynamic>.from(t as Map),
                ),
              )
              .toList();
          final entryName = m['entry_type']?.toString() ?? 'directCount';
          final entryType = DynamicInventoryEntryType.values.firstWhere(
            (e) => e.name == entryName,
            orElse: () => DynamicInventoryEntryType.directCount,
          );
          custom.add(
            DynamicInventoryItemDef(
              itemKey: m['item_key']?.toString() ?? '',
              titleArabic: m['title_arabic']?.toString() ?? '',
              groupArabic: m['group_arabic']?.toString() ?? 'أخرى',
              entryType: entryType,
              unitArabic: m['unit_arabic']?.toString() ?? 'قطعة',
              tiers: tiers,
              isEnabled: m['is_enabled'] as bool? ?? true,
              displayOrder: (m['display_order'] as num?)?.toInt() ?? 100,
              calculatorLinked: m['calculator_linked'] as bool? ?? false,
            ),
          );
        }
      } catch (_) {}
    }

    final merged = <String, DynamicInventoryItemDef>{
      for (final d in kDefaultDynamicInventoryItems) d.itemKey: d,
      for (final c in custom)
        if (c.itemKey.isNotEmpty) c.itemKey: c,
    };
    return merged.values.where((e) => e.isEnabled).toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
  }

  Future<void> publishCustomItem(DynamicInventoryItemDef def) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getPublishedItems();
    final customOnly = current
        .where(
          (i) =>
              i.itemKey != def.itemKey &&
              !kDefaultDynamicInventoryItems.any(
                (d) => d.itemKey == i.itemKey,
              ),
        )
        .toList();
    customOnly.add(def);
    await prefs.setString(
      _defsStorageKey,
      jsonEncode(customOnly.map((e) => e.toMap()).toList()),
    );
  }

  Future<Map<String, PlayerDynamicInventoryRecord>> getAllRecords({
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKingdomKey(
      _recordsBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) {
        final m = Map<String, dynamic>.from(v as Map);
        final tierMap = <String, int?>{};
        if (m['tier_counts'] is Map) {
          for (final e in (m['tier_counts'] as Map).entries) {
            tierMap[e.key.toString()] = (e.value as num?)?.toInt();
          }
        }
        return MapEntry(
          k,
          PlayerDynamicInventoryRecord(
            itemKey: k,
            directCount: (m['direct_count'] as num?)?.toInt(),
            tierCounts: tierMap,
          ),
        );
      });
    } catch (_) {
      return {};
    }
  }

  Future<void> saveRecord(
    PlayerDynamicInventoryRecord record, {
    String? userId,
    int? kingdomNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKingdomKey(
      _recordsBaseKey,
      kingdomNumber: kingdomNumber,
      overrideUserId: userId,
    );
    final all = await getAllRecords(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    all[record.itemKey] = record;
    final serialized = all.map(
      (k, v) => MapEntry(k, {
        'direct_count': v.directCount,
        'tier_counts': v.tierCounts,
      }),
    );
    final ok = await prefs.setString(key, jsonEncode(serialized));
    if (!ok) {
      throw StateError('فشل حفظ بيانات الحقيبة الديناميكية.');
    }
  }
}
