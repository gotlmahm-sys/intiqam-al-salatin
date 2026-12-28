import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/supabase_config.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/unified_feature_models.dart';
import 'temporal_analysis_engine.dart';
import 'unified_feature_service.dart';

enum DynamicTableType { kingdom, opponent, comparison }

enum TablePublishStatus { draft, preview, published }

class DynamicTableColumnDef {
  final String id;
  final String featureKey;
  final String scopeKey;
  final String columnLabel;
  final int displayOrder;
  final double defaultMultiplier;
  final String aggregationType; // sum | avg | min | max | count
  final Set<String> editorUserIds;
  final Map<String, dynamic> columnPermissions;

  const DynamicTableColumnDef({
    required this.id,
    required this.featureKey,
    this.scopeKey = 'all',
    required this.columnLabel,
    required this.displayOrder,
    this.defaultMultiplier = 1.0,
    this.aggregationType = 'sum',
    this.editorUserIds = const {},
    this.columnPermissions = const {},
  });

  DynamicTableColumnDef copyWith({
    double? defaultMultiplier,
    Set<String>? editorUserIds,
    Map<String, dynamic>? columnPermissions,
  }) => DynamicTableColumnDef(
    id: id,
    featureKey: featureKey,
    scopeKey: scopeKey,
    columnLabel: columnLabel,
    displayOrder: displayOrder,
    defaultMultiplier: defaultMultiplier ?? this.defaultMultiplier,
    aggregationType: aggregationType,
    editorUserIds: editorUserIds ?? this.editorUserIds,
    columnPermissions: columnPermissions ?? this.columnPermissions,
  );
}

class DynamicWarTableDef {
  final String id;
  final String warId;
  final int kingdomNumber;
  final String name;
  final DynamicTableType tableType;
  final String? groupId;
  final int schemaVersion;
  final TablePublishStatus publishStatus;
  final List<DynamicTableColumnDef> columns;
  final List<String> playerIds;
  final List<DynamicTableColumnDef> archivedColumns;

  const DynamicWarTableDef({
    required this.id,
    required this.warId,
    required this.kingdomNumber,
    required this.name,
    required this.tableType,
    this.groupId,
    this.schemaVersion = 1,
    this.publishStatus = TablePublishStatus.draft,
    required this.columns,
    this.playerIds = const [],
    this.archivedColumns = const [],
  });

  DynamicWarTableDef copyWith({
    int? schemaVersion,
    TablePublishStatus? publishStatus,
    List<DynamicTableColumnDef>? columns,
    List<DynamicTableColumnDef>? archivedColumns,
  }) => DynamicWarTableDef(
    id: id,
    warId: warId,
    kingdomNumber: kingdomNumber,
    name: name,
    tableType: tableType,
    groupId: groupId,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    publishStatus: publishStatus ?? this.publishStatus,
    columns: columns ?? this.columns,
    playerIds: playerIds,
    archivedColumns: archivedColumns ?? this.archivedColumns,
  );
}

class OpponentCellEntry {
  final String id;
  final int entrySeq;
  final String warId;
  final String opponentId;
  final String opponentName;
  final String tableId;
  final String columnId;
  final String featureKey;
  final String scopeKey;
  final double rawInputValue;
  final double appliedMultiplier;
  final double canonicalValue;
  final String canonicalUnit;
  final String entryKind; // original | correction
  final String? supersedesEntryId;
  final String reviewStatus; // pending | approved | conflict
  final String syncStatus; // pending | synced | failed | conflict
  final String actorUserId;
  final String actorName;
  final String confidenceLevel; // confirmed | estimated
  final String? sourceNote;
  final DateTime recordedAtUtc;

  const OpponentCellEntry({
    required this.id,
    required this.entrySeq,
    required this.warId,
    required this.opponentId,
    required this.opponentName,
    required this.tableId,
    required this.columnId,
    required this.featureKey,
    this.scopeKey = 'all',
    required this.rawInputValue,
    required this.appliedMultiplier,
    required this.canonicalValue,
    required this.canonicalUnit,
    this.entryKind = 'original',
    this.supersedesEntryId,
    this.reviewStatus = 'approved',
    this.syncStatus = 'pending',
    required this.actorUserId,
    required this.actorName,
    this.confidenceLevel = 'confirmed',
    this.sourceNote,
    required this.recordedAtUtc,
  });

  OpponentCellEntry copyWith({String? reviewStatus, String? syncStatus}) =>
      OpponentCellEntry(
        id: id,
        entrySeq: entrySeq,
        warId: warId,
        opponentId: opponentId,
        opponentName: opponentName,
        tableId: tableId,
        columnId: columnId,
        featureKey: featureKey,
        scopeKey: scopeKey,
        rawInputValue: rawInputValue,
        appliedMultiplier: appliedMultiplier,
        canonicalValue: canonicalValue,
        canonicalUnit: canonicalUnit,
        entryKind: entryKind,
        supersedesEntryId: supersedesEntryId,
        reviewStatus: reviewStatus ?? this.reviewStatus,
        syncStatus: syncStatus ?? this.syncStatus,
        actorUserId: actorUserId,
        actorName: actorName,
        confidenceLevel: confidenceLevel,
        sourceNote: sourceNote,
        recordedAtUtc: recordedAtUtc,
      );
}

class OpponentCellCurrentState {
  final OpponentCellEntry? latestEntry;
  final OpponentCellEntry? approvedEntry;
  final bool hasConflict;
  final List<OpponentCellEntry> history;

  const OpponentCellCurrentState({
    required this.latestEntry,
    required this.approvedEntry,
    required this.hasConflict,
    required this.history,
  });
}

class PlayerOpponentLink {
  final String id;
  final String warId;
  final String kingdomPlayerId;
  final String kingdomPlayerName;
  final String opponentId;
  final String opponentName;

  const PlayerOpponentLink({
    required this.id,
    required this.warId,
    required this.kingdomPlayerId,
    required this.kingdomPlayerName,
    required this.opponentId,
    required this.opponentName,
  });
}

class StatTemplateDef {
  final String id;
  final String name;
  final String folderName;
  final String warType;
  final String featureKey;
  final String comparisonMode; // player_vs_player | player_vs_group | group_vs_group | kingdom_vs_opponent
  final String metric; // current | delta | rate | projected

  const StatTemplateDef({
    required this.id,
    required this.name,
    this.folderName = 'عام',
    this.warType = 'kingdom_war',
    required this.featureKey,
    this.comparisonMode = 'player_vs_player',
    this.metric = 'current',
  });
}

class StatComparisonResult {
  final String labelA;
  final double? valueA;
  final String labelB;
  final double? valueB;
  final double? diff;
  final String? note;

  const StatComparisonResult({
    required this.labelA,
    required this.valueA,
    required this.labelB,
    required this.valueB,
    this.diff,
    this.note,
  });
}

/// تعريف مجموعة لاعبي المملكة أو الخصم (قابلة للتعديل والحذف أثناء الحرب)
class WarGroupDef {
  final String id;
  final String warId;
  final String name;
  final DynamicTableType sideType; // kingdom | opponent
  final List<String> memberNames;

  const WarGroupDef({
    required this.id,
    required this.warId,
    required this.name,
    required this.sideType,
    this.memberNames = const [],
  });

  WarGroupDef copyWith({String? name, List<String>? memberNames}) =>
      WarGroupDef(
        id: id,
        warId: warId,
        name: name ?? this.name,
        sideType: sideType,
        memberNames: memberNames ?? this.memberNames,
      );
}

/// عنصر دليل الخصوم (الاسم + UID + اسم المجموعة/القائمة)
class OpponentRosterMember {
  final String id;
  final String warId;
  final String displayName;
  final String uid;
  final String rosterGroupName;

  const OpponentRosterMember({
    required this.id,
    required this.warId,
    required this.displayName,
    required this.uid,
    this.rosterGroupName = 'قائمة الخصم الأساسية',
  });
}

