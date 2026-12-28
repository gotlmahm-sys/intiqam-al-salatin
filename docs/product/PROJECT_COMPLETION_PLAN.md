# PROJECT_COMPLETION_PLAN.md — خطة إغلاق مشروع «انتقام جديد»

> **تاريخ الإنشاء:** `2026-12-28`  
> **المرجع الأساسي:** [`docs/product/MASTER_GAP_MATRIX.md`](file:///c:/Users/DELL/Desktop/انتقام%20جديد/docs/product/MASTER_GAP_MATRIX.md)  
> **القاعدة الذهبية:** لا إعادة تنفيذ لما ثبت اكتماله، ولا بناء حزمة فوق أساس غير مستقر، و**تسجيل الدخول النهائي والمصادقة الحقيقية في الحزمة الأخيرة فقط** وفق قرار المالك.

---

## ملخص الحزم التنفيذية (7 حزم مترابطة)

| الحزمة | الاسم | الأولوية | الاعتماديات | الجهد التقريبي |
| :---: | :--- | :---: | :---: | :---: |
| **PKG-01** | تثبيت قرارات المالك وإغلاق فجوات «بياناتي» والتحقق على iPhone Safari | P0 | — | 1 جلسة قصيرة |
| **PKG-02** | الإغلاق الوظيفي الكامل لحاسبات التدريب والعلاج والمسيرة | P0 | `PKG-01` | 1–2 جلسة |
| **PKG-03** | تفعيل بيئة Supabase Staging والتحقق من 53 Migration وRLS وRPCs | P0 | `PKG-01` | 2 جلسة |
| **PKG-04** | إغلاق نظام الحروب والتسوية الذرية وربط `war_latest_player_state` بالمنسق | P0 | `PKG-03` | 2 جلسة |
| **PKG-05** | استكمال بوابة التطوير ومحتوى الجداول المعتمد والاستيراد الجماعي | P1 | `PKG-03` + بيانات المالك | 2 جلسة |
| **PKG-06** | الاختبار الشامل للأداء (300 لاعب) والترتيب (`rank_only`) والصلاحيات | P0 | `PKG-02`, `PKG-04`, `PKG-05` | 1–2 جلسة |
| **PKG-07** | تفعيل تسجيل الدخول النهائي (Supabase Auth) وإزالة `DEMO_MODE` في الإنتاج | P0 | `PKG-06` | 1–2 جلسة |

---

## تفصيل كل حزمة تنفيذية

### `PKG-01` — تثبيت قرارات المالك وإغلاق فجوات «بياناتي» والتحقق البصري
- **المتطلبات المغلقة:** `HOME-005`, `HOME-006`, `CASTLE-001`, `CASTLE-003`, `RES-001`, `BOX-001`, `SPD-001`, `ARMY-001`, `OTHER-001`.
- **الفجوات المعالجة:** إغلاق القرارات المفتوحة (`#2, #3, #4, #5, #7, #10, #11, CASTLE-005`)، التحقق اليدوي من `BUILD-20261228-DEMO-V2` على **iPhone Safari فعلي** (المقاسات 320–430px، علامة `✓` بلوحة المفاتيح، الوضع الفاتح والداكن)، والتأكد من حفظ الغياب (`null != 0` / `G2`) في السجل.
- **الملفات المتوقع تعديلها:** `lib/profile/widgets/player_castle_section.dart`, `player_resources_section.dart`, `player_speedups_section.dart`, `safe_unsafe_boxes_panel.dart`, `lib/theme.dart` (فقط إن ظهرت ملاحظة تباين).
- **الاعتماديات:** قرارات المالك على النقاط المعلقة.
- **الاختبارات المطلوبة:** `player_review_closure_test.dart`, `fix_01_data_integrity_regression_test.dart`, فحص يدوي موثق على iPhone Safari وChrome.
- **شروط القبول:** 0 أخطاء Overflow على 320–430px، اعتماد المالك لقسم «بياناتي»، وتحديث `docs/requirements/live_review_2026_12_28.md`.

### `PKG-02` — الإغلاق الوظيفي الكامل لحاسبات التدريب والعلاج والمسيرة
- **المتطلبات المغلقة:** `CALC-TR-01`, `CALC-TR-02`, `CALC-TR-03`, `CALC-HL-01`, `CALC-MR-01`.
- **الفجوات المعالجة:** إتمام اختبار جميع المسارات الحسابية (المباشر، العكسي، متعدد الأنواع والرتب، التخفيضات، صناديق الموارد والساعتين، منع الاستخدام المزدوج، خصم وقت العلاج `C1` ضمن المعاينة، وفصل الحساب الافتراضي عن الخصم الفعلي)، وتطبيق معيار الخطة المثلى في المسيرة بعد حسم `#5`.
- **الملفات المتوقع تعديلها:** `lib/calculators/training_calculator_screen.dart`, `healing_calculator_screen.dart`, `march_speedup_screen.dart`, `calculator_cloud_operations_service.dart`, `multi_rate_pool_sheet.dart`.
- **الاعتماديات:** `PKG-01`.
- **الاختبارات المطلوبة:** `training_calculator_engine_test.dart`, `fix_03_04_healing_and_contract_test.dart`, `fix_05_rates_and_inventory_test.dart`, `phase4_coordinator_query_and_multi_rate_test.dart`.
- **المدخلات والنتائج المتوقعة:** علاج `100 × 60 ثانية` = خصم `6000 ثانية` مرة واحدة؛ رفض تدريب `armored`؛ عدم تغير المخزون عند الإلغاء أو الحساب الافتراضي.
- **شروط القبول:** اجتياز 100% من اختبارات المحركات والواجهات + 0 أخطاء `dart analyze`.

### `PKG-03` — تفعيل بيئة Supabase Staging والتحقق من الترحيلات وRLS وRPCs
- **المتطلبات المغلقة:** `ARCH-001`, `ARCH-002`, `RBAC-001`, `RANK-001`, `CASTLE-001` (تفرد `UID`).
- **الفجوات المعالجة:** تطبيق الترحيلات الـ 53 (خصوصاً `20261228000001..000005`) على بيئة **Staging معزولة** (دون لمس Live)، والتحقق عبر PostgREST/SQL من:
  - `confirm_calculation_v3` (`expected_revision`, `idempotency_key`, رفض الطلب المتقادم، إعادة المحاولة الآمنة).
  - `get_unified_leaderboard_scoped` (عدم تسريب القيم الخام في `rank_only`).
  - `uq_profiles_in_game_uid` و`claim_game_uid`.
  - عزل مملكتين والأدوار الخمسة وتغلب `Explicit Deny` على أي قالب.
- **الملفات المتوقع تعديلها:** `lib/core/services/cloud_data_sync_service.dart`, `lib/features/screens/unified_leaderboard_screen.dart`, `supabase/migrations/` (Forward-only فقط إذا ظهر خلل).
- **الاعتماديات:** `PKG-01` + توفر مشروع Staging.
- **شروط القبول:** 0 تسريب بيانات بين مملكتين، 0 تسريب قيمة خام في `rank_only`، وتطابق رصيد الخادم مع سجل التدقيق بعد كل RPC.

### `PKG-04` — إغلاق نظام الحروب والتسوية الذرية وربط `war_latest_player_state`
- **المتطلبات المغلقة:** `WAR-001` إلى `WAR-006`.
- **الفجوات المعالجة:** ربط `war_latest_player_state` (الموجود في SQL `20261228000005` وغير المستدعى في Dart) بلوحة المنسق (`CoordinatorQueryEngine` و`WarOperationsHubService`)، التحقق من مسودات الانقطاع وعدم ترحيلها صمتاً كإدخال مؤكد، والتحقق من التسوية الذرية بعد تأكيد عودة الجيش (`I2`) ومنع التعديل بعد الإغلاق.
- **الملفات المتوقع تعديلها:** `lib/war/services/war_operations_hub_service.dart`, `lib/war/services/coordinator_query_engine.dart`, `lib/war/widgets/player_war_view.dart`, `lib/coordinator/screens/coordinator_workspace_screen.dart`.
- **الاعتماديات:** `PKG-03`.
- **الاختبارات المطلوبة:** `war_full_lifecycle_workspace_e2e_test.dart`, `war_consumption_settlement_test.dart`, واختبار E2E بحساب لاعب + منسق + مساعد على Staging.
- **شروط القبول:** تأكيد عدم تكرار الخصم عند إعادة إرسال التسوية، ومنع المساعد من إدارة دورة حياة الحرب (`canManageWar = false`) خادمياً، وحفظ الأرشيف للقراءة فقط.

### `PKG-05` — استكمال بوابة التطوير ومحتوى الجداول المعتمد والاستيراد
- **المتطلبات المغلقة:** `EVO-001`, `EVO-002`, `EVO-003`, `EVO-004`, `OTHER-001` (المتبقي من `OPT-002`).
- **الفجوات المعالجة:** ربط `OwnerDynamicTablesService` بقاعدة Staging مع عزل المسودات عن المنشور، استيراد أول دفعة من المحتوى المعتمد (وفق `TABLE_IMPORT_SPEC.md` بصيغة JSON/CSV مع `uncertain_cells`)، وربط الحقيبة الديناميكية والصناديق الاختيارية بحاسبة التطوير دون اختراع أرقام.
- **الملفات المتوقع تعديلها:** `lib/evolution/services/owner_dynamic_tables_service.dart`, `lib/evolution/services/unified_table_data_import_service.dart`, `lib/evolution/screens/published_tables_explorer_screen.dart`, `lib/calculators/screens/evolution_calculator_screen.dart`.
- **الاعتماديات:** `PKG-03` + ملفات البيانات المفرغة من المالك.
- **شروط القبول:** عدم ظهور المسودات للاعب، ظهور الفئة فور نشر أول عنصر فيها، وحفظ رقم الإصدار `vN` في سجل الحساب.

### `PKG-06` — التكامل الشامل والأداء (300 لاعب) والقبول النهائي
- **المتطلبات المغلقة:** `STAT-001`, `RANK-001`, `HOME-004`, التحقق النهائي من `ARCH-001`.
- **الفجوات المعالجة:** قياس أداء جدول المنسق مع 100–300 لاعب على Staging، اختبار الإشعارات والإحصائيات الزمنية (`general != war`)، وتشغيل بوابات الجودة الـ 30 كاملة (`dart analyze` = 0 + كامل `flutter test`).
- **الملفات المتوقع تعديلها:** إصلاحات أداء أو ربط طفيفة فقط حسب نتائج القياس.
- **الاعتماديات:** `PKG-02`, `PKG-04`, `PKG-05`.
- **شروط القبول:** اجتياز كامل بوابات الجودة + 0 تسريب أمني + زمن استجابة مقبول على الكمبيوتر والهاتف.

### `PKG-07` — تفعيل تسجيل الدخول النهائي (Supabase Auth) والإطلاق المتحكم به
- **المتطلبات المغلقة:** `AUTH-001`.
- **الفجوات المعالجة:** تفعيل مسار تسجيل الدخول الحقيقي عبر Supabase Auth (الدعوات المشفرة `register-with-invitation` / `accept-invitation`، حظر البريد الوهمي، تجديد الجلسة كل 12 ساعة، استعادة الحساب برابط مشفر)، التحقق من تعطيل `DEMO_MODE` تماماً في بناء الإنتاج (`defaultValue: false`)، ثم اختبار E2E حقيقي بحسابات الأدوار الخمسة.
- **الملفات المتوقع تعديلها:** `lib/auth/screens/supabase_auth_screen.dart`, `lib/auth/widgets/auth_gate.dart`, `lib/core/services/session_lifecycle_service.dart`, `lib/auth/services/hierarchical_invite_service.dart`.
- **الاعتماديات:** `PKG-06`.
- **شروط القبول:** نجاح تسجيل الدخول/التجديد/الخروج/تبديل الحساب دون تسريب كاش، واجتياز `flutter build web --release` بدون `DEMO_MODE=true`.

---

## ملاحظة ختامية
العمل الميداني على **أي حزمة جديدة** يتوقف بعد تسليم هذه المراجعة لحين اعتماد المالك لترتيب الحزم وحسم القرارات المفتوحة في `MASTER_GAP_MATRIX.md §4`.
