# FEATURES_MAP.md — الخريطة الهندسية الشاملة ومصفوفة التتبع للميزات

> **الإصدار:** 3.1.0 (نوفمبر 2026 — تضمين مراجعة أمان شاملة وإصلاحات P0)  
> **الارتباط بالمرجع المركزي:** يرتبط التتبع هنا بالمرجع المركزي الدائم للمنتج وتجربة المستخدم [docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/INTIQAM_PRODUCT_MASTER_SPEC.md) والقرارات الصريحة الأحدث في [DECISIONS_LOG.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/DECISIONS_LOG.md) (دون تجاوز قواعد الأمان والصلاحيات)، مع الحفاظ على جميع السجلات التاريخية دون حذف.
> **الحالة:** وثيقة معتمدة ومصدر الحقيقة للعلاقات الهندسية والتتبع الحي  
> **المبدأ الأساسي:** ربط الميزات بالمجالات الوظيفية الاثني عشر، وتتبع: الميزة ← الأدوار ← ملفات الكود ← الخدمات والمستودعات ← جداول قاعدة البيانات ← الـ Migrations ← الاختبارات المعتمدة ← حالة التنفيذ الحقيقية وفق سلم الحالات الثماني.

---

## 1. سلم تصنيف حالات الميزات المعتمد (8-Tier Status Ladder)

| الحالة (Status) | المعيار الهندسي الصريح | قاعدة التقييم الصارمة |
| :--- | :--- | :--- |
| **1. Implemented** | كود واجهة + منطق أعمال + تكامل حقيقي مع السحاب + RLS + اختبارات آلية بنجاح 100%. | لا تُمنح لمجرد وجود واجهة؛ يجب وجود دليل تكاملي واختبارات. |
| **2. Partially Implemented** | الواجهة والمنطق مكتملان ولكن الربط السحابي النهائي أو تدفقات الإقفال بانتظار التفعيل. | مثل المزامنة السحابية لمخزون القلعة وتوحيد مستودع الحروب. |
| **3. UI Only** | شاشة أو ويدجت بصرية مبنية ولكن بدون منطق أعمال حقيقي أو ربط بالبيانات. | مثل بطاقات المعاينة الاستعراضية القديمة. |
| **4. Local Only** | تعمل محلياً بنقاء 100% (Pure Dart Engine) مع تخزين محلي بالمتصفح، دون حاجة للسيرفر. | مثل الحاسبات التكتيكية ومحولات التسريعات وإعدادات العرض. |
| **5. Backend Pending** | النماذج ومنطق العميل مكتمل، مع وجود ملفات Migration محلية تنتظر التطبيق والتحقق على خادم Supabase الحي. | مثل جداول التطوير السحابية وقفل تسوية استهلاك الحروب. |
| **6. Planned** | متطلب أساسي معتمد ضمن نطاق الـ MVP وينتظر التنفيذ في مرحلته المحددة. | معتمد في [docs/product/IMPLEMENTATION_PLAN.md](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/IMPLEMENTATION_PLAN.md). |
| **7. Deferred** | ميزة مفيدة تم تأجيلها صراحة بقرار المالك المعتمد لما بعد MVP لتسريع الإطلاق. | مثل المزادات وبوابات الدفع (D-107)، ونظام المعرفة المتقدم والـ OCR (D-108). |
| **8. Future Vision** | فكرة استراتيجية وتجارية طويلة الأجل تتطلب بنية تحتية مستقلة وقياساً لتكاليف التشغيل. | مثل مشاركة البيانات المباشرة P2P، وتداول القلاع، واللغات المتعددة. |

---

## 2. المجالات الوظيفية الاثنا عشر (The 12 Functional Domains)

```mermaid
graph TD
    subgraph Core_Identity [1. الهوية والممالك]
        D1[المجال 1: المصادقة والحسابات] --> D2[المجال 2: الممالك وتعدد القلاع]
    end

    subgraph Player_Ecosystem [2. بيانات اللاعب والعتاد]
        D2 --> D3[المجال 3: ملف القلعة والمخزون]
        D3 --> D4[المجال 4: التسريعات والموارد]
    end

    subgraph Calculators_Evolution [3. الحاسبات وجداول التطوير]
        D4 --> D5[المجال 5: الحاسبات التكتيكية النقية]
        D6[المجال 6: جداول التطوير وتيتان 300] --> D5
    end

    subgraph War_Operations [4. منظومة الحروب والتسوية]
        D3 -.->|Snapshot| D7[المجال 7: إدارة الحروب والفترات]
        D7 --> D8[المجال 8: تسوية استهلاك الحرب]
        D7 --> D9[المجال 9: مساحة عمل المنسق والإدخال بالنيابة]
    end

    subgraph System_Services [5. الخدمات العامة والمستقبلية]
        D10[المجال 10: سجل التدقيق الأمني والإشعارات]
        D11[المجال 11: المعرفة والبحث المتقدم]
        D12[المجال 12: المزادات والخدمات التجارية]
    end

    D1 -.-> D10
    D7 -.-> D10
```

---

