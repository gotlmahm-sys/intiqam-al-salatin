import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/player_profile_preferences.dart';

/// خدمة حفظ واستعادة تفضيلات وإعدادات وسجلات أقسام «بيانات اللاعب»
/// مقسمة حسب المستخدم والمملكة النشطة، وتحافظ على السجلات التاريخية عند التصفير أو تعديل الإعدادات.
class PlayerProfilePreferencesService {
  static final PlayerProfilePreferencesService instance =
      PlayerProfilePreferencesService._();
  PlayerProfilePreferencesService._();

  final StorageScopeResolver _scope = StorageScopeResolver();

  Future<String> _scopedKey(String base) async => _scope.buildKingdomKey(
        base,
        kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
      );

  // ---------------------------------------------------------------------------
  // 1. مضاعفات الموارد العادية والإعدادات المحفوظة والسجل الزمني (غير الحربي)
  // ---------------------------------------------------------------------------
  Future<Map<String, String>> getActiveResourceModes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('res_active_modes_v2'));
    if (raw == null || raw.isEmpty) {
      return {for (final r in kApprovedResources) r.key: '1'};
    }
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, v.toString()));
  }

  Future<void> saveActiveResourceModes(Map<String, String> modes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('res_active_modes_v2'),
      jsonEncode(modes),
    );
  }

  Future<void> resetActiveResourceModesTo1x() async {
    await saveActiveResourceModes({
      for (final r in kApprovedResources) r.key: '1',
    });
  }

  Future<List<ResourceMultiplierPreset>> getResourcePresets() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('res_presets_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => ResourceMultiplierPreset.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveResourcePreset(ResourceMultiplierPreset preset) async {
    final list = await getResourcePresets();
    list.removeWhere((p) => p.id == preset.id);
    list.insert(0, preset);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('res_presets_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  Future<List<ResourceHistoryEntry>> getResourceHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('res_history_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => ResourceHistoryEntry.fromMap(Map<String, dynamic>.from(e)))
        .where((e) => !e.isWarMeasurement)
        .toList();
  }

  Future<void> addResourceHistoryEntry(ResourceHistoryEntry entry) async {
    final list = await getResourceHistory();
    list.insert(0, entry);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('res_history_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. صناديق الموارد المخصصة، إعدادات مضاعفاتها، أعدادها، وسجلها
  // ---------------------------------------------------------------------------
  Future<List<CustomChestDefinition>> getCustomChests() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('custom_chests_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => CustomChestDefinition.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveCustomChests(List<CustomChestDefinition> chests) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('custom_chests_v2'),
      jsonEncode(chests.map((e) => e.toMap()).toList()),
    );
  }

  Future<Map<String, double>> getCustomChestCounts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('custom_chest_counts_v2'));
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0));
  }

  Future<void> saveCustomChestCounts(Map<String, double> counts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('custom_chest_counts_v2'),
      jsonEncode(counts),
    );
  }

  Future<List<ChestMultiplierPreset>> getChestPresets() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('chest_presets_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => ChestMultiplierPreset.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveChestPreset(ChestMultiplierPreset preset) async {
    final list = await getChestPresets();
    list.removeWhere((p) => p.id == preset.id);
    list.insert(0, preset);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('chest_presets_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  Future<List<ChestHistoryEntry>> getChestHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('chest_history_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => ChestHistoryEntry.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> addChestHistoryEntry(ChestHistoryEntry entry) async {
    final list = await getChestHistory();
    list.insert(0, entry);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('chest_history_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. التسريعات: إخفاء الفئات (مثل 1D) وسجل التسريعات
  // ---------------------------------------------------------------------------
  Future<Set<String>> getHiddenSpeedupTierKeys() async {
    final prefs = await SharedPreferences.getInstance();
    final list =
        prefs.getStringList(await _scopedKey('hidden_speedup_tiers_v2')) ??
        const [];
    return list.toSet();
  }

  Future<void> saveHiddenSpeedupTierKeys(Set<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      await _scopedKey('hidden_speedup_tiers_v2'),
      keys.toList(),
    );
  }

  Future<List<SpeedupHistoryEntry>> getSpeedupHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('speedup_history_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => SpeedupHistoryEntry.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> addSpeedupHistoryEntry(SpeedupHistoryEntry entry) async {
    final list = await getSpeedupHistory();
    list.insert(0, entry);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('speedup_history_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. الجيش: الترتيب والظهور والمضاعفات والإعدادات المحفوظة والسجل
  // ---------------------------------------------------------------------------
  Future<ArmyDisplaySettings> getArmySettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('army_display_settings_v2'));
    if (raw == null || raw.isEmpty) return ArmyDisplaySettings.defaults();
    return ArmyDisplaySettings.fromMap(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  Future<void> saveArmySettings(ArmyDisplaySettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('army_display_settings_v2'),
      jsonEncode(settings.toMap()),
    );
  }

  Future<List<ArmyPreset>> getArmyPresets() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('army_presets_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => ArmyPreset.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> saveArmyPreset(ArmyPreset preset) async {
    final list = await getArmyPresets();
    list.removeWhere((p) => p.id == preset.id);
    list.insert(0, preset);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('army_presets_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  Future<List<ArmyHistoryEntry>> getArmyHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('army_history_v2'));
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .whereType<Map>()
        .map((e) => ArmyHistoryEntry.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> addArmyHistoryEntry(ArmyHistoryEntry entry) async {
    final list = await getArmyHistory();
    list.insert(0, entry);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _scopedKey('army_history_v2'),
      jsonEncode(list.map((e) => e.toMap()).toList()),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. فصل الإدخال الخام والمضاعف في الجيش دون تغيير الأعداد الفعلية المحفوظة
  // ---------------------------------------------------------------------------
  Future<int> getDefaultArmyMultiplier() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(await _scopedKey('army_default_mult_v1')) ?? 1;
  }

  Future<void> saveDefaultArmyMultiplier(int multiplier) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(await _scopedKey('army_default_mult_v1'), multiplier);
  }

  /// kind -> subtype -> { 'raw': String, 'mult': int }
  Future<Map<String, Map<String, ({String rawInput, int multiplier})>>>
      getArmyRawEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _scopedKey('army_raw_entries_v1'));
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final out = <String, Map<String, ({String rawInput, int multiplier})>>{};
    decoded.forEach((kind, subMap) {
      if (subMap is Map) {
        out[kind] = {};
        subMap.forEach((sub, entry) {
          if (entry is Map) {
            out[kind]![sub.toString()] = (
              rawInput: entry['raw']?.toString() ?? '',
              multiplier: (entry['mult'] as num?)?.toInt() ?? 1,
            );
          }
        });
      }
    });
    return out;
  }

  Future<void> saveArmyRawEntries(
    Map<String, Map<String, ({String rawInput, int multiplier})>> entries,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = <String, dynamic>{};
    entries.forEach((kind, subMap) {
      encoded[kind] = {
        for (final e in subMap.entries)
          e.key: {'raw': e.value.rawInput, 'mult': e.value.multiplier},
      };
    });
    await prefs.setString(
      await _scopedKey('army_raw_entries_v1'),
      jsonEncode(encoded),
    );
  }
}
