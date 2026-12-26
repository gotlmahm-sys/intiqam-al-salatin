import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../coordinator/services/coordinator_army_repository.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/models/resource_boxes_and_speedups.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../war/models/war_models.dart';
import '../../war/services/offline_first_war_repository.dart';
import '../../war/services/war_repository.dart';
import '../services/network_connectivity_service.dart';
import '../services/supabase_auth_service.dart';
import '../services/supabase_service.dart';
import 'data_ownership_service.dart';

/// أنواع العمليات المعلقة في طابور المزامنة التلقائية (REQ-45)
enum PendingSyncType { playerProfile, wars, coordinatorArmy, full }

/// نتيجة مزامنة ملف اللاعب السحابية مع التمييز الدقيق بين المحلي والسحابي
enum PlayerProfileSyncOutcome {
  synced,
  localOnlyDisabled,
  localOnlyOffline,
  failed,
}

/// مهمة معلقة في طابور المزامنة دون اتصال (Pending Sync Task / §3.1) مع حراسة نطاق المستخدم والمملكة
class PendingSyncTask {
  final String id;
  final PendingSyncType type;
  final String? entityId;
  final String userId;
  final int? kingdomNumber;
  final DateTime createdAtUtc;

  const PendingSyncTask({
    required this.id,
    required this.type,
    this.entityId,
    required this.userId,
    this.kingdomNumber,
    required this.createdAtUtc,
  });
}

/// حالة نتيجة مزامنة البيانات بين الجهاز والسحابة
enum SyncStatus { idle, syncing, synced, offlineFallback, error }

/// نتيجة تفصيلية لعملية المزامنة السحابية
class CloudSyncResult {
  final bool success;
  final String message;
  final int syncedProfilesCount;
  final int syncedWarsCount;
  final int syncedArmyRecordsCount;
  final DateTime timestamp;

  const CloudSyncResult({
    required this.success,
    required this.message,
    this.syncedProfilesCount = 0,
    this.syncedWarsCount = 0,
    this.syncedArmyRecordsCount = 0,
    required this.timestamp,
  });

  factory CloudSyncResult.offline() => CloudSyncResult(
    success: true,
    message: 'التطبيق يعمل في وضع التخزين المحلي الآمن (Offline-First).',
    timestamp: DateTime.now(),
  );
}

/// خدمة المزامنة السحابية والتخزين الفعلي مع العزل الصارم بين الحسابات وسياق الممالك
/// (Account-Switch & Multi-Kingdom Isolated Cloud Data Sync Service)
class CloudDataSyncService {
  final SupabaseClient? _client;
  final PlayerProfileRepository _profileRepo;
  final WarRepository _warRepo;
  final CoordinatorArmyRepository _armyRepo;
  final NetworkConnectivityMonitor _connectivityMonitor;
  final SupabaseAuthService _authService;
  final ActiveKingdomService _kingdomService;
  final Duration initialRetryDelay;
  final int maxRetryAttempts;
  final bool _ownsMonitor;

  StreamSubscription<bool>? _connectivitySubscription;
  VoidCallback? _sessionListener;
  VoidCallback? _kingdomListener;
  Timer? _reconnectRetryTimer;
  int _reconnectAttempts = 0;
  bool _isSyncInProgress = false;
  bool _isDisposed = false;
  String? _currentSyncedUserId;
  int? _currentActiveKingdomNumber;
  String? _activeExecutingSyncUserId;

  final List<PendingSyncTask> _pendingTasks = [];

  CloudDataSyncService({
    SupabaseClient? client,
    PlayerProfileRepository? profileRepo,
    WarRepository? warRepo,
    CoordinatorArmyRepository? armyRepo,
    NetworkConnectivityMonitor? connectivityMonitor,
    SupabaseAuthService? authService,
    ActiveKingdomService? kingdomService,
    this.initialRetryDelay = const Duration(milliseconds: 300),
    this.maxRetryAttempts = 3,
  }) : _client = client ?? SupabaseService.client,
       _kingdomService = kingdomService ?? ActiveKingdomService.instance,
       _profileRepo =
           profileRepo ??
           LocalPlayerProfileRepository(
             kingdomService: kingdomService ?? ActiveKingdomService.instance,
           ),
       _warRepo =
           warRepo ??
           LocalWarRepository(
             kingdomService: kingdomService ?? ActiveKingdomService.instance,
           ),
       _armyRepo =
           armyRepo ??
           LocalCoordinatorArmyRepository(
             kingdomService: kingdomService ?? ActiveKingdomService.instance,
           ),
       _connectivityMonitor =
           connectivityMonitor ?? SimpleNetworkConnectivityMonitor(),
       _authService = authService ?? SupabaseAuthService.instance,
       _ownsMonitor = connectivityMonitor == null {
    _initAutoSyncListener();
  }

  void _initAutoSyncListener() {
    _currentSyncedUserId = _authService.currentSession.userId;
    _currentActiveKingdomNumber = _kingdomService.activeKingdomNumber;

    // إلغاء أي مستمع سابق لتفادي التكرار عند إعادة التهيئة
    if (_sessionListener != null) {
      _authService.sessionNotifier.removeListener(_sessionListener!);
      _sessionListener = null;
    }

    // مراقبة تبديل الحساب أو تسجيل الخروج
    _sessionListener = () {
      final newUserId = _authService.currentSession.userId;
      if (newUserId != _currentSyncedUserId) {
        _handleAccountSwitch(newUserId);
      }
    };
    _authService.sessionNotifier.addListener(_sessionListener!);

    // مراقبة تبديل المملكة النشطة (REQ-50)
    if (_kingdomListener != null) {
      _kingdomService.removeListener(_kingdomListener!);
      _kingdomListener = null;
    }
    _kingdomListener = () {
      final newKingdom = _kingdomService.activeKingdomNumber;
      if (newKingdom != _currentActiveKingdomNumber) {
        _handleKingdomSwitch(newKingdom);
      }
    };
    _kingdomService.addListener(_kingdomListener!);

    // الاستماع لعودة الاتصال بالإنترنت مع إلغاء الاشتراك السابق إن وجد
    _connectivitySubscription?.cancel();
    _connectivitySubscription = _connectivityMonitor.onConnectivityChanged
        .listen((isConnected) {
          if (isConnected && !_isDisposed) {
            triggerAutoSyncOnReconnect();
          }
        });
  }

