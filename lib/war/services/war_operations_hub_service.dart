import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';

/// حالة موثوقية القيمة في جداول الخصم والإحصائيات
enum WarValueConfidence { confirmed, estimated, unverified, missing }

/// هوية لاعب خصم موحدة (UID اختياري؛ المعرف الداخلي ثابت عبر جميع جداول الخصم)
class OpponentRosterPlayer {
  final String opponentId;
  final String name;
  final String? uid;
  final Map<
    String,
    ({
      double? value,
      WarValueConfidence confidence,
      String source,
      DateTime updatedAtUtc,
    })
  >
  metrics;

  const OpponentRosterPlayer({
    required this.opponentId,
    required this.name,
    this.uid,
    this.metrics = const {},
  });

  Map<String, dynamic> toMap() => {
    'opponent_id': opponentId,
    'name': name,
    'uid': uid,
    'metrics': metrics.map(
      (k, v) => MapEntry(k, {
        'value': v.value,
        'confidence': v.confidence.name,
        'source': v.source,
        'updated_at_utc': v.updatedAtUtc.toUtc().toIso8601String(),
      }),
    ),
  };

  factory OpponentRosterPlayer.fromMap(Map<String, dynamic> map) {
    final rawMetrics = map['metrics'] as Map? ?? const {};
    final parsed =
        <
          String,
          ({
            double? value,
            WarValueConfidence confidence,
            String source,
            DateTime updatedAtUtc,
          })
        >{};
    rawMetrics.forEach((k, v) {
      if (v is Map) {
        parsed[k.toString()] = (
          value: (v['value'] as num?)?.toDouble(),
          confidence: WarValueConfidence.values.firstWhere(
            (e) => e.name == v['confidence'],
            orElse: () => WarValueConfidence.missing,
          ),
          source: v['source']?.toString() ?? 'manual',
          updatedAtUtc:
              DateTime.tryParse(v['updated_at_utc']?.toString() ?? '')
                  ?.toUtc() ??
              DateTime.now().toUtc(),
        );
      }
    });
    return OpponentRosterPlayer(
      opponentId: map['opponent_id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      uid: map['uid']?.toString(),
      metrics: parsed,
    );
  }
}

/// مسودة إدخال حرب محلية عند انقطاع الإنترنت (D-3B-03: غير معتمدة ولا تظهر للمنسق كمؤكدة)
class WarOfflineDraft {
  final String draftId;
  final String warId;
  final String playerId;
  final Map<String, dynamic> payload;
  final DateTime localCreatedAt;
  final bool isConfirmedByServer;
  final DateTime? serverConfirmedAtUtc;

  const WarOfflineDraft({
    required this.draftId,
    required this.warId,
    required this.playerId,
    required this.payload,
    required this.localCreatedAt,
    this.isConfirmedByServer = false,
    this.serverConfirmedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'draft_id': draftId,
    'war_id': warId,
    'player_id': playerId,
    'payload': payload,
    'local_created_at': localCreatedAt.toIso8601String(),
    'is_confirmed_by_server': isConfirmedByServer,
    'server_confirmed_at_utc': serverConfirmedAtUtc?.toUtc().toIso8601String(),
  };

  factory WarOfflineDraft.fromMap(Map<String, dynamic> map) => WarOfflineDraft(
    draftId: map['draft_id']?.toString() ?? '',
    warId: map['war_id']?.toString() ?? '',
    playerId: map['player_id']?.toString() ?? '',
    payload: Map<String, dynamic>.from(map['payload'] as Map? ?? const {}),
    localCreatedAt:
        DateTime.tryParse(map['local_created_at']?.toString() ?? '') ??
        DateTime.now(),
    isConfirmedByServer: map['is_confirmed_by_server'] as bool? ?? false,
    serverConfirmedAtUtc: map['server_confirmed_at_utc'] != null
        ? DateTime.tryParse(map['server_confirmed_at_utc'].toString())?.toUtc()
        : null,
  );
}

/// حالات عداد مسيرة الخصم المستقل (7.2)
enum OpponentMarchStatus {
  running,
  expiredUnconfirmed,
  endedByTrait,
  confirmedEvent,
}

class OpponentMarchTimerEntry {
  final String marchId;
  final String warId;
  final String opponentPlayerId;
  final String opponentName;
  final DateTime startedAtUtc;
  final int baseDurationSeconds;
  final int adjustmentSeconds;
  final OpponentMarchStatus status;
  final String actorUserId;

