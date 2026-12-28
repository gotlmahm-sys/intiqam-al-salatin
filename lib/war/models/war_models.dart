import '../../evolution/models/evolution_table_models.dart';
import 'war_category_rules.dart';
export 'war_category_rules.dart';
export 'war_settlement_models.dart';

/// مراحل دورة حياة حرب الممالك الكاملة (Draft -> Setup -> Preview -> Approved -> Published -> Entry -> Review -> Close -> Finish -> Settlement -> Archived)
enum WarLifecycleStage {
  draft,
  setup,
  preview,
  approved,
  published,
  entry,
  review,
  closeIntervals,
  finish,
  settlement,
  archived,
}

extension WarLifecycleStageExt on WarLifecycleStage {
  String get apiKey {
    switch (this) {
      case WarLifecycleStage.draft:
        return 'draft';
      case WarLifecycleStage.setup:
        return 'setup';
      case WarLifecycleStage.preview:
        return 'preview';
      case WarLifecycleStage.approved:
        return 'approved';
      case WarLifecycleStage.published:
        return 'published';
      case WarLifecycleStage.entry:
        return 'entry';
      case WarLifecycleStage.review:
        return 'review';
      case WarLifecycleStage.closeIntervals:
        return 'close_intervals';
      case WarLifecycleStage.finish:
        return 'finish';
      case WarLifecycleStage.settlement:
        return 'settlement';
      case WarLifecycleStage.archived:
        return 'archived';
    }
  }

  String get label {
    switch (this) {
      case WarLifecycleStage.draft:
        return 'مسودة';
      case WarLifecycleStage.setup:
        return 'تجهيز وإعداد';
      case WarLifecycleStage.preview:
        return 'معاينة';
      case WarLifecycleStage.approved:
        return 'معتمدة للنشر';
      case WarLifecycleStage.published:
        return 'منشورة للاعبين';
      case WarLifecycleStage.entry:
        return 'إدخال البيانات';
      case WarLifecycleStage.review:
        return 'مراجعة واعتماد';
      case WarLifecycleStage.closeIntervals:
        return 'إغلاق الفترات';
      case WarLifecycleStage.finish:
        return 'إنهاء الحرب';
      case WarLifecycleStage.settlement:
        return 'تسوية وخصم';
      case WarLifecycleStage.archived:
        return 'مؤرشفة';
    }
  }

  bool get isVisibleToPlayers {
    switch (this) {
      case WarLifecycleStage.draft:
      case WarLifecycleStage.setup:
      case WarLifecycleStage.preview:
      case WarLifecycleStage.approved:
        return false;
      case WarLifecycleStage.published:
      case WarLifecycleStage.entry:
      case WarLifecycleStage.review:
      case WarLifecycleStage.closeIntervals:
      case WarLifecycleStage.finish:
      case WarLifecycleStage.settlement:
      case WarLifecycleStage.archived:
        return true;
    }
  }

  static WarLifecycleStage fromApiKey(
    String? value, {
    WarStatus fallbackStatus = WarStatus.upcoming,
    bool isSettled = false,
  }) {
    for (final stage in WarLifecycleStage.values) {
      if (stage.apiKey == value || stage.name == value) {
        return stage;
      }
    }
    if (fallbackStatus == WarStatus.archived) return WarLifecycleStage.archived;
    if (isSettled) return WarLifecycleStage.settlement;
    if (fallbackStatus == WarStatus.finished) return WarLifecycleStage.finish;
    if (fallbackStatus == WarStatus.active) return WarLifecycleStage.entry;
    return WarLifecycleStage.published;
  }
}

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

/// وتيرة وتوقيت طلب بيانات الإدخال من اللاعبين
enum WarSubmissionFrequency {
  perInterval, // في فترات محددة
  onceAtEnd, // مرة واحدة في نهاية الحرب
  recurring, // بصورة متكررة ومستمرة
}

extension WarSubmissionFrequencyExt on WarSubmissionFrequency {
  String get label {
    switch (this) {
      case WarSubmissionFrequency.perInterval:
        return 'في فترات محددة';
      case WarSubmissionFrequency.onceAtEnd:
        return 'مرة واحدة في نهاية الحرب';
      case WarSubmissionFrequency.recurring:
        return 'بصورة متكررة ومستمرة';
    }
  }
}

/// مصدر وحالة الإدخال الزمني (REQ §2.3)
enum EntrySource {
  onTime, // إدخال صحيح في الموعد
  lateInGrace, // إدخال متأخر داخل مدة السماح
  outOfBounds, // إدخال خارج النطاق المسموح
  missing, // إدخال مفقود (لا يتحول إلى صفر تلقائياً)
  explicitZero, // قيمة صفرية مدخلة صراحة
  retainedPrevious, // قيمة محتفظ بها من إدخال سابق
  coordinatorOverride, // تعديل يدوي من المنسق
  late, // للتوافق العكسي: متأخر
  inherited, // للتوافق العكسي: موروثة
  noData, // للتوافق العكسي: لا توجد بيانات
}

