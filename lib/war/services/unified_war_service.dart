import 'package:flutter/foundation.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_service.dart';
import '../../features/services/dynamic_war_tables_service.dart';
import '../../features/services/unified_feature_service.dart';
import '../../profile/models/player_profile.dart';
import '../../profile/services/player_profile_repository.dart';
import '../../rbac/models/rbac_models.dart';
import 'offline_first_war_repository.dart';
import 'war_repository.dart';

enum WarMarchType { attack, reinforce, rally, gather }

enum WarMarchStatus { active, arrived, cancelled }

class WarMarchRecord {
  final String id;
  final String warId;
  final int kingdomNumber;
  final String senderUserId;
  final String senderName;
  final String targetName;
  final WarMarchType marchType;
  final DateTime launchedAtUtc;
  final DateTime expectedArrivalUtc;
  final int durationSeconds;
  final WarMarchStatus status;
  final int? troopsCount;
  final String? tacticalClassification;
  final bool isOpponentRally;
  final String syncStatus; // pending | synced | failed
  final String timingSource; // server_utc | client_utc
  final DateTime? arrivedRecordedAtUtc;

  const WarMarchRecord({
    required this.id,
    required this.warId,
    required this.kingdomNumber,
    required this.senderUserId,
    required this.senderName,
    required this.targetName,
    required this.marchType,
    required this.launchedAtUtc,
    required this.expectedArrivalUtc,
    required this.durationSeconds,
    this.status = WarMarchStatus.active,
    this.troopsCount,
    this.tacticalClassification,
    this.isOpponentRally = false,
    this.syncStatus = 'pending',
    this.timingSource = 'server_utc',
    this.arrivedRecordedAtUtc,
  });

  WarMarchStatus effectiveStatus(DateTime serverNowUtc) {
    if (status == WarMarchStatus.cancelled) return WarMarchStatus.cancelled;
    if (status == WarMarchStatus.arrived) return WarMarchStatus.arrived;
    if (!serverNowUtc.isBefore(expectedArrivalUtc)) {
      return WarMarchStatus.arrived;
    }
    return WarMarchStatus.active;
  }

  Duration remainingAt(DateTime serverNowUtc) {
    if (effectiveStatus(serverNowUtc) != WarMarchStatus.active) {
      return Duration.zero;
    }
    final diff = expectedArrivalUtc.difference(serverNowUtc);
    return diff.isNegative ? Duration.zero : diff;
  }

  WarMarchRecord copyWith({
    WarMarchStatus? status,
    DateTime? expectedArrivalUtc,
    int? durationSeconds,
    String? syncStatus,
    DateTime? arrivedRecordedAtUtc,
  }) => WarMarchRecord(
    id: id,
    warId: warId,
    kingdomNumber: kingdomNumber,
    senderUserId: senderUserId,
    senderName: senderName,
    targetName: targetName,
    marchType: marchType,
    launchedAtUtc: launchedAtUtc,
    expectedArrivalUtc: expectedArrivalUtc ?? this.expectedArrivalUtc,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    status: status ?? this.status,
    troopsCount: troopsCount,
    tacticalClassification: tacticalClassification,
    isOpponentRally: isOpponentRally,
    syncStatus: syncStatus ?? this.syncStatus,
    timingSource: timingSource,
    arrivedRecordedAtUtc: arrivedRecordedAtUtc ?? this.arrivedRecordedAtUtc,
  );
}

class WarMarchAuditEntry {
  final String marchId;
  final String warId;
  final String actorUserId;
  final DateTime editedAtUtc;
  final int previousDurationSeconds;
  final int newDurationSeconds;
  final DateTime previousArrivalUtc;
  final DateTime newArrivalUtc;
  final String action;

  const WarMarchAuditEntry({
    required this.marchId,
    required this.warId,
    required this.actorUserId,
    required this.editedAtUtc,
    required this.previousDurationSeconds,
    required this.newDurationSeconds,
    required this.previousArrivalUtc,
    required this.newArrivalUtc,
    required this.action,
  });
}

