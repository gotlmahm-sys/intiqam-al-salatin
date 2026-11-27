import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../coordinator/models/coordinator_army_models.dart';
import '../../core/services/storage_scope_resolver.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/data_ownership_service.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../models/player_profile.dart';
import '../models/player_shared_snapshots.dart';
export '../models/player_shared_snapshots.dart';

/// خدمة مشاركة البيانات التكتيكية المحددة للاعب مع المنسق أو المملكة
/// - تضمن إرسال لقطة البيانات المصرح بها فقط دون رفع كامل الملف الشخصي
/// - لا تشترط تفعيل المزامنة السحابية الشخصية (Local-First by Default)
/// - تحفظ الاستجابة في سياق المملكة المشترك
class PlayerCoordinatorSharingService {
  static const String armyRecordsKey = 'coordinator_army_records_v1';
  static const String resourceRecordsKey = 'coordinator_shared_resources_v1';
  static const String speedupRecordsKey = 'coordinator_shared_speedups_v1';

  final StorageScopeResolver _scopeResolver;
  final ActiveKingdomService _kingdomService;
  final SupabaseAuthService _authService;

  PlayerCoordinatorSharingService({
    StorageScopeResolver? scopeResolver,
    ActiveKingdomService? kingdomService,
    SupabaseAuthService? authService,
  }) : _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _authService = authService ?? SupabaseAuthService.instance,
       _scopeResolver =
           scopeResolver ??
           StorageScopeResolver(
             authService: authService ?? SupabaseAuthService.instance,
           );

  int _resolveKingdom(int? kingdomNumber) {
    return kingdomNumber ?? _kingdomService.activeKingdomNumber ?? 1205;
  }