  void _handleAccountSwitch(String newUserId) {
    debugPrint(
      'ℹ️ [CloudSync] تم تغيير المستخدم النشط من ($_currentSyncedUserId) إلى ($newUserId). إلغاء المهام وعزل البيانات.',
    );
    _activeExecutingSyncUserId = null;
    _isSyncInProgress = false;
    _reconnectRetryTimer?.cancel();
    _reconnectRetryTimer = null;
    _reconnectAttempts = 0;
    _pendingTasks.clear(); // منع تسريب بيانات المستخدم السابق للحساب الجديد
    _currentSyncedUserId = newUserId;
  }

  void _handleKingdomSwitch(int? newKingdom) {
    debugPrint(
      'ℹ️ [CloudSync] تم تغيير المملكة النشطة من ($_currentActiveKingdomNumber) إلى ($newKingdom). عزل المهام المعلقة.',
    );
    _currentActiveKingdomNumber = newKingdom;
    // إلغاء المهام المعلقة المرتبطة بمملكة سابقة لا تطابق المملكة الجديدة
    _pendingTasks.removeWhere(
      (t) => t.kingdomNumber != null && t.kingdomNumber != newKingdom,
    );
  }

  bool _isSessionValidForUser(String? targetUserId) {
    if (_isDisposed) return false;
    if (targetUserId == null || targetUserId.isEmpty) return false;
    final session = _authService.currentSession;
    if (!session.isAuthenticated || session.userId.isEmpty) return false;
    return session.userId == targetUserId;
  }

  bool _isKingdomValid(int? expectedKingdom) {
    if (_isDisposed) return false;
    if (expectedKingdom == null) return true;
    return _kingdomService.activeKingdomNumber == expectedKingdom;
  }

  bool get isCloudAvailable => _client != null && SupabaseService.isInitialized;
  bool get isSyncInProgress => _isSyncInProgress;
  int get reconnectAttempts => _reconnectAttempts;
  List<PendingSyncTask> get pendingTasks => List.unmodifiable(_pendingTasks);
  NetworkConnectivityMonitor get connectivityMonitor => _connectivityMonitor;

  /// إدراج مهمة في طابور المزامنة المعلقة مع ربطها الصارم بهوية المستخدم والمملكة الحالية
  void enqueuePendingTask(PendingSyncTask task) {
    // رفض مهام لحسابات غير مطابقة للجلسة النشطة
    if (task.userId != _authService.currentSession.userId) {
      debugPrint(
        '⚠️ [CloudSync] تم رفض إدراج مهمة معلقة: هوية المهمة (${task.userId}) لا تطابق الحساب النشط.',
      );
      return;
    }
    // رفض مهام لممالك غير مطابقة للمملكة النشطة
    if (task.kingdomNumber != null &&
        task.kingdomNumber != _kingdomService.activeKingdomNumber) {
      debugPrint(
        '⚠️ [CloudSync] تم رفض إدراج مهمة معلقة: المملكة (#${task.kingdomNumber}) لا تطابق المملكة النشطة.',
      );
      return;
    }
    if (!_pendingTasks.any((t) => t.id == task.id)) {
      _pendingTasks.add(task);
    }
  }

  /// مسح المهام المعلقة يدوياً
  void clearPendingTasks() {
    _pendingTasks.clear();
  }

  /// استدعاء المزامنة التلقائية عند عودة الاتصال مع حراسة التزامن وتبديل الحسابات
  Future<CloudSyncResult?> triggerAutoSyncOnReconnect() async {
    if (_isDisposed) return null;

    // حراسة التزامن
    if (_isSyncInProgress) {
      debugPrint(
        'ℹ️ [CloudSync] عملية مزامنة قيد التنفيذ بالفعل. تم تفادي التكرار المزدوج.',
      );
      return null;
    }

    // التحقق الصارم من المصادقة: عدم مزامنة حساب غير مسجل أو بعد تسجيل الخروج
    final session = _authService.currentSession;
    if (!session.isAuthenticated || session.userId.isEmpty) {
      debugPrint(
        'ℹ️ [CloudSync] لا توجد جلسة دخول صالحة. تم تخطي المزامنة التلقائية.',
      );
      return null;
    }

    final targetUserId = session.userId;
    _isSyncInProgress = true;
    _activeExecutingSyncUserId = targetUserId;

    try {
      final result = await performFullSync(targetUserId: targetUserId);
      if (result.success) {
        _reconnectAttempts = 0;
        _reconnectRetryTimer?.cancel();
        _reconnectRetryTimer = null;
        _pendingTasks.clear();
        return result;
      } else {
        _scheduleExponentialBackoffRetry();
        return result;
      }
    } catch (e) {
      _scheduleExponentialBackoffRetry();
      return CloudSyncResult(
        success: false,
        message: 'فشلت المزامنة التلقائية عند عودة الاتصال: $e',
        timestamp: DateTime.now(),
      );
    } finally {
      _isSyncInProgress = false;
      _activeExecutingSyncUserId = null;
    }
  }

