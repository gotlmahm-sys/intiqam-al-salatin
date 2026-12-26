/// أنواع بيانات الميزات المعتمدة في Feature Registry
enum FeatureDataType {
  integer,
  numeric,
  boolean,
  enumType,
  jsonBreakdown,
  timer,
  text,
  listType,
}

enum FeatureLifecycleStatus { active, disabled, beta, archived }

enum FeatureKind {
  playerData,
  identifierMetadata,
  configuration,
  derivedMetric,
  warOperational,
  opponentIntelligence,
  platformMetric,
}

enum FeatureStorageMode {
  latestOnly,
  timeSeriesBalance,
  eventTimerLog,
  complexStructuredData,
}

enum FeatureStorageAdapter { unifiedValues, dedicatedTable }

enum FeatureContextType { general, war }

class FeatureScopeDef {
  final String key;
  final String label;

  const FeatureScopeDef({required this.key, required this.label});
}

/// تعريف ميزة واحدة داخل السجل المركزي (Feature Registry)
class UnifiedFeatureSpec {
  final String? featureId;
  final String featureKey;
  final String? parentFeatureId;
  final String displayName;
  final String displayNameEn;
  final String description;
  final String category;
  final FeatureKind featureKind;
  final FeatureDataType dataType;
  final String canonicalUnit;
  final String sourceOfTruth;
  final List<num> allowedMultipliers;
  final FeatureStorageAdapter storageAdapter;
  final FeatureStorageMode storageMode;
  final List<FeatureScopeDef> scopesSchema;
  final List<String> usageModes; // table_column | war_operational | analytics_metric
  final List<String> supportedAggregations;
  final bool supportsComparison;
  final bool supportsHistory;
  final bool supportsStatistics;
  final bool supportsRanking;
  final bool supportsRankOnlyPrivacy;
  final bool supportsSharing;
  final bool supportsSubFeaturePermissions;
  final bool visibleToCoordinator;
  final bool supportsWarStatistics;
  final bool supportsOwnerUsageMetrics;
  final String? defaultWarTiming; // start_war | during_war | end_war | comparison
  final String retentionPolicy;
  final int registryVersion;
  final FeatureLifecycleStatus status;
  final String timeAnalysisProfile; // army_flow | resource_balance | rate_level | event_timer
  final List<String> supportedPermissions;
  final List<String> compatibleWarTypes;
  final bool isBackendReady;
  final bool isGloballyEnabled;
  final num? minValue;
  final num? maxValue;

  const UnifiedFeatureSpec({
    this.featureId,
    required this.featureKey,
    this.parentFeatureId,
    required this.displayName,
    required this.displayNameEn,
    this.description = '',
    required this.category,
    this.featureKind = FeatureKind.playerData,
    required this.dataType,
    required this.canonicalUnit,
    this.sourceOfTruth = 'unified_feature_values',
    this.allowedMultipliers = const [1],
    this.storageAdapter = FeatureStorageAdapter.unifiedValues,
    this.storageMode = FeatureStorageMode.timeSeriesBalance,
    this.scopesSchema = const [],
    this.usageModes = const ['analytics_metric'],
    this.supportedAggregations = const ['sum', 'avg', 'min', 'max', 'count'],
    this.supportsComparison = true,
    this.supportsHistory = true,
    this.supportsStatistics = true,
    this.supportsRanking = true,
    this.supportsRankOnlyPrivacy = true,
    this.supportsSharing = true,
    this.supportsSubFeaturePermissions = false,
    this.visibleToCoordinator = true,
    this.supportsWarStatistics = true,
    this.supportsOwnerUsageMetrics = true,
    this.defaultWarTiming,
    this.retentionPolicy = 'append_only_permanent',
    this.registryVersion = 1,
    this.status = FeatureLifecycleStatus.active,
    this.timeAnalysisProfile = 'resource_balance',
    this.supportedPermissions = const [
      'view',
      'insert',
      'edit',
      'view_statistics',
      'view_ranking',
      'view_ranking_value',
      'compare',
      'share',
      'include_in_war',
    ],
    this.compatibleWarTypes = const ['kingdom_war'],
    this.isBackendReady = true,
    this.isGloballyEnabled = true,
    this.minValue,
    this.maxValue,
  });

  String get resolvedFeatureId => featureId ?? featureKey;

  bool get isMetadataOrIdentifier =>
      featureKind == FeatureKind.identifierMetadata ||
      featureKind == FeatureKind.configuration;

  bool get supportsWorkflowMenu =>
      status != FeatureLifecycleStatus.disabled &&
      status != FeatureLifecycleStatus.archived &&
      !isMetadataOrIdentifier &&
      (supportsSharing || supportsStatsOp || supportsRankingOp);

