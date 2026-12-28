import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../theme.dart';

/// تعريف قسم قابل للتخصيص داخل إعدادات العرض الموحدة للتبويب
class DisplaySectionSpec {
  final String key;
  final String label;
  final List<DisplayFieldSpec> fields;

  const DisplaySectionSpec({
    required this.key,
    required this.label,
    this.fields = const [],
  });
}

/// تعريف حقل أو فئة أو نوع قابل للإظهار/الإخفاء/المضاعف داخل قسم
class DisplayFieldSpec {
  final String key;
  final String label;
  final bool supportsMultiplier;

  const DisplayFieldSpec({
    required this.key,
    required this.label,
    this.supportsMultiplier = false,
  });
}

/// حالة إعدادات العرض لتبويب معين (منفصلة تماماً عن بيانات اللاعب)
class TabDisplayConfig {
  final List<String> sectionOrder;
  final Set<String> hiddenSections;
  final Set<String> hiddenFields;
  final Map<String, String> multipliers;
  final String? displayMode;

  const TabDisplayConfig({
    required this.sectionOrder,
    this.hiddenSections = const {},
    this.hiddenFields = const {},
    this.multipliers = const {},
    this.displayMode,
  });

  bool isSectionVisible(String key) => !hiddenSections.contains(key);
  bool isFieldVisible(String key) => !hiddenFields.contains(key);

  TabDisplayConfig copyWith({
    List<String>? sectionOrder,
    Set<String>? hiddenSections,
    Set<String>? hiddenFields,
    Map<String, String>? multipliers,
    String? displayMode,
  }) {
    return TabDisplayConfig(
      sectionOrder: sectionOrder ?? List<String>.from(this.sectionOrder),
      hiddenSections: hiddenSections ?? Set<String>.from(this.hiddenSections),
      hiddenFields: hiddenFields ?? Set<String>.from(this.hiddenFields),
      multipliers: multipliers ?? Map<String, String>.from(this.multipliers),
      displayMode: displayMode ?? this.displayMode,
    );
  }

  Map<String, dynamic> toMap() => {
        'section_order': sectionOrder,
        'hidden_sections': hiddenSections.toList(),
        'hidden_fields': hiddenFields.toList(),
        'multipliers': multipliers,
        if (displayMode != null) 'display_mode': displayMode,
      };

  factory TabDisplayConfig.fromMap(
    Map<String, dynamic> map, {
    required List<String> defaultOrder,
    String? defaultDisplayMode,
  }) {
    final rawOrder = (map['section_order'] as List?)
            ?.map((e) => e.toString())
            .where((e) => defaultOrder.contains(e))
            .toList() ??
        <String>[];
    for (final k in defaultOrder) {
      if (!rawOrder.contains(k)) rawOrder.add(k);
    }
    return TabDisplayConfig(
      sectionOrder: rawOrder,
      hiddenSections: (map['hidden_sections'] as List?)
              ?.map((e) => e.toString())
              .toSet() ??
          const {},
      hiddenFields: (map['hidden_fields'] as List?)
              ?.map((e) => e.toString())
              .toSet() ??
          const {},
      multipliers: (map['multipliers'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          ) ??
          const {},
      displayMode: map['display_mode']?.toString() ?? defaultDisplayMode,
    );
  }
}

/// إعداد محفوظ باسم للاعب وتبويب محدد
class NamedTabDisplayPreset {
  final String id;
  final String name;
  final TabDisplayConfig config;
  final DateTime updatedAtUtc;

  const NamedTabDisplayPreset({
    required this.id,
    required this.name,
    required this.config,
    required this.updatedAtUtc,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'config': config.toMap(),
        'updated_at_utc': updatedAtUtc.toIso8601String(),
      };

  factory NamedTabDisplayPreset.fromMap(
    Map<String, dynamic> map, {
    required List<String> defaultOrder,
    String? defaultDisplayMode,
  }) {
    return NamedTabDisplayPreset(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'إعداد محفوظ',
      config: TabDisplayConfig.fromMap(
        Map<String, dynamic>.from(map['config'] as Map? ?? const {}),
        defaultOrder: defaultOrder,
        defaultDisplayMode: defaultDisplayMode,
      ),
      updatedAtUtc:
          DateTime.tryParse(map['updated_at_utc']?.toString() ?? '') ??
              DateTime.now().toUtc(),
    );
  }
}

/// خدمة حفظ واستعادة إعدادات العرض والقوالب المسماة لكل لاعب ولكل تبويب
class TabDisplaySettingsService {
  TabDisplaySettingsService._();
  static final TabDisplaySettingsService instance =
      TabDisplaySettingsService._();

