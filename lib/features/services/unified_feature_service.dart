import 'package:flutter/foundation.dart';

import '../../core/config/supabase_config.dart';
import '../../core/errors/unauthorized_operation_exception.dart';
import '../../core/services/supabase_service.dart';
import '../../kingdom/services/active_kingdom_service.dart';
import '../../rbac/models/rbac_models.dart';
import '../models/unified_feature_models.dart';

enum FeatureRankingVisibility { rankAndValue, rankOnly, hidden }

enum FeatureStatsPeriod {
  lastWeek,
  lastMonth,
  last3Months,
  last6Months,
  sinceFirst,
  custom,
}

class FeatureStatisticsSummary {
  final double? currentValue;
  final double? previousValue;
  final double? lastDelta;
  final DateTime? previousRecordedAtUtc;
  final DateTime? currentRecordedAtUtc;
  final double? periodStartValue;
  final double? periodEndValue;
  final double confirmedIncrease;
  final double confirmedDecrease;
  final double? documentedConsumption;
  final double? netChange;
  final bool insufficientData;
  final List<FeatureAuditRecord> periodRecords;

  const FeatureStatisticsSummary({
    required this.currentValue,
    required this.previousValue,
    required this.lastDelta,
    required this.previousRecordedAtUtc,
    required this.currentRecordedAtUtc,
    required this.periodStartValue,
    required this.periodEndValue,
    required this.confirmedIncrease,
    required this.confirmedDecrease,
    required this.documentedConsumption,
    required this.netChange,
    required this.insufficientData,
    required this.periodRecords,
  });
}

enum CoordinatorAccessState {
  allowed,
  notAllowed,
  explicitDeny,
  expired,
  notEntered,
}

class CoordinatorPlayerFeatureStatus {
  final String playerUserId;
  final String playerName;
  final CoordinatorAccessState state;
  final double? canonicalValue;
  final String? canonicalUnit;
  final DateTime? updatedAtUtc;

  const CoordinatorPlayerFeatureStatus({
    required this.playerUserId,
    required this.playerName,
    required this.state,
    this.canonicalValue,
    this.canonicalUnit,
    this.updatedAtUtc,
  });
}

/// النواة الموحدة للميزات والصلاحيات والتبديل والتاريخ والترتيب والمؤقتات
/// (Unified Feature Architecture Core — Phase 1 & Phase 2)
class UnifiedFeatureService extends ChangeNotifier {
  static final UnifiedFeatureService instance = UnifiedFeatureService._();
  UnifiedFeatureService._();