  bool get supportsStatsOp =>
      !isMetadataOrIdentifier &&
      supportsStatistics &&
      dataType != FeatureDataType.boolean &&
      dataType != FeatureDataType.text;

  bool get supportsRankingOp =>
      !isMetadataOrIdentifier &&
      supportsRanking &&
      (dataType == FeatureDataType.integer ||
          dataType == FeatureDataType.numeric ||
          dataType == FeatureDataType.jsonBreakdown);

  bool get supportsCompareOp =>
      !isMetadataOrIdentifier && supportsComparison && supportsStatsOp;

  bool get supportsShareOp => !isMetadataOrIdentifier && supportsSharing;

  bool supportsTableColumnForWar(String warType) =>
      isGloballyEnabled &&
      isBackendReady &&
      status != FeatureLifecycleStatus.disabled &&
      usageModes.contains('table_column') &&
      compatibleWarTypes.contains(warType);
}

/// حالة القيمة الحالية لميزة معينة لدى لاعب محدد
class FeatureValueState {
  final String ownerUserId;
  final String ownerName;
  final int kingdomNumber;
  final String featureKey;
  final String scopeKey;
  final double rawInputValue;
  final double appliedMultiplier;
  final double canonicalValue;
  final String canonicalUnit;
  final String lastActorUserId;
  final String lastActorName;
  final FeatureContextType contextType;
  final String? warId;
  final DateTime updatedAtUtc;

  const FeatureValueState({
    required this.ownerUserId,
    required this.ownerName,
    required this.kingdomNumber,
    required this.featureKey,
    this.scopeKey = 'all',
    required this.rawInputValue,
    this.appliedMultiplier = 1.0,
    required this.canonicalValue,
    required this.canonicalUnit,
    required this.lastActorUserId,
    required this.lastActorName,
    this.contextType = FeatureContextType.general,
    this.warId,
    required this.updatedAtUtc,
  });
}

/// سجل تدقيق وتطور زمني هيكلي غير قابل للتعديل (Append-Only)
class FeatureAuditRecord {
  final String id;
  final int entrySeq;
  final String ownerUserId;
  final String ownerName;
  final String actorUserId;
  final String actorName;
  final int kingdomNumber;
  final String featureKey;
  final String scopeKey;
  final double? previousValue;
  final double newValue;
  final double rawInputValue;
  final double appliedMultiplier;
  final String canonicalUnit;
  final String changeType; // manual_update | stock_increase | consumption | correction | chest_open
  final FeatureContextType contextType;
  final String? warId;
  final DateTime recordedAtUtc;

  const FeatureAuditRecord({
    required this.id,
    required this.entrySeq,
    required this.ownerUserId,
    required this.ownerName,
    required this.actorUserId,
    required this.actorName,
    required this.kingdomNumber,
    required this.featureKey,
    this.scopeKey = 'all',
    this.previousValue,
    required this.newValue,
    required this.rawInputValue,
    this.appliedMultiplier = 1.0,
    required this.canonicalUnit,
    this.changeType = 'manual_update',
    this.contextType = FeatureContextType.general,
    this.warId,
    required this.recordedAtUtc,
  });

  double get delta => newValue - (previousValue ?? 0.0);
}

/// صلاحية مشاركة ميزة بين مالك البيانات ومستفيد مع تفرع وإلغاء تدقيقي
class FeaturePermissionGrant {
  final String id;
  final String ownerUserId;
  final String ownerName;
  final String granteeUserId;
  final String granteeName;
  final int kingdomNumber;
  final String featureKey;
  final String scopeKey;
  final bool explicitDeny;
  final bool canView;
  final bool canInsert;
  final bool canEditOwn;
  final bool canEditOthers;
  final bool canReviewApprove;
  final bool canManagePermissions;
  final DateTime grantedAtUtc;
  final DateTime? expiresAtUtc;
  final DateTime? revokedAtUtc;
  final String? revokedByUserId;
  final String sourceType; // individual | template
  final String? templateId;
  final int? templateVersion;
  final String? grantedByName;
  final Set<String> allowedOperations;
  final String? lockedWarId;
  final bool pendingRevokeAfterWar;

  const FeaturePermissionGrant({
    required this.id,
    required this.ownerUserId,
    required this.ownerName,
    required this.granteeUserId,
    required this.granteeName,
    required this.kingdomNumber,
    required this.featureKey,
    this.scopeKey = 'all',
    this.explicitDeny = false,
    this.canView = true,
    this.canInsert = false,
    this.canEditOwn = false,
    this.canEditOthers = false,
    this.canReviewApprove = false,
    this.canManagePermissions = false,
    required this.grantedAtUtc,
    this.expiresAtUtc,
    this.revokedAtUtc,
    this.revokedByUserId,
    this.sourceType = 'individual',
    this.templateId,
    this.templateVersion,
    this.grantedByName,
    this.allowedOperations = const {},
    this.lockedWarId,
    this.pendingRevokeAfterWar = false,
  });

