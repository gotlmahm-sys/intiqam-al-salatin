import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../core/config/supabase_config.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../rbac/models/rbac_models.dart';

/// نوع الدعوة الهرمية المعتمد (Phase 1)
enum HierarchicalInvitationType {
  kingdomOwnerInvite,
  memberInvite,
}

/// حالة الدعوة
enum HierarchicalInvitationStatus {
  active,
  consumed,
  revoked,
  expired,
}

/// سجل حصة مملكة (public.kingdom_quotas)
class KingdomQuotaRecord {
  final String kingdomId;
  final int kingdomNumber;
  final int maxTotalAccounts;
  final Map<String, int> roleLimits;
  final int activeAccounts;

  const KingdomQuotaRecord({
    required this.kingdomId,
    required this.kingdomNumber,
    required this.maxTotalAccounts,
    this.roleLimits = const {'kingdom_owner': 1, 'coordinator': 10, 'player': 189},
    this.activeAccounts = 0,
  });

  bool get isOverQuota => activeAccounts > maxTotalAccounts;
}

/// سجل دعوة هرمية بتجزئة SHA-256 فقط
class HierarchicalInvitation {
  final String id;
  final String tokenHash;
  final String targetEmail;
  final HierarchicalInvitationType invitationType;
  final String kingdomId;
  final int kingdomNumber;
  final String kingdomName;
  final AppRole targetRole;
  final HierarchicalInvitationStatus status;
  final DateTime expiresAt;
  final String createdBy;
  final String? consumedBy;
  final DateTime? consumedAt;

  const HierarchicalInvitation({
    required this.id,
    required this.tokenHash,
    required this.targetEmail,
    required this.invitationType,
    required this.kingdomId,
    required this.kingdomNumber,
    this.kingdomName = '',
    required this.targetRole,
    this.status = HierarchicalInvitationStatus.active,
    required this.expiresAt,
    required this.createdBy,
    this.consumedBy,
    this.consumedAt,
  });

  bool get isExpired =>
      status == HierarchicalInvitationStatus.expired ||
      DateTime.now().toUtc().isAfter(expiresAt);

  HierarchicalInvitation copyWith({
    HierarchicalInvitationStatus? status,
    String? consumedBy,
    DateTime? consumedAt,
  }) {
    return HierarchicalInvitation(
      id: id,
      tokenHash: tokenHash,
      targetEmail: targetEmail,
      invitationType: invitationType,
      kingdomId: kingdomId,
      kingdomNumber: kingdomNumber,
      kingdomName: kingdomName,
      targetRole: targetRole,
      status: status ?? this.status,
      expiresAt: expiresAt,
      createdBy: createdBy,
      consumedBy: consumedBy ?? this.consumedBy,
      consumedAt: consumedAt ?? this.consumedAt,
    );
  }
}

/// نتيجة التحقق من رمز الدعوة
class TokenVerificationResult {
  final bool valid;
  final String? invitationId;
  final String? targetEmail;
  final String? kingdomId;
  final int? kingdomNumber;
  final String? kingdomName;
  final AppRole? targetRole;
  final String? errorMessage;

  const TokenVerificationResult({
    required this.valid,
    this.invitationId,
    this.targetEmail,
    this.kingdomId,
    this.kingdomNumber,
    this.kingdomName,
    this.targetRole,
    this.errorMessage,
  });
}

/// نتيجة إنشاء الدعوة (يحمل الرمز الخام لمرة واحدة فقط للعرض للمُصدر)
class CreatedInvitationResult {
  final HierarchicalInvitation invitation;
  final String rawToken;

  const CreatedInvitationResult({
    required this.invitation,
    required this.rawToken,
  });
}

/// نتيجة تحديث الحصص
class QuotaUpdateResult {
  final KingdomQuotaRecord quota;
  final bool overQuotaWarning;

  const QuotaUpdateResult({
    required this.quota,
    required this.overQuotaWarning,
  });
}

/// خدمة الدعوات الهرمية والحصص الذرية (Phase 1)
/// - Owner يصدر دعوات قادة الممالك ويضبط الحصص.
/// - Kingdom Owner يصدر دعوات أعضاء مملكته (ضمن السقف الذري).
/// - المنسق (Coordinator) واللاعب مرفوضان صراحة من إصدار أو قراءة الدعوات.
class HierarchicalInviteService {
  static final HierarchicalInviteService instance = HierarchicalInviteService._();
  HierarchicalInviteService._();

