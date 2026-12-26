# CURRENT_IMPLEMENTATION_REFERENCE.md — مرجع التنفيذ الحالي

> **المشروع:** انتقام السلاطين — انتقام جديد (`intiqam_flutter`)  
> **نوع الوثيقة:** توصيف الحالة الراهنة في الكود وقاعدة البيانات وقت الفحص (`2026-12-25`)  
> **تنبيه هام:** تصف هذه الوثيقة **ما هو موجود فعلياً** في المستودع (`[Current Implementation]`) ولا تمثل متطلبات المنتج المعتمدة، وليست تقريراً لتعديل الكود.

---

## 1. بنية المشروع الحالية
- **إطار العمل والمنصة:** Flutter Web-First + Dart، متصل بـ Supabase (Project Ref: `ojvavmvpddswjbjxhjzh`) ومهيأ للنشر عبر `firebase.json` (`build/web`).
- **بنية الكود (`lib/` — 12 مجلداً رئيسياً):**
  - `auth/`, `calculators/`, `coordinator/`, `core/`, `evolution/`, `features/`, `kingdom/`, `notifications/`, `owner/`, `profile/`, `rbac/`, `war/`.
- **قاعدة البيانات (`supabase/migrations/`):** 39 ملف ترحيل SQL، مع وجود Edge Functions (`accept-invitation`, `register-with-invitation`, `knowledge-ai-assistant`).
- **الاختبارات (`test/`):** 80 ملف اختبار (`*_test.dart`).

---

## 2. الشاشات الموجودة فعلياً

### 2.1 الشاشات العامة والمشتركة
- `AuthGate`: بوابة التوجيه وفحص الجلسة وجلب `BootstrapContext`؛ تعزل حالياً أدوار `assistantCoordinator`, `assistantKingdom`, `temporaryPlayer`, `externalPlayer`, `temporaryExternal` في `_buildDeferredRoleScreen`.
- `SupabaseAuthScreen`: تسجيل الدخول، إنشاء الحساب مع رمز الدعوة، استعادة كلمة المرور، ومبدل الحسابات (`AccountSwitcherDialog`).
- `KingdomSelectorWidget`: منتقي المملكة وطلب الانضمام.
- `NotificationCenterScreen`: مركز الإشعارات المدمج مع موافقات طلبات مشاركة البيانات.
- `BackupRestoreScreen`: النسخ الاحتياطي والاستعادة المحلية بصيغة JSON.

### 2.2 شاشات اللاعب (`MainNavigationShell`)
- 5 تبويبات رئيسية مع `NavigationRail` (`>= 768px`) و`NavigationBar` (`< 768px`) و`IndexedStack`:
  - `HomeScreen` (لوحة اللاعب)، `PlayerProfileScreen` (الملف الشخصي والقلعة، `PlayerArmySection`, `PlayerResourcesSection`, `SafeUnsafeBoxesPanel`, `PlayerSpeedupsSection`)، شاشات الحاسبات (`TrainingCalculatorScreen`, `HealingCalculatorScreen`, `MarchSpeedupScreen`, `MonsterEnergyScreen`, `EvolutionCalculatorScreen`)، `PlayerWarView`، وشاشات الميزات الموحدة (`GoldCountFeatureScreen`, `ActiveMarchesFeatureScreen`, `FeatureShellScaffold`, `PermissionCenterScreen`, `PermissionSummaryScreen`).

### 2.3 شاشات المنسق وقائد المملكة ومالك النظام
- **المنسق:** `CoordinatorWorkspaceScreen` (يحتوي على `TabBarView` يسمح بالسحب الجانبي افتراضياً)، `KingdomWarOperationsScreen` / `WarManagementScreen`, `CoordinatorReviewQueuePanel`, `CoordinatorDataRequestsPanel`, `CoordinatorPlayerDetailSheet`, `CoordinatorFeatureOverviewPanel`, `DynamicTableDesignerScreen`, `PlayerFeatureComparisonDialog`, `AssistantWarMatrixScreen` (معزول عن الوصول المباشر عبر `AuthGate`).
- **قائد المملكة:** `KingdomOwnerDashboardScreen`.
- **مالك النظام:** `OwnerDashboardScreen`, `OwnerEvolutionManagementScreen`, `EvolutionTableEditorScreen`.

---

## 3. الخدمات والمحركات الموجودة

- **الهوية والجلسات والممالك:** `SupabaseAuthService`, `AccountManagerService`, `SessionLifecycleService`, `LoginRateLimiterService`, `BootstrapContextService`, `ActiveKingdomService`, `KingdomApprovalService`, `HierarchicalInviteService`.
- **بيانات اللاعب والنيزك:** `StorageScopeResolver`, `PlayerProfileRepository`, `CloudDataSyncService`, `PendingArmorService`, `InventorySnapshotService`, `SpeedupConsumptionRepository`, `DecimalInputParser`.
- **الميزات والمشاركة والجداول:** `UnifiedFeatureService`, `DataShareGrantsService`, `DynamicWarTablesService`, `GroupsAndCustomTablesService`, `TemporalAnalysisEngine`, `PlayerCoordinatorSharingService` (لا يزال قائماً لخدمة `coordinator_army_screen.dart` بالتوازي مع `UnifiedFeatureService`).
- **الحرب والإحصائيات:** `OfflineFirstWarRepository`, `LocalWarRepository`, `UnifiedWarService`, `KingdomWarMvpService`, `WarStatsEngine`, `WarRulesConfig`, `DataRequestRepository`.
- **الحاسبات النقية:** `TrainingCalculatorEngine`, `HealingCalculatorEngine`, `MarchSpeedupCalculatorEngine`, `EvolutionCalculationService`, `MonsterEnergyEngine`, `SpeedupConverterEngine` (شاشته المستقلة أُرشفت في `archive_backup_20261205/phase7_removed/` مع بقاء المحرك).