  final StorageScopeResolver _scope = StorageScopeResolver();

  Future<String> _configKey(String tabKey) async => _scope.buildKingdomKey(
        'tab_display_config_${tabKey}_v1',
        kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
      );

  Future<String> _presetsKey(String tabKey) async => _scope.buildKingdomKey(
        'tab_display_presets_${tabKey}_v1',
        kingdomNumber: ActiveKingdomService.instance.activeKingdomNumber,
      );

  Future<TabDisplayConfig> loadConfig({
    required String tabKey,
    required List<String> defaultOrder,
    String? defaultDisplayMode,
  }) async {
    // محاولة استرجاع التفضيلات من Supabase أولاً عند توفر جلسة متصلة
    try {
      final session = SupabaseAuthService.instance.currentSession;
      final client = SupabaseService.client;
      if (session.isAuthenticated &&
          client != null &&
          session.userId.isNotEmpty) {
        final kd = ActiveKingdomService.instance.activeKingdomNumber;
        var query = client
            .from('user_display_preferences')
            .select('config')
            .eq('user_id', session.userId)
            .eq('tab_key', tabKey);
        if (kd != null) {
          query = query.eq('kingdom_number', kd);
        }
        final row = await query.maybeSingle();
        if (row != null && row['config'] is Map) {
          final cfg = TabDisplayConfig.fromMap(
            Map<String, dynamic>.from(row['config'] as Map),
            defaultOrder: defaultOrder,
            defaultDisplayMode: defaultDisplayMode,
          );
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(await _configKey(tabKey), jsonEncode(cfg.toMap()));
          return cfg;
        }
      }
    } catch (_) {
      // Fallback إلى التخزين المحلي عند عدم اتصال السحابة أو قبل تطبيق migration
    }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _configKey(tabKey));
    if (raw == null || raw.isEmpty) {
      return TabDisplayConfig(
        sectionOrder: List<String>.from(defaultOrder),
        displayMode: defaultDisplayMode,
      );
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return TabDisplayConfig.fromMap(
        decoded,
        defaultOrder: defaultOrder,
        defaultDisplayMode: defaultDisplayMode,
      );
    } catch (_) {
      return TabDisplayConfig(
        sectionOrder: List<String>.from(defaultOrder),
        displayMode: defaultDisplayMode,
      );
    }
  }

