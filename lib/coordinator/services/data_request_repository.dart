import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/data_request_models.dart';

export '../models/data_request_models.dart';

/// واجهة مستودع طلبات البيانات والاستجابات
abstract class DataRequestRepository {
  Future<void> createRequest(CoordinatorDataRequest request);
  Future<List<CoordinatorDataRequest>> getKingdomRequests({int? kingdomNumber});
  Future<CoordinatorDataRequest?> getRequestById(
    String requestId, {
    int? kingdomNumber,
  });
  Future<void> updateRequestStatus(
    String requestId,
    DataRequestStatus status, {
    int? kingdomNumber,
  });

  Future<bool> submitResponse(PlayerDataResponse response);
  Future<List<PlayerDataResponse>> getResponsesForRequest(
    String requestId, {
    int? kingdomNumber,
  });
  Future<List<PlayerDataResponse>> getPlayerResponses(
    String playerUid, {
    int? kingdomNumber,
  });
  Future<List<CoordinatorDataRequest>> getPlayerPendingRequests(
    String playerUid, {
    int? kingdomNumber,
  });
  Future<RequestAggregatedSummary> getRequestSummary(
    String requestId, {
    int? kingdomNumber,
    List<String> kingdomPlayerUids = const [],
  });
}

/// بوابة الاتصال السحابي لطلبات واستجابات البيانات (قابلة للحقن في الاختبارات)
abstract class DataRequestCloudGateway {
  Future<List<CoordinatorDataRequest>> fetchRequests(int kingdomNumber);
  Future<void> upsertRequest(CoordinatorDataRequest request);
  Future<void> updateRequestStatus(
    String requestId,
    DataRequestStatus status,
    int kingdomNumber,
  );
  Future<List<PlayerDataResponse>> fetchResponses(
    int kingdomNumber, {
    String? requestId,
    String? playerUid,
  });
  Future<void> upsertResponse(PlayerDataResponse response);
}

class _SupabaseDataRequestCloudGateway implements DataRequestCloudGateway {
  final SupabaseClient Function() _clientProvider;

  _SupabaseDataRequestCloudGateway(this._clientProvider);

  @override
  Future<List<CoordinatorDataRequest>> fetchRequests(int kingdomNumber) async {
    final rows = await _clientProvider()
        .from('coordinator_data_requests')
        .select()
        .eq('kingdom_number', kingdomNumber)
        .order('created_at', ascending: false);
    return (rows as List<dynamic>)
        .map(
          (r) => CoordinatorDataRequest.fromMap(
            Map<String, dynamic>.from(r as Map),
          ),
        )
        .toList();
  }

  @override
  Future<void> upsertRequest(CoordinatorDataRequest request) async {
    await _clientProvider().from('coordinator_data_requests').upsert({
      'id': request.id,
      'kingdom_number': request.kingdomNumber,
      'coordinator_id': request.coordinatorId,
      'coordinator_name': request.coordinatorName,
      'type': request.type.key,
      'title': request.title,
      'instructions': request.instructions,
      'target_player_uids': request.targetPlayerUids,
      'deadline': request.deadline?.toIso8601String(),
      'status': request.status.name,
      'created_at': request.createdAt.toIso8601String(),
    });
  }

  @override
  Future<void> updateRequestStatus(
    String requestId,
    DataRequestStatus status,
    int kingdomNumber,
  ) async {
    await _clientProvider()
        .from('coordinator_data_requests')
        .update({'status': status.name})
        .eq('id', requestId)
        .eq('kingdom_number', kingdomNumber);
  }

  @override
  Future<List<PlayerDataResponse>> fetchResponses(
    int kingdomNumber, {
    String? requestId,
    String? playerUid,
  }) async {
    var query = _clientProvider()
        .from('coordinator_data_responses')
        .select()
        .eq('kingdom_number', kingdomNumber);
    if (requestId != null && requestId.isNotEmpty) {
      query = query.eq('request_id', requestId);
    }
    if (playerUid != null && playerUid.isNotEmpty) {
      query = query.eq('player_uid', playerUid);
    }
    final rows = await query;
    return (rows as List<dynamic>)
        .map(
          (r) => PlayerDataResponse.fromMap(
            Map<String, dynamic>.from(r as Map),
          ),
        )
        .toList();
  }

