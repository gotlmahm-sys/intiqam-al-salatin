import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// التنفيذ المحلي لمستودع طلبات البيانات (Local-First by Default)
class LocalDataRequestRepository implements DataRequestRepository {
  static const String requestsBaseKey = 'data_requests_v1';
  static const String responsesBaseKey = 'data_responses_v1';

  final StorageScopeResolver _scopeResolver;
  final ActiveKingdomService _kingdomService;
  final SupabaseAuthService _authService;

  LocalDataRequestRepository({
    StorageScopeResolver? scopeResolver,
    ActiveKingdomService? kingdomService,
    SupabaseAuthService? authService,
    String? scopedUserId,
  }) : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _authService = authService ?? SupabaseAuthService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             fixedUserId: scopedUserId,
             authService: authService ?? SupabaseAuthService.instance,
           );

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

    // محاولة الرفع السحابي الاختياري دون تعطيل الحفظ المحلي
    _uploadRequestToCloud(request);
  }

  @override
  Future<List<CoordinatorDataRequest>> getKingdomRequests({
    int? kingdomNumber,
  }) async {
    final kd = _resolveKingdom(kingdomNumber);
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

    // محاولة الرفع السحابي للاستجابة
    _uploadResponseToCloud(response);

    return true;
  }

  @override
  Future<List<PlayerDataResponse>> getResponsesForRequest(
    String requestId, {
    int? kingdomNumber,
  }) async {
    final kd = _resolveKingdom(kingdomNumber);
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

  Future<void> _uploadRequestToCloud(CoordinatorDataRequest request) async {
    try {
      if (!SupabaseService.isInitialized || !_authService.isAuthenticated)
        return;
      final client = SupabaseService.client;
      if (client == null) return;

      await client.from('coordinator_data_requests').upsert({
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
    } catch (e) {
      debugPrint(
        'ℹ️ [DataRequestRepo] حفظ محلي ناجح للطلب، تعذر الرفع السحابي الفوري: $e',
      );
    }
  }

  Future<void> _uploadResponseToCloud(PlayerDataResponse response) async {
    try {
      if (!SupabaseService.isInitialized || !_authService.isAuthenticated)
        return;
      final client = SupabaseService.client;
      if (client == null) return;

      await client.from('coordinator_data_responses').upsert({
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
    } catch (e) {
      debugPrint(
        'ℹ️ [DataRequestRepo] حفظ محلي ناجح للاستجابة، تعذر الرفع السحابي الفوري: $e',
      );
    }
  }
}
