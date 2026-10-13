/// أنواع الحروب الخمسة المعتمدة في لعبة «انتقام السلاطين»
enum WarType {
  speedupsOnly, // علاج بالتسريعات فقط
  coinsOnly, // علاج بالعملات فقط
  speedupsAndCoins, // علاج بالتسريعات وعملات المجد
  speedupsAndResources, // علاج بالتسريعات والموارد
  armyLossOnly, // حرب بدون علاج (الحساب على الجيش المفقود)
}

extension WarTypeExt on WarType {
  String get label {
    switch (this) {
      case WarType.speedupsOnly:
        return 'علاج بالتسريعات فقط';
      case WarType.coinsOnly:
        return 'علاج بالعملات فقط';
      case WarType.speedupsAndCoins:
        return 'علاج بالتسريعات والعملات';
      case WarType.speedupsAndResources:
        return 'علاج بالتسريعات والموارد';
      case WarType.armyLossOnly:
        return 'حرب بدون علاج (تناقص الجيش)';
    }
  }

  bool get usesSpeedups =>
      this == WarType.speedupsOnly ||
      this == WarType.speedupsAndCoins ||
      this == WarType.speedupsAndResources;

  bool get usesCoins =>
      this == WarType.coinsOnly || this == WarType.speedupsAndCoins;

  bool get usesResources => this == WarType.speedupsAndResources;
}

/// الحالات الأربع لدورة حياة الحرب
enum WarStatus {
  upcoming, // قادمة / مسودة
  active, // نشطة ومفتوحة للإدخال
  finished, // مكتملة ومجمدة
  archived, // مؤرشفة للقراءة فقط
}

extension WarStatusExt on WarStatus {
  String get label {
    switch (this) {
      case WarStatus.upcoming:
        return 'قيد الإعداد';
      case WarStatus.active:
        return 'نشطة';
      case WarStatus.finished:
        return 'مكتملة (مجمدة)';
      case WarStatus.archived:
        return 'مؤرشفة';
    }
  }
}

/// نمط نافذة إدخال الحرب
enum EntryMode {
  duringInterval, // أثناء الفترة
  afterInterval, // بعد انتهاء الفترة (نافذة سماح)
}

/// مصدر وحالة الإدخال الزمني
enum EntrySource {
  onTime, // إدخال صحيح في الموعد
  late, // إدخال صحيح خارج نافذة الوقت
  inherited, // عدم وجود إدخال جديد مع استخدام آخر قيمة صحيحة
  coordinatorOverride, // قيمة عدلها أو أدخلها المنسق
  noData, // لا توجد أي قيمة سابقة
}

extension EntrySourceExt on EntrySource {
  String get label {
    switch (this) {
      case EntrySource.onTime:
        return 'في الموعد';
      case EntrySource.late:
        return 'متأخر';
      case EntrySource.inherited:
        return 'موروثة (تلقائي)';
      case EntrySource.coordinatorOverride:
        return 'تعديل منسق';
      case EntrySource.noData:
        return 'لا توجد بيانات';
    }
  }
}

/// دورة حياة وحالات السجل الأربعة الصريحة مع حالات التعارض وإغلاق الفترات (REQ-46 / §3.1)
enum EntrySyncStatus {
  localOnly, // محلي فقط: السجل كُتب على تخزين الجهاز فقط ولم يُطلب مزامنته
  pendingSync, // بانتظار المزامنة: أُدرج في قائمة انتظار الإرسال التلقائي
  synced, // محفوظ سحابياً: استلم الخادم السجل وخزنه كنسخة غير معتمدة رسمياً
  authoritativeApproved, // معتمد رسمياً: راجع المنسق أو النظام السجل وأُقفل رسمياً
  rejectedIntervalClosed, // مرفوض: انتهاء المهلة وإغلاق الفترة بتوقيت الخادم UTC
  conflictStale, // تعارض مراجعة قديمة: وصول نسخة أقدم من المسجلة حالياً
}