  @override
  Future<void> upsertResponse(PlayerDataResponse response) async {
    await _clientProvider().from('coordinator_data_responses').upsert({
      'id': response.id,
      'request_id': response.requestId,
      'player_uid': response.playerUid,
      'player_name': response.playerName,
      'castle_name': response.castleName,
      'kingdom_number': response.kingdomNumber,
      'type': response.type.key,
      'submitted_at': response.submittedAt.toIso8601String(),
      'is_late': response.isLate,
      'troops_data': response.troopsData?.toMap(),
      'speedups_data': response.speedupsData?.toMap(),
      'resources_data': response.resourcesData?.toMap(),
      'hospital_wounded': response.hospitalWounded,
      'combat_power': response.combatPower,
    });
  }
}

/// التنفيذ المحلي لمستودع طلبات البيانات (Offline-First مع طابور مزامنة وحل تعارضات)
class LocalDataRequestRepository implements DataRequestRepository {
  static const String requestsBaseKey = 'data_requests_v1';
  static const String responsesBaseKey = 'data_responses_v1';
  static const String pendingRequestsBaseKey = 'pending_data_requests_v1';
  static const String pendingResponsesBaseKey = 'pending_data_responses_v1';

  final StorageScopeResolver _scopeResolver;
  final ActiveKingdomService _kingdomService;
  final SupabaseAuthService _authService;
  final SupabaseClient? cloudClient;
  final DataRequestCloudGateway? cloudGateway;