  static const List<UnifiedFeatureSpec> defaultSpecs = [
UnifiedFeatureSpec(featureKey:'wheat_direct',displayName:'القمح • مباشر',displayNameEn:'wheat direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'wheat_bag',displayName:'القمح • الحقيبة',displayNameEn:'wheat bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'wood_direct',displayName:'الخشب • مباشر',displayNameEn:'wood direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'wood_bag',displayName:'الخشب • الحقيبة',displayNameEn:'wood bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'iron_direct',displayName:'الحديد • مباشر',displayNameEn:'iron direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'iron_bag',displayName:'الحديد • الحقيبة',displayNameEn:'iron bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'silver_direct',displayName:'الفضة • مباشر',displayNameEn:'silver direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'silver_bag',displayName:'الفضة • الحقيبة',displayNameEn:'silver bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'crystal_direct',displayName:'البلور • مباشر',displayNameEn:'crystal direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'crystal_bag',displayName:'البلور • الحقيبة',displayNameEn:'crystal bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'meteor_direct',displayName:'النيزك • مباشر',displayNameEn:'meteor direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'meteor_bag',displayName:'النيزك • الحقيبة',displayNameEn:'meteor bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'antidote_direct',displayName:'الترياق • مباشر',displayNameEn:'antidote direct',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
UnifiedFeatureSpec(featureKey:'antidote_bag',displayName:'الترياق • الحقيبة',displayNameEn:'antidote bag',category:'resources',dataType:FeatureDataType.numeric,canonicalUnit:'resource',usageModes:['table_column','analytics_metric'],minValue:0),
    UnifiedFeatureSpec(featureKey:'combat_power',displayName:'القوة القتالية',displayNameEn:'Combat power',category:'castle',dataType:FeatureDataType.integer,canonicalUnit:'power',usageModes:['table_column','analytics_metric'],minValue:0),
    UnifiedFeatureSpec(
      featureKey: 'gold_count',
      displayName: 'عدد الذهب',
      displayNameEn: 'Gold Count',
      category: 'resources',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'gold',
      allowedMultipliers: [1, 1000, 1000000],
      storageAdapter: FeatureStorageAdapter.unifiedValues,
      storageMode: FeatureStorageMode.timeSeriesBalance,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
      ],
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'royal_items',
      displayName: 'العناصر السلطانية',
      displayNameEn: 'Royal Items',
      category: 'resources',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'item',
      allowedMultipliers: [1, 1000],
      usageModes: ['table_column', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
      ],
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'march_speedup_25',
      displayName: 'تسريع المسيرة 25%',
      displayNameEn: 'March Speedup 25%',
      category: 'speedups',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'piece',
      allowedMultipliers: [1, 100],
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'march_speedup_50',
      displayName: 'تسريع المسيرة 50%',
      displayNameEn: 'March Speedup 50%',
      category: 'speedups',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'piece',
      allowedMultipliers: [1, 100],
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'glory_coins',
      displayName: 'عملات المجد',
      displayNameEn: 'Glory Coins',
      category: 'resources',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'coin',
      allowedMultipliers: [1, 1000, 10000, 100000, 1000000],
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
      ],
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'active_marches',
      displayName: 'المسيرات الحالية',
      displayNameEn: 'Active Marches',
      category: 'war_events',
      dataType: FeatureDataType.timer,
      canonicalUnit: 'event',
      storageMode: FeatureStorageMode.eventTimerLog,
      usageModes: ['war_operational', 'analytics_metric'],
      supportedAggregations: ['count'],
      timeAnalysisProfile: 'event_timer',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
      ],
    ),
    UnifiedFeatureSpec(
      featureKey: 'player_troops',
      displayName: 'الجيش',
      displayNameEn: 'Troops',
      category: 'army',
      dataType: FeatureDataType.jsonBreakdown,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000, 1000000],
      storageAdapter: FeatureStorageAdapter.dedicatedTable,
      storageMode: FeatureStorageMode.complexStructuredData,
      scopesSchema: [
        FeatureScopeDef(key: 'infantry', label: 'المشاة'),
        FeatureScopeDef(key: 'archers', label: 'الرماة'),
        FeatureScopeDef(key: 'cavalry', label: 'الفرسان'),
        FeatureScopeDef(key: 'chariots', label: 'العربات'),
      ],
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
        'can_review_approve',
      ],
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'player_speedups',
      displayName: 'التسريعات',
      displayNameEn: 'Speedups',
      category: 'speedups',
      dataType: FeatureDataType.jsonBreakdown,
      canonicalUnit: 'minute',
      storageAdapter: FeatureStorageAdapter.dedicatedTable,
      scopesSchema: [
        FeatureScopeDef(key: 'universal', label: 'تسريعات حرة'),
        FeatureScopeDef(key: 'training', label: 'تسريعات التدريب'),
        FeatureScopeDef(key: 'healing', label: 'تسريعات العلاج'),
        FeatureScopeDef(key: 'boxes2h', label: 'صناديق الساعتين'),
        FeatureScopeDef(key: 'march', label: 'تسريعات المسيرة'),
        FeatureScopeDef(key: 'rally', label: 'تسريعات الحشد'),
      ],
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'player_attributes',
      displayName: 'الخاصيات',
      displayNameEn: 'Attributes',
      category: 'castle',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'level',
      storageMode: FeatureStorageMode.latestOnly,
      scopesSchema: [
        FeatureScopeDef(key: 'infantry_attr', label: 'خاصيات المشاة'),
        FeatureScopeDef(key: 'archers_attr', label: 'خاصيات الرماة'),
        FeatureScopeDef(key: 'cavalry_attr', label: 'خاصيات الفرسان'),
      ],
      usageModes: ['table_column', 'war_operational'],
      supportedAggregations: ['avg', 'min', 'max', 'count'],
      timeAnalysisProfile: 'rate_level',
      minValue: 0,
      maxValue: 5,
    ),
    UnifiedFeatureSpec(
      featureKey: 'player_castle',
      displayName: 'بيانات القلعة',
      displayNameEn: 'Castle Profile',
      category: 'castle',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'level',
      storageAdapter: FeatureStorageAdapter.dedicatedTable,
      storageMode: FeatureStorageMode.latestOnly,
      usageModes: ['table_column', 'analytics_metric'],
      supportedAggregations: ['avg', 'min', 'max', 'count'],
      timeAnalysisProfile: 'rate_level',
      supportedPermissions: ['can_view', 'can_insert', 'can_edit_own'],
      minValue: 1,
      maxValue: 50,
    ),
    UnifiedFeatureSpec(
      featureKey: 'player_resources',
      displayName: 'الموارد والصناديق',
      displayNameEn: 'Resources & Boxes',
      category: 'resources',
      dataType: FeatureDataType.jsonBreakdown,
      canonicalUnit: 'resource',
      allowedMultipliers: [1, 1000, 1000000],
      storageAdapter: FeatureStorageAdapter.dedicatedTable,
      storageMode: FeatureStorageMode.timeSeriesBalance,
      scopesSchema: [
        FeatureScopeDef(key: 'top_bar', label: 'الشريط العلوي'),
        FeatureScopeDef(key: 'bag', label: 'الحقيبة'),
        FeatureScopeDef(key: 'boxes', label: 'الصناديق'),
        FeatureScopeDef(key: 'food', label: 'الطعام'),
        FeatureScopeDef(key: 'wood', label: 'الخشب'),
        FeatureScopeDef(key: 'iron', label: 'الحديد'),
        FeatureScopeDef(key: 'silver', label: 'الفضة'),
        FeatureScopeDef(key: 'safe_boxes', label: 'الصناديق الآمنة'),
        FeatureScopeDef(key: 'unsafe_boxes', label: 'الصناديق غير الآمنة'),
      ],
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
      ],
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureKey: 'opponent_data',
      displayName: 'بيانات الخصم',
      displayNameEn: 'Opponent Intelligence',
      category: 'war_events',
      dataType: FeatureDataType.jsonBreakdown,
      canonicalUnit: 'unit',
      allowedMultipliers: [1, 1000, 1000000],
      storageAdapter: FeatureStorageAdapter.dedicatedTable,
      storageMode: FeatureStorageMode.timeSeriesBalance,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'resource_balance',
      supportedPermissions: [
        'can_view',
        'can_insert',
        'can_edit_own',
        'can_edit_others',
        'can_review_approve',
        'can_manage_permissions',
      ],
      minValue: 0,
    ),
    // --- الميزات الفرعية الهرمية للجيش ---
    UnifiedFeatureSpec(
      featureId: 'feat_infantry',
      featureKey: 'infantry',
      parentFeatureId: 'player_troops',
      displayName: 'المشاة',
      displayNameEn: 'Infantry',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000, 1000000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_armored_infantry',
      featureKey: 'armored_infantry',
      parentFeatureId: 'infantry',
      displayName: 'المشاة المدرعة',
      displayNameEn: 'Armored Infantry',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_golden_infantry',
      featureKey: 'golden_infantry',
      parentFeatureId: 'infantry',
      displayName: 'المشاة الذهبية',
      displayNameEn: 'Golden Infantry',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_super_12_infantry',
      featureKey: 'super_12_infantry',
      parentFeatureId: 'infantry',
      displayName: 'المشاة سوبر 12',
      displayNameEn: 'Super 12 Infantry',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_super_11_infantry',
      featureKey: 'super_11_infantry',
      parentFeatureId: 'infantry',
      displayName: 'المشاة سوبر 11',
      displayNameEn: 'Super 11 Infantry',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_archers',
      featureKey: 'archers',
      parentFeatureId: 'player_troops',
      displayName: 'الرماة',
      displayNameEn: 'Archers',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000, 1000000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_cavalry',
      featureKey: 'cavalry',
      parentFeatureId: 'player_troops',
      displayName: 'الفرسان',
      displayNameEn: 'Cavalry',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000, 1000000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    UnifiedFeatureSpec(
      featureId: 'feat_chariots',
      featureKey: 'chariots',
      parentFeatureId: 'player_troops',
      displayName: 'العربات',
      displayNameEn: 'Chariots',
      category: 'army',
      dataType: FeatureDataType.integer,
      canonicalUnit: 'troop',
      allowedMultipliers: [1, 1000, 1000000],
      supportsSubFeaturePermissions: true,
      usageModes: ['table_column', 'war_operational', 'analytics_metric'],
      timeAnalysisProfile: 'army_flow',
      minValue: 0,
    ),
    // --- معرفات وبيانات تعريفية (لا تخضع للترتيب أو الاستهلاك) ---
    UnifiedFeatureSpec(
      featureId: 'meta_game_uid',
      featureKey: 'game_uid',
      displayName: 'معرّف اللعبة (Game UID)',
      displayNameEn: 'Game UID',
      category: 'identity',
      featureKind: FeatureKind.identifierMetadata,
      dataType: FeatureDataType.text,
      canonicalUnit: 'id',
      supportsHistory: false,
      supportsStatistics: false,
      supportsRanking: false,
      supportsComparison: false,
      supportsSharing: false,
      usageModes: [],
      compatibleWarTypes: [],
    ),
    UnifiedFeatureSpec(
      featureId: 'meta_kingdom_number',
      featureKey: 'kingdom_number',
      displayName: 'رقم المملكة',
      displayNameEn: 'Kingdom Number',
      category: 'identity',
      featureKind: FeatureKind.identifierMetadata,
      dataType: FeatureDataType.integer,
      canonicalUnit: 'kingdom',
      supportsHistory: false,
      supportsStatistics: false,
      supportsRanking: false,
      supportsComparison: false,
      supportsSharing: false,
      usageModes: [],
      compatibleWarTypes: [],
    ),
  ];

  static const List<PermissionTemplateDef> defaultTemplates = [
    PermissionTemplateDef(
      id: 'tpl_war_sharing',
      name: 'قالب مشاركة بيانات الحرب',
      description: 'يمنح مشاهدة الجيش والتسريعات وعدد الذهب والمسيرات الحالية',
      rules: [
        PermissionTemplateRule(featureKey: 'player_troops', canView: true),
        PermissionTemplateRule(featureKey: 'player_speedups', canView: true),
        PermissionTemplateRule(featureKey: 'gold_count', canView: true),
        PermissionTemplateRule(featureKey: 'active_marches', canView: true),
      ],
    ),
    PermissionTemplateDef(
      id: 'tpl_player_view',
      name: 'قالب عرض بيانات اللاعب',
      description: 'عرض القلعة والموارد والتسريعات والجيش دون تعديل',
      rules: [
        PermissionTemplateRule(featureKey: 'player_castle', canView: true),
        PermissionTemplateRule(featureKey: 'player_resources', canView: true),
        PermissionTemplateRule(featureKey: 'player_speedups', canView: true),
        PermissionTemplateRule(featureKey: 'player_troops', canView: true),
      ],
    ),
    PermissionTemplateDef(
      id: 'tpl_assistant_coord',
      name: 'قالب مساعد المنسق',
      description: 'عرض الميزات الحربية ومراجعة بيانات الخصم والمسيرات',
      rules: [
        PermissionTemplateRule(featureKey: 'player_troops', canView: true),
        PermissionTemplateRule(featureKey: 'active_marches', canView: true),
        PermissionTemplateRule(
          featureKey: 'opponent_data',
          canView: true,
          canEditOthers: true,
        ),
      ],
    ),
    PermissionTemplateDef(
      id: 'tpl_war_entry',
      name: 'قالب إدخال بيانات الحرب',
      description: 'مشاهدة وتعديل الذهب والموارد وتسريعات المسيرة 25% و50%',
      rules: [
        PermissionTemplateRule(
          featureKey: 'gold_count',
          canView: true,
          canEditOthers: true,
        ),
        PermissionTemplateRule(
          featureKey: 'player_resources',
          canView: true,
          canEditOthers: true,
        ),
        PermissionTemplateRule(featureKey: 'march_speedup_25', canView: true),
        PermissionTemplateRule(featureKey: 'march_speedup_50', canView: true),
      ],
    ),
    PermissionTemplateDef(
      id: 'tpl_opponent_entry',
      name: 'قالب إدخال بيانات الخصم',
      description: 'مشاهدة وإدخال وتحديث أعمدة بيانات الخصم المفوضة',
      rules: [
        PermissionTemplateRule(
          featureKey: 'opponent_data',
          canView: true,
          canEditOthers: true,
        ),
      ],
    ),
    PermissionTemplateDef(
      id: 'tpl_marches_watch',
      name: 'قالب متابعة المسيرات',
      description: 'متابعة المسيرات النشطة وتوقيتاتها ومؤقتاتها بتوقيت UTC',
      rules: [
        PermissionTemplateRule(featureKey: 'active_marches', canView: true),
      ],
    ),
    PermissionTemplateDef(
      id: 'tpl_army_review',
      name: 'قالب مراجعة بيانات الجيش',
      description: 'مشاهدة بيانات الجيش والخاصيات للمراجعة والتقييم',
      rules: [
        PermissionTemplateRule(featureKey: 'player_troops', canView: true),
        PermissionTemplateRule(featureKey: 'player_attributes', canView: true),
      ],
    ),
  ];

  final Map<String, UnifiedFeatureSpec> _specs = {
    for (final s in defaultSpecs) s.featureKey: s,
  };
  final List<FeatureValueState> _values = [];
  final List<FeatureAuditRecord> _auditLog = [];
  final List<FeaturePermissionGrant> _grants = [];
  final List<FeaturePermissionRequest> _requests = [];
  final List<PermissionTemplateDef> _templates = List.of(defaultTemplates);
  final List<FeatureEventTimerRecord> _timers = [];
  final List<String> _notifications = [];
  final Map<String, bool> _rankingPrivacyOptIn = {};
  final Map<String, FeatureRankingVisibility> _featureRankingVisibility = {};
  final Map<String, bool> _kingdomFeatureFlags = {};
  final Map<String, int> _featureErrorCounts = {};
  int _seqCounter = 1;

  List<UnifiedFeatureSpec> get specs => List.unmodifiable(_specs.values);
  List<UnifiedFeatureSpec> get registeredSpecs => List.unmodifiable(_specs.values);
  List<FeaturePermissionGrant> get grants => List.unmodifiable(_grants);
  List<FeaturePermissionRequest> get requests => List.unmodifiable(_requests);
  List<PermissionTemplateDef> get templates => List.unmodifiable(_templates);
  List<String> get notifications => List.unmodifiable(_notifications);

  /// تسجيل ميزة جديدة في السجل المركزي مع رفض التكرار
  void registerFeature(UnifiedFeatureSpec spec) {
    if (_specs.containsKey(spec.featureKey)) {
      throw ArgumentError('الميزة (${spec.featureKey}) مسجلة مسبقاً في Feature Registry.');
    }
    _specs[spec.featureKey] = spec;
    notifyListeners();
  }

  /// تفعيل/تعطيل ميزة على مستوى المملكة (من صلاحيات الأونر دون كشف بيانات اللاعبين)
  Future<void> setKingdomFeatureEnabled({
    required int kingdomNumber,
    required String featureKey,
    required bool enabled,
  }) async {
    _kingdomFeatureFlags['$kingdomNumber::$featureKey'] = enabled;
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      try {
        await SupabaseService.client!.rpc(
          'set_kingdom_feature_enabled',
          params: {
            'p_kingdom_number': kingdomNumber,
            'p_feature_key': featureKey,
            'p_is_enabled': enabled,
          },
        );
      } catch (_) {}
    }
    notifyListeners();
  }

  /// مزامنة بيانات السجل والقيم والصلاحيات من Supabase (مع الحفاظ على الكاش عند الانقطاع)
  Future<void> hydrateFromCloud({
    required int kingdomNumber,
    String? kingdomId,
  }) async {
    if (!SupabaseConfig.isConfigured || SupabaseService.client == null) return;
    final client = SupabaseService.client!;
    final resolvedKdId = kingdomId ?? ActiveKingdomService.instance.activeKingdomId;
    try {
      // 1. أعلام تفعيل الميزات على مستوى المملكة
      final flagsRows = await client
          .from('kingdom_feature_flags')
          .select('kingdom_number, feature_key, is_enabled')
          .eq('kingdom_number', kingdomNumber);
      for (final row in List<Map<String, dynamic>>.from(flagsRows)) {
        final key = '${row['kingdom_number']}::${row['feature_key']}';
        _kingdomFeatureFlags[key] = row['is_enabled'] == true;
      }

      if (resolvedKdId != null && resolvedKdId.isNotEmpty) {
        // 2. القيم الحالية للميزات
        final valRows = await client
            .from('player_feature_values')
            .select()
            .eq('kingdom_id', resolvedKdId)
            .limit(500);
        for (final r in List<Map<String, dynamic>>.from(valRows)) {
          final ownerId = r['owner_user_id']?.toString() ?? '';
          final fKey = r['feature_key']?.toString() ?? '';
          final scope = r['scope_key']?.toString() ?? 'all';
          if (ownerId.isEmpty || fKey.isEmpty) continue;
          final idx = _values.indexWhere(
            (v) =>
                v.ownerUserId == ownerId &&
                v.kingdomNumber == kingdomNumber &&
                v.featureKey == fKey &&
                v.scopeKey == scope,
          );
          final state = FeatureValueState(
            ownerUserId: ownerId,
            ownerName: ownerId,
            kingdomNumber: kingdomNumber,
            featureKey: fKey,
            scopeKey: scope,
            rawInputValue: (r['raw_input_value'] as num?)?.toDouble() ?? 0,
            appliedMultiplier: (r['applied_multiplier'] as num?)?.toDouble() ?? 1.0,
            canonicalValue: (r['canonical_value'] as num?)?.toDouble() ?? 0,
            canonicalUnit: r['canonical_unit']?.toString() ?? '',
            lastActorUserId: r['last_actor_user_id']?.toString() ?? ownerId,
            lastActorName: r['last_actor_user_id']?.toString() ?? ownerId,
            updatedAtUtc:
                DateTime.tryParse(r['updated_at']?.toString() ?? '')?.toUtc() ??
                    DateTime.now().toUtc(),
          );
          if (idx >= 0) {
            _values[idx] = state;
          } else {
            _values.add(state);
          }
        }

        // 3. سجل التطورات التاريخي (Append-Only)
        final auditRows = await client
            .from('feature_audit_log')
            .select()
            .eq('kingdom_id', resolvedKdId)
            .order('recorded_at_utc', ascending: false)
            .limit(500);
        for (final r in List<Map<String, dynamic>>.from(auditRows)) {
          final id = r['id']?.toString() ?? '';
          if (id.isEmpty || _auditLog.any((a) => a.id == id)) continue;
          _auditLog.add(
            FeatureAuditRecord(
              id: id,
              entrySeq: (r['entry_seq'] as num?)?.toInt() ?? _seqCounter++,
              ownerUserId: r['owner_user_id']?.toString() ?? '',
              ownerName: r['owner_user_id']?.toString() ?? '',
              actorUserId: r['actor_user_id']?.toString() ?? '',
              actorName: r['actor_user_id']?.toString() ?? '',
              kingdomNumber: kingdomNumber,
              featureKey: r['feature_key']?.toString() ?? '',
              scopeKey: r['scope_key']?.toString() ?? 'all',
              previousValue: (r['previous_value'] as num?)?.toDouble(),
              newValue: (r['new_value'] as num?)?.toDouble() ?? 0,
              rawInputValue: (r['raw_input_value'] as num?)?.toDouble() ?? 0,
              appliedMultiplier: (r['applied_multiplier'] as num?)?.toDouble() ?? 1.0,
              canonicalUnit: r['canonical_unit']?.toString() ?? '',
              changeType: r['change_type']?.toString() ?? 'manual_update',
              recordedAtUtc:
                  DateTime.tryParse(r['recorded_at_utc']?.toString() ?? '')?.toUtc() ??
                      DateTime.now().toUtc(),
            ),
          );
        }

        // 4. قواعد الصلاحيات الهرمية
        final ruleRows = await client
            .from('feature_hierarchical_rules')
            .select()
            .eq('kingdom_id', resolvedKdId)
            .limit(500);
        for (final r in List<Map<String, dynamic>>.from(ruleRows)) {
          final id = r['id']?.toString() ?? '';
          if (id.isEmpty || _grants.any((g) => g.id == id)) continue;
          _grants.add(
            FeaturePermissionGrant(
              id: id,
              ownerUserId: r['owner_user_id']?.toString() ?? '',
              ownerName: r['owner_user_id']?.toString() ?? '',
              granteeUserId: r['grantee_user_id']?.toString() ?? '',
              granteeName: r['grantee_user_id']?.toString() ?? '',
              kingdomNumber: kingdomNumber,
              featureKey: r['feature_key']?.toString() ?? '',
              scopeKey: r['scope_key']?.toString() ?? 'all',
              explicitDeny: r['explicit_deny'] == true,
              canView: r['can_view'] == true,
              canEditOthers: r['can_edit'] == true,
              grantedAtUtc:
                  DateTime.tryParse(r['created_at']?.toString() ?? '')?.toUtc() ??
                      DateTime.now().toUtc(),
              expiresAtUtc: DateTime.tryParse(r['expires_at']?.toString() ?? '')?.toUtc(),
              revokedAtUtc: DateTime.tryParse(r['revoked_at']?.toString() ?? '')?.toUtc(),
            ),
          );
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  /// جلب مؤشرات استخدام الأونر من Supabase RPC مع دمجها بالميزات المسجلة
  Future<List<OwnerFeatureUsageMetric>> fetchOwnerUsageMetricsFromCloud() async {
    if (!SupabaseConfig.isConfigured || SupabaseService.client == null) {
      return getOwnerFeatureUsageMetrics();
    }
    try {
      final res = await SupabaseService.client!.rpc('get_owner_feature_usage_metrics');
      final rows = List<Map<String, dynamic>>.from(res as List);
      final byKey = {for (final r in rows) r['feature_key']?.toString() ?? '': r};
      return _specs.values.map((spec) {
        final r = byKey[spec.featureKey];
        return OwnerFeatureUsageMetric(
          featureKey: spec.featureKey,
          displayName: spec.displayName,
          status: spec.status,
          activePlayersCount: (r?['active_players_count'] as num?)?.toInt() ?? 0,
          totalEntriesCount: (r?['total_entries_count'] as num?)?.toInt() ?? 0,
          activeKingdomsCount: (r?['active_kingdoms_count'] as num?)?.toInt() ?? 0,
          errorCount: _featureErrorCounts[spec.featureKey] ?? 0,
        );
      }).toList();
    } catch (_) {
      return getOwnerFeatureUsageMetrics();
    }
  }

  /// جلب الترتيب ثلاثي الحالات من Supabase RPC مباشرة (مع احترام RLS)
  Future<List<FeatureRankingEntry>> fetchLeaderboardFromCloud({
    required String viewerUserId,
    required AppRole viewerRole,
    required int kingdomNumber,
    required String featureKey,
    String? kingdomId,
  }) async {
    final resolvedKdId = kingdomId ?? ActiveKingdomService.instance.activeKingdomId;
    if (!SupabaseConfig.isConfigured ||
        SupabaseService.client == null ||
        resolvedKdId == null ||
        resolvedKdId.isEmpty) {
      return getRanking(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        kingdomNumber: kingdomNumber,
        featureKey: featureKey,
      );
    }
    try {
      final res = await SupabaseService.client!.rpc(
        'get_feature_leaderboard_scoped',
        params: {
          'p_kingdom_id': resolvedKdId,
          'p_feature_key': featureKey,
        },
      );
      final rows = List<Map<String, dynamic>>.from(res as List);
      return rows.map((r) {
        final val = (r['display_value'] as num?)?.toDouble();
        return FeatureRankingEntry(
          ownerUserId: r['owner_user_id']?.toString() ?? '',
          ownerName: r['owner_name']?.toString() ?? 'لاعب',
          currentValue: val,
          periodDelta: null,
          rank: (r['rank_position'] as num?)?.toInt() ?? 0,
          isHiddenByPrivacy: val == null,
        );
      }).toList();
    } catch (_) {
      return getRanking(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        kingdomNumber: kingdomNumber,
        featureKey: featureKey,
      );
    }
  }

  /// جلب نظرة المنسق من Supabase RPC مع الحالات الخمس الصريحة
  Future<List<CoordinatorPlayerFeatureStatus>> fetchCoordinatorOverviewFromCloud({
    required String coordinatorUserId,
    required AppRole coordinatorRole,
    required int kingdomNumber,
    required String featureKey,
    List<({String userId, String name})> fallbackPlayers = const [],
    String? kingdomId,
  }) async {
    final resolvedKdId = kingdomId ?? ActiveKingdomService.instance.activeKingdomId;
    if (!SupabaseConfig.isConfigured ||
        SupabaseService.client == null ||
        resolvedKdId == null ||
        resolvedKdId.isEmpty) {
      return getCoordinatorOverviewForFeature(
        coordinatorUserId: coordinatorUserId,
        coordinatorRole: coordinatorRole,
        kingdomNumber: kingdomNumber,
        featureKey: featureKey,
        kingdomPlayers: fallbackPlayers,
      );
    }
    try {
      final res = await SupabaseService.client!.rpc(
        'get_coordinator_feature_overview',
        params: {
          'p_kingdom_id': resolvedKdId,
          'p_feature_key': featureKey,
        },
      );
      final rows = List<Map<String, dynamic>>.from(res as List);
      return rows.map((r) {
        final st = switch (r['access_state']?.toString()) {
          'allowed' => CoordinatorAccessState.allowed,
          'not_entered' => CoordinatorAccessState.notEntered,
          'explicit_deny' => CoordinatorAccessState.explicitDeny,
          'expired' => CoordinatorAccessState.expired,
          _ => CoordinatorAccessState.notAllowed,
        };
        return CoordinatorPlayerFeatureStatus(
          playerUserId: r['player_user_id']?.toString() ?? '',
          playerName: r['player_name']?.toString() ?? 'لاعب',
          state: st,
          canonicalValue: (r['canonical_value'] as num?)?.toDouble(),
          canonicalUnit: r['canonical_unit']?.toString(),
          updatedAtUtc: DateTime.tryParse(r['updated_at']?.toString() ?? '')?.toUtc(),
        );
      }).toList();
    } catch (_) {
      return getCoordinatorOverviewForFeature(
        coordinatorUserId: coordinatorUserId,
        coordinatorRole: coordinatorRole,
        kingdomNumber: kingdomNumber,
        featureKey: featureKey,
        kingdomPlayers: fallbackPlayers,
      );
    }
  }

  /// مقارنة لاعبين عبر Supabase RPC مع فرض الصلاحيات في الخادم ومنع التسريب
  Future<PlayerFeatureComparisonResult> comparePlayersFromCloud({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String leftUserId,
    required String leftUserName,
    required String rightUserId,
    required String rightUserName,
    required String featureKey,
    String? kingdomId,
  }) async {
    final resolvedKdId = kingdomId ?? ActiveKingdomService.instance.activeKingdomId;
    if (!SupabaseConfig.isConfigured ||
        SupabaseService.client == null ||
        resolvedKdId == null ||
        resolvedKdId.isEmpty) {
      return comparePlayersForFeature(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        leftUserId: leftUserId,
        leftUserName: leftUserName,
        leftKingdomNumber: viewerKingdomNumber,
        rightUserId: rightUserId,
        rightUserName: rightUserName,
        rightKingdomNumber: viewerKingdomNumber,
        featureKey: featureKey,
      );
    }
    try {
      final res = await SupabaseService.client!.rpc(
        'get_feature_comparison_scoped',
        params: {
          'p_kingdom_id': resolvedKdId,
          'p_feature_key': featureKey,
          'p_left_user_id': leftUserId,
          'p_right_user_id': rightUserId,
        },
      );
      final rows = List<Map<String, dynamic>>.from(res as List);
      PlayerComparisonSide toSide(String uid, String name) {
        final row = rows.firstWhere(
          (r) => r['target_user_id']?.toString() == uid,
          orElse: () => {'access_state': 'blocked'},
        );
        final st = row['access_state']?.toString() ?? 'blocked';
        return PlayerComparisonSide(
          userId: uid,
          userName: name,
          accessAllowed: st != 'blocked',
          status: st,
          currentValue: (row['canonical_value'] as num?)?.toDouble(),
        );
      }

      return PlayerFeatureComparisonResult(
        featureKey: featureKey,
        left: toSide(leftUserId, leftUserName),
        right: toSide(rightUserId, rightUserName),
      );
    } catch (_) {
      return comparePlayersForFeature(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        leftUserId: leftUserId,
        leftUserName: leftUserName,
        leftKingdomNumber: viewerKingdomNumber,
        rightUserId: rightUserId,
        rightUserName: rightUserName,
        rightKingdomNumber: viewerKingdomNumber,
        featureKey: featureKey,
      );
    }
  }

  bool isFeatureEnabledForKingdom({
    required int kingdomNumber,
    required String featureKey,
  }) {
    final spec = _specs[featureKey];
    if (spec == null || !spec.isGloballyEnabled || spec.status == FeatureLifecycleStatus.disabled) {
      return false;
    }
    return _kingdomFeatureFlags['$kingdomNumber::$featureKey'] ?? true;
  }

  void recordFeatureError(String featureKey) {
    _featureErrorCounts[featureKey] = (_featureErrorCounts[featureKey] ?? 0) + 1;
    notifyListeners();
  }

  /// مؤشرات استخدام الميزات للأونر (إحصائيات مجمّعة فقط دون أي بيانات خاصة للاعبين)
  List<OwnerFeatureUsageMetric> getOwnerFeatureUsageMetrics() {
    return _specs.values.map((spec) {
      final featureValues = _values.where((v) => v.featureKey == spec.featureKey);
      final featureHistory = _auditLog.where((a) => a.featureKey == spec.featureKey);
      final kingdoms = {
        ...featureValues.map((v) => v.kingdomNumber),
        ...featureHistory.map((a) => a.kingdomNumber),
      };
      return OwnerFeatureUsageMetric(
        featureKey: spec.featureKey,
        displayName: spec.displayName,
        status: spec.status,
        activePlayersCount: featureValues.map((v) => v.ownerUserId).toSet().length,
        totalEntriesCount: featureHistory.length,
        activeKingdomsCount: kingdoms.length,
        errorCount: _featureErrorCounts[spec.featureKey] ?? 0,
      );
    }).toList();
  }

  UnifiedFeatureSpec? getSpec(String featureKey) => _specs[featureKey];

  List<UnifiedFeatureSpec> get allSpecs => _specs.values.toList();

  void registerDynamicSpec(UnifiedFeatureSpec spec) {
    _specs[spec.featureKey] = spec;
    notifyListeners();
  }

  List<UnifiedFeatureSpec> tableColumnFeaturesForWar(String warType) => _specs
      .values
      .where((s) => s.supportsTableColumnForWar(warType))
      .toList();

  void clearForTesting() {
    _specs
      ..clear()
      ..addEntries(defaultSpecs.map((s) => MapEntry(s.featureKey, s)));
    _values.clear();
    _auditLog.clear();
    _grants.clear();
    _requests.clear();
    _templates
      ..clear()
      ..addAll(defaultTemplates);
    _timers.clear();
    _notifications.clear();
    _rankingPrivacyOptIn.clear();
    _featureRankingVisibility.clear();
    _kingdomFeatureFlags.clear();
    _featureErrorCounts.clear();
    _seqCounter = 1;
  }

  void setRankingOptIn(String userId, bool optIn) {
    _rankingPrivacyOptIn[userId] = optIn;
  }

  bool isRankingOptIn(String userId) => _rankingPrivacyOptIn[userId] ?? true;

  Future<void> setRankingVisibility({
    required String userId,
    required int kingdomNumber,
    required String featureKey,
    required FeatureRankingVisibility visibility,
  }) async {
    _featureRankingVisibility['$userId:$kingdomNumber:$featureKey'] = visibility;
    notifyListeners();
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final kid = ActiveKingdomService.instance.activeKingdomId;
      if (kid != null && kid.isNotEmpty) {
        final dbVis = switch (visibility) {
          FeatureRankingVisibility.rankAndValue => 'rank_and_value',
          FeatureRankingVisibility.rankOnly => 'rank_only',
          FeatureRankingVisibility.hidden => 'hidden',
        };
        try {
          await SupabaseService.client!.from('player_feature_privacy').upsert({
            'user_id': userId,
            'kingdom_id': kid,
            'feature_key': featureKey,
            'ranking_visibility': dbVis,
            'updated_at_utc': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'user_id,kingdom_id,feature_key');
        } catch (_) {}
      }
    }
  }

  FeatureRankingVisibility getRankingVisibility({
    required String userId,
    required int kingdomNumber,
    required String featureKey,
  }) {
    final explicit =
        _featureRankingVisibility['$userId:$kingdomNumber:$featureKey'];
    if (explicit != null) return explicit;
    return isRankingOptIn(userId)
        ? FeatureRankingVisibility.rankAndValue
        : FeatureRankingVisibility.hidden;
  }

  /// فحص الصلاحية الحتمي:
  /// 1. Explicit Deny -> منع فوري
  /// 2. قاعدة عزل المالك -> المالك لا يقرأ ولا يعدّل بيانات لاعب آخر
  /// 3. المالك الفعلي للبيانات -> مسموح
  /// 4. صلاحية مفوضة نشطة وغير ملغاة وغير منتهية وفي نفس المملكة
  /// 5. Default Deny
  ({bool canView, bool canEdit}) resolveAccess({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String ownerUserId,
    required int ownerKingdomNumber,
    required String featureKey,
    String scopeKey = 'all',
    DateTime? nowUtc,
  }) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    if (viewerUserId.isEmpty) {
      return (canView: false, canEdit: false);
    }
    if (viewerRole == AppRole.owner && viewerUserId != ownerUserId) {
      // قاعدة عزل المالك الصارمة (Section 18.4)
      return (canView: false, canEdit: false);
    }
    if (viewerUserId == ownerUserId) {
      return (canView: true, canEdit: true);
    }
    if (viewerKingdomNumber != ownerKingdomNumber) {
      // عزل الممالك الصارم
      return (canView: false, canEdit: false);
    }

    final directGrants = _grants.where(
      (g) =>
          g.ownerUserId == ownerUserId &&
          g.granteeUserId == viewerUserId &&
          g.kingdomNumber == ownerKingdomNumber &&
          g.featureKey == featureKey &&
          (g.scopeKey == 'all' || g.scopeKey == scopeKey),
    ).toList();

    if (directGrants.any(
      (g) =>
          g.explicitDeny &&
          g.revokedAtUtc == null &&
          (g.expiresAtUtc == null || g.expiresAtUtc!.isAfter(now)),
    )) {
      return (canView: false, canEdit: false);
    }

    var canView = false;
    var canEdit = false;
    for (final g in directGrants) {
      if (!g.isActiveAt(now)) continue;
      if (g.canView) canView = true;
      if (g.canEditOthers) {
        canView = true;
        canEdit = true;
      }
    }
    if (canView || canEdit) {
      return (canView: canView, canEdit: canEdit);
    }

    // وراثة الصلاحية من الميزة الأم (إن وُجدت ولم يكن هناك منع صريح على الفرعية)
    final parentKey = _specs[featureKey]?.parentFeatureId;
    if (parentKey != null && parentKey.isNotEmpty) {
      return resolveAccess(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        ownerUserId: ownerUserId,
        ownerKingdomNumber: ownerKingdomNumber,
        featureKey: parentKey,
        scopeKey: scopeKey,
        nowUtc: now,
      );
    }
    return (canView: false, canEdit: false);
  }

  /// قائمة اللاعبين المتاحين للتبديل داخل ميزة محددة فقط (مع احترام Explicit Deny)
  List<({String userId, String name, bool canEdit})> accessibleOwnersForFeature({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String featureKey,
    String scopeKey = 'all',
    DateTime? nowUtc,
  }) {
    if (viewerRole == AppRole.owner) return const [];
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final candidateNames = <String, String>{};

    for (final g in _grants) {
      if (g.granteeUserId != viewerUserId) continue;
      if (g.kingdomNumber != viewerKingdomNumber) continue;
      if (g.featureKey != featureKey) continue;
      candidateNames[g.ownerUserId] = g.ownerName;
    }

    final result = <({String userId, String name, bool canEdit})>[];
    for (final entry in candidateNames.entries) {
      final resolved = resolveAccess(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        ownerUserId: entry.key,
        ownerKingdomNumber: viewerKingdomNumber,
        featureKey: featureKey,
        scopeKey: scopeKey,
        nowUtc: now,
      );
      if (resolved.canView) {
        result.add((
          userId: entry.key,
          name: entry.value,
          canEdit: resolved.canEdit,
        ));
      }
    }
    return result;
  }

  FeatureValueState? getCurrentValue({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String ownerUserId,
    required int ownerKingdomNumber,
    required String featureKey,
    String scopeKey = 'all',
    FeatureContextType contextType = FeatureContextType.general,
    String? warId,
  }) {
    final access = resolveAccess(
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      viewerKingdomNumber: viewerKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
    );
    if (!access.canView) {
      throw UnauthorizedOperationException(
        operation: 'view_feature:$featureKey',
        role: viewerRole,
        message: 'غير مصرح لك بعرض ميزة $featureKey لهذا اللاعب.',
      );
    }

    for (final v in _values) {
      if (v.ownerUserId == ownerUserId &&
          v.kingdomNumber == ownerKingdomNumber &&
          v.featureKey == featureKey &&
          v.scopeKey == scopeKey &&
          v.contextType == contextType &&
          v.warId == warId) {
        return v;
      }
    }
    return null;
  }

  /// حفظ/تحديث قيمة ميزة مع التحقق من الصلاحيات وفصل سياق الحرب عن العام
  Future<FeatureValueState> upsertFeatureValue({
    required String actorUserId,
    required String actorName,
    required AppRole actorRole,
    required int actorKingdomNumber,
    required String ownerUserId,
    required String ownerName,
    required int ownerKingdomNumber,
    required String featureKey,
    String scopeKey = 'all',
    required double rawInputValue,
    double appliedMultiplier = 1.0,
    String changeType = 'manual_update',
    FeatureContextType contextType = FeatureContextType.general,
    String? warId,
    DateTime? recordedAtUtc,
  }) async {
    final spec = _specs[featureKey];
    if (spec == null || !spec.isGloballyEnabled) {
      throw ArgumentError('الميزة $featureKey غير معرفة أو غير مفعلة.');
    }

    final access = resolveAccess(
      viewerUserId: actorUserId,
      viewerRole: actorRole,
      viewerKingdomNumber: actorKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
    );
    if (!access.canEdit) {
      throw UnauthorizedOperationException(
        operation: 'edit_feature:$featureKey',
        role: actorRole,
        message: 'ليس لديك صلاحية تعديل ميزة ${spec.displayName} لهذا اللاعب.',
      );
    }

    final canonical = rawInputValue * appliedMultiplier;
    if (spec.minValue != null && canonical < spec.minValue!) {
      throw ArgumentError('القيمة أقل من الحد الأدنى المسموح (${spec.minValue}).');
    }
    if (spec.maxValue != null && canonical > spec.maxValue!) {
      throw ArgumentError('القيمة تتجاوز الحد الأقصى المسموح (${spec.maxValue}).');
    }

    final now = (recordedAtUtc ?? DateTime.now()).toUtc();
    final idx = _values.indexWhere(
      (v) =>
          v.ownerUserId == ownerUserId &&
          v.kingdomNumber == ownerKingdomNumber &&
          v.featureKey == featureKey &&
          v.scopeKey == scopeKey &&
          v.contextType == contextType &&
          v.warId == warId,
    );
    final prevValue = idx >= 0 ? _values[idx].canonicalValue : null;

    final nextState = FeatureValueState(
      ownerUserId: ownerUserId,
      ownerName: ownerName,
      kingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
      rawInputValue: rawInputValue,
      appliedMultiplier: appliedMultiplier,
      canonicalValue: canonical,
      canonicalUnit: spec.canonicalUnit,
      lastActorUserId: actorUserId,
      lastActorName: actorName,
      contextType: contextType,
      warId: warId,
      updatedAtUtc: now,
    );

    if (idx >= 0) {
      _values[idx] = nextState;
    } else {
      _values.add(nextState);
    }

    _auditLog.insert(
      0,
      FeatureAuditRecord(
        id: 'fa_${_seqCounter}_${now.microsecondsSinceEpoch}',
        entrySeq: _seqCounter++,
        ownerUserId: ownerUserId,
        ownerName: ownerName,
        actorUserId: actorUserId,
        actorName: actorName,
        kingdomNumber: ownerKingdomNumber,
        featureKey: featureKey,
        scopeKey: scopeKey,
        previousValue: prevValue,
        newValue: canonical,
        rawInputValue: rawInputValue,
        appliedMultiplier: appliedMultiplier,
        canonicalUnit: spec.canonicalUnit,
        changeType: changeType,
        contextType: contextType,
        warId: warId,
        recordedAtUtc: now,
      ),
    );

    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final activeKingdomId = ActiveKingdomService.instance.activeKingdomId;
      if (activeKingdomId != null && activeKingdomId.isNotEmpty) {
        try {
          await SupabaseService.client!.rpc(
            'upsert_feature_value',
            params: {
              'p_owner_user_id': ownerUserId,
              'p_kingdom_id': activeKingdomId,
              'p_feature_key': featureKey,
              'p_scope_key': scopeKey,
              'p_raw_input_value': rawInputValue,
              'p_applied_multiplier': appliedMultiplier,
              'p_change_type': changeType,
              'p_context_type': contextType.name,
              'p_war_id': warId,
            },
          );
        } catch (_) {}
      }
    }

    notifyListeners();
    return nextState;
  }

  List<FeatureAuditRecord> getHistory({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String ownerUserId,
    required int ownerKingdomNumber,
    required String featureKey,
    FeatureContextType? contextType,
    DateTime? fromUtc,
    DateTime? toUtc,
  }) {
    final access = resolveAccess(
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      viewerKingdomNumber: viewerKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
    );
    if (!access.canView) {
      throw UnauthorizedOperationException(
        operation: 'view_feature_history:$featureKey',
        role: viewerRole,
        message: 'غير مصرح لك بعرض سجل هذه الميزة.',
      );
    }

    return _auditLog.where((r) {
      if (r.ownerUserId != ownerUserId) return false;
      if (r.kingdomNumber != ownerKingdomNumber) return false;
      if (r.featureKey != featureKey) return false;
      if (contextType != null && r.contextType != contextType) return false;
      if (fromUtc != null && r.recordedAtUtc.isBefore(fromUtc)) return false;
      if (toUtc != null && r.recordedAtUtc.isAfter(toUtc)) return false;
      return true;
    }).toList();
  }

  /// الترتيب التنافسي مع احترام الخصوصية والصلاحيات (لا يكشف أرقام غير مصرح بها)
  List<FeatureRankingEntry> getRanking({
    required String viewerUserId,
    required AppRole viewerRole,
    required int kingdomNumber,
    required String featureKey,
    bool byDelta = false,
    DateTime? periodStartUtc,
  }) {
    if (viewerRole == AppRole.owner) return const [];

    final generalValues = _values.where(
      (v) =>
          v.kingdomNumber == kingdomNumber &&
          v.featureKey == featureKey &&
          v.contextType == FeatureContextType.general,
    );

    final rawRows = <({String id, String name, double metric, bool visible})>[];
    for (final v in generalValues) {
      final access = resolveAccess(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: kingdomNumber,
        ownerUserId: v.ownerUserId,
        ownerKingdomNumber: v.kingdomNumber,
        featureKey: featureKey,
      );
      final vis = getRankingVisibility(
        userId: v.ownerUserId,
        kingdomNumber: kingdomNumber,
        featureKey: featureKey,
      );

      // الحالة 3: يمنع الظهور في الترتيب -> يستبعد حتى لو لم يُعطَ سماحاً
      if (vis == FeatureRankingVisibility.hidden &&
          v.ownerUserId != viewerUserId) {
        continue;
      }

      // الحالة 2: يسمح بظهور ترتيبه فقط -> يظهر اسمه ومركزه دون القيمة الفعلية
      // الحالة 1: يسمح بالترتيب والقيمة -> تظهر القيمة إذا كان هو المالك أو لديه حق المشاهدة
      final canShowNumbers =
          v.ownerUserId == viewerUserId ||
          (vis == FeatureRankingVisibility.rankAndValue && access.canView);

      double metric = v.canonicalValue;
      if (byDelta) {
        final hist = _auditLog
            .where(
              (a) =>
                  a.ownerUserId == v.ownerUserId &&
                  a.featureKey == featureKey &&
                  a.contextType == FeatureContextType.general &&
                  (periodStartUtc == null ||
                      !a.recordedAtUtc.isBefore(periodStartUtc)),
            )
            .toList();
        metric = hist.fold<double>(0.0, (sum, e) => sum + e.delta);
      }

      rawRows.add((
        id: v.ownerUserId,
        name: v.ownerName,
        metric: metric,
        visible: canShowNumbers,
      ));
    }

    rawRows.sort((a, b) => b.metric.compareTo(a.metric));
    return List.generate(rawRows.length, (i) {
      final row = rawRows[i];
      return FeatureRankingEntry(
        ownerUserId: row.id,
        ownerName: row.name,
        currentValue: row.visible ? (byDelta ? null : row.metric) : null,
        periodDelta: row.visible && byDelta ? row.metric : null,
        rank: i + 1,
        isHiddenByPrivacy: !row.visible,
      );
    });
  }

  /// حساب إحصائيات الميزة لفترة زمنية مع التفريق بين الزيادة المؤكدة/النقص/الاستهلاك الموثق/الفرق الصافي
  FeatureStatisticsSummary computeFeatureStatistics({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String ownerUserId,
    required int ownerKingdomNumber,
    required String featureKey,
    FeatureStatsPeriod period = FeatureStatsPeriod.lastMonth,
    DateTime? customFromUtc,
    DateTime? customToUtc,
    DateTime? nowUtc,
  }) {
    final access = resolveAccess(
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      viewerKingdomNumber: viewerKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
    );
    if (!access.canView) {
      throw UnauthorizedOperationException(
        operation: 'view_feature_stats:$featureKey',
        role: viewerRole,
        message: 'غير مصرح لك بعرض إحصائيات هذه الميزة.',
      );
    }

    final now = (nowUtc ?? DateTime.now()).toUtc();
    DateTime? fromUtc;
    DateTime? toUtc = now;
    switch (period) {
      case FeatureStatsPeriod.lastWeek:
        fromUtc = now.subtract(const Duration(days: 7));
      case FeatureStatsPeriod.lastMonth:
        fromUtc = now.subtract(const Duration(days: 30));
      case FeatureStatsPeriod.last3Months:
        fromUtc = now.subtract(const Duration(days: 90));
      case FeatureStatsPeriod.last6Months:
        fromUtc = now.subtract(const Duration(days: 180));
      case FeatureStatsPeriod.sinceFirst:
        fromUtc = null;
      case FeatureStatsPeriod.custom:
        fromUtc = customFromUtc?.toUtc();
        toUtc = customToUtc?.toUtc() ?? now;
    }

    final allHistory = getHistory(
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      viewerKingdomNumber: viewerKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
      contextType: FeatureContextType.general,
    );

    final periodRecords = allHistory
        .where(
          (r) =>
              (fromUtc == null || !r.recordedAtUtc.isBefore(fromUtc)) &&
              !r.recordedAtUtc.isAfter(toUtc!),
        )
        .toList()
      ..sort((a, b) => a.recordedAtUtc.compareTo(b.recordedAtUtc));

    final currentValState = getCurrentValue(
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      viewerKingdomNumber: viewerKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
    );

    final latest = allHistory.isNotEmpty ? allHistory.first : null;
    final prev = allHistory.length >= 2 ? allHistory[1] : null;
    final currentVal = currentValState?.canonicalValue ?? latest?.newValue;
    final previousVal = latest?.previousValue ?? prev?.newValue;
    final lastDelta =
        (currentVal != null && previousVal != null)
            ? (currentVal - previousVal)
            : null;

    double confInc = 0;
    double confDec = 0;
    double docConsump = 0;
    bool hasDocConsumpEvent = false;
    for (final rec in periodRecords) {
      if (rec.previousValue == null) continue;
      final d = rec.delta;
      if (rec.changeType == 'documented_consumption' ||
          rec.changeType == 'consumption') {
        hasDocConsumpEvent = true;
        if (d < 0) docConsump += d.abs();
      } else if (d > 0) {
        confInc += d;
      } else if (d < 0) {
        confDec += d.abs();
      }
    }

    final periodStartVal =
        periodRecords.isNotEmpty ? (periodRecords.first.previousValue ?? periodRecords.first.newValue) : null;
    final periodEndVal =
        periodRecords.isNotEmpty ? periodRecords.last.newValue : null;
    final netChange =
        (periodStartVal != null && periodEndVal != null)
            ? (periodEndVal - periodStartVal)
            : null;

    return FeatureStatisticsSummary(
      currentValue: currentVal,
      previousValue: previousVal,
      lastDelta: lastDelta,
      previousRecordedAtUtc: prev?.recordedAtUtc,
      currentRecordedAtUtc: latest?.recordedAtUtc,
      periodStartValue: periodStartVal,
      periodEndValue: periodEndVal,
      confirmedIncrease: confInc,
      confirmedDecrease: confDec,
      documentedConsumption: hasDocConsumpEvent ? docConsump : null,
      netChange: netChange,
      insufficientData: periodRecords.length < 2,
      periodRecords: periodRecords,
    );
  }

  /// قائمة اللاعبين للمنسق في ميزة محددة دون تحويل المنع أو عدم الإدخال إلى صفر
  List<CoordinatorPlayerFeatureStatus> getCoordinatorOverviewForFeature({
    required String coordinatorUserId,
    required AppRole coordinatorRole,
    required int kingdomNumber,
    required String featureKey,
    required List<({String userId, String name})> kingdomPlayers,
    DateTime? nowUtc,
  }) {
    if (coordinatorRole == AppRole.owner) return const [];
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final spec = getSpec(featureKey);

    return kingdomPlayers.map((p) {
      final matching = _grants.where(
        (g) =>
            g.ownerUserId == p.userId &&
            g.granteeUserId == coordinatorUserId &&
            g.kingdomNumber == kingdomNumber &&
            g.featureKey == featureKey,
      );
      if (matching.any(
        (g) =>
            g.explicitDeny &&
            g.revokedAtUtc == null &&
            (g.expiresAtUtc == null || g.expiresAtUtc!.isAfter(now)),
      )) {
        return CoordinatorPlayerFeatureStatus(
          playerUserId: p.userId,
          playerName: p.name,
          state: CoordinatorAccessState.explicitDeny,
        );
      }

      final access = resolveAccess(
        viewerUserId: coordinatorUserId,
        viewerRole: coordinatorRole,
        viewerKingdomNumber: kingdomNumber,
        ownerUserId: p.userId,
        ownerKingdomNumber: kingdomNumber,
        featureKey: featureKey,
        nowUtc: now,
      );

      if (!access.canView) {
        final hadExpired = matching.any(
          (g) =>
              g.revokedAtUtc == null &&
              g.expiresAtUtc != null &&
              !g.expiresAtUtc!.isAfter(now),
        );
        return CoordinatorPlayerFeatureStatus(
          playerUserId: p.userId,
          playerName: p.name,
          state: hadExpired
              ? CoordinatorAccessState.expired
              : CoordinatorAccessState.notAllowed,
        );
      }

      final val = getCurrentValue(
        viewerUserId: coordinatorUserId,
        viewerRole: coordinatorRole,
        viewerKingdomNumber: kingdomNumber,
        ownerUserId: p.userId,
        ownerKingdomNumber: kingdomNumber,
        featureKey: featureKey,
      );

      if (val == null) {
        return CoordinatorPlayerFeatureStatus(
          playerUserId: p.userId,
          playerName: p.name,
          state: CoordinatorAccessState.notEntered,
        );
      }

      return CoordinatorPlayerFeatureStatus(
        playerUserId: p.userId,
        playerName: p.name,
        state: CoordinatorAccessState.allowed,
        canonicalValue: val.canonicalValue,
        canonicalUnit: spec?.canonicalUnit ?? val.canonicalUnit,
        updatedAtUtc: val.updatedAtUtc,
      );
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // إدارة الصلاحيات والطلبات والقوالب
  // ---------------------------------------------------------------------------
  final Set<String> _activeWarIds = {};

  void registerActiveWar(String warId) {
    if (warId.trim().isNotEmpty) {
      _activeWarIds.add(warId.trim());
    }
  }

  Future<void> completeWarAndReleaseConsent(String warId) async {
    final cleanWarId = warId.trim();
    _activeWarIds.remove(cleanWarId);
    final nowUtc = DateTime.now().toUtc();
    bool changed = false;
    for (var i = 0; i < _grants.length; i++) {
      final g = _grants[i];
      if (g.lockedWarId == cleanWarId) {
        _grants[i] = g.copyWith(
          clearLockedWarId: true,
          pendingRevokeAfterWar: false,
          revokedAtUtc: g.pendingRevokeAfterWar ? nowUtc : g.revokedAtUtc,
        );
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<FeaturePermissionGrant> grantAccess({
    required String ownerUserId,
    required String ownerName,
    required String granteeUserId,
    required String granteeName,
    required int kingdomNumber,
    required String featureKey,
    String scopeKey = 'all',
    bool canView = true,
    bool canEditOthers = false,
    bool explicitDeny = false,
    DateTime? expiresAtUtc,
    String sourceType = 'individual',
    String? templateId,
    int? templateVersion,
    String? grantedByName,
    Set<String> allowedOperations = const {},
    String? warId,
  }) async {
    final grant = FeaturePermissionGrant(
      id: 'grant_${DateTime.now().microsecondsSinceEpoch}',
      ownerUserId: ownerUserId,
      ownerName: ownerName,
      granteeUserId: granteeUserId,
      granteeName: granteeName,
      kingdomNumber: kingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
      explicitDeny: explicitDeny,
      canView: canView,
      canEditOthers: canEditOthers,
      grantedAtUtc: DateTime.now().toUtc(),
      expiresAtUtc: expiresAtUtc,
      sourceType: sourceType,
      templateId: templateId,
      templateVersion: templateVersion,
      grantedByName: grantedByName ?? ownerName,
      allowedOperations: allowedOperations,
      lockedWarId: warId,
    );
    _grants.insert(0, grant);
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final kdId = ActiveKingdomService.instance.activeKingdomId;
      if (kdId != null && kdId.isNotEmpty) {
        try {
          await SupabaseService.client!.from('feature_hierarchical_rules').insert({
            'kingdom_id': kdId,
            'owner_user_id': ownerUserId,
            'grantee_user_id': granteeUserId,
            'feature_key': featureKey,
            'scope_key': scopeKey,
            'explicit_deny': explicitDeny,
            'can_view': canView,
            'can_edit': canEditOthers,
            'expires_at': expiresAtUtc?.toIso8601String(),
          });
        } catch (_) {}
      }
    }
    notifyListeners();
    return grant;
  }

  Future<void> revokeGrant({
    required String grantId,
    required String actorUserId,
    String? activeWarId,
  }) async {
    final idx = _grants.indexWhere((g) => g.id == grantId);
    if (idx < 0) return;
    if (_grants[idx].ownerUserId != actorUserId) {
      throw UnauthorizedOperationException(
        operation: 'revoke_grant',
        message: 'صاحب البيانات فقط يحق له إلغاء هذه الصلاحية.',
      );
    }
    final current = _grants[idx];
    final effectiveWarId = current.lockedWarId ?? activeWarId;
    final isWarLocked =
        effectiveWarId != null &&
        effectiveWarId.isNotEmpty &&
        (_activeWarIds.contains(effectiveWarId) ||
            current.lockedWarId != null ||
            current.scopeKey == 'war');
    if (isWarLocked) {
      // قرار #9 / OP-07: الموافقة الممنوحة للحرب تستمر حتى نهاية الحرب
      _grants[idx] = current.copyWith(
        lockedWarId: effectiveWarId,
        pendingRevokeAfterWar: true,
        revokedByUserId: actorUserId,
      );
      notifyListeners();
      return;
    }
    _grants[idx] = current.copyWith(
      revokedAtUtc: DateTime.now().toUtc(),
      revokedByUserId: actorUserId,
    );
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      try {
        await SupabaseService.client!
            .from('feature_hierarchical_rules')
            .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
            .eq('owner_user_id', _grants[idx].ownerUserId)
            .eq('grantee_user_id', _grants[idx].granteeUserId)
            .eq('feature_key', _grants[idx].featureKey)
            .eq('scope_key', _grants[idx].scopeKey);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<FeaturePermissionRequest> sendShareRequest({
    required String requesterUserId,
    required String requesterName,
    required String targetUserId,
    required String targetName,
    required int kingdomNumber,
    required String featureKey,
    String scopeKey = 'all',
    String requestedLevel = 'view',
  }) async {
    if (requesterUserId == targetUserId) {
      throw ArgumentError('لا يمكن إرسال طلب صلاحية لنفسك.');
    }
    final req = FeaturePermissionRequest(
      id: 'req_${DateTime.now().microsecondsSinceEpoch}',
      requesterUserId: requesterUserId,
      requesterName: requesterName,
      targetUserId: targetUserId,
      targetName: targetName,
      kingdomNumber: kingdomNumber,
      featureKey: featureKey,
      scopeKey: scopeKey,
      requestedLevel: requestedLevel,
      createdAtUtc: DateTime.now().toUtc(),
    );
    _requests.insert(0, req);
    _notifications.insert(
      0,
      'طلب صلاحية ($requestedLevel) من $requesterName على ميزة $featureKey',
    );
    notifyListeners();
    return req;
  }

  Future<void> respondToShareRequest({
    required String requestId,
    required String responderUserId,
    required bool approve,
  }) async {
    final idx = _requests.indexWhere((r) => r.id == requestId);
    if (idx < 0) return;
    final req = _requests[idx];
    if (req.targetUserId != responderUserId) {
      throw UnauthorizedOperationException(
        operation: 'respond_share_request',
        message: 'صاحب البيانات المستهدف فقط يمكنه قبول أو رفض الطلب.',
      );
    }
    _requests[idx] = req.copyWith(
      status: approve ? 'approved' : 'rejected',
      respondedAtUtc: DateTime.now().toUtc(),
    );
    if (approve) {
      await grantAccess(
        ownerUserId: req.targetUserId,
        ownerName: req.targetName,
        granteeUserId: req.requesterUserId,
        granteeName: req.requesterName,
        kingdomNumber: req.kingdomNumber,
        featureKey: req.featureKey,
        scopeKey: req.scopeKey,
        canView: true,
        canEditOthers: req.requestedLevel == 'edit',
      );
    }
    notifyListeners();
  }

  Future<void> cancelShareRequest({
    required String requestId,
    required String requesterUserId,
  }) async {
    final idx = _requests.indexWhere((r) => r.id == requestId);
    if (idx < 0) return;
    final req = _requests[idx];
    if (req.requesterUserId != requesterUserId) {
      throw UnauthorizedOperationException(
        operation: 'cancel_share_request',
        message: 'مرسل الطلب فقط يحق له إلغاؤه.',
      );
    }
    _requests[idx] = req.copyWith(
      status: 'cancelled',
      respondedAtUtc: DateTime.now().toUtc(),
    );
    _notifications.insert(0, 'تم إلغاء طلب الصلاحية (${req.featureKey})');
    notifyListeners();
  }

  /// إنشاء قالب صلاحيات مرتبط بـ Feature Registry (يتحقق من قدرات كل ميزة)
  Future<PermissionTemplateDef> createPermissionTemplate({
    required String name,
    required String description,
    required List<PermissionTemplateRule> rules,
    required String actorUserId,
  }) async {
    for (final r in rules) {
      final spec = getSpec(r.featureKey);
      if (spec == null) {
        throw ArgumentError('الميزة (${r.featureKey}) غير مسجلة في Feature Registry.');
      }
      if (r.canEditOthers && !spec.supportedPermissions.contains('can_edit_others')) {
        throw UnauthorizedOperationException(
          operation: 'create_permission_template',
          message: 'الميزة (${spec.displayName}) لا تدعم صلاحية تعديل بيانات الآخرين.',
        );
      }
    }
    final tpl = PermissionTemplateDef(
      id: 'tpl_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      description: description.trim(),
      version: 1,
      createdBy: actorUserId,
      updatedBy: actorUserId,
      rules: List.unmodifiable(rules),
    );
    _templates.insert(0, tpl);
    if (SupabaseConfig.isConfigured && SupabaseService.client != null) {
      final kdId = ActiveKingdomService.instance.activeKingdomId;
      if (kdId != null && kdId.isNotEmpty) {
        try {
          await SupabaseService.client!.from('permission_templates').insert({
            'kingdom_id': kdId,
            'name': tpl.name,
            'description': tpl.description,
            'created_by': actorUserId,
            'rules_json': rules
                .map(
                  (r) => {
                    'feature_key': r.featureKey,
                    'scope_key': r.scopeKey,
                    'can_view': r.canView,
                    'can_edit_others': r.canEditOthers,
                  },
                )
                .toList(),
          });
        } catch (_) {}
      }
    }
    _notifications.insert(0, 'تم إنشاء قالب الصلاحيات (${tpl.name}) بواسطة $actorUserId');
    notifyListeners();
    return tpl;
  }

  /// نسخ قالب وتعديله كنسخة مستقلة دون المساس بالقالب الأصلي أو الصلاحيات الممنوحة سابقاً
  Future<PermissionTemplateDef> copyAndModifyPermissionTemplate({
    required PermissionTemplateDef sourceTemplate,
    required String newName,
    String? newDescription,
    List<PermissionTemplateRule>? modifiedRules,
    required String actorUserId,
  }) async {
    return createPermissionTemplate(
      name: newName,
      description: newDescription ?? sourceTemplate.description,
      rules: modifiedRules ?? sourceTemplate.rules,
      actorUserId: actorUserId,
    );
  }

  Future<void> updatePermissionTemplate({
    required String templateId,
    required String name,
    required String description,
    required List<PermissionTemplateRule> rules,
    required String actorUserId,
  }) async {
    final idx = _templates.indexWhere((t) => t.id == templateId);
    if (idx < 0) {
      throw ArgumentError('القالب غير موجود.');
    }
    for (final r in rules) {
      final spec = getSpec(r.featureKey);
      if (spec == null) {
        throw ArgumentError('الميزة (${r.featureKey}) غير مسجلة في Feature Registry.');
      }
      if (r.canEditOthers && !spec.supportedPermissions.contains('can_edit_others')) {
        throw UnauthorizedOperationException(
          operation: 'update_permission_template',
          message: 'الميزة (${spec.displayName}) لا تدعم صلاحية تعديل بيانات الآخرين.',
        );
      }
    }
    final prev = _templates[idx];
    // رفع رقم الإصدار دون تعديل الصلاحيات الممنوحة سابقاً (تحتفظ برقم الإصدار وقت المنح)
    _templates[idx] = prev.copyWith(
      name: name.trim(),
      description: description.trim(),
      version: prev.version + 1,
      updatedBy: actorUserId,
      rules: List.unmodifiable(rules),
    );
    _notifications.insert(0, 'تم تحديث قالب الصلاحيات ($name) إلى الإصدار ${prev.version + 1} بواسطة $actorUserId');
    notifyListeners();
  }

  Future<void> revokePermissionTemplate({
    required String templateId,
    required String actorUserId,
  }) async {
    final idx = _templates.indexWhere((t) => t.id == templateId);
    if (idx < 0) return;
    final removed = _templates.removeAt(idx);
    _notifications.insert(0, 'تم سحب قالب الصلاحيات (${removed.name}) بواسطة $actorUserId');
    notifyListeners();
  }

  Future<void> applyPermissionTemplate({
    required PermissionTemplateDef template,
    required String ownerUserId,
    required String ownerName,
    required int kingdomNumber,
    required List<({String userId, String name})> targetUsers,
    DateTime? expiresAtUtc,
  }) async {
    for (final user in targetUsers) {
      for (final rule in template.rules) {
        final spec = getSpec(rule.featureKey);
        if (spec == null) continue;
        final allowEdit = rule.canEditOthers &&
            spec.supportedPermissions.contains('can_edit_others');
        await grantAccess(
          ownerUserId: ownerUserId,
          ownerName: ownerName,
          granteeUserId: user.userId,
          granteeName: user.name,
          kingdomNumber: kingdomNumber,
          featureKey: rule.featureKey,
          scopeKey: rule.scopeKey,
          canView: rule.canView,
          canEditOthers: allowEdit,
          expiresAtUtc: expiresAtUtc,
          sourceType: 'template',
          templateId: template.id,
          templateVersion: template.version,
          grantedByName: ownerName,
          allowedOperations: rule.operations,
        );
      }
    }
    _notifications.insert(
      0,
      'تم تطبيق قالب (${template.name}) على ${targetUsers.length} مستخدم',
    );
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // الأحداث والمؤقتات الحية (UTC target_end_utc)
  // ---------------------------------------------------------------------------
  Future<FeatureEventTimerRecord> createEventTimer({
    required String actorUserId,
    required AppRole actorRole,
    required int actorKingdomNumber,
    required String ownerUserId,
    required int ownerKingdomNumber,
    required String featureKey,
    required String title,
    required Duration duration,
    DateTime? startTimeUtc,
    String? warId,
  }) async {
    final access = resolveAccess(
      viewerUserId: actorUserId,
      viewerRole: actorRole,
      viewerKingdomNumber: actorKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
    );
    if (!access.canEdit) {
      throw UnauthorizedOperationException(
        operation: 'create_event_timer:$featureKey',
        role: actorRole,
        message: 'غير مصرح بإنشاء مؤقت لهذا اللاعب.',
      );
    }
    final start = (startTimeUtc ?? DateTime.now()).toUtc();
    final rec = FeatureEventTimerRecord(
      id: 'evt_${DateTime.now().microsecondsSinceEpoch}',
      ownerUserId: ownerUserId,
      createdByUserId: actorUserId,
      updatedByUserId: actorUserId,
      kingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
      warId: warId,
      title: title,
      startTimeUtc: start,
      targetEndUtc: start.add(duration),
    );
    _timers.insert(0, rec);
    notifyListeners();
    return rec;
  }

  List<FeatureEventTimerRecord> getTimers({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String ownerUserId,
    required int ownerKingdomNumber,
    required String featureKey,
  }) {
    final access = resolveAccess(
      viewerUserId: viewerUserId,
      viewerRole: viewerRole,
      viewerKingdomNumber: viewerKingdomNumber,
      ownerUserId: ownerUserId,
      ownerKingdomNumber: ownerKingdomNumber,
      featureKey: featureKey,
    );
    if (!access.canView) {
      throw UnauthorizedOperationException(
        operation: 'view_event_timers:$featureKey',
        role: viewerRole,
        message: 'غير مصرح بعرض مؤقتات هذا اللاعب.',
      );
    }
    return _timers
        .where(
          (t) =>
              t.ownerUserId == ownerUserId &&
              t.kingdomNumber == ownerKingdomNumber &&
              t.featureKey == featureKey,
        )
        .toList();
  }

  final Map<String, List<WarFeatureConfig>> _warFeatureConfigs = {};

  /// إعداد استخدام ميزة مسجلة في الحرب (بداية / أثناء / نهاية / مقارنة)
  void configureWarFeature({
    required String warId,
    required String featureKey,
    required WarFeatureUsageTiming usageTiming,
    bool isEnabled = true,
  }) {
    final list = _warFeatureConfigs.putIfAbsent(warId, () => []);
    list.removeWhere(
      (c) => c.featureKey == featureKey && c.usageTiming == usageTiming,
    );
    if (isEnabled) {
      list.add(
        WarFeatureConfig(
          warId: warId,
          featureKey: featureKey,
          usageTiming: usageTiming,
        ),
      );
    }
    notifyListeners();
  }

  List<WarFeatureConfig> getWarFeatureConfigs(String warId) =>
      List.unmodifiable(_warFeatureConfigs[warId] ?? const []);

  /// مقارنة بداية الحرب مقابل نهاية الحرب لميزة محددة مع التصريح بحالة البيانات
  /// ولا يُسمح بتسمية صافي الفرق "استهلاكاً مؤكداً" بدون سجل استهلاك موثق.
  WarFeatureComparisonResult compareWarFeatureStartVsEnd({
    required String warId,
    required String ownerUserId,
    required int kingdomNumber,
    required String featureKey,
    double? startValueOverride,
    double? endValueOverride,
  }) {
    final warRecords = _auditLog
        .where(
          (r) =>
              r.ownerUserId == ownerUserId &&
              r.kingdomNumber == kingdomNumber &&
              r.featureKey == featureKey &&
              r.warId == warId,
        )
        .toList()
      ..sort((a, b) => a.recordedAtUtc.compareTo(b.recordedAtUtc));

    final startVal = startValueOverride ??
        (warRecords.isNotEmpty ? warRecords.first.newValue : null);
    final endVal = endValueOverride ??
        (warRecords.length >= 2 ? warRecords.last.newValue : null);

    if (startVal == null && endVal == null) {
      return WarFeatureComparisonResult(
        featureKey: featureKey,
        status: 'missing',
        statusLabel: 'غير مدخل',
      );
    }
    if (startVal == null || endVal == null) {
      return WarFeatureComparisonResult(
        featureKey: featureKey,
        startValue: startVal,
        endValue: endVal,
        status: 'partial',
        statusLabel: 'مقارنة جزئية (بيانات غير مكتملة)',
      );
    }
    return WarFeatureComparisonResult(
      featureKey: featureKey,
      startValue: startVal,
      endValue: endVal,
      netDelta: endVal - startVal,
      status: 'confirmed',
      statusLabel: 'صافي التغير بين البداية والنهاية (ليس استهلاكاً مؤكداً)',
    );
  }

  /// مقارنة لاعبين في ميزة واحدة مع فرض الصلاحيات على كل جانب ومنع التسريب
  PlayerFeatureComparisonResult comparePlayersForFeature({
    required String viewerUserId,
    required AppRole viewerRole,
    required int viewerKingdomNumber,
    required String leftUserId,
    required String leftUserName,
    required int leftKingdomNumber,
    required String rightUserId,
    required String rightUserName,
    required int rightKingdomNumber,
    required String featureKey,
    FeatureStatsPeriod period = FeatureStatsPeriod.lastMonth,
    DateTime? customFromUtc,
    DateTime? customToUtc,
    DateTime? nowUtc,
  }) {
    PlayerComparisonSide buildSide(String uid, String name, int kd) {
      final access = resolveAccess(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        ownerUserId: uid,
        ownerKingdomNumber: kd,
        featureKey: featureKey,
        nowUtc: nowUtc,
      );
      if (!access.canView) {
        return PlayerComparisonSide(
          userId: uid,
          userName: name,
          accessAllowed: false,
          status: 'blocked',
        );
      }
      final val = getCurrentValue(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        ownerUserId: uid,
        ownerKingdomNumber: kd,
        featureKey: featureKey,
      );
      final stats = computeFeatureStatistics(
        viewerUserId: viewerUserId,
        viewerRole: viewerRole,
        viewerKingdomNumber: viewerKingdomNumber,
        ownerUserId: uid,
        ownerKingdomNumber: kd,
        featureKey: featureKey,
        period: period,
        customFromUtc: customFromUtc,
        customToUtc: customToUtc,
        nowUtc: nowUtc,
      );
      return PlayerComparisonSide(
        userId: uid,
        userName: name,
        accessAllowed: true,
        status: val == null ? 'not_entered' : 'available',
        currentValue: val?.canonicalValue,
        stats: stats,
      );
    }

    return PlayerFeatureComparisonResult(
      featureKey: featureKey,
      left: buildSide(leftUserId, leftUserName, leftKingdomNumber),
      right: buildSide(rightUserId, rightUserName, rightKingdomNumber),
    );
  }
}

class OwnerFeatureUsageMetric {
  final String featureKey;
  final String displayName;
  final FeatureLifecycleStatus status;
  final int activePlayersCount;
  final int totalEntriesCount;
  final int activeKingdomsCount;
  final int errorCount;

  const OwnerFeatureUsageMetric({
    required this.featureKey,
    required this.displayName,
    required this.status,
    required this.activePlayersCount,
    required this.totalEntriesCount,
    required this.activeKingdomsCount,
    required this.errorCount,
  });
}

class PlayerComparisonSide {
  final String userId;
  final String userName;
  final bool accessAllowed;
  final String status; // available | not_entered | blocked
  final double? currentValue;
  final FeatureStatisticsSummary? stats;

  const PlayerComparisonSide({
    required this.userId,
    required this.userName,
    required this.accessAllowed,
    required this.status,
    this.currentValue,
    this.stats,
  });
}

class PlayerFeatureComparisonResult {
  final String featureKey;
  final PlayerComparisonSide left;
  final PlayerComparisonSide right;

  const PlayerFeatureComparisonResult({
    required this.featureKey,
    required this.left,
    required this.right,
  });
}

enum WarFeatureUsageTiming { startWar, duringWar, endWar, comparison }

class WarFeatureConfig {
  final String warId;
  final String featureKey;
  final WarFeatureUsageTiming usageTiming;

  const WarFeatureConfig({
    required this.warId,
    required this.featureKey,
    required this.usageTiming,
  });
}

class WarFeatureComparisonResult {
  final String featureKey;
  final double? startValue;
  final double? endValue;
  final double? netDelta;
  final String status; // missing | partial | confirmed
  final String statusLabel;

  const WarFeatureComparisonResult({
    required this.featureKey,
    this.startValue,
    this.endValue,
    this.netDelta,
    required this.status,
    required this.statusLabel,
  });
}