extension EntrySyncStatusExt on EntrySyncStatus {
  String get label {
    switch (this) {
      case EntrySyncStatus.localOnly:
        return 'محلي فقط';
      case EntrySyncStatus.pendingSync:
        return 'بانتظار المزامنة';
      case EntrySyncStatus.synced:
        return 'محفوظ سحابياً';
      case EntrySyncStatus.authoritativeApproved:
        return 'معتمد رسمياً';
      case EntrySyncStatus.rejectedIntervalClosed:
        return 'مرفوض: الفترة مغلقة';
      case EntrySyncStatus.conflictStale:
        return 'تعارض: نسخة قديمة';
    }
  }
}

/// تقييم وتيرة التزام اللاعب بالخطة
enum PaceEvaluation {
  above, // تجاوز الخطة (> 105%)
  onPlan, // ضمن الخطة [95% - 105%]
  below, // أقل من الخطة (< 95%)
}

/// حالة المسيرة العسكرية للخصم
enum MarchStatus {
  idle, // في القلعة
  marching, // في الطريق
  arrived, // وصلت
  recalled, // تم العودة
}

extension MarchStatusExt on MarchStatus {
  String get label {
    switch (this) {
      case MarchStatus.idle:
        return 'في القلعة';
      case MarchStatus.marching:
        return 'مسيرة متحركة';
      case MarchStatus.arrived:
        return 'وصلت الهدف';
      case MarchStatus.recalled:
        return 'عائدة';
    }
  }
}

/// قالب المنسق القابل للحفظ وإعادة الاستخدام (WarTemplate)
class WarTemplate {
  final String id;
  final String name;
  final WarType warType;
  final int durationHours;
  final int updateCount;
  final int graceMinutes;
  final EntryMode entryMode;
  final double? maxSpeedupLimitHours;
  final double? maxCoinsLimit;
  final double? maxResourcesLimit;
  final String playerInstructions;
  final DateTime createdAt;