extension EntrySourceExt on EntrySource {
  String get label {
    switch (this) {
      case EntrySource.onTime:
        return 'في الموعد';
      case EntrySource.lateInGrace:
        return 'متأخر داخل فترة السماح';
      case EntrySource.outOfBounds:
        return 'خارج النطاق المسموح';
      case EntrySource.missing:
        return 'مفقود';
      case EntrySource.explicitZero:
        return 'قيمة صفرية صريحة';
      case EntrySource.retainedPrevious:
        return 'محتفظ بها من إدخال سابق';
      case EntrySource.coordinatorOverride:
        return 'تعديل يدوي من المنسق';
      case EntrySource.late:
        return 'متأخر';
      case EntrySource.inherited:
        return 'موروثة (تلقائي)';
      case EntrySource.noData:
        return 'لا توجد بيانات';
    }
  }

  bool get isMissing =>
      this == EntrySource.missing || this == EntrySource.noData;
  bool get isExplicitZero => this == EntrySource.explicitZero;
  bool get isRetained =>
      this == EntrySource.retainedPrevious || this == EntrySource.inherited;
  bool get isLateInGrace => this == EntrySource.lateInGrace;
  bool get isOutOfBounds => this == EntrySource.outOfBounds;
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

/// حالات مراجعة واعتماد إدخال اللاعب المستقلة عن حالة الحرب والفترة
enum EntryReviewStatus {
  draft, // مسودة محلية قبل الإرسال
  submitted, // مرسل من اللاعب
  pendingReview, // قيد المراجعة لدى المنسق
  approved, // مقبول ومعتمد
  rejected, // مرفوض مع توثيق السبب
  needsCorrection, // مطلوب التصحيح وإعادة الإرسال
}

extension EntryReviewStatusExt on EntryReviewStatus {
  String get label {
    switch (this) {
      case EntryReviewStatus.draft:
        return 'مسودة';
      case EntryReviewStatus.submitted:
        return 'مرسل';
      case EntryReviewStatus.pendingReview:
        return 'قيد المراجعة';
      case EntryReviewStatus.approved:
        return 'مقبول ومعتمد';
      case EntryReviewStatus.rejected:
        return 'مرفوض';
      case EntryReviewStatus.needsCorrection:
        return 'يحتاج تصحيح';
    }
  }

  bool get canPlayerEditOrResubmit =>
      this == EntryReviewStatus.draft ||
      this == EntryReviewStatus.rejected ||
      this == EntryReviewStatus.needsCorrection;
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
      maxSpeedupLimitHours: (map['max_speedup_limit_hours'] as num?)
          ?.toDouble(),
      maxCoinsLimit: (map['max_coins_limit'] as num?)?.toDouble(),
      maxResourcesLimit: (map['max_resources_limit'] as num?)?.toDouble(),
      playerInstructions: map['player_instructions']?.toString() ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// حالات الفترة الزمنية الأربع الصريحة (Interval Status)
enum IntervalStatus {
  scheduled, // مجدولة: لم يحن وقت البدء بعد
  active, // نشطة: مفتوحة للإدخال في الوقت المحدد
  gracePeriod, // فترة السماح: مفتوحة للإدخال المتأخر
  closed, // مغلقة: انتهت المهلة وفترة السماح
  settled, // معتمدة ومسوّاة
}

extension IntervalStatusExt on IntervalStatus {
  String get label {
    switch (this) {
      case IntervalStatus.scheduled:
        return 'مجدولة (لم تبدأ)';
      case IntervalStatus.active:
        return 'نشطة (مفتوحة)';
      case IntervalStatus.gracePeriod:
        return 'فترة السماح';
      case IntervalStatus.closed:
        return 'مغلقة';
      case IntervalStatus.settled:
        return 'مسوّاة ومقفلة';
    }
  }

  bool get isOpenForPlayer =>
      this == IntervalStatus.active || this == IntervalStatus.gracePeriod;
}

/// فترة زمنية داخل الحرب (WarInterval)
class WarInterval {
  final String id;
  final String warId;
  final int intervalNumber;
  final DateTime openTime;
  final DateTime closeTime;
  final DateTime graceCloseTime;
  final String? manualStatus; // 'closed' | 'open' | null
  final String? closedBy;
  final DateTime? closedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const WarInterval({
    required this.id,
    required this.warId,
    required this.intervalNumber,
    required this.openTime,
    required this.closeTime,
    required this.graceCloseTime,
    this.manualStatus,
    this.closedBy,
    this.closedAt,
    this.createdAt,
    this.updatedAt,
  });

  /// تحديد حالة الفترة بناء على توقيت الخادم الموحد UTC وحالة الحرب والإغلاق الإداري الصريح
  IntervalStatus getStatus({DateTime? currentTime, bool isWarSettled = false}) {
    if (isWarSettled) return IntervalStatus.settled;
    if (manualStatus == 'closed') return IntervalStatus.closed;
    final now = (currentTime ?? DateTime.now()).toUtc();
    final openUtc = openTime.toUtc();
    final closeUtc = closeTime.toUtc();
    final graceUtc = graceCloseTime.toUtc();

    if (now.isBefore(openUtc)) return IntervalStatus.scheduled;
    if (now.isBefore(closeUtc)) return IntervalStatus.active;
    if (now.isBefore(graceUtc)) return IntervalStatus.gracePeriod;
    return IntervalStatus.closed;
  }