---

## 4. قاعدة البيانات، المصادقة، والصلاحيات المنفذة

- **الجداول الفعلية في `supabase/migrations/`:**
  - *الهوية والممالك:* `profiles`, `kingdoms`, `kingdom_memberships`, `user_roles`, `invitations`, `invitation_acceptance_idempotency`, `kingdom_owner_requests`, `kingdom_quotas`, `assistant_permissions`, `game_uid_conflicts`.
  - *اللاعب والنيزك:* `player_castles`, `player_rates`, `player_inventory_snapshots`, `pending_armor_conversions`, `calculator_execution_log`.
  - *الميزات والمشاركة:* `feature_definitions`, `feature_dependency_registry`, `kingdom_feature_entitlements`, `kingdom_feature_flags`, `player_feature_values`, `player_feature_history`, `player_feature_privacy`, `feature_event_timers`, `feature_hierarchical_rules`, `permission_templates`, `data_share_grants`, `data_share_requests`, `platform_notifications`.
  - *المنسق والحروب:* `coordinator_player_groups`, `coordinator_group_members`, `coordinator_army_records`, `coordinator_data_requests`, `coordinator_data_responses`, `coordinator_custom_tables`, `stat_templates`, `wars`, `war_templates`, `war_intervals`, `war_participants`, `war_entries`, `war_objectives`, `war_objective_assignments`, `war_snapshots`, `war_settlements`, `war_feature_configs`, `war_opponents`, `war_opponents_directory`, `war_opponent_entries`, `war_player_opponent_links`.
  - *التطوير والتدقيق:* `evolution_categories`, `evolution_tables`, `evolution_table_versions`, `security_audit_log`, `coordinator_audit_logs`, `feature_audit_log`, `feature_permission_audit_log`, `api_usage_metrics`.
- **المصادقة والـ RLS:** GoTrue Auth + `has_role(role, table.kingdom_id, auth.uid())` + منع `kingdom_id IS NULL` + فحص الدور من الجلسة في `LocalWarRepository.resolveAuthoritativeWarRole` وعزل الكاش في `cacheRemoteWar` و`EvolutionTableRepository._assertOwnerRole()`.

---

## 5. الفجوات والتعارضات بين التنفيذ الحالي والمنتج المستهدف

1. **عزل الدور الخامس (`CF-01`):** `AuthGate._buildDeferredRoleScreen` يعزل `assistantCoordinator` و`assistantKingdom` بناءً على `D-120`، بينما المنتج المستهدف يعتمد الدور الخامس في MVP (والمفتوح فقط توحيد المسمّى).
2. **الهوية البصرية والخط (`OD-03`):** `lib/theme.dart` يستخدم `#2563EB` و`#F6F8FB` وقسم `fonts:` في `pubspec.yaml` معلّق، بينما المعتمد `#1746A2` و`#F5F6F9` و`IBM Plex Sans Arabic` مع `tabularFigures`.
3. **السحب الجانبي في لوحة المنسق (`CF-05`):** `CoordinatorWorkspaceScreen` يستخدم `TabBarView` بسحب جانبي افتراضي، وهو ما يخالف متطلب منع السحب الجانبي للتنقل بين التبويبات.
4. **تجربة المنسق على الموبايل مقابل الكمبيوتر:** الفجوة قائمة في الجداول الكثيفة التي تحتاج عرض بطاقات مضغوطة على الموبايل بدلاً من الجداول متعددة الأعمدة.
5. **تقريب حاسبة المسيرة (`CF-02`):** `MarchSpeedupCalculatorEngine` يستخدم `.round()` بينما `PROJECT_SPEC.md` يذكر `floor`.
6. **تعدد القلاع (`CF-03`):** `player_castles` يدعم تعدد الصفوف نظرياً، لكنه مقيد في بعض الترحيلات ومؤجل في `D-112` مقابل `PROJECT_SPEC §6.1`.
7. **آلية تسوية الحرب (`Q-36 / OD-02`):** جدول `war_settlements` وقفل المنع موجودان، بينما تدفق الاعتماد والاعتراض النهائي غير محسوم ومعلق.
8. **وثيقة `MVP_IMPLEMENTATION_PLAN.md` (`OD-04`):** محذوفة في Git working tree رغم الإشارة إليها في المراجع.
9. **شاشة المساعدة والتعليمات:** مقترحة في الخريطة ولم تُنفذ كشاشة مستقلة بعد.

---

## 6. وظائف موجودة دون اعتماد واضح في المنتج المستهدف
- **`knowledge-ai-assistant` (Edge Function):** موجودة في المجلدات بينما نظام المعرفة المتقدم والذكاء الاصطناعي مؤجلان صراحة بقرار `D-108`.
- **مسار مزدوج لمشاركة الجيش (`PlayerCoordinatorSharingService`):** أُبقي عليه مؤقتاً لدعم `coordinator_army_screen.dart` بالتوازي مع المسار الموحد `UnifiedFeatureService`.
- **نماذج وبقايا واجهات مؤجلة:** نماذج `WarCategory` السبعة الأخرى (غير حرب الممالك) معزولة حالياً عن واجهة الإنشاء، وبعض بطاقات المعاينة القديمة مؤجلة بقرار `D-107`.