  LocalDataRequestRepository({
    StorageScopeResolver? scopeResolver,
    ActiveKingdomService? kingdomService,
    SupabaseAuthService? authService,
    String? scopedUserId,
    this.cloudClient,
    this.cloudGateway,
  }) : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _authService = authService ?? SupabaseAuthService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService ?? SupabaseAuthService.instance,
           );

  DataRequestCloudGateway? get _activeGateway {
    if (cloudGateway != null) return cloudGateway;
    final client = _activeClient;
    if (client == null) return null;
    return _SupabaseDataRequestCloudGateway(() => client);
  }

  SupabaseClient? get _activeClient {
    if (cloudClient != null) return cloudClient;
    if (!SupabaseService.isInitialized || !_authService.isAuthenticated) {
      return null;
    }
    return SupabaseService.client;
  }

  int _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber ?? 1205;
  }

  @override
  Future<void> createRequest(CoordinatorDataRequest request) async {
    final kd = request.kingdomNumber;
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(requestsBaseKey, kd);

    final rawList = prefs.getStringList(sharedKey) ?? [];
    final updatedList = List<String>.from(rawList);

    // إزالة أي سجل سابق بنفس المعرف
    updatedList.removeWhere((r) {
      try {
        final m = jsonDecode(r) as Map<String, dynamic>;
        return m['id'] == request.id;
      } catch (_) {
        return false;
      }
    });

    updatedList.insert(0, request.toJson());
    await prefs.setStringList(sharedKey, updatedList);

    // الرفع السحابي مع تسجيل المعرف في طابور الانتظار إذا تعذر الاتصال
    final uploaded = await _uploadRequestToCloud(request);
    if (uploaded) {
      await _removePendingKey(prefs, pendingRequestsBaseKey, kd, request.id);
    } else {
      await _addPendingKey(prefs, pendingRequestsBaseKey, kd, request.id);
    }
  }

  @override
  Future<List<CoordinatorDataRequest>> getKingdomRequests({
    int? kingdomNumber,
  }) async {
    final kd = _resolveKingdom(kingdomNumber);
    await _pullRequestsFromCloud(kd);
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(requestsBaseKey, kd);

    final rawList = prefs.getStringList(sharedKey) ?? [];
    final list = <CoordinatorDataRequest>[];

    for (final raw in rawList) {
      try {
        final req = CoordinatorDataRequest.fromJson(raw);
        // تحديث الحالة إذا انتهى الموعد النهائي
        if (req.status == DataRequestStatus.active && req.isExpired) {
          list.add(
            CoordinatorDataRequest(
              id: req.id,
              kingdomNumber: req.kingdomNumber,
              coordinatorId: req.coordinatorId,
              coordinatorName: req.coordinatorName,
              type: req.type,
              title: req.title,
              instructions: req.instructions,
              targetPlayerUids: req.targetPlayerUids,
              createdAt: req.createdAt,
              deadline: req.deadline,
              status: DataRequestStatus.expired,
            ),
          );
        } else {
          list.add(req);
        }
      } catch (_) {}
    }

    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<CoordinatorDataRequest?> getRequestById(
    String requestId, {
    int? kingdomNumber,
  }) async {
    final all = await getKingdomRequests(kingdomNumber: kingdomNumber);
    try {
      return all.firstWhere((r) => r.id == requestId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> updateRequestStatus(
    String requestId,
    DataRequestStatus status, {
    int? kingdomNumber,
  }) async {
    final kd = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(requestsBaseKey, kd);

    final rawList = prefs.getStringList(sharedKey) ?? [];
    final updatedList = <String>[];

    for (final raw in rawList) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        if (m['id'] == requestId) {
          m['status'] = status.name;
          updatedList.add(jsonEncode(m));
        } else {
          updatedList.add(raw);
        }
      } catch (_) {
        updatedList.add(raw);
      }
    }

    await prefs.setStringList(sharedKey, updatedList);
    final updated = await _updateRequestStatusInCloud(requestId, status, kd);
    if (updated) {
      await _removePendingKey(prefs, pendingRequestsBaseKey, kd, requestId);
    } else {
      await _addPendingKey(prefs, pendingRequestsBaseKey, kd, requestId);
    }
  }

  @override
  Future<bool> submitResponse(PlayerDataResponse response) async {
    final kd = response.kingdomNumber;
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      responsesBaseKey,
      kd,
    );

    final rawList = prefs.getStringList(sharedKey) ?? [];
    final updatedList = List<String>.from(rawList);

    // التحقق من منع التكرار لنفس اللاعب ونفس الطلب
    final cleanUid = response.playerUid.trim();
    updatedList.removeWhere((r) {
      try {
        final m = jsonDecode(r) as Map<String, dynamic>;
        return m['request_id'] == response.requestId &&
            m['player_uid'] == cleanUid;
      } catch (_) {
        return false;
      }
    });

    updatedList.insert(0, response.toJson());
    await prefs.setStringList(sharedKey, updatedList);

    final pairKey = '${response.requestId}::${response.playerUid.trim()}';
    final uploaded = await _uploadResponseToCloud(response);
    if (uploaded) {
      await _removePendingKey(prefs, pendingResponsesBaseKey, kd, pairKey);
    } else {
      await _addPendingKey(prefs, pendingResponsesBaseKey, kd, pairKey);
    }

    return true;
  }

  @override
  Future<List<PlayerDataResponse>> getResponsesForRequest(
    String requestId, {
    int? kingdomNumber,
  }) async {
    final kd = _resolveKingdom(kingdomNumber);
    await _pullResponsesFromCloud(kd, requestId: requestId);
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      responsesBaseKey,
      kd,
    );

    final rawList = prefs.getStringList(sharedKey) ?? [];
    final list = <PlayerDataResponse>[];

    for (final raw in rawList) {
      try {
        final resp = PlayerDataResponse.fromJson(raw);
        if (resp.requestId == requestId) {
          list.add(resp);
        }
      } catch (_) {}
    }

    list.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
    return list;
  }

  @override
  Future<List<PlayerDataResponse>> getPlayerResponses(
    String playerUid, {
    int? kingdomNumber,
  }) async {
    final kd = _resolveKingdom(kingdomNumber);
    final cleanUid = playerUid.trim();
    await _pullResponsesFromCloud(kd, playerUid: cleanUid);
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      responsesBaseKey,
      kd,
    );

    final rawList = prefs.getStringList(sharedKey) ?? [];
    final list = <PlayerDataResponse>[];

    for (final raw in rawList) {
      try {
        final resp = PlayerDataResponse.fromJson(raw);
        if (resp.playerUid == cleanUid) {
          list.add(resp);
        }
      } catch (_) {}
    }

    return list;
  }

  @override
  Future<List<CoordinatorDataRequest>> getPlayerPendingRequests(
    String playerUid, {
    int? kingdomNumber,
  }) async {
    final allRequests = await getKingdomRequests(kingdomNumber: kingdomNumber);
    final playerResponses = await getPlayerResponses(
      playerUid,
      kingdomNumber: kingdomNumber,
    );
    final respondedRequestIds = playerResponses.map((r) => r.requestId).toSet();

    final pending = <CoordinatorDataRequest>[];
    for (final req in allRequests) {
      if (req.status != DataRequestStatus.cancelled &&
          req.isTargeting(playerUid) &&
          !respondedRequestIds.contains(req.id)) {
        pending.add(req);
      }
    }

    return pending;
  }

  @override
  Future<RequestAggregatedSummary> getRequestSummary(
    String requestId, {
    int? kingdomNumber,
    List<String> kingdomPlayerUids = const [],
  }) async {
    final request = await getRequestById(
      requestId,
      kingdomNumber: kingdomNumber,
    );
    if (request == null) {
      throw ArgumentError('لم يتم العثور على طلب البيانات: $requestId');
    }

    final responses = await getResponsesForRequest(
      requestId,
      kingdomNumber: kingdomNumber,
    );
    final respondedUids = responses.map((r) => r.playerUid.trim()).toSet();

    final effectiveTargets = request.targetPlayerUids.isNotEmpty
        ? request.targetPlayerUids
        : kingdomPlayerUids;

    final unresponded = <String>[];
    for (final uid in effectiveTargets) {
      if (!respondedUids.contains(uid.trim())) {
        unresponded.add(uid.trim());
      }
    }

    int lateCount = 0;
    DateTime? lastUpdated;
    for (final r in responses) {
      if (r.isLate) lateCount++;
      if (lastUpdated == null || r.submittedAt.isAfter(lastUpdated)) {
        lastUpdated = r.submittedAt;
      }
    }

    final targetTotal = effectiveTargets.isNotEmpty
        ? effectiveTargets.length
        : responses.length;

    return RequestAggregatedSummary(
      request: request,
      targetCount: targetTotal,
      respondedCount: responses.length,
      pendingCount: unresponded.length,
      lateCount: lateCount,
      lastUpdated: lastUpdated,
      responses: responses,
      unrespondedPlayerUids: unresponded,
    );
  }

  Future<Set<String>> _getPendingKeys(
    SharedPreferences prefs,
    String baseKey,
    int kingdomNumber,
  ) async {
    final key = _scopeResolver.buildSharedKingdomKey(baseKey, kingdomNumber);
    return (prefs.getStringList(key) ?? const []).toSet();
  }

  Future<void> _addPendingKey(
    SharedPreferences prefs,
    String baseKey,
    int kingdomNumber,
    String value,
  ) async {
    final key = _scopeResolver.buildSharedKingdomKey(baseKey, kingdomNumber);
    final set = (prefs.getStringList(key) ?? const []).toSet()..add(value);
    await prefs.setStringList(key, set.toList());
  }

  Future<void> _removePendingKey(
    SharedPreferences prefs,
    String baseKey,
    int kingdomNumber,
    String value,
  ) async {
    final key = _scopeResolver.buildSharedKingdomKey(baseKey, kingdomNumber);
    final set = (prefs.getStringList(key) ?? const []).toSet()..remove(value);
    await prefs.setStringList(key, set.toList());
  }

  Future<void> _flushPendingRequests(
    int kingdomNumber,
    DataRequestCloudGateway gateway,
    SharedPreferences prefs,
  ) async {
    final pendingIds = await _getPendingKeys(
      prefs,
      pendingRequestsBaseKey,
      kingdomNumber,
    );
    if (pendingIds.isEmpty) return;

    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      requestsBaseKey,
      kingdomNumber,
    );
    final localRaw = prefs.getStringList(sharedKey) ?? [];
    final localById = <String, CoordinatorDataRequest>{};
    for (final raw in localRaw) {
      try {
        final req = CoordinatorDataRequest.fromJson(raw);
        localById[req.id] = req;
      } catch (_) {}
    }

    for (final id in pendingIds) {
      final localReq = localById[id];
      if (localReq == null) {
        await _removePendingKey(prefs, pendingRequestsBaseKey, kingdomNumber, id);
        continue;
      }
      try {
        await gateway.upsertRequest(localReq);
        await _removePendingKey(prefs, pendingRequestsBaseKey, kingdomNumber, id);
      } catch (e) {
        debugPrint('ℹ️ [DataRequestRepo] تعذر دفع الطلب المعلق ($id): $e');
      }
    }
  }

  Future<void> _flushPendingResponses(
    int kingdomNumber,
    DataRequestCloudGateway gateway,
    SharedPreferences prefs,
  ) async {
    final pendingPairs = await _getPendingKeys(
      prefs,
      pendingResponsesBaseKey,
      kingdomNumber,
    );
    if (pendingPairs.isEmpty) return;

    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      responsesBaseKey,
      kingdomNumber,
    );
    final localRaw = prefs.getStringList(sharedKey) ?? [];
    final localByPair = <String, PlayerDataResponse>{};
    for (final raw in localRaw) {
      try {
        final resp = PlayerDataResponse.fromJson(raw);
        localByPair['${resp.requestId}::${resp.playerUid.trim()}'] = resp;
      } catch (_) {}
    }

    for (final pair in pendingPairs) {
      final localResp = localByPair[pair];
      if (localResp == null) {
        await _removePendingKey(
          prefs,
          pendingResponsesBaseKey,
          kingdomNumber,
          pair,
        );
        continue;
      }
      try {
        await gateway.upsertResponse(localResp);
        await _removePendingKey(
          prefs,
          pendingResponsesBaseKey,
          kingdomNumber,
          pair,
        );
      } catch (e) {
        debugPrint('ℹ️ [DataRequestRepo] تعذر دفع الاستجابة المعلقة ($pair): $e');
      }
    }
  }

  Future<void> _pullRequestsFromCloud(int kingdomNumber) async {
    try {
      final gateway = _activeGateway;
      if (gateway == null) return;

      final prefs = await SharedPreferences.getInstance();
      await _flushPendingRequests(kingdomNumber, gateway, prefs);

      final remoteList = await gateway.fetchRequests(kingdomNumber);
      if (remoteList.isEmpty) return;

      final stillPendingIds = await _getPendingKeys(
        prefs,
        pendingRequestsBaseKey,
        kingdomNumber,
      );
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        requestsBaseKey,
        kingdomNumber,
      );
      final localRaw = prefs.getStringList(sharedKey) ?? [];
      final mergedById = <String, CoordinatorDataRequest>{};
      for (final raw in localRaw) {
        try {
          final req = CoordinatorDataRequest.fromJson(raw);
          mergedById[req.id] = req;
        } catch (_) {}
      }
      for (final remote in remoteList) {
        // عدم استبدال تعديل محلي معلق لم يُرفع بعد
        if (stillPendingIds.contains(remote.id) &&
            mergedById.containsKey(remote.id)) {
          continue;
        }
        mergedById[remote.id] = remote;
      }
      await prefs.setStringList(
        sharedKey,
        mergedById.values.map((r) => r.toJson()).toList(),
      );
    } catch (e) {
      debugPrint('ℹ️ [DataRequestRepo] تعذر جلب الطلبات من السحابة، الاعتماد على الكاش المحلي: $e');
    }
  }

  Future<void> _pullResponsesFromCloud(
    int kingdomNumber, {
    String? requestId,
    String? playerUid,
  }) async {
    try {
      final gateway = _activeGateway;
      if (gateway == null) return;

      final prefs = await SharedPreferences.getInstance();
      await _flushPendingResponses(kingdomNumber, gateway, prefs);

      final remoteList = await gateway.fetchResponses(
        kingdomNumber,
        requestId: requestId,
        playerUid: playerUid,
      );
      if (remoteList.isEmpty) return;

      final stillPendingPairs = await _getPendingKeys(
        prefs,
        pendingResponsesBaseKey,
        kingdomNumber,
      );
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        responsesBaseKey,
        kingdomNumber,
      );
      final localRaw = prefs.getStringList(sharedKey) ?? [];
      final mergedByPair = <String, PlayerDataResponse>{};
      for (final raw in localRaw) {
        try {
          final resp = PlayerDataResponse.fromJson(raw);
          mergedByPair['${resp.requestId}::${resp.playerUid.trim()}'] = resp;
        } catch (_) {}
      }
      for (final remote in remoteList) {
        final pairKey = '${remote.requestId}::${remote.playerUid.trim()}';
        final local = mergedByPair[pairKey];
        if (local != null &&
            (stillPendingPairs.contains(pairKey) ||
                local.submittedAt.isAfter(remote.submittedAt))) {
          continue;
        }
        mergedByPair[pairKey] = remote;
      }
      await prefs.setStringList(
        sharedKey,
        mergedByPair.values.map((r) => r.toJson()).toList(),
      );
    } catch (e) {
      debugPrint('ℹ️ [DataRequestRepo] تعذر جلب الاستجابات من السحابة، الاعتماد على الكاش المحلي: $e');
    }
  }

  Future<bool> _updateRequestStatusInCloud(
    String requestId,
    DataRequestStatus status,
    int kingdomNumber,
  ) async {
    try {
      final gateway = _activeGateway;
      if (gateway == null) return false;
      await gateway.updateRequestStatus(requestId, status, kingdomNumber);
      return true;
    } catch (e) {
      debugPrint('ℹ️ [DataRequestRepo] تعذر تحديث حالة الطلب سحابياً: $e');
      return false;
    }
  }

  Future<bool> _uploadRequestToCloud(CoordinatorDataRequest request) async {
    try {
      final gateway = _activeGateway;
      if (gateway == null) return false;
      await gateway.upsertRequest(request);
      return true;
    } catch (e) {
      debugPrint(
        'ℹ️ [DataRequestRepo] حفظ محلي ناجح للطلب، تعذر الرفع السحابي الفوري: $e',
      );
      return false;
    }
  }

  Future<bool> _uploadResponseToCloud(PlayerDataResponse response) async {
    try {
      final gateway = _activeGateway;
      if (gateway == null) return false;
      await gateway.upsertResponse(response);
      return true;
    } catch (e) {
      debugPrint(
        'ℹ️ [DataRequestRepo] حفظ محلي ناجح للاستجابة، تعذر الرفع السحابي الفوري: $e',
      );
      return false;
    }
  }
}