  final Map<String, KingdomQuotaRecord> _localQuotas = {};
  final List<HierarchicalInvitation> _localInvitations = [];
  final Map<String, int> _localRoleCounts = {};
  bool _mutexBusy = false;

  static String hashToken(String rawToken) {
    return sha256.convert(utf8.encode(rawToken.trim())).toString();
  }

  static String generateSecureToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<T> _withLock<T>(Future<T> Function() action) async {
    while (_mutexBusy) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    _mutexBusy = true;
    try {
      return await action();
    } finally {
      _mutexBusy = false;
    }
  }

  void seedLocalQuotaForTesting(
    KingdomQuotaRecord quota, {
    Map<String, int> activeRoleCounts = const {},
  }) {
    _localQuotas[quota.kingdomId] = quota;
    activeRoleCounts.forEach((role, count) {
      _localRoleCounts['${quota.kingdomId}:$role'] = count;
    });
  }

  void clearLocalStateForTesting() {
    _localQuotas.clear();
    _localInvitations.clear();
    _localRoleCounts.clear();
  }

  /// 1. Owner: إنشاء دعوة قائد مملكة
  Future<CreatedInvitationResult> ownerCreateKingdomInvitation({
    required String kingdomId,
    required int kingdomNumber,
    String kingdomName = '',
    required String targetEmail,
    int ttlHours = 48,
    AppRole? callerRoleOverride,
    String? callerIdOverride,
  }) async {
    final session = SupabaseAuthService.instance.currentSession;
    final role = callerRoleOverride ?? session.primaryRole;
    final callerId = callerIdOverride ?? session.userId;

    if (role != AppRole.owner) {
      throw UnauthorizedOperationException(
        message: 'غير مصرح: إصدار دعوات قادة الممالك محصور بـ Owner فقط.',
        operation: 'owner_create_kingdom_invitation',
        role: role,
      );
    }

    final cleanEmail = targetEmail.trim().toLowerCase();
    if (cleanEmail.isEmpty) {
      throw ArgumentError('البريد الإلكتروني المستهدف مطلوب.');
    }

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final res = await SupabaseService.client!.rpc(
        'owner_create_kingdom_invitation',
        params: {
          'p_kingdom_id': kingdomId,
          'p_target_email': cleanEmail,
          'p_ttl_hours': ttlHours,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      final rawToken = map['raw_token']?.toString() ?? '';
      final inv = HierarchicalInvitation(
        id: map['invitation_id'].toString(),
        tokenHash: hashToken(rawToken),
        targetEmail: cleanEmail,
        invitationType: HierarchicalInvitationType.kingdomOwnerInvite,
        kingdomId: kingdomId,
        kingdomNumber: kingdomNumber,
        kingdomName: kingdomName,
        targetRole: AppRole.kingdomOwner,
        expiresAt: DateTime.parse(map['expires_at'].toString()).toUtc(),
        createdBy: callerId,
      );
      return CreatedInvitationResult(invitation: inv, rawToken: rawToken);
    }

    return _withLock(() async {
      final rawToken = generateSecureToken();
      final inv = HierarchicalInvitation(
        id: 'inv_ko_${DateTime.now().microsecondsSinceEpoch}',
        tokenHash: hashToken(rawToken),
        targetEmail: cleanEmail,
        invitationType: HierarchicalInvitationType.kingdomOwnerInvite,
        kingdomId: kingdomId,
        kingdomNumber: kingdomNumber,
        kingdomName: kingdomName,
        targetRole: AppRole.kingdomOwner,
        expiresAt: DateTime.now().toUtc().add(Duration(hours: ttlHours)),
        createdBy: callerId,
      );
      _localInvitations.insert(0, inv);
      return CreatedInvitationResult(invitation: inv, rawToken: rawToken);
    });
  }

  /// 2. Owner: تحديث حصص المملكة (يسمح بالتقليص مع تحذير دون تعطيل الحسابات الحالية)
  Future<QuotaUpdateResult> ownerUpdateKingdomQuotas({
    required String kingdomId,
    required int kingdomNumber,
    required int maxTotalAccounts,
    Map<String, int>? roleLimits,
    AppRole? callerRoleOverride,
  }) async {
    final role =
        callerRoleOverride ?? SupabaseAuthService.instance.currentSession.primaryRole;
    if (role != AppRole.owner) {
      throw UnauthorizedOperationException(
        message: 'غير مصرح: تعديل حصص الممالك محصور بـ Owner فقط.',
        operation: 'owner_update_kingdom_quotas',
        role: role,
      );
    }
    if (maxTotalAccounts < 1) {
      throw ArgumentError('الحد الأقصى للحسابات يجب أن يكون 1 على الأقل.');
    }

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final res = await SupabaseService.client!.rpc(
        'owner_update_kingdom_quotas',
        params: {
          'p_kingdom_id': kingdomId,
          'p_max_total_accounts': maxTotalAccounts,
          'p_role_limits': ?roleLimits,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      final active = (map['active_accounts'] as num?)?.toInt() ?? 0;
      final quota = KingdomQuotaRecord(
        kingdomId: kingdomId,
        kingdomNumber: kingdomNumber,
        maxTotalAccounts: maxTotalAccounts,
        roleLimits: roleLimits ?? const {'kingdom_owner': 1, 'coordinator': 10, 'player': 189},
        activeAccounts: active,
      );
      return QuotaUpdateResult(
        quota: quota,
        overQuotaWarning: map['over_quota_warning'] == true,
      );
    }

    return _withLock(() async {
      final existing = _localQuotas[kingdomId];
      final active = existing?.activeAccounts ?? 0;
      final updated = KingdomQuotaRecord(
        kingdomId: kingdomId,
        kingdomNumber: kingdomNumber,
        maxTotalAccounts: maxTotalAccounts,
        roleLimits: roleLimits ?? existing?.roleLimits ?? const {'kingdom_owner': 1, 'coordinator': 10, 'player': 189},
        activeAccounts: active,
      );
      _localQuotas[kingdomId] = updated;
      return QuotaUpdateResult(
        quota: updated,
        overQuotaWarning: active > maxTotalAccounts,
      );
    });
  }

  /// 3. Kingdom Owner: إصدار دعوة عضو ذرياً (يرفض المنسق واللاعب صراحة)
  Future<CreatedInvitationResult> kingdomOwnerCreateMemberInvitation({
    required String kingdomId,
    required int kingdomNumber,
    String kingdomName = '',
    required String targetEmail,
    AppRole targetRole = AppRole.player,
    int ttlHours = 48,
    AppRole? callerRoleOverride,
    String? callerIdOverride,
  }) async {
    final session = SupabaseAuthService.instance.currentSession;
    final role = callerRoleOverride ?? session.primaryRole;
    final callerId = callerIdOverride ?? session.userId;

    if (role != AppRole.kingdomOwner) {
      throw UnauthorizedOperationException(
        message: 'غير مصرح: إصدار دعوات الأعضاء محصور بقائد المملكة فقط.',
        operation: 'kingdom_owner_create_member_invitation',
        role: role,
      );
    }
    if (targetRole != AppRole.coordinator && targetRole != AppRole.player) {
      throw ArgumentError('الدور المستهدف غير مسموح به في دعوات الأعضاء.');
    }
    final cleanEmail = targetEmail.trim().toLowerCase();
    if (cleanEmail.isEmpty) {
      throw ArgumentError('البريد الإلكتروني المستهدف مطلوب.');
    }

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final res = await SupabaseService.client!.rpc(
        'kingdom_owner_create_member_invitation',
        params: {
          'p_kingdom_id': kingdomId,
          'p_target_email': cleanEmail,
          'p_target_role': targetRole.apiKey,
          'p_ttl_hours': ttlHours,
        },
      );
      final map = Map<String, dynamic>.from(res as Map);
      final rawToken = map['raw_token']?.toString() ?? '';
      final inv = HierarchicalInvitation(
        id: map['invitation_id'].toString(),
        tokenHash: hashToken(rawToken),
        targetEmail: cleanEmail,
        invitationType: HierarchicalInvitationType.memberInvite,
        kingdomId: kingdomId,
        kingdomNumber: kingdomNumber,
        kingdomName: kingdomName,
        targetRole: targetRole,
        expiresAt: DateTime.parse(map['expires_at'].toString()).toUtc(),
        createdBy: callerId,
      );
      return CreatedInvitationResult(invitation: inv, rawToken: rawToken);
    }

    return _withLock(() async {
      final quota = _localQuotas[kingdomId] ??
          KingdomQuotaRecord(
            kingdomId: kingdomId,
            kingdomNumber: kingdomNumber,
            maxTotalAccounts: 200,
          );
      final now = DateTime.now().toUtc();
      final pendingTotal = _localInvitations
          .where(
            (i) =>
                i.kingdomId == kingdomId &&
                i.status == HierarchicalInvitationStatus.active &&
                i.expiresAt.isAfter(now),
          )
          .length;

      if (quota.activeAccounts + pendingTotal + 1 > quota.maxTotalAccounts) {
        throw StateError(
          'تم استنفاد حصة المملكة الإجمالية (${quota.activeAccounts + pendingTotal}/${quota.maxTotalAccounts}).',
        );
      }

      final roleKey = targetRole.apiKey;
      final roleLimit = quota.roleLimits[roleKey];
      if (roleLimit != null) {
        final activeRole = _localRoleCounts['$kingdomId:$roleKey'] ?? 0;
        final pendingRole = _localInvitations
            .where(
              (i) =>
                  i.kingdomId == kingdomId &&
                  i.status == HierarchicalInvitationStatus.active &&
                  i.expiresAt.isAfter(now) &&
                  i.targetRole == targetRole,
            )
            .length;
        if (activeRole + pendingRole + 1 > roleLimit) {
          throw StateError(
            'تم استنفاد حصة الدور ($roleKey) داخل المملكة ($roleLimit).',
          );
        }
      }

      final rawToken = generateSecureToken();
      final inv = HierarchicalInvitation(
        id: 'inv_m_${DateTime.now().microsecondsSinceEpoch}_${_localInvitations.length}',
        tokenHash: hashToken(rawToken),
        targetEmail: cleanEmail,
        invitationType: HierarchicalInvitationType.memberInvite,
        kingdomId: kingdomId,
        kingdomNumber: kingdomNumber,
        kingdomName: kingdomName,
        targetRole: targetRole,
        expiresAt: now.add(Duration(hours: ttlHours)),
        createdBy: callerId,
      );
      _localInvitations.insert(0, inv);
      return CreatedInvitationResult(invitation: inv, rawToken: rawToken);
    });
  }

  /// 4. التحقق من رمز الدعوة قبل التسجيل (لا يستهلك الرمز)
  Future<TokenVerificationResult> verifyInvitationToken(String rawToken) async {
    final clean = rawToken.trim();
    if (clean.length < 16) {
      return const TokenVerificationResult(
        valid: false,
        errorMessage: 'صيغة رمز الدعوة غير صالحة.',
      );
    }

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final res = await SupabaseService.client!.rpc(
        'verify_invitation_token',
        params: {'p_raw_token': clean},
      );
      final map = Map<String, dynamic>.from(res as Map);
      if (map['valid'] != true) {
        return TokenVerificationResult(
          valid: false,
          errorMessage: map['error']?.toString() ?? 'رمز الدعوة غير صالح.',
        );
      }
      return TokenVerificationResult(
        valid: true,
        invitationId: map['invitation_id']?.toString(),
        targetEmail: map['target_email']?.toString(),
        kingdomId: map['kingdom_id']?.toString(),
        kingdomNumber: (map['kingdom_number'] as num?)?.toInt(),
        kingdomName: map['kingdom_name']?.toString(),
        targetRole: AppRoleExtension.fromApiKey(map['target_role']?.toString()),
      );
    }

    final hash = hashToken(clean);
    for (final inv in _localInvitations) {
      if (inv.tokenHash == hash) {
        if (inv.status == HierarchicalInvitationStatus.consumed) {
          return const TokenVerificationResult(
            valid: false,
            errorMessage: 'تم استخدام هذه الدعوة مسبقاً.',
          );
        }
        if (inv.status == HierarchicalInvitationStatus.revoked) {
          return const TokenVerificationResult(
            valid: false,
            errorMessage: 'تم إلغاء هذه الدعوة.',
          );
        }
        if (inv.isExpired) {
          return const TokenVerificationResult(
            valid: false,
            errorMessage: 'انتهت صلاحية هذه الدعوة.',
          );
        }
        return TokenVerificationResult(
          valid: true,
          invitationId: inv.id,
          targetEmail: inv.targetEmail,
          kingdomId: inv.kingdomId,
          kingdomNumber: inv.kingdomNumber,
          kingdomName: inv.kingdomName,
          targetRole: inv.targetRole,
        );
      }
    }
    return const TokenVerificationResult(
      valid: false,
      errorMessage: 'رمز الدعوة غير موجود.',
    );
  }