  /// 1. مشاركة لقطة الجيش مع المنسق
  Future<SharingResult> shareArmyWithCoordinator({
    required PlayerProfile profile,
    int? kingdomNumber,
    String? requestId,
    String? userId,
  }) async {
    final effectiveUserId = userId ?? (profile.id.isNotEmpty ? profile.id : _authService.currentSession.userId);
    final cleanUid = profile.playerUid.trim();
    final cleanCastle = profile.castleName.trim();
    if (cleanUid.isEmpty || cleanCastle.isEmpty) {
      return SharingResult(
        isSuccess: false,
        message: 'يرجى إكمال اسم القلعة ومعرف اللاعب (UID) قبل المشاركة.',
        timestamp: DateTime.now(),
      );
    }

    final effectiveKingdom = _resolveKingdom(
      kingdomNumber ?? profile.kingdomNumber,
    );
    final now = DateTime.now().toUtc();
    final recordId = 'rec_shared_${cleanUid}_${now.millisecondsSinceEpoch}';

    final record = CoordinatorArmyRecord(
      id: recordId,
      playerUid: cleanUid,
      castleName: cleanCastle,
      kingdomNumber: effectiveKingdom,
      allianceTag: profile.allianceTag.isNotEmpty ? profile.allianceTag : 'VIP',
      combatPower: profile.combatPower,
      troops: profile.troops,
      recordedAt: now,
      revisionVersion: 1,
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        armyRecordsKey,
        effectiveKingdom,
      );

      final rawList = prefs.getStringList(sharedKey) ?? [];
      final updatedList = List<String>.from(rawList);

      // إزالة أي سجل قديم مطابق لنفس المعرف إن وُجد وإدراج الأحدث
      updatedList.removeWhere((raw) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          return m['player_uid'] == cleanUid;
        } catch (_) {
          return false;
        }
      });
      updatedList.insert(0, record.toJson());
      await prefs.setStringList(sharedKey, updatedList);

      // حفظ طابع وقت آخر مشاركة للجيش
      final lastSharedKey = _buildLastSharedKey(
        'army',
        cleanUid,
        effectiveKingdom,
      );
      await prefs.setString(lastSharedKey, now.toIso8601String());

      // تسجيل المشاركة المستقلة في سجل ملكية البيانات
      await DataOwnershipService.instance.recordShare(
        DataShareRecord(
          id: recordId,
          playerUid: cleanUid,
          recipientRole: 'coordinator',
          kingdomNumber: effectiveKingdom,
          dataType: 'army',
          sharedAt: now,
          expiresAt: now.add(const Duration(days: 7)),
        ),
        userId: effectiveUserId,
      );

      // محاولة الرفع السحابي لسجل الجيش المشترك حصراً دون لمس player_castles
      await _uploadSharedArmyToCloud(record);

      return SharingResult(
        isSuccess: true,
        message: 'تمت مشاركة لقطة الجيش مع منسق المملكة بنجاح.',
        sharedRecordId: recordId,
        timestamp: now,
      );
    } catch (e) {
      debugPrint('⚠️ [SharingService] خطأ أثناء مشاركة الجيش: $e');
      return SharingResult(
        isSuccess: false,
        message: 'تعذر إتمام المشاركة: $e',
        timestamp: DateTime.now(),
      );
    }
  }

  /// 2. مشاركة لقطة الموارد مع المنسق
  Future<SharingResult> shareResourcesWithCoordinator({
    required PlayerProfile profile,
    int? kingdomNumber,
    String? requestId,
    String? userId,
  }) async {
    final effectiveUserId = userId ?? (profile.id.isNotEmpty ? profile.id : _authService.currentSession.userId);
    final cleanUid = profile.playerUid.trim();
    final cleanCastle = profile.castleName.trim();
    if (cleanUid.isEmpty || cleanCastle.isEmpty) {
      return SharingResult(
        isSuccess: false,
        message: 'يرجى إكمال اسم القلعة ومعرف اللاعب (UID) قبل المشاركة.',
        timestamp: DateTime.now(),
      );
    }

    final effectiveKingdom = _resolveKingdom(
      kingdomNumber ?? profile.kingdomNumber,
    );
    final now = DateTime.now().toUtc();
    final recordId = 'res_shared_${cleanUid}_${now.millisecondsSinceEpoch}';

    final record = PlayerSharedResourceRecord(
      id: recordId,
      playerUid: cleanUid,
      castleName: cleanCastle,
      kingdomNumber: effectiveKingdom,
      resources: profile.resources,
      sharedAt: now,
      requestId: requestId,
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        resourceRecordsKey,
        effectiveKingdom,
      );

      final rawList = prefs.getStringList(sharedKey) ?? [];
      final updatedList = List<String>.from(rawList);
      updatedList.removeWhere((raw) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          return m['player_uid'] == cleanUid;
        } catch (_) {
          return false;
        }
      });
      updatedList.insert(0, record.toJson());
      await prefs.setStringList(sharedKey, updatedList);

      final lastSharedKey = _buildLastSharedKey(
        'resources',
        cleanUid,
        effectiveKingdom,
      );
      await prefs.setString(lastSharedKey, now.toIso8601String());

      // تسجيل المشاركة المستقلة في سجل ملكية البيانات
      await DataOwnershipService.instance.recordShare(
        DataShareRecord(
          id: recordId,
          playerUid: cleanUid,
          recipientRole: 'coordinator',
          kingdomNumber: effectiveKingdom,
          dataType: 'resources',
          sharedAt: now,
          expiresAt: now.add(const Duration(days: 7)),
        ),
        userId: effectiveUserId,
      );

      return SharingResult(
        isSuccess: true,
        message: 'تمت مشاركة لقطة الموارد مع منسق المملكة بنجاح.',
        sharedRecordId: recordId,
        timestamp: now,
      );
    } catch (e) {
      debugPrint('⚠️ [SharingService] خطأ أثناء مشاركة الموارد: $e');
      return SharingResult(
        isSuccess: false,
        message: 'تعذر إتمام المشاركة: $e',
        timestamp: DateTime.now(),
      );
    }
  }

  /// 3. مشاركة لقطة التسريعات مع المنسق
  Future<SharingResult> shareSpeedupsWithCoordinator({
    required PlayerProfile profile,
    int? kingdomNumber,
    String? requestId,
    String? userId,
  }) async {
    final effectiveUserId = userId ?? (profile.id.isNotEmpty ? profile.id : _authService.currentSession.userId);
    final cleanUid = profile.playerUid.trim();
    final cleanCastle = profile.castleName.trim();
    if (cleanUid.isEmpty || cleanCastle.isEmpty) {
      return SharingResult(
        isSuccess: false,
        message: 'يرجى إكمال اسم القلعة ومعرف اللاعب (UID) قبل المشاركة.',
        timestamp: DateTime.now(),
      );
    }

    final effectiveKingdom = _resolveKingdom(
      kingdomNumber ?? profile.kingdomNumber,
    );
    final now = DateTime.now().toUtc();
    final recordId = 'spd_shared_${cleanUid}_${now.millisecondsSinceEpoch}';

    final record = PlayerSharedSpeedupRecord(
      id: recordId,
      playerUid: cleanUid,
      castleName: cleanCastle,
      kingdomNumber: effectiveKingdom,
      speedups: profile.speedups,
      totalHours: profile.speedups.totalHours,
      sharedAt: now,
      requestId: requestId,
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      final sharedKey = _scopeResolver.buildSharedKingdomKey(
        speedupRecordsKey,
        effectiveKingdom,
      );

      final rawList = prefs.getStringList(sharedKey) ?? [];
      final updatedList = List<String>.from(rawList);
      updatedList.removeWhere((raw) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          return m['player_uid'] == cleanUid;
        } catch (_) {
          return false;
        }
      });
      updatedList.insert(0, record.toJson());
      await prefs.setStringList(sharedKey, updatedList);

      final lastSharedKey = _buildLastSharedKey(
        'speedups',
        cleanUid,
        effectiveKingdom,
      );
      await prefs.setString(lastSharedKey, now.toIso8601String());

      // تسجيل المشاركة المستقلة في سجل ملكية البيانات
      await DataOwnershipService.instance.recordShare(
        DataShareRecord(
          id: recordId,
          playerUid: cleanUid,
          recipientRole: 'coordinator',
          kingdomNumber: effectiveKingdom,
          dataType: 'speedups',
          sharedAt: now,
          expiresAt: now.add(const Duration(days: 7)),
        ),
        userId: effectiveUserId,
      );

      return SharingResult(
        isSuccess: true,
        message: 'تمت مشاركة لقطة التسريعات مع منسق المملكة بنجاح.',
        sharedRecordId: recordId,
        timestamp: now,
      );
    } catch (e) {
      debugPrint('⚠️ [SharingService] خطأ أثناء مشاركة التسريعات: $e');
      return SharingResult(
        isSuccess: false,
        message: 'تعذر إتمام المشاركة: $e',
        timestamp: DateTime.now(),
      );
    }
  }

  /// إلغاء مشاركة فورية لسجل مشاركة (Revoke Consent)
  Future<bool> revokeShare({
    required String dataType,
    required String playerUid,
    required int kingdomNumber,
    String? userId,
  }) async {
    return DataOwnershipService.instance.revokeShare(
      dataType: dataType,
      playerUid: playerUid,
      kingdomNumber: kingdomNumber,
      userId: userId,
    );
  }

  /// استرجاع تاريخ آخر عملية مشاركة
  Future<DateTime?> getLastSharedTimestamp(
    String type,
    String playerUid, {
    int? kingdomNumber,
  }) async {
    final cleanUid = playerUid.trim();
    if (cleanUid.isEmpty) return null;
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final key = _buildLastSharedKey(type, cleanUid, effectiveKingdom);
    final str = prefs.getString(key);
    if (str == null || str.isEmpty) return null;
    return DateTime.tryParse(str)?.toLocal();
  }

  /// استرجاع كافة لقطات الموارد المشتركة في المملكة (للمنسق)
  Future<List<PlayerSharedResourceRecord>> getKingdomSharedResources({
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      resourceRecordsKey,
      effectiveKingdom,
    );
    final rawList = prefs.getStringList(sharedKey) ?? [];
    final list = <PlayerSharedResourceRecord>[];
    for (final raw in rawList) {
      try {
        list.add(PlayerSharedResourceRecord.fromJson(raw));
      } catch (_) {}
    }
    list.sort((a, b) => b.sharedAt.compareTo(a.sharedAt));
    return list;
  }

  /// استرجاع كافة لقطات التسريعات المشتركة في المملكة (للمنسق)
  Future<List<PlayerSharedSpeedupRecord>> getKingdomSharedSpeedups({
    int? kingdomNumber,
  }) async {
    final effectiveKingdom = _resolveKingdom(kingdomNumber);
    final prefs = await SharedPreferences.getInstance();
    final sharedKey = _scopeResolver.buildSharedKingdomKey(
      speedupRecordsKey,
      effectiveKingdom,
    );
    final rawList = prefs.getStringList(sharedKey) ?? [];
    final list = <PlayerSharedSpeedupRecord>[];
    for (final raw in rawList) {
      try {
        list.add(PlayerSharedSpeedupRecord.fromJson(raw));
      } catch (_) {}
    }
    list.sort((a, b) => b.sharedAt.compareTo(a.sharedAt));
    return list;
  }

  String _buildLastSharedKey(String type, String uid, int kingdomNumber) {
    return 'intiqam_last_shared_${type}_${uid}_k$kingdomNumber';
  }

  /// رفع لقطة الجيش المشتركة إلى السحابة إن وُجد اتصال ومصادقة
  Future<void> _uploadSharedArmyToCloud(CoordinatorArmyRecord record) async {
    try {
      if (!SupabaseService.isInitialized || !_authService.isAuthenticated) {
        return;
      }
      final client = SupabaseService.client;
      if (client == null) return;

      await client.from('coordinator_army_records').upsert({
        'id': record.id,
        'player_uid': record.playerUid,
        'castle_name': record.castleName,
        'kingdom_number': record.kingdomNumber,
        'alliance_tag': record.allianceTag,
        'combat_power': record.combatPower,
        'troops': record.troops.toMap(),
        'recorded_at': record.recordedAt.toIso8601String(),
        'revision_version': record.revisionVersion,
      });
    } catch (e) {
      debugPrint(
        'ℹ️ [SharingService] حفظ محلي ناجح، تعذر الرفع السحابي الفوري: $e',
      );
    }
  }
}
