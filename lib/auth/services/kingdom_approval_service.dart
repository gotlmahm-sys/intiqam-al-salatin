import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../kingdom/models/kingdom_models.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/approval_models.dart';

/// استثناء عند محاولة تقديم طلب مكرر لنفس المملكة
class DuplicateApprovalRequestException implements Exception {
  final String message;
  const DuplicateApprovalRequestException([
    this.message = 'يوجد طلب اعتماد معلق بالفعل قيد المراجعة لهذه المملكة',
  ]);
  @override
  String toString() => message;
}

/// استثناء عند تجاوز معدل الطلبات المسموح
class ApprovalRateLimitException implements Exception {
  final String message;
  const ApprovalRateLimitException([
    this.message = 'تم تجاوز الحد الأقصى للطلبات المسموحة خلال الساعة الحالية',
  ]);
  @override
  String toString() => message;
}

/// خدمة إدارة طلبات اعتماد أصحاب الممالك والأكواد
class KingdomApprovalService {
  static final KingdomApprovalService _instance =
      KingdomApprovalService._internal();
  factory KingdomApprovalService() => _instance;
  static KingdomApprovalService get instance => _instance;
  KingdomApprovalService._internal();

  static const String _storageKey = 'kingdom_approval_requests_cache';
  static const String _joinStorageKey = 'kingdom_join_requests_cache';
  final List<KingdomOwnerApprovalRequest> _requests = [];
  final List<KingdomJoinRequest> _joinRequests = [];
  bool _isInitialized = false;

  /// قائمة الطلبات المخزنة في الذاكرة
  List<KingdomOwnerApprovalRequest> get cachedRequests =>
      List.unmodifiable(_requests);
  List<KingdomJoinRequest> get cachedJoinRequests =>
      List.unmodifiable(_joinRequests);

  /// فحص وجود طلب معلق لمستخدم معين
  bool hasPendingKingdomOwnerRequest(String userId) {
    return _requests.any((r) => r.userId == userId && r.isPending);
  }

  /// جلب الطلب المعلق لمستخدم معين إن وجد
  KingdomOwnerApprovalRequest? getPendingKingdomOwnerRequest(String userId) {
    try {
      return _requests.firstWhere((r) => r.userId == userId && r.isPending);
    } catch (_) {
      return null;
    }
  }

