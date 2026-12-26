# وثيقة المطابقة الموحدة وسجل الفجوات — انتقام السلاطين (انتقام جديد)

- **تاريخ المطابقة:** 2026-12-26
- **المرجع المقارَن به:** `INTIQAM_MASTER_PLAN_2026-12-26.md` (المسودة الموحدة من صاحب المشروع)
- **مرجع الكود المفحوص (`HEAD` / `origin/main`):** `2e0754c4727d565deee6e663603cd23ebf65e888`
- **إصدار Firebase Preview المرجعي:** `33acd312c9c0622a` ([رابط المعاينة](https://intiqam-al-salatin0--legendary-testing-scpapfn4.web.app))
- **إحصاءات الشجرة الحالية عند `2e0754c`:** `163` ملف Dart في `lib/`، `92` ملف اختبار في `test/`، `43` ترحيل SQL في `supabase/migrations/`، `10` مهارات في `.agents/skills/`.
- **نطاق المهمة:** توثيق ومطابقة فقط (لا تعديل على الكود أو قاعدة البيانات أو `AI_RULES.md`، ولا نشر أو رفع إلى GitHub قبل اعتماد صاحب المشروع).

---

## 1. التحقق من إغلاق تصحيحات Group 1 (دون تكرار العمل الناجح)

### 1.1 ما أُغلق بنجاح في `2e0754c` (لا يُعاد)
- **الهوية البصرية ونظام التصميم:** تطبيق `#1746A2`، `#145DE0`، `#F5F6F9`، `#FFFFFF`، `#F1F3F7`، `#172033`، خط `IBM Plex Sans Arabic` مع `FontFeature.tabularFigures()` في [`lib/theme.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/theme.dart).
- **التنقل العام وشاشات التبويبات:** شريط التنقل الخماسي RTL (`الحروب`, `تطوير القلعة`, `الرئيسية`, `بيانات اللاعب`, `الإعدادات`) في [`lib/main_navigation_shell.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main_navigation_shell.dart#L285-L355)، وتطبيق `NeverScrollableScrollPhysics()` على `TabBarView` في الشاشات الرئيسية (`coordinator_workspace_screen.dart`, `owner_dashboard_screen.dart`, `kingdom_owner_dashboard_screen.dart`, `war_management_screen.dart`, `assistant_war_matrix_screen.dart`, `backup_restore_screen.dart`, `permission_center_screen.dart`, `feature_shell_scaffold.dart`).
- **عزل Demo Mode وإشعاره:** تصحيح إشعار `"وضع المعاينة التجريبي (محلي فقط)"` في `HomeScreen` و`CloudSyncStatusBadge`، وعزل `SupabaseService.client == null` عند `DEMO_MODE=true`.
- **محلل الأرقام العشرية وحدود المجد:** `DecimalInputParser` / `SingleDecimalTextInputFormatter` / `UnifiedDecimalField`، وتوحيد `CoordinatorLevelBounds.maxGloryLevel = 70`.
- **دليل الحقيبة:** إنشاء `PlayerInventoryCatalog` و`PlayerInventoryCatalogCard` وربطه بملف اللاعب.

### 1.2 عيوب محددة متبقية من ملاحظات Group 1 في `2e0754c` (تُعالج موضعياً دون إعادة G1)
| المعرف | العيب المرصود في الكود الحالي (`2e0754c`) | الدليل الفعلي (المسار والسطر) | الإجراء الموضعي المطلوب |
| :--- | :--- | :--- | :--- |
| **G1-FIX-01** | `_buildLiveResourcesSummaryTable` يكرر `directPlusBag` داخل عمود `boxesStr` (`الشامل للصناديق`) ولا يضيف رصيد الصناديق الفعلي. | [`player_resources_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resources_section.dart#L708-L725) | ربط `boxesStr` برصيد الصناديق الموزعة/المتاحة فعلياً دون تكرار `directPlusBag`. |
| **G1-FIX-02** | `_buildCompactResourcesInputTable` يعرض 3 أعمدة (`المورد`, `مباشر`, `الحقيبة`) دون عمود لمجموع الصف (`مباشر + حقيبة`). | [`player_resources_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resources_section.dart#L732-L790) | إضافة إجمالي الصف اللحظي بجوار الحقل مع قابلية الضغط على اسم المورد للتفاصيل/الإعدادات. |
| **G1-FIX-03** | `_populateFromProfile` في الموارد والتسريعات يفحص `> 0` فيخفي الصفر الصريح المدخل (`Null != 0`). | [`player_resources_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resources_section.dart#L110-L116)، [`player_speedups_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_speedups_section.dart#L133-L160) | التمييز بين `null` (فارغ) و`0.0` (صفر صريح) في نموذج `ResourceBalance` وملء الحقول. |
| **G1-FIX-04** | تسمية `'قمحة'` ما زالت مستخدمة في تعريف الموارد وشاشة الصناديق بدل `'قمح'`. | [`player_profile_preferences.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/player_profile_preferences.dart#L41)، [`player_resource_chests_view.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resource_chests_view.dart#L154) | توحيد التسمية إلى `'قمح'` وفق القاعدة المعتمدة. |
| **G1-FIX-05** | وجود `hintText: '0'` في بعض حقول الصناديق خلافاً لقاعدة إخلاء الخانات الفارغة من الأصفار الوهمية. | [`player_resource_chests_view.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resource_chests_view.dart#L702)، [`safe_unsafe_boxes_panel.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/safe_unsafe_boxes_panel.dart#L398) | إزالة `hintText: '0'` واستخدام تلميح غير رقمي أو تركه فارغاً. |
| **G1-FIX-06** | `PlayerInventoryCatalogCard` مستدعاة في موضعين (`PlayerProfileScreen` و`PlayerCastleSection`). | [`player_profile_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/screens/player_profile_screen.dart#L621)، [`player_castle_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_castle_section.dart#L759) | توحيد موضع العرض لتفادي تكرار البطاقة في شجرتين. |

---

## 2. مصفوفة مطابقة المتطلبات الموحدة (`REQ-01` إلى `REQ-28`)

> **مفتاح الحالات المعتمد:** `منفذ ومتكامل وظيفيًا` | `منفذ جزئيًا` | `موجود كنموذج أو بنية غير مرتبطة ببقية النظام` | `غير منفذ` | `مؤجل` | `يحتاج قرارًا من صاحب المشروع`

| المعرف | المتطلب / المجال | الحالة | الدليل الفعلي من الكود والاختبارات والترحيلات | إصدار التحقق | المجموعة المسؤولة |
| :--- | :--- | :--- | :--- | :---: | :---: |
| **REQ-01** | التنقل الخماسي RTL ومنع السحب الجانبي واستعادة السياق | **منفذ ومتكامل وظيفيًا** | [`main_navigation_shell.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/main_navigation_shell.dart#L285-L355) (`NavigationBar`/`NavigationRail` بالترتيب المعتمد)، `NeverScrollableScrollPhysics` في التبويبات، `NavigationRestoreService`. | `2e0754c` | مغلق (G1) |
| **REQ-02** | الهوية البصرية الموحدة والاتجاه RTL/BiDi | **منفذ ومتكامل وظيفيًا** | [`theme.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/theme.dart)، [`group1_final_ux_test.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/group1_final_ux_test.dart) (`7/7` اختبارات). | `2e0754c` | مغلق (G1) |
| **REQ-03** | الهوية الأساسية للاعب (`UID`، `internal_player_id`، المملكة، الحدود، ماكس) | **منفذ جزئيًا** | [`player_profile.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/player_profile.dart)، [`player_castle_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_castle_section.dart). آلية تعارض `UID` على السحابة تحتاج تحقق Staging؛ حدود النسر/النجومية/الأختام/المقام تنتظر اعتماد نطاقاتها الدقيقة. | `2e0754c` | G3 / G4 + قرار مفتوح |
| **REQ-04** | تصنيفات بيانات اللاعب والحقيبة (`PlayerInventoryCatalog`) | **منفذ جزئيًا** | [`player_inventory_catalog.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/player_inventory_catalog.dart) (`SafePlayerFieldType`, `InventoryFieldSpec`, `PlayerInventoryCatalog`)، [`player_inventory_catalog_card.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_inventory_catalog_card.dart). محفوظة محلياً في `customFields['inventory_catalog']`؛ لا دليل على ربطها السحابي الكامل أو بالحاسبات بعد، وتحتاج حسم `OD-01`. | `2e0754c` | G3 + `OD-01` |
| **REQ-05** | الموارد السبعة، الشريط مقابل الحقيبة، الصناديق، والصفر (`Null ≠ 0`) | **منفذ جزئيًا** | [`player_resources_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_resources_section.dart)، [`ResourceBalance`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/models/player_profile.dart#L86). توجد عيوب G1 المحددة (`G1-FIX-01..05`)، و`ResourceBalance` يستخدم `double` غير nullable، وفئات الصناديق والتقريب تنتظر `#2` و`#3`. | `2e0754c` | G1-Fix / G3 + `#2,#3` |
| **REQ-06** | التسريعات، المضاعفات، إعدادات العرض، التصفير، والسجلات | **منفذ جزئيًا** | [`player_speedups_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_speedups_section.dart)، `SpeedupConsumptionRepository`، [`speedup_consumption_repository_test.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/speedup_consumption_repository_test.dart). يحتاج معالجة إخفاء الصفر (`> 0`)، وحسم سياسة التصفير والاحتفاظ (`#4`). | `2e0754c` | G1-Fix / G3 + `#4` |
| **REQ-07** | الجيش وحالاته (قلعة/علاج/مسيرة) والتفصيلي مقابل الجدول الشامل | **منفذ ومتكامل وظيفيًا** | [`player_army_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_army_section.dart) يدعم التبديل بين التفصيلي والجدول الشامل من نفس المصدر، وحالات الجيش، والمضاعفات الصحيحة. | `2e0754c` | مغلق (G1) |
| **REQ-08** | النيزك والتدريع المستقل (`PendingArmorService`) | **منفذ جزئيًا** | [`pending_armor_service.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/services/pending_armor_service.dart)، [`player_army_section.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/profile/widgets/player_army_section.dart#L800)، [`TrainingCalculatorEngine.assertTrainableTier`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_engine.dart#L230). يتطلب تأكيد المالك لقواعد توقيت خصم التدريع المخزن (تجهيز ثم اعتماد) قبل أي تعديل. | `2e0754c` | G3 + قرار مفتوح |
| **REQ-09** | نظام جداول التطوير وإصداراتها (`evolution_table_versions`) | **منفذ جزئيًا** | [`evolution_table_repository.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/services/evolution_table_repository.dart) (`publishTableVersion`)، [`supabase_evolution_table_repository.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/services/supabase_evolution_table_repository.dart)، [`20261130000001_evolution_table_versions_and_sync.sql`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261130000001_evolution_table_versions_and_sync.sql). البنية والترحيلات موجودة، لكن `OwnerDashboardScreen` لا يستدعي `publishTableVersion` بعد (يملك 3 تبويبات فقط). | `2e0754c` | G2 / G3 |
| **REQ-10** | واجهة Owner المبسطة لإنشاء/معاينة/اعتماد/نشر/أرشفة جدول رقمي | **غير منفذ** | [`owner_dashboard_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/screens/owner_dashboard_screen.dart#L92) يحتوي 3 تبويبات فقط (`الممالك`, `المستخدمون`, `التدقيق`) دون تبويب إدارة جداول التطوير. (الأرشيف القديم يحتوي مسودة `owner_evolution_management_screen.dart` غير مفعلة). | `2e0754c` | G2 |
| **REQ-11** | ملفات الخبراء والمشاهير والجداول المنسوبة إليهم | **موجود كنموذج أو بنية غير مرتبطة ببقية النظام** | [`expert_evolution_models.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/models/expert_evolution_models.dart#L32-L65) (`ExpertProfile`, `ExpertEvolutionTableRef`). لا يوجد أي استدعاء لها في `lib/`؛ مذكورة فقط في [`phase5_extensible_architecture_foundation_test.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/phase5_extensible_architecture_foundation_test.dart). | `2e0754c` | G3 |
| **REQ-12** | ربط مخزون اللاعب بحاسبات التطوير (`EvolutionPlayerBindingSpec`) | **موجود كنموذج أو بنية غير مرتبطة ببقية النظام** | [`expert_evolution_models.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/models/expert_evolution_models.dart#L32-L115) (`EvolutionPlayerBindingSpec`, `EvolutionInventoryReachabilityEngine`). غير مستدعاة في `EvolutionCalculatorScreen` أو `PlayerInventoryCatalog`. | `2e0754c` | G3 |
| **REQ-13** | حاسبة التطوير والخصومات وحفظ الإصدار في السجل | **منفذ جزئيًا** | [`evolution_calculator_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/evolution_calculator_screen.dart)، [`evolution_calculation_service.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/evolution/services/evolution_calculation_service.dart)، [`evolution_tables_and_calculator_test.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/evolution_tables_and_calculator_test.dart). يعمل محلياً؛ حفظ الإصدار عند تحديث الجدول يحتاج حسم `#11`. | `2e0754c` | G3 + `#11` |
| **REQ-14** | معدلات وحاسبة التدريب وسحب المخزون (قراءة فقط) | **منفذ جزئيًا** | [`training_calculator_engine.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_engine.dart)، [`training_calculator_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/training_calculator_screen.dart#L121) (`_pullStockFromPlayerProfile`, `TrainingRatesRepository`). رؤية "أسرع معدل في المملكة" تنتظر حسم `#7`. | `2e0754c` | G3 + `#7` |
| **REQ-15** | معدلات وحاسبة العلاج وعنق الزجاجة | **منفذ جزئيًا** | [`healing_calculator_engine.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/healing_calculator_engine.dart#L75-L140)، [`healing_calculator_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/healing_calculator_screen.dart#L83). يعمل بالمحرك النقي؛ بعض بيانات العتاد وأوضاع العلاج المتعددة تنتظر استكمال المالك، ورؤية الأسرع تنتظر `#7`. | `2e0754c` | G3 + `#7` |
| **REQ-16** | حاسبة المسيرة (`50%` و`25%` و`floor`) | **منفذ جزئيًا** | [`march_speedup_calculator_engine.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/march_speedup_calculator_engine.dart#L74-L84) (`floor` مطبّق)، [`march_speedup_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/calculators/screens/march_speedup_screen.dart). معيار "الخطة المثلى" في الوضع العكسي ينتظر `#5`. | `2e0754c` | G3 + `#5` |
| **REQ-17** | حاسبة الطاقة والوحوش وخبرة الأمير | **مؤجل** | نُقلت شاشة `monster_energy_screen.dart` إلى `archive_backup_20261205`؛ تنتظر اكتمال قواعد اللعبة وبيانات المالك. | `2e0754c` | Post-MVP |
| **REQ-18** | دورة حياة حرب الممالك (إنشاء، لقطة بداية، فترات، مراجعة، توريث) | **منفذ جزئيًا** | [`war_management_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/war_management_screen.dart)، [`war_repository.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/services/war_repository.dart)، [`offline_first_war_repository.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/services/offline_first_war_repository.dart)، [`war_stats_engine.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/war_stats_engine.dart). اختُبرت محلياً؛ تحتاج حسم `#8` و`#12` واختبار التزامن والسحابة في G3/G4. | `2e0754c` | G2 / G3 / G4 |
| **REQ-19** | ربط بيانات اللاعب بالحروب، حصة الحرب المستقلة، والتسوية الذرية | **منفذ جزئيًا** | [`WarInventoryAllocation`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/war_stats_engine.dart#L82)، [`20261124000000_war_settlement_lock_and_idempotency.sql`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261124000000_war_settlement_lock_and_idempotency.sql)، [`war_consumption_settlement_test.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/test/war_consumption_settlement_test.dart). آلية اعتماد التسوية ومنع التكرار تنتظر حسم `OD-02 / Q-36`. | `2e0754c` | G3 + `OD-02` |
| **REQ-20** | تتبع الخصوم، السوبر (`1h/16h`)، وأوضاع العلاج المختلطة | **منفذ جزئيًا** | [`opponent_tactical_alerts_card.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/widgets/opponent_tactical_alerts_card.dart)، [`super_ability_timer_widget.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/widgets/super_ability_timer_widget.dart)، [`WarStatsEngine`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/war_stats_engine.dart). قواعد المختلط والسوبر الجزئي تنتظر `OD-07`، والسيطرة التراكمية في 12 ساعة مؤجلة (`#6`). | `2e0754c` | G3 + `OD-07` |
| **REQ-21** | لوحات الأدوار الخمسة وتمايز Desktop vs Mobile للمنسق والمساعد | **منفذ جزئيًا** | [`coordinator_workspace_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/coordinator_workspace_screen.dart#L212) (`isWide >= 768`)، [`assistant_war_matrix_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/war/screens/assistant_war_matrix_screen.dart)، [`kingdom_owner_dashboard_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/kingdom/screens/kingdom_owner_dashboard_screen.dart)، [`owner_dashboard_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/owner/screens/owner_dashboard_screen.dart). تحتاج استكمال تجربة الجدول الكثيف على الكمبيوتر مقابل بطاقات الهاتف وقبول UX في G2. | `2e0754c` | G2 |
| **REQ-22** | نظام الصلاحيات (`RBAC`) ومشاركة البيانات (`Consent & Sharing`) | **منفذ جزئيًا** | [`rbac_models.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/rbac/models/rbac_models.dart)، [`permission_center_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/screens/permission_center_screen.dart)، [`20261204000002_phase2_share_grants_notifications_leaderboard.sql`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261204000002_phase2_share_grants_notifications_leaderboard.sql). البنية موجودة؛ سحب الموافقة أثناء الحرب (`#9`) ونقل المجموعة (`#10`) وإلزامية رؤية الجيش تحتاج حسماً، و`Assistant Coordinator` معتمد التسمية حديثاً. | `2e0754c` | G2 / G3 + `#9,#10` |
| **REQ-23** | قابلية إضافة حقول وفئات وجداول وحاسبات جديدة | **منفذ جزئيًا** | [`dynamic_war_tables_service.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/services/dynamic_war_tables_service.dart)، [`dynamic_table_designer_screen.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/coordinator/screens/dynamic_table_designer_screen.dart)، [`unified_feature_service.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/features/services/unified_feature_service.dart)، [`20261130000003_feature_registry_and_evolution_targeting.sql`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/supabase/migrations/20261130000003_feature_registry_and_evolution_targeting.sql). تحتاج حسم `OD-05` (`Date/Time`) و`OD-06` (`schema_version`). | `2e0754c` | G3 + `OD-05,OD-06` |
| **REQ-24** | المصادقة الحقيقية (`Supabase Auth`)، الدعوات، `RLS`، التزامن، والأداء | **منفذ جزئيًا (معزول في Demo)** | [`supabase_auth_service.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/core/services/supabase_auth_service.dart)، [`auth_gate.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/widgets/auth_gate.dart)، [`login_rate_limiter_service.dart`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/lib/auth/services/login_rate_limiter_service.dart)، و43 ترحيل SQL. معطّل عمداً في `DEMO_MODE=true`؛ لم يُختبر حياً ضد Staging ولا تتوفر شهادة اختبارات حمل أو RLS حية بعد. | `2e0754c` | G4 |

---

## 3. فحص فصل الشاشات مقابل وحدة مصدر الحقيقة (البند 5)

- **المحقق في الكود:**
  - `PlayerProfile` + `LocalPlayerProfileRepository` + `CloudDataSyncService` تمثل مصدر بيانات اللاعب، بينما `TrainingCalculatorScreen` و`HealingCalculatorScreen` يسحبان منه للقراءة فقط (`_pullStockFromPlayerProfile`).
  - `DynamicWarTablesService.instance` مشترك بين `DynamicTableDesignerScreen` و`UnifiedWarService` و`WarOverviewTabPart`.
  - `PendingArmorService.instance` مفصول عن `PlayerArmySection` التدريبي ولا يعدّل `Armored`/`Super12` إلا بالاعتماد.
- **نقاط انتباه تمنع الازدواج مستقبلاً:**
  - **ملاحظة 1:** `PlayerInventoryCatalogCard` مستدعاة في شاشتين (`PlayerProfileScreen` و`PlayerCastleSection`) — يجب إبقاء موضع واحد أو شاشة واحدة لئلا تتكرر حالة التحرير.
  - **ملاحظة 2:** `EvolutionInventoryReachabilityEngine` (`expert_evolution_models.dart`) منفصل عن `EvolutionCalculationService` (`evolution_calculation_service.dart`)؛ عند التفعيل في G3 يجب توحيدهما أو ربطهما دون تكرار منطق الخصم والتكلفة.
  - **ملاحظة 3:** `UnifiedFeatureService` (2413 سطراً) و`war_repository` (3640 سطراً) يعملان كمصدر حقيقة مركزي؛ يُمنع إنشاء أي registry ثانٍ أو repository بديل موازٍ.

---

## 4. سجل المتطلبات المؤجلة (Post-MVP)

| المعرف | المتطلب المؤجل | الاعتماديات | التوقيت / شرط التفعيل المناسب |
| :--- | :--- | :--- | :--- |
| **DEF-01** | مساعد المملكة متعدد القلاع (`Kingdom Assistant` / `Farms`) | إغلاق عزل المملكة الواحدة وثبات الصلاحيات في G4 | Post-MVP بعد استقرار MVP لمملكة واحدة (`CF-03` / `D-112`). |
| **DEF-02** | اللاعب الخارجي، اللاعب المؤقت، لاعب التعزيز، ومنسق المنارة/الحشد المتخصص | استكمال دورة حياة حرب الممالك والـ RLS في G4 | Post-MVP عند فتح الحروب متعددة الممالك. |
| **DEF-03** | الحروب غير الممالك (الأسطوري 12س، السحاب 4س، الصحراء 2س، الهرم 1س، المجد، القصر والأطلال) والسيطرة التراكمية (`#6`) | تزويد قواعد اللعبة الرسمية لكل حرب من صاحب المشروع + استقرار حرب الممالك | Post-MVP (تُحفظ بنية `WarCategory` و`war_feature_configs` دون فرض قواعد غير مثبتة). |
| **DEF-04** | حاسبة الطاقة والوحوش وخبرة الأمير | جداول خبرة الأمير ومعدلات الوحوش من صاحب المشروع | Post-MVP (`monster_energy_screen.dart` محفوظ في الأرشيف). |
| **DEF-05** | الحشود والتعزيز المتقدم، المؤقتات المتقدمة للمسيرة، تبديل النيزك الأسبوعي، المذهب | قواعد اللعبة التفصيلية من المالك | Post-MVP بعد تثبيت التدريع والمسيرة الأساسية. |
| **DEF-06** | الصناديق المخصصة غير المنشورة وبقية فئات الحقيبة غير المعرّفة | صور وفئات حقيقية معتمدة من المالك (`OD-01`) | تدريجياً عند توفر تعريف كل فئة. |
| **DEF-07** | تقارير الملاحظات والاعتراضات، المقارنات الشهرية المتقدمة، `OCR`، الذكاء الاصطناعي، السوق/المزادات/الدفع، التطبيق الأصلي | ثبات الويب في Staging وProduction + مراجعة سياسة الخصوصية والدفع | Post-MVP (`D-107`, `D-108`). |

---

## 5. سجل القرارات المفتوحة والتعارضات (المحدّث)

1. **ما حُسم في المرجع الجديد `INTIQAM_MASTER_PLAN_2026-12-26.md`:**
   - **حسم #1 / `CF-01`:** اعتماد مسمى **`Assistant Coordinator` (مساعد المنسق)** أساسياً في MVP، وتأجيل `Kingdom Assistant` (متعدد القلاع).
   - **حسم مقترح أولوية نشر الجداول:** رفع واجهة `Owner` المبسطة لإنشاء/معاينة/اعتماد/نشر وأرشفة جدول رقمي إلى **MVP (ضمن G2)** بدل تأجيلها، بانتظار موافقة المالك.
   - **تأكيد تصحيح الأمثلة الحسابية:** `50 × 30 دقيقة = 25 ساعة`، و`21 - 18.5 = 2.5 مليار` (نقص صافٍ)، و`1 حديد = 6 قمح/خشب`، و`1 فضة = 24 قمح/خشب = 4 حديد`.
2. **القرارات المانعة أو عالية الأثر المفتوحة (تنتظر حسم صاحب المشروع):**
   - **تعارض رؤية الجيش للمنسق:** هل هي إلزامية للمنسق أم تشترط موافقة اللاعب؟ (عالي الأثر — يؤثر على G2/G3).
   - **توقيت خصم التدريع المخزن (`PendingArmor`):** تأكيد خصم الموارد/التسريعات عند التجهيز وعدم خصم `Super12` أو زيادة `Armored` إلا عند الاعتماد الفعلي.
   - **القرار #2 و#3:** فئات صناديق الموارد (صور حقيقية + الآمن/غير الآمن) وقاعدة تقريب التوزيع 100%.
   - **القرار #4:** سياسة سجل التسريعات والتصفير والتراجع.
   - **القرار #5:** معيار «الخطة المثلى» في حاسبة المسيرة العكسية.
   - **القرار #7:** صلاحية رؤية «أسرع معدل في المملكة» وتأكيد القراءة فقط.
   - **القرار #8 و#12:** القفل التفاؤلي (`version`) عند التعديل المتزامن، والسماح بـ Offline Queue في الحروب أم اشتراط الاتصال المباشر.
   - **القرار #9 (`OP-07`) و#10:** أثر سحب موافقة اللاعب أثناء حرب جارية على الأرشيف، وأثر نقل اللاعب من مجموعة لأخرى على صلاحية المساعد.
   - **القرار #11:** بقاء تقارير الحاسبات التاريخية مرتبطة بإصدار الجدول `vN` وقت إنشائها.
   - **`OD-01` (`Q-34`):** عمق حقول الحقيبة والأبطال في MVP.
   - **`OD-02` (`Q-36`):** آلية تسوية استهلاك الحرب ومنع التكرار في `war_settlements`.
   - **`OD-05` و`OD-06`:** حقل `Date/Time` وتوافق `schema_version` في القوالب المخصصة.
   - **`OD-07`:** معادلة نمط العلاج المختلط وتفاصيل السوبر الجزئي والـ 16 ساعة.
   - **حسم سياسة المصادقة والاستعادة (G4):** البريد الوهمي محظور (`D-61`)، سياسة تعدد الجلسات، وضبط حد 10 محاولات/ساعة لتفادي قفل حسابات الآخرين.

---

## 6. توزيع الفجوات الفعلية المتبقية على `Group 2` و`Group 3` و`Group 4`

### Group 2: الإدارات والمنسق والمساعد وجداول المالك المبسطة
1. إغلاق العيوب الستة المتبقية من Group 1 (`G1-FIX-01..06`) في الموارد والصناديق وتسمية `قمح` والصفر وإزالة تكرار بطاقة الحقيبة.
2. استكمال وتجربة لوحات `Owner`، `Kingdom Owner`، `Coordinator`، و`Assistant Coordinator` على الهاتف والكمبيوتر (جدول كثيف مع تثبيت عمود اللاعب يميناً وإجماليات على الكمبيوتر مقابل بطاقات أولويات على الهاتف).
3. إضافة واجهة `Owner` المبسطة في `OwnerDashboardScreen` لإنشاء/معاينة/اعتماد/نشر/أرشفة جدول تطوير رقمي (استدعاء `publishTableVersion`) — إذا اعتمد المالك إدراجها في MVP.
4. تثبيت مسارات التفويض ومنع تجاوز الأدوار (حصر إنشاء الحرب بالمنسق، ومنع المنسق من إصدار الدعوات وفق `D-124`).

### Group 3: التكامل E2E، بيانات التطوير والخبراء، الصلاحيات الوظيفية، والتسويات
1. تفعيل `ExpertProfile` و`ExpertEvolutionTableRef` في مكتبة المحتوى (بطاقة خبير + بحث بالخبير/الجدول + عرض المصدر والإصدار).
2. ربط `EvolutionPlayerBindingSpec` و`EvolutionInventoryReachabilityEngine` بملف اللاعب وحاسبة التطوير (قراءة اختيارية بمصدر واضح + عدم تعديل الملف تلقائياً + حفظ `vN` في السجل).
3. إغلاق دورة الحرب الكاملة في التكامل (مسودة ← لقطة بداية ← فترات ← مراجعة ← تسوية ذرية غير قابلة للتكرار وفق `OD-02` ← أرشيف)، وحسم تعارض التعديلات (`#8`) وOffline (`#12`) وسحب الموافقة (`#9`).
4. التحقق من قابلية التوسع (`DynamicWarTablesService` و`PlayerInventoryCatalog`) وحفظ الدقة (`Null ≠ 0`) في الاختبارات التكاملية E2E.

### Group 4: بيئة Staging، المصادقة الحقيقية، RLS، الأداء، والاستعداد للإطلاق
1. تجهيز بيئة `Staging` منفصلة تماماً عن `Live` وعن `Demo Mode`، والتحقق من ترتيب الترحيلات الـ 43 (`Forward-only`).
2. إعادة تفعيل `Supabase Auth` (عبر تعطيل `DEMO_MODE`)، واختبار حسابات حقيقية للأدوار الخمسة في مملكتين مختلفتين.
3. اختبار `RLS` مباشرة من الخادم (رفض القراءة/الكتابة العابرة للممالك، `Explicit Deny`، حصص الدعوات بالتزامن، تعطيل الحساب، وسجل التدقيق `security_audit_log`).
4. اختبارات الحمل والأداء والـ Rate Limiting وسياسة النسخ والاسترداد، واستكمال متطلبات الخصوصية والشروط قبل أي إطلاق إنتاجي.

---

## 7. مراجعة مهارات المشروع الحالية (البند 10)
- توجد **10 مهارات مركّزة ونشطة** في `.agents/skills/` وموثقة في [`.project/SKILL_REGISTRY.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/.project/SKILL_REGISTRY.md):
  `product-requirements-and-change`, `ui-ux-design-system`, `arabic-rtl-and-responsive`, `flutter-architecture-and-state`, `data-tables-and-custom-templates`, `war-operations-and-coordinator-ux`, `supabase-postgres-and-data`, `auth-rbac-and-rls-security`, `testing-and-quality-gates`, `performance-and-operations`.
- **التقييم:** المنظومة تغطي جميع مجالات G2 وG3 وG4 دون حاجة لتثبيت أي مهارات جديدة أو إعادة بنائها؛ المطلوب فقط تفعيل الالتزام بها عملياً في مهام التنفيذ والتحقق عبر الاختبارات والصور.

---

## 8. ما تبقى للوصول إلى MVP قابل للاستخدام الحقيقي (بوابات القسم 18)
1. **حسم القرارات المانعة من صاحب المشروع** (خصوصاً: رؤية الجيش للمنسق، `#2`–`#5`، `#7`–`#12`، `OD-01`، `OD-02`، `OD-05`–`OD-07`، ونطاق جداول المالك في G2).
2. **إغلاق تصحيحات G1 الستة** ثم تنفيذ ومراجعة **G2** و**G3** و**G4** بالترتيب المعتمد.
3. **إثبات التشغيل الحي على Staging:** حسابات حقيقية في مملكتين، نجاح اختبارات RLS والعزل، قياس أداء بحمل تمثيلي، واجتياز `dart analyze` و`flutter test` والاختبار الفعلي على الهاتف والكمبيوتر قبل أي نشر Production.
