# سجل النظام المركزي الموحد للميزات والاعتماديات (Feature Workflow & Dependency Registry)

> المرجع الموحّد لتعريفات الميزات، علاقاتها بملفات المشروع، الجداول، الدوال، الصلاحيات، وأثر تعديل الملفات المشتركة.
> آخر تحديث موثق: `2026-12-06` • Supabase Project Ref: `ojvavmvpddswjbjxhjzh` (`Intiqamflutter`).

---

## 1. جدول تغطية جميع الميزات المسجلة

| Feature Key | الاسم | الميزة الأم | نوع البيانات | الواجهة | ملف الواجهة | خدمة Frontend | خدمة Backend / Migration | جدول DB | الأعمدة / RPC | الصلاحيات | التاريخ | الإحصائيات | الترتيب | المقارنة | المشاركة | المنسق | الحرب | الأونر | الاختبارات | الحالة |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `gold_count` | عدد الذهب | — | `integer` | شاشة الذهب + القائمة الموحدة | `lib/features/screens/gold_count_feature_screen.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` + `20261206000005` | `player_feature_values`, `player_feature_history`, `player_feature_privacy` | `upsert_feature_value`, `get_feature_leaderboard_scoped` | نعم (فردي/قالب/منع صريح) | نعم (Append-Only) | نعم | نعم (3 حالات) | نعم | نعم | نعم | نعم | مؤشرات مجمّعة فقط | `test/unified_feature_architecture_phase1_test.dart` | مكتمل ومختبر |
| `royal_items` | العناصر السلطانية | — | `integer` | غلاف الميزة الموحد | `lib/features/widgets/feature_shell_scaffold.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_feature_values`, `player_feature_history` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم (جداول) | مؤشرات مجمّعة | `test/unified_workflow_cards_ranking_and_war_features_test.dart` | مكتمل ومختبر |
| `march_speedup_25` | تسريع المسيرة 25% | — | `integer` | حاسبة المسيرة + الغلاف | `lib/calculators/screens/march_speedup_screen.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_feature_values`, `player_feature_history` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/unified_war_marches_and_home_summary_test.dart` | مكتمل ومختبر |
| `march_speedup_50` | تسريع المسيرة 50% | — | `integer` | حاسبة المسيرة + الغلاف | `lib/calculators/screens/march_speedup_screen.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_feature_values`, `player_feature_history` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/unified_war_marches_and_home_summary_test.dart` | مكتمل ومختبر |
| `active_marches` | المسيرات الحالية | — | `timer` | شاشة المسيرات | `lib/features/screens/active_marches_feature_screen.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_feature_event_timers` | `upsert_feature_value` | نعم | نعم (سجل المؤقتات) | غير مدعوم بطبيعته (مؤقت) | غير مدعوم بطبيعته | غير مدعوم بطبيعته | نعم | نعم | نعم | مؤشرات مجمّعة | `test/temporal_analysis_and_timers_phase2_test.dart` | مكتمل ومختبر |
| `player_troops` | الجيش | — | `jsonBreakdown` | بيانات اللاعب (قسم الجيش) | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` + `20261206000005` | `player_profiles`, `player_feature_values` | `upsert_feature_value`, `get_coordinator_feature_overview` | نعم (هرمي للأبناء) | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/coordinator_army_test.dart` | مكتمل ومختبر |
| `infantry` | المشاة | `player_troops` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم (وراثة + استثناء) | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `armored_infantry` | المشاة المدرعة | `infantry` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `golden_infantry` | المشاة الذهبية | `infantry` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `super_12_infantry` | المشاة سوبر 12 | `infantry` | `integer` | قسم الجيش + القائمة الموحدة | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values`, `feature_dependency_registry` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `super_11_infantry` | المشاة سوبر 11 | `infantry` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `archers` | الرماة | `player_troops` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `cavalry` | الفرسان | `player_troops` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `chariots` | العربات | `player_troops` | `integer` | قسم الجيش | `lib/profile/widgets/player_army_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261206000006` | `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/central_feature_registry_and_workflow_complete_test.dart` | مكتمل ومختبر |
| `player_speedups` | التسريعات | — | `jsonBreakdown` | بيانات اللاعب (التسريعات) | `lib/profile/widgets/player_speedups_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_speedups`, `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/player_data_boxes_and_multipliers_phase3_test.dart` | مكتمل ومختبر |
| `player_attributes` | الخصائص | — | `integer` | بيانات القلعة | `lib/profile/widgets/player_castle_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_feature_values` | `upsert_feature_value` | نعم | غير مدعوم (`latestOnly`) | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/expanded_player_data_test.dart` | مكتمل ومختبر |
| `player_castle` | بيانات القلعة | — | `integer` | بيانات اللاعب (القلعة) | `lib/profile/widgets/player_castle_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000001` | `player_profiles` | `upsert_feature_value` | نعم | غير مدعوم (`latestOnly`) | نعم | نعم | نعم | نعم | نعم | غير مدعوم | مؤشرات مجمّعة | `test/player_profile_reorg_v2_test.dart` | مكتمل ومختبر |
| `player_resources` | الموارد والصناديق | — | `jsonBreakdown` | بيانات اللاعب (الموارد) | `lib/profile/widgets/player_resources_section.dart` | `lib/features/services/unified_feature_service.dart` | `20261205000003` | `player_profiles`, `player_feature_values` | `upsert_feature_value` | نعم | نعم | نعم | نعم | نعم | نعم | نعم | نعم | مؤشرات مجمّعة | `test/player_data_boxes_and_multipliers_phase3_test.dart` | مكتمل ومختبر |
| `opponent_data` | بيانات الخصم | — | `jsonBreakdown` | مصمم الجداول الديناميكية | `lib/coordinator/screens/dynamic_table_designer_screen.dart` | `lib/features/services/dynamic_war_tables_service.dart` | `20261205000004` + `20261206000005` | `war_opponent_entries`, `coordinator_custom_tables` | `submit_opponent_cell_entry` | نعم (صلاحيات أعمدة) | نعم (Append-Only) | نعم | غير مدعوم (بيانات خصم) | نعم | غير مدعوم | نعم | نعم | مؤشرات مجمّعة | `test/war_unification_and_dynamic_tables_phase4_5_test.dart` | مكتمل ومختبر |
| `game_uid` | معرّف اللعبة (Game UID) | — | `text` (Identifier) | القلعة + مراجعة الأونر | `lib/profile/screens/player_profile_screen.dart` | `lib/core/services/supabase_auth_service.dart` | `20261130000005` | `profiles`, `game_uid_conflicts` | `غير موجود` | معرف تعريفي | لا | لا | لا | لا | لا | مراجعة التعارض بالأونر فقط | لا | مراجعة تعارضات فقط | `test/accounts_invitations_phase1_test.dart` | غير مدعوم للترتيب/الاستهلاك بطبيعته |
| `kingdom_number` | رقم المملكة | — | `integer` (Identifier) | منتقي المملكة | `lib/kingdom/widgets/kingdom_selector_widget.dart` | `lib/kingdom/services/active_kingdom_service.dart` | `20261012000000` | `kingdoms`, `kingdom_memberships` | `غير موجود` | تنظيمي | لا | لا | لا | لا | لا | نطاق العمل | نطاق الحرب | إدارة التراخيص | `test/kingdom_approval_and_codes_test.dart` | غير مدعوم للترتيب/الاستهلاك بطبيعته |