### المجال 1: المصادقة وإدارة الحسابات والجلسات (Authentication & Account Management)
* **المستخدمون والأدوار:** مالك النظام (`owner`)، مالك المملكة (`kingdom_owner`)، المنسق (`coordinator`)، اللاعب (`player`).
* **الوظيفة والـ Workflow:** تسجيل الدخول، التحقق، قائمة الانتظار والاعتماد الإداري، استهلاك رموز الدعوة والربط السريع، ومحدد معدل الدخول (Rate Limiting).
* **ملفات الكود الفعلية:**
  - `lib/auth/screens/supabase_auth_screen.dart`
  - `lib/auth/widgets/auth_gate.dart`
  - `lib/auth/widgets/account_switcher_dialog.dart`
  - `lib/core/widgets/app_logout_dialog.dart`
* **الخدمات والمستودعات:**
  - `lib/core/services/supabase_auth_service.dart`
  - `lib/core/services/account_manager_service.dart`
  - `lib/core/services/session_lifecycle_service.dart`
  - `lib/auth/services/login_rate_limiter_service.dart`
  - `lib/auth/services/kingdom_approval_service.dart`
* **جداول قاعدة البيانات:** `auth.users`, `public.profiles`, `public.user_roles`, `public.kingdom_join_requests`.
* **Migrations المرتبطة:**
  - `supabase/migrations/20261012000000_consolidated_core_setup.sql`
  - `supabase/migrations/20261013000002_coordinator_linking_and_transfer.sql`
* **الاختبارات الموجودة:**
  - `test/auth_gate_and_startup_flow_test.dart`
  - `test/account_manager_and_session_lifecycle_test.dart`
  - `test/login_rate_limiter_service_test.dart`
  - `test/supabase_auth_integration_test.dart`
  - `test/user_partitioned_storage_and_account_switch_test.dart`
* **النواقص والاعتماديات:** فحص التوجيه مع حسابات متعددة حقيقية على Supabase الحي دون Mocks.
* **حالة التنفيذ الحقيقية:** **Implemented**.

---

### المجال 2: إدارة الممالك وتعدد القلاع وعزل الصلاحيات (Kingdom & Castle Management)
* **المستخدمون والأدوار:** مالك النظام، مالك المملكة، المنسق، اللاعب.
* **الوظيفة والـ Workflow:** إدارة الممالك، طلبات الانضمام، عزل الممالك (Multi-Kingdom Isolation)، إدارة القلعة الرئيسية وقلاع المزارع (`Farms`).
* **ملفات الكود الفعلية:**
  - `lib/kingdom/models/kingdom_models.dart`
  - `lib/kingdom/widgets/kingdom_selector_widget.dart`
* **الخدمات والمستودعات:**
  - `lib/kingdom/services/active_kingdom_service.dart`
  - `lib/core/services/storage_scope_resolver.dart`
* **جداول قاعدة البيانات:** `public.kingdoms`, `public.kingdom_join_requests`, `public.kingdom_memberships`, `public.player_castles`.
* **Migrations المرتبطة:** `supabase/migrations/20261012000000_consolidated_core_setup.sql`.
* **الاختبارات الموجودة:**
  - `test/kingdom_approval_and_codes_test.dart`
  - `test/multi_kingdom_architecture_test.dart`
* **النواقص والاعتماديات:**
  1. تحرير قيد فرادة المستخدم `UNIQUE(user_id)` في `player_castles` لتمكين القلعة والمزرعة وإضافة `is_primary`.
  2. سد ثغرة العزل في سياسات الحروب بإلغاء `OR kingdom_id IS NULL`.
* **حالة التنفيذ الحقيقية:** **Partially Implemented**.

---

### المجال 3: ملف اللاعب ومخزون القلعة والخصوصية (Player Profile & Tactical Inventory)
* **المستخدمون والأدوار:** اللاعب (إدارة كاملة)، المنسق (قراءة اللقطات العسكرية والمشتركة فقط دون البيانات الخاصة).
* **الوظيفة والـ Workflow:** إدخال مستويات القلعة والأمير والمجد والقوة، حفظ مخزون القوات والموارد والتسريعات محلياً كأصل افتراضي، شارات حفظ ومزامنة مرئية، المزامنة السحابية الاختيارية، وتصدير لقطات تكتيكية مستقلة للمنسق بموافقة ومراجعة صريحة.
* **ملفات الكود الفعلية:**
  - `lib/profile/models/player_profile.dart`
  - `lib/profile/models/player_shared_snapshots.dart`
  - `lib/coordinator/models/data_request_models.dart`
  - `lib/profile/screens/player_profile_screen.dart`
  - `lib/profile/screens/resource_boxes_screen.dart`
  - `lib/profile/screens/backup_restore_screen.dart`
* **الخدمات والمستودعات:**
  - `lib/profile/services/player_profile_repository.dart`
  - `lib/profile/services/player_coordinator_sharing_service.dart`
  - `lib/coordinator/services/data_request_repository.dart`
  - `lib/profile/services/speedup_consumption_repository.dart`
  - `lib/core/services/local_backup_service.dart`
  - `lib/core/services/cloud_data_sync_service.dart`