class WarBaselineSnapshot {
  final String warId;
  final String userId;
  final int kingdomNumber;
  final int? castleTroopsTotal;
  final int? resourcesTotal;
  final double? speedupsHours;
  final String dataStatus; // confirmed | partial | missing
  final DateTime capturedAtUtc;
  final String source;

  const WarBaselineSnapshot({
    required this.warId,
    required this.userId,
    required this.kingdomNumber,
    this.castleTroopsTotal,
    this.resourcesTotal,
    this.speedupsHours,
    required this.dataStatus,
    required this.capturedAtUtc,
    required this.source,
  });
}

/// الخدمة الموحدة للحرب (Single Source of Truth Facade):
/// توحد دورة الحرب بين WarRepository وDynamicWarTablesService
/// وتدير لقطات ما قبل الحرب، والمسيرات بتوقيت UTC، والتسوية الآمنة.
class UnifiedWarService extends ChangeNotifier {
  static final UnifiedWarService instance = UnifiedWarService._();
  UnifiedWarService._();

  final WarRepository _warRepo = OfflineFirstWarRepository();
  final DynamicWarTablesService _dynTables = DynamicWarTablesService.instance;
  final UnifiedFeatureService _featureService = UnifiedFeatureService.instance;

  final List<WarMarchRecord> _marches = [];
  final List<WarMarchAuditEntry> _marchAuditLogs = [];
  final Map<String, WarBaselineSnapshot> _baselines = {};
  final Set<String> _settledWarIds = {};
  Duration _serverClockOffset = Duration.zero;

  WarRepository get warRepository => _warRepo;
  DynamicWarTablesService get dynamicTablesService => _dynTables;

  List<WarMarchRecord> get marches => List.unmodifiable(_marches);
  List<WarMarchAuditEntry> get marchAuditLogs =>
      List.unmodifiable(_marchAuditLogs);
  DateTime get currentServerUtc => DateTime.now().toUtc().add(_serverClockOffset);

  void calibrateServerClock(DateTime serverNowUtc) {
    _serverClockOffset = serverNowUtc.toUtc().difference(DateTime.now().toUtc());
  }

  void clearForTesting() {
    _marches.clear();
    _marchAuditLogs.clear();
    _baselines.clear();
    _settledWarIds.clear();
    _serverClockOffset = Duration.zero;
    notifyListeners();
  }

  /// تسجيل لقطة خط الأساس قبل الحرب (دون اعتبار الناقص صفراً)
  WarBaselineSnapshot captureBaselineSnapshot({
    required String warId,
    required String userId,
    required int kingdomNumber,
    PlayerProfile? profile,
    String source = 'player_profile',
  }) {
    final hasTroops = profile != null && profile.troops.totalTroops > 0;
    final resSum = profile == null
        ? 0
        : (profile.resources.wheat.total +
              profile.resources.wood.total +
              profile.resources.iron.total +
              profile.resources.silver.total +
              profile.resources.crystal.total +
              profile.resources.meteor.total +
              profile.resources.antidote.total);
    final hasRes = resSum > 0;
    final hasSpeedups = profile != null && profile.speedups.totalHours > 0;
    final status = profile == null
        ? 'missing'
        : (hasTroops && hasRes && hasSpeedups ? 'confirmed' : 'partial');

    final snap = WarBaselineSnapshot(
      warId: warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
      castleTroopsTotal: hasTroops ? profile.troops.totalTroops : null,
      resourcesTotal: hasRes ? resSum.toInt() : null,
      speedupsHours: hasSpeedups ? profile.speedups.totalHours : null,
      dataStatus: status,
      capturedAtUtc: currentServerUtc,
      source: source,
    );
    _baselines['$warId:$userId'] = snap;
    notifyListeners();
    return snap;
  }

  WarBaselineSnapshot? getBaselineSnapshot(String warId, String userId) =>
      _baselines['$warId:$userId'];