---

## 2. جدول أثر الملفات المشتركة (Shared Files Impact)

| الملف | وظيفته | الميزات المرتبطة | نوع العلاقة | ما الذي يتأثر عند تعديله؟ | الاختبارات المطلوبة |
|---|---|---|---|---|---|
| `lib/features/models/unified_feature_models.dart` | نماذج تعريفات الميزات والصلاحيات والقوالب وعلاقات الاعتماديات | جميع الميزات المسجلة (21 ميزة/معرف) | يملك البنية المرجعية | كل شاشات وخدمات Registry والإحصائيات والصلاحيات | `flutter test test/central_feature_registry_and_workflow_complete_test.dart` |
| `lib/features/services/unified_feature_service.dart` | النواة المركزية للـ Registry، القيم، التاريخ، الإحصائيات، الترتيب ثلاثي الحالات، المقارنة، الصلاحيات الهرمية، ومؤشرات الأونر | جميع ميزات اللاعب والمنسق والأونر | يملك ويحفظ ويحسب ويفرض الصلاحيات | جميع عمليات الحفظ والعرض والتبديل والترتيب والمقارنة | `unified_feature_architecture_phase1_test.dart` + `central_feature_registry_and_workflow_complete_test.dart` |
| `lib/features/widgets/workflow_action_menu.dart` | الزر الموحد في واجهات اللاعب | كل الميزات الداعمة للـ Workflow | يعرض ويشغل مسار العمل | ظهور خيارات التبديل/الإحصائيات/الترتيب/المقارنة عبر الشاشات | `central_feature_registry_and_workflow_complete_test.dart` |
| `lib/features/widgets/feature_statistics_sheet.dart` | نافذة الإحصائيات الموحدة والرسم البياني | كل الميزات الداعمة للإحصائيات | يحسب ويعرض الإحصائيات | دقة الفرق الصافي والزيادة/النقص والاستهلاك الموثق | `unified_workflow_cards_ranking_and_war_features_test.dart` |
| `lib/features/services/dynamic_war_tables_service.dart` | الجداول الديناميكية للمملكة والخصم وصلاحيات الأعمدة | `gold_count`, `player_troops`, `player_resources`, `player_speedups`, `opponent_data` | يدير الأعمدة وحالة النشر والتاريخ | إخفاء الأعمدة عن المساعدين، أرشفة الأعمدة، وحفظ المعاملات | `war_unification_and_dynamic_tables_phase4_5_test.dart` |
| `lib/features/screens/permission_center_screen.dart` و `permission_summary_screen.dart` | إدارة ومنح وسحب وملخص الصلاحيات والقوالب | جميع الميزات الداعمة للصلاحيات | يفرض ويعرض الصلاحيات | المنح/المنع الصريح، القوالب، وخصوصية الترتيب | `central_feature_registry_and_workflow_complete_test.dart` |

