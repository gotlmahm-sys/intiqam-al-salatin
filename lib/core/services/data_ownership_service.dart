import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'storage_scope_resolver.dart';
import 'supabase_auth_service.dart';
import 'supabase_service.dart';

/// مستويات ملكية وتخزين البيانات الثلاثة
enum DataStorageTier {
  /// 1. محلي فقط: على هذا الجهاز حصراً، لا يُرفع لأي خادم، لا يصل له أي دور، ويزول بفقدان الجهاز
  localOnly,

  /// 2. محلي مع مزامنة سحابية اختيارية: مزامنة مشفرة خاصة باللاعب بين أجهزته لنفس الحساب دون كشفها للمنسق أو المالك
  cloudSynced,

  /// 3. مشاركة خلفية تكتيكية معتمدة: بيانات محددة صراحة يوافق اللاعب على إرسالها للمنسق/المملكة مع حق الإلغاء الفوري
  backendShared,
}

/// فئات البيانات الشخصية القابلة للتحكم في المزامنة
enum SyncDataCategory {
  /// القلعة والمستويات الأساسية (المباني، الأمير، المجد، النسر، المارد)
  castleStats,

  /// مخزون وتشكيلات الجيش
  armyInventory,

  /// مخزون الموارد والصناديق
  resourcesInventory,

  /// مخزون واستحقاقات التسريعات
  speedupsInventory,

  /// قوالب الحاسبات والتفضيلات الشخصية
  calculatorTemplates,
}

/// تفضيلات مزامنة الفئات الشخصية للحساب
class SyncCategoryPreferences {
  final bool syncCastleStats;
  final bool syncArmy;
  final bool syncResources;
  final bool syncSpeedups;
  final bool syncTemplates;

  const SyncCategoryPreferences({
    this.syncCastleStats = true,
    this.syncArmy = true,
    this.syncResources = true,
    this.syncSpeedups = true,
    this.syncTemplates = true,
  });

  bool isCategoryEnabled(SyncDataCategory category) {
    switch (category) {
      case SyncDataCategory.castleStats:
        return syncCastleStats;
      case SyncDataCategory.armyInventory:
        return syncArmy;
      case SyncDataCategory.resourcesInventory:
        return syncResources;
      case SyncDataCategory.speedupsInventory:
        return syncSpeedups;
      case SyncDataCategory.calculatorTemplates:
        return syncTemplates;
    }
  }

  SyncCategoryPreferences copyWith({
    bool? syncCastleStats,
    bool? syncArmy,
    bool? syncResources,
    bool? syncSpeedups,
    bool? syncTemplates,
  }) {
    return SyncCategoryPreferences(
      syncCastleStats: syncCastleStats ?? this.syncCastleStats,
      syncArmy: syncArmy ?? this.syncArmy,
      syncResources: syncResources ?? this.syncResources,
      syncSpeedups: syncSpeedups ?? this.syncSpeedups,
      syncTemplates: syncTemplates ?? this.syncTemplates,
    );
  }

  Map<String, dynamic> toMap() => {
    'sync_castle_stats': syncCastleStats,
    'sync_army': syncArmy,
    'sync_resources': syncResources,
    'sync_speedups': syncSpeedups,
    'sync_templates': syncTemplates,
  };

  factory SyncCategoryPreferences.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const SyncCategoryPreferences();
    return SyncCategoryPreferences(
      syncCastleStats: map['sync_castle_stats'] as bool? ?? true,
      syncArmy: map['sync_army'] as bool? ?? true,
      syncResources: map['sync_resources'] as bool? ?? true,
      syncSpeedups: map['sync_speedups'] as bool? ?? true,
      syncTemplates: map['sync_templates'] as bool? ?? true,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory SyncCategoryPreferences.fromJson(String source) {
    try {
      return SyncCategoryPreferences.fromMap(
        jsonDecode(source) as Map<String, dynamic>,
      );
    } catch (_) {
      return const SyncCategoryPreferences();
    }
  }
}

/// سجل مشاركة نشط يوثق اللقطات المشتركة مع المنسق أو المملكة
class DataShareRecord {
  final String id;
  final String playerUid;
  final String recipientRole; // coordinator, kingdom
  final int kingdomNumber;
  final String dataType; // army, resources, speedups
  final DateTime sharedAt;
  final DateTime? expiresAt;
  final bool isRevoked;

  const DataShareRecord({
    required this.id,
    required this.playerUid,
    required this.recipientRole,
    required this.kingdomNumber,
    required this.dataType,
    required this.sharedAt,
    this.expiresAt,
    this.isRevoked = false,
  });

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);
  bool get isActive => !isRevoked && !isExpired;