  /// ربط بيانات اللاعب المسجلة في المرحلة الثالثة بالحرب دون إعادة إدخال
  /// مع احترام خصوصية اللاعب وموافقاته
  Future<WarBaselineSnapshot> captureBaselineFromProfileRepository({
    required String warId,
    required String userId,
    required int kingdomNumber,
    required String actorUserId,
    required AppRole actorRole,
    PlayerProfileRepository? profileRepository,
  }) async {
    final repo = profileRepository ?? LocalPlayerProfileRepository();
    final hasProfile = await repo.hasProfile(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );
    if (!hasProfile) {
      return captureBaselineSnapshot(
        warId: warId,
        userId: userId,
        kingdomNumber: kingdomNumber,
        profile: null,
        source: 'player_profile_missing',
      );
    }

    final profile = await repo.getProfile(
      userId: userId,
      kingdomNumber: kingdomNumber,
    );

    if (actorUserId != userId && profile.isPrivacyEnabled) {
      final troopsAccess = _featureService.resolveAccess(
        viewerUserId: actorUserId,
        viewerRole: actorRole,
        viewerKingdomNumber: kingdomNumber,
        ownerUserId: userId,
        ownerKingdomNumber: kingdomNumber,
        featureKey: 'player_troops',
        nowUtc: currentServerUtc,
      );
      if (!troopsAccess.canView) {
        final hidden = WarBaselineSnapshot(
          warId: warId,
          userId: userId,
          kingdomNumber: kingdomNumber,
          dataStatus: 'hidden',
          capturedAtUtc: currentServerUtc,
          source: 'privacy_restricted',
        );
        _baselines['$warId:$userId'] = hidden;
        notifyListeners();
        return hidden;
      }
    }

    return captureBaselineSnapshot(
      warId: warId,
      userId: userId,
      kingdomNumber: kingdomNumber,
      profile: profile,
      source: 'player_profile_v3',
    );
  }

  /// تسجيل مسيرة جديدة بتوقيت UTC مع منع التكرار
  Future<WarMarchRecord> launchMarch({
    required String warId,
    required int kingdomNumber,
    required String senderUserId,
    required String senderName,
    required String targetName,
    required WarMarchType marchType,
    required Duration duration,
    int? troopsCount,
    String? tacticalClassification,
    bool isOpponentRally = false,
    String? idempotencyKey,
    AppRole actorRole = AppRole.player,
  }) async {
    if (duration.inSeconds <= 0) {
      throw ArgumentError('مدة المسيرة يجب أن تكون أكبر من صفر.');
    }
    if (idempotencyKey != null && _marches.any((m) => m.id == idempotencyKey)) {
      return _marches.firstWhere((m) => m.id == idempotencyKey);
    }

    final launchUtc = currentServerUtc;
    // منع وجود عدادين نشطين لمسيرات الخصم لنفس اللاعب في نطاق الحرب
    if (isOpponentRally &&
        _marches.any(
          (m) =>
              m.warId == warId &&
              m.isOpponentRally &&
              m.senderUserId == senderUserId &&
              m.effectiveStatus(launchUtc) == WarMarchStatus.active,
        )) {
      throw StateError(
        'يوجد عداد مسيرة خصم نشط بالفعل لهذا اللاعب في نطاق هذه الحرب.',
      );
    }

    final arrivalUtc = launchUtc.add(duration);
    final id = idempotencyKey ?? 'march_${launchUtc.microsecondsSinceEpoch}';

    final march = WarMarchRecord(
      id: id,
      warId: warId,
      kingdomNumber: kingdomNumber,
      senderUserId: senderUserId,
      senderName: senderName,
      targetName: targetName.trim(),
      marchType: marchType,
      launchedAtUtc: launchUtc,
      expectedArrivalUtc: arrivalUtc,
      durationSeconds: duration.inSeconds,
      status: WarMarchStatus.active,
      troopsCount: troopsCount,
      tacticalClassification: tacticalClassification,
      isOpponentRally: isOpponentRally,
      timingSource: 'server_utc',
    );
    _marches.insert(0, march);

    // ربط اختياري بجدول مؤقتات الميزات الموحدة
    try {
      await _featureService.createEventTimer(
        actorUserId: senderUserId,
        actorRole: actorRole,
        actorKingdomNumber: kingdomNumber,
        ownerUserId: senderUserId,
        ownerKingdomNumber: kingdomNumber,
        featureKey: 'active_marches',
        title: 'مسيرة إلى ${march.targetName}',
        duration: duration,
        startTimeUtc: launchUtc,
        warId: warId,
      );
    } catch (_) {
      // لا نوقف تسجيل المسيرة المحلية إذا تعذر مؤقت الميزة
    }

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      try {
        await SupabaseService.client!.from('feature_event_timers').insert({
          'owner_user_id': senderUserId,
          'created_by_user_id': senderUserId,
          'updated_by_user_id': senderUserId,
          'feature_key': 'active_marches',
          'war_id': warId,
          'title': '${marchType.name}:${march.targetName}',
          'start_time_utc': launchUtc.toIso8601String(),
          'target_end_utc': arrivalUtc.toIso8601String(),
          'status': 'active',
        });
        final idx = _marches.indexWhere((m) => m.id == march.id);
        if (idx >= 0) {
          _marches[idx] = _marches[idx].copyWith(syncStatus: 'synced');
        }
      } catch (_) {
        final idx = _marches.indexWhere((m) => m.id == march.id);
        if (idx >= 0) {
          _marches[idx] = _marches[idx].copyWith(syncStatus: 'failed');
        }
      }
    }