  bool hasOperation(String op, DateTime nowUtc) {
    if (!isActiveAt(nowUtc)) return false;
    if (allowedOperations.isNotEmpty) {
      return allowedOperations.contains(op);
    }
    return switch (op) {
      'view' => canView,
      'insert' => canInsert || canEditOthers,
      'edit' => canEditOthers,
      'view_statistics' => canView,
      'view_ranking' => canView,
      'view_ranking_value' => canView,
      'compare' => canView,
      'share' => canManagePermissions,
      'include_in_war' => canView,
      _ => false,
    };
  }

  bool isActiveAt(DateTime nowUtc) {
    if (explicitDeny) return false;
    // قرار #9 / OP-07: الموافقة الممنوحة للحرب تستمر حتى نهاية الحرب
    if (lockedWarId != null && lockedWarId!.isNotEmpty) {
      if (expiresAtUtc != null && !expiresAtUtc!.isAfter(nowUtc)) return false;
      return true;
    }
    if (revokedAtUtc != null) return false;
    if (expiresAtUtc != null && !expiresAtUtc!.isAfter(nowUtc)) return false;
    return true;
  }

  FeaturePermissionGrant copyWith({
    bool? explicitDeny,
    bool? canView,
    bool? canEditOthers,
    DateTime? revokedAtUtc,
    String? revokedByUserId,
    String? lockedWarId,
    bool clearLockedWarId = false,
    bool? pendingRevokeAfterWar,
  }) {
    return FeaturePermissionGrant(
      id: id,
      ownerUserId: ownerUserId,
      ownerName: ownerName,
      granteeUserId: granteeUserId,
      granteeName: granteeName,
      kingdomNumber: kingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
      explicitDeny: explicitDeny ?? this.explicitDeny,
      canView: canView ?? this.canView,
      canInsert: canInsert,
      canEditOwn: canEditOwn,
      canEditOthers: canEditOthers ?? this.canEditOthers,
      canReviewApprove: canReviewApprove,
      canManagePermissions: canManagePermissions,
      grantedAtUtc: grantedAtUtc,
      expiresAtUtc: expiresAtUtc,
      revokedAtUtc: revokedAtUtc ?? this.revokedAtUtc,
      revokedByUserId: revokedByUserId ?? this.revokedByUserId,
      sourceType: sourceType,
      templateId: templateId,
      templateVersion: templateVersion,
      grantedByName: grantedByName,
      allowedOperations: allowedOperations,
      lockedWarId: clearLockedWarId ? null : (lockedWarId ?? this.lockedWarId),
      pendingRevokeAfterWar:
          pendingRevokeAfterWar ?? this.pendingRevokeAfterWar,
    );
  }
}

/// طلب صلاحية وصول لميزة وتفرع محدد
class FeaturePermissionRequest {
  final String id;
  final String requesterUserId;
  final String requesterName;
  final String targetUserId;
  final String targetName;
  final int kingdomNumber;
  final String featureKey;
  final String scopeKey;
  final String requestedLevel; // view | edit
  final String status; // pending | approved | rejected | cancelled
  final DateTime createdAtUtc;
  final DateTime? respondedAtUtc;

  const FeaturePermissionRequest({
    required this.id,
    required this.requesterUserId,
    required this.requesterName,
    required this.targetUserId,
    required this.targetName,
    required this.kingdomNumber,
    required this.featureKey,
    this.scopeKey = 'all',
    this.requestedLevel = 'view',
    this.status = 'pending',
    required this.createdAtUtc,
    this.respondedAtUtc,
  });

  FeaturePermissionRequest copyWith({
    String? status,
    DateTime? respondedAtUtc,
  }) {
    return FeaturePermissionRequest(
      id: id,
      requesterUserId: requesterUserId,
      requesterName: requesterName,
      targetUserId: targetUserId,
      targetName: targetName,
      kingdomNumber: kingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
      requestedLevel: requestedLevel,
      status: status ?? this.status,
      createdAtUtc: createdAtUtc,
      respondedAtUtc: respondedAtUtc ?? this.respondedAtUtc,
    );
  }
}

class PermissionTemplateRule {
  final String featureKey;
  final String scopeKey;
  final bool canView;
  final bool canEditOthers;
  final Set<String> operations;

  const PermissionTemplateRule({
    required this.featureKey,
    this.scopeKey = 'all',
    this.canView = true,
    this.canEditOthers = false,
    this.operations = const {},
  });
}

class PermissionTemplateDef {
  final String id;
  final String name;
  final String description;
  final int version;
  final String? createdBy;
  final String? updatedBy;
  final int? kingdomNumber;
  final bool isSharedInKingdom;
  final List<PermissionTemplateRule> rules;