* **جداول قاعدة البيانات:** `public.player_castles` (حقول JSONB: `troops`, `resources`, `speedups`), `public.coordinator_army_records`, `public.coordinator_data_responses`.
* **Migrations المرتبطة:** `supabase/migrations/20261012000000_consolidated_core_setup.sql`, `supabase/migrations/20261126000001_coordinator_data_requests_and_responses.sql`.
* **الاختبارات الموجودة:**
  - `test/phase3_multirole_workflow_and_requests_test.dart`
  - `test/phase2_player_experience_and_sharing_test.dart`
  - `test/phase1_source_of_truth_and_sync_test.dart`
  - `test/player_profile_test.dart`
  - `test/expanded_player_data_test.dart`
  - `test/resource_boxes_screen_test.dart`
  - `test/local_backup_service_test.dart`
* **النواقص والاعتماديات:** مكتمل ومختبر بالكامل بنسبة 100% (المرحلتان 2 و 3 من MVP).
* **حالة التنفيذ الحقيقية:** **Implemented**.

---

### المجال 4: نظام التسريعات والموارد والصناديق (Speedups, Resources & Boxes)
* **المستخدمون والأدوار:** اللاعب.
* **الوظيفة والـ Workflow:** توحيد وحدات التسريع (دقائق/ساعات)، إدخال المضاعفات (+1, +10, +100)، صناديق 99,999، التحويل الدقيق للساعات، وتغذية حاسبات العلاج والتدريب ومحول التسريعات بأرصدة القلعة مباشرة.
* **ملفات الكود الفعلية:**
  - `lib/profile/models/resource_boxes_and_speedups.dart`
  - `lib/calculators/speedup_converter_engine.dart`
  - `lib/calculators/screens/speedup_converter_screen.dart`
* **الخدمات والمستودعات:**
  - `lib/profile/services/speedup_consumption_repository.dart`
  - `lib/profile/services/player_coordinator_sharing_service.dart`
* **جداول قاعدة البيانات:** التخزين المحلي + `public.player_castles` (حقول JSONB).
* **Migrations المرتبطة:** `20261012000000_consolidated_core_setup.sql`.
* **الاختبارات الموجودة:**
  - `test/phase2_player_experience_and_sharing_test.dart`
  - `test/speedup_converter_screen_test.dart`
  - `test/speedup_consumption_repository_test.dart`
  - `test/phase_1_2_templates_boxes_test.dart`
* **النواقص والاعتماديات:** تم ربط زر "سحب الأرصدة من القلعة" بنجاح في واجهات التدريب والعلاج ومحول التسريعات.
* **حالة التنفيذ الحقيقية:** **Implemented**.

---

### المجال 5: الحاسبات التكتيكية النقية (Pure Tactical Calculators)
* **المستخدمون والأدوار:** اللاعب، المنسق.
* **الوظيفة والـ Workflow:** خمس حاسبات تكتيكية مستقلة تعمل بمحركات Dart نقية 100% في المتصفح مع التكامل المحلي مع مخزون القلعة:
  1. حاسبة التدريب وحساب عنق الزجاجة والخصومات مع سحب أعداد الجيش والموارد والتسريعات.
  2. حاسبة العلاج والمستشفى وعملات المجد وتوزيع التسريعات مع سحب الأرصدة مباشرة.
  3. حاسبة سرعة المسيرات وحساب التقريب لأسفل.
  4. حاسبة طاقة الوحوش وتوزيع الضربات وخبرة الأمير.
  5. محول التسريعات وخوارزمية التوزيع الجشع مع سحب أرصدة فئات التسريعات الـ10.
* **ملفات الكود الفعلية:**
  - `lib/calculators/training_calculator_engine.dart`
  - `lib/calculators/healing_calculator_engine.dart`
  - `lib/calculators/march_speedup_calculator_engine.dart`
  - `lib/calculators/monster_energy_calculator_engine.dart`
  - `lib/calculators/speedup_converter_engine.dart`
  - شاشات الحاسبات في `lib/calculators/screens/` و `lib/calculators/training_calculator_screen.dart`
* **الخدمات والمستودعات:** `lib/calculators/services/calculation_record_repository.dart`.
* **جداول قاعدة البيانات:** التخزين المحلي بالمتصفح (`SharedPreferences`).
* **Migrations المرتبطة:** لا توجد (محركات نقية تعمل على العميل).
* **الاختبارات الموجودة:**
  - `test/phase2_player_experience_and_sharing_test.dart`
  - `test/training_calculator_engine_test.dart`
  - `test/healing_calculator_screen_test.dart`
  - `test/military_engines_test.dart`
  - `test/calculation_record_repository_test.dart`
* **النواقص والاعتماديات:** مكتمل ومختبر بالكامل كحاسبات مستقلة ومرتبطة بمخزون القلعة.
* **حالة التنفيذ الحقيقية:** **Implemented**.

---