  /// 5. إلغاء الدعوة وتحرير المقعد المحجوز
  Future<bool> revokeInvitation(
    String invitationId, {
    AppRole? callerRoleOverride,
  }) async {
    final role =
        callerRoleOverride ?? SupabaseAuthService.instance.currentSession.primaryRole;
    if (role != AppRole.owner && role != AppRole.kingdomOwner) {
      throw UnauthorizedOperationException(
        message: 'غير مصرح بإلغاء الدعوات.',
        operation: 'revoke_invitation',
        role: role,
      );
    }

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final res = await SupabaseService.client!.rpc(
        'revoke_invitation',
        params: {'p_invitation_id': invitationId},
      );
      return res == true;
    }

    return _withLock(() async {
      final idx = _localInvitations.indexWhere((i) => i.id == invitationId);
      if (idx < 0) return false;
      final inv = _localInvitations[idx];
      if (role == AppRole.kingdomOwner &&
          inv.invitationType != HierarchicalInvitationType.memberInvite) {
        throw UnauthorizedOperationException(
          message: 'لا يمكن لقائد المملكة إلغاء دعوة قائد مملكة.',
          operation: 'revoke_invitation',
          role: role,
        );
      }
      if (inv.status != HierarchicalInvitationStatus.active) return false;
      _localInvitations[idx] = inv.copyWith(
        status: HierarchicalInvitationStatus.revoked,
      );
      return true;
    });
  }

  /// 6. قبول الدعوة وإنشاء الحساب عبر Edge Function accept-invitation مع Idempotency-Key
  Future<Map<String, dynamic>> acceptInvitation({
    required String rawToken,
    required String email,
    required String password,
    String displayName = '',
    String inGameUid = '',
    String? idempotencyKey,
  }) async {
    final cleanToken = rawToken.trim();
    final cleanEmail = email.trim().toLowerCase();
    final key = idempotencyKey ?? 'acc_${hashToken(cleanToken).substring(0, 16)}';

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final response = await SupabaseService.client!.functions.invoke(
        'accept-invitation',
        headers: {'idempotency-key': key},
        body: {
          'rawToken': cleanToken,
          'email': cleanEmail,
          'password': password,
          'displayName': displayName,
          'inGameUid': inGameUid,
        },
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{'success': false};
      return data;
    }

    return _withLock(() async {
      final verification = await verifyInvitationToken(cleanToken);
      if (!verification.valid) {
        return {
          'success': false,
          'error': verification.errorMessage ?? 'رمز الدعوة غير صالح.',
        };
      }
      if (verification.targetEmail != null &&
          verification.targetEmail!.isNotEmpty &&
          verification.targetEmail!.toLowerCase() != cleanEmail) {
        return {
          'success': false,
          'error': 'هذا الرمز مربوط ببريد إلكتروني آخر.',
        };
      }
      final idx = _localInvitations.indexWhere(
        (i) => i.id == verification.invitationId,
      );
      if (idx >= 0) {
        _localInvitations[idx] = _localInvitations[idx].copyWith(
          status: HierarchicalInvitationStatus.consumed,
          consumedAt: DateTime.now().toUtc(),
          consumedBy: 'usr_${DateTime.now().microsecondsSinceEpoch}',
        );
      }
      return {
        'success': true,
        'kingdomId': verification.kingdomId,
        'kingdomNumber': verification.kingdomNumber,
        'role': verification.targetRole?.apiKey ?? 'player',
      };
    });
  }
}