  Future<void> saveConfig({
    required String tabKey,
    required TabDisplayConfig config,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _configKey(tabKey),
      jsonEncode(config.toMap()),
    );
    // مزامنة التفضيلات مع Supabase (أفضل جهد)
    try {
      final session = SupabaseAuthService.instance.currentSession;
      final client = SupabaseService.client;
      if (session.isAuthenticated &&
          client != null &&
          session.userId.isNotEmpty) {
        final kd = ActiveKingdomService.instance.activeKingdomNumber;
        await client.from('user_display_preferences').upsert(
          {
            'user_id': session.userId,
            'kingdom_number': kd,
            'tab_key': tabKey,
            'config': config.toMap(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'user_id,kingdom_number,tab_key',
        );
      }
    } catch (_) {}
  }

  Future<void> resetConfig({
    required String tabKey,
    required List<String> defaultOrder,
    String? defaultDisplayMode,
  }) async {
    await saveConfig(
      tabKey: tabKey,
      config: TabDisplayConfig(
        sectionOrder: List<String>.from(defaultOrder),
        displayMode: defaultDisplayMode,
      ),
    );
  }

  Future<List<NamedTabDisplayPreset>> loadPresets({
    required String tabKey,
    required List<String> defaultOrder,
    String? defaultDisplayMode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _presetsKey(tabKey));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map(
            (e) => NamedTabDisplayPreset.fromMap(
              Map<String, dynamic>.from(e),
              defaultOrder: defaultOrder,
              defaultDisplayMode: defaultDisplayMode,
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePreset({
    required String tabKey,
    required NamedTabDisplayPreset preset,
    required List<String> defaultOrder,
    String? defaultDisplayMode,
  }) async {
    final presets = await loadPresets(
      tabKey: tabKey,
      defaultOrder: defaultOrder,
      defaultDisplayMode: defaultDisplayMode,
    );
    presets.removeWhere((p) => p.id == preset.id);
    presets.insert(0, preset);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _presetsKey(tabKey),
      jsonEncode(presets.map((e) => e.toMap()).toList()),
    );
  }
}

/// نافذة إعدادات العرض الموحدة أعلى التبويب:
/// تدعم إظهار/إخفاء الأقسام والحقول، ترتيب العرض، طريقة العرض،
/// وحفظ/بحث/تطبيق/تعديل/نسخ/استعادة الإعدادات الافتراضية.
Future<TabDisplayConfig?> showUnifiedTabDisplaySettingsDialog({
  required BuildContext context,
  required String tabKey,
  required String tabTitle,
  required List<DisplaySectionSpec> sections,
  required TabDisplayConfig currentConfig,
  List<({String key, String label})>? displayModes,
  String? defaultDisplayMode,
}) async {
  final defaultOrder = sections.map((s) => s.key).toList();
  final sectionMap = {for (final s in sections) s.key: s};
  final service = TabDisplaySettingsService.instance;
  var presets = await service.loadPresets(
    tabKey: tabKey,
    defaultOrder: defaultOrder,
    defaultDisplayMode: defaultDisplayMode,
  );

  if (!context.mounted) return null;

  var draft = currentConfig.copyWith();
  var searchQuery = '';
  String? activePresetId;
  final expandedSections = <String>{};

  return showDialog<TabDisplayConfig>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) {
        final filteredPresets = presets.where((p) {
          if (searchQuery.trim().isEmpty) return true;
          return p.name.toLowerCase().contains(searchQuery.trim().toLowerCase());
        }).toList();

        Future<void> promptSavePreset({required bool asCopy}) async {
          final nameCtrl = TextEditingController(
            text: asCopy && activePresetId != null
                ? '${presets.firstWhere((p) => p.id == activePresetId).name} (نسخة)'
                : '',
          );
          final name = await showDialog<String>(
            context: ctx,
            builder: (nCtx) => AlertDialog(
              title: Text(
                asCopy ? 'حفظ نسخة باسم مختلف' : 'حفظ الإعدادات باسم',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              content: TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم الإعداد',
                  isDense: true,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(nCtx),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(nCtx, nameCtrl.text.trim()),
                  child: const Text('حفظ'),
                ),
              ],
            ),
          );
          if (name == null || name.isEmpty) return;
          final id = (!asCopy && activePresetId != null)
              ? activePresetId!
              : 'preset_${DateTime.now().microsecondsSinceEpoch}';
          final preset = NamedTabDisplayPreset(
            id: id,
            name: name,
            config: draft.copyWith(),
            updatedAtUtc: DateTime.now().toUtc(),
          );
          await service.savePreset(
            tabKey: tabKey,
            preset: preset,
            defaultOrder: defaultOrder,
            defaultDisplayMode: defaultDisplayMode,
          );
          presets = await service.loadPresets(
            tabKey: tabKey,
            defaultOrder: defaultOrder,
            defaultDisplayMode: defaultDisplayMode,
          );
          setDlg(() => activePresetId = id);
        }

        return AlertDialog(
          title: Text(
            'إعدادات العرض — $tabTitle',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // الإعدادات المحفوظة والبحث
                  const Text(
                    'الإعدادات المحفوظة',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'بحث في الإعدادات المحفوظة',
                      isDense: true,
                    ),
                    onChanged: (v) => setDlg(() => searchQuery = v),
                  ),
                  if (filteredPresets.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: filteredPresets.map((p) {
                        final selected = activePresetId == p.id;
                        return ChoiceChip(
                          label: Text(p.name, style: const TextStyle(fontSize: 11)),
                          selected: selected,
                          onSelected: (_) {
                            setDlg(() {
                              activePresetId = p.id;
                              draft = p.config.copyWith();
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      OutlinedButton(
                        onPressed: () => promptSavePreset(asCopy: false),
                        child: Text(
                          activePresetId != null ? 'تحديث المحفوظ' : 'حفظ باسم',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      if (activePresetId != null)
                        OutlinedButton(
                          onPressed: () => promptSavePreset(asCopy: true),
                          child: const Text(
                            'نسخة باسم مختلف',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      TextButton(
                        onPressed: () {
                          setDlg(() {
                            activePresetId = null;
                            draft = TabDisplayConfig(
                              sectionOrder: List<String>.from(defaultOrder),
                              displayMode: defaultDisplayMode,
                            );
                          });
                        },
                        child: const Text(
                          'استعادة الافتراضي',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  if (displayModes != null && displayModes.isNotEmpty) ...[
                    const Divider(height: 16),
                    const Text(
                      'طريقة العرض',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: displayModes.map((m) {
                        return ChoiceChip(
                          label: Text(m.label, style: const TextStyle(fontSize: 11)),
                          selected: draft.displayMode == m.key,
                          onSelected: (_) =>
                              setDlg(() => draft = draft.copyWith(displayMode: m.key)),
                        );
                      }).toList(),
                    ),
                  ],
                  const Divider(height: 16),
                  const Text(
                    'الأقسام والحقول والترتيب (الإخفاء لا يحذف البيانات)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  ...List.generate(draft.sectionOrder.length, (idx) {
                    final secKey = draft.sectionOrder[idx];
                    final spec = sectionMap[secKey];
                    if (spec == null) return const SizedBox.shrink();
                    final secVisible = draft.isSectionVisible(secKey);
                    final isExpanded = expandedSections.contains(secKey);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.lightBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: spec.fields.isEmpty
                                ? null
                                : () {
                                    setDlg(() {
                                      if (isExpanded) {
                                        expandedSections.remove(secKey);
                                      } else {
                                        expandedSections.add(secKey);
                                      }
                                    });
                                  },
                            child: Row(
                              children: [
                                if (spec.fields.isNotEmpty)
                                  Icon(
                                    isExpanded
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                    size: 18,
                                    color: AppColors.lightPrimary,
                                  ),
                                if (spec.fields.isNotEmpty)
                                  const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    spec.label,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_upward, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: idx == 0
                                      ? null
                                      : () {
                                          final next = List<String>.from(draft.sectionOrder);
                                          final item = next.removeAt(idx);
                                          next.insert(idx - 1, item);
                                          setDlg(() => draft = draft.copyWith(sectionOrder: next));
                                        },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_downward, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: idx == draft.sectionOrder.length - 1
                                      ? null
                                      : () {
                                          final next = List<String>.from(draft.sectionOrder);
                                          final item = next.removeAt(idx);
                                          next.insert(idx + 1, item);
                                          setDlg(() => draft = draft.copyWith(sectionOrder: next));
                                        },
                                ),
                                Switch(
                                  value: secVisible,
                                  onChanged: (v) {
                                    final next = Set<String>.from(draft.hiddenSections);
                                    if (v) {
                                      next.remove(secKey);
                                    } else {
                                      next.add(secKey);
                                    }
                                    setDlg(() => draft = draft.copyWith(hiddenSections: next));
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (spec.fields.isNotEmpty && secVisible && isExpanded)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: spec.fields.map((f) {
                                  final fVis = draft.isFieldVisible(f.key);
                                  return CheckboxListTile(
                                    dense: true,
                                    visualDensity: VisualDensity.compact,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      f.label,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    value: fVis,
                                    onChanged: (v) {
                                      final next = Set<String>.from(draft.hiddenFields);
                                      if (v == true) {
                                        next.remove(f.key);
                                      } else {
                                        next.add(f.key);
                                      }
                                      setDlg(() => draft = draft.copyWith(hiddenFields: next));
                                    },
                                  );
                                }).toList(),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                await service.saveConfig(tabKey: tabKey, config: draft);
                if (ctx.mounted) Navigator.pop(ctx, draft);
              },
              child: const Text('تطبيق الإعدادات'),
            ),
          ],
        );
      },
    ),
  );
}