### المجال 6: جداول التطوير وتيتان 300 (Evolution Tables & Titan 300)
* **المستخدمون والأدوار:** مالك النظام (`owner` للتحرير والنشر)، اللاعب (`player` للاستعراض والحساب).
* **الوظيفة والـ Workflow:** تحرير وإدارة جداول التطوير، استيراد وتوليد جدول المارد 300 بموارده المفصلية واللهب، النشر السحابي، والحساب التراكمي والعكسي (Reachable Level).
* **ملفات الكود الفعلية:**
  - `lib/evolution/models/evolution_table_models.dart` (`EvolutionTable`, `EvolutionTableVersion`, `EvolutionTableStatus.archived`)
  - `lib/owner/screens/evolution_table_editor_screen.dart`
  - `lib/owner/screens/owner_evolution_management_screen.dart` (المعاينة، سجل الإصدارات، النشر، والأرشفة)
  - `lib/calculators/screens/evolution_calculator_screen.dart` (عرض الإصدار المنشور الثابت `vN`)
* **الخدمات والمستودعات:**
  - `lib/evolution/services/evolution_calculation_service.dart`
  - `lib/evolution/services/titan_300_json_importer.dart`
  - `lib/evolution/services/evolution_table_repository.dart` (`LocalEvolutionTableRepository`, `OfflineFirstEvolutionTableRepository`)
  - `lib/evolution/services/supabase_evolution_table_repository.dart`
* **جداول قاعدة البيانات:** `public.evolution_categories`, `public.evolution_tables`, `public.evolution_table_versions`.
* **Migrations المرتبطة:**
  - `supabase/migrations/20261126000000_evolution_tables_cloud_schema_and_rls.sql` (محلي غير مطبق على Supabase الحي بعد)
  - `supabase/migrations/20261130000001_evolution_table_versions_and_sync.sql` (محلي غير مطبق على Supabase الحي بعد)
* **الاختبارات الموجودة:**
  - `test/evolution_tables_versioning_and_sync_e2e_test.dart`
  - `test/evolution_tables_and_calculator_test.dart`
  - `test/titan_300_evolution_and_discount_test.dart`
  - `test/dynamic_evolution_and_custom_tables_test.dart`
  - `test/evolution_table_deep_integration_test.dart`
* **النواقص والاعتماديات:** تطبيق ملفي Migration المحليين على Supabase الحي بموافقة المالك الصريحة. تم عزل المسودات عن الإصدارات المنشورة وحذف `callerRole` وربط `OfflineFirstEvolutionTableRepository` في الواجهات (D-119).
* **حالة التنفيذ الحقيقية:** **Backend Pending** (مكتمل محلياً وتطبيقياً؛ بانتظار تطبيق SQL الحي).

---

### المجال 7: إدارة الحروب وفترات الإدخال والتزامن (War Management & Intervals)
* **المستخدمون والأدوار:** المنسق، مساعد المنسق، اللاعب.
* **الوظيفة والـ Workflow:** إنشاء المعركة، إعداد فترات الإدخال (`war_intervals`)، واجهة إدخال اللاعب الموجهة (`PlayerWarView`)، تسجيل لقطات الجيش، والقفل التفاؤلي (`version`).
* **ملفات الكود الفعلية:**
  - `lib/war/models/war_models.dart` (`WarStatus`, `IntervalStatus`, `EntryReviewStatus`)
  - `lib/war/screens/war_management_screen.dart`
  - `lib/war/widgets/coordinator_review_queue_panel.dart`
  - `lib/war/widgets/player_war_view.dart`
  - `lib/war/war_stats_engine.dart`
* **الخدمات والمستودعات:**
  - `lib/war/services/war_repository.dart`
  - `lib/war/services/supabase_war_repository.dart`
  - `lib/war/services/offline_first_war_repository.dart`
* **جداول قاعدة البيانات:** `public.wars`, `public.war_intervals`, `public.war_participants`, `public.war_entries`, `public.war_categories`, `public.coordinator_audit_logs`.
* **Migrations المرتبطة:**
  - `20261012000000_consolidated_core_setup.sql`
  - `20261013000001_fix_wars_rls_and_delegated_approval.sql`
  - `20261029000000_wars_two_way_sync_schema.sql`
  - `20261029000001_player_inputs_and_approval_workflow.sql`
  - `20261129000000_remove_wars_null_kingdom_rls_bypass.sql` (سد ثغرة `kingdom_id IS NULL` - محلي، بانتظار الاعتماد الحي)
  - `20261130000000_wars_complete_lifecycle_schema_and_rls.sql` (مراجعة/رفض/أرشفة/تدقيق/تكرار منع الإدخال - محلي، بانتظار الاعتماد الحي)
* **الاختبارات الموجودة:**
  - `test/war_full_lifecycle_workspace_e2e_test.dart`
  - `test/phase4_multirole_end_to_end_integration_test.dart`
  - `test/war_creation_and_participant_linking_test.dart`
  - `test/player_entry_lifecycle_e2e_test.dart`
  - `test/war_management_screen_test.dart`
  - `test/optimistic_locking_and_utc_sync_test.dart`
  - `test/war_sync_contracts_and_compatibility_test.dart`
  - `test/rbac_role_guard_and_isolation_test.dart`