  DataShareRecord copyWith({
    bool? isRevoked,
    DateTime? expiresAt,
  }) {
    return DataShareRecord(
      id: id,
      playerUid: playerUid,
      recipientRole: recipientRole,
      kingdomNumber: kingdomNumber,
      dataType: dataType,
      sharedAt: sharedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      isRevoked: isRevoked ?? this.isRevoked,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'player_uid': playerUid,
    'recipient_role': recipientRole,
    'kingdom_number': kingdomNumber,
    'data_type': dataType,
    'shared_at': sharedAt.toIso8601String(),
    'expires_at': expiresAt?.toIso8601String(),
    'is_revoked': isRevoked,
  };

  factory DataShareRecord.fromMap(Map<String, dynamic> map) {
    return DataShareRecord(
      id: map['id']?.toString() ?? '',
      playerUid: map['player_uid']?.toString() ?? '',
      recipientRole: map['recipient_role']?.toString() ?? 'coordinator',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 1205,
      dataType: map['data_type']?.toString() ?? 'army',
      sharedAt: DateTime.tryParse(map['shared_at']?.toString() ?? '') ?? DateTime.now(),
      expiresAt: map['expires_at'] != null ? DateTime.tryParse(map['expires_at'].toString()) : null,
      isRevoked: map['is_revoked'] as bool? ?? false,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory DataShareRecord.fromJson(String source) =>
      DataShareRecord.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// خدمة إدارة ملكية البيانات وسياسات التخزين والمزامنة والمشاركة المستقلة
class DataOwnershipService {
  static final DataOwnershipService _instance = DataOwnershipService._internal();
  factory DataOwnershipService({
    StorageScopeResolver? scopeResolver,
    SupabaseAuthService? authService,
  }) {
    if (scopeResolver != null || authService != null) {
      return DataOwnershipService._withDependencies(
        scopeResolver: scopeResolver,
        authService: authService,
      );
    }
    return _instance;
  }
  static DataOwnershipService get instance => _instance;

  final StorageScopeResolver _scopeResolver;
  final SupabaseAuthService _authService;

  DataOwnershipService._internal()
      : _scopeResolver = StorageScopeResolver(),
        _authService = SupabaseAuthService.instance;

  DataOwnershipService._withDependencies({
    StorageScopeResolver? scopeResolver,
    SupabaseAuthService? authService,
  })  : _scopeResolver = scopeResolver ?? StorageScopeResolver(),
        _authService = authService ?? SupabaseAuthService.instance;

  static const String _categoriesPrefBaseKey = 'data_sync_categories_v1';
  static const String _lastSyncTimeBaseKey = 'last_successful_sync_time_v1';
  static const String _activeSharesBaseKey = 'active_data_shares_v1';

  String _resolveUserId(String? userId) {
    if (userId != null && userId.isNotEmpty) return userId;
    final session = _authService.currentSession;
    return session.isAuthenticated ? session.userId : 'guest';
  }

  /// 1. استرجاع تفضيلات مزامنة الفئات للحساب
  Future<SyncCategoryPreferences> getCategoryPreferences({String? userId}) async {
    final effectiveId = _resolveUserId(userId);
    if (effectiveId == 'guest') return const SyncCategoryPreferences();

    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKey(_categoriesPrefBaseKey, effectiveId);
    final jsonStr = prefs.getString(key);
    if (jsonStr == null || jsonStr.isEmpty) {
      return const SyncCategoryPreferences();
    }
    return SyncCategoryPreferences.fromJson(jsonStr);
  }

  /// حفظ تفضيلات مزامنة الفئات للحساب
  Future<void> saveCategoryPreferences(
    SyncCategoryPreferences prefsObj, {
    String? userId,
  }) async {
    final effectiveId = _resolveUserId(userId);
    if (effectiveId == 'guest') return;

    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKey(_categoriesPrefBaseKey, effectiveId);
    await prefs.setString(key, prefsObj.toJson());
  }

  /// تحديد مستوى تخزين فئة بيانات معينة للحساب
  Future<DataStorageTier> resolveTierForCategory(
    SyncDataCategory category, {
    required bool isGlobalSyncEnabled,
    String? userId,
  }) async {
    if (!isGlobalSyncEnabled) {
      return DataStorageTier.localOnly;
    }
    final prefs = await getCategoryPreferences(userId: userId);
    if (prefs.isCategoryEnabled(category)) {
      return DataStorageTier.cloudSynced;
    }
    return DataStorageTier.localOnly;
  }

  /// 2. إدارة طابع وقت آخر مزامنة ناجحة
  Future<DateTime?> getLastSuccessfulSyncTime({String? userId}) async {
    final effectiveId = _resolveUserId(userId);
    if (effectiveId == 'guest') return null;

    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKey(_lastSyncTimeBaseKey, effectiveId);
    final str = prefs.getString(key);
    if (str == null || str.isEmpty) return null;
    return DateTime.tryParse(str)?.toLocal();
  }

  Future<void> recordSuccessfulSyncTime({String? userId, DateTime? timestamp}) async {
    final effectiveId = _resolveUserId(userId);
    if (effectiveId == 'guest') return;

    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKey(_lastSyncTimeBaseKey, effectiveId);
    await prefs.setString(key, (timestamp ?? DateTime.now()).toUtc().toIso8601String());
  }

  /// 3. إدارة ومتابعة المشاركات التكتيكية المستقلة (Backend Shared Snapshots)
  Future<List<DataShareRecord>> getActiveShares({String? userId}) async {
    final effectiveId = _resolveUserId(userId);
    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKey(_activeSharesBaseKey, effectiveId);
    final rawList = prefs.getStringList(key) ?? [];
    final list = <DataShareRecord>[];
    for (final raw in rawList) {
      try {
        final rec = DataShareRecord.fromJson(raw);
        if (rec.isActive) list.add(rec);
      } catch (_) {}
    }
    return list;
  }

  Future<void> recordShare(DataShareRecord record, {String? userId}) async {
    final effectiveId = _resolveUserId(userId);
    final prefs = await SharedPreferences.getInstance();
    final key = _scopeResolver.buildKey(_activeSharesBaseKey, effectiveId);
    final rawList = prefs.getStringList(key) ?? [];
    final updated = List<String>.from(rawList);

    // إزالة السجل المطابق لنفس نوع البيانات والمملكة إن وجد
    updated.removeWhere((raw) {
      try {
        final r = DataShareRecord.fromJson(raw);
        return r.dataType == record.dataType && r.kingdomNumber == record.kingdomNumber;
      } catch (_) {
        return false;
      }
    });
    updated.insert(0, record.toJson());
    await prefs.setStringList(key, updated);
  }

  /// إلغاء مشاركة فورية لسجل مشاركة (Revoke Consent)
  Future<bool> revokeShare({
    required String dataType,
    required String playerUid,
    required int kingdomNumber,
    String? userId,
  }) async {
    final effectiveId = _resolveUserId(userId);
    final prefs = await SharedPreferences.getInstance();

    // 1. تحديث قائمة المشاركات النشطة للمستخدم
    final sharesKey = _scopeResolver.buildKey(_activeSharesBaseKey, effectiveId);
    final rawList = prefs.getStringList(sharesKey) ?? [];
    final updatedShares = <String>[];
    for (final raw in rawList) {
      try {
        final r = DataShareRecord.fromJson(raw);
        if (r.dataType == dataType && r.kingdomNumber == kingdomNumber) {
          updatedShares.add(r.copyWith(isRevoked: true).toJson());
        } else {
          updatedShares.add(raw);
        }
      } catch (_) {
        updatedShares.add(raw);
      }
    }
    await prefs.setStringList(sharesKey, updatedShares);

    // 2. إزالة اللقطة المشتركة فورياً من سياق المملكة المشترك
    String targetBaseKey;
    switch (dataType) {
      case 'army':
        targetBaseKey = 'coordinator_army_records_v1';
        break;
      case 'resources':
        targetBaseKey = 'coordinator_shared_resources_v1';
        break;
      case 'speedups':
        targetBaseKey = 'coordinator_shared_speedups_v1';
        break;
      default:
        targetBaseKey = 'coordinator_army_records_v1';
    }

    final kingdomSharedKey = _scopeResolver.buildSharedKingdomKey(
      targetBaseKey,
      kingdomNumber,
    );
    final kingdomList = prefs.getStringList(kingdomSharedKey) ?? [];
    final cleanedKingdomList = kingdomList.where((raw) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        return m['player_uid'] != playerUid;
      } catch (_) {
        return true;
      }
    }).toList();
    await prefs.setStringList(kingdomSharedKey, cleanedKingdomList);

    // مسح مفتاح آخر تاريخ مشاركة
    final lastSharedKey = 'intiqam_last_shared_${dataType}_${playerUid}_k$kingdomNumber';
    await prefs.remove(lastSharedKey);

    // 3. محاولة الحذف السحابي من السجلات المشتركة في Supabase إن كان متصلاً
    try {
      if (SupabaseService.isInitialized && _authService.isAuthenticated) {
        final client = SupabaseService.client;
        if (client != null && dataType == 'army') {
          await client
              .from('coordinator_army_records')
              .delete()
              .eq('player_uid', playerUid)
              .eq('kingdom_number', kingdomNumber);
        }
      }
    } catch (e) {
      debugPrint('ℹ️ [DataOwnershipService] إلغاء محلي ناجح، تعذر الحذف السحابي الفوري: $e');
    }

    debugPrint('✅ [DataOwnershipService] تم إلغاء مشاركة $dataType للاعب $playerUid بنجاح.');
    return true;
  }

  /// 4. طلب حذف النسخة السحابية لملف القلعة عند إيقاف المزامنة
  Future<bool> deleteCloudBackup({
    required String userId,
    required int kingdomNumber,
  }) async {
    try {
      if (!SupabaseService.isInitialized || !_authService.isAuthenticated) {
        return true; // في وضع عدم الاتصال لا توجد نسخة سحابية نشطة لحذفها
      }
      final client = SupabaseService.client;
      if (client == null) return true;

      await client
          .from('player_castles')
          .delete()
          .eq('user_id', userId)
          .eq('kingdom_number', kingdomNumber);

      debugPrint('✅ [DataOwnershipService] تم حذف النسخة السحابية لملف القلعة بنجاح.');
      return true;
    } catch (e) {
      debugPrint('⚠️ [DataOwnershipService] تعذر حذف النسخة السحابية: $e');
      return false;
    }
  }
}