/// اقتراح إحصائي جاهز للاستخدام بنقرة واحدة
class ReadyStatSuggestion {
  final String key;
  final String label;
  final String featureKey;
  final String metric; // current | delta | rate | max_min
  final int? windowMinutes;
  final String comparisonMode;
  final bool requiresResources;
  final bool requiresArmy;

  const ReadyStatSuggestion({
    required this.key,
    required this.label,
    required this.featureKey,
    required this.metric,
    this.windowMinutes,
    this.comparisonMode = 'player_vs_player',
    this.requiresResources = false,
    this.requiresArmy = false,
  });
}

/// خدمة مصمم الجداول الديناميكية وسجل الخصوم Append-Only والقوالب والتحليلات
class DynamicWarTablesService extends ChangeNotifier {
  static final DynamicWarTablesService instance = DynamicWarTablesService._();
  DynamicWarTablesService._();

  static const String _localStorageBaseKey = 'dynamic_war_tables_state_v1';
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final StorageScopeResolver _scopeResolver = StorageScopeResolver();
  final List<DynamicWarTableDef> _tables = [];
  final List<OpponentCellEntry> _opponentEntries = [];
  final List<PlayerOpponentLink> _links = [];
  final List<StatTemplateDef> _templates = [];
  final List<WarGroupDef> _groups = [];
  final List<OpponentRosterMember> _opponentRoster = [];
  int _seqCounter = 1;
  String? _lastSyncError;

  String? get lastSyncError => _lastSyncError;

  List<DynamicWarTableDef> get tables => List.unmodifiable(_tables);
  List<OpponentCellEntry> get opponentEntries =>
      List.unmodifiable(_opponentEntries);
  List<PlayerOpponentLink> get links => List.unmodifiable(_links);
  List<StatTemplateDef> get templates => List.unmodifiable(_templates);
  List<WarGroupDef> get groups => List.unmodifiable(_groups);
  List<OpponentRosterMember> opponentRosterForWar(String warId) =>
      _opponentRoster.where((r) => r.warId == warId).toList();

  void clearForTesting() {
    _tables.clear();
    _opponentEntries.clear();
    _links.clear();
    _opponentRoster.clear();
    _templates.clear();
    _groups.clear();
    _seqCounter = 1;
    _lastSyncError = null;
  }