  /// جدولة إعادة المحاولة مع التراجع الأسي (Exponential Backoff)
  void _scheduleExponentialBackoffRetry() {
    if (_isDisposed) return;
    if (!_authService.isAuthenticated) return;
    if (_reconnectAttempts >= maxRetryAttempts) {
      debugPrint(
        '⚠️ [CloudSync] تم بلوغ الحد الأقصى لمحاولات إعادة المزامنة ($maxRetryAttempts). توقف التراجع الأسي.',
      );
      return;
    }

    final delayMillis =
        initialRetryDelay.inMilliseconds * pow(2, _reconnectAttempts).toInt();
    final delay = Duration(milliseconds: delayMillis);
    _reconnectAttempts++;

    debugPrint(
      '⏳ [CloudSync] جدولة إعادة المزامنة (المحاولة $_reconnectAttempts من $maxRetryAttempts) بعد ${delay.inMilliseconds}ms',
    );

    _reconnectRetryTimer?.cancel();
    _reconnectRetryTimer = Timer(delay, () {
      if (!_isDisposed &&
          _connectivityMonitor.isConnected &&
          _authService.isAuthenticated) {
        triggerAutoSyncOnReconnect();
      }
    });
  }

  /// تحرير الموارد وإلغاء الاشتراكات والمهام المؤقتة
  void dispose() {
    _isDisposed = true;
    _activeExecutingSyncUserId = null;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    if (_sessionListener != null) {
      _authService.sessionNotifier.removeListener(_sessionListener!);
      _sessionListener = null;
    }
    _reconnectRetryTimer?.cancel();
    _reconnectRetryTimer = null;
    if (_ownsMonitor) {
      _connectivityMonitor.dispose();
    }
  }

  /// دالة مساعدة لتكرار العمليات عند فشل الاتصال المؤقت (Exponential Backoff)
  Future<T> _retry<T>(
    Future<T> Function() operation, {
    int maxAttempts = 3,
    Duration initialDelay = const Duration(milliseconds: 300),
  }) async {
    int attempts = 0;
    Duration delay = initialDelay;
    while (true) {
      attempts++;
      try {
        return await operation();
      } catch (e) {
        if (attempts >= maxAttempts) rethrow;
        await Future.delayed(delay);
        delay *= 2;
      }
    }
  }

  static const String _cloudSyncPrefBaseKey = 'cloud_profile_sync_enabled_v1';

