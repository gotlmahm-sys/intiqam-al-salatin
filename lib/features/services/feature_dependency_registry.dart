import '../models/unified_feature_models.dart';
import 'unified_feature_service.dart';

class RegistryVerificationReport {
  final List<String> missingFiles;
  final List<String> duplicateFeatureKeys;
  final List<String> unregisteredDependencies;
  final List<String> featuresMissingLinks;
  final DateTime verifiedAtUtc;

  const RegistryVerificationReport({
    required this.missingFiles,
    required this.duplicateFeatureKeys,
    required this.unregisteredDependencies,
    required this.featuresMissingLinks,
    required this.verifiedAtUtc,
  });

  bool get isClean =>
      missingFiles.isEmpty &&
      duplicateFeatureKeys.isEmpty &&
      unregisteredDependencies.isEmpty &&
      featuresMissingLinks.isEmpty;
}

/// السجل المركزي لعلاقات الميزات بملفات المشروع وجداول قاعدة البيانات والاختبارات
class FeatureDependencyRegistry {
  FeatureDependencyRegistry._();

  static final DateTime _baselineVerified = DateTime.utc(2026, 12, 6, 12, 0);

  static final List<FeatureDependencyEntry> entries = [
    FeatureDependencyEntry(
      featureId: 'feat_gold_count',
      featureKey: 'gold_count',
      uiRoutes: ['/features/gold_count'],
      playerUiFiles: [
        'lib/features/screens/gold_count_feature_screen.dart',
        'lib/features/widgets/feature_shell_scaffold.dart',
        'lib/features/widgets/workflow_action_menu.dart',
      ],
      coordinatorUiFiles: [
        'lib/coordinator/widgets/coordinator_feature_overview_panel.dart',
        'lib/coordinator/screens/dynamic_table_designer_screen.dart',
      ],
      assistantUiFiles: ['lib/coordinator/screens/dynamic_table_designer_screen.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      backendServices: ['supabase/migrations/20261205000003_unified_feature_architecture_core.sql'],
      repositories: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values', 'player_feature_history', 'player_feature_privacy'],
      databaseColumns: ['canonical_value', 'raw_input_value', 'applied_multiplier', 'ranking_visibility'],
      databaseFunctions: ['upsert_feature_value', 'get_feature_leaderboard_scoped', 'get_coordinator_feature_overview'],
      permissionDependencies: [
        'lib/features/screens/permission_center_screen.dart',
        'lib/features/screens/permission_summary_screen.dart',
      ],
      statisticsDependencies: [
        'lib/features/widgets/feature_statistics_sheet.dart',
        'lib/features/services/temporal_analysis_engine.dart',
      ],
      rankingDependencies: ['lib/features/widgets/feature_shell_scaffold.dart'],
      comparisonDependencies: ['lib/features/widgets/player_feature_comparison_dialog.dart'],
      warDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      tests: [
        'test/unified_feature_architecture_phase1_test.dart',
        'test/unified_workflow_cards_ranking_and_war_features_test.dart',
      ],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة', 'يدخل بياناتها', 'يحفظ بياناتها', 'يفرض صلاحياتها', 'يعرض ترتيبها', 'يقارنها'],
      impactDescription: 'تعديل gold_count أو UnifiedFeatureService يؤثر على الإدخال والسجل والترتيب والمقارنة والجداول الديناميكية.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_royal_items',
      featureKey: 'royal_items',
      uiRoutes: ['/features/royal_items'],
      playerUiFiles: ['lib/features/widgets/feature_shell_scaffold.dart', 'lib/features/widgets/workflow_action_menu.dart'],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values', 'player_feature_history'],
      databaseFunctions: ['upsert_feature_value'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      tests: ['test/unified_workflow_cards_ranking_and_war_features_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة', 'يحفظ بياناتها'],
      impactDescription: 'مخزون العناصر السلطانية عبر UnifiedFeatureService.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_march_speedup_25',
      featureKey: 'march_speedup_25',
      uiRoutes: ['/features/march_speedup_25'],
      playerUiFiles: ['lib/calculators/screens/march_speedup_screen.dart', 'lib/features/widgets/workflow_action_menu.dart'],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values', 'player_feature_history'],
      databaseFunctions: ['upsert_feature_value'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      warDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      tests: ['test/unified_war_marches_and_home_summary_test.dart'],
      dependencyTypes: ['يعرض الميزة', 'يحسب قيمها', 'يستخدمها في الحرب'],
      impactDescription: 'مرتبط بحاسبة تسريع المسيرة 25% والجداول الديناميكية.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_march_speedup_50',
      featureKey: 'march_speedup_50',
      uiRoutes: ['/features/march_speedup_50'],
      playerUiFiles: ['lib/calculators/screens/march_speedup_screen.dart', 'lib/features/widgets/workflow_action_menu.dart'],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values', 'player_feature_history'],
      databaseFunctions: ['upsert_feature_value'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      warDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      tests: ['test/unified_war_marches_and_home_summary_test.dart'],
      dependencyTypes: ['يعرض الميزة', 'يحسب قيمها', 'يستخدمها في الحرب'],
      impactDescription: 'مرتبط بحاسبة تسريع المسيرة 50% والجداول الديناميكية.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_active_marches',
      featureKey: 'active_marches',
      uiRoutes: ['/features/active_marches'],
      playerUiFiles: [
        'lib/features/screens/active_marches_feature_screen.dart',
        'lib/war/widgets/war_march_countdown_widget.dart',
        'lib/features/widgets/workflow_action_menu.dart',
      ],
      coordinatorUiFiles: ['lib/coordinator/screens/coordinator_workspace_screen.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_event_timers'],
      databaseFunctions: ['upsert_feature_value'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      warDependencies: ['lib/war/widgets/war_march_countdown_widget.dart'],
      tests: ['test/temporal_analysis_and_timers_phase2_test.dart'],
      dependencyTypes: ['يعرض الميزة', 'يدخل بياناتها', 'يستخدمها في الحرب'],
      impactDescription: 'مؤقتات المسيرات الحالية المرتبطة بتوقيت UTC الخادم.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_player_troops',
      featureKey: 'player_troops',
      uiRoutes: ['/profile/army'],
      playerUiFiles: [
        'lib/profile/screens/player_profile_screen.dart',
        'lib/profile/widgets/player_army_section.dart',
        'lib/features/widgets/workflow_action_menu.dart',
      ],
      coordinatorUiFiles: [
        'lib/coordinator/screens/coordinator_workspace_screen.dart',
      ],
      assistantUiFiles: ['lib/war/screens/assistant_war_matrix_screen.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: [
        'lib/features/services/unified_feature_service.dart',
        'lib/profile/services/player_profile_repository.dart',
      ],
      databaseTables: ['player_profiles', 'player_feature_values', 'player_feature_history'],
      databaseFunctions: ['upsert_feature_value', 'get_coordinator_feature_overview'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart', 'lib/features/screens/permission_summary_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      rankingDependencies: ['lib/features/widgets/feature_shell_scaffold.dart'],
      comparisonDependencies: ['lib/features/widgets/player_feature_comparison_dialog.dart'],
      warDependencies: ['lib/war/services/offline_first_war_repository.dart', 'lib/features/services/dynamic_war_tables_service.dart'],
      tests: ['test/phase2_player_experience_and_sharing_test.dart', 'test/final_closing_gaps_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة', 'يدخل بياناتها', 'يفرض صلاحياتها', 'يستخدمها في الحرب'],
      impactDescription: 'الميزة الأم للجيش وفروع المشاة والرماة والفرسان والعربات.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_infantry',
      featureKey: 'infantry',
      parentFeatureId: 'player_troops',
      playerUiFiles: ['lib/profile/widgets/player_army_section.dart'],
      coordinatorUiFiles: ['lib/coordinator/screens/coordinator_workspace_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      tests: ['test/unified_workflow_cards_ranking_and_war_features_test.dart'],
      dependencyTypes: ['يعرض الميزة', 'يفرض صلاحياتها'],
      impactDescription: 'ميزة فرعية للمشاة ترث صلاحيات player_troops مع دعم الاستثناءات.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_super_12_infantry',
      featureKey: 'super_12_infantry',
      parentFeatureId: 'infantry',
      playerUiFiles: ['lib/profile/widgets/player_army_section.dart', 'lib/features/widgets/workflow_action_menu.dart'],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values', 'player_feature_history'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      tests: ['test/unified_workflow_cards_ranking_and_war_features_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة', 'يحفظ بياناتها', 'يفرض صلاحياتها'],
      impactDescription: 'مثال عملي لميزة فرعية مضافة عبر Registry دون إعادة برمجة الوظائف المشتركة.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_player_speedups',
      featureKey: 'player_speedups',
      uiRoutes: ['/profile/speedups'],
      playerUiFiles: [
        'lib/profile/screens/player_profile_screen.dart',
        'lib/profile/widgets/player_speedups_section.dart',
        'lib/features/widgets/workflow_action_menu.dart',
      ],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: [
        'lib/features/services/unified_feature_service.dart',
        'lib/profile/services/player_profile_repository.dart',
      ],
      databaseTables: ['player_speedups', 'player_feature_values'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      warDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      tests: ['test/player_data_boxes_and_multipliers_phase3_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة', 'يدخل بياناتها'],
      impactDescription: 'مخزون التسريعات وتفريعاتها.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_player_attributes',
      featureKey: 'player_attributes',
      playerUiFiles: ['lib/profile/widgets/player_castle_section.dart'],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      frontendServices: ['lib/features/services/unified_feature_service.dart'],
      databaseTables: ['player_feature_values'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      tests: ['test/final_closing_gaps_test.dart'],
      dependencyTypes: ['يعرض الميزة', 'يحفظ بياناتها'],
      impactDescription: 'الخصائص القتالية للقلعة.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_player_castle',
      featureKey: 'player_castle',
      uiRoutes: ['/profile/castle'],
      playerUiFiles: [
        'lib/profile/screens/player_profile_screen.dart',
        'lib/profile/widgets/player_castle_section.dart',
      ],
      coordinatorUiFiles: ['lib/coordinator/screens/coordinator_workspace_screen.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: [
        'lib/features/services/unified_feature_service.dart',
        'lib/profile/services/player_profile_repository.dart',
      ],
      databaseTables: ['player_profiles'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      tests: ['test/final_closing_gaps_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة'],
      impactDescription: 'بيانات القلعة الأساسية ومستوى القصر.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_player_resources',
      featureKey: 'player_resources',
      uiRoutes: ['/profile/resources'],
      playerUiFiles: [
        'lib/profile/screens/player_profile_screen.dart',
        'lib/profile/widgets/player_resources_section.dart',
        'lib/features/widgets/workflow_action_menu.dart',
      ],
      coordinatorUiFiles: ['lib/coordinator/widgets/coordinator_feature_overview_panel.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: [
        'lib/features/services/unified_feature_service.dart',
        'lib/profile/services/player_profile_repository.dart',
      ],
      databaseTables: ['player_profiles', 'player_feature_values'],
      permissionDependencies: ['lib/features/screens/permission_center_screen.dart'],
      statisticsDependencies: ['lib/features/widgets/feature_statistics_sheet.dart'],
      warDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      tests: ['test/player_data_boxes_and_multipliers_phase3_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يعرض الميزة', 'يحفظ بياناتها', 'يفرض صلاحياتها'],
      impactDescription: 'الموارد والصناديق الآمنة وغير الآمنة.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'feat_opponent_data',
      featureKey: 'opponent_data',
      coordinatorUiFiles: [
        'lib/coordinator/screens/dynamic_table_designer_screen.dart',
      ],
      assistantUiFiles: ['lib/coordinator/screens/dynamic_table_designer_screen.dart'],
      frontendServices: ['lib/features/services/dynamic_war_tables_service.dart'],
      databaseTables: ['war_opponent_entries', 'coordinator_custom_tables'],
      databaseFunctions: ['submit_opponent_cell_entry'],
      permissionDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      comparisonDependencies: ['lib/features/services/dynamic_war_tables_service.dart'],
      warDependencies: ['lib/war/screens/war_management_screen.dart'],
      tests: ['test/war_unification_and_dynamic_tables_phase4_5_test.dart'],
      dependencyTypes: ['يملك بيانات الميزة', 'يدخل بياناتها', 'يقارنها', 'يستخدمها في الحرب'],
      impactDescription: 'بيانات الخصم المنفصلة عن بيانات لاعبي المملكة.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'meta_game_uid',
      featureKey: 'game_uid',
      playerUiFiles: ['lib/profile/screens/player_profile_screen.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/core/services/supabase_auth_service.dart'],
      databaseTables: ['profiles', 'game_uid_conflicts'],
      tests: ['test/accounts_invitations_phase1_test.dart'],
      dependencyTypes: ['يعرض الميزة'],
      impactDescription: 'معرّف تعريفي للاعب داخل اللعبة — لا يدعم الترتيب أو الاستهلاك أو الإحصائيات.',
      lastVerifiedAt: _baselineVerified,
    ),
    FeatureDependencyEntry(
      featureId: 'meta_kingdom_number',
      featureKey: 'kingdom_number',
      playerUiFiles: ['lib/kingdom/widgets/kingdom_selector_widget.dart'],
      coordinatorUiFiles: ['lib/coordinator/screens/coordinator_workspace_screen.dart'],
      ownerUiFiles: ['lib/owner/screens/owner_dashboard_screen.dart'],
      frontendServices: ['lib/kingdom/services/active_kingdom_service.dart'],
      databaseTables: ['kingdoms', 'kingdom_memberships'],
      tests: ['test/kingdom_approval_and_codes_test.dart'],
      dependencyTypes: ['يعرض الميزة'],
      impactDescription: 'معرّف المملكة التنظيمي — لا يدعم الترتيب أو الاستهلاك.',
      lastVerifiedAt: _baselineVerified,
    ),
  ];

  static RegistryVerificationReport verifyRegistryIntegrity({
    required bool Function(String relativePath) fileExists,
    List<UnifiedFeatureSpec>? registeredSpecs,
  }) {
    final specs = registeredSpecs ?? UnifiedFeatureService.instance.registeredSpecs;
    final registeredKeys = specs.map((s) => s.featureKey).toSet();

    final seenKeys = <String>{};
    final duplicateKeys = <String>[];
    for (final s in specs) {
      if (!seenKeys.add(s.featureKey)) {
        duplicateKeys.add(s.featureKey);
      }
    }

    final missingFiles = <String>[];
    final unregisteredDeps = <String>[];
    final featuresMissingLinks = <String>[];

    for (final entry in entries) {
      if (!registeredKeys.contains(entry.featureKey)) {
        unregisteredDeps.add(entry.featureKey);
      }
      for (final path in entry.allProjectFilePaths) {
        if (!fileExists(path) && !missingFiles.contains(path)) {
          missingFiles.add(path);
        }
      }
    }

    final documentedKeys = entries.map((e) => e.featureKey).toSet();
    for (final spec in specs) {
      if (!spec.isMetadataOrIdentifier && !documentedKeys.contains(spec.featureKey)) {
        featuresMissingLinks.add(spec.featureKey);
      }
    }

    return RegistryVerificationReport(
      missingFiles: missingFiles,
      duplicateFeatureKeys: duplicateKeys,
      unregisteredDependencies: unregisteredDeps,
      featuresMissingLinks: featuresMissingLinks,
      verifiedAtUtc: DateTime.now().toUtc(),
    );
  }

  static List<FeatureDependencyEntry> affectedFeaturesForFile(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/');
    return entries
        .where((e) => e.allProjectFilePaths.any((p) => p == normalized))
        .toList();
  }
}