  /// استرجاع الجداول والمجموعات والخصوم والروابط والقوالب من التخزين المحلي ثم Supabase
  Future<void> hydrate({
    required String warId,
    required int kingdomNumber,
    String? kingdomId,
  }) async {
    await _loadFromLocal(kingdomNumber: kingdomNumber);

    final effectiveKdId =
        kingdomId ?? ActiveKingdomService.instance.activeKingdomId;
    if (!SupabaseConfig.isConfigured ||
        SupabaseService.client == null ||
        effectiveKdId == null ||
        effectiveKdId.isEmpty) {
      notifyListeners();
      return;
    }

    final client = SupabaseService.client!;
    try {
      // 1. Groups
      final grpRows = await client
          .from('coordinator_player_groups')
          .select()
          .eq('kingdom_id', effectiveKdId);
      for (final raw in List<Map<String, dynamic>>.from(grpRows)) {
        final id = raw['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final rowWarId = raw['war_id']?.toString() ?? warId;
        final sideRaw = raw['side_type']?.toString() ?? 'kingdom';
        final side = sideRaw == 'opponent'
            ? DynamicTableType.opponent
            : DynamicTableType.kingdom;
        final memberNames = (raw['member_names_json'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();
        final loaded = WarGroupDef(
          id: id,
          warId: rowWarId,
          name: raw['name']?.toString() ?? 'مجموعة',
          sideType: side,
          memberNames: memberNames,
        );
        final idx = _groups.indexWhere((g) => g.id == id);
        if (idx >= 0) {
          _groups[idx] = loaded;
        } else {
          _groups.add(loaded);
        }
      }

      // 2. Custom tables
      final tblRows = await client
          .from('coordinator_custom_tables')
          .select()
          .eq('kingdom_id', effectiveKdId)
          .eq('war_id', warId);
      for (final raw in List<Map<String, dynamic>>.from(tblRows)) {
        final id = raw['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final colsRaw = raw['columns_json'] as List<dynamic>? ?? const [];
        final cols = colsRaw.whereType<Map>().map((c) {
          return DynamicTableColumnDef(
            id: c['id']?.toString() ?? 'col',
            featureKey: c['feature_key']?.toString() ?? 'gold_count',
            scopeKey: c['scope_key']?.toString() ?? 'all',
            columnLabel: c['column_label']?.toString() ?? '',
            displayOrder: (c['display_order'] as num?)?.toInt() ?? 0,
            defaultMultiplier:
                (c['default_multiplier'] as num?)?.toDouble() ?? 1.0,
            aggregationType: c['aggregation_type']?.toString() ?? 'sum',
          );
        }).toList();
        final typeRaw = raw['table_type']?.toString() ?? 'kingdom';
        final tType = DynamicTableType.values.firstWhere(
          (e) => e.name == typeRaw,
          orElse: () => DynamicTableType.kingdom,
        );
        final pubRaw = raw['publish_status']?.toString() ?? 'draft';
        final pub = TablePublishStatus.values.firstWhere(
          (e) => e.name == pubRaw,
          orElse: () => TablePublishStatus.draft,
        );
        final loaded = DynamicWarTableDef(
          id: id,
          warId: raw['war_id']?.toString() ?? warId,
          kingdomNumber: kingdomNumber,
          name: raw['name']?.toString() ?? raw['title']?.toString() ?? 'جدول',
          tableType: tType,
          groupId: raw['group_id']?.toString(),
          schemaVersion: (raw['schema_version'] as num?)?.toInt() ?? 1,
          publishStatus: pub,
          columns: cols,
        );
        final idx = _tables.indexWhere((t) => t.id == id);
        if (idx >= 0) {
          _tables[idx] = loaded;
        } else {
          _tables.add(loaded);
        }
      }

      // 3. Opponent directory & cell entries
      final dirRows = await client
          .from('war_opponents_directory')
          .select()
          .eq('kingdom_id', effectiveKdId);
      for (final raw in List<Map<String, dynamic>>.from(dirRows)) {
        final id = raw['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final member = OpponentRosterMember(
          id: id,
          warId: warId,
          displayName: raw['display_name']?.toString() ?? '',
          uid: raw['opponent_uid']?.toString() ?? '',
          rosterGroupName:
              raw['roster_group_name']?.toString() ?? 'قائمة الخصم الأساسية',
        );
        final idx = _opponentRoster.indexWhere((r) => r.id == id);
        if (idx >= 0) {
          _opponentRoster[idx] = member;
        } else {
          _opponentRoster.add(member);
        }
      }

      final entryRows = await client
          .from('war_opponent_entries')
          .select()
          .eq('war_id', warId);
      for (final raw in List<Map<String, dynamic>>.from(entryRows)) {
        final id = raw['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final loaded = OpponentCellEntry(
          id: id,
          entrySeq: (raw['entry_seq'] as num?)?.toInt() ?? _seqCounter++,
          warId: raw['war_id']?.toString() ?? warId,
          opponentId: raw['opponent_id']?.toString() ?? '',
          opponentName: raw['opponent_id']?.toString() ?? '',
          tableId: raw['table_id']?.toString() ?? '',
          columnId: raw['column_id']?.toString() ?? 'default',
          featureKey: raw['feature_key']?.toString() ?? 'gold_count',
          scopeKey: raw['scope_key']?.toString() ?? 'all',
          rawInputValue: (raw['raw_input_value'] as num?)?.toDouble() ?? 0,
          appliedMultiplier:
              (raw['applied_multiplier'] as num?)?.toDouble() ?? 1,
          canonicalValue: (raw['canonical_value'] as num?)?.toDouble() ?? 0,
          canonicalUnit: raw['canonical_unit']?.toString() ?? 'unit',
          entryKind: raw['entry_kind']?.toString() ?? 'original',
          supersedesEntryId: raw['supersedes_entry_id']?.toString(),
          reviewStatus: raw['review_status']?.toString() ?? 'approved',
          syncStatus: 'synced',
          actorUserId: raw['actor_user_id']?.toString() ?? '',
          actorName: '',
          confidenceLevel: raw['confidence']?.toString() ?? 'estimated',
          sourceNote: raw['notes']?.toString(),
          recordedAtUtc:
              DateTime.tryParse(raw['recorded_at_utc']?.toString() ?? '') ??
              DateTime.now().toUtc(),
        );
        final idx = _opponentEntries.indexWhere((e) => e.id == id);
        if (idx >= 0) {
          _opponentEntries[idx] = loaded;
        } else {
          _opponentEntries.add(loaded);
        }
      }

      // 4. Player-Opponent Links
      final linkRows = await client
          .from('war_player_opponent_links')
          .select()
          .eq('kingdom_id', effectiveKdId)
          .eq('war_id', warId);
      for (final raw in List<Map<String, dynamic>>.from(linkRows)) {
        final id = raw['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final loaded = PlayerOpponentLink(
          id: id,
          warId: raw['war_id']?.toString() ?? warId,
          kingdomPlayerId: raw['kingdom_player_id']?.toString() ?? '',
          kingdomPlayerName: raw['kingdom_player_id']?.toString() ?? '',
          opponentId: raw['opponent_id']?.toString() ?? '',
          opponentName: raw['opponent_id']?.toString() ?? '',
        );
        final idx = _links.indexWhere((l) => l.id == id);
        if (idx >= 0) {
          _links[idx] = loaded;
        } else {
          _links.add(loaded);
        }
      }

      _lastSyncError = null;
      await _persistToLocal(kingdomNumber: kingdomNumber);
    } catch (e) {
      _lastSyncError = 'تعذر تحديث الجداول والمجموعات سحابياً: $e';
    }
    notifyListeners();
  }

  /// إعادة محاولة مزامنة إدخالات الخصوم التي فشلت أثناء عدم الاتصال
  Future<int> retryFailedOpponentEntries({int? kingdomNumber}) async {
    if (!SupabaseConfig.isConfigured || SupabaseService.client == null) {
      return 0;
    }
    int retried = 0;
    for (var i = 0; i < _opponentEntries.length; i++) {
      final entry = _opponentEntries[i];
      if (entry.syncStatus != 'failed') continue;
      try {
        await SupabaseService.client!.rpc(
          'submit_opponent_cell_entry',
          params: {
            'p_war_id': entry.warId,
            'p_opponent_id': entry.opponentId,
            'p_table_id': _uuidPattern.hasMatch(entry.tableId)
                ? entry.tableId
                : null,
            'p_column_id': entry.columnId,
            'p_feature_key': entry.featureKey,
            'p_scope_key': entry.scopeKey,
            'p_raw_input_value': entry.rawInputValue,
            'p_applied_multiplier': entry.appliedMultiplier,
            'p_entry_kind': entry.entryKind,
            'p_supersedes_entry_id': ?entry.supersedesEntryId,
            'p_conflict_window_seconds': 60,
          },
        );
        _opponentEntries[i] = entry.copyWith(syncStatus: 'synced');
        retried++;
      } catch (_) {}
    }
    if (retried > 0) {
      await _persistToLocal(kingdomNumber: kingdomNumber);
      notifyListeners();
    }
    return retried;
  }

  Future<void> _persistToLocal({
    int? kingdomNumber,
    bool strict = false,
  }) async {
    try {
      final kd =
          kingdomNumber ??
          ActiveKingdomService.instance.activeKingdomNumber ??
          1205;
      final payload = {
        'seq': _seqCounter,
        'groups': _groups
            .map(
              (g) => {
                'id': g.id,
                'war_id': g.warId,
                'name': g.name,
                'side_type': g.sideType.name,
                'member_names': g.memberNames,
              },
            )
            .toList(),
        'tables': _tables
            .map(
              (t) => {
                'id': t.id,
                'war_id': t.warId,
                'kingdom_number': t.kingdomNumber,
                'name': t.name,
                'table_type': t.tableType.name,
                'group_id': t.groupId,
                'player_ids': t.playerIds,
                'schema_version': t.schemaVersion,
                'publish_status': t.publishStatus.name,
                'columns': t.columns
                    .map(
                      (c) => {
                        'id': c.id,
                        'feature_key': c.featureKey,
                        'scope_key': c.scopeKey,
                        'column_label': c.columnLabel,
                        'display_order': c.displayOrder,
                        'default_multiplier': c.defaultMultiplier,
                        'aggregation_type': c.aggregationType,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
        'opponent_entries': _opponentEntries
            .map(
              (e) => {
                'id': e.id,
                'entry_seq': e.entrySeq,
                'war_id': e.warId,
                'opponent_id': e.opponentId,
                'opponent_name': e.opponentName,
                'table_id': e.tableId,
                'column_id': e.columnId,
                'feature_key': e.featureKey,
                'scope_key': e.scopeKey,
                'raw_input_value': e.rawInputValue,
                'applied_multiplier': e.appliedMultiplier,
                'canonical_value': e.canonicalValue,
                'canonical_unit': e.canonicalUnit,
                'entry_kind': e.entryKind,
                'supersedes_entry_id': e.supersedesEntryId,
                'review_status': e.reviewStatus,
                'sync_status': e.syncStatus,
                'actor_user_id': e.actorUserId,
                'actor_name': e.actorName,
                'confidence_level': e.confidenceLevel,
                'source_note': e.sourceNote,
                'recorded_at_utc': e.recordedAtUtc.toIso8601String(),
              },
            )
            .toList(),
        'links': _links
            .map(
              (l) => {
                'id': l.id,
                'war_id': l.warId,
                'kingdom_player_id': l.kingdomPlayerId,
                'kingdom_player_name': l.kingdomPlayerName,
                'opponent_id': l.opponentId,
                'opponent_name': l.opponentName,
              },
            )
            .toList(),
        'templates': _templates
            .map(
              (tpl) => {
                'id': tpl.id,
                'name': tpl.name,
                'folder_name': tpl.folderName,
                'war_type': tpl.warType,
                'feature_key': tpl.featureKey,
                'comparison_mode': tpl.comparisonMode,
                'metric': tpl.metric,
              },
            )
            .toList(),
        'opponent_roster': _opponentRoster
            .map(
              (r) => {
                'id': r.id,
                'war_id': r.warId,
                'display_name': r.displayName,
                'uid': r.uid,
                'roster_group_name': r.rosterGroupName,
              },
            )
            .toList(),
      };
      final encoded = jsonEncode(payload);
      final prefs = await SharedPreferences.getInstance();
      await _scopeResolver.writeScopedKingdomString(
        prefs,
        _localStorageBaseKey,
        encoded,
        kingdomNumber: kd,
      );
    } catch (_) {
      if (strict) rethrow;
    }
  }

  Future<void> _loadFromLocal({int? kingdomNumber}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final kd =
          kingdomNumber ??
          ActiveKingdomService.instance.activeKingdomNumber ??
          1205;
      final raw = await _scopeResolver.readScopedKingdomString(
        prefs,
        _localStorageBaseKey,
        kingdomNumber: kd,
      );
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _seqCounter = (data['seq'] as num?)?.toInt() ?? _seqCounter;

      _groups
        ..clear()
        ..addAll(
          (data['groups'] as List<dynamic>? ?? []).whereType<Map>().map(
            (g) => WarGroupDef(
              id: g['id']?.toString() ?? '',
              warId: g['war_id']?.toString() ?? '',
              name: g['name']?.toString() ?? '',
              sideType: g['side_type']?.toString() == 'opponent'
                  ? DynamicTableType.opponent
                  : DynamicTableType.kingdom,
              memberNames: (g['member_names'] as List<dynamic>? ?? [])
                  .map((e) => e.toString())
                  .toList(),
            ),
          ),
        );

      _tables
        ..clear()
        ..addAll(
          (data['tables'] as List<dynamic>? ?? []).whereType<Map>().map(
            (t) => DynamicWarTableDef(
              id: t['id']?.toString() ?? '',
              warId: t['war_id']?.toString() ?? '',
              kingdomNumber: (t['kingdom_number'] as num?)?.toInt() ?? kd,
              name: t['name']?.toString() ?? '',
              tableType: DynamicTableType.values.firstWhere(
                (e) => e.name == t['table_type']?.toString(),
                orElse: () => DynamicTableType.kingdom,
              ),
              groupId: t['group_id']?.toString(),
              playerIds: List<String>.from(t['player_ids'] ?? const []),
              schemaVersion: (t['schema_version'] as num?)?.toInt() ?? 1,
              publishStatus: TablePublishStatus.values.firstWhere(
                (e) => e.name == t['publish_status']?.toString(),
                orElse: () => TablePublishStatus.draft,
              ),
              columns: (t['columns'] as List<dynamic>? ?? [])
                  .whereType<Map>()
                  .map(
                    (c) => DynamicTableColumnDef(
                      id: c['id']?.toString() ?? '',
                      featureKey: c['feature_key']?.toString() ?? '',
                      scopeKey: c['scope_key']?.toString() ?? 'all',
                      columnLabel: c['column_label']?.toString() ?? '',
                      displayOrder: (c['display_order'] as num?)?.toInt() ?? 0,
                      defaultMultiplier:
                          (c['default_multiplier'] as num?)?.toDouble() ?? 1.0,
                      aggregationType:
                          c['aggregation_type']?.toString() ?? 'sum',
                    ),
                  )
                  .toList(),
            ),
          ),
        );

      _opponentEntries
        ..clear()
        ..addAll(
          (data['opponent_entries'] as List<dynamic>? ?? [])
              .whereType<Map>()
              .map(
                (e) => OpponentCellEntry(
                  id: e['id']?.toString() ?? '',
                  entrySeq: (e['entry_seq'] as num?)?.toInt() ?? 0,
                  warId: e['war_id']?.toString() ?? '',
                  opponentId: e['opponent_id']?.toString() ?? '',
                  opponentName: e['opponent_name']?.toString() ?? '',
                  tableId: e['table_id']?.toString() ?? '',
                  columnId: e['column_id']?.toString() ?? 'default',
                  featureKey: e['feature_key']?.toString() ?? 'gold_count',
                  scopeKey: e['scope_key']?.toString() ?? 'all',
                  rawInputValue:
                      (e['raw_input_value'] as num?)?.toDouble() ?? 0,
                  appliedMultiplier:
                      (e['applied_multiplier'] as num?)?.toDouble() ?? 1,
                  canonicalValue:
                      (e['canonical_value'] as num?)?.toDouble() ?? 0,
                  canonicalUnit: e['canonical_unit']?.toString() ?? 'unit',
                  entryKind: e['entry_kind']?.toString() ?? 'original',
                  supersedesEntryId: e['supersedes_entry_id']?.toString(),
                  reviewStatus: e['review_status']?.toString() ?? 'approved',
                  syncStatus: e['sync_status']?.toString() ?? 'pending',
                  actorUserId: e['actor_user_id']?.toString() ?? '',
                  actorName: e['actor_name']?.toString() ?? '',
                  confidenceLevel:
                      e['confidence_level']?.toString() ?? 'estimated',
                  sourceNote: e['source_note']?.toString(),
                  recordedAtUtc:
                      DateTime.tryParse(
                        e['recorded_at_utc']?.toString() ?? '',
                      ) ??
                      DateTime.now().toUtc(),
                ),
              ),
        );

      _links
        ..clear()
        ..addAll(
          (data['links'] as List<dynamic>? ?? []).whereType<Map>().map(
            (l) => PlayerOpponentLink(
              id: l['id']?.toString() ?? '',
              warId: l['war_id']?.toString() ?? '',
              kingdomPlayerId: l['kingdom_player_id']?.toString() ?? '',
              kingdomPlayerName: l['kingdom_player_name']?.toString() ?? '',
              opponentId: l['opponent_id']?.toString() ?? '',
              opponentName: l['opponent_name']?.toString() ?? '',
            ),
          ),
        );

      _templates
        ..clear()
        ..addAll(
          (data['templates'] as List<dynamic>? ?? []).whereType<Map>().map(
            (tpl) => StatTemplateDef(
              id: tpl['id']?.toString() ?? '',
              name: tpl['name']?.toString() ?? '',
              folderName: tpl['folder_name']?.toString() ?? 'عام',
              warType: tpl['war_type']?.toString() ?? 'kingdom_war',
              featureKey: tpl['feature_key']?.toString() ?? 'gold_count',
              comparisonMode:
                  tpl['comparison_mode']?.toString() ?? 'player_vs_player',
              metric: tpl['metric']?.toString() ?? 'current',
            ),
          ),
        );

      _opponentRoster
        ..clear()
        ..addAll(
          (data['opponent_roster'] as List<dynamic>? ?? [])
              .whereType<Map>()
              .map(
                (r) => OpponentRosterMember(
                  id: r['id']?.toString() ?? '',
                  warId: r['war_id']?.toString() ?? '',
                  displayName: r['display_name']?.toString() ?? '',
                  uid: r['uid']?.toString() ?? '',
                  rosterGroupName:
                      r['roster_group_name']?.toString() ??
                      'قائمة الخصم الأساسية',
                ),
              ),
        );
    } catch (_) {}
  }

  /// إنشاء جدول ديناميكي بأعمدة مشتقة حصراً من Feature Registry
  Future<void> saveRosterTemplate({
    required String warId,
    required int kingdom,
    required String name,
    required List<String> ids,
    required List<String> keys,
    String? editId,
  }) async {
    if (ids.isEmpty ||
        keys.isEmpty ||
        name.trim().isEmpty ||
        keys.toSet().length != keys.length) {
      throw ArgumentError('بيانات الجدول غير مكتملة');
    }
    final columns = <DynamicTableColumnDef>[];
    for (final key in keys) {
      final spec = UnifiedFeatureService.instance.getSpec(key);
      if (spec == null || !spec.supportsTableColumnForWar('kingdom_war')) {
        throw ArgumentError(key);
      }
      columns.add(
        DynamicTableColumnDef(
          id: 'col_$key',
          featureKey: key,
          columnLabel: spec.displayName,
          displayOrder: columns.length,
        ),
      );
    }
    final index = _tables.indexWhere(
      (t) =>
          t.id == editId &&
          t.kingdomNumber == kingdom &&
          t.warId == warId &&
          t.tableType == DynamicTableType.kingdom,
    );
    if (editId != null && index < 0) {
      throw StateError('هذا الجدول غير متاح للتعديل');
    }
    final old = index < 0 ? null : _tables[index];
    final next = DynamicWarTableDef(
      id: editId ?? 'roster_${DateTime.now().microsecondsSinceEpoch}',
      warId: warId,
      kingdomNumber: kingdom,
      name: name.trim(),
      tableType: DynamicTableType.kingdom,
      columns: columns,
      playerIds: ids.toSet().toList(),
      schemaVersion: (old?.schemaVersion ?? 0) + 1,
      publishStatus: old?.publishStatus ?? TablePublishStatus.draft,
    );
    if (index < 0) {
      _tables.insert(0, next);
    } else {
      _tables[index] = next;
    }
    try {
      await _persistToLocal(kingdomNumber: kingdom, strict: true);
    } catch (_) {
      if (old == null) {
        _tables.remove(next);
      } else {
        _tables[index] = old;
      }
      rethrow;
    }
    notifyListeners();
  }

  Future<DynamicWarTableDef> createTable({
    required String warId,
    required int kingdomNumber,
    required String name,
    required DynamicTableType tableType,
    String warType = 'kingdom_war',
    String? groupId,
    required List<DynamicTableColumnDef> columns,
  }) async {
    final featureSvc = UnifiedFeatureService.instance;
    for (final col in columns) {
      final spec = featureSvc.getSpec(col.featureKey);
      if (spec == null || !spec.supportsTableColumnForWar(warType)) {
        throw ArgumentError(
          'الميزة (${col.featureKey}) غير جاهزة أو لا تدعم الأعمدة في نوع الحرب ($warType).',
        );
      }
    }

    final table = DynamicWarTableDef(
      id: 'dwt_${DateTime.now().microsecondsSinceEpoch}',
      warId: warId,
      kingdomNumber: kingdomNumber,
      name: name,
      tableType: tableType,
      groupId: groupId,
      columns: List.of(columns)
        ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder)),
    );
    _tables.insert(0, table);

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final kdId = ActiveKingdomService.instance.activeKingdomId;
      final coordId = SupabaseAuthService.instance.currentSession.userId;
      if (kdId != null && kdId.isNotEmpty) {
        try {
          await SupabaseService.client!
              .from('coordinator_custom_tables')
              .insert({
                'kingdom_id': kdId,
                if (_uuidPattern.hasMatch(coordId)) 'coordinator_id': coordId,
                if (groupId != null && _uuidPattern.hasMatch(groupId))
                  'group_id': groupId,
                'war_id': warId,
                'title': name,
                'name': name,
                'table_type': tableType.name,
                'schema_version': table.schemaVersion,
                'publish_status': table.publishStatus.name,
                'columns_json': columns
                    .map(
                      (c) => {
                        'id': c.id,
                        'feature_key': c.featureKey,
                        'scope_key': c.scopeKey,
                        'column_label': c.columnLabel,
                        'display_order': c.displayOrder,
                        'default_multiplier': c.defaultMultiplier,
                      },
                    )
                    .toList(),
              });
        } catch (e) {
          _lastSyncError = 'تم حفظ الجدول محلياً وتعذرت المزامنة السحابية.';
        }
      }
    }

    await _persistToLocal(kingdomNumber: kingdomNumber);
    notifyListeners();
    return table;
  }

  /// تحديث المعامل الافتراضي للعمود (يؤثر على الإدخالات الجديدة فقط ولا يغير التاريخ)
  void updateColumnDefaultMultiplier({
    required String tableId,
    required String columnId,
    required double newDefaultMultiplier,
  }) {
    final idx = _tables.indexWhere((t) => t.id == tableId);
    if (idx < 0) return;
    final t = _tables[idx];
    final nextCols = t.columns
        .map(
          (c) => c.id == columnId
              ? c.copyWith(defaultMultiplier: newDefaultMultiplier)
              : c,
        )
        .toList();
    _tables[idx] = DynamicWarTableDef(
      id: t.id,
      warId: t.warId,
      kingdomNumber: t.kingdomNumber,
      name: t.name,
      tableType: t.tableType,
      groupId: t.groupId,
      columns: nextCols,
    );
    notifyListeners();
  }

  /// التحقق الصارم من صلاحية العمود (Deny by Default + Explicit Deny Override)
  bool canActorPerformColumnOp({
    required DynamicWarTableDef table,
    required DynamicTableColumnDef column,
    required String actorUserId,
    required String operation,
    bool isCoordinatorOrManager = false,
    DateTime? nowUtc,
  }) {
    if (actorUserId.isEmpty) return false;
    final now = (nowUtc ?? DateTime.now()).toUtc();

    final usersMap = column.columnPermissions['users'];
    final userGrant = usersMap is Map ? usersMap[actorUserId] : null;
    if (userGrant is Map) {
      final revoked = userGrant['revoked'] == true;
      final explicitDeny = userGrant['explicit_deny'] == true;
      final expRaw = userGrant['expires_at']?.toString();
      final exp = expRaw != null ? DateTime.tryParse(expRaw)?.toUtc() : null;
      final active = !revoked && (exp == null || exp.isAfter(now));
      if (active && explicitDeny) {
        return false;
      }
      if (active && !explicitDeny) {
        final allowed = switch (operation) {
          'view' => userGrant['can_view'] == true,
          'insert' => userGrant['can_insert'] == true,
          'edit_own' => userGrant['can_edit_own'] == true,
          'edit_others' => userGrant['can_edit_others'] == true,
          'review' => userGrant['can_review_approve'] == true,
          'manage' => userGrant['can_manage_permissions'] == true,
          _ => false,
        };
        if (allowed) return true;
      }
    }

    if (isCoordinatorOrManager) return true;

    // التوافق مع editorUserIds للتفويض السريع بالإدخال/التعديل الذاتي فقط
    if ((operation == 'view' ||
            operation == 'insert' ||
            operation == 'edit_own') &&
        column.editorUserIds.contains(actorUserId)) {
      return true;
    }

    return false;
  }

  /// إرجاع الأعمدة المرئية فقط للمستخدم (إخفاء الأعمدة غير المصرح بها للمساعدين تمامًا)
  List<DynamicTableColumnDef> visibleColumnsForActor({
    required DynamicWarTableDef table,
    required String actorUserId,
    bool isCoordinatorOrManager = false,
    DateTime? nowUtc,
  }) {
    if (isCoordinatorOrManager) return table.columns;
    return table.columns
        .where(
          (col) => canActorPerformColumnOp(
            table: table,
            column: col,
            actorUserId: actorUserId,
            operation: 'view',
            isCoordinatorOrManager: false,
            nowUtc: nowUtc,
          ),
        )
        .toList();
  }

  /// تحديث حالة النشر للجدول (Draft / Preview / Published) مع رفع schemaVersion عند النشر
  void setTablePublishStatus({
    required String tableId,
    required TablePublishStatus status,
  }) {
    final idx = _tables.indexWhere((t) => t.id == tableId);
    if (idx < 0) return;
    final t = _tables[idx];
    final nextVersion =
        status == TablePublishStatus.published && t.publishStatus != status
        ? t.schemaVersion + 1
        : t.schemaVersion;
    _tables[idx] = t.copyWith(
      publishStatus: status,
      schemaVersion: nextVersion,
    );
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      SupabaseService.client!
          .from('coordinator_custom_tables')
          .update({
            'publish_status': status.name,
            'schema_version': nextVersion,
          })
          .eq('war_id', t.warId)
          .eq('name', t.name)
          .then((_) {}, onError: (_) {});
    }
    notifyListeners();
  }

  /// أرشفة عمود مع الحفاظ على تاريخ الإدخالات السابقة ورفع إصدار المخطط
  void archiveTableColumn({required String tableId, required String columnId}) {
    final idx = _tables.indexWhere((t) => t.id == tableId);
    if (idx < 0) return;
    final t = _tables[idx];
    final colIdx = t.columns.indexWhere((c) => c.id == columnId);
    if (colIdx < 0) return;
    final removed = t.columns[colIdx];
    final remaining = List.of(t.columns)..removeAt(colIdx);
    _tables[idx] = t.copyWith(
      columns: remaining,
      archivedColumns: [...t.archivedColumns, removed],
      schemaVersion: t.schemaVersion + 1,
    );
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      SupabaseService.client!
          .from('coordinator_custom_tables')
          .update({
            'schema_version': t.schemaVersion + 1,
            'archived_columns_json': [...t.archivedColumns, removed]
                .map(
                  (c) => {
                    'id': c.id,
                    'feature_key': c.featureKey,
                    'column_label': c.columnLabel,
                  },
                )
                .toList(),
          })
          .eq('war_id', t.warId)
          .eq('name', t.name)
          .then((_) {}, onError: (_) {});
    }
    notifyListeners();
  }

  /// إدخال خلية خصم (Append-Only) مع حفظ المعامل وقت الإدخال وكشف التعارض
  Future<OpponentCellEntry> submitOpponentCellEntry({
    required String warId,
    required String opponentId,
    required String opponentName,
    required String tableId,
    required String columnId,
    required double rawInputValue,
    double? overrideMultiplier,
    required String actorUserId,
    required String actorName,
    bool isCoordinatorOrManager = false,
    String entryKind = 'original',
    String? supersedesEntryId,
    int conflictWindowSeconds = 60,
    String confidenceLevel = 'confirmed',
    String? sourceNote,
    DateTime? recordedAtUtc,
  }) async {
    final table = _tables.firstWhere(
      (t) => t.id == tableId,
      orElse: () => throw ArgumentError('الجدول غير موجود.'),
    );
    final col = table.columns.firstWhere(
      (c) => c.id == columnId,
      orElse: () => throw ArgumentError('العمود غير موجود.'),
    );

    final isCorrection = entryKind == 'correction' && supersedesEntryId != null;
    final requiredOp = isCorrection
        ? (_opponentEntries.any(
                (e) =>
                    e.id == supersedesEntryId && e.actorUserId == actorUserId,
              )
              ? 'edit_own'
              : 'edit_others')
        : 'insert';

    final now = (recordedAtUtc ?? DateTime.now()).toUtc();
    final hasColGrant = canActorPerformColumnOp(
      table: table,
      column: col,
      actorUserId: actorUserId,
      operation: requiredOp,
      isCoordinatorOrManager: isCoordinatorOrManager,
      nowUtc: now,
    );
    if (!hasColGrant) {
      throw UnauthorizedOperationException(
        operation: 'submit_opponent_cell_entry',
        message:
            'غير مصرح لك بعملية ($requiredOp) على هذا العمود (${col.columnLabel}).',
      );
    }

    final spec = UnifiedFeatureService.instance.getSpec(col.featureKey)!;
    final mult = overrideMultiplier ?? col.defaultMultiplier;
    final canonical = rawInputValue * mult;
    if (spec.minValue != null && canonical < spec.minValue!) {
      throw ArgumentError('القيمة أقل من الحد المسموح (${spec.minValue}).');
    }
    if (spec.maxValue != null && canonical > spec.maxValue!) {
      throw ArgumentError('القيمة تتجاوز الحد المسموح (${spec.maxValue}).');
    }

    final currentState = getOpponentCellState(
      opponentId: opponentId,
      columnId: columnId,
    );
    var reviewStatus = 'approved';
    if (entryKind == 'original' && currentState.latestEntry != null) {
      final prev = currentState.latestEntry!;
      final gapSec = now.difference(prev.recordedAtUtc).inSeconds.abs();
      if (gapSec <= conflictWindowSeconds &&
          prev.actorUserId != actorUserId &&
          prev.canonicalValue != canonical) {
        reviewStatus = 'conflict';
      }
    }

    final entry = OpponentCellEntry(
      id: 'oce_${_seqCounter}_${now.microsecondsSinceEpoch}',
      entrySeq: _seqCounter++,
      warId: warId,
      opponentId: opponentId,
      opponentName: opponentName,
      tableId: tableId,
      columnId: columnId,
      featureKey: col.featureKey,
      scopeKey: col.scopeKey,
      rawInputValue: rawInputValue,
      appliedMultiplier: mult,
      canonicalValue: canonical,
      canonicalUnit: spec.canonicalUnit,
      entryKind: entryKind,
      supersedesEntryId: supersedesEntryId,
      reviewStatus: reviewStatus,
      actorUserId: actorUserId,
      actorName: actorName,
      confidenceLevel: confidenceLevel,
      sourceNote: sourceNote,
      recordedAtUtc: now,
    );
    _opponentEntries.add(entry);

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      try {
        await SupabaseService.client!.rpc(
          'submit_opponent_cell_entry',
          params: {
            'p_war_id': warId,
            'p_opponent_id': opponentId,
            'p_table_id': tableId,
            'p_column_id': columnId,
            'p_feature_key': col.featureKey,
            'p_scope_key': col.scopeKey,
            'p_raw_input_value': rawInputValue,
            'p_applied_multiplier': mult,
            'p_entry_kind': entryKind,
            'p_supersedes_entry_id': ?supersedesEntryId,
            'p_conflict_window_seconds': conflictWindowSeconds,
          },
        );
        final idx = _opponentEntries.indexWhere((e) => e.id == entry.id);
        if (idx >= 0) {
          _opponentEntries[idx] = _opponentEntries[idx].copyWith(
            syncStatus: reviewStatus == 'conflict' ? 'conflict' : 'synced',
          );
        }
      } catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('forbidden') ||
            msg.contains('unauthorized') ||
            msg.contains('overflow') ||
            msg.contains('minimum') ||
            msg.contains('maximum')) {
          _opponentEntries.removeLast();
          rethrow;
        }
        final idx = _opponentEntries.indexWhere((e) => e.id == entry.id);
        if (idx >= 0) {
          _opponentEntries[idx] = _opponentEntries[idx].copyWith(
            syncStatus: 'failed',
          );
        }
      }
    }