  WarInterval copyWith({
    String? id,
    String? warId,
    int? intervalNumber,
    DateTime? openTime,
    DateTime? closeTime,
    DateTime? graceCloseTime,
    String? manualStatus,
    String? closedBy,
    DateTime? closedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return WarInterval(
      id: id ?? this.id,
      warId: warId ?? this.warId,
      intervalNumber: intervalNumber ?? this.intervalNumber,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      graceCloseTime: graceCloseTime ?? this.graceCloseTime,
      manualStatus: manualStatus ?? this.manualStatus,
      closedBy: closedBy ?? this.closedBy,
      closedAt: closedAt ?? this.closedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'interval_number': intervalNumber,
    'open_time': openTime.toUtc().toIso8601String(),
    'close_time': closeTime.toUtc().toIso8601String(),
    'grace_close_time': graceCloseTime.toUtc().toIso8601String(),
    'manual_status': manualStatus,
    'closed_by': closedBy,
    'closed_at': closedAt?.toUtc().toIso8601String(),
    'created_at': createdAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
  };

  factory WarInterval.fromMap(Map<String, dynamic> map) {
    return WarInterval(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      intervalNumber: (map['interval_number'] as num?)?.toInt() ?? 1,
      openTime:
          (DateTime.tryParse(map['open_time'].toString()) ?? DateTime.now())
              .toUtc(),
      closeTime:
          (DateTime.tryParse(map['close_time'].toString()) ?? DateTime.now())
              .toUtc(),
      graceCloseTime:
          (DateTime.tryParse(map['grace_close_time'].toString()) ??
                  DateTime.now())
              .toUtc(),
      manualStatus: map['manual_status']?.toString(),
      closedBy: map['closed_by']?.toString(),
      closedAt: map['closed_at'] != null
          ? DateTime.tryParse(map['closed_at'].toString())?.toUtc()
          : null,
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      updatedAt: map['updated_at'] != null
          ? (DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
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

  /// اسم تكتيكي مخصص للاعب أثناء الحرب (Battle Custom Alias)
  /// يسمح بتنسيق القلاع دون كشف الهوية الحقيقية للاعب في المواضع التكتيكية
  final String? customAlias;

  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int version;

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
    this.customAlias,
    this.createdAt,
    this.updatedAt,
    this.version = 1,
  });

  /// الاسم المعروض تكتيكياً في شاشات الحرب لعامة المشاركين والخصوم:
  /// إذا وُجد اسم مستعار صالح يُستخدم، وإلا يُستخدم الاسم الأصلي للاعب
  String get tacticalDisplayName {
    if (customAlias != null && customAlias!.trim().isNotEmpty) {
      return customAlias!.trim();
    }
    return playerName;
  }

  /// الاسم المعروض للأدوار المخولة (منسق، مالك، أو صاحب الحساب نفسه):
  /// يُظهر الاسم المستعار متبوعاً بالاسم الأصلي للتدقيق والربط
  String get authorizedDisplayName {
    if (customAlias != null && customAlias!.trim().isNotEmpty) {
      return '${customAlias!.trim()} ($playerName)';
    }
    return playerName;
  }

  /// هل لدى اللاعب اسم تكتيكي مخصص؟
  bool get hasCustomAlias =>
      customAlias != null && customAlias!.trim().isNotEmpty;

  /// الميزانية المخصصة للحرب بناء على نسبة المشاركة
  double get budgetedSpeedups =>
      lockedBaselineSpeedups * (participationBudgetPct / 100.0);
  double get budgetedCoins =>
      lockedBaselineCoins * (participationBudgetPct / 100.0);
  double get budgetedResources =>
      lockedBaselineResources * (participationBudgetPct / 100.0);

  WarParticipant copyWith({
    String? id,
    String? warId,
    String? playerId,
    String? playerName,
    int? baselineArmy,
    double? participationBudgetPct,
    double? lockedBaselineSpeedups,
    double? lockedBaselineCoins,
    double? lockedBaselineResources,
    bool? isExternal,
    String? coordinatorNotes,
    String? customAlias,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
  }) {
    return WarParticipant(
      id: id ?? this.id,
      warId: warId ?? this.warId,
      playerId: playerId ?? this.playerId,
      playerName: playerName ?? this.playerName,
      baselineArmy: baselineArmy ?? this.baselineArmy,
      participationBudgetPct:
          participationBudgetPct ?? this.participationBudgetPct,
      lockedBaselineSpeedups:
          lockedBaselineSpeedups ?? this.lockedBaselineSpeedups,
      lockedBaselineCoins: lockedBaselineCoins ?? this.lockedBaselineCoins,
      lockedBaselineResources:
          lockedBaselineResources ?? this.lockedBaselineResources,
      isExternal: isExternal ?? this.isExternal,
      coordinatorNotes: coordinatorNotes ?? this.coordinatorNotes,
      customAlias: customAlias ?? this.customAlias,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
    );
  }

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
    'custom_alias': customAlias,
    'created_at': createdAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'version': version,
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
      customAlias: map['custom_alias']?.toString(),
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      updatedAt: map['updated_at'] != null
          ? (DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      version: (map['version'] as num?)?.toInt() ?? 1,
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
  final String?
  idempotencyKey; // مفتاح عدم التكرار للعملية (Idempotency Key / §3.1)
  final String? kingdomId; // معرف المملكة السحابي
  final int? kingdomNumber; // رقم المملكة
  final DateTime? createdAt; // وقت إنشاء السجل (UTC)
  final DateTime? updatedAt; // وقت التعديل الأخير (UTC)
  final Map<String, dynamic>? conflictLog; // تفاصيل حقول التعارض إن وُجدت
  final bool isApproved; // هل تم اعتماد السجل رسمياً
  final String? approvedBy; // معرّف المنسق أو المساعد المعتمد
  final DateTime? approvedAt; // توقيت الاعتماد
  final EntryReviewStatus reviewStatus; // حالة مراجعة الإدخال المستقلة
  final String? rejectionReason; // سبب الرفض أو طلب التصحيح
  final String? rejectedBy; // معرّف المنسق أو المساعد الرافض
  final DateTime? rejectedAt; // توقيت الرفض
  final bool enteredOnBehalf; // هل تم الإدخال بالنيابة عن اللاعب
  final String? enteredByUserId; // معرّف المستخدم الذي نفذ الإدخال بالنيابة
  final Map<String, dynamic> customFieldValues; // قيم الحقول الديناميكية للحرب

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
    this.kingdomId,
    this.kingdomNumber,
    this.createdAt,
    this.updatedAt,
    this.conflictLog,
    this.isApproved = false,
    this.approvedBy,
    this.approvedAt,
    EntryReviewStatus? reviewStatus,
    this.rejectionReason,
    this.rejectedBy,
    this.rejectedAt,
    this.enteredOnBehalf = false,
    this.enteredByUserId,
    this.customFieldValues = const {},
  }) : reviewStatus =
           reviewStatus ??
           (isApproved
               ? EntryReviewStatus.approved
               : EntryReviewStatus.submitted);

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
    String? kingdomId,
    int? kingdomNumber,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, dynamic>? conflictLog,
    bool? isApproved,
    String? approvedBy,
    DateTime? approvedAt,
    EntryReviewStatus? reviewStatus,
    String? rejectionReason,
    String? rejectedBy,
    DateTime? rejectedAt,
    bool? enteredOnBehalf,
    String? enteredByUserId,
    Map<String, dynamic>? customFieldValues,
  }) {
    final resolvedApproved = isApproved ?? this.isApproved;
    final resolvedReviewStatus =
        reviewStatus ??
        (isApproved == true ? EntryReviewStatus.approved : this.reviewStatus);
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
      kingdomId: kingdomId ?? this.kingdomId,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      conflictLog: conflictLog ?? this.conflictLog,
      isApproved: resolvedApproved,
      approvedBy: approvedBy ?? this.approvedBy,
      approvedAt: approvedAt ?? this.approvedAt,
      reviewStatus: resolvedReviewStatus,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      rejectedBy: rejectedBy ?? this.rejectedBy,
      rejectedAt: rejectedAt ?? this.rejectedAt,
      enteredOnBehalf: enteredOnBehalf ?? this.enteredOnBehalf,
      enteredByUserId: enteredByUserId ?? this.enteredByUserId,
      customFieldValues: customFieldValues ?? this.customFieldValues,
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
    'kingdom_id': kingdomId,
    'kingdom_number': kingdomNumber,
    'created_at': createdAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'conflict_log': conflictLog,
    'is_approved': isApproved,
    'approved_by': approvedBy,
    'approved_at': approvedAt?.toUtc().toIso8601String(),
    'review_status': reviewStatus.name,
    'rejection_reason': rejectionReason,
    'rejected_by': rejectedBy,
    'rejected_at': rejectedAt?.toUtc().toIso8601String(),
    'entered_on_behalf': enteredOnBehalf,
    'entered_by_user_id': enteredByUserId,
    'custom_field_values': customFieldValues,
  };