  /// هل المزامنة السحابية للبيانات الشخصية مفعلة لهذا الحساب؟ (افتراضياً: false لأن التخزين المحلي هو الافتراضي للبيانات الشخصية)
  Future<bool> isCloudSyncEnabled({String? userId}) async {
    final session = _authService.currentSession;
    final targetId =
        userId ?? (session.isAuthenticated ? session.userId : null);
    if (targetId == null || targetId.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final key = 'intiqam_usr_${targetId}_$_cloudSyncPrefBaseKey';
    return prefs.getBool(key) ?? false;
  }

  /// تفعيل أو تعطيل المزامنة السحابية للبيانات الشخصية للحساب
  Future<void> setCloudSyncEnabled(bool enabled, {String? userId}) async {
    final session = _authService.currentSession;
    final targetId =
        userId ?? (session.isAuthenticated ? session.userId : null);
    if (targetId == null || targetId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'intiqam_usr_${targetId}_$_cloudSyncPrefBaseKey';
    await prefs.setBool(key, enabled);
  }

  /// طلب حذف النسخة السحابية لملف القلعة عند إيقاف المزامنة
  Future<bool> deleteCloudProfile({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    final session = _authService.currentSession;
    final initiatingUserId =
        targetUserId ?? (session.isAuthenticated ? session.userId : null);
    final initiatingKingdom =
        targetKingdomNumber ?? _kingdomService.activeKingdomNumber ?? 700;

    if (initiatingUserId == null || initiatingUserId.isEmpty) return true;

    return DataOwnershipService.instance.deleteCloudBackup(
      userId: initiatingUserId,
      kingdomNumber: initiatingKingdom,
    );
  }

  /// استعادة ملف اللاعب من السحابة إذا كان موجوداً، مع مراعاة طابع الوقت لحل التعارضات
  Future<bool> restorePlayerProfileFromCloud({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    final session = _authService.currentSession;
    final initiatingUserId =
        targetUserId ?? (session.isAuthenticated ? session.userId : null);
    final initiatingKingdom =
        targetKingdomNumber ?? _kingdomService.activeKingdomNumber;

    if (initiatingUserId == null ||
        !session.isAuthenticated ||
        initiatingUserId != session.userId) {
      return false;
    }
    final client = _client;
    if (client == null || !isCloudAvailable) return false;

    try {
      final response = await client
          .from('player_castles')
          .select()
          .eq('user_id', initiatingUserId)
          .eq('kingdom_number', initiatingKingdom ?? 0)
          .maybeSingle();

      if (response == null) return false;

      final cloudUpdatedAtStr = response['updated_at'] as String?;
      final cloudUpdatedAt = cloudUpdatedAtStr != null
          ? DateTime.tryParse(cloudUpdatedAtStr)
          : null;

      final localProfile = await _profileRepo.getProfile(
        userId: initiatingUserId,
        kingdomNumber: initiatingKingdom,
      );

      // إذا كانت البيانات المحلية مهيأة ولها وقت تحديث أحدث من السحابة، نحافظ على البيانات المحلية
      if (localProfile.isInitialized &&
          cloudUpdatedAt != null &&
          localProfile.updatedAt.isAfter(cloudUpdatedAt)) {
        debugPrint(
          'ℹ️ [CloudSync] البيانات المحلية أحدث من السحابة، تم الحفاظ على النسخة المحلية.',
        );
        return true;
      }

      // بناء الملف واستعادته محلياً
      final restoredProfile = PlayerProfile(
        id: localProfile.id.isNotEmpty
            ? localProfile.id
            : 'player_${initiatingUserId}_${initiatingKingdom ?? 700}',
        playerUid: response['player_uid'] as String? ?? '',
        playerName: response['player_name'] as String? ?? '',
        castleName: response['castle_name'] as String? ?? '',
        castleLine: response['castle_line'] as String? ?? '',
        customFields: response['custom_fields'] is Map
            ? Map<String, dynamic>.from(response['custom_fields'] as Map)
            : const {},
        kingdomNumber:
            response['kingdom_number'] as int? ?? (initiatingKingdom ?? 700),
        allianceTag: response['alliance_tag'] as String? ?? '',
        combatPower: (response['combat_power'] as num?)?.toDouble() ?? 0.0,
        castleLevel: (response['castle_level'] as num?)?.toInt() ?? 0,
        princeLevel: (response['prince_level'] as num?)?.toInt() ?? 0,
        gloryLevel: (response['glory_level'] as num?)?.toInt() ?? 0,
        oldTitanLevel: (response['old_titan_level'] as num?)?.toInt() ?? 0,
        newTitanLevel: (response['new_titan_level'] as num?)?.toInt() ?? 0,
        glandLevel: (response['gland_level'] as num?)?.toInt() ?? 0,
        starLevel: (response['star_level'] as num?)?.toInt() ?? 0,
        eagleLevel: (response['eagle_level'] as num?)?.toInt() ?? 0,
        eagleRank: (response['eagle_rank'] as num?)?.toInt() ?? 0,
        cardsCount:
            (response['cards_count'] as Map?)?.cast<String, int>() ?? const {},
        isPrivacyEnabled: response['is_privacy_enabled'] as bool? ?? false,
        troops: response['troops'] is Map
            ? CastleTroopInventory.fromMap(
                response['troops'] as Map<String, dynamic>,
              )
            : const CastleTroopInventory(),
        resources: response['resources'] is Map
            ? CastleResourceInventory.fromMap(
                response['resources'] as Map<String, dynamic>,
              )
            : const CastleResourceInventory(),
        speedups: response['speedups'] is Map
            ? CastleSpeedupInventory.fromMap(
                response['speedups'] as Map<String, dynamic>,
              )
            : const CastleSpeedupInventory(),
        updatedAt: cloudUpdatedAt ?? DateTime.now(),
        isInitialized: true,
      );

      await _profileRepo.saveProfile(
        restoredProfile,
        userId: initiatingUserId,
        kingdomNumber: initiatingKingdom,
      );
      if (response['resources'] is Map &&
          (response['resources'] as Map)['detailed_boxes'] is Map) {
        final boxes = DetailedResourceBoxes.fromMap(
          Map<String, dynamic>.from(
            (response['resources'] as Map)['detailed_boxes'] as Map,
          ),
        );
        await _profileRepo.saveDetailedBoxes(
          boxes,
          userId: initiatingUserId,
          kingdomNumber: initiatingKingdom,
        );
      }
      debugPrint('✅ [CloudSync] تمت استعادة ملف اللاعب من السحابة بنجاح.');
      return true;
    } catch (e) {
      debugPrint('⚠️ [CloudSync] فشلت استعادة الملف السحابي: $e');
      return false;
    }
  }

  /// 1. مزامنة ملف اللاعب الحالي ومخزون القلعة مع عزل نطاق المستخدم وسياق المملكة
  Future<bool> syncCurrentPlayerProfile({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    final outcome = await syncCurrentPlayerProfileWithStatus(
      targetUserId: targetUserId,
      targetKingdomNumber: targetKingdomNumber,
    );
    return outcome != PlayerProfileSyncOutcome.failed;
  }

  /// مزامنة ملف اللاعب مع إرجاع نتيجة دقيقة تفصل بين الحفظ المحلي والمزامنة السحابية
  Future<PlayerProfileSyncOutcome> syncCurrentPlayerProfileWithStatus({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    final session = _authService.currentSession;
    final initiatingUserId =
        targetUserId ?? (session.isAuthenticated ? session.userId : null);
    final initiatingKingdom =
        targetKingdomNumber ?? _kingdomService.activeKingdomNumber;
    final initiatingEpoch = _kingdomService.activeEpoch;

    if (initiatingUserId != null && initiatingUserId != session.userId) {
      debugPrint(
        '⚠️ [CloudSync] رفض المزامنة: تعارض بين هوية العملية ($initiatingUserId) وجلسة المستخدم الحالية (${session.userId}).',
      );
      return PlayerProfileSyncOutcome.failed;
    }

    // جلب ملف اللاعب المقسم حصراً بالمستخدم المبادر والمملكة النشطة
    final localProfile = await _profileRepo.getProfile(
      userId: initiatingUserId,
      kingdomNumber: initiatingKingdom,
    );

    // إذا لم يكن الملف مهيأ بعد (حساب جديد/فارغ)، لا نرفع أي بيانات وهمية
    if (!localProfile.isInitialized) {
      debugPrint(
        'ℹ️ [CloudSync] تم تخطي المزامنة: ملف اللاعب غير مهيأ بعد (حساب جديد/فارغ).',
      );
      return PlayerProfileSyncOutcome.localOnlyDisabled;
    }

    // التحقق مجدداً بعد العملية غير المتزامنة من عدم تبديل الحساب أو المملكة
    if ((initiatingUserId != null &&
            !_isSessionValidForUser(initiatingUserId)) ||
        _kingdomService.isEpochStale(initiatingEpoch) ||
        !_isKingdomValid(initiatingKingdom)) {
      debugPrint(
        '⚠️ [CloudSync] تم إلغاء مزامنة الملف: تغيرت جلسة المستخدم أو المملكة النشطة أثناء القراءة المحلية.',
      );
      return PlayerProfileSyncOutcome.failed;
    }

    // التحقق من تفعيل المزامنة السحابية للبيانات الشخصية للحساب (التخزين المحلي هو الافتراضي)
    final syncEnabled = await isCloudSyncEnabled(userId: initiatingUserId);
    if (!syncEnabled) {
      debugPrint(
        'ℹ️ [CloudSync] المزامنة السحابية للبيانات الشخصية غير مفعلة لهذا الحساب. تم الاكتفاء بالتخزين المحلي الآمن.',
      );
      return PlayerProfileSyncOutcome.localOnlyDisabled;
    }

    // في وضع عدم الاتصال الحصري / غياب العميل السحابي (Offline-First)
    if (!isCloudAvailable) {
      debugPrint('ℹ️ [CloudSync] السحابة غير متصلة. تم حفظ ملف اللاعب محلياً.');
      return PlayerProfileSyncOutcome.localOnlyOffline;
    }

    if (initiatingUserId == null ||
        !session.isAuthenticated ||
        session.userId.isEmpty) {
      debugPrint(
        '⚠️ [CloudSync] تم رفض المزامنة: لا توجد جلسة دخول صالحة أو غياب الهوية.',
      );
      return PlayerProfileSyncOutcome.failed;
    }

    try {
      final client = _client;
      if (client == null) return PlayerProfileSyncOutcome.failed;

      final user = client.auth.currentUser;
      if (user == null || user.id != initiatingUserId) {
        debugPrint(
          '⚠️ [CloudSync] تعارض في هوية الجلسة السحابية: الحساب السحابي لا يطابق المستخدم المبادر.',
        );
        return PlayerProfileSyncOutcome.failed;
      }

      await _retry(() async {
        // التحقق قبل كل كتابة سحابية من عدم تبديل الحساب أو المملكة
        if (!_isSessionValidForUser(initiatingUserId) ||
            client.auth.currentUser?.id != initiatingUserId ||
            _kingdomService.isEpochStale(initiatingEpoch) ||
            !_isKingdomValid(initiatingKingdom)) {
          throw const StaleKingdomOperationException(
            'تم إيقاف المزامنة: تم تبديل الحساب أو المملكة أثناء الإرسال السحابي',
          );
        }

        // فحص وجود نسخة سحابية وحل التعارضات الزمنية (Conflict Resolution)
        final existingCloud = await client
            .from('player_castles')
            .select('updated_at')
            .eq('user_id', initiatingUserId)
            .eq(
              'kingdom_number',
              initiatingKingdom ?? localProfile.kingdomNumber,
            )
            .maybeSingle();

        if (existingCloud != null && existingCloud['updated_at'] != null) {
          final cloudUpdatedAt = DateTime.tryParse(
            existingCloud['updated_at'] as String,
          );
          if (cloudUpdatedAt != null &&
              cloudUpdatedAt.isAfter(localProfile.updatedAt)) {
            debugPrint(
              '⚠️ [CloudSync] السحابة تحتوي على بيانات أحدث من النسخة المحلية. تم تفادي الكتابة لمنع فقد التحديثات.',
            );
            return;
          }
        }

        // تحديث الملف الشخصي الأساسي
        await client
            .from('profiles')
            .update({
              'in_game_uid': localProfile.playerUid,
              'in_game_name': localProfile.playerName,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', initiatingUserId);

        // التحقق مرة ثانية قبل جدول القلعة
        if (!_isSessionValidForUser(initiatingUserId) ||
            client.auth.currentUser?.id != initiatingUserId ||
            _kingdomService.isEpochStale(initiatingEpoch) ||
            !_isKingdomValid(initiatingKingdom)) {
          throw const StaleKingdomOperationException(
            'تم إيقاف المزامنة: تم تبديل الحساب أو المملكة قبل حفظ القلعة',
          );
        }

        // فحص تفضيلات الفئات الشخصية للحساب (Category-level sync control)
        final categoryPrefs = await DataOwnershipService.instance.getCategoryPreferences(
          userId: initiatingUserId,
        );

        final troopsMap = categoryPrefs.syncArmy ? localProfile.troops.toMap() : const <String, dynamic>{};
        final detailedBoxes = categoryPrefs.syncResources
            ? await _profileRepo.getDetailedBoxes(
                userId: initiatingUserId,
                kingdomNumber: initiatingKingdom,
              )
            : null;
        final resourcesMap = categoryPrefs.syncResources
            ? {
                ...localProfile.resources.toMap(),
                if (detailedBoxes != null)
                  'detailed_boxes': detailedBoxes.toMap(),
              }
            : const <String, dynamic>{};
        final speedupsMap = categoryPrefs.syncSpeedups ? localProfile.speedups.toMap() : const <String, dynamic>{};

        // المزامنة الفعلية لبيانات القلعة والمخزون في جدول player_castles تحت هوية المستخدم والمملكة
        await client.from('player_castles').upsert({
          'user_id': initiatingUserId,
          'player_uid': localProfile.playerUid,
          'player_name': localProfile.playerName,
          'castle_name': localProfile.castleName,
          'castle_line': localProfile.castleLine,
          'custom_fields': localProfile.customFields,
          'kingdom_number': initiatingKingdom ?? localProfile.kingdomNumber,
          'alliance_tag': localProfile.allianceTag,
          'combat_power': categoryPrefs.syncCastleStats ? localProfile.combatPower : 0.0,
          'castle_level': categoryPrefs.syncCastleStats ? localProfile.castleLevel : 0,
          'prince_level': categoryPrefs.syncCastleStats ? localProfile.princeLevel : 0,
          'glory_level': categoryPrefs.syncCastleStats ? localProfile.gloryLevel : 0,
          'old_titan_level': categoryPrefs.syncCastleStats ? localProfile.oldTitanLevel : 0,
          'new_titan_level': categoryPrefs.syncCastleStats ? localProfile.newTitanLevel : 0,
          'gland_level': categoryPrefs.syncCastleStats ? localProfile.glandLevel : 0,
          'star_level': categoryPrefs.syncCastleStats ? localProfile.starLevel : 0,
          'eagle_level': categoryPrefs.syncCastleStats ? localProfile.eagleLevel : 0,
          'eagle_rank': categoryPrefs.syncCastleStats ? localProfile.eagleRank : 0,
          'cards_count': categoryPrefs.syncCastleStats ? localProfile.cardsCount : const <String, int>{},
          'is_privacy_enabled': localProfile.isPrivacyEnabled,
          'troops': troopsMap,
          'resources': resourcesMap,
          'speedups': speedupsMap,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      });

      // تسجيل طابع وقت آخر مزامنة ناجحة
      await DataOwnershipService.instance.recordSuccessfulSyncTime(userId: initiatingUserId);

      debugPrint(
        '✅ [CloudSync] تمت مزامنة قلعة اللاعب للمملكة (#$initiatingKingdom) سحابياً.',
      );
      return PlayerProfileSyncOutcome.synced;
    } catch (e) {
      debugPrint('⚠️ [CloudSync] فشلت مزامنة الملف الشخصي سحابياً: $e');
      return PlayerProfileSyncOutcome.failed;
    }
  }

  /// 2. مزامنة الحروب التكتيكية المقسمة بالمستخدم النشط والمملكة
  Future<int> syncWars({String? targetUserId, int? targetKingdomNumber}) async {
    final session = _authService.currentSession;
    final initiatingUserId =
        targetUserId ?? (session.isAuthenticated ? session.userId : null);
    final initiatingKingdom =
        targetKingdomNumber ?? _kingdomService.activeKingdomNumber;
    final initiatingEpoch = _kingdomService.activeEpoch;

    if (initiatingUserId != null && initiatingUserId != session.userId) {
      return 0;
    }

    final localWars = await _warRepo.getWars(
      userId: initiatingUserId,
      kingdomNumber: initiatingKingdom,
    );

    if ((initiatingUserId != null &&
            !_isSessionValidForUser(initiatingUserId)) ||
        _kingdomService.isEpochStale(initiatingEpoch) ||
        !_isKingdomValid(initiatingKingdom)) {
      return 0;
    }

    final warRepo = _warRepo;
    if (warRepo is OfflineFirstWarRepository) {
      final res = await warRepo.syncAll(
        userId: initiatingUserId,
        kingdomNumber: initiatingKingdom,
      );
      return res.pushedWarsCount + res.pulledWarsCount;
    }

    if (!isCloudAvailable || localWars.isEmpty) {
      return localWars.length;
    }

    if (!session.isAuthenticated || session.userId.isEmpty) {
      debugPrint(
        '⚠️ [CloudSync] رفض مزامنة الحروب سحابياً: لا توجد جلسة دخول صالحة.',
      );
      return localWars.length;
    }

    try {
      final client = _client;
      if (client == null) return localWars.length;

      final user = client.auth.currentUser;
      if (user == null || user.id != initiatingUserId) return 0;

      await _retry(() async {
        for (final war in localWars) {
          if (!_isSessionValidForUser(initiatingUserId) ||
              _kingdomService.isEpochStale(initiatingEpoch) ||
              !_isKingdomValid(initiatingKingdom)) {
            break;
          }

          // مزامنة الكيان الرئيسي للحرب مع سياق المملكة
          final effectiveKingdomId =
              war.kingdomId ?? _kingdomService.activeKingdomId;
          await client.from('wars').upsert({
            'id': war.id,
            if (effectiveKingdomId != null && effectiveKingdomId.isNotEmpty)
              'kingdom_id': effectiveKingdomId,
            'title': war.title,
            'war_type': war.warType.name,
            'status': war.status.name,
            'opponent_kingdom': war.opponentKingdomNumber,
            'start_time': war.startTime.toUtc().toIso8601String(),
            'end_time': war.endTime?.toUtc().toIso8601String(),
            'entry_mode': war.entryMode.name,
            'baseline_army_total': war.baselineArmyTotal,
            'coordinator_id': war.coordinatorId,
            'template_id': war.templateId,
            'duration_hours': war.durationHours,
            'update_count': war.updateCount,
            'grace_minutes': war.graceMinutes,
            'coordinator_instructions': war.coordinatorInstructions,
            'is_frozen': war.status == WarStatus.finished,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });

          // مزامنة فترات الحرب
          final intervals = await _warRepo.getIntervals(
            war.id,
            userId: initiatingUserId,
          );
          for (final itv in intervals) {
            if (!_isSessionValidForUser(initiatingUserId) ||
                _kingdomService.isEpochStale(initiatingEpoch) ||
                !_isKingdomValid(initiatingKingdom)) {
              break;
            }
            await client.from('war_intervals').upsert({
              'id': itv.id,
              'war_id': war.id,
              'interval_number': itv.intervalNumber,
              'open_time': itv.openTime.toUtc().toIso8601String(),
              'close_time': itv.closeTime.toUtc().toIso8601String(),
              'grace_close_time': itv.graceCloseTime.toUtc().toIso8601String(),
            });
          }

          // مزامنة المشاركين
          final participants = await _warRepo.getParticipants(
            war.id,
            userId: initiatingUserId,
          );
          for (final p in participants) {
            if (!_isSessionValidForUser(initiatingUserId) ||
                _kingdomService.isEpochStale(initiatingEpoch) ||
                !_isKingdomValid(initiatingKingdom)) {
              break;
            }
            await client.from('war_participants').upsert({
              'id': p.id,
              'war_id': war.id,
              'player_id': p.playerId,
              'player_name': p.playerName,
              'baseline_army': p.baselineArmy,
              'participation_budget_pct': p.participationBudgetPct,
              'locked_baseline_speedups': p.lockedBaselineSpeedups,
              'locked_baseline_coins': p.lockedBaselineCoins,
              'locked_baseline_resources': p.lockedBaselineResources,
              'is_external': p.isExternal,
              'coordinator_notes': p.coordinatorNotes,
            });
          }

          // مزامنة إدخالات الفترات المعتمدة
          final rawEntries = await _warRepo.getEntries(
            war.id,
            userId: initiatingUserId,
          );
          final entries = filterEntriesForCloudSync(rawEntries);
          for (final e in entries) {
            if (!_isSessionValidForUser(initiatingUserId) ||
                _kingdomService.isEpochStale(initiatingEpoch) ||
                !_isKingdomValid(initiatingKingdom)) {
              break;
            }
            await client.from('war_entries').upsert({
              'id': e.id,
              'war_id': war.id,
              'interval_id': e.intervalId,
              'segment_id': e.segmentId,
              'player_id': e.playerId,
              'interval_number': e.intervalNumber,
              'recorded_at': e.recordedAt.toUtc().toIso8601String(),
              'entry_source': e.entrySource.name,
              'army_lost': e.armyLost,
              'army_healed': e.armyHealed,
              'army_added': e.armyAdded,
              'speedups_used': e.speedupsUsed,
              'coins_used': e.coinsUsed,
              'resources_used': e.resourcesUsed,
              'override_reason': e.overrideReason,
              'coordinator_id': e.coordinatorId,
            });
          }

          // مزامنة الخصوم
          final opponents = await _warRepo.getOpponents(
            war.id,
            userId: initiatingUserId,
          );
          for (final opp in opponents) {
            if (!_isSessionValidForUser(initiatingUserId) ||
                _kingdomService.isEpochStale(initiatingEpoch) ||
                !_isKingdomValid(initiatingKingdom)) {
              break;
            }
            await client.from('war_opponents').upsert({
              'id': opp.id,
              'war_id': war.id,
              'kingdom_number': opp.kingdomNumber,
              'leader_name': opp.leaderName,
              'alliance_tag': opp.allianceTag,
              'initial_traits': opp.initialTraits.toMap(),
              'current_traits': opp.currentTraits.toMap(),
              'march_status': opp.marchStatus.name,
              'march_duration_seconds': opp.marchDurationSeconds,
              'march_start_time': opp.marchStartTime?.toUtc().toIso8601String(),
              'march_arrival_time': opp.marchArrivalTime
                  ?.toUtc()
                  .toIso8601String(),
              'coordinator_notes': opp.coordinatorNotes,
            });
          }

          // مزامنة اللقطات المعتمدة
          final snapshots = await _warRepo.getSnapshots(
            war.id,
            userId: initiatingUserId,
          );
          for (final snap in snapshots) {
            if (!_isSessionValidForUser(initiatingUserId) ||
                _kingdomService.isEpochStale(initiatingEpoch) ||
                !_isKingdomValid(initiatingKingdom)) {
              break;
            }
            await client.from('war_snapshots').upsert({
              'id': snap.id,
              'war_id': war.id,
              'player_id': snap.playerId,
              'baseline_army': snap.baselineArmy,
              'army_lost': snap.armyLost,
              'army_healed': snap.armyHealed,
              'army_added': snap.armyAdded,
              'recorded_at': snap.recordedAt.toUtc().toIso8601String(),
              'is_verified': snap.isVerified,
            });
          }
        }
      });

      return localWars.length;
    } catch (e) {
      debugPrint('⚠️ [CloudSync] فشلت مزامنة الحروب: $e');
      return localWars.length;
    }
  }

  /// 3. مزامنة سجلات الجيش للمنسق المقسمة بالمستخدم النشط والمملكة
  Future<int> syncCoordinatorArmy({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    final session = _authService.currentSession;
    final initiatingUserId =
        targetUserId ?? (session.isAuthenticated ? session.userId : null);
    final initiatingKingdom =
        targetKingdomNumber ?? _kingdomService.activeKingdomNumber;
    final initiatingEpoch = _kingdomService.activeEpoch;

    if (initiatingUserId != null && initiatingUserId != session.userId) {
      return 0;
    }

    final records = await _armyRepo.getAllRecords(
      userId: initiatingUserId,
      kingdomNumber: initiatingKingdom,
    );

    if ((initiatingUserId != null &&
            !_isSessionValidForUser(initiatingUserId)) ||
        _kingdomService.isEpochStale(initiatingEpoch) ||
        !_isKingdomValid(initiatingKingdom)) {
      return 0;
    }

    if (!isCloudAvailable || records.isEmpty) {
      return records.length;
    }

    if (!session.isAuthenticated || session.userId.isEmpty) {
      debugPrint(
        '⚠️ [CloudSync] رفض مزامنة سجلات الجيش سحابياً: لا توجد جلسة دخول صالحة.',
      );
      return records.length;
    }

    try {
      final client = _client;
      if (client == null) return records.length;

      final user = client.auth.currentUser;
      if (user == null || user.id != initiatingUserId) return 0;

      await _retry(() async {
        for (final r in records) {
          if (!_isSessionValidForUser(initiatingUserId) ||
              _kingdomService.isEpochStale(initiatingEpoch) ||
              !_isKingdomValid(initiatingKingdom)) {
            break;
          }
          await client.from('coordinator_army_records').upsert({
            'id': r.id,
            'player_uid': r.playerUid,
            'castle_name': r.castleName,
            'kingdom_number': r.kingdomNumber,
            'alliance_tag': r.allianceTag,
            'combat_power': r.combatPower,
            'troops': r.troops.toMap(),
            'recorded_at': r.recordedAt.toUtc().toIso8601String(),
            'revision_version': r.revisionVersion,
            'parent_record_id': r.parentRecordId,
            'corrected_by': r.correctedBy,
            'correction_reason': r.correctionReason,
          });
        }
      });

      return records.length;
    } catch (e) {
      debugPrint('⚠️ [CloudSync] فشلت مزامنة سجلات الجيش: $e');
      return records.length;
    }
  }

  /// 4. رفع مرفقات المعارك وصور التقارير إلى Supabase Storage (حد أقصى 5 ميجابايت)
  Future<String?> uploadWarAttachment({
    required String warId,
    required String fileName,
    required Uint8List fileBytes,
    required String mimeType,
  }) async {
    const maxSizeBytes = 5 * 1024 * 1024;
    if (fileBytes.length > maxSizeBytes) {
      throw Exception('حجم الملف يتجاوز الحد الأقصى المسموح به (5 ميجابايت)');
    }

    if (!isCloudAvailable) {
      debugPrint('ℹ️ [Storage] السحابة غير متصلة. تعذر رفع المرفق.');
      return null;
    }

    final session = _authService.currentSession;
    if (!session.isAuthenticated || session.userId.isEmpty) {
      debugPrint('⚠️ [Storage] تم رفض رفع المرفق: لا توجد جلسة دخول صالحة.');
      return null;
    }

    try {
      final client = _client;
      if (client == null) return null;

      final path = 'wars/$warId/$fileName';
      await client.storage
          .from('war-attachments')
          .uploadBinary(
            path,
            fileBytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );

      return client.storage.from('war-attachments').getPublicUrl(path);
    } catch (e) {
      debugPrint('⚠️ [Storage] خطأ أثناء رفع المرفق: $e');
      return null;
    }
  }

  /// 5. تنفيذ المزامنة الشاملة لجميع الكيانات مع مراقبة تغيير الجلسة والمملكة بين المراحل
  Future<CloudSyncResult> performFullSync({
    String? targetUserId,
    int? targetKingdomNumber,
  }) async {
    final session = _authService.currentSession;
    final initiatingUserId =
        targetUserId ?? (session.isAuthenticated ? session.userId : null);
    final initiatingKingdom =
        targetKingdomNumber ?? _kingdomService.activeKingdomNumber;
    final initiatingEpoch = _kingdomService.activeEpoch;

    if (initiatingUserId != null && initiatingUserId != session.userId) {
      return CloudSyncResult(
        success: false,
        message: 'تعارض في هوية الحساب المستهدف للمزامنة.',
        timestamp: DateTime.now(),
      );
    }

    _activeExecutingSyncUserId = initiatingUserId;
    // إتاحة فرصة لدورة الأحداث غير المتزامنة لفحص أي تبديل فوري للجلسة
    await Future.microtask(() {});

    if ((initiatingUserId != null &&
            !_isSessionValidForUser(initiatingUserId)) ||
        _kingdomService.isEpochStale(initiatingEpoch) ||
        !_isKingdomValid(initiatingKingdom)) {
      return CloudSyncResult(
        success: false,
        message: 'تعارض في هوية الحساب المستهدف أو المملكة للمزامنة.',
        timestamp: DateTime.now(),
      );
    }

    if (!isCloudAvailable) {
      return CloudSyncResult.offline();
    }

    if (!session.isAuthenticated || session.userId.isEmpty) {
      return CloudSyncResult(
        success: false,
        message: 'لا توجد جلسة دخول صالحة لمزامنة البيانات السحابية.',
        timestamp: DateTime.now(),
      );
    }

    try {
      final profileSuccess = await syncCurrentPlayerProfile(
        targetUserId: initiatingUserId,
        targetKingdomNumber: initiatingKingdom,
      );
      if ((initiatingUserId != null &&
              !_isSessionValidForUser(initiatingUserId)) ||
          _kingdomService.isEpochStale(initiatingEpoch) ||
          !_isKingdomValid(initiatingKingdom)) {
        return CloudSyncResult(
          success: false,
          message: 'تم إيقاف المزامنة بسبب تبديل الحساب أو المملكة أثناء معالجة الملف.',
          timestamp: DateTime.now(),
        );
      }

      final warsCount = await syncWars(
        targetUserId: initiatingUserId,
        targetKingdomNumber: initiatingKingdom,
      );
      if ((initiatingUserId != null &&
              !_isSessionValidForUser(initiatingUserId)) ||
          _kingdomService.isEpochStale(initiatingEpoch) ||
          !_isKingdomValid(initiatingKingdom)) {
        return CloudSyncResult(
          success: false,
          message: 'تم إيقاف المزامنة بسبب تبديل الحساب أو المملكة أثناء معالجة الحروب.',
          timestamp: DateTime.now(),
        );
      }

      final armyCount = await syncCoordinatorArmy(
        targetUserId: initiatingUserId,
        targetKingdomNumber: initiatingKingdom,
      );
      if ((initiatingUserId != null &&
              !_isSessionValidForUser(initiatingUserId)) ||
          _kingdomService.isEpochStale(initiatingEpoch) ||
          !_isKingdomValid(initiatingKingdom)) {
        return CloudSyncResult(
          success: false,
          message: 'تم إيقاف المزامنة بسبب تبديل الحساب أو المملكة أثناء معالجة الجيش.',
          timestamp: DateTime.now(),
        );
      }

      return CloudSyncResult(
        success: profileSuccess,
        message: 'تمت المزامنة بنجاح مع مشروع Supabase السحابي.',
        syncedProfilesCount: profileSuccess ? 1 : 0,
        syncedWarsCount: warsCount,
        syncedArmyRecordsCount: armyCount,
        timestamp: DateTime.now(),
      );
    } catch (e) {
      return CloudSyncResult(
        success: false,
        message: 'حدث خطأ أثناء المزامنة: $e',
        timestamp: DateTime.now(),
      );
    } finally {
      if (_activeExecutingSyncUserId == initiatingUserId) {
        _activeExecutingSyncUserId = null;
      }
    }
  }

  /// تصفية الإدخالات قبل المزامنة السحابية: استبعاد إدخالات الفترات المغلقة (REQ-46 / §3.1)
  List<WarEntry> filterEntriesForCloudSync(List<WarEntry> entries) {
    return entries
        .where((e) => e.syncStatus != EntrySyncStatus.rejectedIntervalClosed)
        .toList();
  }
}