    await _persistToLocal();
    notifyListeners();
    return _opponentEntries.firstWhere(
      (e) => e.id == entry.id,
      orElse: () => entry,
    );
  }

  /// اعتماد أو تصحيح خلية متعارضة بواسطة المنسق
  void approveOpponentEntry({required String entryId}) {
    final idx = _opponentEntries.indexWhere((e) => e.id == entryId);
    if (idx < 0) return;
    _opponentEntries[idx] = _opponentEntries[idx].copyWith(
      reviewStatus: 'approved',
    );
    notifyListeners();
  }

  /// الترتيب الحتمي: recorded_at_utc DESC, entry_seq DESC, id DESC
  OpponentCellCurrentState getOpponentCellState({
    required String opponentId,
    required String columnId,
  }) {
    final history =
        _opponentEntries
            .where((e) => e.opponentId == opponentId && e.columnId == columnId)
            .toList()
          ..sort((a, b) {
            final t = b.recordedAtUtc.compareTo(a.recordedAtUtc);
            if (t != 0) return t;
            final s = b.entrySeq.compareTo(a.entrySeq);
            if (s != 0) return s;
            return b.id.compareTo(a.id);
          });

    if (history.isEmpty) {
      return const OpponentCellCurrentState(
        latestEntry: null,
        approvedEntry: null,
        hasConflict: false,
        history: [],
      );
    }

    final latest = history.first;
    final approved =
        history.where((e) => e.reviewStatus == 'approved').isNotEmpty
        ? history.firstWhere((e) => e.reviewStatus == 'approved')
        : null;
    final hasConflict = latest.reviewStatus == 'conflict';

    return OpponentCellCurrentState(
      latestEntry: latest,
      approvedEntry: approved,
      hasConflict: hasConflict,
      history: history,
    );
  }

  // ---------------------------------------------------------------------------
  // ربط لاعب المملكة بلاعب الخصم وتشغيل القوالب والمقارنات
  // ---------------------------------------------------------------------------
  void linkPlayerToOpponent({
    required String warId,
    required String kingdomPlayerId,
    required String kingdomPlayerName,
    required String opponentId,
    required String opponentName,
  }) {
    _links.removeWhere(
      (l) =>
          l.warId == warId &&
          l.kingdomPlayerId == kingdomPlayerId &&
          l.opponentId == opponentId,
    );
    _links.add(
      PlayerOpponentLink(
        id: 'lnk_${DateTime.now().microsecondsSinceEpoch}',
        warId: warId,
        kingdomPlayerId: kingdomPlayerId,
        kingdomPlayerName: kingdomPlayerName,
        opponentId: opponentId,
        opponentName: opponentName,
      ),
    );
    _persistToLocal();
    final kdId = ActiveKingdomService.instance.activeKingdomId;
    if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        kdId != null &&
        _uuidPattern.hasMatch(kdId) &&
        _uuidPattern.hasMatch(kingdomPlayerId) &&
        _uuidPattern.hasMatch(opponentId)) {
      SupabaseService.client!
          .from('war_player_opponent_links')
          .upsert({
            'war_id': warId,
            'kingdom_id': kdId,
            'kingdom_player_id': kingdomPlayerId,
            'opponent_id': opponentId,
          })
          .then((_) {})
          .catchError((_) {});
    }
    notifyListeners();
  }

  StatTemplateDef createStatTemplate({
    required String name,
    String folderName = 'عام',
    String warType = 'kingdom_war',
    required String featureKey,
    String comparisonMode = 'player_vs_player',
    String metric = 'current',
  }) {
    final spec = UnifiedFeatureService.instance.getSpec(featureKey);
    if (spec == null ||
        !spec.isBackendReady ||
        !spec.compatibleWarTypes.contains(warType)) {
      throw ArgumentError(
        'المقياس المطلوب ($featureKey) غير مدعوم في نوع الحرب الحالي ($warType).',
      );
    }
    if (metric == 'rate' && spec.timeAnalysisProfile == 'rate_level') {
      throw ArgumentError(
        'لا يمكن حساب معدل استهلاك بالساعة لميزة ثابتة (${spec.displayName}).',
      );
    }

    final tpl = StatTemplateDef(
      id: 'st_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      folderName: folderName,
      warType: warType,
      featureKey: featureKey,
      comparisonMode: comparisonMode,
      metric: metric,
    );
    _templates.insert(0, tpl);
    _persistToLocal();
    final kdId = ActiveKingdomService.instance.activeKingdomId;
    final actorId = SupabaseAuthService.instance.currentSession.userId;
    if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        kdId != null &&
        _uuidPattern.hasMatch(kdId) &&
        _uuidPattern.hasMatch(actorId)) {
      SupabaseService.client!
          .from('stat_templates')
          .insert({
            'kingdom_id': kdId,
            'created_by': actorId,
            'name': tpl.name,
            'war_type': tpl.warType,
            'folder_name': tpl.folderName,
            'comparison_mode': tpl.comparisonMode,
            'metric_keys': [tpl.featureKey],
          })
          .then((_) {})
          .catchError((_) {});
    }
    notifyListeners();
    return tpl;
  }

  /// إنشاء وتعديل وحذف المجموعات أثناء الحرب دون إتلاف السجلات التاريخية
  WarGroupDef createGroup({
    required String warId,
    required String name,
    required DynamicTableType sideType,
    List<String> memberNames = const [],
  }) {
    final g = WarGroupDef(
      id: 'grp_${DateTime.now().microsecondsSinceEpoch}',
      warId: warId,
      name: name.trim().isEmpty ? 'مجموعة جديدة' : name.trim(),
      sideType: sideType,
      memberNames: memberNames,
    );
    _groups.insert(0, g);
    _persistToLocal();
    _syncGroupToCloud(g);
    notifyListeners();
    return g;
  }

  void updateGroup({
    required String groupId,
    String? name,
    List<String>? memberNames,
  }) {
    final idx = _groups.indexWhere((g) => g.id == groupId);
    if (idx < 0) return;
    _groups[idx] = _groups[idx].copyWith(name: name, memberNames: memberNames);
    _persistToLocal();
    _syncGroupToCloud(_groups[idx]);
    notifyListeners();
  }

  void deleteGroup(String groupId) {
    _groups.removeWhere((g) => g.id == groupId);
    _persistToLocal();
    if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        _uuidPattern.hasMatch(groupId)) {
      SupabaseService.client!
          .from('coordinator_player_groups')
          .delete()
          .eq('id', groupId)
          .then((_) {})
          .catchError((_) {});
    }
    notifyListeners();
  }

  void _syncGroupToCloud(WarGroupDef group) {
    final kdId = ActiveKingdomService.instance.activeKingdomId;
    final actorId = SupabaseAuthService.instance.currentSession.userId;
    if (!SupabaseConfig.isConfigured ||
        SupabaseService.client == null ||
        kdId == null ||
        !_uuidPattern.hasMatch(kdId) ||
        !_uuidPattern.hasMatch(actorId)) {
      return;
    }
    final payload = <String, dynamic>{
      if (_uuidPattern.hasMatch(group.id)) 'id': group.id,
      'kingdom_id': kdId,
      'coordinator_id': actorId,
      'war_id': group.warId,
      'name': group.name,
      'side_type': group.sideType.name,
      'member_names_json': group.memberNames,
    };
    SupabaseService.client!
        .from('coordinator_player_groups')
        .upsert(payload)
        .then((_) {})
        .catchError((_) {});
  }

  void updateStatTemplate({
    required String templateId,
    String? name,
    String? featureKey,
    String? metric,
  }) {
    final idx = _templates.indexWhere((t) => t.id == templateId);
    if (idx < 0) return;
    final old = _templates[idx];
    _templates[idx] = StatTemplateDef(
      id: old.id,
      name: name ?? old.name,
      folderName: old.folderName,
      warType: old.warType,
      featureKey: featureKey ?? old.featureKey,
      comparisonMode: old.comparisonMode,
      metric: metric ?? old.metric,
    );
    notifyListeners();
  }

  /// تشغيل مقارنة لاعب المملكة مقابل لاعب الخصم باستخدام المحرك الزمني الموحد
  StatComparisonResult compareKingdomPlayerWithOpponent({
    required String featureKey,
    required String kingdomPlayerLabel,
    required List<FeatureAuditRecord> kingdomPlayerRecords,
    required String opponentLabel,
    required List<OpponentCellEntry> opponentRecords,
  }) {
    final spec = UnifiedFeatureService.instance.getSpec(featureKey)!;
    final kdRes = TemporalAnalysisEngine.analyze(
      spec: spec,
      records: kingdomPlayerRecords,
    );

    final oppAudit = opponentRecords
        .map(
          (e) => FeatureAuditRecord(
            id: e.id,
            entrySeq: e.entrySeq,
            ownerUserId: e.opponentId,
            ownerName: e.opponentName,
            actorUserId: e.actorUserId,
            actorName: e.actorName,
            kingdomNumber: 0,
            featureKey: e.featureKey,
            scopeKey: e.scopeKey,
            newValue: e.canonicalValue,
            rawInputValue: e.rawInputValue,
            appliedMultiplier: e.appliedMultiplier,
            canonicalUnit: e.canonicalUnit,
            contextType: FeatureContextType.war,
            warId: e.warId,
            recordedAtUtc: e.recordedAtUtc,
          ),
        )
        .toList();
    final oppRes = TemporalAnalysisEngine.analyze(
      spec: spec,
      records: oppAudit,
    );

    final diff = (kdRes.recordedValue != null && oppRes.recordedValue != null)
        ? kdRes.recordedValue! - oppRes.recordedValue!
        : null;
    return StatComparisonResult(
      labelA: kingdomPlayerLabel,
      valueA: kdRes.recordedValue,
      labelB: opponentLabel,
      valueB: oppRes.recordedValue,
      diff: diff,
      note: kdRes.unavailableReason ?? oppRes.unavailableReason,
    );
  }

  // ------------------------- Opponent Roster & 3 Ready Presets -------------------------

  static bool warSupportsResources(List<String> warFeatureKeys) {
    if (warFeatureKeys.isEmpty) return true;
    return warFeatureKeys.any(
      (k) =>
          k == 'player_resources' ||
          k == 'gold_count' ||
          k == 'resource_chests',
    );
  }

  static bool warSupportsArmy(List<String> warFeatureKeys) {
    if (warFeatureKeys.isEmpty) return true;
    return warFeatureKeys.any(
      (k) => k == 'player_troops' || k.startsWith('troop'),
    );
  }

  /// حفظ لاعب خصم (الاسم + UID + اسم القائمة) في الذاكرة و`war_opponents_directory`
  Future<OpponentRosterMember> saveOpponentRosterEntry({
    required String warId,
    required int kingdomNumber,
    int opponentKingdomNumber = 0,
    required String displayName,
    required String uid,
    String rosterGroupName = 'قائمة الخصم الأساسية',
    String? kingdomId,
  }) async {
    final trimmedName = displayName.trim();
    final trimmedUid = uid.trim();
    final groupLabel = rosterGroupName.trim().isEmpty
        ? 'قائمة الخصم الأساسية'
        : rosterGroupName.trim();
    final member = OpponentRosterMember(
      id: 'opp_r_${DateTime.now().microsecondsSinceEpoch}',
      warId: warId,
      displayName: trimmedName.isEmpty ? trimmedUid : trimmedName,
      uid: trimmedUid,
      rosterGroupName: groupLabel,
    );
    _opponentRoster.add(member);
    if (SupabaseConfig.isConfigured &&
        SupabaseService.client != null &&
        kingdomId != null &&
        kingdomId.isNotEmpty) {
      try {
        await SupabaseService.client!.from('war_opponents_directory').insert({
          'kingdom_id': kingdomId,
          'opponent_kingdom_number': opponentKingdomNumber,
          'display_name': member.displayName,
          'opponent_uid': member.uid,
          'roster_group_name': member.rosterGroupName,
        });
      } catch (_) {}
    }
    await _persistToLocal(kingdomNumber: kingdomNumber);
    notifyListeners();
    return member;
  }

  /// تقسيم قائمة الخصوم إلى مجموعات فرعية بنقرة واحدة
  WarGroupDef splitOpponentRosterIntoGroup({
    required String warId,
    required String groupName,
    required List<String> memberNames,
  }) {
    return createGroup(
      warId: warId,
      name: groupName,
      sideType: DynamicTableType.opponent,
      memberNames: memberNames,
    );
  }

  /// 1. قالب مجموعة المملكة الجاهز (بنقرة واحدة + مفلتر بميزات الحرب)
  Future<DynamicWarTableDef> applyKingdomGroupPreset({
    required String warId,
    required int kingdomNumber,
    required WarGroupDef group,
    List<String> warFeatureKeys = const [],
  }) async {
    final hasArmy = warSupportsArmy(warFeatureKeys);
    final hasRes = warSupportsResources(warFeatureKeys);
    final cols = <DynamicTableColumnDef>[];
    var order = 1;
    if (hasArmy) {
      cols.add(
        DynamicTableColumnDef(
          id: 'col_troop_total',
          featureKey: 'troop_total',
          columnLabel: 'إجمالي الجيش',
          displayOrder: order++,
          defaultMultiplier: 1000,
        ),
      );
    }
    if (hasRes) {
      cols.add(
        DynamicTableColumnDef(
          id: 'col_gold_count',
          featureKey: 'gold_count',
          columnLabel: 'الذهب',
          displayOrder: order++,
          defaultMultiplier: 1000000,
        ),
      );
    }
    if (cols.isEmpty) {
      cols.add(
        DynamicTableColumnDef(
          id: 'col_troop_total',
          featureKey: 'troop_total',
          columnLabel: 'إجمالي الجيش',
          displayOrder: 1,
          defaultMultiplier: 1000,
        ),
      );
    }
    return createTable(
      warId: warId,
      kingdomNumber: kingdomNumber,
      name: 'قالب مجموعة: ${group.name}',
      tableType: DynamicTableType.kingdom,
      columns: cols,
    );
  }

  /// 2. قالب الخصم الجاهز (الاسم/UID + الأعمدة المطلوبة المفلترة بميزات الحرب)
  Future<DynamicWarTableDef> applyOpponentPreset({
    required String warId,
    required int kingdomNumber,
    List<String> warFeatureKeys = const [],
  }) async {
    final hasArmy = warSupportsArmy(warFeatureKeys);
    final hasRes = warSupportsResources(warFeatureKeys);
    final cols = <DynamicTableColumnDef>[
      const DynamicTableColumnDef(
        id: 'col_opp_uid',
        featureKey: 'opponent_uid',
        columnLabel: 'UID الخصم',
        displayOrder: 1,
      ),
    ];
    var order = 2;
    if (hasArmy) {
      cols.add(
        DynamicTableColumnDef(
          id: 'col_opp_army',
          featureKey: 'troop_total',
          columnLabel: 'جيش الخصم',
          displayOrder: order++,
          defaultMultiplier: 1000,
        ),
      );
    }
    cols.add(
      DynamicTableColumnDef(
        id: 'col_opp_traits',
        featureKey: 'opponent_traits',
        columnLabel: 'الخاصيات (0–5)',
        displayOrder: order++,
      ),
    );
    cols.add(
      DynamicTableColumnDef(
        id: 'col_opp_super',
        featureKey: 'opponent_super',
        columnLabel: 'السوبر (د)',
        displayOrder: order++,
      ),
    );
    if (hasRes) {
      cols.add(
        DynamicTableColumnDef(
          id: 'col_opp_res',
          featureKey: 'gold_count',
          columnLabel: 'موارد الخصم',
          displayOrder: order++,
          defaultMultiplier: 1000000,
        ),
      );
    }
    return createTable(
      warId: warId,
      kingdomNumber: kingdomNumber,
      name: 'قالب الخصم الجاهز',
      tableType: DynamicTableType.opponent,
      columns: cols,
    );
  }

  /// 3. الاقتراحات الإحصائية الجاهزة (مفلترة تلقائياً حسب ميزات الحرب)
  static List<ReadyStatSuggestion> readyStatSuggestionsForWar(
    List<String> warFeatureKeys,
  ) {
    final hasArmy = warSupportsArmy(warFeatureKeys);
    final hasRes = warSupportsResources(warFeatureKeys);
    final all = <ReadyStatSuggestion>[
      if (hasArmy) ...[
        const ReadyStatSuggestion(
          key: 'current_army',
          label: 'العدد الحالي للجيش',
          featureKey: 'troop_total',
          metric: 'current',
          requiresArmy: true,
        ),
        const ReadyStatSuggestion(
          key: 'delta_army_last2',
          label: 'الفارق بين آخر إدخالين (جيش)',
          featureKey: 'troop_total',
          metric: 'delta',
          requiresArmy: true,
        ),
        const ReadyStatSuggestion(
          key: 'max_min_army',
          label: 'أعلى / أقل جيش',
          featureKey: 'troop_total',
          metric: 'max_min',
          requiresArmy: true,
        ),
      ],
      if (hasRes) ...[
        const ReadyStatSuggestion(
          key: 'burn_10m',
          label: 'متوسط الاستهلاك (10 دقائق)',
          featureKey: 'gold_count',
          metric: 'rate',
          windowMinutes: 10,
          requiresResources: true,
        ),
        const ReadyStatSuggestion(
          key: 'burn_20m',
          label: 'متوسط الاستهلاك (20 دقيقة)',
          featureKey: 'gold_count',
          metric: 'rate',
          windowMinutes: 20,
          requiresResources: true,
        ),
        const ReadyStatSuggestion(
          key: 'burn_60m',
          label: 'متوسط الاستهلاك (ساعة)',
          featureKey: 'gold_count',
          metric: 'rate',
          windowMinutes: 60,
          requiresResources: true,
        ),
        const ReadyStatSuggestion(
          key: 'max_min_consumption',
          label: 'أعلى / أقل استهلاك موارد',
          featureKey: 'gold_count',
          metric: 'max_min',
          requiresResources: true,
        ),
      ],
      ReadyStatSuggestion(
        key: 'compare_player_vs_player',
        label: 'مقارنة لاعب × لاعب',
        featureKey: hasArmy ? 'troop_total' : 'gold_count',
        metric: 'current',
        comparisonMode: 'player_vs_player',
      ),
      ReadyStatSuggestion(
        key: 'compare_group_vs_group',
        label: 'مقارنة مجموعة × مجموعة',
        featureKey: hasArmy ? 'troop_total' : 'gold_count',
        metric: 'current',
        comparisonMode: 'group_vs_group',
      ),
    ];
    return all;
  }

  /// تطبيق اقتراح إحصائي جاهز بنقرة واحدة
  StatTemplateDef applySuggestedStatPreset({
    required ReadyStatSuggestion suggestion,
    String warType = 'kingdom_war',
  }) {
    final tpl = StatTemplateDef(
      id: 'st_${DateTime.now().microsecondsSinceEpoch}',
      name: suggestion.label,
      folderName: 'اقتراحات جاهزة',
      warType: warType,
      featureKey: suggestion.featureKey,
      comparisonMode: suggestion.comparisonMode,
      metric: suggestion.metric,
    );
    _templates.insert(0, tpl);
    notifyListeners();
    return tpl;
  }
}