* **النواقص والاعتماديات:** تنفيذ الـ Migrations المحلية (`20261129000000`, `20261130000000`) على Supabase الحي بموافقة المالك وتفكيك ما تبقى من تبويبات `war_management_screen.dart`. **تم إغلاق ثغرات `callerRole` و`cacheRemoteWar`، وفصل مساحة عمل مراجعة المنسق (`CoordinatorReviewQueuePanel`) وقفل إدخال اللاعب المعتمد وإصلاح `kingdom_number` في `SupabaseWarRepository` وعزل القراءة عبر الممالك (`D-114`, `D-115`, `D-118`).**
* **حالة التنفيذ الحقيقية:** **Backend Pending** (مكتمل تطبيقياً ومحلياً 100%؛ ينتظر تطبيق SQL الحي).

---

### المجال 8: تسوية استهلاك الحرب والعمليات الذرية (War Settlement & Consumption Lock)
* **المستخدمون والأدوار:** المنسق، مالك المملكة.
* **الوظيفة والـ Workflow:** تنفيذ التسوية النهائية للمعركة، منع الخصم المزدوج (Idempotency)، قفل المعركة نهائياً ضد أي تعديل، وتسجيل الحركة في سجل التدقيق.
* **ملفات الكود الفعلية:**
  - `lib/war/models/war_models.dart`
  - `lib/war/war_stats_engine.dart`
  - `lib/war/services/war_repository.dart`
* **الخدمات والمستودعات:** `lib/profile/services/speedup_consumption_repository.dart`.
* **جداول قاعدة البيانات:** `public.war_settlements`.
* **Migrations المرتبطة:** `supabase/migrations/20261124000000_war_settlement_lock_and_idempotency.sql` (محلي غير مطبق على Supabase الحي بعد).
* **الاختبارات الموجودة:**
  - `test/war_consumption_settlement_test.dart`
  - `test/war_consumption_settlement_ui_test.dart`
* **النواقص والاعتماديات:** اعتماد آلية استهلاك الحرب من المالك (Q-36) وتطبيق الـ Migration على Supabase الحي.
* **حالة التنفيذ الحقيقية:** **Backend Pending**.

---

### المجال 9: مساحة عمل المنسق ولوحة قيادة المملكة وطلبات البيانات (Coordinator Workspace, Kingdom Dashboard & Data Requests)
* **المستخدمون والأدوار:** مالك المملكة، المنسق، مساعد المنسق.
* **الوظيفة والـ Workflow:** متابعة لاعبي المملكة، تدقيق إدخالات وسجلات الجيوش المشتركة، مصفوفة الحرب التكتيكية، الإدخال بالنيابة (`input_on_behalf`)، إدارة وتعيين المنسقين من لوحة تحكم مالك المملكة، وإدارة دورة حياة طلبات البيانات المحددة عبر 3 أنواع ثابتة (`armyFormations`، `speedupsBalance`، `resourcesAndHospital`) وتجميع استجابات اللاعبين في جدول موحد مدعوم ببطاقات KPIs.
* **ملفات الكود الفعلية:**
  - `lib/coordinator/models/coordinator_army_models.dart`
  - `lib/coordinator/models/data_request_models.dart`
  - `lib/coordinator/screens/coordinator_admin_panel.dart`
  - `lib/coordinator/screens/coordinator_army_screen.dart`
  - `lib/coordinator/screens/coordinator_data_requests_screen.dart`
  - `lib/coordinator/widgets/coordinator_data_requests_panel.dart`
  - `lib/kingdom/screens/kingdom_owner_dashboard_screen.dart`
  - `lib/war/screens/assistant_war_matrix_screen.dart`
* **الخدمات والمستودعات:**
  - `lib/coordinator/services/coordinator_army_repository.dart`
  - `lib/coordinator/services/data_request_repository.dart`
  - `lib/profile/services/player_coordinator_sharing_service.dart`
* **جداول قاعدة البيانات:** `public.war_entries`, `public.profiles`, `public.user_roles`, `public.coordinator_data_requests`, `public.coordinator_data_responses`, `public.coordinator_army_records`.
* **Migrations المرتبطة:**
  - `20261012000000_consolidated_core_setup.sql`
  - `20261013000000_unify_assistant_permissions.sql`
  - `20261126000001_coordinator_data_requests_and_responses.sql`
  - **`20261129000001_coordinator_army_player_self_share_rls.sql` (مشاركة اللاعب عبر Sharing Service فقط - محلي، بانتظار الاعتماد الحي)**
* **الاختبارات الموجودة:**
  - `test/phase3_multirole_workflow_and_requests_test.dart`
  - `test/coordinator_admin_and_permissions_test.dart`
  - `test/coordinator_army_test.dart`
  - `test/assistant_war_matrix_test.dart`
* **النواقص والاعتماديات:** تطبيق ملف الترحيل السحابي على Supabase الحي عند توفر البيئة. **تم حصر مشاركة اللاعب في `PlayerCoordinatorSharingService` فقط وعزل `CoordinatorArmyRepository` عن كتابات اللاعب/المالك (D-116).**
* **حالة التنفيذ الحقيقية:** **Implemented**.

---