  factory WarEntry.fromMap(Map<String, dynamic> map) {
    final approved =
        map['is_approved'] as bool? ??
        (map['sync_status'] == 'authoritativeApproved');
    final parsedReviewStatus = map['review_status'] != null
        ? EntryReviewStatus.values.firstWhere(
            (e) => e.name == map['review_status'],
            orElse: () => approved
                ? EntryReviewStatus.approved
                : EntryReviewStatus.submitted,
          )
        : (approved ? EntryReviewStatus.approved : EntryReviewStatus.submitted);
    return WarEntry(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      intervalId: map['interval_id']?.toString() ?? '',
      segmentId: map['segment_id']?.toString(),
      playerId: map['player_id']?.toString() ?? '',
      intervalNumber: (map['interval_number'] as num?)?.toInt() ?? 1,
      recordedAt: map['recorded_at'] != null
          ? (DateTime.tryParse(map['recorded_at'].toString()) ?? DateTime.now())
                .toUtc()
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
        orElse: () => approved
            ? EntrySyncStatus.authoritativeApproved
            : EntrySyncStatus.synced,
      ),
      idempotencyKey: map['idempotency_key']?.toString(),
      kingdomId: map['kingdom_id']?.toString(),
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt(),
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      updatedAt: map['updated_at'] != null
          ? (DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      conflictLog: map['conflict_log'] is Map<String, dynamic>
          ? map['conflict_log'] as Map<String, dynamic>
          : null,
      isApproved: approved,
      approvedBy: map['approved_by']?.toString(),
      approvedAt: map['approved_at'] != null
          ? DateTime.tryParse(map['approved_at'].toString())?.toUtc()
          : null,
      reviewStatus: parsedReviewStatus,
      rejectionReason: map['rejection_reason']?.toString(),
      rejectedBy: map['rejected_by']?.toString(),
      rejectedAt: map['rejected_at'] != null
          ? DateTime.tryParse(map['rejected_at'].toString())?.toUtc()
          : null,
      enteredOnBehalf:
          map['entered_on_behalf'] as bool? ??
          (map['entry_source'] == 'coordinatorOverride' ||
              (map['coordinator_id'] != null &&
                  map['coordinator_id'].toString().isNotEmpty &&
                  map['coordinator_id'] != map['player_id'])),
      enteredByUserId:
          map['entered_by_user_id']?.toString() ??
          map['coordinator_id']?.toString(),
      customFieldValues: map['custom_field_values'] is Map
          ? Map<String, dynamic>.from(map['custom_field_values'] as Map)
          : const {},
    );
  }
}

/// خاصيات الخصم الثلاث (مشاة، رماة، فرسان - كل منها 0 إلى 5)
class OpponentTraits {
  final int infantry;
  final int archers;
  final int cavalry;