  /// تهيئة الخدمة وتحميل الطلبات المحفوظة
  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_storageKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(jsonStr);
        _requests.clear();
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _requests.add(KingdomOwnerApprovalRequest.fromMap(item));
          }
        }
      }

      final joinJsonStr = prefs.getString(_joinStorageKey);
      if (joinJsonStr != null && joinJsonStr.isNotEmpty) {
        final List<dynamic> decodedJoin = jsonDecode(joinJsonStr);
        _joinRequests.clear();
        for (final item in decodedJoin) {
          if (item is Map<String, dynamic>) {
            _joinRequests.add(KingdomJoinRequest.fromMap(item));
          }
        }
      }
    } catch (e) {
      debugPrint('[KingdomApprovalService] Failed to load local requests: $e');
    }
    _isInitialized = true;
  }

  Future<void> _persistLocally() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_requests.map((r) => r.toMap()).toList());
      await prefs.setString(_storageKey, encoded);
      final joinEncoded = jsonEncode(
        _joinRequests.map((r) => r.toMap()).toList(),
      );
      await prefs.setString(_joinStorageKey, joinEncoded);
    } catch (e) {
      debugPrint('[KingdomApprovalService] Failed to persist requests: $e');
    }
  }

  /// تقديم طلب اعتماد صاحب مملكة جديد مع وسائل التواصل المعتمدة
  Future<KingdomOwnerApprovalRequest> submitKingdomOwnerRequest({
    required String userId,
    required String userEmail,
    String? displayName,
    required String kingdomId,
    String? lineId,
    String? whatsappNumber,
    String? qrCodeUrl,
    List<String> attachedImages = const [],
    String? notes,
  }) async {
    await init();
    final cleanKingdomId = kingdomId.trim();
    if (cleanKingdomId.isEmpty) {
      throw ArgumentError('رقم المملكة مطلوب');
    }

    // 1. منع الطلبات المتكررة المعلقة لنفس المستخدم ونفس المملكة
    final hasPending = _requests.any(
      (r) => r.userId == userId && r.kingdomId == cleanKingdomId && r.isPending,
    );
    if (hasPending) {
      throw const DuplicateApprovalRequestException();
    }

    // 2. حماية معدل الطلبات (Rate limit): حد أقصى 3 طلبات خلال 60 دقيقة
    final oneHourAgo = DateTime.now().toUtc().subtract(
      const Duration(hours: 1),
    );
    final recentRequestsCount = _requests
        .where((r) => r.userId == userId && r.requestedAt.isAfter(oneHourAgo))
        .length;
    if (recentRequestsCount >= 3) {
      throw const ApprovalRateLimitException();
    }

    // 3. التحقق من قيود الملاحظات والصور
    final trimmedNotes = notes?.trim();
    if (trimmedNotes != null && trimmedNotes.length > 200) {
      throw ArgumentError('يجب ألا تتجاوز الملاحظات 200 حرف أو رمز');
    }
    if (attachedImages.length > 5) {
      throw ArgumentError('الحد الأقصى للصور المرفقة هو 5 صور');
    }

    final newRequest = KingdomOwnerApprovalRequest(
      id: 'req-${DateTime.now().millisecondsSinceEpoch}-${_requests.length + 1}',
      userId: userId,
      userEmail: userEmail,
      userDisplayName: displayName,
      kingdomId: cleanKingdomId,
      status: ApprovalStatus.pendingApproval,
      requestedAt: DateTime.now().toUtc(),
      lineId: lineId?.trim(),
      whatsappNumber: whatsappNumber?.trim(),
      qrCodeUrl: qrCodeUrl?.trim(),
      attachedImages: attachedImages,
      notes: trimmedNotes,
    );

    _requests.insert(0, newRequest);
    await _persistLocally();

    // مزامنة إلى Supabase إن كان مهيأ
    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          await client
              .from('kingdom_owner_requests')
              .insert(newRequest.toMap());
        }
      } catch (e) {
        debugPrint('[KingdomApprovalService] Supabase insert failed: $e');
      }
    }

    return newRequest;
  }

  /// جلب الطلبات المعلقة للمالك العام
  Future<List<KingdomOwnerApprovalRequest>> fetchPendingRequests({
    String? kingdomId,
  }) async {
    await init();
    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          var query = client
              .from('kingdom_owner_requests')
              .select('*')
              .eq('status', ApprovalStatus.pendingApproval.key);
          if (kingdomId != null && kingdomId.isNotEmpty) {
            query = query.eq('kingdom_id', kingdomId);
          }
          final res = await query;
          for (final row in res) {
            final remoteReq = KingdomOwnerApprovalRequest.fromMap(
              Map<String, dynamic>.from(row as Map),
            );
            final idx = _requests.indexWhere((r) => r.id == remoteReq.id);
            if (idx == -1) {
              _requests.add(remoteReq);
            } else {
              _requests[idx] = remoteReq;
            }
          }
        }
      } catch (e) {
        debugPrint(
          '[KingdomApprovalService] Failed to fetch from Supabase: $e',
        );
      }
    }
    return _requests.where((r) {
      if (!r.isPending) return false;
      if (kingdomId != null &&
          kingdomId.isNotEmpty &&
          r.kingdomId != kingdomId) {
        return false;
      }
      return true;
    }).toList();
  }

  /// جلب جميع الطلبات للمراجعة وسجل التدقيق
  Future<List<KingdomOwnerApprovalRequest>> fetchAllRequests() async {
    await init();
    return List.unmodifiable(_requests);
  }

  /// جلب أحدث طلب لمستخدم معين لمملكة محددة
  Future<KingdomOwnerApprovalRequest?> getLatestRequestForUser({
    required String userId,
    required String kingdomId,
  }) async {
    await init();
    try {
      return _requests.firstWhere(
        (r) => r.userId == userId && r.kingdomId == kingdomId,
      );
    } catch (_) {
      return null;
    }
  }

  /// قبول طلب الاعتماد ومنح دور صاحب المملكة
  Future<KingdomOwnerApprovalRequest> approveRequest({
    required String requestId,
    required String reviewerId,
  }) async {
    await init();
    final index = _requests.indexWhere((r) => r.id == requestId);
    if (index == -1) {
      throw StateError('الطلب غير موجود');
    }

    final current = _requests[index];
    final updated = current.copyWith(
      status: ApprovalStatus.approved,
      reviewedAt: DateTime.now().toUtc(),
      reviewedBy: reviewerId,
    );
    _requests[index] = updated;
    await _persistLocally();

    // منح عضوية صاحب المملكة في ActiveKingdomService
    try {
      final activeKingdomService = ActiveKingdomService.instance;
      final kdNum = int.tryParse(current.kingdomId) ?? 1001;
      await activeKingdomService.addMembership(
        userId: current.userId,
        membership: KingdomMembership(
          id: 'mb-${current.userId}-$kdNum',
          kingdomId: 'k-$kdNum',
          userId: current.userId,
          kingdomNumber: kdNum,
          kingdomName: 'مملكة #$kdNum',
          roleInKingdom: AppRole.kingdomOwner,
          joinedAt: DateTime.now().toUtc(),
        ),
      );
    } catch (e) {
      debugPrint(
        '[KingdomApprovalService] Failed to auto-grant active kingdom membership: $e',
      );
    }

    // اعتماد حساب المستخدم وتعيين دوره في Supabase
    try {
      await SupabaseAuthService().approveUserAccount(
        userId: current.userId,
        role: AppRole.kingdomOwner,
        kingdomId: current.kingdomId,
      );
    } catch (e) {
      debugPrint(
        '[KingdomApprovalService] Failed to approve user account in Supabase: $e',
      );
    }

    // تحديث سجل الطلب في Supabase إن كان مهيأ
    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          await client
              .from('kingdom_owner_requests')
              .update({
                'status': ApprovalStatus.approved.key,
                'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                'reviewed_by': reviewerId,
              })
              .eq('id', requestId);
        }
      } catch (e) {
        debugPrint('[KingdomApprovalService] Supabase approve failed: $e');
      }
    }

    return updated;
  }

  /// رفض طلب الاعتماد مع تسجيل سبب الرفض
  Future<KingdomOwnerApprovalRequest> rejectRequest({
    required String requestId,
    required String reviewerId,
    required String reason,
  }) async {
    await init();
    final index = _requests.indexWhere((r) => r.id == requestId);
    if (index == -1) {
      throw StateError('الطلب غير موجود');
    }

    final current = _requests[index];
    final updated = current.copyWith(
      status: ApprovalStatus.rejected,
      reviewedAt: DateTime.now().toUtc(),
      reviewedBy: reviewerId,
      rejectionReason: reason.trim(),
    );
    _requests[index] = updated;
    await _persistLocally();

    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          await client
              .from('kingdom_owner_requests')
              .update({
                'status': ApprovalStatus.rejected.key,
                'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                'reviewed_by': reviewerId,
                'rejection_reason': reason.trim(),
              })
              .eq('id', requestId);
        }
      } catch (e) {
        debugPrint('[KingdomApprovalService] Supabase reject failed: $e');
      }
    }

    return updated;
  }

  /// تقديم طلب انضمام لمملكة
  Future<KingdomJoinRequest> submitJoinRequest({
    required String userId,
    required String userEmail,
    String? displayName,
    required int kingdomNumber,
    String? targetCoordinatorId,
    String? notes,
  }) async {
    await init();
    if (kingdomNumber <= 0) {
      throw ArgumentError('رقم المملكة يجب أن يكون موجباً');
    }

    // 1. منع الطلبات المتكررة المعلقة لنفس المستخدم ونفس المملكة
    final hasPending = _joinRequests.any(
      (r) =>
          r.userId == userId && r.kingdomNumber == kingdomNumber && r.isPending,
    );
    if (hasPending) {
      throw const DuplicateApprovalRequestException(
        'يوجد طلب انضمام معلق بالفعل لهذه المملكة',
      );
    }

    // 2. حماية معدل الطلبات
    final oneHourAgo = DateTime.now().toUtc().subtract(
      const Duration(hours: 1),
    );
    final recentCount = _joinRequests
        .where((r) => r.userId == userId && r.requestedAt.isAfter(oneHourAgo))
        .length;
    if (recentCount >= 5) {
      throw const ApprovalRateLimitException(
        'تم تجاوز الحد الأقصى لطلبات الانضمام خلال الساعة',
      );
    }

    final newJoinRequest = KingdomJoinRequest(
      id: 'join-${DateTime.now().millisecondsSinceEpoch}-${_joinRequests.length + 1}',
      userId: userId,
      userEmail: userEmail,
      userDisplayName: displayName,
      kingdomNumber: kingdomNumber,
      targetCoordinatorId: targetCoordinatorId,
      status: ApprovalStatus.pendingApproval,
      requestedAt: DateTime.now().toUtc(),
      notes: notes?.trim(),
    );

    _joinRequests.insert(0, newJoinRequest);
    await _persistLocally();

    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          await client
              .from('kingdom_join_requests')
              .insert(newJoinRequest.toMap());
        }
      } catch (e) {
        debugPrint(
          '[KingdomApprovalService] Supabase insert join request failed: $e',
        );
      }
    }

    return newJoinRequest;
  }

  /// جلب طلبات الانضمام المعلقة لمملكة معينة لصاحب المملكة أو المنسق
  Future<List<KingdomJoinRequest>> fetchPendingJoinRequestsForKingdom(
    int kingdomNumber,
  ) async {
    await init();
    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          final res = await client
              .from('kingdom_join_requests')
              .select('*')
              .eq('kingdom_number', kingdomNumber)
              .eq('status', ApprovalStatus.pendingApproval.key);
          for (final row in res) {
            final remoteReq = KingdomJoinRequest.fromMap(
              Map<String, dynamic>.from(row as Map),
            );
            final idx = _joinRequests.indexWhere((r) => r.id == remoteReq.id);
            if (idx == -1) {
              _joinRequests.add(remoteReq);
            } else {
              _joinRequests[idx] = remoteReq;
            }
          }
        }
      } catch (e) {
        debugPrint(
          '[KingdomApprovalService] Failed to fetch join requests from Supabase: $e',
        );
      }
    }

    return _joinRequests
        .where((r) => r.kingdomNumber == kingdomNumber && r.isPending)
        .toList();
  }

  /// قبول طلب الانضمام ومنح الدور المخصص (افتراضياً player)
  Future<KingdomJoinRequest> approveJoinRequest({
    required String requestId,
    required String reviewerId,
    AppRole assignedRole = AppRole.player,
  }) async {
    await init();
    final index = _joinRequests.indexWhere((r) => r.id == requestId);
    if (index == -1) {
      throw StateError('طلب الانضمام غير موجود');
    }

    final current = _joinRequests[index];
    final updated = current.copyWith(
      status: ApprovalStatus.approved,
      assignedRole: assignedRole,
      reviewedAt: DateTime.now().toUtc(),
      reviewedBy: reviewerId,
    );
    _joinRequests[index] = updated;
    await _persistLocally();

    // منح العضوية في المملكة النشطة
    try {
      final activeKingdomService = ActiveKingdomService.instance;
      await activeKingdomService.addMembership(
        userId: current.userId,
        membership: KingdomMembership(
          id: 'mb-${current.userId}-${current.kingdomNumber}',
          kingdomId: 'k-${current.kingdomNumber}',
          userId: current.userId,
          kingdomNumber: current.kingdomNumber,
          kingdomName: 'مملكة #${current.kingdomNumber}',
          roleInKingdom: assignedRole,
          joinedAt: DateTime.now().toUtc(),
        ),
      );
    } catch (e) {
      debugPrint(
        '[KingdomApprovalService] Failed to add kingdom membership: $e',
      );
    }

    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          await client
              .from('kingdom_join_requests')
              .update({
                'status': ApprovalStatus.approved.key,
                'assigned_role': assignedRole.name,
                'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                'reviewed_by': reviewerId,
              })
              .eq('id', requestId);
        }
      } catch (e) {
        debugPrint('[KingdomApprovalService] Supabase join approve failed: $e');
      }
    }

    return updated;
  }

  /// رفض طلب الانضمام مع سبب الرفض
  Future<KingdomJoinRequest> rejectJoinRequest({
    required String requestId,
    required String reviewerId,
    required String reason,
  }) async {
    await init();
    final index = _joinRequests.indexWhere((r) => r.id == requestId);
    if (index == -1) {
      throw StateError('طلب الانضمام غير موجود');
    }

    final current = _joinRequests[index];
    final updated = current.copyWith(
      status: ApprovalStatus.rejected,
      reviewedAt: DateTime.now().toUtc(),
      reviewedBy: reviewerId,
      rejectionReason: reason.trim(),
    );
    _joinRequests[index] = updated;
    await _persistLocally();

    if (SupabaseConfig.isConfigured) {
      try {
        final client = SupabaseAuthService().client;
        if (client != null) {
          await client
              .from('kingdom_join_requests')
              .update({
                'status': ApprovalStatus.rejected.key,
                'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                'reviewed_by': reviewerId,
                'rejection_reason': reason.trim(),
              })
              .eq('id', requestId);
        }
      } catch (e) {
        debugPrint('[KingdomApprovalService] Supabase join reject failed: $e');
      }
    }

    return updated;
  }

  /// مسح الذاكرة المحلية للاختبارات
  @visibleForTesting
  void clearForTesting() {
    _requests.clear();
    _joinRequests.clear();
    _isInitialized = true;
  }
}