### المجال 10: سجل التدقيق الأمني والإشعارات (Security Audit & Notifications)
* **المستخدمون والأدوار:** مالك النظام، مشغلات النظام التلقائية.
* **الوظيفة والـ Workflow:** توثيق العمليات الحساسة في سجل دائم غير قابل للمحو (`Append-Only`) يشمل: تغيير الأدوار، اعتماد الحسابات، استرداد رموز الربط، نشر الجداول، وتسوية الحروب.
* **ملفات الكود الفعلية:**
  - `lib/notifications/models/app_notification_model.dart`
  - `lib/rbac/models/rbac_models.dart`
  - `lib/notifications/screens/notification_center_screen.dart`
* **الخدمات والمستودعات:**
  - `lib/notifications/services/notification_service.dart`
  - `lib/rbac/services/audit_repository.dart`
* **جداول قاعدة البيانات:** `public.security_audit_log`, `public.notifications`.
* **Migrations المرتبطة:** `20261012000000_consolidated_core_setup.sql`.
* **الاختبارات الموجودة:**
  - `test/notification_center_test.dart`
  - `test/rbac_and_audit_test.dart`
  - `test/rbac_role_guard_and_isolation_test.dart`
* **النواقص والاعتماديات:** توسيع المشغلات لتسجيل أحداث تسوية الحروب.
* **حالة التنفيذ الحقيقية:** **Implemented**.

---

### المجال 11: المعرفة والبحث المتقدم واستخراج الوسائط (Knowledge, Search & OCR)
* **المستخدمون والأدوار:** مالك النظام، المستخدمون.
* **الوظيفة والـ Workflow:** البحث العربي الموحد والمطبع (تطبيع ليفل/ليفيل)، وتصنيف المقالات. العمليات المتقدمة كـ OCR ومسح الصور والرفع السحابي مؤجلة لما بعد MVP بقرار المالك (D-108).
* **ملفات الكود الفعلية:**
  - `lib/evolution/models/knowledge_base_models.dart`
  - `lib/evolution/screens/knowledge_library_screen.dart`
  - `lib/evolution/services/ocr_text_parser.dart`
* **الخدمات والمستودعات:** `lib/evolution/services/unified_knowledge_search_service.dart`.
* **جداول قاعدة البيانات:** `public.knowledge_items`, `public.knowledge_categories`.
* **Migrations المرتبطة:** `20261025000000_knowledge_library_cloud.sql`.
* **الاختبارات الموجودة:**
  - `test/knowledge_base_and_extraction_test.dart`
  - `test/ocr_and_table_management_test.dart`
* **النواقص والاعتماديات:** مؤجل لما بعد MVP بقرار المالك (D-108).
* **حالة التنفيذ الحقيقية:** **Deferred** (البحث المحلي ومحلل النصوص Local Only، والتخزين والرفع السحابي والـ OCR معطل ومؤجل Deferred).

---

### المجال 12: المزادات التكتيكية وسوق القلاع والخدمات التجارية (Marketplace & Tactical Auctions)
* **المستخدمون والأدوار:** مؤجل لما بعد MVP.
* **الوظيفة والـ Workflow:** مزادات الميزات التكتيكية أثناء الحروب، بوابات الدفع الإلكتروني، سوق القلاع وتداول الحسابات، وباقات VIP.
* **ملفات الكود الفعلية:**
  - `lib/auctions/models/auction_models.dart`
  - `lib/marketplace/models/castle_listing_model.dart`
  - `lib/vip/models/vip_tier_model.dart`
* **الخدمات والمستودعات:**
  - `lib/auctions/services/auction_service.dart`
  - `lib/vip/services/vip_service.dart`
* **جداول قاعدة البيانات:** مؤجلة (ليست ضمن جداول MVP).
* **Migrations المرتبطة:** لا توجد.
* **الاختبارات الموجودة:**
  - `test/tactical_auctions_test.dart`
  - `test/castle_marketplace_models_test.dart`
  - `test/vip_tiers_and_limits_test.dart`
* **النواقص والاعتماديات:** مؤجل بالكامل لما بعد MVP بقرار المالك المعتمد (D-107).
* **حالة التنفيذ الحقيقية:** **Deferred**.

---

## 3. مصفوفة تتبع المتطلبات والكود وقواعد البيانات والاختبارات