    notifyListeners();
    return _marches.firstWhere((m) => m.id == march.id, orElse: () => march);
  }

  /// تسجيل وصول المسيرة بصورة Idempotent (لا تسجل مرتين أبداً ولا تُعاد نشطة)
  WarMarchRecord markMarchArrived(String marchId) {
    final idx = _marches.indexWhere((m) => m.id == marchId);
    if (idx < 0) {
      throw ArgumentError('المسيرة غير موجودة.');
    }
    final existing = _marches[idx];
    if (existing.status == WarMarchStatus.arrived ||
        existing.status == WarMarchStatus.cancelled) {
      return existing;
    }
    final updated = existing.copyWith(
      status: WarMarchStatus.arrived,
      arrivedRecordedAtUtc: currentServerUtc,
    );
    _marches[idx] = updated;
    notifyListeners();
    return updated;
  }

  /// إلغاء مسيرة نشطة (لا يلغي مسيرة وصلت مسبقاً)
  WarMarchRecord cancelMarch({
    required String marchId,
    required String actorUserId,
    bool isManager = false,
  }) {
    final idx = _marches.indexWhere((m) => m.id == marchId);
    if (idx < 0) {
      throw ArgumentError('المسيرة غير موجودة.');
    }
    final existing = _marches[idx];
    if (!isManager && existing.senderUserId != actorUserId) {
      throw UnauthorizedOperationException(
        operation: 'cancel_march',
        message: 'لا يمكنك إلغاء مسيرة لاعب آخر.',
      );
    }
    if (existing.effectiveStatus(currentServerUtc) == WarMarchStatus.arrived) {
      return markMarchArrived(marchId);
    }
    final updated = existing.copyWith(status: WarMarchStatus.cancelled);
    _marches[idx] = updated;
    notifyListeners();
    return updated;
  }

  /// تعديل وقت المسيرة/الحشد (+/- ثواني) مع احترام الصلاحيات وعدم تعديل المنتهية
  WarMarchRecord adjustMarchSeconds({
    required String marchId,
    required int deltaSeconds,
    required String actorUserId,
    bool isManager = false,
  }) {
    final idx = _marches.indexWhere((m) => m.id == marchId);
    if (idx < 0) {
      throw ArgumentError('المسيرة غير موجودة.');
    }
    final existing = _marches[idx];
    if (!isManager && existing.senderUserId != actorUserId) {
      throw UnauthorizedOperationException(
        operation: 'adjust_march',
        message: 'لا يمكنك تعديل وقت مسيرة لاعب آخر.',
      );
    }
    final now = currentServerUtc;
    if (existing.effectiveStatus(now) != WarMarchStatus.active) {
      return existing;
    }
    final nextArrival = existing.expectedArrivalUtc.add(
      Duration(seconds: deltaSeconds),
    );
    final safeArrival = nextArrival.isAfter(now) ? nextArrival : now;
    final nextDur = safeArrival.difference(existing.launchedAtUtc).inSeconds;
    final finalDur = nextDur > 0 ? nextDur : 1;
    final updated = existing.copyWith(
      expectedArrivalUtc: safeArrival,
      durationSeconds: finalDur,
    );
    _marches[idx] = updated;
    _marchAuditLogs.insert(
      0,
      WarMarchAuditEntry(
        marchId: marchId,
        warId: existing.warId,
        actorUserId: actorUserId,
        editedAtUtc: now,
        previousDurationSeconds: existing.durationSeconds,
        newDurationSeconds: finalDur,
        previousArrivalUtc: existing.expectedArrivalUtc,
        newArrivalUtc: safeArrival,
        action: 'adjust_duration',
      ),
    );
    notifyListeners();
    return updated;
  }

  /// إعادة ضبط عداد مسيرة خصم منتهي لدورة جديدة مع تسجيل التعديل في السجل
  WarMarchRecord resetExpiredMarch({
    required String marchId,
    required Duration nextDuration,
    required String actorUserId,
    bool isManager = false,
  }) {
    if (nextDuration.inSeconds <= 0) {
      throw ArgumentError('مدة المسيرة الجديدة يجب أن تكون أكبر من صفر.');
    }
    final idx = _marches.indexWhere((m) => m.id == marchId);
    if (idx < 0) {
      throw ArgumentError('المسيرة غير موجودة.');
    }
    final existing = _marches[idx];
    if (!isManager && existing.senderUserId != actorUserId) {
      throw UnauthorizedOperationException(
        operation: 'reset_march',
        message: 'لا يمكنك إعادة ضبط مسيرة لاعب آخر.',
      );
    }
    final now = currentServerUtc;
    if (existing.effectiveStatus(now) == WarMarchStatus.active) {
      throw StateError('لا يمكن إعادة ضبط عداد لا يزال نشطاً.');
    }
    final nextArrival = now.add(nextDuration);
    final updated = WarMarchRecord(
      id: existing.id,
      warId: existing.warId,
      kingdomNumber: existing.kingdomNumber,
      senderUserId: existing.senderUserId,
      senderName: existing.senderName,
      targetName: existing.targetName,
      marchType: existing.marchType,
      launchedAtUtc: now,
      expectedArrivalUtc: nextArrival,
      durationSeconds: nextDuration.inSeconds,
      status: WarMarchStatus.active,
      troopsCount: existing.troopsCount,
      tacticalClassification: existing.tacticalClassification,
      isOpponentRally: existing.isOpponentRally,
      timingSource: existing.timingSource,
    );
    _marches[idx] = updated;
    _marchAuditLogs.insert(
      0,
      WarMarchAuditEntry(
        marchId: marchId,
        warId: existing.warId,
        actorUserId: actorUserId,
        editedAtUtc: now,
        previousDurationSeconds: existing.durationSeconds,
        newDurationSeconds: nextDuration.inSeconds,
        previousArrivalUtc: existing.expectedArrivalUtc,
        newArrivalUtc: nextArrival,
        action: 'reset_expired',
      ),
    );
    notifyListeners();
    return updated;
  }

  List<WarMarchRecord> getMarchesForWar({
    required String warId,
    String? filterSenderUserId,
  }) {
    final now = currentServerUtc;
    return _marches.where((m) {
      if (m.warId != warId) return false;
      if (filterSenderUserId != null && m.senderUserId != filterSenderUserId) {
        return false;
      }
      // تحديث تلقائي للوصول إذا انتهى الوقت دون العودة للنشاط
      if (m.status == WarMarchStatus.active && !now.isBefore(m.expectedArrivalUtc)) {
        // لا نعدّل _marches أثناء القراءة لتجنب إشعارات أثناء build
      }
      return true;
    }).toList();
  }

  /// تسوية الحرب بطريقة آمنة وIdempotent
  bool settleWarIdempotent({required String warId}) {
    if (_settledWarIds.contains(warId)) {
      return false; // تمت التسوية مسبقاً
    }
    _settledWarIds.add(warId);
    notifyListeners();
    return true;
  }

  bool isWarSettled(String warId) => _settledWarIds.contains(warId);
}