  const OpponentTraits({this.infantry = 5, this.archers = 5, this.cavalry = 5});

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
  final List<Map<String, dynamic>> estimates;
  String get opponentGroup => estimates.lastOrNull?['group']?.toString() ?? '';
  final List<String> marchHistory;

  WarOpponentKingdom changeMarch({
    required DateTime now,
    required String actor,
    int? seconds,
    MarchStatus? stop,
  }) {
    final running =
        marchStatus == MarchStatus.marching &&
        marchStartTime != null &&
        marchArrivalTime != null;
    if (stop == null &&
        (seconds == null || seconds == 0 || (!running && seconds < 0))) {
      throw ArgumentError('مدة غير صالحة');
    }
    final start = running ? marchStartTime!.toUtc() : now.toUtc();
    final end = stop != null
        ? marchArrivalTime!
        : (running ? marchArrivalTime!.toUtc() : start).add(
            Duration(seconds: seconds!),
          );
    if (stop == null && !end.isAfter(now)) {
      throw ArgumentError('يجب أن يكون وقت الانتهاء في المستقبل');
    }
    final status = stop ?? MarchStatus.marching;
    return WarOpponentKingdom.fromMap({
      ...toMap(),
      'march_start_time': start.toIso8601String(),
      'march_arrival_time': end.toUtc().toIso8601String(),
      'march_duration_seconds': end.difference(start).inSeconds,
      'march_status': status.name,
      'march_history': [
        ...marchHistory,
        '${now.toUtc().toIso8601String()} • $actor • ${stop == null
            ? (running ? "تعديل" : "بدء")
            : stop == MarchStatus.arrived
            ? "تأكيد الوصول"
            : "استدعاء"} ${seconds ?? ""} • ${end.toUtc().toIso8601String()}',
      ],
    });
  }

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
    this.estimates = const [],
    this.marchHistory = const [],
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
    'estimates': estimates,
    'march_history': marchHistory,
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
          ? OpponentTraits.fromMap(
              map['initial_traits'] as Map<String, dynamic>,
            )
          : const OpponentTraits(),
      currentTraits: map['current_traits'] is Map
          ? OpponentTraits.fromMap(
              map['current_traits'] as Map<String, dynamic>,
            )
          : const OpponentTraits(),
      marchStatus: MarchStatus.values.firstWhere(
        (e) => e.name == map['march_status'],
        orElse: () => MarchStatus.idle,
      ),
      estimates: (map['estimates'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      marchHistory: List<String>.from(map['march_history'] ?? const []),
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
  final WarCategory category;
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
  final bool isSettled; // هل تم اعتماد النتائج وخصم الاستهلاك
  final String?
  settlementId; // معرف عملية الاعتماد لمنع التكرار (Idempotency Token)
  final DateTime? settledAt; // توقيت الاعتماد
  final String? settledBy; // معرف المستخدم المخول بالاعتماد
  final String? kingdomId; // معرف المملكة السحابي (UUID)
  final int? kingdomNumber; // رقم المملكة المعتمد
  final DateTime? createdAt; // وقت إنشاء السجل (UTC)
  final DateTime? updatedAt; // وقت آخر تعديل (UTC)
  final int version; // رقم إصدار الكيان لتتبع التعارض
  final List<String> requiredFields; // الحقول الإلزامية المطلوبة من اللاعبين
  final List<String> optionalFields; // الحقول الاختيارية المتاحة للاعبين
  final WarSubmissionFrequency submissionFrequency; // توقيت طلب البيانات
  final WarLifecycleStage lifecycleStage; // مرحلة دورة حياة الحرب
  final List<TableFieldDefinition>
  entryFieldDefinitions; // حقول الإدخال الديناميكية
  final Map<String, dynamic>
  requiredInputsSpec; // مواصفات المدخلات المطلوبة (جيش/موارد/تسريعات)
  final String? approvedBy; // معرّف المعتمد قبل النشر
  final DateTime? approvedAt; // وقت الاعتماد
  final DateTime? publishedAt; // وقت النشر الفعلي للاعبين
  final DateTime? tablesRevealAtUtc; // ميعاد ظهور جداول الحرب للاعبين (UTC)
  final List<String> featureKeys; // الميزات المعتمدة للحرب من Feature Registry
  final List<String> marchAllowedRoles; // الأدوار المخولة بإدخال مسيرة الخصم
  final int marchDefaultMinutes; // المدة الافتراضية لمسيرة الخصم بالدقائق

  bool get isVisibleToPlayers => lifecycleStage.isVisibleToPlayers;

  bool areTablesRevealedAt(DateTime nowUtc) {
    final reveal = tablesRevealAtUtc;
    if (reveal == null) return isVisibleToPlayers;
    return !nowUtc.toUtc().isBefore(reveal.toUtc());
  }

  const WarEntity({
    required this.id,
    required this.title,
    this.category = WarCategory.kingdomWar,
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
    this.isSettled = false,
    this.settlementId,
    this.settledAt,
    this.settledBy,
    this.kingdomId,
    this.kingdomNumber,
    this.createdAt,
    this.updatedAt,
    this.version = 1,
    this.requiredFields = const ['army_lost', 'army_healed', 'speedups'],
    this.optionalFields = const ['army_added', 'coins', 'resources'],
    this.submissionFrequency = WarSubmissionFrequency.perInterval,
    this.lifecycleStage = WarLifecycleStage.published,
    this.entryFieldDefinitions = const [],
    this.requiredInputsSpec = const {},
    this.approvedBy,
    this.approvedAt,
    this.publishedAt,
    this.tablesRevealAtUtc,
    this.featureKeys = const [
      'player_troops',
      'player_resources',
      'player_speedups',
    ],
    this.marchAllowedRoles = const [
      'coordinator',
      'assistant_coordinator',
      'assistant_kingdom',
    ],
    this.marchDefaultMinutes = 5,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'category': category.name,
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
    'is_settled': isSettled,
    'settlement_id': settlementId,
    'settled_at': settledAt?.toIso8601String(),
    'settled_by': settledBy,
    'kingdom_id': kingdomId,
    'kingdom_number': kingdomNumber,
    'created_at': createdAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'version': version,
    'required_fields': requiredFields,
    'optional_fields': optionalFields,
    'submission_frequency': submissionFrequency.name,
    'lifecycle_stage': lifecycleStage.apiKey,
    'entry_field_definitions': entryFieldDefinitions
        .map((f) => f.toMap())
        .toList(),
    'required_inputs_spec': requiredInputsSpec,
    'approved_by': approvedBy,
    'approved_at': approvedAt?.toUtc().toIso8601String(),
    'published_at': publishedAt?.toUtc().toIso8601String(),
    'tables_reveal_at_utc': tablesRevealAtUtc?.toUtc().toIso8601String(),
    'feature_keys': featureKeys,
    'march_allowed_roles': marchAllowedRoles,
    'march_default_minutes': marchDefaultMinutes,
  };

  factory WarEntity.fromMap(Map<String, dynamic> map) {
    return WarEntity(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'معركة جديدة',
      category: WarCategory.values.firstWhere(
        (c) => c.name == map['category'],
        orElse: () => WarCategory.kingdomWar,
      ),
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
      coordinatorInstructions:
          map['coordinator_instructions']?.toString() ?? '',
      isSettled: map['is_settled'] as bool? ?? false,
      settlementId: map['settlement_id']?.toString(),
      settledAt: map['settled_at'] != null
          ? DateTime.tryParse(map['settled_at'].toString())
          : null,
      settledBy: map['settled_by']?.toString(),
      kingdomId: map['kingdom_id']?.toString(),
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt(),
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      updatedAt: map['updated_at'] != null
          ? (DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now())
                .toUtc()
          : null,
      version: (map['version'] as num?)?.toInt() ?? 1,
      requiredFields:
          (map['required_fields'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['army_lost', 'army_healed', 'speedups'],
      optionalFields:
          (map['optional_fields'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['army_added', 'coins', 'resources'],
      submissionFrequency: WarSubmissionFrequency.values.firstWhere(
        (e) => e.name == map['submission_frequency'],
        orElse: () => WarSubmissionFrequency.perInterval,
      ),
      lifecycleStage: WarLifecycleStageExt.fromApiKey(
        map['lifecycle_stage']?.toString(),
        fallbackStatus: WarStatus.values.firstWhere(
          (e) => e.name == map['status'],
          orElse: () => WarStatus.upcoming,
        ),
        isSettled: map['is_settled'] as bool? ?? false,
      ),
      entryFieldDefinitions:
          (map['entry_field_definitions'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (e) =>
                    TableFieldDefinition.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList() ??
          const [],
      requiredInputsSpec: map['required_inputs_spec'] is Map
          ? Map<String, dynamic>.from(map['required_inputs_spec'] as Map)
          : const {},
      approvedBy: map['approved_by']?.toString(),
      approvedAt: map['approved_at'] != null
          ? DateTime.tryParse(map['approved_at'].toString())?.toUtc()
          : null,
      publishedAt: map['published_at'] != null
          ? DateTime.tryParse(map['published_at'].toString())?.toUtc()
          : null,
      tablesRevealAtUtc: map['tables_reveal_at_utc'] != null
          ? DateTime.tryParse(map['tables_reveal_at_utc'].toString())?.toUtc()
          : null,
      featureKeys:
          (map['feature_keys'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['player_troops', 'player_resources', 'player_speedups'],
      marchAllowedRoles:
          (map['march_allowed_roles'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['coordinator', 'assistant_coordinator', 'assistant_kingdom'],
      marchDefaultMinutes: (map['march_default_minutes'] as num?)?.toInt() ?? 5,
    );
  }

  WarEntity copyWith({
    String? id,
    String? title,
    WarCategory? category,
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
    bool? isSettled,
    String? settlementId,
    DateTime? settledAt,
    String? settledBy,
    String? kingdomId,
    int? kingdomNumber,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    List<String>? requiredFields,
    List<String>? optionalFields,
    WarSubmissionFrequency? submissionFrequency,
    WarLifecycleStage? lifecycleStage,
    List<TableFieldDefinition>? entryFieldDefinitions,
    Map<String, dynamic>? requiredInputsSpec,
    String? approvedBy,
    DateTime? approvedAt,
    DateTime? publishedAt,
    DateTime? tablesRevealAtUtc,
    List<String>? featureKeys,
    List<String>? marchAllowedRoles,
    int? marchDefaultMinutes,
  }) {
    return WarEntity(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      warType: warType ?? this.warType,
      status: status ?? this.status,
      opponentKingdomNumber:
          opponentKingdomNumber ?? this.opponentKingdomNumber,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      entryMode: entryMode ?? this.entryMode,
      baselineArmyTotal: baselineArmyTotal ?? this.baselineArmyTotal,
      coordinatorId: coordinatorId ?? this.coordinatorId,
      templateId: templateId ?? this.templateId,
      durationHours: durationHours ?? this.durationHours,
      updateCount: updateCount ?? this.updateCount,
      graceMinutes: graceMinutes ?? this.graceMinutes,
      coordinatorInstructions:
          coordinatorInstructions ?? this.coordinatorInstructions,
      isSettled: isSettled ?? this.isSettled,
      settlementId: settlementId ?? this.settlementId,
      settledAt: settledAt ?? this.settledAt,
      settledBy: settledBy ?? this.settledBy,
      kingdomId: kingdomId ?? this.kingdomId,
      kingdomNumber: kingdomNumber ?? this.kingdomNumber,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      requiredFields: requiredFields ?? this.requiredFields,
      optionalFields: optionalFields ?? this.optionalFields,
      submissionFrequency: submissionFrequency ?? this.submissionFrequency,
      lifecycleStage: lifecycleStage ?? this.lifecycleStage,
      entryFieldDefinitions:
          entryFieldDefinitions ?? this.entryFieldDefinitions,
      requiredInputsSpec: requiredInputsSpec ?? this.requiredInputsSpec,
      approvedBy: approvedBy ?? this.approvedBy,
      approvedAt: approvedAt ?? this.approvedAt,
      publishedAt: publishedAt ?? this.publishedAt,
      tablesRevealAtUtc: tablesRevealAtUtc ?? this.tablesRevealAtUtc,
      featureKeys: featureKeys ?? this.featureKeys,
      marchAllowedRoles: marchAllowedRoles ?? this.marchAllowedRoles,
      marchDefaultMinutes: marchDefaultMinutes ?? this.marchDefaultMinutes,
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

/// تفاصيل تسوية واعتماد استهلاك مشارك في الحرب
class ParticipantSettlementDetail {
  final String playerId;
  final String playerName;
  final double speedupHoursConsumed;
  final double resourcesConsumedMillions;
  final double preSpeedupHours;
  final double postSpeedupHours;
  final double preResourcesDirect;
  final double postResourcesDirect;
  final bool hasShortage;
  final String? shortageDetails;

  const ParticipantSettlementDetail({
    required this.playerId,
    required this.playerName,
    required this.speedupHoursConsumed,
    required this.resourcesConsumedMillions,
    required this.preSpeedupHours,
    required this.postSpeedupHours,
    required this.preResourcesDirect,
    required this.postResourcesDirect,
    this.hasShortage = false,
    this.shortageDetails,
  });

  Map<String, dynamic> toMap() => {
    'player_id': playerId,
    'player_name': playerName,
    'speedup_hours_consumed': speedupHoursConsumed,
    'resources_consumed_millions': resourcesConsumedMillions,
    'pre_speedup_hours': preSpeedupHours,
    'post_speedup_hours': postSpeedupHours,
    'pre_resources_direct': preResourcesDirect,
    'post_resources_direct': postResourcesDirect,
    'has_shortage': hasShortage,
    'shortage_details': shortageDetails,
  };

  factory ParticipantSettlementDetail.fromMap(Map<String, dynamic> map) {
    return ParticipantSettlementDetail(
      playerId: map['player_id']?.toString() ?? '',
      playerName: map['player_name']?.toString() ?? '',
      speedupHoursConsumed:
          (map['speedup_hours_consumed'] as num?)?.toDouble() ?? 0.0,
      resourcesConsumedMillions:
          (map['resources_consumed_millions'] as num?)?.toDouble() ?? 0.0,
      preSpeedupHours: (map['pre_speedup_hours'] as num?)?.toDouble() ?? 0.0,
      postSpeedupHours: (map['post_speedup_hours'] as num?)?.toDouble() ?? 0.0,
      preResourcesDirect:
          (map['pre_resources_direct'] as num?)?.toDouble() ?? 0.0,
      postResourcesDirect:
          (map['post_resources_direct'] as num?)?.toDouble() ?? 0.0,
      hasShortage: map['has_shortage'] as bool? ?? false,
      shortageDetails: map['shortage_details']?.toString(),
    );
  }
}

/// سجل اعتماد وخصم استهلاك الحرب الدائم غير القابل للتكرار (WarSettlementRecord)
class WarSettlementRecord {
  final String id; // معرف حتمي ثابت: settle_{warId}
  final String warId;
  final int? kingdomNumber;
  final String settledBy;
  final DateTime settledAt;
  final double totalSpeedupHours;
  final double totalResourcesMillions;
  final List<ParticipantSettlementDetail> participantDetails;
  final String notes;

  const WarSettlementRecord({
    required this.id,
    required this.warId,
    this.kingdomNumber,
    required this.settledBy,
    required this.settledAt,
    required this.totalSpeedupHours,
    required this.totalResourcesMillions,
    required this.participantDetails,
    this.notes = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'war_id': warId,
    'kingdom_number': kingdomNumber,
    'settled_by': settledBy,
    'settled_at': settledAt.toUtc().toIso8601String(),
    'total_speedup_hours': totalSpeedupHours,
    'total_resources_millions': totalResourcesMillions,
    'participant_details': participantDetails.map((p) => p.toMap()).toList(),
    'notes': notes,
  };

  factory WarSettlementRecord.fromMap(Map<String, dynamic> map) {
    final rawDetails = map['participant_details'] as List<dynamic>? ?? [];
    return WarSettlementRecord(
      id: map['id']?.toString() ?? '',
      warId: map['war_id']?.toString() ?? '',
      kingdomNumber: (map['kingdom_number'] as num?)?.toInt(),
      settledBy: map['settled_by']?.toString() ?? 'system',
      settledAt: map['settled_at'] != null
          ? (DateTime.tryParse(map['settled_at'].toString()) ?? DateTime.now())
                .toUtc()
          : DateTime.now().toUtc(),
      totalSpeedupHours:
          (map['total_speedup_hours'] as num?)?.toDouble() ?? 0.0,
      totalResourcesMillions:
          (map['total_resources_millions'] as num?)?.toDouble() ?? 0.0,
      participantDetails: rawDetails
          .map(
            (d) =>
                ParticipantSettlementDetail.fromMap(d as Map<String, dynamic>),
          )
          .toList(),
      notes: map['notes']?.toString() ?? '',
    );
  }
}

/// ملخص مراجعة الاستهلاك قبل الاعتماد (WarSettlementPreview)
class WarSettlementPreview {
  final String warId;
  final String warTitle;
  final WarType warType;
  final bool isSettled;
  final String? settlementId;
  final DateTime? settledAt;
  final double totalSpeedupHours;
  final double totalResourcesMillions;
  final List<ParticipantSettlementDetail> participantDetails;
  final bool canSettle;
  final String? settlementWarning;

  const WarSettlementPreview({
    required this.warId,
    required this.warTitle,
    required this.warType,
    required this.isSettled,
    this.settlementId,
    this.settledAt,
    required this.totalSpeedupHours,
    required this.totalResourcesMillions,
    required this.participantDetails,
    required this.canSettle,
    this.settlementWarning,
  });
}

/// استثناء تشغيل أكثر من حرب نشطة في نفس الوقت ضمن نفس النطاق الإداري للمملكة (REQ §5.1)
class SingleActiveWarException implements Exception {
  final String message;
  final String activeWarId;
  final String attemptedWarId;
  final int? kingdomNumber;

  const SingleActiveWarException({
    required this.message,
    required this.activeWarId,
    required this.attemptedWarId,
    this.kingdomNumber,
  });

  @override
  String toString() =>
      'SingleActiveWarException: $message (Active: $activeWarId, Attempted: $attemptedWarId, Kingdom: $kingdomNumber)';
}

extension WarEntryWindow on WarEntity {
  bool acceptsUpdatesAt(DateTime now) =>
      status == WarStatus.active &&
      !isSettled &&
      !now.isBefore(startTime) &&
      (endTime == null || now.isBefore(endTime!));
}