---

## 3. خريطة معالجة التعارضات وتنظيف الكود

1. **الاحتفاظ به كما هو:**
   - `SupabaseAuthService`, `ActiveKingdomService`, `KingdomApprovalService`, `AccountSwitcherDialog` (نظام الهوية وتبديل الحسابات).
   - `OfflineFirstWarRepository` و`UnifiedWarService` و`KingdomWarMvpService` (محركات الحروب المتخصصة).
2. **تم تطويره وتوسيعه:**
   - `UnifiedFeatureSpec`, `UnifiedFeatureService`, `FeaturePermissionGrant`, `PermissionTemplateDef` لدعم الهرمية، حالات الترتيب الثلاث، القوالب المرقّمة بالإصدار، المقارنة ثنائية الجانب، وتفعيل الممالك للأونر.
   - `DynamicWarTablesService` و`DynamicTableDesignerScreen` لدعم `schemaVersion`, `publishStatus`, `archivedColumns`, وإخفاء الأعمدة غير المصرح بها للمساعد.
3. **تم دمجه في المسار الموحد:**
   - دمج زر `WorkflowActionMenu` في `FeatureShellScaffold` و`PlayerProfileScreen` بحيث لا تتكرر أزرار التبديل/الإحصائيات/الترتيب/المقارنة.
   - دمج `CoordinatorFeatureOverviewPanel` و`StatMetricCard` و`PlayerFeatureCard` في `CoordinatorWorkspaceScreen`.
   - ربط `OwnerDashboardScreen` بسجل الميزات ومؤشرات الاستخدام المجمّعة وتفعيل/تعطيل الممالك.
4. **إيقاف استخدامه تدريجياً (دون حذف كاسر):**
   - الاعتماد المنفصل على `player_coordinator_sharing_service.dart` للشاشات الجديدة؛ أُبقي عليه حالياً لأن `coordinator_army_screen.dart` واختباراته القائمة تعتمد عليه، وسيُستبدل تدريجياً بـ `UnifiedFeatureService`.
5. **محذوفات:** لم يُحذف أي ملف حي في هذه الجولة حفاظاً على سلامة الاعتماديات والاختبارات القائمة.

---

## 4. مثال عملي موثق: إضافة ميزة جديدة (`super_12_infantry`)

تمت إضافة ميزة «المشاة سوبر 12» (`super_12_infantry`) تحت الميزة الأم `infantry` (التابعة بدورها لـ `player_troops`) عبر تسجيلها في `UnifiedFeatureService.defaultSpecs` و`FeatureDependencyRegistry.entries` و`feature_dependency_registry` في قاعدة البيانات فقط:
- **النتيجة التلقائية دون كتابة كود جديد للوظائف المشتركة:**
  1. تظهر تلقائياً في `WorkflowActionMenu` (التبديل، الإحصائيات، الترتيب، المقارنة).
  2. ترث صلاحيات `infantry` / `player_troops` مع قبول الاستثناءات الفردية والمنع الصريح.
  3. تظهر في `PermissionCenterScreen` و`PermissionSummaryScreen` و`CoordinatorFeatureOverviewPanel` و`OwnerDashboardScreen`.
  4. تخضع تلقائياً لخصوصية الترتيب ثلاثية الحالات وإحصائيات الفترات الزمنية.