  const OpponentMarchTimerEntry({
    required this.marchId,
    required this.warId,
    required this.opponentPlayerId,
    required this.opponentName,
    required this.startedAtUtc,
    required this.baseDurationSeconds,
    this.adjustmentSeconds = 0,
    required this.status,
    required this.actorUserId,
  });

  DateTime get expectedEndUtc => startedAtUtc.toUtc().add(
    Duration(seconds: math.max(0, baseDurationSeconds + adjustmentSeconds)),
  );

  bool get isActive => status == OpponentMarchStatus.running;

  /// حساب الوقت المتبقي ديناميكياً من التوقيت المخزن دون كتابة كل ثانية
  int remainingSecondsAt(DateTime nowUtc) {
    if (status == OpponentMarchStatus.endedByTrait ||
        status == OpponentMarchStatus.confirmedEvent) {
      return 0;
    }
    final diff = expectedEndUtc.difference(nowUtc.toUtc()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  OpponentMarchStatus effectiveStatusAt(DateTime nowUtc) {
    if (status == OpponentMarchStatus.running &&
        remainingSecondsAt(nowUtc) == 0) {
      return OpponentMarchStatus.expiredUnconfirmed;
    }
    return status;
  }

  OpponentMarchTimerEntry copyWith({
    int? adjustmentSeconds,
    OpponentMarchStatus? status,
  }) => OpponentMarchTimerEntry(
    marchId: marchId,
    warId: warId,
    opponentPlayerId: opponentPlayerId,
    opponentName: opponentName,
    startedAtUtc: startedAtUtc,
    baseDurationSeconds: baseDurationSeconds,
    adjustmentSeconds: adjustmentSeconds ?? this.adjustmentSeconds,
    status: status ?? this.status,
    actorUserId: actorUserId,
  );

  Map<String, dynamic> toMap() => {
    'march_id': marchId,
    'war_id': warId,
    'opponent_player_id': opponentPlayerId,
    'opponent_name': opponentName,
    'started_at_utc': startedAtUtc.toUtc().toIso8601String(),
    'base_duration_seconds': baseDurationSeconds,
    'adjustment_seconds': adjustmentSeconds,
    'status': status.name,
    'actor_user_id': actorUserId,
  };

  factory OpponentMarchTimerEntry.fromMap(Map<String, dynamic> map) =>
      OpponentMarchTimerEntry(
        marchId: map['march_id']?.toString() ?? '',
        warId: map['war_id']?.toString() ?? '',
        opponentPlayerId: map['opponent_player_id']?.toString() ?? '',
        opponentName: map['opponent_name']?.toString() ?? '',
        startedAtUtc:
            DateTime.tryParse(map['started_at_utc']?.toString() ?? '')
                ?.toUtc() ??
            DateTime.now().toUtc(),
        baseDurationSeconds:
            (map['base_duration_seconds'] as num?)?.toInt() ?? 300,
        adjustmentSeconds: (map['adjustment_seconds'] as num?)?.toInt() ?? 0,
        status: OpponentMarchStatus.values.firstWhere(
          (e) => e.name == map['status'],
          orElse: () => OpponentMarchStatus.running,
        ),
        actorUserId: map['actor_user_id']?.toString() ?? '',
      );
}

/// حالة السوبر (ساعة واحدة متصلة + تجدد بعد 16 ساعة من التفعيل)
enum SuperState { unknown, active, cooldown, ready }

class SuperAbilityRecord {
  final String playerId;
  final DateTime? activatedAtUtc;

  const SuperAbilityRecord({required this.playerId, this.activatedAtUtc});

  SuperState stateAt(DateTime nowUtc) {
    if (activatedAtUtc == null) {
      return SuperState.unknown;
    } // لا يفترض التوفر عند غياب الإدخال
    final elapsed = nowUtc.toUtc().difference(activatedAtUtc!.toUtc());
    if (elapsed.inSeconds < 0) return SuperState.unknown;
    if (elapsed < const Duration(hours: 1)) return SuperState.active;
    if (elapsed < const Duration(hours: 16)) return SuperState.cooldown;
    return SuperState.ready;
  }

  int remainingActiveSecondsAt(DateTime nowUtc) {
    if (activatedAtUtc == null) return 0;
    final end = activatedAtUtc!.toUtc().add(const Duration(hours: 1));
    final diff = end.difference(nowUtc.toUtc()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  int remainingCooldownSecondsAt(DateTime nowUtc) {
    if (activatedAtUtc == null) return 0;
    final readyAt = activatedAtUtc!.toUtc().add(const Duration(hours: 16));
    final diff = readyAt.difference(nowUtc.toUtc()).inSeconds;
    return diff > 0 ? diff : 0;
  }
}

/// الخاصيات (0..5 لكل نوع جيش، تجدد عند 00:00 UTC)
class ArmyTraitsRecord {
  final int? infantry; // 0..5 أو null إذا كانت غير مدخلة
  final int? archers;
  final int? cavalry;
  final DateTime updatedAtUtc;

  const ArmyTraitsRecord({
    this.infantry,
    this.archers,
    this.cavalry,
    required this.updatedAtUtc,
  });

  /// التجدد عند 00:00 UTC
  bool needsDailyResetAt(DateTime nowUtc) {
    final u = updatedAtUtc.toUtc();
    final n = nowUtc.toUtc();
    return u.year != n.year || u.month != n.month || u.day != n.day;
  }

  int? get confirmedTotal {
    if (infantry == null && archers == null && cavalry == null) return null;
    return (infantry ?? 0) + (archers ?? 0) + (cavalry ?? 0);
  }
}

/// تعزيزات القتال المرنة (D-3B-07)
class CombatBuffActivation {
  final String buffKey;
  final String displayName;
  final String targetStat;
  final double? bonusPercent;
  final DateTime startedAtUtc;
  final DateTime endsAtUtc;
  final List<String> allowedWarTypes;
  final String source;

  const CombatBuffActivation({
    required this.buffKey,
    required this.displayName,
    required this.targetStat,
    this.bonusPercent,
    required this.startedAtUtc,
    required this.endsAtUtc,
    this.allowedWarTypes = const [],
    this.source = 'player_ui',
  });

  bool isActiveAt(DateTime nowUtc) {
    final n = nowUtc.toUtc();
    return !n.isBefore(startedAtUtc.toUtc()) && n.isBefore(endsAtUtc.toUtc());
  }
}

/// التعليمات والمهام الحربية V1 (8.1)
enum TacticalOrderType { taflil, tasqeet, reinforce, rally, general }

class WarTacticalOrder {
  final String orderId;
  final String warId;
  final String title;
  final TacticalOrderType orderType;
  final String description;
  final String targetScope; // player | group | all
  final List<String> targetIds;
  final String? troopType;
  final int? troopCount;
  final int? requiredReserve;
  final double? consumptionLimit;
  final int sortOrder;
  final DateTime? executeAtUtc;

  const WarTacticalOrder({
    required this.orderId,
    required this.warId,
    required this.title,
    required this.orderType,
    required this.description,
    this.targetScope = 'all',
    this.targetIds = const [],
    this.troopType,
    this.troopCount,
    this.requiredReserve,
    this.consumptionLimit,
    this.sortOrder = 0,
    this.executeAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'order_id': orderId,
    'war_id': warId,
    'title': title,
    'order_type': orderType.name,
    'description': description,
    'target_scope': targetScope,
    'target_ids': targetIds,
    'troop_type': troopType,
    'troop_count': troopCount,
    'required_reserve': requiredReserve,
    'consumption_limit': consumptionLimit,
    'sort_order': sortOrder,
    'execute_at_utc': executeAtUtc?.toUtc().toIso8601String(),
  };

  factory WarTacticalOrder.fromMap(Map<String, dynamic> map) =>
      WarTacticalOrder(
        orderId: map['order_id']?.toString() ?? '',
        warId: map['war_id']?.toString() ?? '',
        title: map['title']?.toString() ?? '',
        orderType: TacticalOrderType.values.firstWhere(
          (e) => e.name == map['order_type'],
          orElse: () => TacticalOrderType.general,
        ),
        description: map['description']?.toString() ?? '',
        targetScope: map['target_scope']?.toString() ?? 'all',
        targetIds: (map['target_ids'] as List? ?? const [])
            .map((e) => '$e')
            .toList(),
        troopType: map['troop_type']?.toString(),
        troopCount: (map['troop_count'] as num?)?.toInt(),
        requiredReserve: (map['required_reserve'] as num?)?.toInt(),
        consumptionLimit: (map['consumption_limit'] as num?)?.toDouble(),
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
        executeAtUtc: map['execute_at_utc'] != null
            ? DateTime.tryParse(map['execute_at_utc'].toString())?.toUtc()
            : null,
      );
}

class WarOrderAttempt {
  final String attemptId;
  final String orderId;
  final String playerId;
  final bool success;
  final double? confirmedConsumption;
  final String? notes;
  final DateTime recordedAtUtc;

  const WarOrderAttempt({
    required this.attemptId,
    required this.orderId,
    required this.playerId,
    required this.success,
    this.confirmedConsumption,
    this.notes,
    required this.recordedAtUtc,
  });

  Map<String, dynamic> toMap() => {
    'attempt_id': attemptId,
    'order_id': orderId,
    'player_id': playerId,
    'success': success,
    'confirmed_consumption': confirmedConsumption,
    'notes': notes,
    'recorded_at_utc': recordedAtUtc.toUtc().toIso8601String(),
  };

  factory WarOrderAttempt.fromMap(Map<String, dynamic> map) => WarOrderAttempt(
    attemptId: map['attempt_id']?.toString() ?? '',
    orderId: map['order_id']?.toString() ?? '',
    playerId: map['player_id']?.toString() ?? '',
    success: map['success'] as bool? ?? false,
    confirmedConsumption: (map['confirmed_consumption'] as num?)?.toDouble(),
    notes: map['notes']?.toString(),
    recordedAtUtc:
        DateTime.tryParse(map['recorded_at_utc']?.toString() ?? '')?.toUtc() ??
        DateTime.now().toUtc(),
  );
}

/// نتيجة التسوية التلقائية للجيش (D-3B-01: Atomic, Idempotent, Revision-Checked)
enum SettlementOutcomeStatus {
  pendingPlayerConfirmation,
  settled,
  alreadySettledIdempotent,
  conflictNewerProfileExists,
}

class WarArmySettlementResult {
  final SettlementOutcomeStatus status;
  final String idempotencyKey;
  final int? previousTotalTroops;
  final int? settledTotalTroops;
  final DateTime? settledAtUtc;
  final String messageArabic;

  const WarArmySettlementResult({
    required this.status,
    required this.idempotencyKey,
    this.previousTotalTroops,
    this.settledTotalTroops,
    this.settledAtUtc,
    required this.messageArabic,
  });
}

/// خدمة مركز عمليات الحرب: الخصوم، المسيرات، السوبر، الخاصيات، التعليمات، المسودات، والتسوية الذرية
class WarOperationsHubService {
  WarOperationsHubService._();
  static final WarOperationsHubService instance = WarOperationsHubService._();

  static const String _marchesKey = 'war_opponent_marches_v1';
  static const String _opponentsKey = 'war_opponent_roster_v1';
  static const String _draftsKey = 'war_offline_drafts_v1';
  static const String _ordersKey = 'war_tactical_orders_v1';
  static const String _attemptsKey = 'war_order_attempts_v1';
  static const String _settlementsKey = 'war_atomic_settlements_v1';

  // --- 1. مسيرات الخصم (منع وجود عدادين نشطين لنفس اللاعب، وحفظ واستعادة مستمرة) ---
  Future<List<OpponentMarchTimerEntry>> getMarches(String warId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_marchesKey, warId);
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map(
          (e) => OpponentMarchTimerEntry.fromMap(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  Future<void> _saveMarches(
    String warId,
    List<OpponentMarchTimerEntry> list,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_marchesKey, warId);
    await prefs.setString(key, jsonEncode(list.map((e) => e.toMap()).toList()));
  }

  Future<OpponentMarchTimerEntry> startOpponentMarch({
    required String warId,
    required String opponentPlayerId,
    required String opponentName,
    required int durationSeconds,
    required String actorUserId,
  }) async {
    final list = await getMarches(warId);
    final hasActive = list.any(
      (m) => m.opponentPlayerId == opponentPlayerId && m.isActive,
    );
    if (hasActive) {
      throw StateError('يوجد عداد مسيرة نشط بالفعل لهذا اللاعب في هذه الحرب.');
    }

    final entry = OpponentMarchTimerEntry(
      marchId:
          'march_${opponentPlayerId}_${DateTime.now().microsecondsSinceEpoch}',
      warId: warId,
      opponentPlayerId: opponentPlayerId,
      opponentName: opponentName,
      startedAtUtc: DateTime.now().toUtc(),
      baseDurationSeconds: durationSeconds,
      status: OpponentMarchStatus.running,
      actorUserId: actorUserId,
    );
    list.insert(0, entry);
    await _saveMarches(warId, list);
    return entry;
  }

  /// تعديل الوقت المتبقي بالثواني دون فقد الوقت المنقضي
  Future<OpponentMarchTimerEntry> adjustOpponentMarch({
    required String warId,
    required String marchId,
    required int deltaSeconds,
  }) async {
    final list = await getMarches(warId);
    final idx = list.indexWhere((m) => m.marchId == marchId);
    if (idx < 0) throw StateError('لم يتم العثور على المسيرة.');
    final updated = list[idx].copyWith(
      adjustmentSeconds: list[idx].adjustmentSeconds + deltaSeconds,
    );
    list[idx] = updated;
    await _saveMarches(warId, list);
    return updated;
  }

  Future<void> updateMarchStatus({
    required String warId,
    required String marchId,
    required OpponentMarchStatus status,
  }) async {
    final list = await getMarches(warId);
    final idx = list.indexWhere((m) => m.marchId == marchId);
    if (idx < 0) return;
    list[idx] = list[idx].copyWith(status: status);
    await _saveMarches(warId, list);
  }

  // --- 2. هويات لاعبي الخصم الموحدة ---
  Future<List<OpponentRosterPlayer>> getOpponentRoster(
    int kingdomNumber,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedKingdomKey(
      _opponentsKey,
      kingdomNumber,
    );
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map(
          (e) =>
              OpponentRosterPlayer.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> upsertOpponentPlayer(
    int kingdomNumber,
    OpponentRosterPlayer player,
  ) async {
    final list = await getOpponentRoster(kingdomNumber);
    final idx = list.indexWhere((p) => p.opponentId == player.opponentId);
    if (idx >= 0) {
      list[idx] = player;
    } else {
      list.add(player);
    }
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedKingdomKey(
      _opponentsKey,
      kingdomNumber,
    );
    if (!await prefs.setString(
      key,
      jsonEncode(list.map((e) => e.toMap()).toList()),
    )) {
      throw StateError('تعذر حفظ السجل');
    }
  }

  // --- 3. مسودات الحرب عند انقطاع الإنترنت (D-3B-03) ---
  Future<List<WarOfflineDraft>> getOfflineDrafts(String warId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_draftsKey, warId);
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map(
          (e) => WarOfflineDraft.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<WarOfflineDraft> saveOfflineDraft({
    required String warId,
    required String playerId,
    required Map<String, dynamic> payload,
  }) async {
    final drafts = await getOfflineDrafts(warId);
    final draft = WarOfflineDraft(
      draftId: 'draft_${playerId}_${DateTime.now().microsecondsSinceEpoch}',
      warId: warId,
      playerId: playerId,
      payload: payload,
      localCreatedAt: DateTime.now(),
      isConfirmedByServer: false,
    );
    drafts.insert(0, draft);
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_draftsKey, warId);
    await prefs.setString(
      key,
      jsonEncode(drafts.map((e) => e.toMap()).toList()),
    );
    return draft;
  }

  Future<WarOfflineDraft?> confirmDraftOnReconnect({
    required String warId,
    required String draftId,
    required DateTime serverTimestampUtc,
  }) async {
    final drafts = await getOfflineDrafts(warId);
    final idx = drafts.indexWhere((d) => d.draftId == draftId);
    if (idx < 0) return null;
    final confirmed = WarOfflineDraft(
      draftId: drafts[idx].draftId,
      warId: drafts[idx].warId,
      playerId: drafts[idx].playerId,
      payload: drafts[idx].payload,
      localCreatedAt: drafts[idx].localCreatedAt,
      isConfirmedByServer: true,
      serverConfirmedAtUtc: serverTimestampUtc.toUtc(),
    );
    drafts[idx] = confirmed;
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_draftsKey, warId);
    await prefs.setString(
      key,
      jsonEncode(drafts.map((e) => e.toMap()).toList()),
    );
    return confirmed;
  }

  // --- 4. التعليمات والمهام الحربية (V1) ---
  Future<List<WarTacticalOrder>> getTacticalOrders(String warId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_ordersKey, warId);
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map(
          (e) => WarTacticalOrder.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> saveTacticalOrder(
    WarTacticalOrder order, {
    required AppRole actorRole,
  }) async {
    if (actorRole != AppRole.coordinator && actorRole != AppRole.kingdomOwner) {
      throw UnauthorizedOperationException(
        operation: 'create_war_order',
        role: actorRole,
        message:
            'غير مصرح: إنشاء التعليمات الحربية مقصور على المنسق وقائد المملكة.',
      );
    }
    final list = await getTacticalOrders(order.warId);
    list.removeWhere((o) => o.orderId == order.orderId);
    list.add(order);
    list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(
      _ordersKey,
      order.warId,
    );
    if (!await prefs.setString(
      key,
      jsonEncode(list.map((e) => e.toMap()).toList()),
    )) {
      throw StateError('تعذر حفظ السجل');
    }
  }

  Future<List<WarOrderAttempt>> getOrderAttempts(String warId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_attemptsKey, warId);
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map(
          (e) => WarOrderAttempt.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> recordOrderAttempt(String warId, WarOrderAttempt attempt) async {
    final list = await getOrderAttempts(warId);
    list.insert(0, attempt);
    final prefs = await SharedPreferences.getInstance();
    final key = StorageScopeResolver().buildSharedWarKey(_attemptsKey, warId);
    if (!await prefs.setString(
      key,
      jsonEncode(list.map((e) => e.toMap()).toList()),
    )) {
      throw StateError('تعذر حفظ السجل');
    }
  }

  // --- 5. التسوية التلقائية الذرية للجيش (D-3B-01) ---
  final _settling = <String>{};
  Future<Set<String>> settledPlayers(String warId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(
      StorageScopeResolver().buildSharedWarKey(_settlementsKey, warId),
    );
    return raw == null
        ? <String>{}
        : (jsonDecode(raw) as Map).keys.cast<String>().toSet();
  }

  Future<WarArmySettlementResult> confirmAndSettlePlayerArmy({
    required String warId,
    required String playerUserId,
    required int kingdomNumber,
    required String idempotencyKey,
    required DateTime warEndedAtUtc,
    required CastleTroopInventory finalConfirmedTroops,
    required PlayerProfileRepository profileRepo,
    bool forceOverwriteConflict = false,
    DateTime? reviewedAt,
  }) async {
    if (!_settling.add(warId)) {
      throw StateError('التسوية جارية');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final settleKey = StorageScopeResolver().buildSharedWarKey(
        _settlementsKey,
        warId,
      );
      final raw = prefs.getString(settleKey);
      final settledMap = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};

      // 1. Idempotency Check: منع إعادة تطبيق التسوية عند تكرار الطلب أو لنفس اللاعب في نفس الحرب
      if (settledMap.containsKey(playerUserId) ||
          settledMap.values.any(
            (v) => v is Map && v['idempotency_key'] == idempotencyKey,
          )) {
        final prev = settledMap[playerUserId] as Map?;
        return WarArmySettlementResult(
          status: SettlementOutcomeStatus.alreadySettledIdempotent,
          idempotencyKey: idempotencyKey,
          previousTotalTroops: (prev?['previous_total'] as num?)?.toInt(),
          settledTotalTroops: (prev?['settled_total'] as num?)?.toInt(),
          messageArabic:
              'تمت تسوية هذا اللاعب مسبقاً ولا يُعاد خصم الخسائر مرتين.',
        );
      }

      // 2. Conflict Check: لا يُستبدل تحديث أحدث للجيش بعد انتهاء الحرب بلقطة حرب قديمة
      final currentProfile = await profileRepo.getProfile(
        userId: playerUserId,
        kingdomNumber: kingdomNumber,
      );
      if (reviewedAt != null &&
          !currentProfile.updatedAt.isAtSameMomentAs(reviewedAt)) {
        throw StateError('تغير الملف أثناء المراجعة');
      }
      if (!forceOverwriteConflict &&
          currentProfile.isInitialized &&
          currentProfile.updatedAt.toUtc().isAfter(warEndedAtUtc.toUtc())) {
        return WarArmySettlementResult(
          status: SettlementOutcomeStatus.conflictNewerProfileExists,
          idempotencyKey: idempotencyKey,
          previousTotalTroops: currentProfile.troops.totalTroops,
          messageArabic: 'تم رصد تحديث أحدث للجيش في ملف اللاعب بعد انتهاء الحرب؛ يتطلب الأمر معالجة التعارض.',
        );
      }

      // 3. تسجيل نتيجة تسوية الحرب في سجل الحرب والأرشيف دون تعديل الجيش الأساسي للاعب تلقائياً (قرار 27 ديسمبر)
      final prevTotal = currentProfile.troops.totalTroops;
      final nowUtc = DateTime.now().toUtc();
      settledMap[playerUserId] = {
        'idempotency_key': idempotencyKey,
        'previous_total': prevTotal,
        'settled_total': finalConfirmedTroops.totalTroops,
        'settled_at_utc': nowUtc.toIso8601String(),
        'base_profile_preserved': true,
      };
      final ok = await prefs.setString(settleKey, jsonEncode(settledMap));
      if (!ok) throw StateError('فشل حفظ سجل التسوية.');

      return WarArmySettlementResult(
        status: SettlementOutcomeStatus.settled,
        idempotencyKey: idempotencyKey,
        previousTotalTroops: prevTotal,
        settledTotalTroops: finalConfirmedTroops.totalTroops,
        settledAtUtc: nowUtc,
        messageArabic:
            'تمت تسوية الحرب وحفظ النتيجة في سجل الحرب دون المساس بالجيش الأساسي.',
      );
    } finally {
      _settling.remove(warId);
    }
  }
}