  const WarTemplate({
    required this.id,
    required this.name,
    this.warType = WarType.speedupsOnly,
    this.durationHours = 2,
    this.updateCount = 4,
    this.graceMinutes = 10,
    this.entryMode = EntryMode.afterInterval,
    this.maxSpeedupLimitHours,
    this.maxCoinsLimit,
    this.maxResourcesLimit,
    this.playerInstructions = '',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'war_type': warType.name,
    'duration_hours': durationHours,
    'update_count': updateCount,
    'grace_minutes': graceMinutes,
    'entry_mode': entryMode.name,
    'max_speedup_limit_hours': maxSpeedupLimitHours,
    'max_coins_limit': maxCoinsLimit,
    'max_resources_limit': maxResourcesLimit,
    'player_instructions': playerInstructions,
    'created_at': createdAt.toIso8601String(),
  };

  factory WarTemplate.fromMap(Map<String, dynamic> map) {
    return WarTemplate(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'قالب غير مسمى',
      warType: WarType.values.firstWhere(
        (e) => e.name == map['war_type'],
        orElse: () => WarType.speedupsOnly,
      ),
      durationHours: (map['duration_hours'] as num?)?.toInt() ?? 2,
      updateCount: (map['update_count'] as num?)?.toInt() ?? 4,
      graceMinutes: (map['grace_minutes'] as num?)?.toInt() ?? 10,
      entryMode: EntryMode.values.firstWhere(
        (e) => e.name == map['entry_mode'],
        orElse: () => EntryMode.afterInterval,
      ),
      maxSpeedupLimitHours: (map['max_speedup_limit_hours'] as num?)?.toDouble(),
      maxCoinsLimit: (map['max_coins_limit'] as num?)?.toDouble(),
      maxResourcesLimit: (map['max_resources_limit'] as num?)?.toDouble(),
      playerInstructions: map['player_instructions']?.toString() ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// فترة زمنية داخل الحرب (WarInterval)
class WarInterval {
  final String id;
  final String warId;
  final int intervalNumber;
  final DateTime openTime;
  final DateTime closeTime;
  final DateTime graceCloseTime;

  const WarInterval({
    required this.id,
    required this.warId,
    required this.intervalNumber,
    required this.openTime,
    required this.closeTime,
    required this.graceCloseTime,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'interval_number': intervalNumber,
    'open_time': openTime.toUtc().toIso8601String(),
    'close_time': closeTime.toUtc().toIso8601String(),
    'grace_close_time': graceCloseTime.toUtc().toIso8601String(),
  };

  factory WarInterval.fromMap(Map<String, dynamic> map) {
    return WarInterval(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      intervalNumber: (map['interval_number'] as num?)?.toInt() ?? 1,
      openTime: (DateTime.tryParse(map['open_time'].toString()) ?? DateTime.now()).toUtc(),
      closeTime: (DateTime.tryParse(map['close_time'].toString()) ?? DateTime.now()).toUtc(),
      graceCloseTime: (DateTime.tryParse(map['grace_close_time'].toString()) ?? DateTime.now()).toUtc(),
    );
  }
}

/// مشارك في الحرب مع لقطة البداية المعتمدة (WarParticipant)
/// نسبة المشاركة والميزانية المعتمدة لقطة تاريخية لا تتغير بتغير مخزون اللاعب لاحقاً
class WarParticipant {
  final String id;
  final String warId;
  final String playerId;
  final String playerName;
  final int baselineArmy;
  final double participationBudgetPct; // مثلا 50%
  final double lockedBaselineSpeedups; // ساعات تسريع البداية المعتمدة
  final double lockedBaselineCoins; // عملات البداية المعتمدة
  final double lockedBaselineResources; // موارد البداية المعتمدة
  final bool isExternal; // لاعب خارجي للمساعدة
  final String coordinatorNotes;

  const WarParticipant({
    required this.id,
    required this.warId,
    required this.playerId,
    required this.playerName,
    this.baselineArmy = 0,
    this.participationBudgetPct = 100.0,
    this.lockedBaselineSpeedups = 0.0,
    this.lockedBaselineCoins = 0.0,
    this.lockedBaselineResources = 0.0,
    this.isExternal = false,
    this.coordinatorNotes = '',
  });

  /// الميزانية المخصصة للحرب بناء على نسبة المشاركة
  double get budgetedSpeedups =>
      lockedBaselineSpeedups * (participationBudgetPct / 100.0);
  double get budgetedCoins =>
      lockedBaselineCoins * (participationBudgetPct / 100.0);
  double get budgetedResources =>
      lockedBaselineResources * (participationBudgetPct / 100.0);

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'player_id': playerId,
    'player_name': playerName,
    'baseline_army': baselineArmy,
    'participation_budget_pct': participationBudgetPct,
    'locked_baseline_speedups': lockedBaselineSpeedups,
    'locked_baseline_coins': lockedBaselineCoins,
    'locked_baseline_resources': lockedBaselineResources,
    'is_external': isExternal,
    'coordinator_notes': coordinatorNotes,
  };

  factory WarParticipant.fromMap(Map<String, dynamic> map) {
    return WarParticipant(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      playerId: map['player_id']?.toString() ?? '',
      playerName: map['player_name']?.toString() ?? '',
      baselineArmy: (map['baseline_army'] as num?)?.toInt() ?? 0,
      participationBudgetPct:
          (map['participation_budget_pct'] as num?)?.toDouble() ?? 100.0,
      lockedBaselineSpeedups:
          (map['locked_baseline_speedups'] as num?)?.toDouble() ?? 0.0,
      lockedBaselineCoins:
          (map['locked_baseline_coins'] as num?)?.toDouble() ?? 0.0,
      lockedBaselineResources:
          (map['locked_baseline_resources'] as num?)?.toDouble() ?? 0.0,
      isExternal: map['is_external'] as bool? ?? false,
      coordinatorNotes: map['coordinator_notes']?.toString() ?? '',
    );
  }
}

/// إدخال زمني في الحرب (WarEntry)
class WarEntry {
  final String id;
  final String warId;
  final String intervalId;
  final String? segmentId;
  final String playerId;
  final int intervalNumber;
  final DateTime recordedAt;
  final EntrySource entrySource;
  final int armyLost;
  final int armyHealed;
  final int armyAdded;
  final double speedupsUsed;
  final double coinsUsed;
  final double resourcesUsed;
  final String? overrideReason;
  final String? coordinatorId;
  final int revisionVersion; // رقم المراجعة للقفل التفاؤلي (REQ-46)
  final EntrySyncStatus syncStatus; // دورة حياة السجل والمزامنة (REQ-46 / §3.1)
  final String? idempotencyKey; // مفتاح عدم التكرار للعملية (Idempotency Key / §3.1)

  const WarEntry({
    required this.id,
    required this.warId,
    required this.intervalId,
    this.segmentId,
    required this.playerId,
    required this.intervalNumber,
    required this.recordedAt,
    this.entrySource = EntrySource.onTime,
    this.armyLost = 0,
    this.armyHealed = 0,
    this.armyAdded = 0,
    this.speedupsUsed = 0.0,
    this.coinsUsed = 0.0,
    this.resourcesUsed = 0.0,
    this.overrideReason,
    this.coordinatorId,
    this.revisionVersion = 1,
    this.syncStatus = EntrySyncStatus.localOnly,
    this.idempotencyKey,
  });

  WarEntry copyWith({
    String? id,
    String? warId,
    String? intervalId,
    String? segmentId,
    String? playerId,
    int? intervalNumber,
    DateTime? recordedAt,
    EntrySource? entrySource,
    int? armyLost,
    int? armyHealed,
    int? armyAdded,
    double? speedupsUsed,
    double? coinsUsed,
    double? resourcesUsed,
    String? overrideReason,
    String? coordinatorId,
    int? revisionVersion,
    EntrySyncStatus? syncStatus,
    String? idempotencyKey,
  }) {
    return WarEntry(
      id: id ?? this.id,
      warId: warId ?? this.warId,
      intervalId: intervalId ?? this.intervalId,
      segmentId: segmentId ?? this.segmentId,
      playerId: playerId ?? this.playerId,
      intervalNumber: intervalNumber ?? this.intervalNumber,
      recordedAt: recordedAt ?? this.recordedAt,
      entrySource: entrySource ?? this.entrySource,
      armyLost: armyLost ?? this.armyLost,
      armyHealed: armyHealed ?? this.armyHealed,
      armyAdded: armyAdded ?? this.armyAdded,
      speedupsUsed: speedupsUsed ?? this.speedupsUsed,
      coinsUsed: coinsUsed ?? this.coinsUsed,
      resourcesUsed: resourcesUsed ?? this.resourcesUsed,
      overrideReason: overrideReason ?? this.overrideReason,
      coordinatorId: coordinatorId ?? this.coordinatorId,
      revisionVersion: revisionVersion ?? this.revisionVersion,
      syncStatus: syncStatus ?? this.syncStatus,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'interval_id': intervalId,
    'segment_id': segmentId,
    'player_id': playerId,
    'interval_number': intervalNumber,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
    'entry_source': entrySource.name,
    'army_lost': armyLost,
    'army_healed': armyHealed,
    'army_added': armyAdded,
    'speedups_used': speedupsUsed,
    'coins_used': coinsUsed,
    'resources_used': resourcesUsed,
    'override_reason': overrideReason,
    'coordinator_id': coordinatorId,
    'revision_version': revisionVersion,
    'sync_status': syncStatus.name,
    'idempotency_key': idempotencyKey,
  };

  factory WarEntry.fromMap(Map<String, dynamic> map) {
    return WarEntry(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      intervalId: map['interval_id']?.toString() ?? '',
      segmentId: map['segment_id']?.toString(),
      playerId: map['player_id']?.toString() ?? '',
      intervalNumber: (map['interval_number'] as num?)?.toInt() ?? 1,
      recordedAt: map['recorded_at'] != null
          ? (DateTime.tryParse(map['recorded_at'].toString()) ?? DateTime.now()).toUtc()
          : DateTime.now().toUtc(),
      entrySource: EntrySource.values.firstWhere(
        (e) => e.name == map['entry_source'],
        orElse: () => EntrySource.onTime,
      ),
      armyLost: (map['army_lost'] as num?)?.toInt() ?? 0,
      armyHealed: (map['army_healed'] as num?)?.toInt() ?? 0,
      armyAdded: (map['army_added'] as num?)?.toInt() ?? 0,
      speedupsUsed: (map['speedups_used'] as num?)?.toDouble() ?? 0.0,
      coinsUsed: (map['coins_used'] as num?)?.toDouble() ?? 0.0,
      resourcesUsed: (map['resources_used'] as num?)?.toDouble() ?? 0.0,
      overrideReason: map['override_reason']?.toString(),
      coordinatorId: map['coordinator_id']?.toString(),
      revisionVersion: (map['revision_version'] as num?)?.toInt() ?? 1,
      syncStatus: EntrySyncStatus.values.firstWhere(
        (e) => e.name == map['sync_status'],
        orElse: () => EntrySyncStatus.localOnly,
      ),
      idempotencyKey: map['idempotency_key']?.toString(),
    );
  }
}

/// خاصيات الخصم الثلاث (مشاة، رماة، فرسان - كل منها 0 إلى 5)
class OpponentTraits {
  final int infantry;
  final int archers;
  final int cavalry;

  const OpponentTraits({
    this.infantry = 5,
    this.archers = 5,
    this.cavalry = 5,
  });

  int get total => infantry + archers + cavalry;

  Map<String, dynamic> toMap() => {
    'infantry': infantry,
    'archers': archers,
    'cavalry': cavalry,
  };

  factory OpponentTraits.fromMap(Map<String, dynamic> map) {
    return OpponentTraits(
      infantry: (map['infantry'] as num?)?.toInt() ?? 5,
      archers: (map['archers'] as num?)?.toInt() ?? 5,
      cavalry: (map['cavalry'] as num?)?.toInt() ?? 5,
    );
  }

  OpponentTraits copyWith({int? infantry, int? archers, int? cavalry}) {
    return OpponentTraits(
      infantry: infantry ?? this.infantry,
      archers: archers ?? this.archers,
      cavalry: cavalry ?? this.cavalry,
    );
  }
}

/// مملكة الخصم المنفصلة ومسيرتها (WarOpponentKingdom)
class WarOpponentKingdom {
  final String id;
  final String warId;
  final int kingdomNumber;
  final String leaderName;
  final String? allianceTag;
  final OpponentTraits initialTraits;
  final OpponentTraits currentTraits;
  final MarchStatus marchStatus;
  final int? marchDurationSeconds;
  final DateTime? marchStartTime;
  final DateTime? marchArrivalTime;
  final String coordinatorNotes;

  const WarOpponentKingdom({
    required this.id,
    required this.warId,
    required this.kingdomNumber,
    required this.leaderName,
    this.allianceTag,
    this.initialTraits = const OpponentTraits(),
    this.currentTraits = const OpponentTraits(),
    this.marchStatus = MarchStatus.idle,
    this.marchDurationSeconds,
    this.marchStartTime,
    this.marchArrivalTime,
    this.coordinatorNotes = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'kingdom_number': kingdomNumber,
    'leader_name': leaderName,
    'alliance_tag': allianceTag,
    'initial_traits': initialTraits.toMap(),
    'current_traits': currentTraits.toMap(),
    'march_status': marchStatus.name,
    'march_duration_seconds': marchDurationSeconds,
    'march_start_time': marchStartTime?.toIso8601String(),
    'march_arrival_time': marchArrivalTime?.toIso8601String(),
    'coordinator_notes': coordinatorNotes,
  };

  factory WarOpponentKingdom.fromMap(Map<String, dynamic> map) {
    return WarOpponentKingdom(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt() ?? 0,
      leaderName: map['leader_name']?.toString() ?? '',
      allianceTag: map['alliance_tag']?.toString(),
      initialTraits: map['initial_traits'] is Map
          ? OpponentTraits.fromMap(map['initial_traits'] as Map<String, dynamic>)
          : const OpponentTraits(),
      currentTraits: map['current_traits'] is Map
          ? OpponentTraits.fromMap(map['current_traits'] as Map<String, dynamic>)
          : const OpponentTraits(),
      marchStatus: MarchStatus.values.firstWhere(
        (e) => e.name == map['march_status'],
        orElse: () => MarchStatus.idle,
      ),
      marchDurationSeconds: (map['march_duration_seconds'] as num?)?.toInt(),
      marchStartTime: map['march_start_time'] != null
          ? DateTime.tryParse(map['march_start_time'].toString())
          : null,
      marchArrivalTime: map['march_arrival_time'] != null
          ? DateTime.tryParse(map['march_arrival_time'].toString())
          : null,
      coordinatorNotes: map['coordinator_notes']?.toString() ?? '',
    );
  }
}

/// سجل تدقيق المنسق (CoordinatorAuditLog)
class CoordinatorAuditLog {
  final String id;
  final String warId;
  final String coordinatorId;
  final String action;
  final String targetPlayerId;
  final String fieldChanged;
  final String oldValue;
  final String newValue;
  final String reason;
  final DateTime timestamp;

  const CoordinatorAuditLog({
    required this.id,
    required this.warId,
    required this.coordinatorId,
    required this.action,
    required this.targetPlayerId,
    required this.fieldChanged,
    required this.oldValue,
    required this.newValue,
    required this.reason,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'coordinator_id': coordinatorId,
    'action': action,
    'target_player_id': targetPlayerId,
    'field_changed': fieldChanged,
    'old_value': oldValue,
    'new_value': newValue,
    'reason': reason,
    'timestamp': timestamp.toIso8601String(),
  };

  factory CoordinatorAuditLog.fromMap(Map<String, dynamic> map) {
    return CoordinatorAuditLog(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      coordinatorId: map['coordinator_id']?.toString() ?? '',
      action: map['action']?.toString() ?? '',
      targetPlayerId: map['target_player_id']?.toString() ?? '',
      fieldChanged: map['field_changed']?.toString() ?? '',
      oldValue: map['old_value']?.toString() ?? '',
      newValue: map['new_value']?.toString() ?? '',
      reason: map['reason']?.toString() ?? '',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// لقطة تكتيكية زمنية لحالة الجيش والموارد في نقطة محددة
class WarSnapshot {
  final String id;
  final String warId;
  final String playerId;
  final int baselineArmy; // حجم الجيش الأساسي
  final int armyLost; // الخسائر القتالية المؤكدة
  final int armyHealed; // الجنود المعالجون
  final int armyAdded; // الإضافات والتعزيزات
  final DateTime recordedAt;
  final bool isVerified; // هل تم التحقق منها

  const WarSnapshot({
    required this.id,
    required this.warId,
    required this.playerId,
    this.baselineArmy = 0,
    this.armyLost = 0,
    this.armyHealed = 0,
    this.armyAdded = 0,
    required this.recordedAt,
    this.isVerified = false,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'player_id': playerId,
    'baseline_army': baselineArmy,
    'army_lost': armyLost,
    'army_healed': armyHealed,
    'army_added': armyAdded,
    'recorded_at': recordedAt.toIso8601String(),
    'is_verified': isVerified,
  };

  factory WarSnapshot.fromMap(Map<String, dynamic> map) {
    return WarSnapshot(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      playerId: map['player_id']?.toString() ?? '',
      baselineArmy: (map['baseline_army'] as num?)?.toInt() ?? 0,
      armyLost: (map['army_lost'] as num?)?.toInt() ?? 0,
      armyHealed: (map['army_healed'] as num?)?.toInt() ?? 0,
      armyAdded: (map['army_added'] as num?)?.toInt() ?? 0,
      recordedAt: map['recorded_at'] != null
          ? DateTime.tryParse(map['recorded_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      isVerified: map['is_verified'] as bool? ?? false,
    );
  }
}

/// كيان الحرب التكتيكية الشامل
class WarEntity {
  final String id;
  final String title;
  final WarType warType;
  final WarStatus status;
  final int opponentKingdomNumber;
  final DateTime startTime;
  final DateTime? endTime;
  final EntryMode entryMode;
  final int? baselineArmyTotal;
  final String coordinatorId;
  final String? templateId;
  final int durationHours;
  final int updateCount;
  final int graceMinutes;
  final String coordinatorInstructions;

  const WarEntity({
    required this.id,
    required this.title,
    this.warType = WarType.speedupsOnly,
    this.status = WarStatus.upcoming,
    this.opponentKingdomNumber = 0,
    required this.startTime,
    this.endTime,
    this.entryMode = EntryMode.duringInterval,
    this.baselineArmyTotal,
    this.coordinatorId = 'coordinator_admin',
    this.templateId,
    this.durationHours = 2,
    this.updateCount = 4,
    this.graceMinutes = 10,
    this.coordinatorInstructions = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'war_type': warType.name,
    'status': status.name,
    'opponent_kingdom': opponentKingdomNumber,
    'start_time': startTime.toIso8601String(),
    'end_time': endTime?.toIso8601String(),
    'entry_mode': entryMode.name,
    'baseline_army_total': baselineArmyTotal,
    'coordinator_id': coordinatorId,
    'template_id': templateId,
    'duration_hours': durationHours,
    'update_count': updateCount,
    'grace_minutes': graceMinutes,
    'coordinator_instructions': coordinatorInstructions,
  };

  factory WarEntity.fromMap(Map<String, dynamic> map) {
    return WarEntity(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'معركة جديدة',
      warType: WarType.values.firstWhere(
        (e) => e.name == map['war_type'],
        orElse: () => WarType.speedupsOnly,
      ),
      status: WarStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => WarStatus.upcoming,
      ),
      opponentKingdomNumber: (map['opponent_kingdom'] as num?)?.toInt() ?? 0,
      startTime: map['start_time'] != null
          ? DateTime.tryParse(map['start_time'].toString()) ?? DateTime.now()
          : DateTime.now(),
      endTime: map['end_time'] != null
          ? DateTime.tryParse(map['end_time'].toString())
          : null,
      entryMode: EntryMode.values.firstWhere(
        (e) => e.name == map['entry_mode'],
        orElse: () => EntryMode.duringInterval,
      ),
      baselineArmyTotal: (map['baseline_army_total'] as num?)?.toInt(),
      coordinatorId: map['coordinator_id']?.toString() ?? 'coordinator_admin',
      templateId: map['template_id']?.toString(),
      durationHours: (map['duration_hours'] as num?)?.toInt() ?? 2,
      updateCount: (map['update_count'] as num?)?.toInt() ?? 4,
      graceMinutes: (map['grace_minutes'] as num?)?.toInt() ?? 10,
      coordinatorInstructions: map['coordinator_instructions']?.toString() ?? '',
    );
  }

  WarEntity copyWith({
    String? title,
    WarType? warType,
    WarStatus? status,
    int? opponentKingdomNumber,
    DateTime? startTime,
    DateTime? endTime,
    EntryMode? entryMode,
    int? baselineArmyTotal,
    String? coordinatorId,
    String? templateId,
    int? durationHours,
    int? updateCount,
    int? graceMinutes,
    String? coordinatorInstructions,
  }) {
    return WarEntity(
      id: id,
      title: title ?? this.title,
      warType: warType ?? this.warType,
      status: status ?? this.status,
      opponentKingdomNumber: opponentKingdomNumber ?? this.opponentKingdomNumber,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      entryMode: entryMode ?? this.entryMode,
      baselineArmyTotal: baselineArmyTotal ?? this.baselineArmyTotal,
      coordinatorId: coordinatorId ?? this.coordinatorId,
      templateId: templateId ?? this.templateId,
      durationHours: durationHours ?? this.durationHours,
      updateCount: updateCount ?? this.updateCount,
      graceMinutes: graceMinutes ?? this.graceMinutes,
      coordinatorInstructions: coordinatorInstructions ?? this.coordinatorInstructions,
    );
  }
}

/// نموذج مرفقات وتقارير المعركة السحابية (REQ-47)
class WarAttachment {
  final String id;
  final String warId;
  final String fileName;
  final String fileUrl;
  final int fileSizeBytes;
  final String mimeType;
  final DateTime uploadedAt;
  final String? uploadedBy;

  const WarAttachment({
    required this.id,
    required this.warId,
    required this.fileName,
    required this.fileUrl,
    required this.fileSizeBytes,
    required this.mimeType,
    required this.uploadedAt,
    this.uploadedBy,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'war_id': warId,
        'file_name': fileName,
        'file_url': fileUrl,
        'file_size_bytes': fileSizeBytes,
        'mime_type': mimeType,
        'uploaded_at': uploadedAt.toIso8601String(),
        'uploaded_by': uploadedBy,
      };

  factory WarAttachment.fromMap(Map<String, dynamic> map) {
    return WarAttachment(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      fileName: map['file_name']?.toString() ?? '',
      fileUrl: map['file_url']?.toString() ?? '',
      fileSizeBytes: (map['file_size_bytes'] as num?)?.toInt() ?? 0,
      mimeType: map['mime_type']?.toString() ?? 'image/png',
      uploadedAt: map['uploaded_at'] != null
          ? DateTime.tryParse(map['uploaded_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      uploadedBy: map['uploaded_by']?.toString(),
    );
  }
}

