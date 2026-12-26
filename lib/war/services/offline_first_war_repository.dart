import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/services/network_connectivity_service.dart';
import '../../core/services/supabase_auth_service.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/war_models.dart';
import '../models/war_schedule_model.dart';
import 'supabase_war_repository.dart';
import 'war_conflict_resolution_policy.dart';
import 'war_repository.dart';

/// مراحل حالة المزامنة السحابية للحروب
enum WarSyncPhase { idle, syncing, synced, offline, error }

/// معلومات حالة المزامنة المتاحة للواجهات ولمراقبة النظام
class WarSyncStatusInfo {
  final WarSyncPhase phase;
  final int pendingCount;
  final int syncedWarsCount;
  final int syncedEntriesCount;
  final DateTime? lastSyncTimeUtc;
  final String? lastError;
  final bool isOnline;

  const WarSyncStatusInfo({
    required this.phase,
    this.pendingCount = 0,
    this.syncedWarsCount = 0,
    this.syncedEntriesCount = 0,
    this.lastSyncTimeUtc,
    this.lastError,
    this.isOnline = true,
  });

  WarSyncStatusInfo copyWith({
    WarSyncPhase? phase,
    int? pendingCount,
    int? syncedWarsCount,
    int? syncedEntriesCount,
    DateTime? lastSyncTimeUtc,
    String? lastError,
    bool? isOnline,
  }) {
    return WarSyncStatusInfo(
      phase: phase ?? this.phase,
      pendingCount: pendingCount ?? this.pendingCount,
      syncedWarsCount: syncedWarsCount ?? this.syncedWarsCount,
      syncedEntriesCount: syncedEntriesCount ?? this.syncedEntriesCount,
      lastSyncTimeUtc: lastSyncTimeUtc ?? this.lastSyncTimeUtc,
      lastError: lastError,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}

/// نتيجة عملية المزامنة ثنائية الاتجاه
class WarSyncResult {
  final bool success;
  final String message;
  final int pushedWarsCount;
  final int pushedEntriesCount;
  final int pulledWarsCount;
  final int pulledEntriesCount;
  final int conflictsResolvedCount;
  final DateTime timestamp;
  final String? error;

  const WarSyncResult({
    required this.success,
    required this.message,
    this.pushedWarsCount = 0,
    this.pushedEntriesCount = 0,
    this.pulledWarsCount = 0,
    this.pulledEntriesCount = 0,
    this.conflictsResolvedCount = 0,
    required this.timestamp,
    this.error,
  });

  factory WarSyncResult.offline({String? message}) => WarSyncResult(
    success: true,
    message:
        message ?? 'التطبيق يعمل في وضع التخزين المحلي الآمن (Offline-First).',
    timestamp: DateTime.now().toUtc(),
  );

  factory WarSyncResult.failure(String error) => WarSyncResult(
    success: false,
    message: 'فشلت المزامنة: $error',
    error: error,
    timestamp: DateTime.now().toUtc(),
  );
}

/// مستودع الحروب الهجين القائم على الأولوية المحلية مع المزامنة السحابية ثنائية الاتجاه
/// (Offline-First Two-Way Sync War Repository)
///
/// يلتزم بالمعايير الصارمة التالية:
/// 1. التخزين المحلي الآمن والأولوية للعمل دون اتصال (Zero Latency & Offline-First).
/// 2. مزامنة ثنائية الاتجاه آمنة (Push & Pull) مع Supabase.
/// 3. دمج الحقول ثلاثي الاتجاه (3-Way Merge) ومنع الفقدان الصامت (No Silent Deletion).
/// 4. حماية الحروب المعتمدة والمسوّاة من التعديل العشوائي (Settlement Immutability).
/// 5. عزل الممالك الصارم ومنع تسريب بيانات مملكة إلى أخرى (Kingdom Isolation).
/// 6. مقاومة انقطاع الاتصال وإعادة المحاولة التلقائية بالتراجع الأسي (Exponential Backoff).
class OfflineFirstWarRepository implements WarRepository {
  final LocalWarRepository local;
  final SupabaseWarRepository? remote;
  final WarConflictResolutionPolicy conflictPolicy;
  final ActiveKingdomService kingdomService;
  final NetworkConnectivityMonitor connectivityMonitor;
  final SupabaseAuthService authService;
  final bool autoSyncOnWrite;
  final Duration initialRetryDelay;
  final int maxRetryAttempts;
  final bool _ownsMonitor;

  final ValueNotifier<WarSyncStatusInfo> _syncStatusNotifier;
  StreamSubscription<bool>? _connectivitySubscription;
  VoidCallback? _sessionListener;
  VoidCallback? _kingdomListener;
  Timer? _retryTimer;
  int _retryAttempts = 0;
  bool _isDisposed = false;
  final Set<String> _pendingWarIds = {};
  Future<WarSyncResult>? _activeSyncFuture;

  OfflineFirstWarRepository({
    LocalWarRepository? localRepo,
    SupabaseWarRepository? remote,
    WarConflictResolutionPolicy? conflictPolicy,
    ActiveKingdomService? kingdomService,
    NetworkConnectivityMonitor? connectivityMonitor,
    SupabaseAuthService? authService,
    this.autoSyncOnWrite = true,
    this.initialRetryDelay = const Duration(milliseconds: 300),
    this.maxRetryAttempts = 3,
  }) : remote = remote ?? _resolveDefaultRemote(),
       local =
           localRepo ??
           LocalWarRepository(
             kingdomService: kingdomService ?? ActiveKingdomService.instance,
           ),
       conflictPolicy = conflictPolicy ?? const WarConflictResolutionPolicy(),
       kingdomService = kingdomService ?? ActiveKingdomService.instance,
       connectivityMonitor =
           connectivityMonitor ?? SimpleNetworkConnectivityMonitor(),
       authService = authService ?? SupabaseAuthService.instance,
       _ownsMonitor = connectivityMonitor == null,
       _syncStatusNotifier = ValueNotifier<WarSyncStatusInfo>(
         WarSyncStatusInfo(
           phase: (remote ?? _resolveDefaultRemote()) == null
               ? WarSyncPhase.offline
               : WarSyncPhase.idle,
           isOnline:
               (connectivityMonitor?.isConnected ?? false) &&
               (remote ?? _resolveDefaultRemote()) != null,
         ),
       ) {
    _initListeners();
  }

  static SupabaseWarRepository? _resolveDefaultRemote() {
    if (SupabaseService.isInitialized && SupabaseService.client != null) {
      return SupabaseWarRepository(client: SupabaseService.client);
    }
    return null;
  }

  ValueListenable<WarSyncStatusInfo> get syncStatusNotifier =>
      _syncStatusNotifier;
  WarSyncStatusInfo get currentSyncStatus => _syncStatusNotifier.value;
  bool get isCloudAvailable =>
      remote != null && connectivityMonitor.isConnected;
  bool get isSyncing => _activeSyncFuture != null;
  bool get _isSyncing => _activeSyncFuture != null;

  void _initListeners() {
    _connectivitySubscription = connectivityMonitor.onConnectivityChanged
        .listen((isConnected) {
          if (_isDisposed) return;
          _syncStatusNotifier.value = _syncStatusNotifier.value.copyWith(
            isOnline: isConnected && remote != null,
            phase: (!isConnected || remote == null)
                ? WarSyncPhase.offline
                : (_isSyncing ? WarSyncPhase.syncing : WarSyncPhase.idle),
          );
          if (isConnected && remote != null && !_isSyncing) {
            syncAll();
          }
        });

    _sessionListener = () {
      final newUserId = authService.currentSession.userId;
      debugPrint(
        'ℹ️ [OfflineFirstWarRepo] تم رصد تبديل جلسة المستخدم ($newUserId). إلغاء المؤقتات.',
      );
      _retryTimer?.cancel();
      _retryTimer = null;
      _retryAttempts = 0;
    };
    authService.sessionNotifier.addListener(_sessionListener!);

    _kingdomListener = () {
      final newKingdom = kingdomService.activeKingdomNumber;
      debugPrint(
        'ℹ️ [OfflineFirstWarRepo] تم رصد تبديل المملكة (#$newKingdom).',
      );
      _retryTimer?.cancel();
      _retryTimer = null;
      _retryAttempts = 0;
    };
    kingdomService.addListener(_kingdomListener!);
  }

  void dispose() {
    _isDisposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    if (_sessionListener != null) {
      authService.sessionNotifier.removeListener(_sessionListener!);
      _sessionListener = null;
    }
    if (_kingdomListener != null) {
      kingdomService.removeListener(_kingdomListener!);
      _kingdomListener = null;
    }
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_ownsMonitor) {
      connectivityMonitor.dispose();
    }
    _syncStatusNotifier.dispose();
  }

  // ===========================================================================
  // المزامنة ثنائية الاتجاه: Full Two-Way Sync (Pull + Merge + Push)
  // ===========================================================================

  /// تشغيل المزامنة الشاملة للحروب للمملكة والمستخدم النشط
  Future<WarSyncResult> syncAll({String? userId, int? kingdomNumber}) {
    if (_isDisposed) {
      return Future.value(WarSyncResult.failure('المستودع تم إغلاقه.'));
    }

    if (_activeSyncFuture != null) {
      return _activeSyncFuture!;
    }

    final future = _executeSyncAll(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    _activeSyncFuture = future;
    return future.whenComplete(() {
      _activeSyncFuture = null;
    });
  }

  Future<WarSyncResult> _executeSyncAll({
    String? userId,
    int? kingdomNumber,
  }) async {
    if (_isDisposed) return WarSyncResult.failure('المستودع تم إغلاقه.');

    // وضع عدم الاتصال / غياب العميل السحابي
    if (remote == null || !connectivityMonitor.isConnected) {
      if (!_isDisposed) {
        _syncStatusNotifier.value = _syncStatusNotifier.value.copyWith(
          phase: WarSyncPhase.offline,
          isOnline: false,
        );
      }
      return WarSyncResult.offline();
    }

    // التحقق من الجلسة النشطة
    final session = authService.currentSession;
    final effectiveUserId =
        userId ?? (session.isAuthenticated ? session.userId : null);
    final effectiveKingdom =
        kingdomNumber ?? kingdomService.activeKingdomNumber;
    final startingEpoch = kingdomService.activeEpoch;

    if (!_isDisposed) {
      _syncStatusNotifier.value = _syncStatusNotifier.value.copyWith(
        phase: WarSyncPhase.syncing,
        lastError: null,
      );
    }

    int pulledWars = 0;
    int pulledEntries = 0;
    int pushedWars = 0;
    int pushedEntries = 0;
    int conflictsResolved = 0;

    try {
      // -------------------------------------------------------------
      // الخطوة 1: سحب التغييرات السحابية ودمجها محلياً (Pull & Merge)
      // -------------------------------------------------------------
      final remoteWars = await remote!.fetchWars(
        kingdomId: kingdomService.activeKingdomId,
        kingdomNumber: effectiveKingdom,
      );

      for (final rWar in remoteWars) {
        if (_isDisposed || kingdomService.isEpochStale(startingEpoch)) {
          return WarSyncResult(
            success: false,
            message: 'تم إلغاء المزامنة بأمان لتغير سياق المملكة النشطة أثناء العملية.',
            timestamp: DateTime.now().toUtc(),
            error: 'kingdom_epoch_changed',
          );
        }

        // عزل الممالك: التحقق من تطابق المملكة
        if (effectiveKingdom != null &&
            rWar.kingdomNumber != null &&
            rWar.kingdomNumber != effectiveKingdom) {
          continue; // تخطي معارك الممالك الأخرى
        }

        final localWar = await local.getWarById(
          rWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );

        if (localWar == null) {
          // حرب جديدة سحابياً: حفظها محلياً
          await local.cacheRemoteWar(
            rWar,
            syncAuthority: this,
            userId: effectiveUserId,
            kingdomNumber: effectiveKingdom,
          );
          pulledWars++;

          // جلب المشاركين والفترات والخصوم
          final rIntervals = await remote!.fetchIntervals(rWar.id);
          for (final itv in rIntervals) {
            await local.saveInterval(
              itv,
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
          }
          final rParticipants = await remote!.fetchParticipants(rWar.id);
          for (final p in rParticipants) {
            await local.saveParticipant(
              p,
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
          }
          final rOpponents = await remote!.fetchOpponents(rWar.id);
          for (final opp in rOpponents) {
            await local.saveOpponent(
              opp,
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
          }
          final rSnapshots = await remote!.fetchSnapshots(rWar.id);
          for (final snap in rSnapshots) {
            await local.saveSnapshot(
              snap,
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
          }
        } else {
          // حرب موجودة محلياً: دمج وفق سياسة التعارض
          final warMergeResult = WarConflictResolutionPolicy.resolveWarConflict(
            existing: localWar,
            incoming: rWar,
            activeKingdomContext: effectiveKingdom,
          );
          if (warMergeResult.strategy !=
              ConflictResolutionStrategy.staleRejected) {
            await local.cacheRemoteWar(
              warMergeResult.mergedRecord,
              syncAuthority: this,
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
            pulledWars++;
            // إذا كانت النسخة المحلية أحدث أو تم دمج تعارض، أضفها للدفع
            if (warMergeResult.hasConflicts ||
                (localWar.updatedAt != null &&
                    rWar.updatedAt != null &&
                    localWar.updatedAt!.isAfter(rWar.updatedAt!))) {
              _pendingWarIds.add(rWar.id);
            } else {
              _pendingWarIds.remove(rWar.id);
            }
          }
        }

        // سحب إدخالات هذه المعركة ودمجها
        final remoteEntries = await remote!.fetchEntries(rWar.id);
        final localEntries = await local.getEntries(
          rWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );
        final localEntryMap = {for (final e in localEntries) e.id: e};

        for (final rEntry in remoteEntries) {
          if (_isDisposed || kingdomService.isEpochStale(startingEpoch)) {
            return WarSyncResult(
              success: false,
              message: 'تم إلغاء المزامنة بأمان لتغير سياق المملكة النشطة أثناء العملية.',
              timestamp: DateTime.now().toUtc(),
              error: 'kingdom_epoch_changed',
            );
          }

          final lEntry = localEntryMap[rEntry.id];
          if (lEntry == null) {
            // إدخال جديد سحابياً: حفظه محلياً بحالة متزامنة
            await local.saveEntry(
              rEntry.copyWith(syncStatus: EntrySyncStatus.synced),
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
            pulledEntries++;
          } else {
            // إدخال موجود محلياً: دمج ثلاثي الاتجاه
            final entryMergeResult =
                WarConflictResolutionPolicy.resolveEntryConflict(
                  existing: lEntry,
                  incoming: rEntry,
                  activeKingdomContext: effectiveKingdom,
                );
            if (entryMergeResult.strategy !=
                ConflictResolutionStrategy.staleRejected) {
              await local.saveEntry(
                entryMergeResult.mergedRecord.copyWith(
                  syncStatus: entryMergeResult.hasConflicts
                      ? EntrySyncStatus.pendingSync
                      : EntrySyncStatus.synced,
                ),
                userId: effectiveUserId,
                kingdomNumber: effectiveKingdom,
              );
              pulledEntries++;
              if (entryMergeResult.hasConflicts) {
                conflictsResolved++;
              }
            }
          }
        }
      }

      // -------------------------------------------------------------
      // الخطوة 2: رفع التعديلات المحلية المعلقة (Push Pending Local Changes)
      // -------------------------------------------------------------
      final allLocalWars = await local.getWars(
        userId: effectiveUserId,
        kingdomNumber: effectiveKingdom,
      );

      for (final lWar in allLocalWars) {
        if (_isDisposed || kingdomService.isEpochStale(startingEpoch)) {
          return WarSyncResult(
            success: false,
            message: 'تم إلغاء المزامنة بأمان لتغير سياق المملكة النشطة أثناء العملية.',
            timestamp: DateTime.now().toUtc(),
            error: 'kingdom_epoch_changed',
          );
        }

        // عزل الممالك: رفض رفع حرب تنتمي لمملكة أخرى
        if (effectiveKingdom != null &&
            lWar.kingdomNumber != null &&
            lWar.kingdomNumber != effectiveKingdom) {
          continue;
        }

        // رفع الحرب إذا كانت معلقة
        if (_pendingWarIds.contains(lWar.id)) {
          await remote!.upsertWar(
            lWar,
            kingdomId: kingdomService.activeKingdomId,
          );
          _pendingWarIds.remove(lWar.id);
          pushedWars++;
        }

        // رفع المشاركين والفترات التابعة
        final intervals = await local.getIntervals(
          lWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );
        for (final itv in intervals) {
          await remote!.upsertInterval(itv);
        }
        final participants = await local.getParticipants(
          lWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );
        for (final p in participants) {
          await remote!.upsertParticipant(p);
        }
        final opponents = await local.getOpponents(
          lWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );
        for (final opp in opponents) {
          await remote!.upsertOpponent(opp);
        }
        final snapshots = await local.getSnapshots(
          lWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );
        for (final snap in snapshots) {
          await remote!.upsertSnapshot(snap);
        }

        // رفع إدخالات المعركة المعلقة حصراً
        final entries = await local.getEntries(
          lWar.id,
          userId: effectiveUserId,
          kingdomNumber: effectiveKingdom,
        );
        for (final entry in entries) {
          if (_isDisposed || kingdomService.isEpochStale(startingEpoch)) {
            return WarSyncResult(
              success: false,
              message: 'تم إلغاء المزامنة بأمان لتغير سياق المملكة النشطة أثناء العملية.',
              timestamp: DateTime.now().toUtc(),
              error: 'kingdom_epoch_changed',
            );
          }

          // استبعاد إدخالات الفترات المغلقة المرفوضة
          if (entry.syncStatus == EntrySyncStatus.rejectedIntervalClosed) {
            continue;
          }

          // منع الإرسال المكرر: إرسال المعلقة أو المحلية فقط
          if (entry.syncStatus == EntrySyncStatus.pendingSync ||
              entry.syncStatus == EntrySyncStatus.localOnly) {
            // فحص عزل المملكة للإدخال
            if (effectiveKingdom != null &&
                entry.kingdomNumber != null &&
                entry.kingdomNumber != effectiveKingdom) {
              continue; // رفض رفع إدخال مملكة أجنبية
            }

            await remote!.upsertEntry(entry);
            await local.saveEntry(
              entry.copyWith(syncStatus: EntrySyncStatus.synced),
              userId: effectiveUserId,
              kingdomNumber: effectiveKingdom,
            );
            pushedEntries++;
          }
        }
      }

      _retryAttempts = 0;
      _retryTimer?.cancel();
      _retryTimer = null;

      final nowUtc = DateTime.now().toUtc();
      if (!_isDisposed) {
        _syncStatusNotifier.value = _syncStatusNotifier.value.copyWith(
          phase: WarSyncPhase.synced,
          pendingCount: 0,
          syncedWarsCount: pushedWars + pulledWars,
          syncedEntriesCount: pushedEntries + pulledEntries,
          lastSyncTimeUtc: nowUtc,
          lastError: null,
        );
      }

      return WarSyncResult(
        success: true,
        message:
            'تمت المزامنة بنجاح (رفع $pushedWars حرب و $pushedEntries إدخال، جلب $pulledWars حرب و $pulledEntries إدخال).',
        pushedWarsCount: pushedWars,
        pushedEntriesCount: pushedEntries,
        pulledWarsCount: pulledWars,
        pulledEntriesCount: pulledEntries,
        conflictsResolvedCount: conflictsResolved,
        timestamp: nowUtc,
      );
    } catch (e) {
      debugPrint('⚠️ [OfflineFirstWarRepo] حدث خطأ أثناء المزامنة: $e');
      final errorMsg = e.toString();
      if (!_isDisposed) {
        _scheduleRetry();
        _syncStatusNotifier.value = _syncStatusNotifier.value.copyWith(
          phase: WarSyncPhase.error,
          lastError: errorMsg,
        );
      }
      return WarSyncResult.failure(errorMsg);
    }
  }

  void _scheduleRetry() {
    if (_isDisposed) return;
    if (_retryAttempts >= maxRetryAttempts) {
      debugPrint(
        '⚠️ [OfflineFirstWarRepo] تم بلوغ الحد الأقصى لمحاولات إعادة المزامنة ($maxRetryAttempts).',
      );
      return;
    }

    final delayMillis =
        initialRetryDelay.inMilliseconds * pow(2, _retryAttempts).toInt();
    final delay = Duration(milliseconds: delayMillis);
    _retryAttempts++;

    debugPrint(
      '⏳ [OfflineFirstWarRepo] جدولة إعادة المزامنة (محاولة $_retryAttempts من $maxRetryAttempts) بعد ${delay.inMilliseconds}ms',
    );

    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (!_isDisposed && connectivityMonitor.isConnected && remote != null) {
        syncAll();
      }
    });
  }

  void _triggerAutoPush() {
    if (autoSyncOnWrite && isCloudAvailable && _activeSyncFuture == null) {
      syncAll();
    }
  }

  // ===========================================================================
  // واجهة WarRepository الكاملة: تفويض فوري للتخزين المحلي مع جدولة المزامنة
  // ===========================================================================

  @override
  Future<List<WarEntity>> getWars({String? userId, int? kingdomNumber}) {
    return local.getWars(userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<WarEntity?> getWarById(
    String id, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getWarById(id, userId: userId, kingdomNumber: kingdomNumber);
  }

  @override
  Future<void> saveWar(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
  }) async {
    if (!authService.isAuthenticated) {
      throw const UnauthorizedOperationException(
        message: 'غير مصرح: يجب تسجيل الدخول لإنشاء أو حفظ المعارك.',
        operation: 'saveWar',
        role: AppRole.player,
      );
    }

    final effectiveKingdom =
        kingdomNumber ??
        war.kingdomNumber ??
        kingdomService.activeKingdomNumber;
    final effectiveRole = LocalWarRepository.resolveAuthoritativeWarRole(
      effectiveKingdom,
      authService: authService,
      kingdomService: kingdomService,
    );

    if (effectiveRole == null ||
        !RBACAuthorityManager.canCreateWar(effectiveRole)) {
      throw UnauthorizedOperationException(
        message: effectiveRole == null
            ? 'غير مصرح: يجب توفر جلسة موثوقة وعضوية مخولة في المملكة المستهدفة لإنشاء أو حفظ المعارك.'
            : 'غير مصرح: لا يملك هذا الدور (${effectiveRole.name}) صلاحية إنشاء أو حفظ المعارك.',
        operation: 'saveWar',
        role: effectiveRole ?? AppRole.player,
      );
    }

    if (requireOnlineConfirmation) {
      if (!isCloudAvailable) {
        _pendingWarIds.add(war.id);
        await local.saveWar(war, userId: userId, kingdomNumber: kingdomNumber);
        throw const OnlineFirstSyncException(
          'لا يوجد اتصال بالخادم؛ لم يتم حفظ التغييرات سحابياً',
        );
      }

      try {
        await remote!.upsertWar(war, kingdomId: kingdomService.activeKingdomId);
        await local.saveWar(war, userId: userId, kingdomNumber: kingdomNumber);
        _pendingWarIds.remove(war.id);
        return;
      } catch (e) {
        _pendingWarIds.add(war.id);
        await local.saveWar(war, userId: userId, kingdomNumber: kingdomNumber);
        throw OnlineFirstSyncException('فشل حفظ المعركة في الخادم: $e', e);
      }
    }

    // 1. الحفظ المحلي الفوري ووسم الحرب بالتعليق
    _pendingWarIds.add(war.id);
    await local.saveWar(war, userId: userId, kingdomNumber: kingdomNumber);

    // 2. محاولة الدفع التلقائي في الخلفية إذا توفر الاتصال
    _triggerAutoPush();
  }

  @override
  Future<void> deleteWar(
    String id, {
    String? userId,
    int? kingdomNumber,
  }) async {
    _pendingWarIds.remove(id);
    await local.deleteWar(id, userId: userId, kingdomNumber: kingdomNumber);
    if (isCloudAvailable) {
      try {
        await remote?.deleteWar(id);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstWarRepo] فشل حذف الحرب سحابياً: $e');
      }
    }
  }

  @override
  Future<List<WarSnapshot>> getSnapshots(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getSnapshots(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> saveSnapshot(
    WarSnapshot snapshot, {
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.saveSnapshot(
      snapshot,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (isCloudAvailable) {
      try {
        await remote?.upsertSnapshot(snapshot);
      } catch (_) {}
    }
  }

  @override
  Future<List<WarTemplate>> getTemplates({String? userId}) {
    return local.getTemplates(userId: userId);
  }

  @override
  Future<void> saveTemplate(WarTemplate template, {String? userId}) {
    return local.saveTemplate(template, userId: userId);
  }

  @override
  Future<void> deleteTemplate(String id, {String? userId}) {
    return local.deleteTemplate(id, userId: userId);
  }

  @override
  Future<List<WarParticipant>> getParticipants(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getParticipants(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> saveParticipant(
    WarParticipant participant, {
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.saveParticipant(
      participant,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (isCloudAvailable) {
      try {
        await remote?.upsertParticipant(participant);
      } catch (_) {}
    }
  }

  // ------------------------- المباني والأهداف التكتيكية (REQ §5) -------------------------
  @override
  Future<List<WarBuildingObjective>> getObjectives(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getObjectives(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> saveObjective(
    WarBuildingObjective objective, {
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.saveObjective(
      objective,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (isCloudAvailable) {
      try {
        await remote?.upsertObjective(objective);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstWarRepo] فشل رفع الهدف سحابياً: $e');
      }
    }
  }

  @override
  Future<void> deleteObjective(
    String id, {
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.deleteObjective(
      id,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (isCloudAvailable) {
      try {
        await remote?.deleteObjective(id);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstWarRepo] فشل حذف الهدف سحابياً: $e');
      }
    }
  }

  @override
  Future<List<PlayerObjectiveAssignment>> getObjectiveAssignments(
    String warId, {
    String? objectiveId,
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getObjectiveAssignments(
      warId,
      objectiveId: objectiveId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> assignPlayerToObjective(
    PlayerObjectiveAssignment assignment, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.assignPlayerToObjective(
      assignment,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> reassignPlayerObjective({
    required String assignmentId,
    required String newObjectiveId,
    ObjectiveRole? newRole,
    required String reason,
    required String reassignedBy,
    String? userId,
    int? kingdomNumber,
  }) {
    return local.reassignPlayerObjective(
      assignmentId: assignmentId,
      newObjectiveId: newObjectiveId,
      newRole: newRole,
      reason: reason,
      reassignedBy: reassignedBy,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<List<WarInterval>> getIntervals(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getIntervals(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> saveInterval(
    WarInterval interval, {
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.saveInterval(
      interval,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (isCloudAvailable) {
      try {
        await remote?.upsertInterval(interval);
      } catch (_) {}
    }
  }

  @override
  Future<void> generateDefaultIntervals(
    WarEntity war, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.generateDefaultIntervals(
      war,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<List<WarEntry>> getEntries(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getEntries(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<List<WarEntry>> getAuthoritativeEntries(
    String warId, {
    String? userId,
    int? kingdomNumber,
    bool approvedOnly = false,
  }) {
    return local.getAuthoritativeEntries(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
      approvedOnly: approvedOnly,
    );
  }

  @override
  Future<void> saveEntry(
    WarEntry entry, {
    WarInterval? interval,
    DateTime? serverTimeUtc,
    bool isCoordinatorAction = false,
    String? userId,
    int? kingdomNumber,
    bool requireOnlineConfirmation = false,
    Set<AssistantPermission>? callerPermissions,
    bool isAssistantExpired = false,
  }) async {
    if (requireOnlineConfirmation) {
      if (!isCloudAvailable) {
        final draft = entry.copyWith(syncStatus: EntrySyncStatus.localOnly);
        await local.saveEntry(
          draft,
          interval: interval,
          serverTimeUtc: serverTimeUtc,
          isCoordinatorAction: isCoordinatorAction,
          userId: userId,
          kingdomNumber: kingdomNumber,
          callerPermissions: callerPermissions,
          isAssistantExpired: isAssistantExpired,
        );
        throw const OnlineFirstSyncException(
          'لا يوجد اتصال بالخادم؛ تم حفظ التغييرات كمسودة محلية فقط ولم تعتمد سحابياً',
        );
      }

      try {
        await remote!.upsertEntry(entry);
        final confirmedEntry = entry.copyWith(
          syncStatus: EntrySyncStatus.synced,
        );
        await local.saveEntry(
          confirmedEntry,
          interval: interval,
          serverTimeUtc: serverTimeUtc,
          isCoordinatorAction: isCoordinatorAction,
          userId: userId,
          kingdomNumber: kingdomNumber,
          callerPermissions: callerPermissions,
          isAssistantExpired: isAssistantExpired,
        );
        return;
      } catch (e) {
        final draft = entry.copyWith(syncStatus: EntrySyncStatus.localOnly);
        await local.saveEntry(
          draft,
          interval: interval,
          serverTimeUtc: serverTimeUtc,
          isCoordinatorAction: isCoordinatorAction,
          userId: userId,
          kingdomNumber: kingdomNumber,
          callerPermissions: callerPermissions,
          isAssistantExpired: isAssistantExpired,
        );
        throw OnlineFirstSyncException('فشل حفظ السجل في الخادم: $e', e);
      }
    }

    // 1. الحفظ المحلي الفوري مع حراسة الفترات
    final stagedEntry = entry.copyWith(
      syncStatus: (entry.syncStatus == EntrySyncStatus.synced)
          ? EntrySyncStatus.pendingSync
          : entry.syncStatus,
    );
    await local.saveEntry(
      stagedEntry,
      interval: interval,
      serverTimeUtc: serverTimeUtc,
      isCoordinatorAction: isCoordinatorAction,
      userId: userId,
      kingdomNumber: kingdomNumber,
      callerPermissions: callerPermissions,
      isAssistantExpired: isAssistantExpired,
    );

    // 2. محاولة الدفع التلقائي في الخلفية إذا كانت مقبولة وليست مرفوضة
    if (entry.syncStatus != EntrySyncStatus.rejectedIntervalClosed) {
      _triggerAutoPush();
    }
  }

  @override
  Future<void> approveEntry(
    String entryId, {
    required String coordinatorId,
    String? warId,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.approveEntry(
      entryId,
      coordinatorId: coordinatorId,
      warId: warId,
      callerPermissions: callerPermissions,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );

    if (isCloudAvailable && remote != null && warId != null) {
      try {
        final entries = await local.getEntries(
          warId,
          userId: userId,
          kingdomNumber: kingdomNumber,
        );
        final approved = entries.firstWhere((e) => e.id == entryId);
        await remote!.upsertEntry(approved);
      } catch (e) {
        debugPrint(
          '⚠️ [OfflineFirstWarRepo] فشل رفع اعتماد الإدخال سحابياً: $e',
        );
      }
    }
    _triggerAutoPush();
  }

  @override
  Future<void> rejectEntry(
    String entryId, {
    required String coordinatorId,
    required String reason,
    bool requestCorrection = false,
    String? warId,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.rejectEntry(
      entryId,
      coordinatorId: coordinatorId,
      reason: reason,
      requestCorrection: requestCorrection,
      warId: warId,
      callerPermissions: callerPermissions,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );

    if (isCloudAvailable && remote != null && warId != null) {
      try {
        final entries = await local.getEntries(
          warId,
          userId: userId,
          kingdomNumber: kingdomNumber,
        );
        final rejected = entries.firstWhere((e) => e.id == entryId);
        await remote!.upsertEntry(rejected);
      } catch (e) {
        debugPrint('⚠️ [OfflineFirstWarRepo] فشل رفع رفض الإدخال سحابياً: $e');
      }
    }
    _triggerAutoPush();
  }

  @override
  Future<void> closeInterval(
    String warId,
    String intervalId, {
    required String closedBy,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.closeInterval(
      warId,
      intervalId,
      closedBy: closedBy,
      callerPermissions: callerPermissions,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    _pendingWarIds.add(warId);
    _triggerAutoPush();
  }

  @override
  Future<void> archiveWar(
    String warId, {
    required String archivedBy,
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.archiveWar(
      warId,
      archivedBy: archivedBy,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    _pendingWarIds.add(warId);
    _triggerAutoPush();
  }

  @override
  Future<List<WarOpponentKingdom>> getOpponents(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getOpponents(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> saveOpponent(
    WarOpponentKingdom opponent, {
    String? userId,
    int? kingdomNumber,
  }) async {
    await local.saveOpponent(
      opponent,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (isCloudAvailable) {
      try {
        await remote?.upsertOpponent(opponent);
      } catch (_) {}
    }
  }

  @override
  Future<List<CoordinatorAuditLog>> getAuditLogs(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getAuditLogs(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> logCoordinatorAction(
    CoordinatorAuditLog log, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.logCoordinatorAction(
      log,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<List<WarAttachment>> getAttachments(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getAttachments(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<void> saveAttachment(
    WarAttachment attachment, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.saveAttachment(
      attachment,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<WarSettlementPreview> previewWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.previewWarSettlement(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<WarSettlementRecord> settleWarConsumption(
    String warId, {
    required String settledBy,
    Set<AssistantPermission>? callerPermissions,
    String? userId,
    int? kingdomNumber,
  }) async {
    final record = await local.settleWarConsumption(
      warId,
      settledBy: settledBy,
      callerPermissions: callerPermissions,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    // تجميد الحرب وتحديثها سحابياً بعد الاعتماد
    _triggerAutoPush();
    return record;
  }

  @override
  Future<WarSettlementRecord?> getWarSettlement(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getWarSettlement(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<WarCorrectionRecord> correctWarSettlement({
    required String warId,
    required String settlementId,
    required String operatorId,
    required String reason,
    required String affectedPlayerId,
    Map<String, dynamic> correctionDetails = const {},
    String? userId,
    int? kingdomNumber,
  }) async {
    final record = await local.correctWarSettlement(
      warId: warId,
      settlementId: settlementId,
      operatorId: operatorId,
      reason: reason,
      affectedPlayerId: affectedPlayerId,
      correctionDetails: correctionDetails,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    _triggerAutoPush();
    return record;
  }

  @override
  Future<List<WarCorrectionRecord>> getWarCorrections(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getWarCorrections(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<List<ConsumptionTransaction>> getWarConsumptionTransactions(
    String warId, {
    String? userId,
    int? kingdomNumber,
  }) {
    return local.getWarConsumptionTransactions(
      warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
  }

  @override
  Future<List<KingdomWarSchedule>> getWarSchedules({
    String? kingdomId,
    String? userId,
  }) {
    return local.getWarSchedules(kingdomId: kingdomId, userId: userId);
  }

  @override
  Future<void> saveWarSchedule(KingdomWarSchedule schedule, {String? userId}) {
    return local.saveWarSchedule(schedule, userId: userId);
  }

  @override
  Future<void> deleteWarSchedule(String id, {String? userId}) {
    return local.deleteWarSchedule(id, userId: userId);
  }
}