  const PermissionTemplateDef({
    required this.id,
    required this.name,
    required this.description,
    this.version = 1,
    this.createdBy,
    this.updatedBy,
    this.kingdomNumber,
    this.isSharedInKingdom = true,
    required this.rules,
  });

  PermissionTemplateDef copyWith({
    String? name,
    String? description,
    int? version,
    String? updatedBy,
    bool? isSharedInKingdom,
    List<PermissionTemplateRule>? rules,
  }) => PermissionTemplateDef(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    version: version ?? this.version,
    createdBy: createdBy,
    updatedBy: updatedBy ?? this.updatedBy,
    kingdomNumber: kingdomNumber,
    isSharedInKingdom: isSharedInKingdom ?? this.isSharedInKingdom,
    rules: rules ?? this.rules,
  );
}

/// سجل علاقات الميزة بملفات المشروع وجداول قاعدة البيانات والاختبارات
class FeatureDependencyEntry {
  final String featureId;
  final String featureKey;
  final String? parentFeatureId;
  final List<String> uiRoutes;
  final List<String> playerUiFiles;
  final List<String> coordinatorUiFiles;
  final List<String> assistantUiFiles;
  final List<String> ownerUiFiles;
  final List<String> frontendServices;
  final List<String> backendServices;
  final List<String> repositories;
  final List<String> databaseTables;
  final List<String> databaseColumns;
  final List<String> databaseFunctions;
  final List<String> edgeFunctions;
  final List<String> permissionDependencies;
  final List<String> statisticsDependencies;
  final List<String> rankingDependencies;
  final List<String> comparisonDependencies;
  final List<String> warDependencies;
  final List<String> tests;
  final List<String> dependencyTypes;
  final String impactDescription;
  final int registryVersion;
  final DateTime lastVerifiedAt;

  const FeatureDependencyEntry({
    required this.featureId,
    required this.featureKey,
    this.parentFeatureId,
    this.uiRoutes = const [],
    this.playerUiFiles = const [],
    this.coordinatorUiFiles = const [],
    this.assistantUiFiles = const [],
    this.ownerUiFiles = const [],
    this.frontendServices = const [],
    this.backendServices = const [],
    this.repositories = const [],
    this.databaseTables = const [],
    this.databaseColumns = const [],
    this.databaseFunctions = const [],
    this.edgeFunctions = const [],
    this.permissionDependencies = const [],
    this.statisticsDependencies = const [],
    this.rankingDependencies = const [],
    this.comparisonDependencies = const [],
    this.warDependencies = const [],
    this.tests = const [],
    this.dependencyTypes = const [],
    this.impactDescription = '',
    this.registryVersion = 1,
    required this.lastVerifiedAt,
  });

  List<String> get allProjectFilePaths => {
    ...playerUiFiles,
    ...coordinatorUiFiles,
    ...assistantUiFiles,
    ...ownerUiFiles,
    ...frontendServices,
    ...backendServices,
    ...repositories,
    ...permissionDependencies,
    ...statisticsDependencies,
    ...rankingDependencies,
    ...comparisonDependencies,
    ...warDependencies,
    ...tests,
  }.where((p) => p.endsWith('.dart') || p.endsWith('.sql') || p.endsWith('.ts')).toList();
}

class FeatureRankingEntry {
  final String ownerUserId;
  final String ownerName;
  final double? currentValue;
  final double? periodDelta;
  final int rank;
  final bool isHiddenByPrivacy;

  const FeatureRankingEntry({
    required this.ownerUserId,
    required this.ownerName,
    required this.currentValue,
    required this.periodDelta,
    required this.rank,
    required this.isHiddenByPrivacy,
  });
}

/// حدث ومؤقت حي يعتمد توقيت الخادم UTC
class FeatureEventTimerRecord {
  final String id;
  final String ownerUserId;
  final String createdByUserId;
  final String updatedByUserId;
  final int kingdomNumber;
  final String featureKey;
  final String? warId;
  final String title;
  final DateTime startTimeUtc;
  final DateTime targetEndUtc;
  final String status; // active | completed | cancelled

  const FeatureEventTimerRecord({
    required this.id,
    required this.ownerUserId,
    required this.createdByUserId,
    required this.updatedByUserId,
    required this.kingdomNumber,
    required this.featureKey,
    this.warId,
    required this.title,
    required this.startTimeUtc,
    required this.targetEndUtc,
    this.status = 'active',
  });

  String resolvedStatus(DateTime serverNowUtc) {
    if (status == 'cancelled') return 'cancelled';
    if (!targetEndUtc.isAfter(serverNowUtc)) return 'completed';
    return 'active';
  }

  Duration remaining(DateTime serverNowUtc) {
    final diff = targetEndUtc.difference(serverNowUtc);
    return diff.isNegative ? Duration.zero : diff;
  }
}