| الميزة الوظيفية | المجال | ملفات الكود الأساسية (UI / Logic / Repo) | جداول قاعدة البيانات | الاختبارات المعتمدة (من الـ 80 ملفاً) | حالة التنفيذ |
| :--- | :---: | :--- | :--- | :--- | :---: |
| **المصادقة ومحدد المعدل** | 1 | `lib/auth/screens/supabase_auth_screen.dart`<br>`lib/auth/services/login_rate_limiter_service.dart` | `auth.users`<br>`profiles` | `login_rate_limiter_service_test.dart`<br>`auth_gate_and_startup_flow_test.dart` | **Implemented** |
| **إدارة جلسات الحساب والتبديل** | 1 | `lib/core/services/account_manager_service.dart`<br>`lib/auth/widgets/account_switcher_dialog.dart` | `profiles` | `account_manager_and_session_lifecycle_test.dart`<br>`user_partitioned_storage_and_account_switch_test.dart` | **Implemented** |
| **عزل الممالك ورموز الانضمام** | 2 | `lib/kingdom/services/active_kingdom_service.dart`<br>`lib/kingdom/widgets/kingdom_selector_widget.dart` | `kingdoms`<br>`kingdom_join_requests` | `kingdom_approval_and_codes_test.dart`<br>`multi_kingdom_architecture_test.dart` | **Partially Implemented** |
| **مخزون القلعة والخصوصية** | 3 | `lib/profile/screens/player_profile_screen.dart`<br>`lib/profile/services/player_profile_repository.dart` | `player_castles` | `player_profile_test.dart`<br>`expanded_player_data_test.dart` | **Partially Implemented** |
| **صناديق 99,999 والتسريعات** | 4 | `lib/profile/screens/resource_boxes_screen.dart`<br>`lib/profile/models/resource_boxes_and_speedups.dart` | Local / `player_castles` | `resource_boxes_screen_test.dart`<br>`phase_1_2_templates_boxes_test.dart` | **Implemented** |
| **محول وحدات التسريع** | 4 | `lib/calculators/screens/speedup_converter_screen.dart`<br>`lib/calculators/speedup_converter_engine.dart` | Local Storage | `speedup_converter_screen_test.dart` | **Implemented** |
| **حاسبة التدريب وعنق الزجاجة** | 5 | `lib/calculators/training_calculator_screen.dart`<br>`lib/calculators/training_calculator_engine.dart` | Local Storage | `training_calculator_engine_test.dart`<br>`ui_02_training_enhancements_test.dart` | **Implemented** |
| **حاسبة العلاج والمستشفى** | 5 | `lib/calculators/screens/healing_calculator_screen.dart`<br>`lib/calculators/healing_calculator_engine.dart` | Local Storage | `healing_calculator_screen_test.dart` | **Implemented** |
| **حاسبة سرعة المسيرات** | 5 | `lib/calculators/screens/march_speedup_screen.dart`<br>`lib/calculators/march_speedup_calculator_engine.dart` | Local Storage | `military_engines_test.dart` | **Implemented** |
| **حاسبة طاقة الوحوش** | 5 | `lib/calculators/screens/monster_energy_screen.dart`<br>`lib/calculators/monster_energy_calculator_engine.dart` | Local Storage | `advanced_calculators_and_join_requests_test.dart` | **Implemented** |
| **جداول التطوير وتيتان 300 والإصدارات الثابتة** | 6 | `lib/owner/screens/evolution_table_editor_screen.dart`<br>`lib/owner/screens/owner_evolution_management_screen.dart`<br>`lib/calculators/screens/evolution_calculator_screen.dart`<br>`lib/evolution/services/supabase_evolution_table_repository.dart` | `evolution_categories`<br>`evolution_tables`<br>`evolution_table_versions` | `evolution_tables_versioning_and_sync_e2e_test.dart`<br>`evolution_tables_and_calculator_test.dart`<br>`titan_300_evolution_and_discount_test.dart` | **Backend Pending** |
| **إنشاء وفترات الحروب والتزامن** | 7 | `lib/war/screens/war_management_screen.dart`<br>`lib/war/widgets/coordinator_review_queue_panel.dart`<br>`lib/war/services/supabase_war_repository.dart`<br>`lib/war/services/offline_first_war_repository.dart` | `wars`<br>`war_intervals`<br>`war_categories`<br>`coordinator_audit_logs` | `war_full_lifecycle_workspace_e2e_test.dart`<br>`phase4_multirole_end_to_end_integration_test.dart`<br>`war_creation_and_participant_linking_test.dart`<br>`rbac_role_guard_and_isolation_test.dart` | **Backend Pending** |
| **إدخالات اللاعبين وقفل الاعتماد والتصحيح** | 7 | `lib/war/widgets/player_war_view.dart`<br>`lib/war/services/war_repository.dart` | `war_entries` | `war_full_lifecycle_workspace_e2e_test.dart`<br>`player_entry_lifecycle_e2e_test.dart`<br>`war_management_screen_test.dart` | **Implemented** |
| **التسوية وقفل استهلاك الحرب** | 8 | `lib/war/services/war_repository.dart`<br>`lib/profile/services/speedup_consumption_repository.dart` | `war_settlements` | `war_consumption_settlement_test.dart`<br>`war_consumption_settlement_ui_test.dart` | **Backend Pending** |
| **إحصائيات الحرب الحية** | 7 | `lib/war/war_stats_engine.dart` | Local / Cache | `war_stats_engine_test.dart` | **Implemented** |
| **مؤقتات الحشود والقدرات** | 7 | `lib/war/screens/rally_timer_screen.dart`<br>`lib/war/widgets/super_ability_timer_widget.dart` | Local / Stream | `rally_timer_and_super_ability_test.dart` | **Implemented** |
| **مستشار التشكيلات وتنبيهات الخصم**| 7 | `lib/war/screens/opponent_formation_advisor_screen.dart`<br>`lib/war/widgets/opponent_tactical_alerts_card.dart` | Local Cache | `opponent_formation_advisor_test.dart`<br>`war_simplified_experience_and_alerts_test.dart` | **Partially Implemented** |
| **مصفوفة المنسق والإدخال بالنيابة** | 9 | `lib/war/screens/assistant_war_matrix_screen.dart`<br>`lib/coordinator/screens/coordinator_army_screen.dart`<br>`lib/profile/services/player_coordinator_sharing_service.dart` | `war_entries`<br>`profiles`<br>`coordinator_army_records` | `assistant_war_matrix_test.dart`<br>`coordinator_army_test.dart` | **Implemented** |
| **سجل التدقيق الأمني والإشعارات**| 10 | `lib/notifications/screens/notification_center_screen.dart`<br>`lib/rbac/services/audit_repository.dart` | `notifications`<br>`security_audit_log` | `notification_center_test.dart`<br>`rbac_and_audit_test.dart` | **Implemented** |
| **مكتبة المعرفة والـ OCR** | 11 | `lib/evolution/screens/knowledge_library_screen.dart`<br>`lib/evolution/services/ocr_text_parser.dart` | `knowledge_items`<br>`knowledge_attachments` | `knowledge_base_and_extraction_test.dart`<br>`ocr_and_table_management_test.dart` | **Deferred** |
| **المزادات التكتيكية وسوق القلاع** | 12 | `lib/auctions/services/auction_service.dart`<br>`lib/marketplace/models/castle_listing_model.dart` | - | `tactical_auctions_test.dart`<br>`castle_marketplace_models_test.dart` | **Deferred** |


> **تحديث حالة المرحلة 1 من الـ MVP (نوفمبر 2026):**
> * تم اعتماد وتطبيق سياسة التخزين المحلي الافتراضي (`Local-First`) والمزامنة السحابية الاختيارية (`isCloudSyncEnabled`).
> * تم استئصال كافة البيانات الافتراضية والوهمية («سلطان المجد» و`77889900`) واعتماد حالة الإعداد الأولي الفارغة `PlayerProfile.empty()` مع بانر الترحيب والإعداد الأولي.
> * تم تجهيز المعمارية لتعدد القلاع عبر `StorageScopeResolver(castleId)` دون كسر المفاتيح القائمة أو إنشاء جداول مبكرة.
> * تم عزل الحسابات والأدوار المؤقتة والخارجية في `AuthGate`.
>
> **تحديث نوفمبر 2026 (إعادة التنظيم والتكامل الشامل):**
> * **حصر الأدوار التشغيلية في 4 أدوار:** `owner`، `kingdom_owner`، `coordinator`، `player` مع عزل `assistantCoordinator` والأدوار المؤقتة/الخارجية في `AuthGate`.
> * **سجل الميزات المركزي (`FeatureRegistryService`):** `lib/core/services/feature_registry_service.dart` + `lib/core/models/feature_registry_models.dart` + تبويب `OwnerDashboardScreen` (`Backend Pending` لحين تطبيق `20261130000003_feature_registry_and_evolution_targeting.sql`).
> * **نظام الحصص والعضوية الأحادية والدعوات:** `20261130000002_kingdom_quotas_and_single_kingdom_invites.sql` + Edge Function `register-with-invitation` + عرض الحصص في `KingdomOwnerDashboardScreen` (`Backend Pending`).
> * **دورة حياة حرب الممالك الكاملة (`War of Kingdoms`):** `WarLifecycleStage` (`draft -> setup -> preview -> approved -> published -> entry -> review -> close_intervals -> finish -> settlement -> archived`) + الحقول الديناميكية `entryFieldDefinitions` و`customFieldValues` (`20261130000004_war_of_kingdoms_schema_and_lifecycle.sql` — `Backend Pending`).


---

## تحديث الميزات الموحدة (2026-12-05 — Unified Feature Architecture)

* **نواة الميزات الموحدة والصلاحيات الزمنية:** `lib/features/models/unified_feature_models.dart` + `lib/features/services/unified_feature_service.dart` + `lib/features/widgets/feature_shell_scaffold.dart` + `lib/features/screens/permission_center_screen.dart` + `lib/features/screens/gold_count_feature_screen.dart` + `lib/features/screens/active_marches_feature_screen.dart` + `lib/features/services/temporal_analysis_engine.dart` (مرتبطة بترحيلات Live `20261205000003`).
* **الجداول الديناميكية وسجل الخصوم والتحليلات:** `lib/features/services/dynamic_war_tables_service.dart` + `lib/coordinator/screens/dynamic_table_designer_screen.dart` (مرتبطة بترحيلات Live `20261205000004`).
* **تحسينات بيانات اللاعب والصناديق:** `lib/profile/widgets/safe_unsafe_boxes_panel.dart` داخل `PlayerResourceChestsView`، وفصل المدخل الخام والمضاعف في `PlayerArmySection`، وعرض/تعديل القلعة في `PlayerCastleSection`.
* **أرشفة خارج المسار النشط:** تم نقل `MonthlyReportsScreen` و`SpeedupConverterScreen` (الواجهة فقط) إلى `archive_backup_20261205/phase7_removed/` مع بقاء `SpeedupConverterEngine` نشطاً.
